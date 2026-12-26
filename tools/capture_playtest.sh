#!/usr/bin/env bash
# Live multi-client playtest capture (real Go server + several Godot windows).
set -u
PIDS=""
GODOT="${GODOT_BIN:-$HOME/Applications/KINGDOM-WAR-LIVE/tools/Godot.app/Contents/MacOS/Godot}"
ART="${ART_DIR:?set ART_DIR}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT=18088
URL="http://127.0.0.1:$PORT"
cd "$ROOT/backend" && go build -o /tmp/galatama-cap-srv ./cmd/server || exit 1

start_server() {
  lsof -ti :$PORT | xargs kill -9 2>/dev/null
  SERVER_ADDR="127.0.0.1:$PORT" BITE_DELAY_SCALE="$1" JWT_SECRET=cap-secret /tmp/galatama-cap-srv >/tmp/cap_srv.log 2>&1 &
  SRV=$!
  for i in $(seq 1 40); do curl -sf $URL/healthz >/dev/null && return 0; sleep 0.25; done
  echo "server failed"; return 1
}
cli() { # profile name sit extra... -> background
  local prof=$1 name=$2 sit=$3; shift 3
  "$GODOT" --path "$ROOT/client" --resolution 1280x720 -- --server=$URL --profile=$prof \
    --autostart-online --pond=pond_jakarta_lele --name=$name --sit=$sit --gfx=2 "$@" >/tmp/cap_$prof.log 2>&1 &
  PIDS="$PIDS $!"
}

echo "== RUN 1: waiting HUD, bait table, hook close-up =="
start_server 2.2 || exit 1
cli c_budi BudiFishing 24 --auto-fish --cast-power=0.62 --quit-after=11
cli c_lel Lelouch 23 --auto-fish --cast-power=0.64 --screenshot="$ART/galatama_scene_c_waiting_hud.png" --quit-after=8
cli c_rac AnglerJKT 19 --scene-preview=bait --screenshot="$ART/galatama_scene_a_racik_umpan.png" --quit-after=7
cli c_hook LeleMania 15 --scene-preview=hook --screenshot="$ART/galatama_scene_hook_attachment.png" --quit-after=6.2
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null; sleep 0.8

echo "== RUN 2: cast arc + weigh-in =="
start_server 0.22 || exit 1
cli d_budi BudiFishing 24 --auto-fish --cast-power=0.22 --quit-after=11
cli d_lel Lelouch 23 --scene-preview=cast_arc --cast-power=0.78 --screenshot="$ART/galatama_scene_b_casting_arc.png" --quit-after=8
cli d_wei DimasStrike 21 --auto-fish --cast-power=0.22 --screenshot="$ART/galatama_lele_weighin_validation.png" --quit-after=7.4
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null
grep -h PLAYTEST_SCREENSHOT /tmp/cap_*.log
rm -f /tmp/galatama-cap-srv
