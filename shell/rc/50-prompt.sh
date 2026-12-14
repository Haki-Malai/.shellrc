# shell/rc/50-prompt.sh

# Check Docker in the background; keep failures visible between checks.
_shellrc_colima_cleanup() {
  if [ -n "${_SHELLRC_COLIMA_PID-}" ]; then
    kill "$_SHELLRC_COLIMA_PID" 2>/dev/null || true
  fi
  [ -z "${_SHELLRC_COLIMA_CACHE-}" ] || rm -rf -- "$_SHELLRC_COLIMA_CACHE"
  unset _SHELLRC_COLIMA_CACHE _SHELLRC_COLIMA_PID
}

# /** Probe Docker and retain the result even if the cache cannot be written.
#  * @param $1 Cache directory (empty disables persistence).
#  * @param $2 Selected Colima profile directory.
#  * @param $3 Cache generation.
#  * @returns Probe state through the prompt globals.
#  */
_shellrc_colima_worker() {
  local cache="$1" storage="$2" generation="$3" state=unavailable response
  if [ ! -d "$storage" ]; then
    state=unavailable
  elif ! command -v curl >/dev/null 2>&1; then
    state=unknown
  elif response="$(curl --noproxy '*' --silent --fail --max-time 1 --unix-socket "$storage/docker.sock" http://localhost/_ping)" && [ "$response" = OK ]; then
    if ! command -v jq >/dev/null 2>&1 || ! command -v nc >/dev/null 2>&1; then
      state=unknown
    elif response="$(curl --noproxy '*' --silent --fail --max-time 3 --unix-socket "$storage/docker.sock" http://localhost/containers/json)"; then
      if printf '%s' "$response" | bash "$DOTS_ROOT/shell/colima-health.sh" verify-once; then
        state=healthy
      fi
    fi
  fi
  case "$state" in
    healthy) _SHELLRC_COLIMA_COLOR=46; _SHELLRC_COLIMA_ICON='●' ;;
    unavailable) _SHELLRC_COLIMA_COLOR=196; _SHELLRC_COLIMA_ICON='●' ;;
    *) _SHELLRC_COLIMA_COLOR=244; _SHELLRC_COLIMA_ICON='?' ;;
  esac
  [ -n "$cache" ] || return 0
  printf '%s %s\n' "$SECONDS" "$state" >"$cache/result.$generation.tmp" &&
    mv -f -- "$cache/result.$generation.tmp" "$cache/result.$generation"
}

