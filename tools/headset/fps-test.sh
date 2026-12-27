#!/usr/bin/env bash
# The headset frame rate test: one command that takes a real headset through every scene of the game and says,
# scene by scene, whether it held the 90 fps rule. Mac or Linux, with the headset on the same Wi-Fi as this laptop.
#
#   bash tools/headset/fps-test.sh pico --wifi 192.168.1.158              # a Pico 4 Ultra Enterprise
#   bash tools/headset/fps-test.sh htc --wifi 192.168.1.160               # an HTC Vive Focus 3 or Focus Vision
#   bash tools/headset/fps-test.sh pico --wifi IP1 --wifi IP2 --each=120 --report
#
# Options:
#   --wifi IP        a headset with Wi-Fi adb on (repeat for more); a headset on USB is found by itself
#   --each=SECONDS   how long the class stays in each scene (default 90)
#   --tour=a:60,b:120  pick the scenes and seconds yourself (scene ids from game.json)
#   --no-install     use the build already on the headset
#   --report         add the result to docs/headset-runs.md (newest first), then commit and push it
#
# What it does:
#   1. builds and installs the game on each headset (tools/install-headsets.sh), unless --no-install
#   2. starts this laptop as the class's laptop (tools/headset/tour.tscn), which waits for the headsets to join
#   3. starts the game on each headset, which finds the laptop by itself
#   4. moves the class through every scene in game.json, --each seconds each
#   5. copies the frame rate samples and the game's log off each headset and prints the result per scene
#      (tools/headset/perf_summary.py): PASS when the median is 85 fps or more and no frame was late while the head
#      turned
# Everything lands in headset-runs/<date-time>/ (not in Git). Exit code 0 when every scene passed.
#
# The headset has to be awake the whole time: wear it, or cover the sensor between the lenses (a folded tissue)
# so it doesn't go to sleep on the table. If headsets are shared, check nobody is in a session first. After a headset restarts, plug it in by USB and run `adb tcpip 5555` once,
# then --wifi works again.
set -uo pipefail
cd "$(dirname "$0")/../.."
ROOT="$(pwd)"
source tools/game-info.sh
PKG="$GAME_PKG"
TARGET="${1:-}"; shift || true
case "$TARGET" in
	pico|htc) ;;
	*) echo "Usage: bash tools/headset/fps-test.sh pico|htc [--wifi IP] [--each=SECONDS] [--tour=a:60,b:90] [--no-install] [--report]"; exit 2 ;;
esac
find_tool() {  # the first one that exists
	for c in "$@"; do
		[ -z "$c" ] && continue
		if command -v "$c" >/dev/null 2>&1; then command -v "$c"; return 0; fi
		[ -x "$c" ] && { echo "$c"; return 0; }
	done
	return 1
}
ADB="$(find_tool "${ADB:-}" adb "${ANDROID_HOME:-}/platform-tools/adb" "$HOME/Library/Android/sdk/platform-tools/adb" \
	/opt/homebrew/share/android-commandlinetools/platform-tools/adb)" || { echo "adb not found. Mac: brew install --cask android-platform-tools"; exit 1; }
GODOT_BIN="$(find_tool "${GODOTU:-}" "${GODOT:-}" godot godot4 /Applications/Godot.app/Contents/MacOS/Godot)" \
	|| { echo "Godot not found. Set GODOT=/path/to/Godot (4.7.2) or: brew install --cask godot"; exit 1; }
export ADB

WIFI=(); EACH=90; TOUR=""; INSTALL=1; REPORT=0
while [ $# -gt 0 ]; do
	case "$1" in
		--wifi) WIFI+=(--wifi "$2"); ip="$2"; case "$ip" in *:*) ;; *) ip="$ip:5555" ;; esac
		        "$ADB" connect "$ip" >/dev/null 2>&1 || true; shift 2 ;;
		--each=*) EACH="${1#--each=}"; shift ;;
		--tour=*) TOUR="${1#--tour=}"; shift ;;
		--no-install) INSTALL=0; shift ;;
		--report) REPORT=1; shift ;;
		*) echo "Unknown option: $1 (see the top of this file)"; exit 2 ;;
	esac
done
devices() { "$ADB" devices | awk 'NR>1 && $2=="device"{print $1}'; }
RUN="$ROOT/headset-runs/$(date '+%Y%m%d-%H%M')"
mkdir -p "$RUN"
START=$(date +%s)

echo "== 1/5 Install"
if [ $INSTALL -eq 1 ]; then
	bash tools/install-headsets.sh "$TARGET" ${WIFI[@]+"${WIFI[@]}"} 2>&1 | tee "$RUN/install.txt"
	[ "${PIPESTATUS[0]}" -eq 0 ] || { echo "The install failed, see $RUN/install.txt"; exit 1; }
else
	echo "   skipped (--no-install)"
fi
HEADSETS=$(devices | wc -l | tr -d ' ')
[ "$HEADSETS" -gt 0 ] || { echo "No headset found (adb devices is empty). Plug one in, or give --wifi IP."; exit 1; }

# how long the tour takes: every scene's seconds added up
if [ -n "$TOUR" ]; then
	TOUR_S=$(echo "$TOUR" | tr ',' '\n' | awk -F: -v e="$EACH" '{s += ($2 == "" ? e : $2)} END {print s}')
else
	SCENES=$(python3 -c 'import json; print(len(json.load(open("game.json"))["controls"]["scenes"]))')
	TOUR_S=$(( SCENES * EACH ))
fi

