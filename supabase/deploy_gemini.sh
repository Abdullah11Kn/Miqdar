#!/usr/bin/env bash
# Puts Miqdar's Gemini relay online (issue #45, ticket #50). Run it yourself, in Terminal, from the
# project folder:   ./supabase/deploy_gemini.sh
# 1. Stores GEMINI_API_KEY from .env as a secret of the Supabase project, through a private temp file
#    that is deleted at once, so the key is never printed or put on the command line.
# 2. Deploys supabase/functions/gemini. The Supabase CLI asks you to confirm each step.
# Run it again after changing the key in .env or the function's code.
set -euo pipefail
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

key="$(sed -n -E 's/^GEMINI_API_KEY=["'\'']?([^"'\'']*)["'\'']?.*$/\1/p' .env 2>/dev/null | head -n 1)"
if [[ -z "$key" || "$key" == "YOUR_API_KEY_HERE" ]]; then
  echo "[!] Put your Gemini key in .env as GEMINI_API_KEY=\"...\" first."
  exit 1
fi
secrets="$(mktemp)"
trap 'rm -f "$secrets"' EXIT
chmod 600 "$secrets"
printf 'GEMINI_API_KEY=%s\n' "$key" > "$secrets"

echo "[1/2] Storing the Gemini key on the server (not shown)"
npx --yes supabase@3.5.0 secrets set --env-file "$secrets"
echo "[2/2] Deploying the gemini function"
npx --yes supabase@3.5.0 functions deploy gemini --use-api --no-verify-jwt
echo "[*] Done. The app now asks Gemini through Miqdar's server."
