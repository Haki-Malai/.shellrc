alias nmr='sudo systemctl restart NetworkManager'
alias webunblocker='sudo rm /etc/hosts && nmr'

# Apply the profile once available inside a Plasma 6 desktop session.
case ":${XDG_CURRENT_DESKTOP-}:" in
  *:KDE:*)
    if [ "${KDE_SESSION_VERSION-}" = 6 ] && [ -z "${SSH_CONNECTION-}" ]; then
      python3 "$DOTS_ROOT/desktop/plasma6/setup.py" auto || :
    fi
    ;;
esac
