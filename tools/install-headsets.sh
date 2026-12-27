#!/usr/bin/env bash
# Build the game for one headset type and install it on every headset plugged in (or connected over Wi-Fi adb),
# to run without Core Launcher (the laptop path). Mac or Linux. The game's name and package come from game.json.
#
#   bash tools/install-headsets.sh pico              # Pico 4 Ultra Enterprise
#   bash tools/install-headsets.sh htc               # HTC Vive Focus 3 and Focus Vision
#
# Options:
#   --wifi IP        also install on a headset with Wi-Fi adb on (repeat for more headsets)
#   --apk FILE       skip the build and install this APK
#   --launch         start the game on each headset after installing (off by default)
#
# Needs Godot 4.7.2 with Android export set up once (docs/install-windows.md steps 2-4; the same packages on a
# Mac via brew) and adb. It never opens a window on this computer.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/game-info.sh"
PKG="$GAME_PKG"
TARGET="${1:-}"; shift || true
WIFI=(); APK=""; LAUNCH=0
while [ $# -gt 0 ]; do
	case "$1" in
		--wifi) WIFI+=("$2"); shift 2 ;;
		--apk) APK="$2"; shift 2 ;;
		--launch) LAUNCH=1; shift ;;
		*) echo "Unknown option: $1"; exit 2 ;;
	esac
done

case "$TARGET" in
	pico) PRESET="Pico 4 Ultra"; OUT="build/$APK_NAME.apk" ;;
	htc|focus) PRESET="HTC Vive Focus"; OUT="build/$APK_NAME-HTC.apk" ;;
	*) echo "Usage: bash tools/install-headsets.sh pico|htc [--wifi IP] [--apk FILE] [--launch]"
	   echo "  pico = Pico 4 Ultra Enterprise, htc = HTC Vive Focus 3 and Focus Vision"; exit 2 ;;
esac

find_tool() {  # first one that exists
	for c in "$@"; do
		[ -z "$c" ] && continue
		if command -v "$c" >/dev/null 2>&1; then command -v "$c"; return 0; fi
		[ -x "$c" ] && { echo "$c"; return 0; }
	done
	return 1
}

ADB="$(find_tool "${ADB:-}" adb "${ANDROID_HOME:-}/platform-tools/adb" "$HOME/Library/Android/sdk/platform-tools/adb" \
	/opt/homebrew/share/android-commandlinetools/platform-tools/adb /c/GameDev/tools/android-sdk/platform-tools/adb.exe)" \
	|| { echo "adb not found. Mac: brew install --cask android-platform-tools"; exit 1; }

if [ -z "$APK" ]; then
	GODOT_BIN="$(find_tool "${GODOTU:-}" "${GODOT:-}" godot godot4 /Applications/Godot.app/Contents/MacOS/Godot)" \
		|| { echo "Godot not found. Set GODOT=/path/to/Godot (4.7.2) or: brew install --cask godot"; exit 1; }
	cd "$ROOT"
	mkdir -p build
	if [ ! -d .godot ]; then
		echo "== First run: importing assets (a few minutes)"
		"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
	fi
	TPL=()
	[ -f android/build/build.gradle ] || TPL=(--install-android-build-template)
	rm -f "$OUT"
	echo "== Build stamp: $(bash tools/stamp-build.sh)"
	echo "== Building $PRESET -> $OUT"
	"$GODOT_BIN" --headless --path . ${TPL[@]+"${TPL[@]}"} --export-debug "$PRESET" "$OUT"
	[ -f "$OUT" ] || { echo "Build failed (no $OUT). Open Project > Export > $PRESET in the editor to read the error."; exit 1; }
	APK="$ROOT/$OUT"
fi

for ip in "${WIFI[@]+"${WIFI[@]}"}"; do
	case "$ip" in *:*) ;; *) ip="$ip:5555" ;; esac
	"$ADB" connect "$ip" || true
done

SERIALS=()
while read -r serial state _; do
	case "$state" in
		device) SERIALS+=("$serial") ;;
		unauthorized) echo "!! $serial: put the headset on and tap Allow on the USB debugging prompt, then run this again." ;;
		offline) echo "!! $serial is offline: unplug and replug it." ;;
	esac
done < <("$ADB" devices | tail -n +2)

[ ${#SERIALS[@]} -gt 0 ] || { echo "No headsets found. Plug them in (USB-C data cable) with developer mode on."; exit 1; }

FAILED=0
for s in "${SERIALS[@]}"; do
	model="$("$ADB" -s "$s" shell getprop ro.product.model 2>/dev/null | tr -d '\r')"
	echo "== Installing on $s ($model)"
	if "$ADB" -s "$s" install -r -d "$APK"; then   # -d: a Core Launcher build may have a higher version code
		[ $LAUNCH -eq 1 ] && "$ADB" -s "$s" shell monkey -p "$PKG" 1 >/dev/null 2>&1 || true
	else
		echo "!! Install failed on $s. If it says INSTALL_FAILED_UPDATE_INCOMPATIBLE, run: $ADB -s $s uninstall $PKG  and try again."
		FAILED=1
	fi
done
if [ "$PRESET" = "HTC Vive Focus" ]; then
	echo "== Done. On the headset: $GAME_TITLE is in the Library."
else
	echo "== Done. On the headset: Library > Unknown sources > $GAME_TITLE."
fi
exit $FAILED
