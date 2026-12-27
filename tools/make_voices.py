#!/usr/bin/env python3
"""Record the game's approved spoken lines with ElevenLabs, into assets/voice/<id>.ogg.

  python3 tools/make_voices.py --dry-run               what would be recorded and what it would cost (no API calls)
  python3 tools/make_voices.py --yes                   record every approved line that is new or changed
  python3 tools/make_voices.py --yes --only id1,id2    record just these lines
  python3 tools/make_voices.py --yes --fetch-to DIR    only download the MP3s into DIR (a computer without ffmpeg)
  python3 tools/make_voices.py --from-mp3 DIR          turn MP3s from --fetch-to into the game's OGG files (no API calls)
  python3 tools/make_voices.py --language fr --yes     record the second language's lines (below)

Without --yes it only shows the plan, so it never spends credits by accident. ElevenLabs is a paid service: run it
with --yes only when the game's owner has said go.

The lines come from tools/voice_lines.py (it runs first, so the list is always fresh). Only lines the owner approved,
with exactly the approved words and speaker (assets/voice/approved.json), are ever sent; the others are listed as
waiting. The cast and settings are assets/voice/voices.json: the three guides have a place there, waiting
for your own voices. A speaker in cast may carry its own "model" and "settings" (for a voice that needs them). A line already recorded with the same words, voice, model and settings is skipped
(assets/voice/manifest.json), so re-running only pays for new or changed lines. Lines in voices.json's "hold" are
skipped. The game reads the manifest too: a recording whose words don't match the line any more isn't played (the
subtitle shows alone), so students never hear old words.

A second language (the Play tab's Language setting, docs/voices-music-sound.md): its words are in
assets/voice/text_<language>.json ({line id: words}), and --language records them into assets/voice/<language>/, with
the same voices (use a multilingual model in voices.json). Only lines whose own words the owner approved and that have
a translation are recorded; the owner checks the translations before saying go. Its manifest is
assets/voice/<language>/manifest.json, so a changed translation is recorded again.

The API key: ELEVENLABS_API_KEY, or --key-file PATH (a text file with only the key in it). It is never printed or
written anywhere. Never commit it. Encoding needs ffmpeg (with libvorbis, or oggenc as a fallback).
"""
import argparse, hashlib, json, os, subprocess, sys, tempfile, urllib.request, urllib.error

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import voice_lines  # noqa: E402

API = "https://api.elevenlabs.io/v1"


def speaker_cfg(cfg, who):
    """The model and settings for one speaker: voices.json's own, or the speaker's "model" / "settings" in cast when
    a voice needs its own (a livelier hero on a more expressive model, say)."""
    c = cfg.get("cast", {}).get(who, {})
    return {"model": c.get("model", cfg["model"]), "settings": c.get("settings", cfg["settings"])}


def cache_key(line, voice_id, cfg):
    blob = json.dumps([line["text"], voice_id, cfg["model"], cfg["settings"]], sort_keys=True)
    return hashlib.sha1(blob.encode()).hexdigest()


