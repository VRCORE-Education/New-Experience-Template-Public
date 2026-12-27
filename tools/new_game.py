#!/usr/bin/env python3
"""Turn this template (or any game made from it) into a new game in one step: its name, game id, Android package,
laptop ports, discovery shout, version and icon. It also marks the text guidelines as not yet approved, so the
new game writes its own (docs/text-guidelines.md), and rewrites the top of README.md and CLAUDE.md, so nobody later reads
that this game "holds no game". docs/new-game.md is the whole list of steps.

  python3 tools/new_game.py "Ocean Explorers"                       every name from the title
  python3 tools/new_game.py "Ocean Explorers" --icon ~/ocean.png    and its icon (a PNG of 192 px or more, or an SVG)
  python3 tools/new_game.py "Ocean Explorers" --dry-run             only show what would change
  python3 tools/new_game.py --check                                 only check the names agree everywhere

Options (each one is worked out from the title when left out):
  --id ocean_explorers               the game id (Core Launcher, Student Analytics): lowercase letters, digits, _
  --package com.example.oceanexplorers the Android package: a headset keeps one install per package
  --shout OCE1                       the four letters headsets shout on the Wi-Fi to find the laptop
  --port 7512                        the laptop's game port (the discovery port is the next one up)
  --description "..."                the one line in project.godot
  --floor large                      the floor a class starts on: large (12 x 18 m), medium (9 x 9 m) or small (6 x 6 m)

What it changes: the old title, id, package, file names (OldTitle.apk), shout and ports are read from the game as
it is now, and replaced in every text file of the game (scripts, scenes, settings, docs; not addons/, assets/ or
.git/). The version goes back to 0.1.0 (version code 1). Run `godot --headless --path . --import` after it, then
`bash tools/check.sh`. Commit the result as the new game's first commit.

--check (tools/check.sh runs it) fails when game.json, project.godot, the Android presets, the analytics id and the
laptop ports disagree, or when the ports or shout are another game's.
"""
import argparse
import datetime
import json
import os
import re
import shutil
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The ports and shouts other games already use, so a new game never finds another game's laptop on the same Wi-Fi.
# Add your own games here as you make them.
TAKEN_PORTS = {7400: "New Experience Template"}
TAKEN_PORTS.update({p: "another game" for p in (7350, 7360, 7380, 7390, 7410, 7420, 7430, 7440, 7510)})
TAKEN_SHOUTS = {"NEX1": "New Experience Template"}
TAKEN_SHOUTS.update({s: "another game" for s in ("HOD1", "FLP1", "CON1", "STS1", "WHR1", "NNR1", "XMH1", "AMZ1", "MWI1")})
TEMPLATE_ID = "new_experience"

TEXT_EXT = {".md", ".gd", ".cfg", ".json", ".godot", ".svg", ".tscn", ".tres", ".sh", ".ps1", ".py", ".js", ".txt",
            ".gdshader", ".html", ".csv"}
SKIP_DIRS = {".git", ".godot", "addons", "assets", "build", "android", "node_modules", "__pycache__"}
# Files that describe the template itself or every game's names: left as they are.
SKIP_FILES = {"tools/new_game.py", "docs/new-game.md"}

GAME_JSON = "game.json"
PROJECT = "project.godot"
PRESETS = "export_presets.cfg"
GAME_CFG = "config/game.cfg"
TEXT_STYLE = "config/text_style.cfg"
CONFIG_GD = "scripts/foundation/config.gd"
NET_GD = "scripts/foundation/net.gd"
ANALYTICS_GD = "scripts/foundation/analytics.gd"
GAME_GD = "scripts/game/game.gd"

# The play areas (PlayArea in scripts/foundation/play_area.gd), and the ways people write them.
FLOORS = {"large": "12 x 18 m", "medium": "9 x 9 m", "small": "6 x 6 m"}
FLOOR_NAMES = {"large": "large", "gym": "large", "12x18": "large", "medium": "medium", "9x9": "medium",
               "small": "small", "6x6": "small"}

