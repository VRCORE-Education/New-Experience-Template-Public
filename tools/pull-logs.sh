#!/usr/bin/env bash
# After a headset test: copy every connected headset's own log (scripts/foundation/session_log.gd) onto this
# computer and print a short summary of each, so the test leaves evidence without anyone remembering to pull
# logcat in time. Mac or Linux. Guide: docs/headset-log.md.
#
#   bash tools/pull-logs.sh                     every headset plugged in by USB
#   bash tools/pull-logs.sh --wifi 192.168.1.158   also a headset with Wi-Fi adb on (repeat for more)
#   bash tools/pull-logs.sh --out DIR           somewhere else than headset-runs/<date>/ (gitignored)
#
# What it copies, per headset (debug builds, which install-headsets.sh and build-core.sh make, so `run-as` works):
#   files/session/session_*.log   the newest 12 launches: the build, scenes, errors, [fps] and [hitch] lines ...
#   files/logs/godot.log          the engine's full log of the last launch (everything printed)
#   files/pictures/*.png          pictures from the Play tab's Save pictures button (Pictures), into pictures/
# into headset-runs/<YYYY-MM-DD>/<model>-<serial>/. Exit 1 when no headset had any log.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/game-info.sh"
PKG="$GAME_PKG"
ADB="$(command -v adb || true)"
for c in "${ANDROID_HOME:-}/platform-tools/adb" "$HOME/Library/Android/sdk/platform-tools/adb" \
	/opt/homebrew/share/android-commandlinetools/platform-tools/adb "$HOME/Android/Sdk/platform-tools/adb"; do
	[ -n "$ADB" ] && break
	[ -x "$c" ] && ADB="$c"
done
[ -n "$ADB" ] || { echo "adb not found. Mac: brew install --cask android-platform-tools"; exit 1; }
OUT="$ROOT/headset-runs/$(date +%Y-%m-%d)"
while [ $# -gt 0 ]; do
	case "$1" in
		--wifi) ip="$2"; case "$ip" in *:*) ;; *) ip="$ip:5555" ;; esac; "$ADB" connect "$ip" >/dev/null 2>&1 || true; shift 2 ;;
		--out) OUT="$2"; shift 2 ;;
		*) echo "Unknown option: $1"; exit 2 ;;
	esac
done
mkdir -p "$OUT"
FOUND=0
for s in $("$ADB" devices | awk 'NR>1 && $2=="device"{print $1}'); do
	model="$("$ADB" -s "$s" shell getprop ro.product.model | tr -d '\r' | tr ' ' '_')"
	dest="$OUT/${model}-$(echo "$s" | tr ':.' '__')"
	mkdir -p "$dest"
	n=0
	for f in $("$ADB" -s "$s" shell run-as "$PKG" ls files/session 2>/dev/null | tr -d '\r'); do
		"$ADB" -s "$s" exec-out run-as "$PKG" cat "files/session/$f" > "$dest/$f" && n=$((n + 1))
	done
	"$ADB" -s "$s" exec-out run-as "$PKG" cat files/logs/godot.log > "$dest/godot.log" 2>/dev/null || true
	[ -s "$dest/godot.log" ] || rm -f "$dest/godot.log"
	pics=0
	for f in $("$ADB" -s "$s" shell run-as "$PKG" ls files/pictures 2>/dev/null | tr -d '\r' | grep '\.png$'); do
		mkdir -p "$dest/pictures"
		"$ADB" -s "$s" exec-out run-as "$PKG" cat "files/pictures/$f" > "$dest/pictures/$f" && pics=$((pics + 1))
	done
	[ $pics -gt 0 ] && echo "   $pics pictures -> ${dest#$ROOT/}/pictures"
	if ls "$dest"/session_*.log >/dev/null 2>&1; then
		FOUND=1
		echo "== $model ($s): $n logs -> ${dest#$ROOT/}"
		bash "$ROOT/tools/log-summary.sh" "$(ls "$dest"/session_*.log | sort | tail -1)" | sed 's/^/   /'
	else
		echo "-- $model ($s): no logs (the game has not run since it was installed, or it is a release build)"
		rmdir "$dest" 2>/dev/null || true
	fi
done
[ $FOUND -eq 1 ] || { echo "No headset logs found. Is a headset plugged in and awake (adb devices)?"; exit 1; }
