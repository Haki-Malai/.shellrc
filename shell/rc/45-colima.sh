[ "${DOTS_OS-}" = mac ] || return 0
. "$DOTS_ROOT/shell/colima-storage.sh" || return 1

# Serialize edits between terminals and publish the complete list in one rename.
_shellrc_colima_edit() (
  local action="$1" dir="$2" file="$3" root entry
  umask 077
  if [ -d "$dir" ]; then
    root="$(realpath -- "$dir" && printf .)" || return 1
    root="${root%$'\n.'}"
  elif [ "$action" = revoke ] && [ "${dir#/}" != "$dir" ]; then
    # Allow removal of a deleted directory using its previously listed path.
    root="${dir%/}"
  else
    printf 'colima-local: not a directory: %s\n' "$dir" >&2
    return 1
  fi
  case "$root" in *$'\n'*) printf 'colima-local: directories cannot contain newlines\n' >&2; return 1 ;; esac

  mkdir -p "${file%/*}" || return 1
  mkdir "$file.lock" || return 1
  trap 'rm -f -- "$file.lock/list"; rmdir "$file.lock"' EXIT
  {
    if [ -f "$file" ]; then
      while IFS= read -r entry; do
        [ "$entry" = "$root" ] || printf '%s\n' "$entry" || return 1
      done <"$file" || return 1
    fi
    [ "$action" = revoke ] || printf '%s\n' "$root"
  } >"$file.lock/list" && mv -f -- "$file.lock/list" "$file"
)

# Apply the external mount guard to all Colima invocations, including first start.
colima() {
  _shellrc_colima_select
  _shellrc_colima_require_mount || return 1
  if [ "${1-}" = start ]; then
    command colima "$@" --activate=false
  else
    command colima "$@"
  fi
}

colima-local() {
  local file="$HOME/.config/shellrc/colima-local" health
  case "${1-}:$#" in
    allow:1|allow:2|revoke:1|revoke:2)
      _shellrc_colima_edit "$1" "${2-.}" "$file" || return 1
      _shellrc_colima_select ;;
    list:1)
      [ ! -f "$file" ] || cat -- "$file" ;;
    start:1)
      _shellrc_colima_select
      if [ "$COLIMA_PROFILE" != local ]; then
        printf 'colima-local: run colima-local allow in the project directory first\n' >&2
        return 1
      fi
      command colima --profile local start --activate=false ;;
    status:1)
      _shellrc_colima_select
      _shellrc_colima_update --sync
      case "$_SHELLRC_COLIMA_COLOR" in
        46) health=healthy ;; 196) health=unavailable ;; *) health=unknown ;;
      esac
      if [ "$COLIMA_PROFILE" = local ]; then printf 'Environment: local\n'
      else printf 'Environment: external\n'; fi
      printf 'Profile: %s\nDocker: %s\nHealth: %s\n' "$COLIMA_PROFILE" "$DOCKER_HOST" "$health"
      [ "$health" = healthy ] ;;
    --help:1|-h:1)
      printf 'Usage: colima-local {allow [directory]|revoke [directory]|list|start|status}\n' ;;
    *)
      printf 'colima-local: unsupported arguments, use --help\n' >&2
      return 2 ;;
  esac
}

# Change the exported environment before the next command, even in a compound
# command such as "cd project && pnpm dev:setup". Also pick up edits in other tabs.
if [ -n "${ZSH_VERSION-}" ]; then
  autoload -Uz add-zsh-hook
  add-zsh-hook chpwd _shellrc_colima_select
  _shellrc_colima_before_command() { _shellrc_colima_select; }
  add-zsh-hook preexec _shellrc_colima_before_command
else
  pushd() { builtin pushd "$@" && _shellrc_colima_select; }
  popd() { builtin popd "$@" && _shellrc_colima_select; }
  case ";${PROMPT_COMMAND-};" in
    *';_shellrc_colima_select;'*) ;;
    *) PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND;}_shellrc_colima_select" ;;
  esac
fi
_shellrc_colima_select
