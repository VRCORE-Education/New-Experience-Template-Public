#!/usr/bin/env bash
# Moves the game's version forward in every place it lives, together: game.json "version", project.godot's
# config/version, version/name and version/code in every Android preset (Pico and HTC, for Core Launcher and
# sideloaded), and the facilitator apps' version. A console only moves a headset on to a build when its version
# changes, and the APK's version code must rise every time. The version code is the build number every headset
# shows (BuildInfo: "v0.1.1 build 2"), so one bump names one build.
#
#
#   bash tools/bump-version.sh            next patch version (0.1.0 -> 0.1.1), version/code + 1
#   bash tools/bump-version.sh 0.2.0      a given version, version/code + 1
#
# Edits the files only; commit and push them yourself.
set -euo pipefail
cd "$(dirname "$0")/.."

cur=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' game.json | head -1)
new=${1:-}
if [ -z "$new" ]; then
	[[ "$cur" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || { echo "game.json version '$cur' isn't X.Y.Z: pass the new one"; exit 1; }
	new="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"
fi
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "'$new' isn't X.Y.Z"; exit 1; }
[ "$new" != "$cur" ] || { echo "game.json is already $new"; exit 1; }

python3 - "$cur" "$new" <<'PY'
import json, re, sys
cur, new = sys.argv[1], sys.argv[2]
g = open("game.json").read()
g2 = re.sub(r'("version":\s*")[^"]*(")', lambda m: m.group(1) + new + m.group(2), g, count=1)
json.loads(g2)
open("game.json", "w").write(g2)
text = open("export_presets.cfg").read()
codes = [int(c) for c in re.findall(r'(?m)^version/code=(\d+)$', text)]
code = max(codes) + 1
text = re.sub(r'(?m)^version/code=\d+$', f'version/code={code}', text)
text = re.sub(r'(?m)^version/name=".*"$', f'version/name="{new}"', text)
for key in ("application/file_version", "application/product_version", "application/short_version", "application/version"):
    text = re.sub(rf'(?m)^{re.escape(key)}=".*"$', f'{key}="{new}"', text)
open("export_presets.cfg", "w").write(text)
pg = open("project.godot").read()
open("project.godot", "w").write(re.sub(r'(?m)^config/version=".*"$', f'config/version="{new}"', pg))
print(f"version {cur} -> {new}, version/code {code}: game.json, project.godot, every Android preset and the facilitator apps")
print(f"headsets will show: v{new} build {code} (and the commit it is built from)")
PY
# a stamp left from the last export would name the old build: write the new one (it is gitignored)
if [ -f config/build.json ]; then bash tools/stamp-build.sh >/dev/null; fi
