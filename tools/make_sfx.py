#!/usr/bin/env python3
"""Make the game's sound effects with ElevenLabs' sound effects API, into assets/sfx/<name>.ogg.

  python3 tools/make_sfx.py                     the plan: which sounds would be made (no API calls)
  python3 tools/make_sfx.py --yes               make every sound that has no file yet, or whose words changed
  python3 tools/make_sfx.py --yes --only a,b    make just these again (a new take)
  python3 tools/make_sfx.py --check             check the plan file reads (run by check.sh; no API calls)

The sounds to make are listed in assets/sfx/plan.json, one entry per sound:

  {"bell": {"prompt": "a soft wooden bell, one gentle ring", "seconds": 1.5},
   "wind": {"prompt": "light breeze over a field", "seconds": 10, "loop": true},
   "gate": {"prompt": "iron gate slams", "seconds": 2, "cue": true, "keep": 1.2, "loud": true}}

"done": true marks a finished sound this tool must never replace. "cue" starts the file at its first loud moment, "keep" keeps only that many seconds, "loud" is for a jump scare.

ElevenLabs is paid: without --yes this only shows the plan, and the owner says go before --yes (CLAUDE.md, "Ask
first"). A sound already made from the same words and length is skipped (assets/sfx/sounds.json keeps what each
file was made from). Loops are cut to loop without a gap. The key is ELEVENLABS_API_KEY and is never printed or
written anywhere. Every sound is kind: soft, short, no alarms or sudden bangs (docs/voices-music-sound.md).
Each sound plays from the game's code with its reach (SoundReach).
"""
import argparse, hashlib, json, os, subprocess, sys, tempfile, urllib.error, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sfx")
PLAN = os.path.join(OUT, "plan.json")
API = "https://api.elevenlabs.io/v1/sound-generation"
MODEL = "eleven_text_to_sound_v2"

# name: (prompt, seconds, loops), read from assets/sfx/plan.json
SOUNDS = {}
# name: {"cue": true, "keep": seconds, "loud": true}, also from the plan
SHAPE = {}


def load_plan():
    if not os.path.exists(PLAN):
        return
    try:
        plan = json.load(open(PLAN))
    except ValueError as e:
        sys.exit("FAIL: %s doesn't read: %s" % (os.path.relpath(PLAN, ROOT), e))
    for name, s in plan.items():
        if name.startswith("_"):
            continue   # a note, not a sound
        if isinstance(s, dict) and s.get("done"):
            continue   # finished by hand from several takes: never made again over the top
        if not isinstance(s, dict) or not str(s.get("prompt", "")).strip() or float(s.get("seconds", 0)) <= 0:
            sys.exit("FAIL: %s: %r needs a prompt and seconds" % (os.path.relpath(PLAN, ROOT), name))
        if float(s["seconds"]) > 22:
            sys.exit("FAIL: %s: %r is longer than ElevenLabs makes (22 s)" % (os.path.relpath(PLAN, ROOT), name))
        SHAPE[name] = {k: s[k] for k in ("cue", "keep", "loud") if k in s}
        SOUNDS[name] = (str(s["prompt"]), float(s["seconds"]), bool(s.get("loop", False)))


def stamp(name):
    prompt, secs, loop = SOUNDS[name]
    return hashlib.sha1(json.dumps([prompt, secs, loop, MODEL]).encode()).hexdigest()


