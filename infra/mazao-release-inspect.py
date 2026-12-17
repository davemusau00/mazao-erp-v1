#!/usr/bin/env python3
"""Read-only snapshot for the Mazao release orchestrator."""

import base64
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


def command(args, input_text=None):
    result = subprocess.run(
        args,
        input=None if input_text is None else input_text.encode("utf-8"),
        capture_output=True,
        timeout=60,
        check=False,
    )
    if result.returncode != 0:
        # Docker and Nginx diagnostics can contain protected settings.
        raise RuntimeError(f"command failed with status {result.returncode}")
    return result.stdout


def docker(*args):
    return command(["sudo", "-n", "docker", *args]).decode("utf-8")


def sql_reader(compose, sql):
    # Use the existing container and prohibit SQL writes by default. Only the
    # reviewed control query is provided by the local release script.
    return command(
        [
            *compose, "exec", "-T", "db", "sh", "-c",
            """PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=30000' \\
psql -X -qAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -F "	" """,
        ],
        input_text=sql,
    ).decode("utf-8")


def inspect_containers():
    ids = docker("ps", "--all", "--no-trunc", "--format", "{{.ID}}").splitlines()
    if not ids:
        raise RuntimeError("Docker returned no containers")
    # Keep the full inspect response in memory on the VPS and return only these fields.
    raw = docker("inspect", "--type", "container", *ids)
    containers = []
    for item in json.loads(raw):
        config = item["Config"]
        state = item["State"]
        labels = config.get("Labels") or {}
        containers.append({
            "containerId": item["Id"],
            "name": item["Name"].lstrip("/"),
            "imageRef": config["Image"],
            "imageId": item["Image"],
            "state": state["Status"],
            "health": (state.get("Health") or {}).get("Status", "none"),
            "startedAt": state["StartedAt"],
            "restartCount": item["RestartCount"],
            "sourceSha": labels.get("org.opencontainers.image.revision"),
            "project": labels.get("com.docker.compose.project"),
            "service": labels.get("com.docker.compose.service"),
            "hostPortBindings": item["HostConfig"].get("PortBindings") or {},
            "runtimePortBindings": (item.get("NetworkSettings") or {}).get("Ports") or {},
        })
    return sorted(containers, key=lambda item: item["name"])


def inspect_volume(database_container):
    template = '{{json .Mounts}}'
    mounts = json.loads(docker("inspect", "--type", "container", "--format", template, database_container))
    data_mounts = [item for item in mounts if item["Destination"] == "/var/lib/postgresql/data"]
    if len(data_mounts) != 1 or data_mounts[0]["Type"] != "volume":
        raise RuntimeError("expected one PostgreSQL named data volume")
    name = data_mounts[0]["Name"]
    created_at = docker("volume", "inspect", "--format", "{{.CreatedAt}}", name).strip()
    if not created_at or created_at == "<no value>":
        raise RuntimeError("the PostgreSQL volume has no creation time")
    return name, created_at


def sha256_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def environment_digest(path):
    data, count = re.subn(rb"(?m)^MAZAO_API_IMAGE=[^\n]*", b"MAZAO_API_IMAGE=", path.read_bytes())
    if count != 1:
        raise ValueError("Expected one release image setting in the deployment environment.")
    return hashlib.sha256(data).hexdigest()