# /** Refresh status without waiting for Docker during startup or prompt rendering.
#  * @param $1 Optional --sync or --prompt mode.
#  * @returns Always succeeds without changing the preceding command's status.
#  */
_shellrc_colima_update() {
  [ -z "${ZSH_VERSION-}" ] || setopt local_options no_monitor no_notify
  if [ "${1-}" = --prompt ]; then
    if [ "${_SHELLRC_COLIMA_FIRST_PROMPT-}" = 1 ]; then
      _shellrc_colima_update --pending
      if [ "${_SHELLRC_COLIMA_READY-}" = 1 ]; then
        unset _SHELLRC_COLIMA_FIRST_PROMPT
        _SHELLRC_COLIMA_VISIBLE="$_SHELLRC_COLIMA_ICON"
      fi
    else
      _shellrc_colima_update --refresh
      [ "$_SHELLRC_COLIMA_COLOR" = 196 ] || unset _SHELLRC_COLIMA_VISIBLE
    fi
    return 0
  fi
  local storage="${COLIMA_HOME:-$HOME/.colima}/default" checked state fresh=0
  if [ "${COLIMA_PROFILE-}" = local ] && [ "${COLIMA_HOME-}" = "$HOME/.colima" ]; then
    storage="$COLIMA_HOME/local"
  fi
  _SHELLRC_COLIMA_COLOR=244
  _SHELLRC_COLIMA_ICON='?'
  unset _SHELLRC_COLIMA_VISIBLE _SHELLRC_COLIMA_READY
  if [ -z "${_SHELLRC_COLIMA_CACHE-}" ]; then
    _SHELLRC_COLIMA_CACHE="$(mktemp -d /tmp/shellrc-colima.XXXXXX)" || {
      [ "${1-}" != --sync ] || _shellrc_colima_worker '' "$storage" 0 >/dev/null 2>&1
      return 0
    }
    _SHELLRC_COLIMA_GENERATION=0
    _SHELLRC_COLIMA_LAST=-5
  fi
  if [ "${_SHELLRC_COLIMA_HOME-}" != "$storage" ]; then
    _SHELLRC_COLIMA_HOME="$storage"
    _SHELLRC_COLIMA_GENERATION=$(( ${_SHELLRC_COLIMA_GENERATION:-0} + 1 ))
    _SHELLRC_COLIMA_LAST=-5
  fi
  if [ -r "$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION" ]; then
    IFS=' ' read -r checked state <"$_SHELLRC_COLIMA_CACHE/result.$_SHELLRC_COLIMA_GENERATION"
    if [ "${1-}" = --pending ] || [ "${1-}" = --refresh ] || [ "$(( SECONDS - checked ))" -lt 5 ]; then
      case "$state" in
        healthy) _SHELLRC_COLIMA_COLOR=46; _SHELLRC_COLIMA_ICON='●'; fresh=1 ;;
        unavailable) _SHELLRC_COLIMA_COLOR=196; _SHELLRC_COLIMA_ICON='●'; fresh=1 ;;
        unknown) fresh=1 ;;
      esac
    fi
  fi
  [ "$fresh" -eq 0 ] || _SHELLRC_COLIMA_READY=1
  [ "$_SHELLRC_COLIMA_ICON" = '?' ] || _SHELLRC_COLIMA_VISIBLE="$_SHELLRC_COLIMA_ICON"
  # The startup result is shown once, even if the rest of startup took longer.
  if [ "${1-}" = --pending ] && [ "$fresh" -eq 1 ]; then
    return 0
  fi
  if [ "${1-}" = --sync ]; then
    if [ "$fresh" -eq 0 ]; then
      # An older asynchronous worker must not overwrite this result.
      _SHELLRC_COLIMA_GENERATION=$(( _SHELLRC_COLIMA_GENERATION + 1 ))
      _shellrc_colima_worker "$_SHELLRC_COLIMA_CACHE" "$storage" "$_SHELLRC_COLIMA_GENERATION" >/dev/null 2>&1 || true
      _SHELLRC_COLIMA_LAST=$SECONDS
    fi
    return 0
  fi
  if [ -n "${_SHELLRC_COLIMA_PID-}" ] && kill -0 "$_SHELLRC_COLIMA_PID" 2>/dev/null; then
    return 0
  fi
  if [ "$(( SECONDS - _SHELLRC_COLIMA_LAST ))" -ge 5 ]; then
    _SHELLRC_COLIMA_LAST=$SECONDS
    {
      if [ -n "${ZSH_VERSION-}" ]; then
        # Keep Zsh's detached-job syntax out of the shared Bash parser.
        eval '_shellrc_colima_worker "$_SHELLRC_COLIMA_CACHE" "$storage" "$_SHELLRC_COLIMA_GENERATION" >/dev/null 2>&1 &!'
      else
        _shellrc_colima_worker "$_SHELLRC_COLIMA_CACHE" "$storage" "$_SHELLRC_COLIMA_GENERATION" >/dev/null 2>&1 &
      fi
      _SHELLRC_COLIMA_PID=$!
      [ -n "${ZSH_VERSION-}" ] || disown "$_SHELLRC_COLIMA_PID" 2>/dev/null || true
    } >/dev/null 2>&1
  fi
  return 0
}

_shellrc_colima_prompt_tick() {
  _SHELLRC_PROMPT_EXIT_STATUS=$?
  _shellrc_colima_update --prompt
  return 0
}

# Shared LAN IP helper (cached)
_shellrc_lan_ip() {
  if [ -n "${_SHELLRC_LAN_IP_CACHE-}" ]; then
    printf '%s\n' "$_SHELLRC_LAN_IP_CACHE"
    return 0
  fi

  local ip=""
  case "${DOTS_OS:-}" in
    mac)
      if command -v ipconfig >/dev/null 2>&1; then
        ip=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)
      fi
      ;;
    linux)
      if command -v ip >/dev/null 2>&1; then
        ip=$(ip -4 addr show scope global 2>/dev/null | awk '/inet / { sub("/.*","",$2); print $2; exit }')
      fi
      if [ -z "$ip" ] && command -v hostname >/dev/null 2>&1; then
        ip=$(hostname -I 2>/dev/null | awk '{print $1}')
      fi
      ;;
  esac

  [ -n "$ip" ] || ip="127.0.0.1"
  _SHELLRC_LAN_IP_CACHE="$ip"
  printf '%s\n' "$_SHELLRC_LAN_IP_CACHE"
}

_shellrc_prompt_username() {
  if [ -n "${USER-}" ]; then
    printf '%s\n' "$USER"
  elif [ -n "${LOGNAME-}" ]; then
    printf '%s\n' "$LOGNAME"
  else
    id -un 2>/dev/null || printf '%s\n' "user"
  fi
}

