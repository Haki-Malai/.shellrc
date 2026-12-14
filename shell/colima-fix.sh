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

# Preserve standalone custom homes and autoheal's pinned external VM. Recheck
# directory approvals for interactive use, including a change made in another tab.
profile=default
start_args=(start)
if [[ $# -gt 0 || ( -z "${SHELLRC_COLIMA_VOLUME-}" &&
    ( "${DOTS_OS-}" = mac || "$OSTYPE" = darwin* ) &&
    ( -z "${COLIMA_HOME-}" || "$COLIMA_HOME" = "$HOME/.colima" ||
      "$COLIMA_HOME" = "${SHELLRC_COLIMA_EXTERNAL_VOLUME:-/Volumes/External}/colima" ) ) ]]; then
  _shellrc_colima_select "${1#--}"
  profile="$COLIMA_PROFILE"
  start_args+=(--activate=false --save-config=false)
elif [ -n "${SHELLRC_COLIMA_VOLUME-}" ]; then
  # Background recovery must not change the user's active Docker context.
  start_args+=(--activate=false --save-config=false)
fi
colima_home="${COLIMA_HOME:-$HOME/.colima}"
config="$colima_home/$profile/colima.yaml"

# Autoheal pins the verified external attachment across every mutating step.
require_storage() {
  if [ ! -r "$config" ] ||
     { [ -n "${SHELLRC_COLIMA_VOLUME:-}" ] && [ "$(colima_health_volume "$colima_home")" != "$SHELLRC_COLIMA_VOLUME" ]; }; then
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

colima_health_check "$colima_home" 5 "$profile" || exit 1
printf 'colima-fix: %s profile recovered; Docker is responding; supported published service checks passed\n' "$profile"
