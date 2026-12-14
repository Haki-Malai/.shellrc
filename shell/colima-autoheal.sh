#!/bin/bash
# A per-login launchd job and its CLI share the same checks and recovery lock.
set -eu -o pipefail
umask 077

usage() {
  printf '%s\n' 'Usage: colima-autoheal {enable|disable|status|check|logs}' \
    'Enable with an existing default Colima VM on a mounted external Mac volume.' \
    'Only a previously running VM with failed checks after reconnection is restarted.'
}

case "$#:${1-}" in
  1:-h|1:--help) usage; exit 0 ;;
  1:enable|1:disable|1:status|1:check|1:logs) ;;
  *) usage >&2; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] || { echo 'colima-autoheal: macOS is required' >&2; exit 1; }

here="$(cd -- "$(dirname -- "$0")" && pwd -P)"
. "$here/colima-health.sh"
label=local.shellrc.colima-autoheal
domain="gui/$UID"
plist="$HOME/Library/LaunchAgents/$label.plist"
state="$HOME/Library/Application Support/$label"
log="$state/recovery.log"
app="$state/Colima Autoheal.app"
agent="$app/Contents/MacOS/Colima Autoheal"
action="$1"

record() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >>"$log"
  printf '%s\n' "$*"
}

loaded() {
  launchctl print "$domain/$label" >/dev/null 2>&1
}

# A clean Lima stop removes ha.pid. Never arm from a leftover PID alone.
agent_pid() {
  local pid
  if [ -r "$LIMA_HOME/colima/ha.pid" ]; then
    pid="$(cat "$LIMA_HOME/colima/ha.pid")" || return 1
    if [[ "$pid" =~ ^[1-9][0-9]*$ ]]; then printf '%s' "$pid"; return; fi
  fi
  printf '%s' -
}

report_health() {
  if colima_health_check "$COLIMA_HOME" >/dev/null 2>&1; then
    echo 'Health: healthy'
  elif [ "$pid" = - ]; then
    echo 'Health: stopped'
  else
    echo 'Health: unhealthy'
    return 1
  fi
}

# Only a VM observed in this boot can qualify on a subsequent attachment.
save_watch() {
  local next="$boot $1 $2"
  [ "$next" != "$previous" ] || return 0
  printf '%s\n' "$next" >"$state/watch.tmp"
  mv -f "$state/watch.tmp" "$state/watch"
}

observe() {
  local pid
  pid="$(agent_pid)"
  if [ "$pid" != - ] && colima_health_ping "$COLIMA_HOME" 2>/dev/null; then
    save_watch "$volume" "$pid"
  else
    save_watch "$volume" -
  fi
}

# macOS can deny a bare launchd shell access even when Terminal has permission.
# Use a background-only app so access belongs to this job and survives logins.
build_agent() {
  local source="$here/../desktop/macos/colima-autoheal.m" info="$app/Contents/Info.plist"
  if [ "$agent" -nt "$source" ] &&
      [ "$(plutil -extract ShellrcScript raw "$info")" = "$here/colima-autoheal.sh" ]; then
    return
  fi
  mkdir -p "${agent%/*}"
  jq -n --arg id "$label" --arg script "$here/colima-autoheal.sh" '
    {CFBundleIdentifier:$id, CFBundleName:"Colima Autoheal", CFBundleExecutable:"Colima Autoheal",
     CFBundlePackageType:"APPL", LSBackgroundOnly:true, ShellrcScript:$script,
     NSRemovableVolumesUsageDescription:"Check the external Colima VM and repair it after an SSD reconnect."}
  ' | plutil -convert xml1 -o "$info" -
  TMPDIR="$state" /usr/bin/clang -fobjc-arc -O2 -framework Foundation "$source" -o "$agent"
  /usr/bin/codesign --force --sign - "$app"
}

install_agent() {
  local temp="$plist.tmp"
  mkdir -p "${plist%/*}"
  build_agent
  # Generate XML with a plist encoder so paths with spaces and '&' work.
  jq -n --arg label "$label" --arg agent "$agent" \
      --arg storage "$COLIMA_HOME" --arg uuid "${volume%:*}" \
      --arg path "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin" '
    {Label:$label, ProgramArguments:[$agent],
     EnvironmentVariables:{PATH:$path,COLIMA_HOME:$storage,SHELLRC_COLIMA_UUID:$uuid},
     RunAtLoad:true, StartOnMount:true, StartInterval:30, AbandonProcessGroup:true}
  ' | plutil -convert xml1 -o "$temp" -
  plutil -lint "$temp" >/dev/null
  if loaded; then launchctl bootout "$domain/$label"; fi
  rm -f "$state/blocked"
  mv -f "$temp" "$plist"
  if ! launchctl bootstrap "$domain" "$plist"; then
    rm -f "$plist"
    echo 'colima-autoheal: could not load LaunchAgent' >&2
    return 1
  fi
  record "Enabled for $COLIMA_HOME"
  if [[ "$(<"$state/watch")" == *" -" ]]; then
    echo 'Waiting for a running default profile with a responsive Docker socket'
  fi
}

save_result() {
  printf '%s %s\n' "$1" "$2" >"$state/last.tmp"
  mv -f "$state/last.tmp" "$state/last"
}

# Consume the reconnect before invoking colima-fix, including on failure or
# interruption. A new successful observation is required to arm another repair.
recover() {
  local now result rc=0
  now="$(date +%s)"
  save_watch "$volume" -
  save_result "$now" interrupted-or-running
  record 'Recovering default profile after external volume reconnection'
  SHELLRC_COLIMA_VOLUME="$volume" "$here/colima-fix.sh" 9>&- >>"$log" 2>&1 || rc=$?
  if [ "$rc" = 0 ]; then
    result=succeeded
    observe
  else
    result="failed (exit $rc)"
  fi
  save_result "$now" "$result"
  record "Recovery $result"
  return "$rc"
}

