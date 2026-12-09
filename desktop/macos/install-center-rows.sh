#!/bin/sh
# Vorssaint runs script links without arguments. Give each row its own entry point.
set -eu
source_dir=$(dirname "$0")
dest="$HOME/.local/share/shellrc-window-layout"
if [ -x "$dest/top-center" ] && [ -x "$dest/bottom-center" ] &&
   [ "$dest/top-center" -nt "$source_dir/center-row.m" ] &&
   [ "$dest/top-center" -ef "$dest/bottom-center" ]; then
    exit 0
fi
mkdir -p "$dest"
build=$(mktemp -d "$dest/build.XXXXXX")
trap 'rm -rf "$build"' EXIT
TMPDIR="$build" /usr/bin/clang -fobjc-arc -O2 -framework AppKit -framework ApplicationServices \
    "$source_dir/center-row.m" -o "$build/top-center"
ln "$build/top-center" "$build/bottom-center"
mv -f "$build/top-center" "$dest/top-center"
mv -f "$build/bottom-center" "$dest/bottom-center"
