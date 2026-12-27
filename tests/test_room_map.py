"""tools/room_map.py: a made-up map of an L-shaped room comes out the right size, and the numbers it gives for [gym] put
the plan on the room. Run: python3 tests/test_room_map.py"""
import importlib.util, json, math, os, struct, subprocess, sys, tempfile, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = os.path.join(ROOT, "tools", "room_map.py")
spec = importlib.util.spec_from_file_location("room_map", TOOL)
room = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(room)

fails = 0


def check(ok, what):
    global fails
    print(("PASS  " if ok else "FAIL  ") + what)
    fails += not ok


# an L-shaped room, 5 x 8 m, as a headset would scan it: turned 31 degrees and nowhere near the scan's zero
L = [(0, 0), (5, 0), (5, 3), (3, 3), (3, 8), (0, 8)]
scan = [(p[0] + 2.0, p[1] - 1.0) for p in (room.turn(math.radians(31), q) for q in L)]
origin = {"rw": math.cos(0.4), "ry": math.sin(0.4), "x": 0.7, "z": -1.9}
with tempfile.TemporaryDirectory() as tmp:
    path = os.path.join(tmp, "map.zip")
    pts = scan + scan[:1]     # the file closes the outline with its first corner
    with zipfile.ZipFile(path, "w") as z:
        z.writestr("0.finchz", b"\0" * 144 + struct.pack("<II", len(pts), 0) + b"".join(struct.pack("<3d", x, y, 0) for x, y in pts))
        z.writestr("origin_offset.txt", json.dumps(origin))
    m = room.from_zip(path)
    said = subprocess.run([sys.executable, "-I", TOOL, path], capture_output=True, text=True).stdout
check(len(m["corners"]) == 6, "six corners, without the one that closes the outline")
plan = room.straight(room.on_headset(m))
w, l = room.size(plan)
check(abs(w - 5) < 0.01 and abs(l - 8) < 0.01, "5 x 8 m, the long side along z (%.2f x %.2f)" % (w, l))
check(abs(room.area(plan) - 30) < 0.05, "30 square metres (%.2f)" % room.area(plan))
yaw, off, worst = room.fit(room.on_headset(m), plan)
check(worst < 0.005, "[gym] puts every corner of the plan on the room (%.1f mm)" % (worst * 1000))
# as Godot does it: the headset's place on the map, turned by yaw_degrees and shifted
q = room.turn(math.radians(yaw), room.on_headset(m)[2])
check(math.hypot(q[0] + off[0] - plan[2][0], q[1] + off[1] - plan[2][1]) < 0.005, "and one corner by hand")
check("5.00 x 8.00 m" in said and "yaw_degrees" not in said, "a look at a map changes nothing and says its size")
bent = [list(p) for p in plan]
bent[2][0] += 1.5
check(room.fit(room.on_headset(m), bent)[2] > 0.1, "a plan of another shape is noticed")
print("ALL PASS" if not fails else "%d FAILED" % fails)
sys.exit(1 if fails else 0)
