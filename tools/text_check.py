#!/usr/bin/env python3
"""Checks that the experience follows its own text guidelines (docs/text-guidelines.md, config/text_style.cfg).

  python3 tools/text_check.py          check, print every problem and warning (run by tools/check.sh)

Fails when:
  - docs/text-guidelines.md is missing, doesn't name the style, or a colour in config/text_style.cfg [look] isn't in
    it (the doc and the code must say the same thing: change both together);
  - a word a student sees breaks a [words] rule: a name spelled a "never" way, a word from leave_out, a long dash
    that splits a sentence, or an emoji.
Warns (does not fail) when:
  - nobody has approved this experience's guidelines yet ([guideline] approved is empty);
  - a sentence has more than max_words words, or a line more than max_exclaim exclamation marks.

Words a student sees, as far as a script can tell: every spoken line (assets/voice/lines.json and extra_lines.json,
made by tools/voice_lines.py), and every quoted string on a line of scripts/ that makes or changes words in the
world (TextBoard makers, set_title / set_body / set_eyebrow, UiStyle.label, Notice text, Guides.say). No network,
no cost: it only reads the game's files.
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = os.path.join(ROOT, "config", "text_style.cfg")
DOC = os.path.join(ROOT, "docs", "text-guidelines.md")
GAME = os.path.join(ROOT, "game.json")
VOICE = os.path.join(ROOT, "assets", "voice")

STR = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
SHOWN = re.compile(r'TextBoard\.\w+\(|\.set_(?:title|body|eyebrow)\(|UiStyle\.label\(|notice\.text\s*=|\.text\s*=\s*"|Guides\.say\(')
EMOJI = re.compile("[\U0001F000-\U0001FAFF☀-➿️]")
LONG_DASH = re.compile("[—―]|\\s–\\s|\\s--\\s")


def read_cfg(path):
    """Godot ConfigFile: [section] then key=value, a value in Godot's own syntax (here always JSON-shaped), which may
    run over several lines until its brackets close. Lines starting with ; are comments."""
    out, section, key, buf = {}, "", None, ""
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.rstrip("\n")
            if key is not None:
                buf += "\n" + line
            else:
                s = line.strip()
                if not s or s.startswith(";"):
                    continue
                if s.startswith("[") and s.endswith("]") and "=" not in s:
                    section = s[1:-1]
                    out.setdefault(section, {})
                    continue
                if "=" not in s:
                    continue
                key, buf = s.split("=", 1)
                key = key.strip()
            if buf.count("[") + buf.count("{") <= buf.count("]") + buf.count("}"):
                try:
                    out.setdefault(section, {})[key] = json.loads(buf)
                except ValueError:
                    out.setdefault(section, {})[key] = buf.strip().strip('"')
                key, buf = None, ""
    return out


def shown_words():
    """[(where, text)] for every word a student sees that this script can find."""
    found = []
    for name in ("lines.json", "extra_lines.json"):
        p = os.path.join(VOICE, name)
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                for line in json.load(f):
                    found.append((line.get("where", name), str(line.get("text", ""))))
    for base, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for fn in files:
            if not fn.endswith(".gd"):
                continue
            p = os.path.join(base, fn)
            rel = os.path.relpath(p, ROOT)
            with open(p, encoding="utf-8") as f:
                for n, line in enumerate(f, 1):
                    if line.lstrip().startswith("#"):
                        continue
                    code = line.split(" # ")[0]   # leave out a comment at the end of the line
                    if not SHOWN.search(code):
                        continue
                    if "Guides.say(" in code:
                        continue   # spoken lines come from lines.json above, with their place
                    for m in STR.finditer(code):
                        t = m.group(1).replace("\\n", "\n")
                        if t.strip() and not t.startswith("res://") and re.search(r"[A-Za-z]", t):
                            found.append(("%s:%d" % (rel, n), t))
    return found


def main():
    problems, warnings = [], []
    if not os.path.exists(CFG):
        print("FAIL: config/text_style.cfg is missing (copy it from the template, New-Experience-Template)")
        return 1
    cfg = read_cfg(CFG)
    guide = cfg.get("guideline", {})
    look = cfg.get("look", {})
    words = cfg.get("words", {})
    name = str(guide.get("name", "")).strip()
    if not str(guide.get("approved", "")).strip():
        warnings.append("nobody has approved this experience's text guidelines yet: when the game's owner has read "
                        "docs/text-guidelines.md and said yes, set [guideline] approved in config/text_style.cfg")
    # the guideline doc and the style file agree
    if not os.path.exists(DOC):
        problems.append("docs/text-guidelines.md is missing: every experience writes its own text guidelines first "
                        "(docs/new-game.md, step 4)")
    else:
        with open(DOC, encoding="utf-8") as f:
            doc = f.read()
        low = doc.lower()
        if name and name.lower() not in low:
            problems.append('docs/text-guidelines.md never names the style "%s" ([guideline] name)' % name)
        accent = str(look.get("accent", "")).strip()
        if not accent and os.path.exists(GAME):
            with open(GAME, encoding="utf-8") as f:
                accent = str(json.load(f).get("theme", {}).get("accent", ""))
        for key, val in list(look.items()) + [("accent (game.json)", accent)]:
            v = str(val).strip()
            if v and v.lower() not in low:
                problems.append("docs/text-guidelines.md doesn't give %s %s: change the doc and the style file together"
                                % (key, v))
    # the words themselves
    never = {}
    for right, wrongs in (words.get("names") or {}).items():
        for w in wrongs:
            never[w] = right
    leave_out = [str(w).lower() for w in (words.get("leave_out") or [])]
    max_words = int(words.get("max_words", 10))
    # spoken lines (and their subtitles) may run longer than words standing in the world, where a game sets it
    max_spoken = int(words.get("max_spoken_words", max_words))
    max_exclaim = int(words.get("max_exclaim", 1))
    for where, text in shown_words():
        short = text if len(text) <= 60 else text[:57] + "..."
        for wrong, right in never.items():
            if re.search(r"(?<![\w])" + re.escape(wrong) + r"(?![\w])", text):
                problems.append('%s: "%s" is spelled "%s" ("%s")' % (where, wrong, right, short))
        low = text.lower()
        for w in leave_out:
            if re.search(r"(?<![\w])" + re.escape(w) + r"(?![\w])", low):
                problems.append('%s: "%s" is on the leave-out list ("%s")' % (where, w, short))
        if LONG_DASH.search(text):
            problems.append('%s: a long dash splits the sentence; use a full stop or a comma ("%s")' % (where, short))
        if EMOJI.search(text):
            problems.append('%s: no emoji in the headset ("%s")' % (where, short))
        if text.count("!") > max_exclaim:
            warnings.append('%s: more than %d "!" ("%s")' % (where, max_exclaim, short))
        spoken = "_lines" in where or where.endswith("lines.json")
        limit = max_spoken if spoken else max_words
        for sentence in re.split(r"(?<=[.!?])\s+|\n", text):
            n = len([w for w in re.split(r"\s+", sentence) if re.search(r"\w", w)])
            if n > limit:
                warnings.append("%s: %d words in one %ssentence, the guideline says %d or fewer (\"%s\")"
                                % (where, n, "spoken " if spoken else "", limit,
                                   sentence if len(sentence) <= 60 else sentence[:57] + "..."))
    for w in warnings:
        print("WARN: " + w)
    for p in problems:
        print("FAIL: " + p)
    print("text_check: %s (%s, %d problems, %d warnings)" % ("PASS" if not problems else "FAILED", name or "no name",
                                                              len(problems), len(warnings)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
