# Shared by the macOS shell and the standalone recovery command.
# Read literal physical paths. A symlink out of an approved tree leaves it.
_shellrc_colima_approved() {
  local file="$HOME/.config/shellrc/colima-local" here root
  [ -s "$file" ] && [ -f "$file" ] && [ -r "$file" ] || return 1
  # Keep trailing newlines in the path from being stripped by command substitution.
  here="$(pwd -P && printf .)" || return 1
  here="${here%$'\n.'}"
  while IFS= read -r root; do
    case "$root" in /*) ;; *) continue ;; esac
    case "$here/" in "${root%/}/"*) return 0 ;; esac
  done <"$file"
  return 1
}

# An explicit target is for recovery only. Never change the global Docker context.
_shellrc_colima_select() {
  if [ "${1-}" = local ] || { [ -z "${1-}" ] && _shellrc_colima_approved; }; then
    export COLIMA_HOME="$HOME/.colima" COLIMA_PROFILE=local
  else
    export COLIMA_HOME="${SHELLRC_COLIMA_EXTERNAL_VOLUME:-/Volumes/External}/colima" COLIMA_PROFILE=default
  fi
  export LIMA_HOME="$COLIMA_HOME/_lima"
  export DOCKER_HOST="unix://$COLIMA_HOME/$COLIMA_PROFILE/docker.sock"
  unset DOCKER_CONTEXT
}

# A stale directory at the mount point must never receive VM data.
_shellrc_colima_require_mount() {
  local volume="${SHELLRC_COLIMA_EXTERNAL_VOLUME:-/Volumes/External}"
  [ "${COLIMA_HOME-}" = "$volume/colima" ] || return 0
  if [ ! -d "$volume" ] || ! mount | sed 's/^.* on //; s/ ([^()]*)$//' | command grep -Fx -- "$volume" >/dev/null; then
    printf 'External disk is not mounted at %s – refusing to run Colima.\n' "$volume" >&2
    return 1
  fi
}
