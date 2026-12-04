#!/bin/bash
# Mac: builds the display if needed, keeps the Mac and its screens awake, and opens the display in Chrome.
# Drag the window to the vertical monitor, then click it (or press F) for full screen. Esc leaves full screen.
#   ./run_display.sh            open it
#   ./run_display.sh --rebuild  build it again first (after changing src/)
set -e
cd "$(dirname "$0")"
if [ ! -f dist/Miqdar-Expo.html ] || [ "$1" = "--rebuild" ]; then
  [ -d node_modules ] || npm install --no-audit --no-fund
  node tools/build.mjs
fi
# Keep the display and the Mac awake for 12 hours (stops when the time is up or the Mac restarts).
pkill -f "caffeinate -dims -t 43200" 2>/dev/null || true
nohup caffeinate -dims -t 43200 >/dev/null 2>&1 &
URL="$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).resolve().as_uri())' dist/Miqdar-Expo.html)"
open -na "Google Chrome" --args --user-data-dir=/tmp/miqdar-expo-chrome --no-first-run --app="$URL"
echo "Opened. Drag the window to the vertical monitor, then click it (or press F)."
