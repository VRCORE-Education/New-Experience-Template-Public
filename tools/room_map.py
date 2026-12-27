#!/usr/bin/env python3
"""A real room's Pico map: how big the room is, and how a floor plan drawn for the game stands on it.

  python3 -I tools/room_map.py MAP.zip          the room's corners and size, printed. MAP.zip is Core Launcher's
                                                data/maps/<id>.zip (or the map saved from the headset).
  python3 -I tools/room_map.py MAP.zip --save   the same, and keeps the corners in config/room_map.json with a first
                                                "plan": the room's outline turned straight, its middle at 0, 0
  python3 tools/room_map.py                     works out [gym] in config/game.cfg from config/room_map.json, so the
                                                plan stands on the real room corner for corner. It prints the three
                                                numbers to paste; nothing is changed.

"plan" is the room's outline in the game's own frame, [x, z] in metres with -z the front, one entry for each corner of the
map in the same order. Turn or move it if the game wants the room another way round, then run the tool again.

A Pico map keeps its marked floor in the scan's own frame (0.finchz: x, y, with z up), and beside it the middle and direction
chosen for the play space (origin_offset.txt). A headset's place on the map is measured from that chosen middle, so a point
goes (x, y) -> (x, -y) on the floor, then the turn, then the shift. Leaving that out had one game 83 degrees round
and 3.7 m off in its first headset run. A map made again needs new numbers, and before anyone plays,
one person walks the edge in a headset with somebody beside them.
"""
import json, math, os, struct, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAVED = os.path.join(ROOT, "config", "room_map.json")


def turn(a, p):
    c, s = math.cos(a), math.sin(a)
    return (c * p[0] + s * p[1], -s * p[0] + c * p[1])     # a yaw seen from above, as Godot turns


def on_headset(m):
    """The map's corners as a headset on it measures them: [x, z] from the middle chosen for the play space."""
    o = m["origin"]
    a = 2 * math.atan2(o["ry"], o["rw"])
    return [(q[0] + o["x"], q[1] + o["z"]) for q in (turn(a, (x, -y)) for x, y in m["corners"])]


def fit(p, g):
    """The turn (degrees) and shift that put corners p on corners g, and the worst corner's miss in metres."""
    n = len(p)
    pm, gm = [sum(q[i] for q in p) / n for i in (0, 1)], [sum(q[i] for q in g) / n for i in (0, 1)]
    c = s = 0.0
    for a, b in zip(p, g):
        ax, az, bx, bz = a[0] - pm[0], a[1] - pm[1], b[0] - gm[0], b[1] - gm[1]
        c += bx * ax + bz * az
        s += bx * az - bz * ax
    yaw = math.atan2(s, c)
    r = turn(yaw, pm)
    off = (gm[0] - r[0], gm[1] - r[1])
    worst = max(math.hypot(q[0] + off[0] - b[0], q[1] + off[1] - b[1]) for q, b in ((turn(yaw, a), b) for a, b in zip(p, g)))
    return math.degrees(yaw), off, worst


def from_zip(path):
    z = zipfile.ZipFile(path)
    d = z.read("0.finchz")
    n = struct.unpack_from("<I", d, 144)[0]
    pts = [struct.unpack_from("<2d", d, 152 + 24 * i) for i in range(n)]
    if len(pts) > 1 and math.dist(pts[0], pts[-1]) < 1e-6:
        pts.pop()
    if len(pts) < 3:
        sys.exit("this map has no marked floor")
    o = json.loads(z.read("origin_offset.txt"))
    return {"corners": [[round(a, 3) for a in p] for p in pts], "origin": {k: float(o[k]) for k in ("rw", "ry", "x", "z")}}


def straight(corners):
    """The outline turned so its walls run along x and z (the long side along z, as the gym), its middle at 0, 0."""
    # the wall direction that most metres of wall agree on, a quarter turn being the same direction
    c = s = 0.0
    for a, b in zip(corners, corners[1:] + corners[:1]):
        d, w = math.atan2(b[1] - a[1], b[0] - a[0]), math.dist(a, b)
        c += w * math.cos(4 * d)
        s += w * math.sin(4 * d)
    pts = [turn(math.atan2(s, c) / 4, p) for p in corners]
    if size(pts)[0] > size(pts)[1]:
        pts = [(-z, x) for x, z in pts]
    mid = [(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in (0, 1)]
    return [[round(p[0] - mid[0], 3), round(p[1] - mid[1], 3)] for p in pts]


def size(pts):
    return [max(p[i] for p in pts) - min(p[i] for p in pts) for i in (0, 1)]


def area(pts):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))) / 2


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if args:
        m = from_zip(args[0])
        m["plan"] = straight(on_headset(m))
        w, l = size(m["plan"])
        print("The room is %.2f x %.2f m at its widest (%.1f x %.1f ft), %.1f square metres, %d corners."
              % (w, l, w / 0.3048, l / 0.3048, area(m["plan"]), len(m["plan"])))
        print("Its outline, straightened, from its middle (metres, x then z):")
        for p in m["plan"]:
            print("  %6.2f %6.2f" % tuple(p))
        if "--save" not in sys.argv:
            return
        with open(SAVED, "w") as f:
            json.dump(m, f, indent=1)
            f.write("\n")
        print("Saved: config/room_map.json")
    elif not os.path.isfile(SAVED):
        sys.exit("no config/room_map.json yet: run this on the map's zip with --save first")
    else:
        m = json.load(open(SAVED))
    if len(m["plan"]) != len(m["corners"]):
        sys.exit("the map has %d corners and the plan has %d: they aren't the same floor" % (len(m["corners"]), len(m["plan"])))
    yaw, off, worst = fit(on_headset(m), m["plan"])
    print("[gym] in config/game.cfg:\nyaw_degrees=%.3f\noffset_x=%.3f\noffset_z=%.3f\n; every corner within %.1f cm"
          % (yaw, off[0], off[1], worst * 100))
    if worst > 0.1:
        sys.exit("the plan isn't the shape of the real room: check its corners and their order")


if __name__ == "__main__":
    main()
