#!/usr/bin/env bash
# Run only after passing CI artifacts and a verified off-host restore checkpoint.
# Usage: bash activate-release.sh <full-commit-sha> <api-zip-sha256> <pwa-tar-sha256>
set -Eeuo pipefail
umask 077
release=${1:?full commit SHA required}
api_hash=${2:?API artifact ZIP checksum required}
pwa_hash=${3:?PWA archive checksum required}
[[ $release =~ ^[a-f0-9]{40}$ && $api_hash =~ ^[a-f0-9]{64}$ && $pwa_hash =~ ^[a-f0-9]{64}$ ]]
cd /srv/mazao
image=ghcr.io/davemusau00/mazao-erp-v1/api:$release
api_zip=incoming/api-$release.zip
pwa_tar=incoming/pwa-$release.tar.gz
destination=/var/www/mazao/releases/$release
stage=/var/www/mazao/releases/.$release.staging
test -f .env && test -f compose.yml
grep -q '^MAZAO_API_IMAGE=' .env
verify_country_write_pause() {
  local marker_dir=/var/lib/mazao-country marker=/var/lib/mazao-country/release-write-pause
  [[ $(sudo -n stat -c '%u:%g:%a' "$marker_dir") == '0:0:755' ]]
  [[ $(sudo -n stat -c '%u:%g:%a' "$marker") == '0:0:644' ]]
  sudo -n test ! -L "$marker_dir" && sudo -n test -f "$marker" && sudo -n test ! -L "$marker"
  local domain ready_response paused_response
  for domain in country.mazaoyako.co.ke mazao.davemusau.co.ke; do
    ready_response=$(curl --connect-timeout 5 --max-time 12 --silent --show-error --resolve "$domain:443:127.0.0.1" \
      --output /dev/null --write-out '%{http_code}' "https://$domain/api/v1/health/ready")
    [[ $ready_response == 200 ]]
    paused_response=$(curl --connect-timeout 5 --max-time 12 --silent --show-error --include --request POST \
      --data-binary '{}' --resolve "$domain:443:127.0.0.1" --write-out $'\nMAZAO_HTTP_STATUS:%{http_code}' \
      "https://$domain/api/v1/commands")
    grep -Fqi 'retry-after: 900' <<< "$paused_response"
    grep -Fqi 'cache-control: no-store' <<< "$paused_response"
    grep -Fq '"code":"COUNTRY_MAINTENANCE"' <<< "$paused_response"
    grep -Eq '^MAZAO_HTTP_STATUS:503$' <<< "$paused_response"
  done
}
verify_country_write_pause
printf '%s  %s\n%s  %s\n' "$api_hash" "$api_zip" "$pwa_hash" "$pwa_tar" | sha256sum --check --strict
test "$(unzip -Z1 "$api_zip")" = 'mazao-api-image.tar'
# Never extract an absolute path, escaping path or link into the web root.
python3 - "$pwa_tar" <<'PY'
import sys, tarfile
from pathlib import PurePosixPath
with tarfile.open(sys.argv[1], 'r:gz') as archive:
    for member in archive.getmembers():
        path = PurePosixPath(member.name)
        if path.is_absolute() or '..' in path.parts or member.issym() or member.islnk() or not (member.isfile() or member.isdir()):
            raise SystemExit('Unsafe PWA archive entry')
PY
test ! -e "$destination" && test ! -e "$stage"
sudo -n nginx -t
mkdir -p "incoming/api-$release" backups
unzip -o "$api_zip" -d "incoming/api-$release"
docker load -i "incoming/api-$release/mazao-api-image.tar"
test "$(docker image inspect "$image" --format '{{index .Config.Labels "org.opencontainers.image.revision"}}')" = "$release"
verified_image_id=$(docker image inspect "$image" --format '{{.Id}}')
[[ $verified_image_id =~ ^sha256:[a-f0-9]{64}$ ]]
if [[ ${MAZAO_UPGRADE_ONLY:-0} == 1 ]]; then
  expected_images=" ${MAZAO_EXPECTED_API_IMAGES:?candidate API image IDs required} "
  [[ $expected_images == *" $verified_image_id "* ]]
  test "$(docker image inspect "$verified_image_id" --format '{{index .Config.Labels "org.opencontainers.image.revision"}}')" = "$release"
  test "$(docker image inspect "$verified_image_id" --format '{{json .RootFS.Layers}}')" = "${MAZAO_EXPECTED_API_ROOTFS:?candidate API root filesystem required}"
  test "$(docker image inspect "$verified_image_id" --format '{{.Os}}/{{.Architecture}}')" = linux/amd64