# The top of a new game's README.md and CLAUDE.md, in place of what they say about the template (new_docs).
NEW_README = """# {title}

A VR experience, made from the New Experience Template on {date}. It is not written yet: say here what
students learn, what they do and how long it takes, once [docs/first-questions.md](docs/first-questions.md) is
answered. It is played free roam (everybody walks with their own feet), starts on a {floor} floor, and runs on Pico 4 Ultra
Enterprise and HTC Vive Focus 3 / Focus Vision headsets under Core Launcher.

**The steps to build it are in [docs/new-game.md](docs/new-game.md).**
"""
NEW_CLAUDE = """# {title}: rules for every Claude session

This repo is **{title}**, a VR experience made from the New Experience Template on {date}. What the
game is, is written in [docs/first-questions.md](docs/first-questions.md): while an answer there is empty, ask its owner
and don't invent it. An answer with a question mark is a guess: check it with its owner. Where one says "The builder picks",
choose, and write under it what you chose and the date. Read [README.md](README.md),
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/best-practices.md](docs/best-practices.md) first.

## The owner's rules for this game

These win over the template's rules below where they differ. Write each with a name and a date.

- The floor a class starts on is {floor} (`Game.PLAY_AREA`).

## The template's rules

"""


def path(rel):
    return os.path.join(ROOT, rel)


def read(rel):
    with open(path(rel), encoding="utf-8") as f:
        return f.read()


def write(rel, text):
    with open(path(rel), "w", encoding="utf-8", newline="") as f:
        f.write(text)


def camel(title):
    return re.sub(r"[^A-Za-z0-9]", "", title) or "Game"


def slug(title):
    s = re.sub(r"[^a-z0-9]+", "_", title.lower()).strip("_")
    return s if s and not s[0].isdigit() else "game_" + s


def first(pattern, text, default=""):
    m = re.search(pattern, text, re.M)
    return m.group(1) if m else default


def presets(text):
    """[(name, platform, body)] for every [preset.N.options] block's preset, in order."""
    out = []
    for m in re.finditer(r'(?ms)^\[preset\.(\d+)\]\s*$(.*?)(?=^\[preset\.\d+\]\s*$|\Z)', text):
        body = m.group(2)
        out.append((first(r'^name="([^"]*)"', body), first(r'^platform="([^"]*)"', body), body))
    return out


def current():
    """The game's names as they are now."""
    g = json.loads(read(GAME_JSON))
    cur = {"title": g.get("title", ""), "id": g.get("id", ""), "package": g.get("package", ""),
           "version": g.get("version", "")}
    cur["camel"] = camel(cur["title"])
    cur["lower"] = cur["camel"].lower()
    cur["shout"] = first(r'^const MAGIC := "([^"]*)"', read(NET_GD)) if os.path.exists(path(NET_GD)) else ""
    cfg = read(GAME_CFG) if os.path.exists(path(GAME_CFG)) else ""
    cur["port"] = int(first(r"^port=(\d+)", cfg, "0"))
    cur["discovery_port"] = int(first(r"^discovery_port=(\d+)", cfg, "0"))
    return cur


def pick_port(game_id):
    """A port pair from the game id, the same every run, away from every other game's."""
    h = zlib.crc32(game_id.encode()) % 240
    for i in range(240):
        p = 7500 + 2 * ((h + i) % 240)
        if p not in TAKEN_PORTS and p + 1 not in TAKEN_PORTS and p - 1 not in TAKEN_PORTS:
            return p
    raise SystemExit("no free port left: pass --port")


def pick_shout(title):
    words = re.findall(r"[A-Za-z]+", title.upper()) or ["GAME"]
    letters = "".join(w[0] for w in words)[:3]
    letters = (letters + "".join(words)[1:])[:3].ljust(3, "X")
    for d in "123456789":
        s = letters + d
        if s not in TAKEN_SHOUTS:
            return s
    raise SystemExit("no free shout: pass --shout")


def png_size(file):
    with open(file, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", head[16:24])


def text_files():
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT)
        dirnames[:] = [d for d in dirnames if not (rel_dir == "." and d in SKIP_DIRS) and d not in {".git", ".godot"}]
        for name in filenames:
            rel = os.path.normpath(os.path.join(rel_dir, name)).replace(os.sep, "/")
            if rel in SKIP_FILES or os.path.splitext(name)[1].lower() not in TEXT_EXT:
                continue
            yield rel


