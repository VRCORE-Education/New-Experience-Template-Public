extends SceneTree
## godot --headless --path . -s tests/test_classmates.gd
## The class drawn as kid avatars (Classmates): every student gets a whole avatar from their look (or
## their seat's own look), the parts follow the head and hands, a ghost and a hidden classmate are drawn as such,
## worn items follow the head, and a class of 40 in the gym stays inside the draw-call budget the old stand-in
## bodies had (2 draws a student, 80 for 40). Exits 1 if anything fails.

const BUDGET_DRAWS := 80
## The worst view: all 40 within the full avatar's few metres, no two looks alike (it can't happen in a gym of 40
## spread out; a guard so a change doesn't let it grow).
const WORST_DRAWS := 110

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _class(n: int, spread: Vector2) -> Array:
	var out := []
	for i in n:
		var seat := i + 2
		var x := -spread.x * 0.5 + spread.x * float(i % 8) / 7.0
		var z := -spread.y * 0.5 + spread.y * float(i / 8) / 4.0
		out.append({"seat": seat, "head": Vector3(x, 1.3 + 0.01 * (i % 5), z), "hq": Quaternion(Vector3.UP, 0.1 * i),
			"lh": Vector3(x - 0.2, 0.9, z - 0.2), "rh": Vector3(x + 0.2, 0.9, z - 0.2)})
	return out

func _frames(c: Node, n: int) -> void:
	for i in n:
		c.call("_draw_all", 1.0 / 90.0)

func _run() -> void:
	var net: Node = root.get_node("/root/Net")
	var cls: GDScript = load("res://scripts/foundation/classmates.gd")
	var c: Node3D = cls.new()
	root.add_child(c)
	c.set("force_legs", 1)

	# a whole class across the gym, with no looks picked yet: every seat still gets a full avatar
	c.call("update", _class(40, Vector2(11.0, 17.0)), Vector3(0, 1.6, 0))
	_frames(c, 3)
	var info: Dictionary = c.get("draw_info")
	check(info.size() == 40, "40 classmates drawn (%d)" % info.size())
	var near_ok := true
	var far_n := 0
	for seat in info:
		var d: Dictionary = info[seat]
		if bool(d.far):
			far_n += 1
		elif str((d.keys as Dictionary).body) == "" or str((d.keys as Dictionary).head) == "" or str((d.keys as Dictionary).hair) == "":
			near_ok = false
	check(near_ok, "everyone near has a top, a face and a hairstyle")
	check(far_n > 0 and far_n < 40, "students across the gym are the far avatar, near ones the full one (%d far)" % far_n)
	var cost: Dictionary = c.call("cost")
	print("      a class of 40 across the gym: %d draw calls, %d triangles" % [int(cost.draw_calls), int(cost.triangles)])
	check(int(cost.draw_calls) <= BUDGET_DRAWS, "a class of 40 across the gym is within %d draw calls (%d)" % [BUDGET_DRAWS, int(cost.draw_calls)])

	# the worst view: all 40 within the full avatar's range, every look different
	var looks := {}
	for i in 40:
		looks[i + 2] = {"v": 1, "build": i % 2, "face": i % 8, "hat": i % 11, "cloth": i % 12, "hair": i % 7, "hair_col": i % 8, "skin": i % 8, "trim": i % 12}
	net.set("looks", looks)
	c.call("update", _class(40, Vector2(9.0, 9.0)), Vector3(0, 1.6, 0))
	_frames(c, 40)   # looks are read again within half a second
	cost = c.call("cost")
	print("      the worst view (40 near, every look different): %d draw calls, %d triangles" % [int(cost.draw_calls), int(cost.triangles)])
	check(int(cost.draw_calls) <= WORST_DRAWS, "the worst view stays within %d draw calls" % WORST_DRAWS)
	c.set("force_legs", 0)
	_frames(c, 2)
	var waist: Dictionary = c.call("cost")
	print("      the same, waist up (low and medium graphics): %d draw calls, %d triangles" % [int(waist.draw_calls), int(waist.triangles)])
	check(int(waist.triangles) < int(cost.triangles), "waist up draws fewer triangles")
	c.set("force_legs", 1)

	# a picked look changes the parts: seat 2 is a girl in a skirt
	looks[2] = {"v": 1, "build": 1, "face": 0, "hat": 0, "cloth": 8, "hair": 0, "hair_col": 0, "skin": 0, "trim": 0}
	net.set("looks", looks)
	c.call("update", [{"seat": 2, "head": Vector3(0, 1.3, -1.5), "hq": Quaternion(), "lh": Vector3.ZERO, "rh": Vector3.ZERO}], Vector3(0, 1.6, 0))
	_frames(c, 31)
	info = c.get("draw_info")
	check(info.size() == 1, "a classmate who left is no longer drawn (%d drawn)" % info.size())
	var keys: Dictionary = (info[2] as Dictionary).keys
	check(str(keys.legs).ends_with("sk_bottom_1_8.res"), "a picked look draws its own bottoms (%s)" % str(keys.legs).get_file())

	# the head and the body follow the snapshot
	var pose: Array = (info[2] as Dictionary).pose
	check(((pose[1] as Transform3D).origin - Vector3(0, 1.3, -1.5)).length() < 0.01, "the head is where their head is")

	# a hat follows the head
	c.call("wear", 2, "hat", func() -> Node3D:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		return m)
	_frames(c, 2)
	check(bool(c.call("is_wearing", 2, "hat")), "a classmate can wear a hat")

	# ghosts: half-faded, and hidden
	cls.set("ghost_for", func(_h: Vector3) -> float: return 0.5)
	_frames(c, 2)
	info = c.get("draw_info")
	check(info.has(2) and float((info[2] as Dictionary).ghost) == 0.5, "a ghost is drawn as one")
	cls.set("ghost_for", func(_h: Vector3) -> float: return 0.0)
	_frames(c, 2)
	info = c.get("draw_info")
	check(not info.has(2), "a ghost faded right out is not drawn or posed")
	cls.set("ghost_for", Callable())

	# a game that draws classmates its own way
	c.set("drawn", false)
	c.call("update", _class(10, Vector2(4.0, 4.0)), Vector3(0, 1.6, 0))
	_frames(c, 2)
	check(int(c.get("count")) == 10 and (c.get("draw_info") as Dictionary).is_empty(), "drawn = false counts but draws nothing")

	# the Avatar UI's rows step CoreLook's own fields
	var look_s: GDScript = load("res://scripts/foundation/avatar_look.gd")
	var lk: Dictionary = look_s.call("avatar_step", "body", {}, 1)
	check(lk.has("build") and not lk.has("body"), "the Avatar UI's Body row writes CoreLook's build")
	check(int(look_s.call("avatar_count", "top", lk)) == 11, "eleven tops to pick from")

	c.queue_free()
	await process_frame
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
