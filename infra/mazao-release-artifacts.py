"""Download and package the selected immutable GitHub Actions artifacts."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tarfile
import zipfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("directory")
parser.add_argument("deployment", choices=("Yako", "Country"))
parser.add_argument("sha")
parser.add_argument("api_id")
parser.add_argument("api_digest")
parser.add_argument("pwa_id")
parser.add_argument("pwa_digest")
parser.add_argument("--api-archive", type=Path)
parser.add_argument("--pwa-archive", type=Path)
options = parser.parse_args()
directory, deployment, sha = options.directory, options.deployment, options.sha
api_id, api_digest, pwa_id, pwa_digest = options.api_id, options.api_digest, options.pwa_id, options.pwa_digest
if deployment not in {"Yako", "Country"} or not re.fullmatch(r"[a-f0-9]{40}", sha):
    raise SystemExit("Invalid artifact target.")
root = Path(directory)
repo = "davemusau00/mazao-erp-v1"

def verified_artifact(name, artifact_id, digest, path, downloaded=None):
    if not re.fullmatch(r"\d+", artifact_id) or not re.fullmatch(r"sha256:[a-f0-9]{64}", digest):
        raise ValueError("GitHub did not provide a valid artifact identifier and digest.")
    with path.open("xb") as output:
        if downloaded is not None:
            with downloaded.open("rb") as source:
                shutil.copyfileobj(source, output)
        else:
            try:
                subprocess.run(["gh", "api", f"repos/{repo}/actions/artifacts/{artifact_id}/zip"],
                               stdout=output, stderr=subprocess.DEVNULL, check=True, timeout=600)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
                raise ValueError(f"Could not download GitHub artifact {artifact_id}.") from None
    with path.open("rb") as source:
        if "sha256:" + hashlib.file_digest(source, "sha256").hexdigest() != digest:
            raise ValueError(f"GitHub archive digest did not match for {name}.")
    return path

api_path = root / (f"api-{sha}.zip" if deployment == "Country" else "api.github.zip")
api_zip = verified_artifact("api", api_id, api_digest, api_path, options.api_archive)
pwa_zip = verified_artifact("pwa", pwa_id, pwa_digest, root / "pwa.github.zip", options.pwa_archive)
with zipfile.ZipFile(api_zip) as archive:
    if archive.namelist() != ["mazao-api-image.tar"]:
        raise ValueError("CI API artifact must contain exactly mazao-api-image.tar.")
    if deployment == "Yako":
        with archive.open("mazao-api-image.tar") as image, (root / f"api-{sha}.tar").open("xb") as output:
            shutil.copyfileobj(image, output)
with zipfile.ZipFile(pwa_zip) as archive, (root / f"pwa-{sha}.tar.gz").open("xb") as output:
    with gzip.GzipFile(fileobj=output, mode="wb", mtime=0) as gzip_stream, tarfile.open(fileobj=gzip_stream, mode="w|") as tar:
        for info in sorted(archive.infolist(), key=lambda item: item.filename):
            path = PurePosixPath(info.filename)
            mode = (info.external_attr >> 16) & 0o170000
            if (path.is_absolute() or ".." in path.parts or "\\" in info.filename or
                mode not in {0, 0o040000, 0o100000}):
                raise ValueError("Unsafe path or file type in hosted PWA archive.")
            entry = tarfile.TarInfo(path.as_posix())
            entry.mode = 0o755 if info.is_dir() else 0o644
            if info.is_dir():
                entry.type = tarfile.DIRTYPE
                tar.addfile(entry)
            else:
                entry.size = info.file_size
                with archive.open(info) as contents:
                    tar.addfile(entry, contents)
print(json.dumps({"apiGitHubDigest": api_digest, "pwaGitHubDigest": pwa_digest}))
