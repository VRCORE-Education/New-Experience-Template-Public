#!/usr/bin/env python3
"""Every spoken line in the game, and the page that lists the ones waiting for the owner's approval.

  python3 tools/voice_lines.py                          list every line (assets/voice/lines.json) and write the
                                                        approval page (docs/voice-approval.md)
  python3 tools/voice_lines.py --approve all --by Sam   mark every line on the page approved, once the game's owner
                                                        has said so in writing (or --approve id1,id2 for some)
  python3 tools/voice_lines.py --check                  fail if a line is broken or the list or page is out of date
                                                        (run by tools/check.sh)

Where lines come from:
  - Every Guides.say("who", "id", "words") in scripts/ with its three parts written out in quotes.
  - Every {"id": "...", "who": "...", "text": "..."} written out in quotes (Voice.say, Voice.say_once, a table of
    lines). A {...} with both "who" and "text" in it counts as a spoken line.
  - assets/voice/extra_lines.json, for lines the game puts together in code: [{"id", "who", "text"}]. A Guides.say
    or Voice.say whose words aren't written out in quotes must have `# voice: extra` on its line, to say its lines are
    in that file. Otherwise --check fails, so no line is missed.

Approval: assets/voice/approved.json keeps, for each approved line, the exact speaker and words the owner approved,
who approved them and the date. A line whose words or speaker change goes back on the page and must be approved
again. tools/make_voices.py records only approved lines. Speakers and their ElevenLabs voices are in
assets/voice/voices.json. No API calls and no cost: this tool only reads the game's files.
"""
import argparse, datetime, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STR = r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\''
GUIDES_SAY = re.compile(r'Guides\.say\(\s*(?:%s)\s*,\s*(?:%s)\s*,\s*(?:%s)' % (STR, STR, STR))
CALL = re.compile(r'\b(?:Guides\.say|Voice\.say_once|Voice\.say)\(')
DICT = re.compile(r'\{[^{}]*\}')
ID_OK = re.compile(r'^[a-z0-9_]+$')
# About one ElevenLabs credit per character with the multilingual v2 model (half that on the flash models).
CREDITS_PER_CHAR = {"eleven_multilingual_v2": 1.0, "eleven_v3": 1.0, "eleven_v4": 1.0}


def paths(root):
    v = os.path.join(root, "assets", "voice")
    return {
        "scripts": os.path.join(root, "scripts"),
        "voice": v,
        "lines": os.path.join(v, "lines.json"),
        "extra": os.path.join(v, "extra_lines.json"),
        "voices": os.path.join(v, "voices.json"),
        "approved": os.path.join(v, "approved.json"),
        "manifest": os.path.join(v, "manifest.json"),
        "page": os.path.join(root, "docs", "voice-approval.md"),
    }


def load(p, default):
    if not os.path.exists(p):
        return default
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save(p, data):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, sort_keys=True, ensure_ascii=False)
        f.write("\n")


def unquote(m, i):
    """The words of the string literal in groups i (double quotes) or i+1 (single quotes), as Godot reads them."""
    raw = m.group(i) if m.group(i) is not None else m.group(i + 1)
    return re.sub(r'\\(.)', lambda e: {"n": "\n", "t": "\t"}.get(e.group(1), e.group(1)), raw)


def key_value(body, key):
    m = re.search(r'["\']%s["\']\s*:\s*(?:%s)' % (key, STR), body)
    return unquote(m, 1) if m else None


def no_comments(text):
    """The file with every comment line blanked (kept as empty lines, so line numbers stay right)."""
    return "\n".join("" if l.lstrip().startswith("#") else l for l in text.split("\n"))


def scan(root):
    """(lines, problems): every line found, as {"id", "who", "text", "where"}, and what couldn't be read."""
    p = paths(root)
    found, problems = [], []
    files = []
    for d, _, names in os.walk(p["scripts"]):
        if os.sep + "foundation" in d or os.sep + "world" in d:
            continue   # the shared foundation passes lines on; it has none of its own
        files += [os.path.join(d, n) for n in names if n.endswith(".gd")]
    game = os.path.join(p["scripts"], "game", "game.gd")
    if os.path.exists(game) and "\nconst STARTER := false" in open(game, encoding="utf-8").read():
        # the starter example is off (docs/new-game.md): nobody hears its lines, so nobody approves or records them
        files = [f for f in files if os.path.basename(f) != "starter_example.gd"]
    for path in sorted(files):
        with open(path, encoding="utf-8") as f:
            raw = f.read()
        text = no_comments(raw)
        rel = os.path.relpath(path, root)
        raw_lines = raw.split("\n")
        used = set()
        for m in GUIDES_SAY.finditer(text):
            n = text.count("\n", 0, m.start()) + 1
            found.append({"who": unquote(m, 1), "id": unquote(m, 3), "text": unquote(m, 5), "where": "%s:%d" % (rel, n)})
            used.add(m.start())
        for m in DICT.finditer(text):
            body = m.group(0)
            if not (re.search(r'["\']text["\']\s*:', body) and re.search(r'["\']who["\']\s*:', body)):
                continue   # a spoken line has a speaker and words; other tables with "text" aren't lines
            n = text.count("\n", 0, m.start()) + 1
            line = {"id": key_value(body, "id"), "who": key_value(body, "who"), "text": key_value(body, "text")}
            if None in line.values():
                if "voice: extra" not in raw_lines[n - 1]:
                    problems.append("%s:%d: a line whose id, who or words aren't written out in quotes. Write them out, "
                                    "or list its lines in assets/voice/extra_lines.json and add `# voice: extra` "
                                    "to this line." % (rel, n))
                continue
            line["where"] = "%s:%d" % (rel, n)
            found.append(line)
        for m in CALL.finditer(text):
            if m.start() in used:
                continue
            n = text.count("\n", 0, m.start()) + 1
            rest = text[m.end():m.end() + 400]
            if m.group(0).startswith("Voice") and re.match(r'\s*\{', rest):
                continue   # a {...} written in place, read above
            if "voice: extra" in raw_lines[n - 1]:
                continue
            problems.append("%s:%d: %s with words that aren't written out in quotes. Write them out, or list its "
                            "lines in assets/voice/extra_lines.json and add `# voice: extra` to this line."
                            % (rel, n, m.group(0)[:-1]))
    for i, l in enumerate(load(p["extra"], [])):
        found.append({"id": str(l.get("id", "")), "who": str(l.get("who", "")), "text": str(l.get("text", "")),
                      "where": "assets/voice/extra_lines.json #%d" % (i + 1)})
    return found, problems


