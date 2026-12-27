#!/usr/bin/env bash
# Copies the frame rate samples off every connected headset into perf-samples/ in this project: the Core SDK's one
# line a second (user://core_perf/<date>.jsonl: frame times, late frames, head turns, GPU, what was drawn) and the
# game's scene marks beside them (<date>-scenes.jsonl, scripts/foundation/perf_marks.gd). Works on the builds
# tools/install-headsets.sh installs (debug builds). Nothing runs on this computer but adb.
#
#   bash tools/headset/pull-perf.sh                 # every headset adb can see (USB or Wi-Fi)
#   bash tools/headset/pull-perf.sh --wifi 192.168.1.158
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
source "$ROOT/tools/game-info.sh"
ADB="${ADB:-$(command -v adb || echo "${ANDROID_HOME:-/opt/homebrew/share/android-commandlinetools}/platform-tools/adb")}"
while [ $# -gt 0 ]; do
	case "$1" in
		--wifi) ip="$2"; case "$ip" in *:*) ;; *) ip="$ip:5555" ;; esac; "$ADB" connect "$ip" >/dev/null || true; shift 2 ;;
		*) echo "Unknown option: $1"; exit 2 ;;
	esac
done
mkdir -p "$ROOT/perf-samples"
FOUND=0
for s in $("$ADB" devices | awk 'NR>1 && $2=="device"{print $1}'); do
	model="$("$ADB" -s "$s" shell getprop ro.product.model | tr -d '\r' | tr ' ' '_')"
	files="$("$ADB" -s "$s" shell run-as "$GAME_PKG" ls files/core_perf 2>/dev/null | tr -d '\r' || true)"
	if [ -z "$files" ]; then
		echo "-- $s ($model): no samples yet (play for a minute first)"
		continue
	fi
	for f in $files; do
		out="$ROOT/perf-samples/${model}-${f}"
		"$ADB" -s "$s" exec-out run-as "$GAME_PKG" cat "files/core_perf/$f" > "$out"
		echo "== $s ($model): $(wc -l < "$out" | tr -d ' ') lines -> perf-samples/${model}-${f}"
		FOUND=1
	done
done
[ $FOUND -eq 1 ] || { echo "No samples found."; exit 1; }
