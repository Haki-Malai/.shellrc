alias nmr='sudo systemctl restart NetworkManager'
alias webunblocker='sudo rm /etc/hosts && nmr'

# A warm tab verifies the layout without starting Python or contacting KDE.
_shellrc_plasma_auto() {
  local src state pkg cache before after tmp
  src="$DOTS_ROOT/desktop/plasma6"
  state="${XDG_STATE_HOME:-$HOME/.local/state}/shellrc-window-layout"
  pkg="${XDG_DATA_HOME:-$HOME/.local/share}/kwin/scripts/shellrc-window-layout"
  cache="$state/auto.sha256"
  set -- "$src/setup.py" "$src/layout.js" "$src/metadata.json" \
    "$DOTS_ROOT/shared/.config/vorssaint/settings.plist" "$state/state.json" \
    "$pkg/metadata.json" "$pkg/contents/code/main.js"
  before=
  if [ -f "$state/state.json" ] && before=$(sha256sum -- "$@" 2>/dev/null); then
    if [ -r "$cache" ] && [ "$before" = "$(<"$cache")" ]; then return 0; fi
  else
    before=
  fi

  python3 "$src/setup.py" auto || return
  # Cache only a successful check whose inputs and installed files stayed stable.
  [ -n "$before" ] && after=$(sha256sum -- "$@" 2>/dev/null) &&
    [ "$before" = "$after" ] || return 0
  tmp=$(mktemp "$state/.auto.XXXXXXXX") || return 0
  printf '%s\n' "$after" > "$tmp" && mv -f -- "$tmp" "$cache" || rm -f -- "$tmp"
}

case ":${XDG_CURRENT_DESKTOP-}:" in
  *:KDE:*)
    if [ "${KDE_SESSION_VERSION-}" = 6 ] && [ -z "${SSH_CONNECTION-}" ]; then
      _shellrc_plasma_auto || :
    fi
    ;;
esac
unset -f _shellrc_plasma_auto
