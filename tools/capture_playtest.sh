#!/usr/bin/env bash
# Live multi-client playtest capture (real Go server + several Godot windows).
set -u
PIDS=""
GODOT="${GODOT_BIN:-$HOME/Applications/KINGDOM-WAR-LIVE/tools/Godot.app/Contents/MacOS/Godot}"
ART="${ART_DIR:?set ART_DIR}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT=18088
URL="http://127.0.0.1:$PORT"
rm -f /tmp/cap_*.log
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
  sleep 0.38
}

echo "== RUN 1A: daytime waiting HUD (flush curb plates, Kocok, Siang pill), Modern Lobby & Visual Shop =="
start_server 2.2 || exit 1
cli c_budi BudiFishing 24 --auto-fish --cast-power=0.62 --quit-after=11
cli c_andi DimasStrike 22 --auto-fish --cast-power=0.55 --quit-after=11
cli c_lel Lelouch 23 --auto-fish --cast-power=0.64 --screenshot="$ART/galatama_scene_c_waiting_hud.png" --quit-after=8.4
cli c_shop PanjiPancing 17 --scene-preview=shop --screenshot="$ART/galatama_visual_shop_drawer.png" --quit-after=7.2
cli c_lob HendraJKT 0 --scene-preview=lobby --screenshot="$ART/galatama_modern_lobby.png" --quit-after=4.8
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null; sleep 0.8

echo "== RUN 1B: populated bait prep + Buku Resep Cepat & smooth separate-nail close-up hook attachment =="
start_server 2.2 || exit 1
cli c_rac AnglerJKT 19 --scene-preview=bait --screenshot="$ART/galatama_scene_a_racik_umpan.png" --quit-after=6.5
cli c_hook LeleMania 15 --scene-preview=hook --screenshot="$ART/galatama_scene_hook_attachment.png" --quit-after=3.55
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null; sleep 0.8

echo "== RUN 1C: Night Galatama Starlight Session (floodlights + glowing green phosphor Starlights) =="
start_server 2.4 || exit 1
cli n_budi BudiFishing 24 --time=night --auto-fish --cast-power=0.60 --quit-after=11
cli n_andi DimasStrike 22 --time=night --rig=glosor --auto-fish --cast-power=0.56 --quit-after=11
cli n_lel Lelouch 23 --time=night --auto-fish --cast-power=0.62 --screenshot="$ART/galatama_night_starlight_session.png" --quit-after=8.6
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null; sleep 0.8

echo "== RUN 2: cast arc + rig/stoper pills, thumb-drag & spool fight, crystal-clear Lele weigh-in, and Categories/Fishdex =="
start_server 0.22 || exit 1
cli d_budi BudiFishing 24 --auto-fish --cast-power=0.22 --quit-after=15
cli d_lel Lelouch 23 --scene-preview=cast_arc --cast-power=0.78 --screenshot="$ART/galatama_scene_b_casting_arc.png" --quit-after=8
cli d_fgt HendraBabon 20 --auto-fish --cast-power=0.82 --screenshot="$ART/galatama_tarik_ulur_fight.png" --quit-after=6.4
cli d_wei DimasStrike 21 --auto-fish --scene-preview=weighin --cast-power=0.22 --screenshot="$ART/galatama_lele_weighin_validation.png" --quit-after=17
cli d_cat KangAsep 18 --auto-fish --cast-power=0.24 --scene-preview=categories --screenshot="$ART/galatama_categories_podium.png" --quit-after=11.5
cli d_dex PanjiSubang 16 --auto-fish --cast-power=0.26 --scene-preview=fishdex --screenshot="$ART/galatama_fishdex_collection.png" --quit-after=12.0
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null; sleep 0.8

echo "== RUN 3: Dedicated 3D Species Verification (Patin Jambal & Bawal Merah at Weigh Station) =="
start_server 2.2 || exit 1
cli s_pat PatinHunter 21 --scene-preview=patin_weighin --screenshot="$ART/galatama_patin_jambal_weighin.png" --quit-after=4.6
cli s_baw BawalMaster 22 --scene-preview=bawal_weighin --screenshot="$ART/galatama_bawal_merah_weighin.png" --quit-after=4.6
wait $PIDS; PIDS=""
kill $SRV 2>/dev/null
grep -h PLAYTEST_SCREENSHOT /tmp/cap_*.log
rm -f /tmp/galatama-cap-srv
