"""Stage and activate one previously inspected Mazao production project."""
import base64
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
from urllib.parse import unquote, urlsplit

mode, encoded = sys.argv[1:]
args = json.loads(base64.b64decode(encoded))
deployment = args["deployment"]
projects = {"Yako": ("mazaoyako", 4102, "tar"), "Country": ("mazao", 4101, "zip")}
guest_identity_deferred = args.get("guestIdentityDeferred", False)
if not isinstance(guest_identity_deferred, bool) or (guest_identity_deferred and deployment != "Country"):
    raise SystemExit("Guest identity deferral must be an explicit Country-only choice.")
if mode not in {"preflight", "stage-dir", "activate"} or deployment not in projects:
    raise SystemExit("Unsupported release operation.")
project, port, suffix = projects[deployment]
if args["recoveryMode"] not in {"compatible-rollback", "forward-recovery"}:
    raise SystemExit("An independently rehearsed recovery mode is required.")
layers = args["expectedApiRootFsDiffIds"]
if not isinstance(layers, list) or not layers or any(
    not isinstance(layer, str) or not re.fullmatch(r"sha256:[a-f0-9]{64}", layer) for layer in layers
):
    raise SystemExit("Invalid expected API root filesystem digests.")
image_ids = args["expectedApiImageIds"]
if not isinstance(image_ids, list) or not image_ids or any(
    not isinstance(image_id, str) or not re.fullmatch(r"sha256:[a-f0-9]{64}", image_id) for image_id in image_ids
):
    raise SystemExit("Invalid expected API image IDs.")
sha, nonce = args["commitSha"], args["stagingNonce"]
previous_image_id = args["expectedPreviousApiImageId"]
if not re.fullmatch(r"sha256:[a-f0-9]{64}", previous_image_id):
    raise SystemExit("Invalid previous API image ID.")
for value, length in ((sha, 40), (nonce, 32), *(
    (args[key], 64) for key in ("apiSha256", "pwaSha256", "activationScriptSha256",
                               "expectedDatabaseContainer", "expectedApiContainer", "expectedComposeSha256",
                               "expectedEnvironmentSha256")
)):
    if not re.fullmatch(rf"[a-f0-9]{{{length}}}", value):
        raise SystemExit("Invalid release digest or identifier.")

root = Path("/srv") / project
static = Path("/var/www") / project
compose_file = root / "compose.yml"
incoming = root / "incoming"
stage = incoming / f".orchestrator-{sha}-{nonce}"
script = Path(args["activationScriptPath"])
api_final = incoming / f"api-{sha}.{suffix}"
pwa_final = incoming / f"pwa-{sha}.tar.gz"
docker = ["sudo", "-n", "docker"]
compose = docker + ["compose", "--project-name", project, "--env-file", str(root / ".env"), "-f", str(compose_file)]

def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()

def environment_digest(path):
    data, count = re.subn(rb"(?m)^MAZAO_API_IMAGE=[^\n]*", b"MAZAO_API_IMAGE=", path.read_bytes())
    if count != 1:
        raise RuntimeError("Expected one release image setting in the deployment environment.")
    return hashlib.sha256(data).hexdigest()

def capture(command, label):
    result = subprocess.run(command, capture_output=True, text=True, timeout=60)
    if result.returncode:
        raise RuntimeError(f"{label} failed (exit {result.returncode}).")
    return result.stdout.strip()

def validate_guest_identity_deferral(target, requested, environment, table_names, guest_rows):
    if not isinstance(requested, bool) or not requested or target != "Country":
        raise RuntimeError("Guest identity deferral is valid only for an explicitly deferred Country release.")
    if environment.get("GUEST_IDENTITY_KEYS") or environment.get("GUEST_IDENTITY_ACTIVE_KEY"):
        raise RuntimeError("Guest identity deferral requires both guest key settings to remain unset.")
    required_tables = {
        "hospitality.guest_registration_policies", "hospitality.guest_registrations",
        "hospitality.guest_registration_occupants", "hospitality.guest_registration_revisions",
        "system.guest_registration_operations",
    }
    present = set(table_names)
    if present and present != required_tables:
        raise RuntimeError("Guest registration schema is partial; deferral is unsafe.")
    if present and guest_rows != 0:
        raise RuntimeError("Guest registration data exists; preserve its identity keys before release.")

