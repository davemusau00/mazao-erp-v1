"""Verify the image revision, Git migration bytes and PWA contents in release archives."""
import gzip
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import sys
import tarfile
import zipfile

deployment, sha, api_path, pwa_path, api_digest, pwa_digest = sys.argv[1:]
if deployment not in {"Yako", "Country"} or not re.fullmatch(r"[a-f0-9]{40}", sha):
    raise SystemExit("Invalid package identity.")
api_path, pwa_path = Path(api_path), Path(pwa_path)

MIGRATION_ROOT = PurePosixPath("app/apps/api/migrations")


def expected_migrations():
    manifest = json.load(sys.stdin)
    if not isinstance(manifest, list) or not manifest:
        raise ValueError("A canonical Git migration manifest is required.")
    result = {}
    for row in manifest:
        version, checksum = row["version"], row["checksum"]
        if version in result or not re.fullmatch(r"\d{3}_[a-z0-9_]+", version):
            raise ValueError("Invalid or duplicate migration version in the Git manifest.")
        if not re.fullmatch(r"[a-f0-9]{64}", checksum):
            raise ValueError("Invalid migration checksum in the Git manifest.")
        result[version] = checksum
    return result


def relative_path(name):
    path = PurePosixPath(name)
    if path.is_absolute() or ".." in path.parts or "\\" in name:
        raise ValueError("Unrecognized Docker archive path.")
    return path


def affects_migrations(path):
    return path.is_relative_to(MIGRATION_ROOT) or MIGRATION_ROOT.is_relative_to(path)


class LayerDigestReader:
    def __init__(self, source):
        self.source = source
        self.digest = hashlib.sha256()

    def read(self, size):
        data = self.source.read(size)
        self.digest.update(data)
        return data


def read_migration_layer(layer_file, migrations):
    # Docker save stores layers from the base image to the newest layer. Verify
    # the uncompressed DiffID while reading migration entries in their order.
    signature = layer_file.read(2)
    layer_file.seek(0)
    if signature == b"\x1f\x8b":
        with gzip.GzipFile(fileobj=layer_file) as decoded:
            return read_uncompressed_layer(decoded, migrations)
    return read_uncompressed_layer(layer_file, migrations)


def read_uncompressed_layer(layer_file, migrations):
    reader = LayerDigestReader(layer_file)
    seen = set()
    with tarfile.open(fileobj=reader, mode="r|") as layer:
        for member in layer:
            path = relative_path(member.name)
            if path.name.startswith(".wh."):
                removed = path.parent if path.name == ".wh..wh..opq" else path.parent / path.name[4:]
                if affects_migrations(removed):
                    raise ValueError("Docker layer whiteout affects the release migration directory.")
                continue
            if not affects_migrations(path) or member.isdir():
                continue
            if not path.is_relative_to(MIGRATION_ROOT) or path == MIGRATION_ROOT or not member.isfile():
                raise ValueError("Docker layer changes the release migration path via an unsafe entry.")
            if path.suffix != ".sql":
                continue
            version = path.relative_to(MIGRATION_ROOT).as_posix()[:-4]
            if version in seen:
                raise ValueError("Docker layer repeats a migration file.")
            seen.add(version)
            digest = hashlib.sha256()
            with layer.extractfile(member) as sql:
                for block in iter(lambda: sql.read(1024 * 1024), b""):
                    digest.update(block)
            migrations[version] = digest.hexdigest()
    # Tar files can end with padding beyond the end-of-archive marker.
    while reader.read(1024 * 1024):
        pass
    return "sha256:" + reader.digest.hexdigest()