def check():
    problems = []
    cur = current()
    g = json.loads(read(GAME_JSON))
    for key in ("id", "title", "package", "version"):
        if not g.get(key):
            problems.append(f"game.json has no {key}")
    if cur["id"] and not re.fullmatch(r"[a-z][a-z0-9_]*", cur["id"]):
        problems.append(f"game.json id '{cur['id']}' must be lowercase letters, digits and _")
    if cur["package"] and not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", cur["package"]):
        problems.append(f"game.json package '{cur['package']}' isn't an Android package name")
    proj = read(PROJECT)
    if first(r'^config/name="([^"]*)"', proj) != cur["title"]:
        problems.append(f"project.godot config/name isn't '{cur['title']}'")
    if first(r'^config/version="([^"]*)"', proj) != cur["version"]:
        problems.append(f"project.godot config/version isn't '{cur['version']}'")
    android = [(n, b) for n, p, b in presets(read(PRESETS)) if p == "Android"]
    if not android:
        problems.append("export_presets.cfg has no Android preset")
    codes = set()
    for n, b in android:
        for key, want in (("package/unique_name", cur["package"]), ("package/name", cur["title"]),
                          ("version/name", cur["version"])):
            got = first(rf'^{re.escape(key)}="([^"]*)"', b)
            if got != want:
                problems.append(f"preset '{n}' {key} is '{got}', game.json says '{want}'")
        codes.add(first(r"^version/code=(\d+)", b))
        if re.search(r"(?m)^name=\"Quest", b):
            problems.append(f"preset '{n}': this template ships for Pico and HTC only")
    if len(codes) > 1:
        problems.append(f"the Android presets have different version codes: {sorted(codes)}")
    if os.path.exists(path(ANALYTICS_GD)):
        aid = first(r'^const GAME_ID := "([^"]*)"', read(ANALYTICS_GD))
        if aid != cur["id"]:
            problems.append(f"{ANALYTICS_GD} GAME_ID is '{aid}', game.json id is '{cur['id']}'")
    if os.path.exists(path(CONFIG_GD)):
        c = read(CONFIG_GD)
        if int(first(r"^var port := (\d+)", c, "0")) != cur["port"]:
            problems.append(f"{CONFIG_GD} port isn't {GAME_CFG}'s {cur['port']}")
        if int(first(r"^var discovery_port := (\d+)", c, "0")) != cur["discovery_port"]:
            problems.append(f"{CONFIG_GD} discovery_port isn't {GAME_CFG}'s {cur['discovery_port']}")
    if cur["shout"] and len(cur["shout"]) != 4:
        problems.append(f"{NET_GD} MAGIC '{cur['shout']}' must be four characters")
    template = cur["id"] == TEMPLATE_ID
    for p in (cur["port"], cur["discovery_port"]):
        owner = TAKEN_PORTS.get(p) or TAKEN_PORTS.get(p - 1)
        if owner and not (template and owner == "New Experience Template"):
            problems.append(f"port {p} is {owner}'s: run tools/new_game.py to give this game its own")
    owner = TAKEN_SHOUTS.get(cur["shout"])
    if owner and not (template and owner == "New Experience Template"):
        problems.append(f"shout {cur['shout']} is {owner}'s: run tools/new_game.py to give this game its own")
    for p in problems:
        print("!!", p)
    if not problems:
        print(f"names agree: {cur['title']} ({cur['id']}, {cur['package']}) {cur['version']}, "
              f"ports {cur['port']}/{cur['discovery_port']}, shout {cur['shout']}")
    return 1 if problems else 0