def assert_country_write_pause():
    marker_dir = Path("/var/lib/mazao-country")
    marker = marker_dir / "release-write-pause"
    try:
        directory_info = marker_dir.stat()
        marker_info = marker.lstat()
    except OSError:
        raise RuntimeError("Country maintenance marker is missing.") from None
    if (marker_dir.is_symlink() or directory_info.st_uid != 0 or directory_info.st_gid != 0 or
        stat.S_IMODE(directory_info.st_mode) != 0o755 or marker_info.st_uid != 0 or marker_info.st_gid != 0 or
        stat.S_IMODE(marker_info.st_mode) != 0o644 or not stat.S_ISREG(marker_info.st_mode)):
        raise RuntimeError("Country maintenance marker ownership or permissions are invalid.")
    for host in ("country.mazaoyako.co.ke", "mazao.davemusau.co.ke"):
        route = f"https://{host}/api/v1"
        common = ["curl", "--connect-timeout", "5", "--max-time", "12", "--silent", "--show-error",
                  "--resolve", f"{host}:443:127.0.0.1"]
        ready = subprocess.run(common + ["--output", "/dev/null", "--write-out", "%{http_code}",
                                         route + "/health/ready"], capture_output=True, text=True, timeout=15)
        if ready.returncode or ready.stdout.strip() != "200":
            raise RuntimeError("Country read-only readiness probe failed while writes were paused.")
        paused = subprocess.run(common + ["--include", "--request", "POST", "--data-binary", "{}",
                                          "--write-out", "\nMAZAO_HTTP_STATUS:%{http_code}",
                                          route + "/commands"], capture_output=True, text=True, timeout=15)
        response = paused.stdout.lower()
        if (paused.returncode or "\nmazao_http_status:503" not in response or
            "retry-after: 900" not in response or "cache-control: no-store" not in response or
            '"code":"country_maintenance"' not in response):
            raise RuntimeError("Country write-pause probe failed for an active Country hostname.")


