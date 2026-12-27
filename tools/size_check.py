#!/usr/bin/env python3
"""Keeps the game's download small. A school downloads every build to every
headset, often 40 of them over one school Wi-Fi, so every megabyte counts 40 times.

  python3 tools/size_check.py          warnings and the biggest files (run by tools/check.sh)
  python3 tools/size_check.py --top 30 more of the biggest files

Warns (does not fail) about:
  - a .wav file in the game (the headset build should carry .ogg: tools/make_voices.py and make_sfx.py make them);
  - a spoken line in stereo, or any .ogg above OGG_KBPS (Vorbis quality 2 to 3, mono, is plenty for a headset);
  - a picture over 1024 px on a side (the headset's size; 2048 only for a hero piece, docs/best-practices.md). New
    imports are held to 1024 by project.godot's [importer_defaults] anyway, so this catches older .import files;
  - a model (.glb, or a .gltf with its .bin) over 4 MB.
Fails on a .zip anywhere in Git (no zips, and never a bought art pack's).
Reads only the game's own files: no network, no cost. Folders Godot ignores (.gdignore: store/, tools/) and the
editor's own add-on binaries don't go to the headset and aren't counted.
"""
import os, struct, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OGG_KBPS = 112
TEX_PX = 1024
MODEL_MB = 4.0
PICTURES = (".png", ".jpg", ".jpeg", ".webp")
SKIP_DIRS = {".git", ".godot", "build", "headset-runs", "__pycache__", ".bin", "docs", "tests", "tools", "store"}   # not in a headset build


def game_files():
    for d, dirs, files in os.walk(ROOT):
        if ".gdignore" in files and d != ROOT:
            dirs[:] = []
            continue
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS and not x.startswith(".")]
        for f in files:
            if f.endswith(".import") or f.endswith(".uid"):
                continue
            yield os.path.join(d, f)


def picture_size(path):
    """(width, height) of a PNG, JPEG or WebP from its header, or None."""
    with open(path, "rb") as f:
        head = f.read(64)
        if head[:8] == b"\x89PNG\r\n\x1a\n":
            return struct.unpack(">II", head[16:24])
        if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
            if head[12:16] == b"VP8 ":
                w, h = struct.unpack("<HH", head[26:30])
                return w & 0x3FFF, h & 0x3FFF
            if head[12:16] == b"VP8L":
                b = head[21:25]
                return 1 + (((b[1] & 0x3F) << 8) | b[0]), 1 + (((b[3] & 0xF) << 10) | (b[2] << 2) | ((b[1] & 0xC0) >> 6))
            return None
        if head[:2] == b"\xff\xd8":
            f.seek(2)
            while True:
                m = f.read(4)
                if len(m) < 4 or m[0] != 0xFF:
                    return None
                n = struct.unpack(">H", m[2:4])[0]
                if m[1] in (0xC0, 0xC1, 0xC2):
                    d = f.read(5)
                    h, w = struct.unpack(">HH", d[1:5])
                    return w, h
                f.seek(n - 2, 1)
    return None


def ogg_info(path):
    """(channels, nominal kbps) of an Ogg Vorbis file, or None."""
    with open(path, "rb") as f:
        head = f.read(256)
    i = head.find(b"\x01vorbis")
    if i < 0:
        return None
    ch = head[i + 11]
    nominal = struct.unpack("<i", head[i + 20:i + 24])[0]
    return ch, nominal // 1000


def import_limited(path):
    """Whether Godot's import of a picture already holds it to TEX_PX (process/size_limit in its .import file)."""
    try:
        with open(path + ".import", encoding="utf-8") as f:
            for line in f:
                if line.startswith("process/size_limit="):
                    v = int(line.split("=", 1)[1].strip() or 0)
                    return 0 < v <= TEX_PX
    except (OSError, ValueError):
        pass
    return False


def mb(n):
    return n / (1024 * 1024)


def main():
    top = 12
    if "--top" in sys.argv:
        top = int(sys.argv[sys.argv.index("--top") + 1])
    warns, fails, sizes = [], [], []
    total = 0
    for p in game_files():
        rel = os.path.relpath(p, ROOT)
        n = os.path.getsize(p)
        ext = os.path.splitext(p)[1].lower()
        if rel.startswith("addons" + os.sep) and ext in (".so", ".dll", ".dylib", ".framework", ".a", ".lib"):
            continue   # editor and other platforms' add-on binaries: the headset's own are packed by the exporter
        total += n
        sizes.append((n, rel))
        if ext == ".wav":
            warns.append("%s: a .wav (%.1f MB). Use .ogg in the game (Vorbis, mono for a placed sound)" % (rel, mb(n)))
        elif ext == ".ogg":
            info = ogg_info(p)
            if info:
                ch, kbps = info
                if ch > 1 and (os.sep + "voice" + os.sep) in p:
                    warns.append("%s: a spoken line in stereo. Mono halves it (tools/make_voices.py makes mono)" % rel)
                if kbps > OGG_KBPS:
                    warns.append("%s: %d kbps. Vorbis quality 2 to 3 (about 64 to 96 kbps) is plenty" % (rel, kbps))
        elif ext in PICTURES:
            wh = picture_size(p)
            if wh and max(wh) > TEX_PX and not import_limited(p):
                warns.append("%s: %d x %d px. Headset pictures are %d px (2048 only for a hero piece)" % (rel, wh[0], wh[1], TEX_PX))
        elif ext in (".glb", ".gltf"):
            m = n
            if ext == ".gltf" and os.path.exists(p[:-5] + ".bin"):
                m += os.path.getsize(p[:-5] + ".bin")
            if mb(m) > MODEL_MB:
                warns.append("%s: %.1f MB. Keep a model under %.0f MB (fewer triangles, smaller pictures)" % (rel, mb(m), MODEL_MB))
    try:
        tracked = subprocess.run(["git", "ls-files"], cwd=ROOT, capture_output=True, text=True).stdout.split("\n")
    except OSError:
        tracked = []
    for t in tracked:
        if t.lower().endswith(".zip"):
            fails.append("%s: a zip in Git. Never commit a zip (and never a bought art pack)" % t)
    for w in warns:
        print("WARN  " + w)
    for f in fails:
        print("FAIL  " + f)
    print("The game's own files: %.1f MB in %d files. The biggest:" % (mb(total), len(sizes)))
    for n, rel in sorted(sizes, reverse=True)[:top]:
        print("  %7.2f MB  %s" % (mb(n), rel))
    print("size_check: %s (%d warnings)" % ("FAIL" if fails else "PASS", len(warns)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
