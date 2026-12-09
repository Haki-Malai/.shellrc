alias nmr='sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder && networksetup -setdnsservers Wi-Fi 1.1.1.1 8.8.8.8'

if [ -d /Applications/Vorssaint.app ]; then
  sh "$DOTS_ROOT/desktop/macos/install-center-rows.sh" || :
fi