def gather(root):
    """(lines, problems) after merging repeats and checking each line against the cast."""
    p = paths(root)
    found, problems = scan(root)
    cast = load(p["voices"], {}).get("cast", {})
    lines, by_id = [], {}
    for l in found:
        l["text"] = l["text"].strip()
        if not ID_OK.match(l["id"]):
            problems.append("%s: the id \"%s\" must be lowercase letters, digits and _ (it names the recording file)."
                            % (l["where"], l["id"]))
            continue
        if l["who"] not in cast:
            problems.append("%s: \"%s\" isn't in assets/voice/voices.json's cast, so it has no voice." % (l["where"], l["who"]))
        if l["text"] == "":
            problems.append("%s: the line \"%s\" has no words." % (l["where"], l["id"]))
        old = by_id.get(l["id"])
        if old is None:
            by_id[l["id"]] = l
            lines.append(l)
        elif old["who"] != l["who"] or old["text"] != l["text"]:
            problems.append("%s: the id \"%s\" is used again with other words or another speaker (first at %s). "
                            "Every different line needs its own id." % (l["where"], l["id"], old["where"]))
        else:
            old["where"] += ", " + l["where"]
    return lines, problems


def status(line, approved, manifest, voice_dir, hold):
    """One of: recorded, hold, ready (approved, not recorded with these words yet), stale (recorded with old words,
    the new ones not approved yet), wait (needs approval)."""
    a = approved.get(line["id"])
    m = manifest.get(line["id"])
    on_file = os.path.exists(os.path.join(voice_dir, line["id"] + ".ogg"))
    if on_file and m and m.get("text") == line["text"] and m.get("who") == line["who"]:
        return "recorded"
    if line["id"] in hold:
        return "hold"
    if a and a.get("text") == line["text"] and a.get("who") == line["who"]:
        return "ready"
    return "stale" if on_file and m else "wait"


def cell(s):
    return s.replace("|", "\\|").replace("\n", " ")


