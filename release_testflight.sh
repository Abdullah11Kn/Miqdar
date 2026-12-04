#!/usr/bin/env bash
# ==============================================================================
# Miqdar - build the app for the App Store and upload it to TestFlight (ticket #51). Run on the Mac.
#   ./release_testflight.sh                 checks, build, key check, upload
#   ./release_testflight.sh --no-upload     everything but the upload (leaves the .ipa in mobile/build/ios/ipa)
#   ./release_testflight.sh --skip-tests    skip flutter test (analyze still runs)
#
# Needs: Xcode signed in with the paid Apple Developer team, and the app created once in App Store
# Connect with bundle id sa.edu.kfu.miqdarMobile (docs/TESTFLIGHT.md). The build carries the Supabase
# address and public key from .env and NEVER the Gemini key: food goes through Miqdar's server.
# The build number is the branch's commit count, so every new commit can be uploaded once.
# ==============================================================================
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_dir"
command -v flutter >/dev/null || export PATH="/opt/homebrew/bin:$HOME/development/flutter/bin:$PATH"
command -v flutter >/dev/null || { echo "[!] flutter is not installed or not on PATH."; exit 1; }
upload=1
tests=1
for arg in "$@"; do
  case "$arg" in
    --no-upload) upload=0 ;;
    --skip-tests) tests=0 ;;
    *) echo "Unknown option: $arg"; exit 1 ;;
  esac
done
pbxproj="mobile/ios/Runner.xcodeproj/project.pbxproj"

echo "[1/6] The paid Apple team"
paid="$(defaults export com.apple.dt.Xcode - 2>/dev/null | python3 -c '
import plistlib, sys
teams = plistlib.loads(sys.stdin.buffer.read()).get("IDEProvisioningTeamByIdentifier", {})
paid = sorted({t["teamID"]: t.get("teamName", "") for ts in teams.values() for t in ts
               if not t.get("isFreeProvisioningTeam")}.items())
for team_id, name in paid:
    print(f"{team_id}\t{name}")
' || true)"
if [[ -z "$paid" ]]; then
  echo "[!] Xcode knows only a free Personal Team, which cannot publish to TestFlight."
  echo "    When Apple's \"Welcome to the Apple Developer Program\" email has arrived: Xcode > Settings >"
  echo "    Accounts > your Apple ID > Sign Out, then Sign In, and run this again."
  exit 1
fi
if [[ "$(printf '%s\n' "$paid" | wc -l | tr -d ' ')" -gt 1 && -z "${MIQDAR_TEAM:-}" ]]; then
  echo "[!] Xcode has more than one paid team; choose one with MIQDAR_TEAM=<id>:"
  printf '    %s\n' "$paid"
  exit 1
fi
team="${MIQDAR_TEAM:-$(printf '%s\n' "$paid" | head -n 1 | cut -f 1)}"
echo "      $team $(printf '%s\n' "$paid" | grep "^$team" | cut -f 2)"
if grep "DEVELOPMENT_TEAM = " "$pbxproj" | grep -qv "DEVELOPMENT_TEAM = $team;"; then
  sed -i '' -E "s/DEVELOPMENT_TEAM = [A-Z0-9]+;/DEVELOPMENT_TEAM = $team;/" "$pbxproj"
  echo "      The Xcode project now signs with this team (commit $pbxproj)."
fi

echo "[2/6] Settings from .env"
read_env() { sed -n -E "s/^$1=[\"']?([^\"']*)[\"']?.*$/\1/p" .env 2>/dev/null | head -n 1; }
supabase_url="$(read_env SUPABASE_URL)"
supabase_key="$(read_env SUPABASE_PUBLISHABLE_KEY)"
gemini_key="$(read_env GEMINI_API_KEY)"
if [[ -z "$supabase_url" || -z "$supabase_key" ]]; then
  echo "[!] .env needs SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY: without them the app would need the Gemini key inside."
  exit 1
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
# No GEMINI_API_KEY and no scale address: visitors link to the scale over the internet.
printf '{"SUPABASE_URL":"%s","SUPABASE_PUBLISHABLE_KEY":"%s"}\n' "$supabase_url" "$supabase_key" > "$work/defines.json"
build_number="$(git rev-list --count HEAD)"
version="$(sed -n -E 's/^version: ([0-9.]+).*/\1/p' mobile/pubspec.yaml)"
echo "      Miqdar $version ($build_number), Supabase $supabase_url"