def validate_target():
    if incoming.resolve(strict=True) != incoming or not incoming.is_dir():
        raise RuntimeError("Deployment incoming directory is missing or redirected.")
    if script.name != "activate-release.sh" or script.resolve(strict=True) != script or root not in script.parents:
        raise RuntimeError("Installed activation script path is outside its deployment or redirected.")
    if sha256(script) != args["activationScriptSha256"] or sha256(compose_file) != args["expectedComposeSha256"]:
        raise RuntimeError("Installed activation script or Compose checksum changed.")
    if environment_digest(root / ".env") != args["expectedEnvironmentSha256"]:
        raise RuntimeError("Deployment environment checksum changed.")
    current = static / "current"
    if not current.is_symlink() or str(current.resolve(strict=True)) != args["expectedStaticTarget"]:
        raise RuntimeError("Current PWA release changed after inspection.")
    if deployment == "Country":
        assert_country_write_pause()

    api_name, db_name = f"{project}-api-1", f"{project}-db-1"
    api, db = json.loads(capture(docker + ["inspect", api_name, db_name], "Container inspection"))
    for service, container in (("api", api), ("db", db)):
        labels = container["Config"]["Labels"]
        if (labels.get("com.docker.compose.project"), labels.get("com.docker.compose.service")) != (project, service):
            raise RuntimeError("Compose identity changed.")
        if container["State"]["Status"] != "running" or container["State"]["Health"]["Status"] != "healthy":
            raise RuntimeError(f"Existing {service} container must be healthy.")
    if db["Id"] != args["expectedDatabaseContainer"] or api["Id"] != args["expectedApiContainer"]:
        raise RuntimeError("API or database container changed after inspection.")
    if api["Image"] != previous_image_id:
        raise RuntimeError("Running API image ID differs from the final baseline.")
    if capture(docker + ["image", "inspect", previous_image_id, "--format", "{{.Id}}"],
               "Previous API image inspection") != previous_image_id:
        raise RuntimeError("The previous API image cannot be resolved by its immutable ID.")
    mounts = [m for m in db["Mounts"] if m["Destination"] == "/var/lib/postgresql/data"]
    if (len(mounts) != 1 or mounts[0].get("Type") != "volume" or mounts[0].get("Name") != f"{project}-postgres-data"
        or db["HostConfig"].get("PortBindings")):
        raise RuntimeError("Database volume or port binding changed.")
    expected_bindings = {"4101/tcp": [{"HostIp": "127.0.0.1", "HostPort": str(port)}]}
    if api["HostConfig"].get("PortBindings") != expected_bindings:
        raise RuntimeError("API host binding changed.")

    query = """PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=30000'
export PGOPTIONS
exec psql -X -qAt -F '|' -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
-c 'SELECT current_database(),system_identifier::text FROM pg_control_system()' \
-c 'SELECT version,checksum FROM system.schema_migrations ORDER BY version'"""
    rows = capture(compose + ["exec", "-T", "db", "sh", "-c", query], "PostgreSQL identity and ledger query").splitlines()
    if not rows or rows[0] != f"{project}|{args['expectedDatabaseSystemId']}":
        raise RuntimeError("PostgreSQL cluster or database identity changed.")
    expected_ledger = [f"{row['version']}|{row['checksum']}" for row in args["expectedDatabaseLedger"]]
    if not expected_ledger or rows[1:] != expected_ledger:
        raise RuntimeError("Migration ledger changed after the final checkpoint.")

    config = json.loads(capture(compose + ["config", "--format", "json"], "Compose validation"))
    candidate_api = config["services"]["api"]
    current_db = config["services"]["db"]
    environment = candidate_api["environment"]
    if environment.get("MIGRATION_TARGET"):
        raise RuntimeError("The candidate API environment would stop before the end of the migration ledger.")
    db_environment = current_db["environment"]
    live_db_env = dict(item.split("=", 1) for item in db["Config"]["Env"] if "=" in item)
    live_api_env = dict(item.split("=", 1) for item in api["Config"]["Env"] if "=" in item)
    candidate_ports = candidate_api.get("ports", [])
    expected_tag = f"ghcr.io/davemusau00/mazao-erp-v1/api:{api['Config']['Labels']['org.opencontainers.image.revision']}"
    if (candidate_api["image"] != expected_tag or len(candidate_ports) != 1 or
        candidate_ports[0].get("host_ip") != "127.0.0.1" or str(candidate_ports[0].get("published")) != str(port) or
        candidate_ports[0].get("target") != 4101 or candidate_ports[0].get("protocol", "tcp") != "tcp"):
        raise RuntimeError("Candidate Compose image or API binding differs from the current deployment configuration.")
    mounted = [item for item in current_db["volumes"] if item["target"] == "/var/lib/postgresql/data"]
    if (len(mounted) != 1 or mounted[0]["type"] != "volume" or
        config["volumes"][mounted[0]["source"]]["name"] != f"{project}-postgres-data" or current_db.get("ports")):
        raise RuntimeError("Compose no longer describes the existing database volume and private binding.")
    if any(db_environment.get(key) != live_db_env.get(key) for key in ("POSTGRES_DB", "POSTGRES_USER", "POSTGRES_PASSWORD")):
        raise RuntimeError("Configured PostgreSQL identity differs from the existing container.")
    try:
        url = urlsplit(environment["DATABASE_URL"])
        valid_url = (
            url.scheme in {"postgres", "postgresql"} and url.hostname == "db" and
            url.port in {None, 5432} and url.path == f"/{project}" and not url.query and not url.fragment and
            unquote(url.username or "") == db_environment["POSTGRES_USER"] and
            unquote(url.password or "") == db_environment["POSTGRES_PASSWORD"]
        )
    except (KeyError, ValueError, TypeError):
        valid_url = False
    shared_networks = set(candidate_api.get("networks", {})) & set(current_db.get("networks", {}))
    if not valid_url or len(shared_networks) != 1:
        raise RuntimeError("Candidate API database URL or network does not target the existing project database.")
    if config["networks"][next(iter(shared_networks))].get("external"):
        raise RuntimeError("Candidate database network must belong to this project.")
    if any(config.get(key) != value for key, value in {"name": project}.items()):
        raise RuntimeError("Resolved Compose project changed.")
    for key in ("APP_ORIGINS", "TRUSTED_PROXY_IPS", "CREDENTIAL_FINGERPRINT_KEY",
                "GUEST_IDENTITY_KEYS", "GUEST_IDENTITY_ACTIVE_KEY"):
        if live_api_env.get(key) and live_api_env[key] != environment.get(key):
            raise RuntimeError(f"API configuration would replace an existing {key}.")
    if not re.fullmatch(r"[a-fA-F0-9]{64}", environment.get("CREDENTIAL_FINGERPRINT_KEY") or ""):
        raise RuntimeError("The credential fingerprint key is missing or invalid in the candidate Compose environment.")
    if guest_identity_deferred:
        table_query = ("PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=30000' "
            "psql -X -qAt -v ON_ERROR_STOP=1 -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\" "
            "-c \"SELECT COALESCE(string_agg(table_schema || '.' || table_name, ',' ORDER BY table_schema, table_name), '') "
            "FROM information_schema.tables WHERE table_type='BASE TABLE' AND ((table_schema='hospitality' AND table_name IN ('guest_registration_policies','guest_registrations','guest_registration_occupants','guest_registration_revisions')) OR (table_schema='system' AND table_name='guest_registration_operations'))\"")
        table_text = capture(compose + ["exec", "-T", "db", "sh", "-c", table_query], "Guest identity schema query")
        table_names = table_text.split(",") if table_text else []
        guest_rows = 0
        if table_names:
            if set(table_names) != {
                "hospitality.guest_registration_policies", "hospitality.guest_registrations",
                "hospitality.guest_registration_occupants", "hospitality.guest_registration_revisions",
                "system.guest_registration_operations",
            }:
                raise RuntimeError("Guest registration schema is partial; deferral is unsafe.")
            count_query = ("PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=30000' "
                "psql -X -qAt -v ON_ERROR_STOP=1 -U \"$POSTGRES_USER\" -d \"$POSTGRES_DB\" "
                "-c \"SELECT (SELECT count(*) FROM hospitality.guest_registration_policies) + (SELECT count(*) FROM hospitality.guest_registrations) + (SELECT count(*) FROM hospitality.guest_registration_occupants) + (SELECT count(*) FROM hospitality.guest_registration_revisions) + (SELECT count(*) FROM system.guest_registration_operations)\"")
            guest_rows = int(capture(compose + ["exec", "-T", "db", "sh", "-c", count_query], "Guest identity row count"))
        validate_guest_identity_deferral(deployment, guest_identity_deferred, environment, table_names, guest_rows)
    else:
        try:
            guest_keys = json.loads(environment.get("GUEST_IDENTITY_KEYS") or "{}")
            active_key = environment.get("GUEST_IDENTITY_ACTIVE_KEY")
            if not isinstance(guest_keys, dict) or not guest_keys or active_key not in guest_keys:
                raise ValueError()
            if any(re.fullmatch(r"[-A-Za-z0-9_]{1,40}", version) is None or not isinstance(key, str)
                   or re.fullmatch(r"[a-fA-F0-9]{64}", key) is None for version, key in guest_keys.items()):
                raise ValueError()
        except (TypeError, ValueError):
            raise RuntimeError("The reviewed Compose configuration needs recoverable guest identity keys.") from None

