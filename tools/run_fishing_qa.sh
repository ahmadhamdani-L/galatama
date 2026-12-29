#!/bin/sh
# Use a separate Godot user:// for test catches, recipes and preferences.
set -eu
cd "$(dirname "$0")/.."
godot=${GODOT_BIN:-godot}
project=build/qa-mobile/client
mkdir -p "$project"
rsync -a client/project.godot client/assets client/scenes client/scripts client/shaders "$project/"
printf '[application]\nconfig/name="Galatama Fishing QA"\n' > "$project/override.cfg"
"$godot" --headless --path "$project" --import
"$godot" --headless --path "$project" --script ../../../tools/verify_all_upgrades_e2e.gd -- --profile=mobileqa
if [ "$#" -eq 0 ]; then
    set -- --headless
fi
"$godot" --path "$project" --rendering-method gl_compatibility --fixed-fps 60 \
    --audio-driver Dummy "$@" --script ../../../tools/verify_mobile_fishing.gd -- --profile=mobileqa --capture