def fetch(key, name):
    prompt, secs, loop = SOUNDS[name]
    body = {"text": prompt, "duration_seconds": secs, "prompt_influence": 0.5, "model_id": MODEL}
    if loop:
        body["loop"] = True
    req = urllib.request.Request(API + "?output_format=mp3_44100_128", method="POST",
                                 data=json.dumps(body).encode(),
                                 headers={"xi-api-key": key, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=180) as r:
        return r.read()


def shape(name):
    """What to do to a one-shot after it is made (free: the same recording, cut or pushed differently)."""
    s = SHAPE.get(name, {})
    af = ""
    if s.get("cue"):        # start right at the first loud moment, so it lands on the action
        af += "silenceremove=start_periods=1:start_threshold=-22dB:start_silence=0.01,"
    if s.get("keep"):       # only the first part, with a short fade
        k = float(s["keep"])
        af += "atrim=0:%.3f,afade=t=out:st=%.3f:d=%.3f," % (k, k * 0.6, k * 0.4)
    return af


def to_ogg(mp3, dest, loop, name=""):
    # The headset's small speakers play nothing under about 100 Hz. Cut it first, so it doesn't use up the loudness.
    low = "highpass=f=90,highpass=f=90,"
    # Mono (each sound is placed in the room), levelled so no effect jumps out. One-shots have their silent ends
    # trimmed; loops keep their length so they join up. A trim that would cut away most of a sound (a pop is
    # mostly quiet) is skipped. Vorbis quality 3 (about 80 kbps mono): a smaller download than 4, with no loss a
    # headset can play (8 Dec 2026).
    level = low + "loudnorm=I=-20:TP=-3:LRA=11"
    if SHAPE.get(name, {}).get("loud"):   # a jump scare: as loud as the file allows
        level = low + "dynaudnorm=f=100:g=5:p=0.95,volume=5dB,alimiter=limit=0.9:level=false"
    trim = ("silenceremove=start_periods=1:start_threshold=-60dB,areverse,"
            "silenceremove=start_periods=1:start_threshold=-60dB,areverse,")
    def run(af):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", mp3, "-ac", "1", "-ar", "44100", "-af", af,
                        "-c:a", "libvorbis", "-q:a", "3", dest], check=True)
    if loop:
        run(level)
        return
    if shape(name):
        run(shape(name) + trim + level)
        if length(dest) < 0.05:   # a quiet sound never gets loud enough for "cue": keep it whole rather than save an empty file
            print("  %s is too quiet for \"cue\": kept its start" % name)
            run(trim + level)
        return
    run(trim + level)
    if length(dest) < 0.5 * length(mp3):
        run(level)


def length(f):
    try:
        return float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                                     f], capture_output=True, text=True).stdout.strip() or 0)
    except ValueError:
        return 0.0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--yes", action="store_true", help="make the sounds (paid)")
    ap.add_argument("--check", action="store_true", help="only check the plan file reads (check.sh)")
    ap.add_argument("--only", default="", help="names separated by commas: make these again")
    a = ap.parse_args()
    load_plan()
    if a.check:
        print("PASS: %d sounds in %s" % (len(SOUNDS), os.path.relpath(PLAN, ROOT)))
        return
    os.makedirs(OUT, exist_ok=True)
    man_path = os.path.join(OUT, "sounds.json")
    man = json.load(open(man_path)) if os.path.exists(man_path) else {}
    only = [n for n in a.only.split(",") if n]
    for n in only:
        if n not in SOUNDS:
            sys.exit("no sound called %s" % n)
    todo = only or [n for n in SOUNDS if man.get(n, {}).get("stamp") != stamp(n)
                    or not os.path.exists(os.path.join(OUT, n + ".ogg"))]
    secs = sum(SOUNDS[n][1] for n in todo)
    print("%d sounds to make (%.1f s of sound)%s" % (len(todo), secs, "" if todo else ": all made"))
    for n in todo:
        print("  %-15s %4.1f s%s  %s" % (n, SOUNDS[n][1], " loop" if SOUNDS[n][2] else "", SOUNDS[n][0]))
    for n in list(man):
        if n not in SOUNDS:
            print("  (no longer used: %s)" % n)
    if not todo or not a.yes:
        if todo:
            print("Nothing made: add --yes to make them (ElevenLabs is paid).")
        return
    key = os.environ.get("ELEVENLABS_API_KEY", "")
    if not key:
        sys.exit("ELEVENLABS_API_KEY is not set")
    failed = []
    with tempfile.TemporaryDirectory() as tmp:
        for n in todo:
            try:
                data = fetch(key, n)
            except urllib.error.HTTPError as e:
                print("!! %s: ElevenLabs said %d %s" % (n, e.code, e.read()[:300].decode("utf-8", "replace")))
                failed.append(n)
                continue
            mp3 = os.path.join(tmp, n + ".mp3")
            open(mp3, "wb").write(data)
            to_ogg(mp3, os.path.join(OUT, n + ".ogg"), SOUNDS[n][2], n)
            prompt, s, loop = SOUNDS[n]
            man[n] = {"prompt": prompt, "seconds": s, "loop": loop, "model": MODEL, "stamp": stamp(n)}
            json.dump(man, open(man_path, "w"), indent=1, sort_keys=True)
            print("made", n)
    if failed:
        sys.exit("%d failed: %s" % (len(failed), ",".join(failed)))


if __name__ == "__main__":
    main()