cd mobile
echo "[3/6] Checks"
flutter analyze --no-pub >/dev/null || { flutter analyze --no-pub | tail -20; echo "[!] flutter analyze found problems"; exit 1; }
if [[ $tests -eq 1 ]]; then
  flutter test --no-pub -r failures-only >/dev/null 2>&1 || { flutter test --no-pub -r failures-only 2>&1 | tail -30; echo "[!] Tests failed"; exit 1; }
fi
echo "      analyze$([[ $tests -eq 1 ]] && echo ", tests") passed"

echo "[4/6] Building (several minutes)"
rm -rf build/ios/archive build/ios/ipa
cat > "$work/export.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>export</string>
	<key>teamID</key><string>$team</string>
	<key>signingStyle</key><string>automatic</string>
	<key>uploadSymbols</key><true/>
	<key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
# Flutter writes the settings, then Xcode archives with -allowProvisioningUpdates so it can register the
# app and make the profiles itself, and so its own signing errors are shown (flutter build ipa hides them).
flutter build ios --release --config-only --no-pub --build-number="$build_number" \
  --dart-define-from-file="$work/defines.json" >/dev/null
archive="build/ios/archive/Runner.xcarchive"
if ! xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
      -destination 'generic/platform=iOS' -archivePath "$archive" archive -allowProvisioningUpdates \
      DEVELOPMENT_TEAM="$team" > "$work/archive.log" 2>&1; then
  grep -E "error: |\*\* ARCHIVE" "$work/archive.log" | sort -u | head -20
  if grep -q "Program License Agreement" "$work/archive.log"; then
    echo "[!] The team's account holder must accept Apple's new agreement: developer.apple.com > Account."
  fi
  echo "[!] The archive was not made."; exit 1
fi
[[ -d "$archive" ]] || { echo "[!] The archive was not made; see build/ios/archive."; exit 1; }
if [[ $upload -eq 0 ]]; then
  xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/export.plist" \
    -exportPath build/ios/ipa -allowProvisioningUpdates > "$work/export.log" 2>&1 \
    || { grep -E "error" "$work/export.log" | head -10; echo "[!] The .ipa could not be exported."; exit 1; }
fi

echo "[5/6] No key inside the app"
app_bin="$archive/Products/Applications/Runner.app"
if grep -rqa "AIza[0-9A-Za-z_-]\{30\}" "$app_bin"; then
  echo "[!] A Google-style key is inside the build. Not uploading."; exit 1
fi
if [[ -n "$gemini_key" && "$gemini_key" != "YOUR_API_KEY_HERE" ]] && grep -rqaF "$gemini_key" "$app_bin"; then
  echo "[!] The Gemini key from .env is inside the build. Not uploading."; exit 1
fi
grep -rqaF "$supabase_url" "$app_bin" || { echo "[!] The Supabase address is missing from the build."; exit 1; }
echo "      no Gemini key; Supabase address present"

if [[ $upload -eq 0 ]]; then
  echo "[6/6] Not uploading (--no-upload). Archive: mobile/$archive"
  exit 0
fi
echo "[6/6] Uploading to App Store Connect"
sed -e 's|<string>export</string>|<string>upload</string>|' "$work/export.plist" > "$work/upload.plist"
if ! xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/upload.plist" \
      -exportPath "$work/upload" -allowProvisioningUpdates 2>&1 | tee "$work/upload.log" | grep -E "error|EXPORT|Upload|uploaded" ; then
  :
fi
if grep -q "EXPORT SUCCEEDED\|Upload succeeded\|Uploaded" "$work/upload.log"; then
  echo ""
  echo "Uploaded Miqdar $version ($build_number). Apple processes it for 5 to 30 minutes, then it appears"
  echo "in App Store Connect > Miqdar > TestFlight. Next steps: docs/TESTFLIGHT.md."
else
  tail -n 25 "$work/upload.log"
  if grep -qi "no suitable application records\|app record" "$work/upload.log"; then
    echo "[!] The app does not exist in App Store Connect yet: create it first (docs/TESTFLIGHT.md, step 2)."
  fi
  echo "[!] The upload failed; see above."
  exit 1
fi