def oci_image_ids(member_file, image, config_id, expected_tag):
    """Bind Docker's possible OCI image IDs to the verified classic manifest."""
    ids = [config_id]
    try:
        index_file = member_file("index.json")
    except KeyError:
        return ids
    with index_file:
        index = json.load(index_file)
    descriptors = index["manifests"]
    tagged = [
        entry for entry in descriptors
        if entry.get("annotations", {}).get("io.containerd.image.name") == expected_tag
    ]
    if not tagged and len(descriptors) == 1 and not descriptors[0].get("annotations", {}).get("io.containerd.image.name"):
        tagged = descriptors
    if len(tagged) != 1:
        raise ValueError("OCI archive must identify a single descriptor for the API release tag.")

    def read_descriptor(descriptor):
        algorithm, sep, digest = descriptor["digest"].partition(":")
        if algorithm != "sha256" or not sep or not re.fullmatch(r"[a-f0-9]{64}", digest):
            raise ValueError("Invalid OCI descriptor digest.")
        with member_file(f"blobs/sha256/{digest}") as source:
            data = source.read()
        if len(data) != descriptor["size"] or hashlib.sha256(data).hexdigest() != digest:
            raise ValueError("OCI descriptor does not match its archived bytes.")
        return json.loads(data)

    descriptor = tagged[0]
    manifest = read_descriptor(descriptor)
    ids.append(descriptor["digest"])
    if "manifests" in manifest:
        platforms = manifest["manifests"]
        amd64 = [entry for entry in platforms if entry.get("platform", {}).get("os") == "linux"
                 and entry["platform"].get("architecture") == "amd64"]
        if len(amd64) != 1:
            raise ValueError("OCI index must identify a single linux/amd64 image.")
        for entry in platforms:
            if entry is amd64[0]:
                continue
            if entry.get("platform") != {"architecture": "unknown", "os": "unknown"} or (
                entry.get("annotations", {}).get("vnd.docker.reference.type") != "attestation-manifest"
                or entry["annotations"].get("vnd.docker.reference.digest") != amd64[0]["digest"]
            ):
                raise ValueError("OCI index lists an unexpected image alongside the release image.")
            read_descriptor(entry)
        descriptor = amd64[0]
        manifest = read_descriptor(descriptor)
        ids.append(descriptor["digest"])

    expected_names = ["blobs/" + config_id.replace(":", "/")]
    expected_names.extend("blobs/" + layer["digest"].replace(":", "/") for layer in manifest["layers"])
    if (manifest["config"]["digest"] != config_id or
        expected_names != [image["Config"], *image["Layers"]]):
        raise ValueError("OCI image config or layers differ from the verified Docker manifest.")
    return list(dict.fromkeys(ids))


def api_identity(archive, expected):
    entries = {}
    for entry in archive.getmembers():
        if not entry.isfile():
            continue
        path = relative_path(entry.name)
        if path in entries:
            raise ValueError("Docker image TAR repeats an archive entry.")
        entries[path] = entry

    def member_file(name):
        path = relative_path(name)
        if path not in entries:
            raise KeyError(name)
        return archive.extractfile(entries[path])

    with member_file("manifest.json") as manifest_file:
        manifest = json.load(manifest_file)
    expected_tag = f"ghcr.io/davemusau00/mazao-erp-v1/api:{sha}"
    if len(manifest) != 1 or manifest[0]["RepoTags"] != [expected_tag]:
        raise ValueError("API TAR does not contain the selected CI image tag.")
    image = manifest[0]
    with member_file(image["Config"]) as config_file:
        config_bytes = config_file.read()
    config = json.loads(config_bytes)
    if (config["config"]["Labels"]["org.opencontainers.image.revision"] != sha or
        (config["os"], config["architecture"]) != ("linux", "amd64")):
        raise ValueError("API image revision or platform differs from the release.")
    rootfs = config.get("rootfs")
    if not isinstance(rootfs, dict) or rootfs.get("type") != "layers":
        raise ValueError("Image configuration is missing its layered root filesystem.")
    diff_ids = rootfs.get("diff_ids")
    if (
        not isinstance(diff_ids, list) or not diff_ids
        or any(not isinstance(value, str) or not re.fullmatch(r"sha256:[a-f0-9]{64}", value) for value in diff_ids)
    ):
        raise ValueError("Invalid Docker layer DiffIDs in the image configuration.")
    layer_names = image.get("Layers")
    if (
        not isinstance(layer_names, list) or len(layer_names) != len(diff_ids)
        or any(not isinstance(name, str) or not name for name in layer_names)
    ):
        raise ValueError("Docker manifest layer list differs from the image configuration.")

    migrations = {}
    for name, expected_diff_id in zip(layer_names, diff_ids):
        with member_file(name) as layer_file:
            if read_migration_layer(layer_file, migrations) != expected_diff_id:
                raise ValueError("Docker layer DiffID differs from the image configuration.")
    if migrations != expected:
        missing = sorted(expected.keys() - migrations.keys())
        extra = sorted(migrations.keys() - expected.keys())
        changed = sorted(version for version in expected.keys() & migrations.keys()
                         if expected[version] != migrations[version])
        raise ValueError(f"Packaged migrations differ from Git: missing={missing}, extra={extra}, changed={changed}.")
    config_id = "sha256:" + hashlib.sha256(config_bytes).hexdigest()
    ids = oci_image_ids(member_file, image, config_id, expected_tag)
    return ids, diff_ids


