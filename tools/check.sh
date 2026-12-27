#!/usr/bin/env bash
# Every headless test, one PASS or FAIL line each. Run before every push.
#   bash tools/check.sh            (GODOT=/path/to/Godot if it isn't on PATH as godot)
# Logs: build/check/<test>.txt
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOTU:-${GODOT:-godot}}"
cd "$ROOT"
mkdir -p build/check
[ -d .godot ] || "$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
FAIL=0
run() {   # name, then the Godot arguments
	local name="$1"; shift
	if timeout 300 "$GODOT_BIN" --headless --path . "$@" > "build/check/$name.txt" 2>&1 && ! grep -q "SCRIPT ERROR" "build/check/$name.txt"; then
		echo "PASS  $name"
	else
		echo "FAIL  $name  (build/check/$name.txt)"
		FAIL=1
	fi
}
for t in tests/test_*.gd; do
	[ -f "$t" ] || continue
	run "$(basename "$t" .gd)" -s "res://$t"
done
# The whole game for a few seconds, as a laptop with simulated students: every script loads and runs.
run game_local -- --role=local --bots=12 --space=room --quit-after=8
# And on the smallest floor, a 6 x 6 m room.
run game_small -- --role=local --bots=12 --play-area=small --quit-after=8
# A simulated student under Core Launcher, offline: the Sim, the group log loop and the bot run.
[ -f scenes/bot.tscn ] && run bot_offline res://scenes/bot.tscn -- --quit-after=5
# The Journey kit (docs/journey.md): the game's own, or its small example, as a whole class on a laptop and as a simulated
# student under Core Launcher; then every place looked over and every activity played to its finish.
run game_journey -- --role=local --bots=12 --space=room --quit-after=8 --journey
[ -f scenes/bot.tscn ] && run bot_journey res://scenes/bot.tscn -- --quit-after=5 --journey
run journey_check -s res://tools/journey_check.gd
grep -q "^journey_check: 0 mistakes" build/check/journey_check.txt || { echo "FAIL  journey_check found mistakes:"; grep "^  " build/check/journey_check.txt | head -20; FAIL=1; }
# Every Synty file the game uses is in Git, so a teammate without the full pack gets a working game.
run synty_used -s res://tools/synty_used.gd -- --check
# The voice recording tools on a made-up game (no API calls), and the game's own lines: none broken, and the list
# and approval page (docs/voice-approval.md) up to date.
for t in tests/test_*.py; do
	[ -f "$t" ] || continue
	n="$(basename "$t" .py)"
	if python3 "$t" > "build/check/$n.txt" 2>&1; then echo "PASS  $n"; else echo "FAIL  $n  (build/check/$n.txt)"; FAIL=1; fi
done
if python3 tools/voice_lines.py --check > build/check/voice_lines.txt 2>&1; then echo "PASS  voice_lines"; else echo "FAIL  voice_lines  (build/check/voice_lines.txt)"; FAIL=1; fi
# The sound effects plan (assets/sfx/plan.json, for tools/make_sfx.py) reads: no API calls.
if python3 tools/make_sfx.py --check > build/check/sfx_plan.txt 2>&1; then echo "PASS  sfx_plan"; else echo "FAIL  sfx_plan  (build/check/sfx_plan.txt)"; FAIL=1; fi
# The experience's own text guidelines (docs/text-guidelines.md) match its text style (config/text_style.cfg), and
# the words students see keep its rules: names spelled right, no leave-out words, long dashes or emoji.
if python3 tools/text_check.py > build/check/text_check.txt 2>&1; then echo "PASS  text_check"; else echo "FAIL  text_check  (build/check/text_check.txt)"; FAIL=1; fi
grep -q "^WARN" build/check/text_check.txt && echo "      text_check warnings: build/check/text_check.txt"
# The download stays small: no .wav or zips, lean audio, pictures at the headset's size, models under 4 MB.
if python3 tools/size_check.py > build/check/size_check.txt 2>&1; then echo "PASS  size_check"; else echo "FAIL  size_check  (build/check/size_check.txt)"; FAIL=1; fi
grep -q "^WARN" build/check/size_check.txt && echo "      size_check warnings: build/check/size_check.txt"
# The game's names agree everywhere (game.json, project.godot, every Android preset) and the tools' own checks pass.
if python3 tools/new_game.py --check > build/check/names.txt 2>&1; then echo "PASS  names"; else echo "FAIL  names  (build/check/names.txt)"; FAIL=1; fi
[ $FAIL -eq 0 ] && echo "ALL PASS" || echo "SOMETHING FAILED"
exit $FAIL