def page(root, lines, problems):
    p = paths(root)
    cfg = load(p["voices"], {})
    cast = cfg.get("cast", {})
    approved = load(p["approved"], {})
    manifest = load(p["manifest"], {})
    hold = cfg.get("hold", {})
    rate = CREDITS_PER_CHAR.get(cfg.get("model", ""), 1.0)
    groups = {"wait": [], "stale": [], "ready": [], "hold": [], "recorded": []}
    for l in lines:
        groups[status(l, approved, manifest, p["voice"], hold)].append(l)
    chars = lambda ls: sum(len(l["text"]) for l in ls)
    name = lambda who: cell(cast.get(who, {}).get("name", who))

    out = ["# Voice lines: what needs approval", "",
           "Made by `python3 tools/voice_lines.py` from the game's own files, so it always matches what students see",
           "and hear. Don't edit it by hand: change the lines in the game, then run the tool again.", "",
           "Nothing is recorded until the game's owner approves it. To approve, write in the game's thread which",
           "lines are approved (\"all of them\", or their ids). Claude then runs",
           "`python3 tools/voice_lines.py --approve all --by <name>`. A line whose words change comes back here.", "",
           "## Summary", "",
           "| | Lines | Characters |", "| --- | ---: | ---: |",
           "| Waiting for approval | %d | %d |" % (len(groups["wait"]), chars(groups["wait"])),
           "| Recorded, but the words changed (needs approval again) | %d | %d |" % (len(groups["stale"]), chars(groups["stale"])),
           "| Approved, not recorded yet | %d | %d |" % (len(groups["ready"]), chars(groups["ready"])),
           "| On hold (`hold` in voices.json) | %d | %d |" % (len(groups["hold"]), chars(groups["hold"])),
           "| Recorded | %d | %d |" % (len(groups["recorded"]), chars(groups["recorded"])),
           "| **Every line** | **%d** | **%d** |" % (len(lines), chars(lines)), ""]
    todo = groups["wait"] + groups["stale"] + groups["ready"]
    out += ["Recording everything that isn't recorded yet would use about **%d ElevenLabs credits** (about %g per "
            "character with `%s`). ElevenLabs is a paid service: recording needs the owner's go-ahead as well as "
            "approved lines." % (round(chars(todo) * rate), rate, cfg.get("model", "?")), ""]
    if problems:
        out += ["## Problems to fix first", ""] + ["- " + cell(x) for x in problems] + [""]

    def table(title, ls, intro, show_ok=False):
        nonlocal out
        out += ["## " + title, ""]
        if not ls:
            out += ["None.", ""]
            return
        out += [intro, ""] if intro else []
        if show_ok:
            out += ["| Id | Who | Words | Approved |", "| --- | --- | --- | --- |"]
            for l in ls:
                a = approved.get(l["id"], {})
                out.append("| `%s` | %s | %s | %s |" % (l["id"], name(l["who"]), cell(l["text"]),
                                                      cell("%s, %s" % (a.get("by", "?"), a.get("date", "?")))))
        else:
            out += ["| Id | Who | Words | In the game |", "| --- | --- | --- | --- |"]
            for l in ls:
                out.append("| `%s` | %s | %s | %s |" % (l["id"], name(l["who"]), cell(l["text"]), cell(l["where"])))
        out.append("")

    table("Waiting for approval", groups["wait"], "Read each line as the character would say it.")
    stale = []
    for l in groups["stale"]:
        stale.append(dict(l, text="%s (recorded as: \"%s\")" % (l["text"], manifest.get(l["id"], {}).get("text", ""))))
    table("Recorded, but the words changed", stale,
          "Until the new words are approved and recorded, these show their subtitle with no voice, so students never "
          "hear words that don't match.")
    table("Approved, not recorded yet", groups["ready"], "", show_ok=True)
    table("On hold", groups["hold"], "Kept back on purpose; they show their subtitle with no voice.")
    table("Recorded", groups["recorded"], "", show_ok=True)
    return "\n".join(out).rstrip() + "\n"


def lines_json(lines):
    return json.dumps(lines, indent=1, ensure_ascii=False) + "\n"


def write(root):
    """Writes lines.json and the approval page. Returns (lines, problems)."""
    p = paths(root)
    lines, problems = gather(root)
    os.makedirs(p["voice"], exist_ok=True)
    with open(p["lines"], "w", encoding="utf-8") as f:
        f.write(lines_json(lines))
    os.makedirs(os.path.dirname(p["page"]), exist_ok=True)
    with open(p["page"], "w", encoding="utf-8") as f:
        f.write(page(root, lines, problems))
    return lines, problems


def read(p):
    if not os.path.exists(p):
        return None
    with open(p, encoding="utf-8") as f:
        return f.read()


def main():
    ap = argparse.ArgumentParser(description="List every spoken line and write the approval page.")
    ap.add_argument("--root", default=ROOT, help=argparse.SUPPRESS)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--approve", default="", help="all, or ids separated by commas")
    ap.add_argument("--by", default="", help="who approved them (the game's owner)")
    a = ap.parse_args()
    p = paths(a.root)

    if a.check:
        lines, problems = gather(a.root)
        if read(p["lines"]) != lines_json(lines) or read(p["page"]) != page(a.root, lines, problems):
            problems.append("assets/voice/lines.json or docs/voice-approval.md is out of date: "
                            "run python3 tools/voice_lines.py and commit what it writes.")
        for x in problems:
            print("FAIL  " + x)
        print("%d lines, %d problems" % (len(lines), len(problems)))
        sys.exit(1 if problems else 0)

    if a.approve:
        if not a.by.strip():
            sys.exit("Say who approved them: --by <name>")
        lines, problems = gather(a.root)
        if problems:
            for x in problems:
                print("FAIL  " + x)
            sys.exit("Fix the problems above before approving.")
        want = None if a.approve == "all" else set(x.strip() for x in a.approve.split(",") if x.strip())
        known = set(l["id"] for l in lines)
        if want and want - known:
            sys.exit("No line has the id: " + ", ".join(sorted(want - known)))
        approved = load(p["approved"], {})
        today = datetime.date.today().isoformat()
        n = 0
        for l in lines:
            if want is not None and l["id"] not in want:
                continue
            old = approved.get(l["id"], {})
            if old.get("text") == l["text"] and old.get("who") == l["who"]:
                continue
            approved[l["id"]] = {"who": l["who"], "text": l["text"], "by": a.by.strip(), "date": today}
            n += 1
        save(p["approved"], approved)
        print("approved %d lines" % n)

    lines, problems = write(a.root)
    for x in problems:
        print("FAIL  " + x)
    print("%d lines listed in %s, approval page %s" % (len(lines), os.path.relpath(p["lines"], a.root),
                                                       os.path.relpath(p["page"], a.root)))
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
