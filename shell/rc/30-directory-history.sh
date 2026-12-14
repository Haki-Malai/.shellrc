cd() {
  local previous_dir="$PWD"
  builtin cd "$@" || return $?
  lastDir="$previous_dir"
  if [ -n "${BASH_VERSION-}" ] && declare -F _shellrc_colima_select >/dev/null; then
    _shellrc_colima_select
  fi
}
