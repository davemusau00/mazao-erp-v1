import hashlib
import ast
from io import BytesIO
import json
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile


INFRA = Path(__file__).resolve().parents[1]
COMMIT = "1" * 40
VERSION = "001_fixture"
MIGRATION = b"SELECT 1;\n"
PWA = {"index.html": b"<html></html>", "assets/app.js": b"console.log('fixture');"}


def sha256(content):
    return hashlib.sha256(content).hexdigest()


def zip_digest(path):
    return "sha256:" + sha256(path.read_bytes())


def make_tar(files, mode="w"):
    output = BytesIO()
    with tarfile.open(fileobj=output, mode=mode) as archive:
        for name, content in files.items():
            entry = tarfile.TarInfo(name)
            entry.size = len(content)
            archive.addfile(entry, BytesIO(content))
    return output.getvalue()


def oci_archive(legacy_image, wrong_config=False):
    with tarfile.open(fileobj=BytesIO(legacy_image)) as archive:
        manifest = json.load(archive.extractfile("manifest.json"))
        config = archive.extractfile("config.json").read()
        layer = archive.extractfile("layer.tar").read()
    blobs = {}

    def put(raw):
        digest = sha256(raw)
        path = f"blobs/sha256/{digest}"
        blobs[path] = raw
        return path, {"size": len(raw), "digest": "sha256:" + digest}

    config_path, config_descriptor = put(config)
    layer_path, layer_descriptor = put(layer)
    manifest[0]["Config"] = config_path
    manifest[0]["Layers"] = [layer_path]
    if wrong_config:
        _, config_descriptor = put(config + b"\n")
    _, image_descriptor = put(json.dumps({"config": config_descriptor, "layers": [layer_descriptor]}).encode())
    image_descriptor["platform"] = {"os": "linux", "architecture": "amd64"}
    _, index_descriptor = put(json.dumps({"manifests": [image_descriptor]}).encode())
    index_descriptor["annotations"] = {"io.containerd.image.name": manifest[0]["RepoTags"][0]}
    outer = {"manifests": [index_descriptor]}
    blobs.update({"index.json": json.dumps(outer).encode(), "manifest.json": json.dumps(manifest).encode()})
    return make_tar(blobs), [config_descriptor["digest"], index_descriptor["digest"], image_descriptor["digest"]]


class ReleaseArtifactTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        layer = make_tar({f"app/apps/api/migrations/{VERSION}.sql": MIGRATION})
        config = {
            "architecture": "amd64",
            "os": "linux",
            "config": {"Labels": {"org.opencontainers.image.revision": COMMIT}},
            "rootfs": {"type": "layers", "diff_ids": ["sha256:" + sha256(layer)]},
        }
        manifest = [{
            "RepoTags": [f"ghcr.io/davemusau00/mazao-erp-v1/api:{COMMIT}"],
            "Config": "config.json",
            "Layers": ["layer.tar"],
        }]
        self.image = make_tar({
            "manifest.json": json.dumps(manifest).encode(),
            "config.json": json.dumps(config).encode(),
            "layer.tar": layer,
        })
        self.api_zip = self.root / "hosted-api.zip"
        self.pwa_zip = self.root / "hosted-pwa.zip"
        with zipfile.ZipFile(self.api_zip, "w") as archive:
            archive.writestr("mazao-api-image.tar", self.image)
        with zipfile.ZipFile(self.pwa_zip, "w") as archive:
            for name, content in PWA.items():
                archive.writestr(name, content)
        self.api_digest = zip_digest(self.api_zip)
        self.pwa_digest = zip_digest(self.pwa_zip)

    def package(self, deployment, api_digest=None):
        output = self.root / deployment
        output.mkdir()
        result = subprocess.run(
            [
                sys.executable, str(INFRA / "mazao-release-artifacts.py"),
                str(output), deployment, COMMIT, "1", api_digest or self.api_digest, "2", self.pwa_digest,
                "--api-archive", str(self.api_zip), "--pwa-archive", str(self.pwa_zip),
            ],
            capture_output=True, text=True, check=False,
        )
        api_suffix = "tar" if deployment == "Yako" else "zip"
        return result, output / f"api-{COMMIT}.{api_suffix}", output / f"pwa-{COMMIT}.tar.gz"

    def verify_package(self, deployment, api, pwa, migration=MIGRATION):
        ledger = [{"version": VERSION, "checksum": sha256(migration)}]
        return subprocess.run(
            [
                sys.executable, str(INFRA / "mazao-release-package.py"),
                deployment, COMMIT, str(api), str(pwa), self.api_digest, self.pwa_digest,
            ],
            input=json.dumps(ledger), capture_output=True, text=True, check=False,
        )

    def test_same_commit_packages_in_each_deployment_format(self):
        for deployment in ("Yako", "Country"):
            with self.subTest(deployment=deployment):
                result, api, pwa = self.package(deployment)
                self.assertEqual(result.returncode, 0, result.stderr)
                result = self.verify_package(deployment, api, pwa)
                self.assertEqual(result.returncode, 0, result.stderr)
                metadata = json.loads(result.stdout)
                self.assertEqual(metadata["pwaIndexSha256"], sha256(PWA["index.html"]))
                self.assertEqual(len(metadata["apiRootFsDiffIds"]), 1)
                self.assertEqual(len(metadata["apiImageIds"]), 1)

    def test_oci_index_and_manifest_digests_bind_the_same_config_and_layers(self):
        image, expected_ids = oci_archive(self.image)
        with zipfile.ZipFile(self.api_zip, "w") as archive:
            archive.writestr("mazao-api-image.tar", image)
        self.api_digest = zip_digest(self.api_zip)
        result, api, pwa = self.package("Yako")
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self.verify_package("Yako", api, pwa)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["apiImageIds"], expected_ids)

    def test_oci_config_must_match_the_verified_classic_config(self):
        image, _ = oci_archive(self.image, wrong_config=True)
        with zipfile.ZipFile(self.api_zip, "w") as archive:
            archive.writestr("mazao-api-image.tar", image)
        self.api_digest = zip_digest(self.api_zip)
        result, api, pwa = self.package("Country")
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self.verify_package("Country", api, pwa)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("OCI image config or layers differ", result.stderr)

    def test_downloaded_zip_must_match_hosted_digest(self):
        result, api, pwa = self.package("Yako", "sha256:" + "0" * 64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("GitHub archive digest did not match", result.stderr)
        self.assertFalse(api.exists() or pwa.exists())

    def test_original_zip_must_still_match_during_package_verification(self):
        result, api, pwa = self.package("Country")
        self.assertEqual(result.returncode, 0, result.stderr)
        with api.open("ab") as output:
            output.write(b"tampered")
        result = self.verify_package("Country", api, pwa)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Original artifact ZIP digest differs", result.stderr)

    def test_repackaged_api_must_match_hosted_tar(self):
        result, api, pwa = self.package("Yako")
        self.assertEqual(result.returncode, 0, result.stderr)
        with api.open("ab") as output:
            output.write(b"tampered")
        result = self.verify_package("Yako", api, pwa)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Yako API TAR differs", result.stderr)

    def test_repackaged_pwa_must_match_hosted_zip(self):
        result, api, pwa = self.package("Country")
        self.assertEqual(result.returncode, 0, result.stderr)
        pwa.write_bytes(make_tar({**PWA, "assets/app.js": b"tampered"}, mode="w:gz"))
        result = self.verify_package("Country", api, pwa)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("PWA package differs", result.stderr)

    def test_certified_country_pwa_must_not_contain_a_test_or_yako_origin(self):
        for origin, message in (
            (b"http://127.0.0.1:4102", "loopback API origin"),
            (b"https://api.mazaoyako.co.ke", "Yako API origin"),
        ):
            with self.subTest(origin=origin):
                with zipfile.ZipFile(self.pwa_zip, "w") as archive:
                    for name, content in {**PWA, "assets/app.js": b'const api="' + origin + b'";'}.items():
                        archive.writestr(name, content)
                self.pwa_digest = zip_digest(self.pwa_zip)
                result, api, pwa = self.package("Country")
                self.assertEqual(result.returncode, 0, result.stderr)
                result = self.verify_package("Country", api, pwa)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)
                for path in api.parent.iterdir():
                    path.unlink()
                api.parent.rmdir()

    def test_packaged_migration_must_match_git_manifest(self):
        result, api, pwa = self.package("Yako")
        self.assertEqual(result.returncode, 0, result.stderr)
        result = self.verify_package("Yako", api, pwa, migration=b"SELECT 2;\n")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Packaged migrations differ from Git", result.stderr)