def inspect_static(current, release_root):
    if not current.is_symlink():
        raise RuntimeError("PWA current path is not a symlink")
    target = current.resolve(strict=True)
    if target.parent != release_root.resolve(strict=True) or not target.is_dir():
        raise RuntimeError("PWA current path does not select a release directory")
    tree = {}

    def walk_error(error):
        raise error

    for base, directories, files in os.walk(target, onerror=walk_error, followlinks=False):
        for name in directories + files:
            entry = Path(base) / name
            if entry.is_symlink():
                raise RuntimeError("PWA release contains a symbolic link")
            if entry.is_dir():
                continue
            if not entry.is_file():
                raise RuntimeError("PWA release contains a non-regular entry")
            relative = entry.relative_to(target).as_posix()
            if any(character in relative for character in "\\\r\n\t"):
                raise RuntimeError("PWA release path is not safe for a content manifest")
            tree[relative] = sha256_file(entry)

    if "index.html" not in tree:
        raise RuntimeError("PWA release index is missing")

    digest = hashlib.sha256()
    for relative in sorted(tree, key=lambda name: name.encode("utf-8")):
        digest.update(f"{relative}\t{tree[relative]}\n".encode("utf-8"))
    return {
        "isSymlink": True,
        "currentTarget": str(target),
        "indexSha256": tree["index.html"],
        "treeSha256": digest.hexdigest(),
    }


def nginx_site_hashes():
    result = {}
    for folder in (Path("/etc/nginx/sites-enabled"), Path("/etc/nginx/sites-available")):
        for path in sorted(folder.glob("*")):
            if path.is_file():
                result[f"{folder.name}/{path.name}->{path.resolve()}"] = sha256_file(path)
    return result


def activation_scripts(root):
    found = []
    for current, dirs, files in os.walk(root, followlinks=False):
        if len(Path(current).relative_to(root).parts) >= 4:
            dirs[:] = []
        script = Path(current) / "activate-release.sh"
        if script.name in files and not script.is_symlink() and script.is_file():
            found.append({"path": str(script), "sha256": sha256_file(script)})
    return sorted(found, key=lambda item: item["path"])


def probe(url, resolve_host=None, ready=False):
    args = [
        "curl", "--disable", "--noproxy", "*", "--connect-timeout", "5",
        "--max-time", "15", "--silent", "--show-error", "--write-out", "\n%{http_code}",
    ]
    if resolve_host:
        args += ["--resolve", resolve_host + ":443:127.0.0.1"]
    if not ready:
        args += ["--output", os.devnull]
    try:
        raw = command([*args, url])
        body, status_text = raw.rsplit(b"\n", 1)
        status = int(status_text)
    except (OSError, subprocess.SubprocessError, RuntimeError, ValueError):
        return {"status": None, "ok": False}

    ok = status == 200
    if ready and ok:
        try:
            health = json.loads(body)
            ok = isinstance(health, dict) and health.get("status") == "ready" and health.get("database") == "available"
        except (ValueError, UnicodeError):
            ok = False
    return {"status": status, "ok": ok}


def fields(raw):
    result = {}
    for line in raw.splitlines():
        key, value = line.split("\t", 1)
        if key in result or not value:
            raise ValueError("duplicated or empty SQL result")
        result[key] = value
    return result


def observe_database(compose, control_sql):
    # Run the ledger and control queries against the same read snapshot.
    raw = sql_reader(
        compose,
        "BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n"
        "SELECT 'database.name', current_database();\n"
        "SELECT 'migration.' || version, checksum FROM system.schema_migrations ORDER BY version;\n"
        + control_sql
        + "\nCOMMIT;\n",
    )
    observed = fields(raw)
    database_name = observed.pop("database.name")
    ledger = [
        {"version": key.removeprefix("migration."), "checksum": observed.pop(key)}
        for key in list(observed) if key.startswith("migration.")
    ]
    return database_name, ledger, observed


