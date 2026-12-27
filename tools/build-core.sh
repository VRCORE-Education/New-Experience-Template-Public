#!/usr/bin/env bash
# Builds what Core Launcher ships for Pico 4 Ultra Enterprise (HEADSET=htc: for HTC Vive Focus 3 and Focus Vision;
# HEADSET=all: both): the APK (the code, with no art) and the pack beside it (content.pck with the art and sound,
# and the lobby theme).
#
#   GODOT=/path/to/Godot bash tools/build-core.sh [output folder]   (build/core/)
#   HEADSET=htc GODOT=/path/to/Godot bash tools/build-core.sh       (build/core-htc/)
#   HEADSET=all GODOT=/path/to/Godot bash tools/build-core.sh       (both of the above)
#
# Output: <folder>/<Title>.apk (the title from game.json without spaces) and <folder>/pack/. Signed with the game's
# one key from C:\GameDev\signing-keys (tools/signing-key.sh), so a headset always takes it as an update.
# Bump version/code in the "Pico for Core Launcher" and "HTC for Core Launcher" presets and "version" in game.json
# together: a console only moves a headset on when the version changes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/game-info.sh"
if [ "${HEADSET:-pico}" = "all" ]; then
	[ $# -eq 0 ] || { echo "HEADSET=all always builds into build/core and build/core-htc"; exit 2; }
	HEADSET=pico bash "$0" && HEADSET=htc bash "$0"
	exit $?
fi
case "${HEADSET:-pico}" in
	pico) PRESET="Pico for Core Launcher"; DEF="$ROOT/build/core" ;;
	htc) PRESET="HTC for Core Launcher"; DEF="$ROOT/build/core-htc" ;;
	*) echo "HEADSET is pico, htc or all"; exit 2 ;;
esac
OUT="${1:-$DEF}"
GODOT_BIN="${GODOT:-godot}"
cd "$ROOT"
source "$ROOT/tools/signing-key.sh"   # the game's one signing key, checked (C:\GameDev\signing-keys)
mkdir -p "$OUT/pack/theme"

TPL=()
[ -f android/build/build.gradle ] || TPL=(--install-android-build-template)
echo "== Build stamp: $(bash tools/stamp-build.sh)"   # which build this is, for BuildInfo on the headset
"$GODOT_BIN" --headless --path . "${TPL[@]+"${TPL[@]}"}" --export-debug "$PRESET" "$OUT/$APK_NAME.apk"
"$GODOT_BIN" --headless --path . --export-pack "Pico pack" "$OUT/pack/content.pck"

# The lobby's theme: plain files beside the pack, which the launcher reads without running anything
# (Core-Launcher docs/protocol.md, "Lobby theme"). Every piece is optional.
# Put the game's logo at assets/theme/logo.png (and optional music at assets/theme/music.ogg) when it has one.
THEME='{'
SEP=''
if [ -f assets/theme/logo.png ]; then
	cp assets/theme/logo.png "$OUT/pack/theme/logo.png"
	THEME="$THEME"'"logo": "logo.png"'
	SEP=', '
fi
if [ -f assets/theme/music.ogg ]; then
	cp assets/theme/music.ogg "$OUT/pack/theme/music.ogg"
	THEME="$THEME$SEP"'"music": "music.ogg", "music_volume_db": -10'
fi
echo "$THEME}" > "$OUT/pack/theme/theme.json"

# The Library tile picture (store/README.md), for the Developer tab in Core Portal or a signed games list.
[ -f store/art.png ] && cp store/art.png "$OUT/art.png"
ls -la "$OUT/$APK_NAME.apk" "$OUT/pack/content.pck"
