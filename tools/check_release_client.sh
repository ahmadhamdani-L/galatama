#!/usr/bin/env bash
# Run with the pinned Godot editor, using a fresh profile and a loopback Go server.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="$(command -v "${GODOT:-godot}")"
qa="$(mktemp -d)"
host="127.0.0.1:${QA_PORT:-58922}"
pid=""
cleanup() {
    if [[ -n "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" || true
    fi
    echo "QA logs in $qa"
}
trap cleanup EXIT
(cd backend && go build -o "$qa/server" ./cmd/server)
# Keep tests isolated from local saves, editor credentials and online services.
export HOME="$qa/home" XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache"
mkdir -p "$HOME/Library/Application Support" "$HOME/Library/Caches" "$HOME/Library/Preferences" "$qa/client"
cp -R client/{project.godot,assets,scenes,scripts,shaders} "$qa/client/"
printf '[application]\nconfig/name="Galatama QA"\n' > "$qa/client/override.cfg"
editor=("$godot" --headless --path "$qa/client")
"${editor[@]}" --import >"$qa/import.log" 2>&1 || { tail -80 "$qa/import.log"; exit 1; }
if grep -E 'SCRIPT ERROR|Parse Error|Failed to load' "$qa/import.log"; then exit 1; fi

run_test() {
    local script="$1" marker="$2" phase="${3:-}"
    local log="$qa/$script$phase.log"
    local opts=(--quit-after 3600)
    if [[ "$script" == verify_mobile_fishing ]]; then opts+=(--fixed-fps 60); fi
    if ! "${editor[@]}" "${opts[@]}" --script "$PWD/tools/$script.gd" \
        -- --server="http://$host" --profile=qa --phase="$phase" >"$log" 2>&1 ||
        grep -qE 'SCRIPT ERROR|Parse Error|FAIL|^ERROR:|ObjectDB instances leaked' "$log" || ! grep -F "$marker" "$log"; then
        tail -70 "$log"
        exit 1
    fi
}
run_test verify_p1_p2_audit P1_P2_AUDIT_SUMMARY
run_test verify_admob_placements ADMOB_VERIFY_SUMMARY
run_test verify_all_upgrades_e2e PASS_ALL_UPGRADES_E2E
run_test verify_mobile_fishing FISHING_QA
run_test verify_new_features NEW_FEATURES_QA
run_test verify_release_mobile RELEASE_MOBILE_QA
run_test verify_trophy_album TROPHY_ALBUM_QA

env -i PATH="$PATH" SERVER_ADDR="$host" APP_ENV=development "$qa/server" >"$qa/server.log" 2>&1 &
pid=$!
for _ in {1..60}; do
    if curl -fsS "http://$host/healthz" -o /dev/null 2>/dev/null; then break; fi
    sleep 0.2
done
kill -0 "$pid" || { tail "$qa/server.log"; exit 1; }
curl -fsS "http://$host/healthz" -o /dev/null
export HOME="$qa/guest" XDG_DATA_HOME="$qa/guest/data"
mkdir -p "$HOME/Library/Application Support" "$HOME/Library/Caches" "$HOME/Library/Preferences"
run_test verify_onboarding_tutorial ONBOARDING_TUTORIAL_SUMMARY first
run_test verify_onboarding_tutorial ONBOARDING_TUTORIAL_SUMMARY second
