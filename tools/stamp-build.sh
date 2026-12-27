#!/usr/bin/env bash
# Writes config/build.json (gitignored): game.json's version, the build number (the APK's version/code from
# export_presets.cfg), this checkout's commit and when it was built, so an exported build can say which build it
# is (BuildInfo: the facilitator panel, the plate on the gym floor, the first line of the headset log).
# install-headsets.sh and build-core.sh run it before every export.
#   bash tools/stamp-build.sh          prints the stamp it wrote
cd "$(dirname "$0")/.." || exit 1
ver=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' game.json | head -1)
code=$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' export_presets.cfg | sort -n | tail -1)
commit=$(git rev-parse --short=7 HEAD 2>/dev/null || echo "")
dirty=false
[ -n "$commit" ] && [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ] && dirty=true
built=$(date -u +"%Y-%m-%d %H:%M UTC")
mkdir -p config
printf '{"version": "%s", "build": %s, "commit": "%s", "dirty": %s, "built": "%s"}\n' "$ver" "${code:-0}" "$commit" "$dirty" "$built" > config/build.json
cat config/build.json
