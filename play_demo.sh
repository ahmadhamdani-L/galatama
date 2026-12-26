#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GODOT_BIN="${GODOT_BIN:-}"

if [[ -z "$GODOT_BIN" ]]; then
  for candidate in \
    "/Applications/Godot.app/Contents/MacOS/Godot" \
    "$HOME/Applications/KINGDOM-WAR-LIVE/tools/Godot.app/Contents/MacOS/Godot" \
    "$HOME/Applications/GAMBIT/tools/Godot.app/Contents/MacOS/Godot" \
    "$(command -v godot 2>/dev/null || true)"; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then
      GODOT_BIN="$candidate"
      break
    fi
  done
fi

if [[ -z "$GODOT_BIN" ]]; then
  echo "ERROR: Godot 4 executable tidak ditemukan. Set GODOT_BIN=/path/to/Godot" >&2
  exit 1
fi

PORT="${GALATAMA_PORT:-8080}"
echo "==> Membangun & menjalankan Go Authoritative Server (Phases 1-8) di http://127.0.0.1:${PORT} ..."
cd "$ROOT_DIR/backend"
go build -o /tmp/galatama-demo-server ./cmd/server
SERVER_ADDR="127.0.0.1:${PORT}" /tmp/galatama-demo-server &
SRV_PID=$!

cleanup() {
  echo "==> Menghentikan server Galatama (PID $SRV_PID)..."
  kill "$SRV_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

sleep 1

echo "==> Membuka Klien Godot #1 (Pemancing 1)..."
"$GODOT_BIN" --path "$ROOT_DIR/client" --windowed --resolution 1120x680 --position 30,50 -- \
  --server="http://127.0.0.1:${PORT}" --profile=angler_1 &
P1=$!

echo "==> Membuka Klien Godot #2 (Pemancing 2)..."
"$GODOT_BIN" --path "$ROOT_DIR/client" --windowed --resolution 1120x680 --position 680,110 -- \
  --server="http://127.0.0.1:${PORT}" --profile=angler_2 &
P2=$!

echo "==> Kedua klien berjalan! Kontrol di dalam kolam:"
echo "    [WASD / D-Pad] Jalan | [E] Duduk/Berdiri Lapak #1-#50 | [R] Joran | [1-4] Emote"
echo "    [SPACE] Tahan Lempar Kail / Strike Sambaran / Tahan Gulung Reel | [Q/Z] Drag -/+ | [F] Serok Ikan!"
wait "$P1" "$P2" 2>/dev/null || true
