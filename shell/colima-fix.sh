#!/usr/bin/env bash

case "$#:${1-}" in
  0:|1:--local|1:--external) ;;
  1:--help)
    printf 'Usage: colima-fix [--local|--external|--help]\nRecover the selected Colima profile or override it for this run. Stop, force-stop, clean leftover SSH masters, start, then check Docker and published PostgreSQL/Valkey/LocalStack responses.\n'
    exit 0 ;;
  *)
    printf 'colima-fix: unsupported arguments; use --help\n' >&2
    exit 2 ;;
esac

trap 'exit 130' INT
trap 'exit 143' TERM
for dependency in colima curl jq nc ps; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    printf 'colima-fix: required command not found: %s\n' "$dependency" >&2
    exit 127
  fi
done

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)" || exit 1
. "$here/colima-health.sh" || exit 1
. "$here/colima-storage.sh" || exit 1

# Preserve standalone custom homes and recheck directory approvals for managed shells.
profile=default
start_args=(start)
if [[ $# -gt 0 || (
    ( "${DOTS_OS-}" = mac || "$OSTYPE" = darwin* ) &&
    ( -z "${COLIMA_HOME-}" || "$COLIMA_HOME" = "$HOME/.colima" ||
      "$COLIMA_HOME" = "${SHELLRC_COLIMA_EXTERNAL_VOLUME:-/Volumes/External}/colima" ) ) ]]; then
  _shellrc_colima_select "${1#--}"
  profile="$COLIMA_PROFILE"
  start_args+=(--activate=false --save-config=false)
fi
colima_home="${COLIMA_HOME:-$HOME/.colima}"
config="$colima_home/$profile/colima.yaml"

require_storage() {
  if [ ! -r "$config" ]; then
    printf 'colima-fix: %s profile storage/configuration unavailable: %s\n' "$profile" "$config" >&2
    exit 1
  fi
  _shellrc_colima_require_mount || exit 1
}

require_storage
printf 'colima-fix: stopping %s profile\n' "$profile"
colima --profile "$profile" stop || printf 'colima-fix: stop failed; continuing recovery\n' >&2
require_storage
printf 'colima-fix: force-stopping %s profile\n' "$profile"
colima --profile "$profile" stop --force || printf 'colima-fix: force-stop failed; continuing recovery\n' >&2
require_storage
printf 'colima-fix: cleaning leftover %s-profile SSH masters\n' "$profile"
colima_health_cleanup "$colima_home" "$profile" || exit 1
require_storage
printf 'colima-fix: starting %s profile\n' "$profile"
colima --profile "$profile" "${start_args[@]}" || exit $?

response=''
docker_healthy=0
for attempt in 1 2 3 4 5; do
  if response="$(curl --noproxy '*' --silent --show-error --fail --max-time 1 --unix-socket "$colima_home/$profile/docker.sock" http://localhost/_ping)" && [ "$response" = OK ]; then
    docker_healthy=1
    break
  fi
  [ "$attempt" -eq 5 ] || sleep 1
done
if [ "$docker_healthy" -ne 1 ]; then
  printf 'colima-fix: startup completed but Docker health check failed\n' >&2
  exit 1
fi
if ! containers="$(curl --noproxy '*' --silent --show-error --fail --max-time 3 --unix-socket "$colima_home/$profile/docker.sock" http://localhost/containers/json)"; then
  printf 'colima-fix: cannot inspect published container ports\n' >&2
  exit 1
fi
colima_health_verify <<<"$containers" || exit 1
printf 'colima-fix: %s profile recovered; Docker is responding; supported published service checks passed\n' "$profile"