def assert_collision_free():
    for item in (api_final, pwa_final, static / "releases" / sha, static / "releases" / f".{sha}.staging",
                 static / f"current.{sha}.next", root / "backups" / f"env-before-{sha}",
                 root / "backups" / f"pwa-before-{sha}", incoming / f"api-{sha}"):
        if os.path.lexists(item):
            raise RuntimeError("A release path already exists. Inspect the previous attempt before continuing.")

if mode == "preflight":
    validate_target()
    assert_collision_free()
    if os.path.lexists(stage):
        raise RuntimeError("Unique staging directory already exists.")
elif mode == "stage-dir":
    validate_target()
    assert_collision_free()
    stage.mkdir(mode=0o700, exist_ok=False)
else:
    # Both orchestrated deployments use the same operator and lock. Keep the file persistent.
    lock_flags = os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW
    with os.fdopen(os.open(Path.home() / ".mazao-production-release.lock", lock_flags, 0o600), "r+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        validate_target()
        assert_collision_free()
        if stage.resolve(strict=True) != stage or not stage.is_dir():
            raise RuntimeError("Upload directory is missing or redirected.")
        staged = ((stage / "api.part", api_final, args["apiSha256"]),
                  (stage / "pwa.part", pwa_final, args["pwaSha256"]))
        created = []
        try:
            for source, target, checksum in staged:
                if source.is_symlink() or not source.is_file() or sha256(source) != checksum:
                    raise RuntimeError("Uploaded release package is missing or has a different checksum.")
                os.link(source, target)
                created.append(target)
        except Exception:
            for target in created:
                target.unlink()
            raise
        env = {**os.environ, "MAZAO_UPGRADE_ONLY": "1",
               "MAZAO_EXPECTED_DB_CONTAINER": args["expectedDatabaseContainer"],
               "MAZAO_EXPECTED_PREVIOUS_API_IMAGE": previous_image_id,
               "MAZAO_EXPECTED_API_IMAGES": " ".join(image_ids),
               "MAZAO_EXPECTED_API_ROOTFS": json.dumps(layers, separators=(",", ":")),
               "MAZAO_UPGRADE_RECOVERY_MODE": args["recoveryMode"]}
        result = subprocess.run(["bash", str(script), sha, args["apiSha256"], args["pwaSha256"]], cwd=root, env=env, pass_fds=(lock.fileno(),))
        if result.returncode:
            raise SystemExit(result.returncode)
        for source, _, _ in staged:
            source.unlink()
        stage.rmdir()
