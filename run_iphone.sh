#!/usr/bin/env bash
# ==============================================================================
# Miqdar - install the app on your own iPhone, on your Mac, to test what a simulator cannot:
# voice, the camera and reminders.
#   ./run_iphone.sh                         connect to the scale on this Wi-Fi
#   ./run_iphone.sh http://172.20.10.3:8080 or the address on the scale screen
#
# Gemini goes through Miqdar's server, so this build carries no Gemini key (only a build without
# the Supabase settings in .env falls back to GEMINI_API_KEY). A profile build keeps the test-only
# Skip button and still opens without the Mac attached.
# ==============================================================================
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
scale_url="${1:-http://foodscale.local:8080}"
device="${MIQDAR_IPHONE:-iphone A}"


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

# A free Personal Team cannot sign the Sign in with Apple capability. Until Xcode has the paid team,
# build without it for this run (the file is put back afterwards): everything else works, and
# Sign in with Apple says it failed.
entitlements="$project_dir/mobile/ios/Runner/Runner.entitlements"
team="$(grep -m 1 -o 'DEVELOPMENT_TEAM = [A-Z0-9]*' "$project_dir/mobile/ios/Runner.xcodeproj/project.pbxproj" | awk '{print $3}')"
free_team="$(defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c '
import plistlib, sys
team = sys.argv[1]
teams = plistlib.loads(sys.stdin.buffer.read()).get("IDEProvisioningTeamByIdentifier", {})
print(int(any(t.get("teamID") == team and t.get("isFreeProvisioningTeam") for ts in teams.values() for t in ts)))
' "$team" 2>/dev/null || echo 0)"
if [[ "$free_team" == "1" ]]; then
  cp "$entitlements" "$defines.entitlements"
  trap 'cp "$defines.entitlements" "$entitlements"; rm -f "$defines" "$defines.entitlements"' EXIT
  /usr/libexec/PlistBuddy -c "Delete :com.apple.developer.applesignin" "$entitlements"
  echo "[!] Team $team is a free Personal Team: this build has no Sign in with Apple. The rest works."
fi

cd "$project_dir/mobile"
flutter run --profile --no-resident -d "$device" --dart-define-from-file="$defines"