fi
sudo -n install -d -m 755 "$stage"
sudo -n tar -xzf "$pwa_tar" -C "$stage"
test -f "$stage/index.html"
sudo -n find "$stage" -type d -exec chmod 755 {} +
sudo -n find "$stage" -type f -exec chmod 644 {} +
sudo -n mv -T "$stage" "$destination"
cp .env "backups/env-before-$release"
chmod 600 "backups/env-before-$release"
previous_static=$(readlink /var/www/mazao/current)
[[ $previous_static == /var/www/mazao/releases/* ]]
printf '%s\n' "$previous_static" > "backups/pwa-before-$release"
compose() { docker compose --project-name mazao --env-file /srv/mazao/.env -f /srv/mazao/compose.yml "$@"; }
compose_pinned() {
  local api_id=$1
  shift
  local override
  printf -v override 'services:\n  api:\n    image: "%s"\n    pull_policy: never\n' "$api_id"
  compose -f - "$@" <<< "$override"
}
existing_db=$(compose ps --status running -q db)
test -n "$existing_db"
db_identity=$(docker inspect "$existing_db" --format '{{.Id}} {{.State.Health.Status}}')
[[ $db_identity == *' healthy' ]]
if [[ ${MAZAO_UPGRADE_ONLY:-0} == 1 ]]; then
  [[ $db_identity == "${MAZAO_EXPECTED_DB_CONTAINER:?database container ID required} healthy" ]]
fi
previous_image_id=$(docker inspect mazao-api-1 --format '{{.Image}}')
[[ $previous_image_id =~ ^sha256:[a-f0-9]{64}$ ]]
if [[ ${MAZAO_UPGRADE_ONLY:-0} == 1 ]]; then
  test "$previous_image_id" = "${MAZAO_EXPECTED_PREVIOUS_API_IMAGE:?prior API image ID required}"
fi
test "$(docker image inspect "$previous_image_id" --format '{{.Id}}')" = "$previous_image_id"
rollback() {
  trap - ERR
  if [[ ${MAZAO_UPGRADE_RECOVERY_MODE:-} == forward-recovery && ${migration_attempted:-0} == 1 ]]; then
    echo 'Migration was attempted. Keep writes paused and follow the rehearsed forward recovery.' >&2
    exit 1
  fi
  set +e
  echo 'Activation failed; restoring the previous Mazao API/static release without reversing migrations.' >&2
  rollback_api_status=1
  if cp "backups/env-before-$release" .env; then
    compose_pinned "$previous_image_id" up -d --no-deps --no-build --pull never --wait --wait-timeout 120 api
    rollback_api_status=$?
  fi
  rollback_static_status=0
  if [[ $(readlink /var/www/mazao/current) != "$previous_static" ]]; then
    sudo -n ln -s "$previous_static" /var/www/mazao/current.rollback &&
      sudo -n mv -Tf /var/www/mazao/current.rollback /var/www/mazao/current
    rollback_static_status=$?
  fi
  curl --retry 5 --retry-all-errors --retry-delay 1 --fail --silent --show-error http://127.0.0.1:4101/api/v1/health/ready
  rollback_ready_status=$?
  if [[ $rollback_api_status != 0 || $rollback_static_status != 0 || $rollback_ready_status != 0 ||
    $(docker inspect mazao-api-1 --format '{{.Image}}') != "$previous_image_id" ||
    $(readlink /var/www/mazao/current) != "$previous_static" ]]; then
    echo 'Rollback verification failed; inspect only the Mazao project before routing further traffic.' >&2
  else
    echo 'Previous Mazao API is ready and static release restored.' >&2
  fi
  exit 1
}
trap rollback ERR
sed -i "s|^MAZAO_API_IMAGE=.*|MAZAO_API_IMAGE=$image|" .env
compose config --quiet
test "$(compose config --format json | python3 -c 'import json,sys; print(json.load(sys.stdin)["services"]["api"]["image"])')" = "$image"
migration_attempted=1
compose_pinned "$verified_image_id" run -T --interactive=false --rm --no-deps --pull never api bun apps/api/src/migration.ts
compose_pinned "$verified_image_id" run -T --interactive=false --rm --no-deps --pull never api bun apps/api/src/migration.ts
compose_pinned "$verified_image_id" up -d --no-deps --no-build --pull never --wait --wait-timeout 120 api
test "$(docker inspect mazao-api-1 --format '{{.Image}}')" = "$verified_image_id"
curl --fail --silent --show-error http://127.0.0.1:4101/api/v1/health/ready
verify_country_write_pause
sudo -n ln -s "$destination" "/var/www/mazao/current.$release.next"
sudo -n mv -Tf "/var/www/mazao/current.$release.next" /var/www/mazao/current
probe_country() {
  local domain=$1
  curl --retry 5 --retry-all-errors --retry-delay 1 --resolve "$domain:443:127.0.0.1" --fail --silent --show-error "https://$domain/api/v1/health/ready"
}
probe_country country.mazaoyako.co.ke
nginx_config=$(sudo -n nginx -T 2>/dev/null)
if grep -Eq '^[[:space:]]*server_name[[:space:]].*mazao\.davemusau\.co\.ke([;[:space:]]|$)' <<< "$nginx_config"; then
  probe_country mazao.davemusau.co.ke
fi
sudo -n nginx -t
printf '%s\n' "$release" > release-sha
trap - ERR
if [[ ${MAZAO_UPGRADE_ONLY:-0} == 1 ]]; then
  printf 'MAZAO_VERIFIED_RUNTIME_IMAGE=%s\n' "$verified_image_id"
fi
printf '\nMazao release activated: %s\n' "$release"