def controls(values):
    def equal(left, right):
        return left in values and right in values and values[left] == values[right]

    encoded = json.dumps(values, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return {
        "values": values,
        "sha256": hashlib.sha256(encoded).hexdigest(),
        "balancedJournals": (
            values.get("finance.unbalancedJournalEntryCount") == "0"
            and equal("finance.journalDebitMinor", "finance.journalCreditMinor")
        ),
        "stockLedgerReconciled": (
            equal("finance.inventoryLedgerMinor", "finance.inventorySubledgerMinor")
            and equal("finance.stockClearingLedgerMinor", "finance.stockClearingSubledgerMinor")
        ),
        "accountsReconciled": (
            equal("finance.accountsReceivableLedgerMinor", "finance.accountsReceivableSubledgerMinor")
            and equal("finance.accountsPayableLedgerMinor", "finance.accountsPayableSubledgerMinor")
        ),
    }


def main():
    payload = json.loads(base64.b64decode(sys.argv[1], validate=True))
    deployment = payload["deployment"]
    spec = payload["spec"]
    if deployment not in ("Country", "Yako"):
        raise ValueError("Unsupported deployment.")

    project = spec["Project"]
    origin = spec["Origin"]
    api_port = spec["ApiPort"]
    root = Path("/srv") / project
    compose_file = root / "compose.yml"
    compose = ["sudo", "-n", "docker", "compose", "--project-name", project,
               "--env-file", str(root / ".env"), "-f", str(compose_file)]
    warnings = []

    def attempt(description, operation, default):
        try:
            return operation()
        except (OSError, subprocess.SubprocessError, RuntimeError, ValueError, KeyError):
            warnings.append(description)
            return default

    containers = attempt("Docker container inventory could not be captured.", inspect_containers, [])
    by_name = {container["name"]: container for container in containers}
    api = by_name.get(spec["ApiContainer"], {})
    db = by_name.get(spec["DatabaseContainer"], {})
    for service, container in (("api", api), ("db", db)):
        if container.get("project") != project or container.get("service") != service:
            warnings.append(f"Expected live {project} {service} Compose container was not found.")

    expected_binding = {"HostIp": "127.0.0.1", "HostPort": str(api_port)}
    expected_ports = {"4101/tcp": [expected_binding]}
    actual_api_binding = (
        api.get("hostPortBindings") == expected_ports
        and api.get("runtimePortBindings") == expected_ports
    )
    if not actual_api_binding:
        warnings.append("Live API port bindings do not match the deployment loopback binding.")
    if db.get("hostPortBindings") or any(db.get("runtimePortBindings", {}).values()):
        warnings.append("Live PostgreSQL unexpectedly publishes a host port.")

    volume_name, volume_created_at = attempt(
        "Live PostgreSQL volume identity could not be captured.",
        lambda: inspect_volume(spec["DatabaseContainer"]),
        (None, None),
    )
    database_name, ledger, values = attempt(
        "Database name, migration ledger, or business controls could not be read.",
        lambda: observe_database(compose, payload["controlSql"]),
        (None, [], {}),
    )
    system_identifier = attempt(
        "PostgreSQL cluster system identifier could not be read.",
        lambda: sql_reader(compose, "SELECT system_identifier FROM pg_control_system();\n").strip(),
        "",
    )
    if not re.fullmatch(r"\d{16,22}", system_identifier):
        warnings.append("PostgreSQL cluster system identifier is missing or invalid.")
    if database_name != spec["Database"]:
        warnings.append("Live database name does not match the deployment identity.")
    if volume_name != spec["Volume"]:
        warnings.append("Live PostgreSQL volume does not match the deployment identity.")
    if not ledger or any(not re.fullmatch(r"[a-f0-9]{64}", item["checksum"]) for item in ledger):
        warnings.append("Migration ledger is missing or contains an invalid checksum.")

    business = controls(values)
    if not (business["balancedJournals"] and business["stockLedgerReconciled"] and business["accountsReconciled"]):
        warnings.append("Financial, receivables/payables, or stock control totals do not reconcile.")

    static = attempt(
        "PWA release symlink or content hashes could not be captured.",
        lambda: inspect_static(Path(spec["StaticCurrent"]), Path(spec["StaticRoot"])),
        {"isSymlink": False, "currentTarget": None, "indexSha256": None, "treeSha256": None},
    )
    source_sha = api.get("sourceSha")
    if (
        not source_sha or not re.fullmatch(r"[a-f0-9]{40}", source_sha)
        or static["currentTarget"] != str(Path(spec["StaticRoot"]) / source_sha)
    ):
        warnings.append("Active PWA and API do not identify the same source commit.")

    config_digest = attempt("Compose configuration could not be hashed.", lambda: sha256_file(compose_file), None)
    env_digest = attempt("Deployment environment could not be hashed.", lambda: environment_digest(root / ".env"), None)
    nginx_dump = attempt("Nginx configuration validation failed.", lambda: command(["sudo", "-n", "nginx", "-T"]), None)
    nginx_digest = hashlib.sha256(nginx_dump).hexdigest() if nginx_dump else None
    site_hashes = attempt("Nginx site configuration could not be hashed.", nginx_site_hashes, {})
    if not site_hashes:
        warnings.append("Nginx site configuration hashes are missing.")
    disk_available = attempt("Disk availability could not be read.", lambda: shutil.disk_usage(root).free, 0)
    if disk_available <= 0:
        warnings.append("Deployment filesystem disk availability is missing or invalid.")

    api_origin = "api.mazaoyako.co.ke" if deployment == "Yako" else origin
    health = {
        "api": probe(f"http://127.0.0.1:{api_port}/api/v1/health/ready", ready=True),
        "website": probe(f"https://{origin}/", origin),
        "apiOrigin": probe(f"https://{api_origin}/api/v1/health/ready", api_origin, ready=True),
    }
    legacy = "mazao.davemusau.co.ke"
    if deployment == "Country" and nginx_dump:
        aliases = re.findall(rb"(?m)^[\t ]*server_name[\t ]+([^;#]+);", nginx_dump)
        if any(legacy.encode("ascii") in group.split() for group in aliases):
            health["legacyCountryAlias"] = probe(f"https://{legacy}/", legacy)
            health["legacyCountryAliasApi"] = probe(f"https://{legacy}/api/v1/health/ready", legacy, ready=True)
    for name, result in health.items():
        if not result["ok"]:
            warnings.append(f"The {name} route did not pass its local HTTP or HTTPS probe.")

    api_healthy = api.get("state") == "running" and api.get("health") == "healthy" and health["api"]["ok"]
    db_healthy = db.get("state") == "running" and db.get("health") == "healthy"
    if not api_healthy or not db_healthy:
        warnings.append("API or database container health check failed.")

    scripts = attempt(
        "Installed activation scripts could not be inventoried.",
        lambda: activation_scripts(root),
        [],
    )
    if not scripts:
        warnings.append("No regular installed activation scripts were found.")

    snapshot = {
        "schemaVersion": 1,
        "deployment": deployment,
        "capturedAtUtc": datetime.datetime.now(datetime.timezone.utc).isoformat().replace("+00:00", "Z"),
        "identity": spec,
        "api": {**api, "healthy": api_healthy, "hostBinding": f"127.0.0.1:{api_port}" if actual_api_binding else None},
        "database": {
            **db, "healthy": db_healthy, "name": database_name, "volumeName": volume_name,
            "volumeCreatedAt": volume_created_at, "systemIdentifier": system_identifier, "migrationLedger": ledger,
        },
        "static": static,
        "businessControls": business,
        "host": {
            "nginxConfigValid": bool(nginx_dump), "nginxConfigSha256": nginx_digest,
            "composeSha256": config_digest, "environmentSha256": env_digest,
            "diskAvailableBytes": disk_available, "health": health,
        },
        "containers": [{**container, "id": container["containerId"]} for container in containers],
        "projectContainers": [container for container in containers if container["project"] == project],
        "nginxSiteHashes": site_hashes,
        "activationScripts": scripts,
        "inspectionWarnings": warnings,
    }
    if warnings and not payload.get("allowUnhealthy", False):
        raise RuntimeError("; ".join(warnings))
    print(json.dumps(snapshot, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