case "$action" in
  logs)
    if [ -f "$log" ]; then tail -n 100 "$log"; else echo 'No recovery logs yet'; fi
    exit 0 ;;
  status)
    if loaded; then
      echo 'Agent: enabled'
    elif [ -f "$plist" ]; then
      echo 'Agent: installed but unloaded'
    else
      echo 'Agent: disabled'
    fi
    if [ -f "$state/blocked" ]; then cat "$state/blocked"; fi
    if [ -f "$state/last" ]; then
      read -r last result <"$state/last"
      printf 'Last recovery: %s %s\n' "$(date -r "$last" '+%Y-%m-%d %H:%M:%S')" "$result"
    else
      echo 'Last recovery: never'
    fi ;;
  *)
    mkdir -p "$state"
    exec 9>>"$state/lock"
    lockf -st 0 9 || { echo 'colima-autoheal: check already in progress' >&2; exit 75; }
    if [ "$action" = disable ]; then
      if loaded; then launchctl bootout "$domain/$label"; fi
      rm -f "$plist" "$state/watch" "$state/blocked"
      rm -rf "$app"
      record 'Disabled'
      exit 0
    fi ;;
esac

for cmd in colima curl jq nc ps diskutil plutil; do
  command -v "$cmd" >/dev/null || { echo "colima-autoheal: required command not found: $cmd" >&2; exit 127; }
done

expected=''
if [ "$action" != enable ] && [ -f "$plist" ]; then
  COLIMA_HOME="$(plutil -extract EnvironmentVariables.COLIMA_HOME raw "$plist")"
  expected="$(plutil -extract EnvironmentVariables.SHELLRC_COLIMA_UUID raw "$plist")"
  [ -n "$expected" ] || exit 1
else
  COLIMA_HOME="$(cd -- "${COLIMA_HOME:-$HOME/.colima}" 2>/dev/null && pwd -P)" || {
    echo 'colima-autoheal: external Colima home unavailable' >&2; exit 1
  }
fi
export COLIMA_HOME LIMA_HOME="$COLIMA_HOME/_lima"
export DOCKER_HOST="unix://$COLIMA_HOME/default/docker.sock" COLIMA_PROFILE=default
unset DOCKER_CONTEXT
previous=''
if [ -r "$state/watch" ]; then previous="$(<"$state/watch")"; fi
read -r prior_boot prior_volume prior_pid <<<"$previous" || :
boot="$(sysctl -n kern.bootsessionuuid)"
[ -n "$boot" ] || exit 1

# A metadata check alone succeeds even when macOS denies the actual open.
config="$COLIMA_HOME/default/colima.yaml"
if [ -f "$config" ] && ! ( : <"$config" ) 2>/dev/null; then
  message="Cannot read $config. Check Removable Volumes access for Colima Autoheal."
  if [ -n "${SHELLRC_COLIMA_UUID:-}" ] && [ ! -f "$state/blocked" ]; then
    echo "$message" >"$state/blocked"
    record "$message"
  fi
  echo "$message" >&2
  exit 1
fi

if ! volume="$(colima_health_volume "$COLIMA_HOME" 2>/dev/null)" ||
   { [ -n "$expected" ] && [ "${volume%:*}" != "$expected" ]; }; then
  if [ "$action" = check ] && [ -n "$expected" ] && [ ! -d "$COLIMA_HOME" ] &&
      [ "$prior_boot" = "$boot" ] && [ "$prior_volume" != absent ]; then
    save_watch absent "$prior_pid"
    record 'External volume disconnected'
  fi
  echo "Storage unavailable: expected existing default VM on a writable external volume at $COLIMA_HOME" >&2
  exit 1
fi

if [ -n "${SHELLRC_COLIMA_UUID:-}" ] && [ -f "$state/blocked" ]; then
  rm -f "$state/blocked"
  record 'Background access restored'
fi
if [ "$action" = enable ]; then
  observe
  install_agent
  exit 0
fi

pid="$(agent_pid)"
if [ "$action" = status ] || [ -z "$expected" ]; then
  report_health
  [ ! -f "$state/blocked" ] || exit 1
  exit 0
fi

if [ "$prior_boot" != "$boot" ] || [ "$pid" = - ] || [ "$pid" != "$prior_pid" ]; then
  # First observation, clean stop, or a new VM. Never restart on these paths.
  observe
elif [ "$prior_volume" != "$volume" ]; then
  if ! colima_health_check "$COLIMA_HOME" >/dev/null 2>&1; then
    if [ -f "$state/last" ]; then
      read -r last result <"$state/last"
      if (( $(date +%s) - last < 300 )); then
        echo 'Recovery deferred during five-minute cooldown'
        exit 1
      fi
    fi
    sleep 5
    [ "$(colima_health_volume "$COLIMA_HOME")" = "$volume" ] || exit 1
    [ "$(agent_pid)" = "$pid" ] || { observe; echo 'VM changed or stopped'; exit 0; }
    if ! colima_health_check "$COLIMA_HOME" >>"$log" 2>&1; then
      [ "$(agent_pid)" = "$pid" ] || exit 1
      recover
      exit 0
    fi
  fi
  save_watch "$volume" "$pid"
  record 'Healthy after reconnection'
  exit 0
fi

# Periodic launchd ticks only track the VM lifecycle. An explicit check also
# reports live service health, but cannot turn an ordinary failure into a replug.
if [ -z "${SHELLRC_COLIMA_UUID:-}" ]; then
  report_health
fi