def tts(key, text, voice_id, cfg):
    req = urllib.request.Request(
        API + "/text-to-speech/%s?output_format=mp3_44100_128" % voice_id, method="POST",
        data=json.dumps({"text": text, "model_id": cfg["model"], "voice_settings": cfg["settings"]}).encode(),
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "audio/mpeg"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def to_ogg(mp3_path, dest):
    # Mono, silence trimmed at the ends, levelled so every speaker sits at the same loudness. Vorbis
    # quality 2 (about 64 kbps mono): clear speech at about half the size of quality 4 (8 Dec 2026, a smaller download).
    base = ["ffmpeg", "-y", "-loglevel", "error", "-i", mp3_path, "-ac", "1", "-ar", "44100",
            "-af", "silenceremove=start_periods=1:start_threshold=-50dB,areverse,"
                   "silenceremove=start_periods=1:start_threshold=-50dB,areverse,"
                   "loudnorm=I=-18:TP=-2:LRA=11"]
    if subprocess.run(base + ["-c:a", "libvorbis", "-q:a", "2", dest]).returncode != 0:
        wav = dest[:-4] + ".wav"
        try:
            subprocess.run(base + [wav], check=True)
            subprocess.run(["oggenc", "-Q", "-q", "2", "-o", dest, wav], check=True)
        finally:
            if os.path.exists(wav):
                os.unlink(wav)


def main():
    ap = argparse.ArgumentParser(description="Record the approved spoken lines with ElevenLabs.")
    ap.add_argument("--root", default=voice_lines.ROOT, help=argparse.SUPPRESS)
    ap.add_argument("--dry-run", action="store_true", help="show the plan and the cost only (the default without --yes)")
    ap.add_argument("--yes", action="store_true", help="really record (paid): only with the owner's go-ahead")
    ap.add_argument("--only", default="")
    ap.add_argument("--force", action="store_true", help="record again even if unchanged")
    ap.add_argument("--key-file", default="")
    ap.add_argument("--fetch-to", default="")
    ap.add_argument("--from-mp3", default="")
    ap.add_argument("--language", default="", help="a second language's id: its words from assets/voice/text_<id>.json")
    a = ap.parse_args()
    p = voice_lines.paths(a.root)

    lines, problems = voice_lines.write(a.root)
    if problems:
        for x in problems:
            print("FAIL  " + x)
        sys.exit("Fix the problems above first (they are on docs/voice-approval.md too).")
    cfg = voice_lines.load(p["voices"], {})
    approved = voice_lines.load(p["approved"], {})
    if a.language:
        # the second language: the translated words, approved through their own line's approval, in their own folder
        texts = voice_lines.load(os.path.join(p["voice"], "text_%s.json" % a.language), {})
        if not texts:
            sys.exit("No words for %s: write assets/voice/text_%s.json ({line id: words}) first" % (a.language, a.language))
        out = []
        for l in lines:
            if l["id"] in texts:
                ap_ = approved.get(l["id"], {})
                if ap_.get("text") == l["text"] and ap_.get("who") == l["who"]:
                    approved[l["id"]] = dict(ap_, text=texts[l["id"]])
                out.append(dict(l, text=texts[l["id"]]))
        lines = out
        p = dict(p, voice=os.path.join(p["voice"], a.language), manifest=os.path.join(p["voice"], a.language, "manifest.json"))
        os.makedirs(p["voice"], exist_ok=True)
    manifest = voice_lines.load(p["manifest"], {})
    hold = cfg.get("hold", {})
    only = set(x for x in a.only.split(",") if x)

    if a.from_mp3:
        fetched = voice_lines.load(os.path.join(a.from_mp3, "fetched.json"), {})
        for k, entry in sorted(fetched.items()):
            to_ogg(os.path.join(a.from_mp3, k + ".mp3"), os.path.join(p["voice"], k + ".ogg"))
            manifest[k] = entry
            print("ok", k)
        voice_lines.save(p["manifest"], manifest)
        voice_lines.write(a.root)
        return

    todo, chars, waiting = [], 0, 0
    rows = []
    for l in lines:
        if only and l["id"] not in only:
            continue
        vid = cfg.get("cast", {}).get(l["who"], {}).get("voice_id")
        ap_ = approved.get(l["id"], {})
        ok = ap_.get("text") == l["text"] and ap_.get("who") == l["who"]
        ck = cache_key(l, vid, speaker_cfg(cfg, l["who"])) if vid else ""
        dest = os.path.join(p["voice"], l["id"] + ".ogg")
        if l["id"] in hold:
            state = "hold"
        elif not vid:
            state = "nocast"      # the speaker has no ElevenLabs voice yet
        elif not a.force and manifest.get(l["id"], {}).get("cache") == ck and os.path.exists(dest):
            state = "done"
        elif not ok:
            state = "wait"        # needs the owner's approval first
            waiting += 1
        else:
            state = "new"
            todo.append((l, vid, ck))
            chars += len(l["text"])
        rows.append("%-6s %-24s %-9s %4d  %s" % (state, l["id"], l["who"], len(l["text"]), l["text"][:60]))
    rate = voice_lines.CREDITS_PER_CHAR.get(cfg.get("model", ""), 1.0)
    dry = a.dry_run or not a.yes
    if dry:
        print("\n".join(rows))
        print("(new = approved, will be recorded; wait = needs approval first; done = already recorded; "
              "hold = kept back; nocast = the speaker has no voice yet)")
    print("%d lines to record, %d characters, about %d ElevenLabs credits. %d lines wait for approval "
          "(docs/voice-approval.md)." % (len(todo), chars, round(chars * rate), waiting))
    if not todo:
        return
    if dry:
        print("Nothing was recorded. Add --yes to record (paid: only with the owner's go-ahead).")
        return

    key = os.environ.get("ELEVENLABS_API_KEY", "")
    if a.key_file:
        with open(os.path.expanduser(a.key_file)) as f:
            key = f.read().strip()
    if not key:
        sys.exit("No API key: set ELEVENLABS_API_KEY or pass --key-file")

    fetched = {}
    if a.fetch_to:
        os.makedirs(a.fetch_to, exist_ok=True)
        fetched = voice_lines.load(os.path.join(a.fetch_to, "fetched.json"), {})
    for l, vid, ck in todo:
        entry = {"cache": ck, "who": l["who"], "voice_id": vid, "text": l["text"]}
        if a.fetch_to and fetched.get(l["id"], {}).get("cache") == ck and \
                os.path.exists(os.path.join(a.fetch_to, l["id"] + ".mp3")):
            continue   # already downloaded on an earlier run that stopped partway
        try:
            mp3 = tts(key, l["text"], vid, speaker_cfg(cfg, l["who"]))
        except urllib.error.HTTPError as e:
            sys.exit("ElevenLabs said %s on %s: %s" % (e.code, l["id"], e.read()[:300].decode(errors="replace")))
        if a.fetch_to:
            with open(os.path.join(a.fetch_to, l["id"] + ".mp3"), "wb") as f:
                f.write(mp3)
            fetched[l["id"]] = entry
            voice_lines.save(os.path.join(a.fetch_to, "fetched.json"), fetched)   # per line: a stop loses nothing
        else:
            with tempfile.NamedTemporaryFile(suffix=".mp3", delete=False) as t:
                t.write(mp3)
            try:
                to_ogg(t.name, os.path.join(p["voice"], l["id"] + ".ogg"))
            finally:
                os.unlink(t.name)
            manifest[l["id"]] = entry
            voice_lines.save(p["manifest"], manifest)
        print("ok", l["id"])
    voice_lines.write(a.root)


if __name__ == "__main__":
    main()
