#!/usr/bin/env bash
# Builds the game for a laptop, Windows and Mac, each as a folder that Core Launcher opens as the game's spectator window
# (docs/spectator.md). Any computer with Godot and its export templates can build both.
#
#   GODOT=/path/to/Godot bash tools/build-laptop.sh [output folder]   (build/laptop/)
#
# Upload them beside the headset build, with Core-Launcher's cmd/coreupload; the last lines printed are its options. Always with
# -server-spectator, never -server-window: a window Core Launcher takes for a game server holds each launch up by 45 seconds.
# config/game.cfg [laptop] only_watch=true makes these programs watch and nothing else, even opened by hand.
# The Mac app is signed "ad-hoc", which an Apple silicon Mac needs before it runs anything. It has no Apple Developer ID,
# so a copy someone downloads in a browser is stopped the first time (System Settings, Privacy & Security, Open Anyway).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/build/laptop}"
GODOT_BIN="${GODOT:-godot}"
cd "$ROOT"
source "$ROOT/tools/game-info.sh"
rm -rf "$OUT/windows" "$OUT/mac"
mkdir -p "$OUT/windows" "$OUT/mac"
echo "== Build stamp: $(bash tools/stamp-build.sh)"
"$GODOT_BIN" --headless --path . --export-release "Facilitator Windows" "$OUT/windows/$APK_NAME.exe"
"$GODOT_BIN" --headless --path . --export-release "Facilitator macOS" "$OUT/mac/app.zip"
(cd "$OUT/mac" && unzip -q app.zip && rm app.zip)
MAC_RUN="$(cd "$OUT/mac" && find . -path "*.app/Contents/MacOS/*" -type f | sed 's|^\./||')"
[ -f "$OUT/windows/$APK_NAME.exe" ] && [ -f "$OUT/mac/$MAC_RUN" ] || { echo "A build is missing: see above."; exit 1; }
du -sh "$OUT/windows" "$OUT/mac"
echo "coreupload options:"
echo "  -server \"windows=$OUT/windows\" -server \"mac=$OUT/mac\" -server-run \"mac=$MAC_RUN\" -server-spectator"