echo "== 2/5 This laptop as the class's laptop"
ARGS=(--role=server --expect="$HEADSETS" --each="$EACH")
[ -n "$TOUR" ] && ARGS+=(--tour="$TOUR")
"$GODOT_BIN" --path . res://tools/headset/tour.tscn -- "${ARGS[@]}" > "$RUN/laptop.txt" 2>&1 &
LAPTOP=$!
echo "   started (its log: $RUN/laptop.txt)"
sleep 8

echo "== 3/5 Start the game on $HEADSETS headset(s)"
LOGCATS=()
for s in $(devices); do
	n="$(echo "$s" | tr ':.' '__')"
	"$ADB" -s "$s" logcat -c >/dev/null 2>&1 || true
	"$ADB" -s "$s" logcat -G 16M >/dev/null 2>&1 || true
	# the game's log streamed to a file from the start, so a long run can't roll it over
	"$ADB" -s "$s" logcat -s godot:V > "$RUN/$n-game-log.txt" 2>/dev/null &
	LOGCATS+=($!)
	"$ADB" -s "$s" shell am force-stop "$PKG" >/dev/null 2>&1
	"$ADB" -s "$s" shell monkey -p "$PKG" 1 >/dev/null 2>&1 && echo "   started on $s"
done

echo "== 4/5 Going through the scenes (about $(( (TOUR_S + 59) / 60 )) minutes, after the headsets join)"
# the laptop quits by itself after the last scene; give up if it runs far past the time it should take
LIMIT=$(( TOUR_S + 300 ))
for ((t = 0; t < LIMIT; t += 5)); do
	kill -0 $LAPTOP 2>/dev/null || break
	sleep 5
	grep -h '^\[tour\]' "$RUN/laptop.txt" 2>/dev/null | tail -1 > "$RUN/.now"
	if ! cmp -s "$RUN/.now" "$RUN/.was" 2>/dev/null; then
		sed 's/^\[tour\]/  /' "$RUN/.now"
		cp "$RUN/.now" "$RUN/.was"
	fi
done
kill $LAPTOP 2>/dev/null || true
rm -f "$RUN/.now" "$RUN/.was"
grep -q '^\[tour\] done' "$RUN/laptop.txt" || echo "   The laptop side stopped before the last scene: see $RUN/laptop.txt"

echo "== 5/5 Collect"
sleep 2
for p in ${LOGCATS[@]+"${LOGCATS[@]}"}; do kill "$p" 2>/dev/null || true; done
bash tools/headset/pull-perf.sh | tee "$RUN/pull-perf.txt"
cp perf-samples/*.jsonl "$RUN/" 2>/dev/null || true
grep -h -E "SCRIPT ERROR|ERROR:" "$RUN"/*-game-log.txt "$RUN/laptop.txt" 2>/dev/null | sed -E "s/^.*(SCRIPT ERROR|ERROR:)/\1/" \
	| sort | uniq -c | sort -rn | head -10 > "$RUN/errors.txt"
grep -h "\[warmup\]" "$RUN"/*-game-log.txt 2>/dev/null | sed 's/^.*\[warmup\]/[warmup]/' > "$RUN/warmup.txt"

echo
echo "== Result ($RUN)"
python3 tools/headset/perf_summary.py "$RUN"/*.jsonl --since="$START" --tour="$RUN/laptop.txt" | tee "$RUN/summary.txt"
rc=${PIPESTATUS[0]}
[ -s "$RUN/warmup.txt" ] && { echo "Graphics warm-up on the headset:"; sed 's/^/  /' "$RUN/warmup.txt"; }
[ -s "$RUN/errors.txt" ] && { echo "Errors in the logs (how many, the line):"; cat "$RUN/errors.txt"; }
if [ $REPORT -eq 1 ]; then
	{
		echo
		echo "### $(date -u '+%Y-%m-%d %H:%M') UTC frame rate test ($HEADSETS $TARGET headset(s), version $GAME_VER)"
		echo "- Scenes: $(grep -h '^\[tour\] .* for ' "$RUN/laptop.txt" 2>/dev/null | awk '{print $2 " " $4 " s"}' | tr '\n' ';' | sed 's/;$//; s/;/, /g')"
		echo '```'
		cat "$RUN/summary.txt"
		echo '```'
		[ -s "$RUN/warmup.txt" ] && { echo "- Graphics warm-up:"; sed 's/^/  - /' "$RUN/warmup.txt"; }
		[ -s "$RUN/errors.txt" ] && { echo "- Errors in the logs:"; sed 's/^/  /' "$RUN/errors.txt"; }
	} > "$RUN/report.md"
	python3 - "$RUN/report.md" <<'PY'
import os, sys
p = "docs/headset-runs.md"
head = "# Headset frame rate runs\n\nNewest first. Written by `bash tools/headset/fps-test.sh ... --report`.\n"
s = open(p).read() if os.path.exists(p) else head
rep = open(sys.argv[1]).read().strip() + "\n\n"
i = s.find("\n###")
open(p, "w").write((s.rstrip("\n") + "\n\n" + rep) if i < 0 else (s[:i + 1] + rep + s[i + 1:]))
PY
	git add docs/headset-runs.md
	git commit -q -m "Headset frame rate test: $HEADSETS $TARGET headset(s), $(date '+%d %b %Y %H:%M')." \
		&& git pull -q --rebase origin main && git push -q origin main \
		&& echo "The result is in docs/headset-runs.md and pushed." || echo "The result is in $RUN/report.md; commit it by hand."
fi
exit $rc