_shellrc_prompt_user_hex() {
  local username hash
  username="${1:-$(_shellrc_prompt_username)}"
  hash=""

  if command -v sha256sum >/dev/null 2>&1; then
    hash="$(printf '%s' "$username" | sha256sum 2>/dev/null | awk '{print $1; exit}')"
  elif command -v shasum >/dev/null 2>&1; then
    hash="$(printf '%s' "$username" | shasum -a 256 2>/dev/null | awk '{print $1; exit}')"
  elif command -v cksum >/dev/null 2>&1; then
    hash="$(printf '%s' "$username" | cksum 2>/dev/null | awk '{printf "%08x%08x%08x\n", $1, ($1 * 1103515245 + 12345) % 4294967296, ($1 * 1664525 + 1013904223) % 4294967296; exit}')"
  fi

  [ -n "$hash" ] || hash="75736572"
  printf '%s\n' "$hash"
}

_shellrc_prompt_color_codes() {
  local username hash codes

  if [ "$#" -eq 0 ] && [ -n "${_SHELLRC_PROMPT_COLOR_CODES-}" ]; then
    printf '%s\n' "$_SHELLRC_PROMPT_COLOR_CODES"
    return 0
  fi

  username="${1:-$(_shellrc_prompt_username)}"
  hash="$(_shellrc_prompt_user_hex "$username")"
  hash="${hash}${hash}000000"
  codes="$((16 + (16#${hash:0:2} % 216))) $((16 + (16#${hash:2:2} % 216))) $((16 + (16#${hash:4:2} % 216)))"

  if [ "$#" -eq 0 ]; then
    _SHELLRC_PROMPT_COLOR_CODES="$codes"
  fi
  printf '%s\n' "$codes"
}

# ---------------------------
# zsh prompt (native, pretty)
# ---------------------------
if [ -n "${ZSH_VERSION-}" ]; then
  IFS= read -r -d '' _shellrc_zsh_prompt <<'ZSH' || :
emulate -L zsh
autoload -U colors && colors
setopt PROMPT_SUBST
setopt EXTENDED_GLOB

typeset -g _PY_VERSION_CACHE _NODE_VERSION_CACHE _NPM_VERSION_CACHE
autoload -Uz add-zsh-hook
add-zsh-hook zshexit _shellrc_colima_cleanup

