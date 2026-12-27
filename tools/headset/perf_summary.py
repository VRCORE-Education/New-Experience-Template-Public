#!/usr/bin/env python3
"""Frame rate per headset and per scene, against the 90 fps rule, from the samples tools/headset/pull-perf.sh copies
off the headsets (the Core SDK's one line a second, and the game's scene marks beside them).

  python3 tools/headset/perf_summary.py perf-samples/*.jsonl [--since=UNIX_SECONDS] [--tour=<laptop log>]

For each headset, then each scene it was in: seconds measured, the median frame rate, the slow end (the frame rate
the slowest 5 seconds in 100 fell to), the share of late frames (a frame the headset had to show twice), late
frames while the head was turning (the ones that make people feel sick: the target is 0), and what was drawn
(triangles, draw calls) and the scripts' time a frame. The first 5 seconds of each scene are left out (the change
of scene itself).

A scene passes when its median is within 5 fps of the headset's refresh rate (85 or more at 90 Hz) and no frame was
late while the head turned. Scenes come from the headset's own marks (scripts/foundation/perf_marks.gd); a run
from before those marks can give --tour=<the laptop log of tools/headset/tour.tscn> instead.
Exit code 1 if anything failed, 2 if there was nothing to read.
"""
import json
import re
import statistics
import sys
from collections import defaultdict

SKIP_S = 5.0


def load(files, since):
    samples = defaultdict(list)
    marks = defaultdict(list)
    for f in files:
        for line in open(f, encoding="utf-8", errors="replace"):
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                s = json.loads(line)
            except ValueError:
                continue
            key = (s.get("device", "?"), s.get("headset", "?"))
            if float(s.get("t", 0)) < since:
                if s.get("kind") == "scene":
                    marks[key].append((float(s.get("t", 0)), s.get("scene", "?")))   # the scene a run starts in
                continue
            if s.get("kind") == "scene":
                marks[key].append((float(s.get("t", 0)), s.get("scene", "?")))
            elif s.get("kind", "perf") == "perf":
                samples[key].append(s)
    return samples, marks


def tour_marks(path):
    out = []
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"\[tour\] (\S+) for \d+ s at ([0-9.]+)", line)
        if m:
            out.append((float(m.group(2)), m.group(1)))
        m = re.match(r"\[tour\] done at ([0-9.]+)", line)
        if m:
            out.append((float(m.group(1)), None))
    return sorted(out)


def low(values, pct=5):
    v = sorted(values)
    return v[min(len(v) - 1, int(len(v) * pct / 100))] if v else 0.0


def judge(ss):
    fps = [float(s.get("fps", 0)) for s in ss]
    hz = statistics.median(float(s.get("refresh", 90)) or 90 for s in ss)
    med = statistics.median(fps)
    tl = sum(int(s.get("turn_late_frames", 0)) for s in ss)
    row = {
        "secs": len(ss), "fps": med, "low": low(fps), "hz": hz,
        "late": sum(float(s.get("late_pct", 0)) for s in ss) / len(ss),
        "turn_late": tl,
        "tris": statistics.median(float(s.get("prims", 0)) for s in ss),
        "draws": statistics.median(float(s.get("draws", 0)) for s in ss),
        "scripts": statistics.median(float(s.get("process_ms", 0)) for s in ss),
    }
    why = []
    if med < hz - 5:
        why.append("median %.0f fps, under %.0f" % (med, hz - 5))
    if tl:
        why.append("%d late frames while turning" % tl)
    row["ok"] = not why
    row["why"] = "; ".join(why)
    return row


def line(name, r):
    verdict = "PASS" if r["ok"] else "FAIL (" + r["why"] + ")"
    return (f"  {name[:16]:16s} {r['secs']:5d} {r['fps']:5.1f} {r['low']:5.1f} {r['late']:6.1f} {r['turn_late']:5d} "
            f"{r['tris'] / 1000:6.0f}k {r['draws']:5.0f} {r['scripts']:6.1f}  {verdict}")


HEAD = (f"  {'scene':16s} {'secs':>5s} {'fps':>5s} {'slow':>5s} {'late%':>6s} {'turn':>5s} {'tris':>7s} {'draws':>5s} "
        f"{'script':>6s}  verdict")


def main():
    args = sys.argv[1:]
    files = [a for a in args if not a.startswith("--")]
    since = next((float(a.split("=", 1)[1]) for a in args if a.startswith("--since=")), 0.0)
    tour = next((a.split("=", 1)[1] for a in args if a.startswith("--tour=")), "")
    if not files:
        print(__doc__)
        return 2
    samples, marks = load(files, since)
    if not samples:
        print("No frame rate samples" + (" since the run started" if since else "") + ".")
        return 2
    laptop = tour_marks(tour) if tour else []
    failed = 0
    for key, ss in sorted(samples.items()):
        ss.sort(key=lambda s: float(s.get("t", 0)))
        whole = judge(ss)
        print(f"\n{key[0]} ({key[1]}): {whole['secs']} seconds, refresh {whole['hz']:.0f} Hz")
        print(HEAD)
        print(line("whole run", whole))
        own = sorted(set(marks.get(key, [])))
        ms = own if own else laptop
        if not ms:
            print("  (no scene marks: the whole run only)")
            failed += not whole["ok"]
            continue
        groups, order = defaultdict(list), []
        j = -1
        for s in ss:
            t = float(s.get("t", 0))
            while j + 1 < len(ms) and ms[j + 1][0] <= t:
                j += 1
            if j < 0 or ms[j][1] is None or t < ms[j][0] + SKIP_S:
                continue
            if ms[j][1] not in groups:
                order.append(ms[j][1])
            groups[ms[j][1]].append(s)
        for sc in order:
            r = judge(groups[sc])
            failed += not r["ok"]
            print(line(sc, r))
    print()
    print("Every scene held the frame rate." if not failed else "%d scene%s missed the frame rate rule (see FAIL above)." % (failed, "" if failed == 1 else "s"))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
