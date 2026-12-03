#!/usr/bin/env bash
# ==============================================================================
# Miqdar - start the app on the iOS simulator, on your Mac.
#   ./run_simulator.sh                         connect to the scale on this Wi-Fi
#   ./run_simulator.sh http://127.0.0.1:8080   connect to a simulated scale on this Mac
#   ./run_simulator.sh https://xxx.trycloudflare.com    or the address on the scale screen
#
# Gemini goes through Miqdar's server, so this build carries no Gemini key (only a build without
# the Supabase settings in .env falls back to GEMINI_API_KEY).
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
scale_url="${1:-http://foodscale.local:8080}"
device="${MIQDAR_SIMULATOR:-iPhone 16 Pro}"


# A temp file keeps the key out of the process list
defines="$(mktemp)"
trap 'rm -f "$defines"' EXIT
chmod 600 "$defines"
# Miqdar accounts (Sign in with Apple): the project's address and its public key, both from .env
supabase_url="$(sed -n -E 's/^SUPABASE_URL=["'\'']?([^"'\'']*)["'\'']?.*$/\1/p' "$project_dir/.env" 2>/dev/null | head -n 1)"
supabase_key="$(sed -n -E 's/^SUPABASE_PUBLISHABLE_KEY=["'\'']?([^"'\'']*)["'\'']?.*$/\1/p' "$project_dir/.env" 2>/dev/null | head -n 1)"
# Gemini goes through Miqdar's server, which holds the key, so the app gets no key. Only a build
# without the Supabase settings falls back to the key in .env (it can be extracted from the build).
gemini_key=""
if [[ -z "$supabase_url" || -z "$supabase_key" ]]; then
  gemini_key="$(sed -n -E 's/^GEMINI_API_KEY=["'\'']?([^"'\'']*)["'\'']?.*$/\1/p' "$project_dir/.env" 2>/dev/null | head -n 1)"
  if [[ -z "$gemini_key" || "$gemini_key" == "YOUR_API_KEY_HERE" ]]; then
    echo "[!] Put SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in $project_dir/.env (or, without Supabase, GEMINI_API_KEY)"
    exit 1
  fi
  echo "[!] No Supabase settings in .env: this build carries the Gemini key. Keep it on your own devices."
fi
printf '{"GEMINI_API_KEY":"%s","MIQDAR_API_URL":"%s","SUPABASE_URL":"%s","SUPABASE_PUBLISHABLE_KEY":"%s"}\n' \
  "$gemini_key" "$scale_url" "$supabase_url" "$supabase_key" > "$defines"

# Thmanyah's licence keeps the fonts out of git
[[ -f "$project_dir/mobile/assets/fonts/thmanyah/thmanyah-sans-Regular.otf" ]] || "$project_dir/mobile/assets/fonts/install_thmanyah.sh"

xcrun simctl boot "$device" 2>/dev/null || true
open -a Simulator
cd "$project_dir/mobile"
flutter run -d "$device" --dart-define-from-file="$defines"