_ip_mask() {
  local ip
  ip="$(_shellrc_lan_ip 2>/dev/null || print -r -- "127.0.0.1")"
  print -r -- "$ip"
}
_git_branch() { git rev-parse --abbrev-ref HEAD 2>/dev/null }
_venv_seg()   { [[ -n ${VIRTUAL_ENV-} ]] && print -rn -- "[%F{226}${VIRTUAL_ENV:t}%f]-"; }
_git_seg()    { local b; b="$(_git_branch)"; [[ -n $b ]] && print -rn -- "[%F{69}$b%f]-"; }
_py_seg() {
  emulate -L zsh
  setopt EXTENDED_GLOB
  local -a _py=( *.py(#qN) )
  (( ${#_py} )) || return
  if [[ -z ${_PY_VERSION_CACHE-} ]]; then
    _PY_VERSION_CACHE=$(python3 -V 2>/dev/null | awk '{print $2}')
  fi
  [[ -n $_PY_VERSION_CACHE ]] && print -rn -- "[%F{226}${_PY_VERSION_CACHE}%f]-"
}
_node_seg() {
  emulate -L zsh
  setopt EXTENDED_GLOB
  local -a _js=( *.js*(#qN) )
  (( ${#_js} )) || return
  if [[ -z ${_NODE_VERSION_CACHE-} ]]; then
    _NODE_VERSION_CACHE=$(node -v 2>/dev/null)
  fi
  [[ -n $_NODE_VERSION_CACHE ]] && print -rn -- "[%F{46}${_NODE_VERSION_CACHE}%f]-"
}
_npm_seg() {
  emulate -L zsh
  setopt EXTENDED_GLOB
  local -a _js=( *.js*(#qN) )
  (( ${#_js} )) || return
  if [[ -z ${_NPM_VERSION_CACHE-} ]]; then
    _NPM_VERSION_CACHE=$(npm -v 2>/dev/null)
  fi
  [[ -n $_NPM_VERSION_CACHE ]] && print -rn -- "[%F{167}${_NPM_VERSION_CACHE}%f]-"
}
_ip_seg()     { local color="${1:-196}"; print -rn -- "[%F{${color}}$(_ip_mask)%f]-"; }

__visible_len() {
  emulate -L zsh
  setopt EXTENDED_GLOB
  local expanded clean sgr=$'\e''\[[0-9;]#m'
  expanded=$(print -P -- "$1")
  clean=${expanded//${~sgr}/}
  if [[ $clean == *$'\e'* ]]; then
    # Retain support for other control sequences supplied by the terminal or user.
    clean=$(printf "%s" "$expanded" \
      | sed -E $'s/\x1B\\[[0-9;]*[ -\\/]*[@-~]//g; s/\x1B\\][^\a]*\a//g')
  fi
  print ${#clean}
}

: ${PROMPT_MAX:=$(( COLUMNS - 2 ))}

_build_prompt() {
  local previous_status="${1:-$?}"
  emulate -L zsh
  setopt EXTENDED_GLOB
  local -a prompt_colors
  local prompt_color_text
  prompt_color_text="$(_shellrc_prompt_color_codes)"
  prompt_colors=(${=prompt_color_text})
  local user_color="${prompt_colors[1]:-178}"
  local time_color="${prompt_colors[2]:-33}"
  local ip_color="${prompt_colors[3]:-196}"

  _shellrc_colima_update --prompt
  local error_segment=""
  (( previous_status == 0 )) || error_segment='%F{196}[✗]%f-'
  local colima_segment=""
  [[ -z ${_SHELLRC_COLIMA_VISIBLE-} ]] || colima_segment="[%F{${_SHELLRC_COLIMA_COLOR}}${_SHELLRC_COLIMA_VISIBLE}%f]-"
  local prefix="%F{250}┌%f${error_segment}$(_venv_seg)[%F{${user_color}}%n%f]-${colima_segment}[%F{${time_color}}%*%f]-"
  local suffix="[%F{70}%~%f]"
  local branch="$(_git_seg)" versions="" segment piece candidate first len plain npm_cli
  first="${prefix}${branch}${suffix}"
  len=$(__visible_len "$first")

  # Fit higher-priority segments first. A version manager can select a new
  # executable on any command, so probe each visible tool afresh on each redraw.
  for segment in py node npm ip; do
    (( len < PROMPT_MAX )) || break
    if [[ $segment == npm && -z ${_NPM_VERSION_CACHE-} ]] &&
       (( PROMPT_MAX - len < 3 && ! $+functions[npm] && ! $+aliases[npm] )); then
      npm_cli=${commands[npm]-}
      if [[ -n $npm_cli && ${npm_cli:A} == */npm/bin/npm-cli.js ]]; then
        # npm's version and the following IP both need at least their literal []-.
        # Let Zsh measure custom prompt escapes which might truncate that text.
        plain=${first//\%F\{[0-9]##\}/}
        plain=${plain//\%[fn~*]/}${_SHELLRC_LAN_IP_CACHE-}
        [[ $plain == *%* || $plain == *$'\e'* ]] || break
      fi
    fi
    if [[ $segment == ip ]]; then
      piece=$(_ip_seg "$ip_color")
      candidate="${prefix}${piece}${branch}${versions}${suffix}"
    else
      piece=$("_${segment}_seg")
      [[ -n $piece ]] || continue
      candidate="${prefix}${branch}${versions}${piece}${suffix}"
    fi
    len=$(__visible_len "$candidate")
    (( len <= PROMPT_MAX )) || break
    first=$candidate
    versions+=$piece
  done

  PROMPT="${first}"$'\n'"%F{250}└%f[%F{213}$%f]-%F{178}🐈%f "
}

precmd() {
  local previous_status=$?
  unset _PY_VERSION_CACHE 2>/dev/null || true
  PROMPT_MAX=${PROMPT_MAX:-$(( COLUMNS - 2 ))}
  _build_prompt "$previous_status"
}

# Use the active MacTahoe Konsole profile's ink colors for the shared prompt.
if [[ -n ${KONSOLE_VERSION-} && -n ${TTY-} &&
      ( ${SHELLRC_TAHOE_PROMPT-} == 1 || ${SHELLRC_TAHOE_PROMPT-} == "$TTY" ) ]]; then
  # Nested shells can reuse this tty. A different terminal must opt in itself.
  export SHELLRC_TAHOE_PROMPT="$TTY"
  _mactahoe_konsole_prompt_ink() {
    emulate -L zsh
    local source_color palette_color
    # Frame, errors, language versions, branch, directory, prompt and cat.
    # The last three are this user's green username, lavender clock and blue IP.
    for source_color palette_color in \
        250 8 244 8 196 red 226 yellow 69 blue 46 green 167 9 70 10 \
        213 magenta 178 11 47 green 103 13 75 12; do
      PROMPT=${PROMPT//"%F{$source_color}"/"%F{$palette_color}"}
    done
  }
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd _mactahoe_konsole_prompt_ink
fi

ZSH
  emulate zsh -c "$_shellrc_zsh_prompt"
  unset _shellrc_zsh_prompt
  _shellrc_colima_update
  _SHELLRC_COLIMA_FIRST_PROMPT=1
  return 0
fi

# ---------------------------
# bash prompt (original)
# ---------------------------
if [ -n "${BASH_VERSION-}" ]; then
  # Append cleanup to an existing exit trap without discarding its command.
  if [ "${_SHELLRC_COLIMA_TRAP_INSTALLED-}" != 1 ]; then
    colima_exit_trap="$(trap -p EXIT)"
    colima_exit_trap="${colima_exit_trap#trap -- }"
    colima_exit_trap="${colima_exit_trap% EXIT}"
    [ -z "$colima_exit_trap" ] || eval "colima_exit_trap=$colima_exit_trap"
    trap "$colima_exit_trap
_shellrc_colima_cleanup" EXIT
    _SHELLRC_COLIMA_TRAP_INSTALLED=1
  fi
  case ";${PROMPT_COMMAND-};" in
    *';_shellrc_colima_prompt_tick;'*) ;;
    *) PROMPT_COMMAND="_shellrc_colima_prompt_tick${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;;
  esac
  prompt_colors="$(_shellrc_prompt_color_codes)"
  prompt_user_color="${prompt_colors%% *}"
  prompt_colors_rest="${prompt_colors#* }"
  prompt_time_color="${prompt_colors_rest%% *}"
  prompt_ip_color="${prompt_colors_rest##* }"

  white="\[\e[0;37m\]"; color_red="\[\e[0;1;38;5;196m\]"
  lightGreen="\[\e[0;32m\]"
  usernameColor="\[\e[0;1;38;5;${prompt_user_color:-178}m\]"
  timeColor="\[\e[0;1;38;5;${prompt_time_color:-33}m\]"
  ipColor="\[\e[0;1;38;5;${prompt_ip_color:-196}m\]"
  npmRed="\[\e[0;1;38;5;167m\]"; nodeGreen="\[\e[0;1;32m\]"
  pythonYellow="\[\e[0;1;38;5;226m\]"; gitColor="\[\e[0;1;94m\]"
  firstLineChar=$white"\342\224\214"; secondLineChar="\342\224\224"; new_line="\n"; Xmark="\342\234\227"

  xMark='$([[ ${_SHELLRC_PROMPT_EXIT_STATUS:-$?} != 0 ]] && echo "['$color_red$Xmark$white']-")'
  usrPrompt="[\[\e[0;5;38;5;197m\]\$"$white"]-"
  [ ${EUID} != 0 ] && username="["$usernameColor"\u"$white"]-"
  colima='${_SHELLRC_COLIMA_VISIBLE+[}\[\e[38;5;${_SHELLRC_COLIMA_COLOR:-244}m\]${_SHELLRC_COLIMA_VISIBLE-}'$white'${_SHELLRC_COLIMA_VISIBLE+]-}'
  time="["$timeColor"\A"$white"]-"
  ip="[$ipColor$(_shellrc_lan_ip)$white]-"
  node='$(find -maxdepth 1 -type f -name "*.js*" 2>/dev/null | grep -q . && node -v | awk '"'"'{print"\033[0m['$nodeGreen'"$1"\033[0m]-"}'"'"')'$white
  npm='$(find -maxdepth 1 -type f -name "*.js*" 2>/dev/null | grep -q . && npm --loglevel=silent -v | awk '"'"'{print"\033[0m['$npmRed'"$1"\033[0m]-"}'"'"')'$white
  python='$(find -maxdepth 1 -type f -name "*.py" 2>/dev/null | grep -q . && python3 -V | awk '"'"'{print"\033[0m['$pythonYellow'"$2"\033[0m]-"}'"'"')'$white
  gitBranch='$(git branch 2>/dev/null | grep ^* | awk '"'"'{print"\033[0m['$gitColor'"$2"\033[0m]-"}'"'"')'$white
  workDir="["$lightGreen"\w"$white"]"
  virtualEnv='$([[ -n ${VIRTUAL_ENV-} ]] && echo -e "[${pythonYellow}${VIRTUAL_ENV##*/}${white}]-")'
  firstLine=$firstLineChar$xMark$virtualEnv$username$colima$time$ip$gitBranch$python$node$npm$workDir
  secondLine=$new_line$white$secondLineChar$usrPrompt"\[\e[0;33m\]🐈"$white
  PS1=$firstLine$secondLine
  _shellrc_colima_update
  _SHELLRC_COLIMA_FIRST_PROMPT=1
fi