class CountryWritePauseContractTests(unittest.TestCase):
    def test_orchestrated_country_preflight_checks_the_effective_gate(self):
        remote = (INFRA / "mazao-release-remote.py").read_text(encoding="utf-8")
        self.assertIn("def assert_country_write_pause():", remote)
        validate = remote.split("def validate_target():", 1)[1].split("def assert_collision_free():", 1)[0]
        self.assertIn('if deployment == "Country":\n        assert_country_write_pause()', validate)
        for host in ("country.mazaoyako.co.ke", "mazao.davemusau.co.ke"):
            self.assertIn(host, remote)
        self.assertIn("release-write-pause", remote)
        self.assertIn("country_maintenance", remote)

    def test_country_activation_rechecks_pause_before_schema_and_pwa_changes(self):
        script = (INFRA / "activate-release.sh").read_text(encoding="utf-8")
        first_check = script.index("\nverify_country_write_pause\n")
        migration = script.index("migration_attempted=1")
        readiness = script.index("curl --fail --silent --show-error http://127.0.0.1:4101/api/v1/health/ready")
        second_check = script.index("verify_country_write_pause", readiness)
        pwa_switch = script.index('sudo -n mv -Tf "/var/www/mazao/current.$release.next" /var/www/mazao/current')
        self.assertLess(first_check, migration)
        self.assertLess(readiness, second_check)
        self.assertLess(second_check, pwa_switch)

    def test_pause_include_keeps_reads_and_blocks_writes(self):
        config = (INFRA / "country-write-pause.conf").read_text(encoding="utf-8")
        self.assertIn("^(GET|HEAD|OPTIONS)$", config)
        self.assertIn("Retry-After 900", config)
        self.assertIn("Cache-Control no-store", config)
        self.assertIn("return 503", config)
        allowed = config.split("$request_method ~ ^(", 1)[1].split(")$", 1)[0].split("|")
        self.assertEqual(allowed, ["GET", "HEAD", "OPTIONS"])
        self.assertTrue({"POST", "PUT", "PATCH", "DELETE"}.isdisjoint(allowed))


class GuestIdentityDeferralTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        source = (INFRA / "mazao-release-remote.py").read_text(encoding="utf-8")
        module = ast.parse(source)
        function = next(
            node for node in module.body
            if isinstance(node, ast.FunctionDef) and node.name == "validate_guest_identity_deferral"
        )
        namespace = {}
        isolated = ast.Module(body=[function], type_ignores=[])
        exec(compile(isolated, str(INFRA / "mazao-release-remote.py"), "exec"), namespace)
        cls.validate = staticmethod(namespace["validate_guest_identity_deferral"])
        cls.tables = {
            "hospitality.guest_registration_policies", "hospitality.guest_registrations",
            "hospitality.guest_registration_occupants", "hospitality.guest_registration_revisions",
            "system.guest_registration_operations",
        }

    def test_country_deferral_accepts_absent_schema_or_empty_complete_schema(self):
        environment = {"GUEST_IDENTITY_KEYS": "", "GUEST_IDENTITY_ACTIVE_KEY": ""}
        self.validate("Country", True, environment, [], 0)
        self.validate("Country", True, environment, self.tables, 0)

    def test_deferral_rejects_wrong_target_or_missing_explicit_choice(self):
        environment = {"GUEST_IDENTITY_KEYS": "", "GUEST_IDENTITY_ACTIVE_KEY": ""}
        for target, requested in (("Yako", True), ("Country", False), ("Country", "true")):
            with self.subTest(target=target, requested=requested):
                with self.assertRaises(RuntimeError):
                    self.validate(target, requested, environment, [], 0)

    def test_deferral_rejects_existing_keys_partial_schema_or_any_identity_rows(self):
        with self.assertRaisesRegex(RuntimeError, "key settings"):
            self.validate("Country", True, {"GUEST_IDENTITY_KEYS": "configured"}, [], 0)
        with self.assertRaisesRegex(RuntimeError, "partial"):
            self.validate("Country", True, {}, ["hospitality.guest_registrations"], 0)
        with self.assertRaisesRegex(RuntimeError, "data exists"):
            self.validate("Country", True, {}, self.tables, 1)

    def test_country_preflight_reads_guest_schema_and_rows_before_activation(self):
        remote = (INFRA / "mazao-release-remote.py").read_text(encoding="utf-8")
        validate = remote.split("def validate_target():", 1)[1].split("def assert_collision_free():", 1)[0]
        self.assertIn("if guest_identity_deferred:", validate)
        self.assertIn("information_schema.tables", validate)
        self.assertIn("guest_registration_operations", validate)
        self.assertIn("SELECT (SELECT count(*)", validate)
        self.assertIn("validate_guest_identity_deferral(deployment, guest_identity_deferred", validate)


if __name__ == "__main__":
    unittest.main()
