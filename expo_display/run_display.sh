#!/bin/bash
# Mac: builds the display if needed, keeps the Mac and its screens awake, and opens the display in Chrome.
# Drag the window to the vertical monitor, then click it (or press F) for full screen. Esc leaves full screen.
#   ./run_display.sh            film 1 (black, the pomegranate)
#   ./run_display.sh 2          film 2 (white, the banana and the biscuit)
#   ./run_display.sh both       both, one after the other
#   ./run_display.sh video      the film-quality videos, both, one after the other (the best for the expo)
#   add --rebuild to build again first (after changing src/)
set -e
cd "$(dirname "$0")"
PAGE=dist/Miqdar-Expo.html
REBUILD=0
for a in "$@"; do
  case "$a" in
    2) PAGE=dist/Miqdar-Expo-2.html ;;
    both) PAGE=dist/Miqdar-Expo-Both.html ;;
    video) PAGE=dist/Miqdar-Expo-Video.html ;;
    --rebuild) REBUILD=1 ;;
  esac
done
if [ ! -f "$PAGE" ] || [ "$REBUILD" = 1 ]; then
  [ -d node_modules ] || npm install --no-audit --no-fund
  node tools/build.mjs
fi
# Keep the display and the Mac awake for 12 hours (stops when the time is up or the Mac restarts).
pkill -f "caffeinate -dims -t 43200" 2>/dev/null || true
nohup caffeinate -dims -t 43200 >/dev/null 2>&1 &
URL="$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).resolve().as_uri())' "$PAGE")"
open -na "Google Chrome" --args --user-data-dir=/tmp/miqdar-expo-chrome --no-first-run --app="$URL"
echo "Opened. Drag the window to the vertical monitor, then click it (or press F)."