def new_top(text, start, top):
    """The page with everything above the line that begins with start replaced by top (left alone when it isn't there)."""
    i = text.find("\n" + start)
    return text if i < 0 else top + text[i + 1:]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("title", nargs="?")
    ap.add_argument("--id")
    ap.add_argument("--package")
    ap.add_argument("--shout")
    ap.add_argument("--port", type=int)
    ap.add_argument("--description")
    ap.add_argument("--icon")
    ap.add_argument("--floor", default="")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    if a.check:
        return check()
    if not a.title or not a.title.strip():
        ap.print_usage()
        print('Give the new game\'s title, for example: python3 tools/new_game.py "Ocean Explorers"')
        return 2

    old = current()
    new = {"title": a.title.strip()}
    new["camel"] = camel(new["title"])
    new["lower"] = new["camel"].lower()
    new["id"] = a.id or slug(new["title"])
    new["package"] = a.package or "com.example." + re.sub(r"[^a-z0-9]", "", new["lower"])
    new["shout"] = (a.shout or pick_shout(new["title"])).upper()
    new["port"] = a.port or pick_port(new["id"])
    new["discovery_port"] = new["port"] + 1
    new["version"] = "0.1.0"

    bad = []
    floor = FLOOR_NAMES.get(a.floor.lower().replace(" ", "").removesuffix("m"), "") if a.floor else ""
    if a.floor and not floor:
        bad.append(f"--floor '{a.floor}' must be large (12x18), medium (9x9) or small (6x6)")
    if not re.fullmatch(r"[a-z][a-z0-9_]*", new["id"]):
        bad.append(f"--id '{new['id']}' must be lowercase letters, digits and _, starting with a letter")
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+", new["package"]):
        bad.append(f"--package '{new['package']}' must look like com.example.oceanexplorers")
    if not re.fullmatch(r"[A-Z0-9]{4}", new["shout"]):
        bad.append(f"--shout '{new['shout']}' must be four letters or digits")
    if new["shout"] in TAKEN_SHOUTS:
        bad.append(f"--shout {new['shout']} is {TAKEN_SHOUTS[new['shout']]}'s")
    for p in (new["port"], new["discovery_port"]):
        if p in TAKEN_PORTS or p - 1 in TAKEN_PORTS:
            bad.append(f"--port: {p} is {TAKEN_PORTS.get(p) or TAKEN_PORTS.get(p - 1)}'s")
    if not 1024 < new["port"] < 65535:
        bad.append("--port must be between 1025 and 65534")
    if new["id"] == old["id"] or new["package"] == old["package"]:
        bad.append(f"the new id and package must differ from the old ones ({old['id']}, {old['package']})")
    icon_kind = None
    if a.icon:
        if not os.path.isfile(a.icon):
            bad.append(f"--icon {a.icon}: no such file")
        elif a.icon.lower().endswith(".svg"):
            icon_kind = "svg"
        else:
            size = png_size(a.icon)
            if not size:
                bad.append("--icon must be a .png or .svg file")
            elif min(size) < 192:
                bad.append(f"--icon is {size[0]} x {size[1]} px: headsets want at least 192 x 192 (512 is best)")
            else:
                icon_kind = "png"
    if bad:
        for b in bad:
            print("!!", b)
        return 2

    # Plain replacements in every text file, longest first so "New Experience Template" goes before "New Experience".
    pairs = []
    if old["title"]:
        pairs.append((old["title"] + " Template", new["title"]))
        pairs.append((old["title"], new["title"]))
    pairs += [(old["package"], new["package"]), (old["camel"], new["camel"]), (old["id"], new["id"])]
    if old["lower"] != old["camel"]:
        pairs.append((old["lower"], new["lower"]))
    word = [(old["shout"], new["shout"]), (str(old["port"]), str(new["port"])),
            (str(old["discovery_port"]), str(new["discovery_port"]))]
    pairs = [(o, n) for o, n in pairs if o and o != n]
    word = [(o, n) for o, n in word if o and o != "0" and o != n]

    changed = {}
    for rel in text_files():
        try:
            text = read(rel)
        except UnicodeDecodeError:
            continue
        out = text
        for o, n in pairs:
            out = out.replace(o, n)
        for o, n in word:
            out = re.sub(rf"(?<![A-Za-z0-9.]){re.escape(o)}(?![A-Za-z0-9])", n, out)
        if out != text:
            changed[rel] = out

    def edit(rel, fn):
        text = changed.get(rel, read(rel))
        out = fn(text)
        if out != read(rel):
            changed[rel] = out

    def game_json(text):
        g = json.loads(text)
        g.update({"id": new["id"], "title": new["title"], "package": new["package"], "version": new["version"]})
        if floor:
            for s in g.get("controls", {}).get("settings", []):
                if s.get("id") == "play_area":   # the first choice is the one a class starts on
                    s["choices"].sort(key=lambda c: c.get("id") != floor)
        return json.dumps(g, indent=2, ensure_ascii=False) + "\n"

    def project(text):
        text = re.sub(r'(?m)^config/name=".*"$', f'config/name="{new["title"]}"', text)
        text = re.sub(r'(?m)^config/version=".*"$', f'config/version="{new["version"]}"', text)
        if a.description:
            d = a.description.replace('"', "'")
            text = re.sub(r'(?m)^config/description=".*"$', f'config/description="{d}"', text)
        if icon_kind:
            text = re.sub(r'(?m)^config/icon=".*"$', f'config/icon="res://icon.{icon_kind}"', text)
        return text

    def export(text):
        text = re.sub(r"(?m)^version/code=\d+$", "version/code=1", text)
        text = re.sub(r'(?m)^version/name=".*"$', f'version/name="{new["version"]}"', text)
        for key in ("application/file_version", "application/product_version", "application/short_version",
                    "application/version"):
            text = re.sub(rf'(?m)^{re.escape(key)}=".*"$', f'{key}="{new["version"]}"', text)
        text = re.sub(r'(?m)^package/name=".*"$', f'package/name="{new["title"]}"', text)
        text = re.sub(r'(?m)^package/unique_name=".*"$', f'package/unique_name="{new["package"]}"', text)
        if icon_kind == "png":
            text = re.sub(r'(?m)^launcher_icons/main_192x192=".*"$', 'launcher_icons/main_192x192="res://icon.png"', text)
        return text

    edit(GAME_JSON, game_json)
    # The new game writes and approves its own text guidelines (docs/text-guidelines.md, docs/new-game.md step 4):
    # until its owner says yes, check.sh warns.
    if os.path.exists(path(TEXT_STYLE)):
        edit(TEXT_STYLE, lambda t: re.sub(r'(?m)^approved=".*"$', 'approved=""', t))
    if floor:
        edit(GAME_GD, lambda t: re.sub(r'(?m)^const PLAY_AREA := "\w+"', f'const PLAY_AREA := "{floor}"', t))
    starts_on = FLOORS.get(floor or first(r'^const PLAY_AREA := "(\w+)"', read(GAME_GD)), FLOORS["large"])
    words = {"title": new["title"], "date": f"{datetime.date.today():%-d %b %Y}" if os.name != "nt"
             else str(datetime.date.today()), "floor": starts_on}
    if old["id"] == TEMPLATE_ID:   # a game made from another game keeps that game's words, for its owner to change
        edit("README.md", lambda t: new_top(t, "## What is already built in", NEW_README.format(**words) + "\n"))
        edit("CLAUDE.md", lambda t: re.sub(r"(?ms)^- \*\*Only what every game needs\.\*\*.*?(?=^- )", "", new_top(
            t, "These rules were gathered on", NEW_CLAUDE.format(**words))))
    edit(PROJECT, project)
    edit(PRESETS, export)
    if os.path.exists(path(ANALYTICS_GD)):
        edit(ANALYTICS_GD, lambda t: re.sub(r'(?m)^const GAME_ID := ".*"$', f'const GAME_ID := "{new["id"]}"', t))
    if os.path.exists(path(NET_GD)):
        edit(NET_GD, lambda t: re.sub(r'(?m)^const MAGIC := ".*"$', f'const MAGIC := "{new["shout"]}"', t))
    if os.path.exists(path(GAME_CFG)):
        edit(GAME_CFG, lambda t: re.sub(r"(?m)^discovery_port=\d+$", f"discovery_port={new['discovery_port']}",
                                        re.sub(r"(?m)^port=\d+$", f"port={new['port']}", t)))
    if os.path.exists(path(CONFIG_GD)):
        edit(CONFIG_GD, lambda t: re.sub(r"(?m)^var discovery_port := \d+$",
                                         f"var discovery_port := {new['discovery_port']}",
                                         re.sub(r"(?m)^var port := \d+$", f"var port := {new['port']}", t)))

    print(f"{old['title']} -> {new['title']}")
    for k, label in (("id", "game id"), ("package", "package"), ("camel", "file names"), ("shout", "shout"),
                     ("port", "laptop port"), ("discovery_port", "discovery port"), ("version", "version")):
        print(f"  {label:15} {old[k]} -> {new[k]}")
    print(f"  {'floor':15} {starts_on}")
    if a.icon:
        print(f"  {'icon':15} {a.icon} -> icon.{icon_kind}")
    print(f"  {len(changed)} files: " + ", ".join(sorted(changed)))
    if a.dry_run:
        print("(dry run: nothing written)")
        return 0

    for rel, text in changed.items():
        write(rel, text)
    if icon_kind:
        for old_icon in ("icon.svg", "icon.svg.import", "icon.png", "icon.png.import"):
            if os.path.exists(path(old_icon)):
                os.remove(path(old_icon))
        shutil.copyfile(a.icon, path("icon." + icon_kind))
    print("Done. Next: godot --headless --path . --import, then bash tools/check.sh, then commit.")
    print(f"Add these ports {new['port']}/{new['discovery_port']} and shout {new['shout']} to TAKEN_PORTS "
          "and TAKEN_SHOUTS in your copy of the template's tools/new_game.py, so your next game avoids them.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
