#!/usr/bin/env bash
# Shared by the other tools: reads the game's own names from game.json, so no tool has a game's name written in it.
# After `source tools/game-info.sh` (from the repo's top folder):
#   GAME_ID     ocean_explorers           (game.json "id")
#   GAME_TITLE  Ocean Explorers           (game.json "title")
#   GAME_PKG    com.example.oceanexplorers (game.json "package", the Android package name)
#   GAME_VER    0.1.0                     (game.json "version")
#   APK_NAME    OceanExplorers            (the title without spaces or symbols: build/OceanExplorers.apk)
# tools/new_game.py sets all of these for a new game.
_gi_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_gi_json="$_gi_root/game.json"
[ -f "$_gi_json" ] || { echo "game.json not found in $_gi_root"; return 1 2>/dev/null || exit 1; }
_gi_key() {  # a top-level text value of game.json
	local v=""
	if command -v python3 >/dev/null 2>&1; then
		v="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$_gi_json" "$1" 2>/dev/null || true)"
	fi
	# Without Python: the first "key": "value" in the file (game.json keeps id, title, package and version at the top).
	[ -n "$v" ] || v="$(sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" "$_gi_json" | head -1)"
	printf '%s' "$v"
}
GAME_ID="$(_gi_key id)"
GAME_TITLE="$(_gi_key title)"
GAME_PKG="$(_gi_key package)"
GAME_VER="$(_gi_key version)"
APK_NAME="$(printf '%s' "$GAME_TITLE" | sed 's/[^A-Za-z0-9]//g')"
[ -n "$APK_NAME" ] || APK_NAME="Game"
unset -f _gi_key; unset _gi_root _gi_json
