#!/usr/bin/env bash
# ==============================================================================
# Miqdar - run ON THE MAC once the scale and the Mac are on the same hotspot (ticket #52).
# One step: updates the Pi to this branch, gives the scale its Supabase login, restarts the scale
# on its touchscreen and checks that it is online for phones on any network.
#   ./put_scale_online.sh              finds the Pi at foodscale.local or 172.20.10.3
#   ./put_scale_online.sh 192.168.1.5  or at this address
#
# The scale's login is supabase/scale_miqdar-1.env on this Mac (ignored by git), made by
#   .venv/bin/python supabase/register_scale.py miqdar-1 --env supabase/scale_miqdar-1.env
# On the Pi it becomes ~/Miqdar/scale_cloud.env, which start_scale_app.sh reads.
# Safe to run again: it only pulls, reinstalls and restarts.
# ==============================================================================
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_dir"
branch="feature/scale-live-flow"
key="$HOME/.ssh/miqdar_pi_ed25519"
user="foodscale"

login="supabase/scale_miqdar-1.env"
if [[ ! -f "$login" ]]; then
  echo "[*] The scale has no Supabase login yet: registering miqdar-1"
  .venv/bin/python supabase/register_scale.py miqdar-1 --name "Miqdar scale" --env "$login"
fi

if [[ -n "$(git status --porcelain --untracked-files=no -- app.py cloud_bridge.py start_scale_app.sh install_pi_desktop.sh)" ]]; then
  echo "[!] The scale's files have changes not pushed to GitHub; the Pi would not get them. Commit and push first."
  exit 1
fi
git fetch -q origin "$branch" 2>/dev/null || true
if [[ "$(git rev-parse HEAD)" != "$(git rev-parse "origin/$branch" 2>/dev/null)" ]]; then
  echo "[!] This Mac's $branch is not what GitHub has; the Pi pulls from GitHub. Push (or pull) first."
  exit 1
fi

candidates=("$@")
[[ ${#candidates[@]} -gt 0 ]] || candidates=(foodscale.local 172.20.10.3)
host=""
for candidate in "${candidates[@]}"; do
  if nc -z -G 3 "$candidate" 22 2>/dev/null; then
    host="$candidate"
    break
  fi
done
if [[ -z "$host" ]]; then
  echo "[!] The Pi does not answer at: ${candidates[*]}"
  echo "    Check the Pi and this Mac are on the same hotspot, and the Pi has finished booting (about a minute)."
  echo "    If this Mac's apps are blocked from the local network: System Settings > Privacy & Security > Local Network."
  exit 1
fi
echo "[1/4] The Pi answers at $host"

ssh_pi=(ssh -4 -i "$key" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new
        -o ConnectTimeout=8 -o ServerAliveInterval=15 "$user@$host")

echo "[2/4] The scale's Supabase login"
"${ssh_pi[@]}" 'umask 077; cat > ~/Miqdar/scale_cloud.env' < "$login"

echo "[3/4] Updating the Pi and restarting the scale (about a minute)"
"${ssh_pi[@]}" "BRANCH=$branch bash -s" <<'REMOTE'
set -euo pipefail
cd ~/Miqdar
# The scale writes to its own copy of the food database; keep that change aside, not lost.
if ! git diff --quiet -- database/miqdar_nutrition.db; then
  git stash push -q -m "Pi database before put_scale_online $(date +%F)" -- database/miqdar_nutrition.db
fi
git fetch -q origin "$BRANCH"
git checkout -q "$BRANCH"
git merge -q --ff-only "origin/$BRANCH"
echo "      Pi code at $(git log -1 --format='%h %s')"
./install_pi_desktop.sh </dev/null | sed 's/^/      /'

# Stop the running scale without its "Press Enter" pause, then start it on the touchscreen again.
pkill -f "[s]tart_all.sh" 2>/dev/null || true
pkill -f "[a]pp.py --fullscreen" 2>/dev/null || true
pkill -f "[c]loud_bridge.py" 2>/dev/null || true
sleep 2
runtime="/run/user/$(id -u)"
wayland="$(cd "$runtime" 2>/dev/null && ls wayland-* 2>/dev/null | grep -v lock | head -n 1 || true)"
DISPLAY=:0 WAYLAND_DISPLAY="${wayland:-wayland-0}" XDG_RUNTIME_DIR="$runtime" \
  nohup setsid x-terminal-emulator -e bash -c 'cd ~/Miqdar && ./start_all.sh' >/dev/null 2>&1 &

for _ in $(seq 1 60); do
  if curl -fsS -m 2 http://127.0.0.1:8080/scale/cloud/state 2>/dev/null | grep -q '"code"'; then
    break
  fi
  sleep 1
done
REMOTE

echo "[4/4] Checking"
"${ssh_pi[@]}" 'bash -s' <<'REMOTE'
cd ~/Miqdar
live="$(curl -fsS -m 3 http://127.0.0.1:8080/scale/live 2>/dev/null || true)"
cloud="$(curl -fsS -m 3 http://127.0.0.1:8080/scale/cloud/state 2>/dev/null || true)"
python3 - "$live" "$cloud" <<'PY'
import json, sys
live = json.loads(sys.argv[1] or "null")
cloud = (json.loads(sys.argv[2] or "null") or {}).get("cloud")
if not live:
    print("[!] The scale app is not answering. Its window on the touchscreen says why; also /tmp/miqdar_start.log")
    sys.exit(1)
sensor = "ok" if live.get("sensor_ok") else f"FAULT ({live.get('sensor_error')})"
print(f"      Scale: {live.get('mode')} mode, sensor {sensor}, {live.get('live_weight_g')} g")
if live.get("mode") != "real":
    print("[!] The scale is simulating: the load cell or camera library did not load. See /tmp/miqdar_start.log")
if not cloud:
    print("[!] The scale runs, but is NOT online for other networks. Bridge log, last lines:")
    sys.exit(2)
code = cloud.get("code", "")
print(f"      Online through Supabase as {cloud.get('scale_id')}; phone linked: {'yes' if cloud.get('linked') else 'no'}")
print(f"      Code on the touchscreen: {cloud.get('scale_id')}  {code[:5]} {code[5:]}")
PY
status=$?
if [[ $status -eq 2 ]]; then
  tail -n 15 /tmp/miqdar_bridge.log 2>/dev/null | sed 's/^/        /'
fi
exit $status
REMOTE

echo ""
echo "Done. On your iPhone: open Miqdar > tap \"Tap to connect\" > Link a Scale > scan the QR on the scale"
echo "(on the scale: Link a Phone). After that the phone can leave the hotspot: any internet works."
