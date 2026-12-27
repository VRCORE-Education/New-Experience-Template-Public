#!/usr/bin/env bash
# A few lines about one headset log (scripts/foundation/session_log.gd): which build, how long, the scenes,
# the errors, the hitches and the slowest frame rate seen. tools/pull-logs.sh prints it for each headset's newest log.
#   bash tools/log-summary.sh headset-runs/2026-11-24/A9210-1234/session_2026-11-24_15-02-11.log
f="${1:?which log file?}"
[ -f "$f" ] || { echo "no file $f"; exit 1; }
first="$(head -1 "$f")"
echo "build:    ${first#* \[build\] }"
start="$(head -1 "$f" | cut -c1-8)"; end="$(tail -1 "$f" | cut -c1-8)"
echo "time:     $start to $end UTC$(grep -q '\[session\] closed' "$f" || echo ' (no closing line: the game was stopped or crashed)')"
scenes="$(grep -o '\[scene\] .*' "$f" | cut -d' ' -f2 | paste -sd' ' -)"
echo "scenes:   ${scenes:-none}"
echo "errors:   $(grep -cE '^[0-9:]+ \[(script error|error|shader error)\] ' "$f")  warnings: $(grep -cE '^[0-9:]+ \[warning\] ' "$f")"
echo "hitches:  $(grep -c '\[hitch\]' "$f") (frames over 50 ms outside a fade)"
low="$(grep -o '\[fps\] [^:]*: [0-9]* fps' "$f" | awk '{sub(":", "", $2); print $(NF-1), $2}' | sort -n | head -1)"
[ -n "$low" ] && echo "lowest:   ${low%% *} fps in ${low#* }"
grep -E '^[0-9:]+ \[(script error|error|shader error)\] ' "$f" | head -3 | sed 's/^/  first errors: /'
exit 0
