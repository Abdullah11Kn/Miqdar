#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$project_dir"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
elif [[ -f backend/.env ]]; then
  set -a
  # shellcheck disable=SC1091
  source backend/.env
  set +a
elif [[ -f "$HOME/.miqdar_env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$HOME/.miqdar_env"
  set +a
fi
# On the Pi: the scale's own Supabase login, copied here by put_scale_online.sh (never on the Mac,
# where .env holds the simulated scale's)
if [[ -f scale_cloud.env ]]; then
  set -a
  # shellcheck disable=SC1091
  source scale_cloud.env
  set +a
fi

export GEMINI_MODEL="${GEMINI_MODEL:-gemini-3.1-flash-lite-preview}"
export GEMINI_FALLBACK_MODELS="${GEMINI_FALLBACK_MODELS:-gemini-3-flash-preview,gemini-flash-latest}"
if [[ -n "${GEMINI_API_KEY:-}" ]]; then
  export MIQDAR_RECOGNITION_PROVIDER="${MIQDAR_RECOGNITION_PROVIDER:-gemini}"
fi

if [[ ! -f database/miqdar_nutrition.db ]]; then
  python3 database/scripts/build_database.py
fi

export PYTHONPATH="$project_dir/backend${PYTHONPATH:+:$PYTHONPATH}"
# The virtualenv made by install_pi_desktop.sh can see the apt-installed lgpio and picamera2.
python_cmd="python3"
if [[ -x .venv/bin/python ]]; then
  python_cmd=".venv/bin/python"
fi
# The cloud bridge lets a phone on any network use this scale, through Supabase (cloud_bridge.py).
# It starts only when .env holds the scale's Supabase login (supabase/register_scale.py), and stops
# with app.py: exec below keeps this PID, which the bridge watches. MIQDAR_CLOUD=0 turns it off.
port=8080
prev=""
for arg in "$@"; do
  [[ "$prev" == "--port" ]] && port="$arg"
  [[ "$arg" == "--mock" ]] && export MIQDAR_BRIDGE_ALLOW_SIMULATION=1
  prev="$arg"
done
if [[ -n "${MIQDAR_SCALE_ID:-}" && "${MIQDAR_CLOUD:-1}" != "0" && -f cloud_bridge.py ]]; then
  pkill -f "[c]loud_bridge.py --port $port" 2>/dev/null || true
  "$python_cmd" cloud_bridge.py --port "$port" --parent-pid $$ >>/tmp/miqdar_bridge.log 2>&1 &
  echo "[*] Cloud bridge on: phones can link from any network (log: /tmp/miqdar_bridge.log)"
fi

exec "$python_cmd" app.py "$@"
