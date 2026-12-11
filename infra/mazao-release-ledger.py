"""Read the release migration manifest from Git objects, preserving CI checkout bytes."""
import hashlib
import json
import re
import subprocess
import sys

root, commit = sys.argv[1:]
if not re.fullmatch(r"[a-f0-9]{40}", commit):
    raise SystemExit("Invalid release commit.")

def git(*args):
    return subprocess.check_output(["git", "-C", root, *args])

runner = git("show", f"{commit}:apps/api/src/migration.ts").decode("utf8")
files = git("ls-tree", "--name-only", "-r", commit, "--", "apps/api/migrations").decode("utf8").splitlines()
versions = [path.rsplit("/", 1)[1][:-4] for path in files if path.endswith(".sql")]
registered = re.findall(r"['\"](\d{3}_[a-z0-9_]+)['\"]", runner.split("const migrationTarget", 1)[0])
if versions != registered or not versions or len({v[:3] for v in versions}) != len(versions):
    raise SystemExit("Migration files differ from the ordered versions registered in the runner.")
print(json.dumps([{"version": v, "checksum": hashlib.sha256(
    git("show", f"{commit}:apps/api/migrations/{v}.sql")).hexdigest()} for v in versions]))
