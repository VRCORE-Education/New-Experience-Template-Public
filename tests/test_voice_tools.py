#!/usr/bin/env python3
"""python3 tests/test_voice_tools.py
The voice recording tools, on a made-up game in a temporary folder, with no API calls and no cost: tools/voice_lines.py
finds every line (Guides.say, a {...} line, extra_lines.json), flags a line it can't read and an id used twice, writes
the approval page, and records approvals; tools/make_voices.py sends nothing that isn't approved, spends nothing
without --yes (even with a key set), and turns downloaded MP3s into the game's OGG files and manifest (with ffmpeg).
Exits 1 if anything fails.
"""
import json, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
fails = 0


def check(ok, what):
    global fails
    print(("PASS  " if ok else "FAIL  ") + what)
    if not ok:
        fails += 1


def run(tool, root, *args, key=False):
    env = dict(os.environ)
    env.pop("ELEVENLABS_API_KEY", None)
    if key:
        env["ELEVENLABS_API_KEY"] = "not-a-real-key"
    # any network call would fail through this proxy, so a test that passed couldn't have spent anything
    env["HTTPS_PROXY"] = env["https_proxy"] = "http://127.0.0.1:9"
    r = subprocess.run([sys.executable, os.path.join(HERE, "tools", tool), "--root", root] + list(args),
                       capture_output=True, text=True, env=env)
    return r.returncode, r.stdout + r.stderr


def write(root, rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w") as f:
        f.write(text)


GAME = '''extends Node
# Guides.say("leader", "in_a_comment", "Not a line.")
func _hi() -> void:
	Guides.say("leader", "hello", "Welcome, explorers.")
	Guides.say(
		"scientist", "soil",
		"Soil is kind of like a sponge, and that's why it holds \\"water\\".", true)
	Voice.say({"who": "builder", "id": "grab", "text": "Grab a block!"})
	var t := {"text": "a sign, not a line"}
'''


def main():
    root = tempfile.mkdtemp(prefix="voice_tools_")
    try:
        shutil.copy(os.path.join(HERE, "assets", "voice", "voices.json"), os.path.join(root, "voices.json"))
        os.makedirs(os.path.join(root, "assets", "voice"))
        shutil.move(os.path.join(root, "voices.json"), os.path.join(root, "assets", "voice", "voices.json"))
        cast_file = os.path.join(root, "assets", "voice", "voices.json")
        made_up = json.load(open(cast_file))
        for who in made_up["cast"]:
            made_up["cast"][who]["voice_id"] = "made-up-voice-" + who
        json.dump(made_up, open(cast_file, "w"))
        write(root, "scripts/game/game.gd", GAME)
        write(root, "assets/voice/extra_lines.json", json.dumps([{"id": "built", "who": "leader", "text": "Built in code."}]))

        rc, out = run("voice_lines.py", root)
        lines = json.load(open(os.path.join(root, "assets/voice/lines.json")))
        ids = [l["id"] for l in lines]
        check(rc == 0 and ids == ["hello", "soil", "grab", "built"], "every line is found, in order (%s)" % ids)
        soil = [l for l in lines if l["id"] == "soil"][0]
        check(soil["text"] == 'Soil is kind of like a sponge, and that\'s why it holds "water".' and soil["who"] == "scientist",
              "a call over several lines, with quotes inside, reads right")
        page = open(os.path.join(root, "docs/voice-approval.md")).read()
        check("| Waiting for approval | 4 |" in page and "The Scientist" in page, "the approval page lists all four as waiting")
        rc, out = run("voice_lines.py", root, "--check")
        check(rc == 0, "--check passes when the list and page are fresh")

        # a line it can't read, and an id used twice
        write(root, "scripts/game/more.gd", 'extends Node\nfunc f(w: String) -> void:\n\tGuides.say("builder", "x", w)\n'
                                            '\tGuides.say("builder", "hello", "Other words.")\n')
        rc, out = run("voice_lines.py", root, "--check")
        check(rc == 1 and "more.gd:3" in out and "more.gd:4" in out, "an unreadable line and a reused id fail --check")
        write(root, "scripts/game/more.gd", 'extends Node\nfunc f(w: String) -> void:\n\tGuides.say("builder", "x", w)  # voice: extra\n'
                                            '\tGuides.say("builder", "more", "One more.")\n')
        rc, out = run("voice_lines.py", root, "--check")
        check(rc == 1 and "out of date" in out and "more.gd:3" not in out, "a new line makes the list stale and --check fails; `# voice: extra` is accepted")
        rc, out = run("voice_lines.py", root)
        check(rc == 0, "running the tool again makes the list fresh")

        # nothing is sent before approval, even with --yes and a key
        rc, out = run("make_voices.py", root, "--yes", key=True)
        check(rc == 0 and "0 lines to record" in out and "5 lines wait for approval" in out, "unapproved lines are never sent")
        rc, out = run("voice_lines.py", root, "--approve", "all")
        check(rc != 0, "approving needs a name (--by)")
        rc, out = run("voice_lines.py", root, "--approve", "hello,grab", "--by", "Sam")
        approved = json.load(open(os.path.join(root, "assets/voice/approved.json")))
        check(rc == 0 and sorted(approved) == ["grab", "hello"] and approved["hello"]["by"] == "Sam", "approving some lines records who and what")
        rc, out = run("make_voices.py", root, "--dry-run", key=True)
        check(rc == 0 and "2 lines to record, 32 characters, about 32 ElevenLabs credits" in out, "the dry run shows the plan and the cost (%s)" % out.strip().split("\n")[-2:])
        rc, out = run("make_voices.py", root, key=True)
        check(rc == 0 and "Nothing was recorded" in out, "without --yes nothing is recorded, even with a key")
        rc, out = run("make_voices.py", root, "--yes")
        check(rc != 0 and "No API key" in out, "with --yes and no key it stops before any call")

        # changing approved words sends the line back for approval
        write(root, "scripts/game/game.gd", GAME.replace("Welcome, explorers.", "Welcome, crew."))
        rc, out = run("make_voices.py", root, "--dry-run")
        check("1 lines to record" in out and "wait   hello" in out, "changed words need approval again")

        # downloaded MP3s become the game's recordings, and the page shows them recorded
        if shutil.which("ffmpeg"):
            mp3 = os.path.join(root, "mp3")
            os.makedirs(mp3)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", "sine=frequency=220:duration=1",
                            os.path.join(mp3, "grab.mp3")], check=True)
            cfg = json.load(open(os.path.join(root, "assets/voice/voices.json")))
            vid = cfg["cast"]["builder"]["voice_id"]
            sys.path.insert(0, os.path.join(HERE, "tools"))
            import make_voices
            ck = make_voices.cache_key({"text": "Grab a block!"}, vid, cfg)
            json.dump({"grab": {"cache": ck, "who": "builder", "voice_id": vid, "text": "Grab a block!"}},
                      open(os.path.join(mp3, "fetched.json"), "w"))
            rc, out = run("make_voices.py", root, "--from-mp3", mp3)
            ogg = os.path.join(root, "assets/voice/grab.ogg")
            check(rc == 0 and os.path.getsize(ogg) > 1000, "a downloaded MP3 becomes assets/voice/grab.ogg")
            page = open(os.path.join(root, "docs/voice-approval.md")).read()
            check("| Recorded | 1 |" in page, "and the page shows it recorded")
            rc, out = run("make_voices.py", root, "--dry-run")
            check("done   grab" in out, "a recorded line isn't recorded again")
        else:
            print("SKIP  ffmpeg isn't installed: the MP3 to OGG step wasn't tried")
    finally:
        shutil.rmtree(root)
    print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