def archive_digest(path):
    with path.open("rb") as source:
        return "sha256:" + hashlib.file_digest(source, "sha256").hexdigest()


expected = expected_migrations()
api_zip = api_path if deployment == "Country" else api_path.with_name("api.github.zip")
pwa_zip = pwa_path.with_name("pwa.github.zip")
if archive_digest(api_zip) != api_digest or archive_digest(pwa_zip) != pwa_digest:
    raise ValueError("Original artifact ZIP digest differs from the certified GitHub Actions digest.")

with zipfile.ZipFile(api_zip) as package:
    if package.namelist() != ["mazao-api-image.tar"]:
        raise ValueError("Hosted API ZIP must contain exactly mazao-api-image.tar.")
    if deployment == "Yako":
        with package.open("mazao-api-image.tar") as image:
            if "sha256:" + hashlib.file_digest(image, "sha256").hexdigest() != archive_digest(api_path):
                raise ValueError("Yako API TAR differs from the certified GitHub Actions image TAR.")

if deployment == "Yako":
    with tarfile.open(api_path, "r:") as archive:
        image_ids, diff_ids = api_identity(archive, expected)
else:
    with zipfile.ZipFile(api_zip) as package, package.open("mazao-api-image.tar") as image:
        with tarfile.open(fileobj=image, mode="r:") as archive:
            image_ids, diff_ids = api_identity(archive, expected)

files = {}
with tarfile.open(pwa_path, "r:gz") as archive:
    for entry in archive:
        path = PurePosixPath(entry.name)
        if (path.is_absolute() or ".." in path.parts or "\\" in entry.name or
            "\t" in entry.name or "\r" in entry.name or "\n" in entry.name or not (entry.isdir() or entry.isfile())):
            raise ValueError("Unsafe PWA archive entry.")
        if entry.isdir():
            continue
        key = path.as_posix().encode("utf8")
        if key in files:
            raise ValueError("Duplicate PWA file.")
        with archive.extractfile(entry) as source:
            content = source.read()
        if path.suffix == ".js":
            if re.search(rb"https?://(?:localhost|127\.[0-9.]+|\[::1\])(?=[:/\"'`]|$)", content, re.IGNORECASE):
                raise ValueError("PWA package contains a loopback API origin.")
            if deployment == "Country" and b"https://api.mazaoyako.co.ke" in content:
                raise ValueError("Country PWA package contains the Yako API origin.")
        files[key] = hashlib.sha256(content).hexdigest()

if b"index.html" not in files or not any(name.startswith(b"assets/") for name in files):
    raise ValueError("PWA archive lacks required build output.")
hosted_files = {}
with zipfile.ZipFile(pwa_zip) as archive:
    for entry in archive.infolist():
        if entry.is_dir():
            continue
        path = relative_path(entry.filename).as_posix().encode("utf8")
        if path in hosted_files:
            raise ValueError("GitHub Actions PWA ZIP repeats a build output file.")
        with archive.open(entry) as source:
            hosted_files[path] = hashlib.file_digest(source, "sha256").hexdigest()
if files != hosted_files:
    raise ValueError("PWA package differs from the certified GitHub Actions build output.")

tree = hashlib.sha256()
for path, digest in sorted(files.items()):
    tree.update(path + b"\t" + digest.encode("ascii") + b"\n")
print(json.dumps({
    "apiImageIds": image_ids,
    "apiRootFsDiffIds": diff_ids,
    "pwaIndexSha256": files[b"index.html"],
    "pwaTreeSha256": tree.hexdigest(),
}))
