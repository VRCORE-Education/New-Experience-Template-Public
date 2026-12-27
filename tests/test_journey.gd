extends SceneTree
## godot --headless --path . -s tests/test_journey.gd
## The Journey kit (many scenes, each student at their own pace; docs/journey.md), on the small example:
##   the shared rules   two Sims fed one log agree; marks, tries, holds and places; junk ignored; the teacher's jump
##   the class's clock  things on a path never stop or jump between the class's messages
##   the hallway        its size follows the student's steps without a jump, there and back
##   walking            one student goes scene, hallway, scene and back again on their own feet
## Everything in the scenes themselves is checked by tools/journey_check.gd.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

const HZ := 90.0

var fails := 0
var journey: GDScript

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	journey = load("res://scripts/journey/journey.gd")
	load("res://scripts/game/example/journey_example.gd").setup()
	await _rules()
	_clock()
	_hall_curve()
	await _hall()
	await _walk()
	await _speed_test()
	load("res://scripts/game/game.gd").shutdown()
	print("journey: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

func _rules() -> void:
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in [1, 2]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sims: Array = []
	for i in 2:
		var s: Node = (load("res://scripts/foundation/sim.gd") as GDScript).new()
		root.add_child(s)
		journey.install_sim(s)
		sims.append(s)
	await process_frame
	var plan: RefCounted = journey.plan_of(1)
	var core: Array = ["find_bird", "find_beetle", "apart_bird"].map(func(n: String) -> int: return plan.mark(n))
	for i in 12:
		for s in sims:
			if i == 2:
				s._on_client_event(1, "where", {"seat": 1, "w": 1.0})   # numbers come back from the log as floats
				for m in core:
					s._on_client_event(1, "mark", {"seat": 1, "s": 1.0, "m": float(m)})
				s._on_client_event(1, "try", {"seat": 1, "s": 1, "k": 0, "ok": 0, "w": 2})
				s._on_client_event(1, "try", {"seat": 1, "s": 1, "k": 0, "ok": 1, "w": -1})
				s._on_client_event(1, "hold", {"seat": 1, "h": 1.0, "o": "m_bird", "a": 1.0})
				# junk
				s._on_client_event(2, "where", {"seat": 2, "w": 99})
				s._on_client_event(2, "mark", {"seat": 2, "s": 2, "m": 0})    # a hallway keeps no marks
				s._on_client_event(2, "mark", {"seat": 2, "s": 1, "m": 5000})
				s._on_client_event(2, "hold", {"seat": 2, "h": 7, "o": "x"})
				s._on_client_event(2, "hold", {"seat": 2, "h": 0, "o": "x".repeat(200)})
			s.core_step(0.1)
	var js: Dictionary = sims[0].system("journey").state()
	var sys: GDScript = load("res://scripts/journey/journey_system.gd")
	var mine: Array = sys.marks_of(js, 1, "meadow")
	check(mine.size() == 3 and plan.core_done(mine), "a student's marks are kept, and the first jobs open the door (%s)" % [mine])
	check(sys.where_of(js, 1) == 1 and sys.where_of(js, 2) == 0, "each student is in their own place (%s)" % [js.where])
	check(js.tries["1"].meadow["0"] == [2, 0], "a try counts, and whether the first was right (%s)" % [js.tries])
	check(js.holds.get("1") == ["", 0, "m_bird", 1] and not js.holds.has("2") and not js.marks.has("2"), "what a hand holds is shared, junk is not (%s)" % [js.holds])
	check(sims[0].digest() == sims[1].digest(), "two Sims agree")
	check(journey.report_lines(sims[0], "play") == ["1 student finished the first jobs in The Meadow."], "the teacher's report says so (%s)" % [journey.report_lines(sims[0], "play")])
	for s in sims:
		s.system("journey").on_scene("wrap")
	js = sims[0].system("journey").state()
	check(sys.where_of(js, 1) == 3 and sys.where_of(js, 2) == 3 and js.holds.is_empty(), "the teacher's scene button moves the whole class")
	check(sims[0].digest() == sims[1].digest(), "and the two Sims still agree")
	var got: Array = range(plan.marks().size()).filter(func(i: int) -> bool: return plan.marks()[i][0] != "achievement")
	check(plan.all_done(got, {}) and not plan.all_done(got.slice(1), {}), "a scene is done when every mark is in")
	# a simulated student works its way through every place from the plans alone
	var bots: GDScript = load("res://scripts/journey/journey_bots.gd")
	var student := Node.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seen := {}
	for t in 3000:
		bots.act(student, float(t), rng)
		seen[int(student.get_meta("journey_w", 0))] = true
	check(seen.size() == 4, "a simulated student gets through every place (%s)" % [seen.keys()])
	student.free()
	for s in sims:
		s.queue_free()
	net.core = false
	net.players = {}

func _clock() -> void:
	var jp: Node3D = (load("res://scripts/journey/journey_play.gd") as GDScript).new()
	var every: float = (load("res://scripts/foundation/sim.gd") as GDScript).SYNC_EVERY
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	var slow := INF
	var fast := 0.0
	var next_msg := 0.0
	jp._hear_clock(100.0, false, 0)
	jp._run_clock(1.0 / HZ, 0)
	for f in range(1, int(60 * HZ)):
		var now := f / HZ
		if now >= next_msg:
			next_msg += every
			jp._hear_clock(100.0 + now - rng.randf_range(0.0, 0.1), false, int(now * 1e6))
		var was: float = jp.class_t
		jp._run_clock(1.0 / HZ, int(now * 1e6))
		slow = minf(slow, (jp.class_t - was) * HZ)
		fast = maxf(fast, (jp.class_t - was) * HZ)
	check(slow > 0.7 and fast < 1.3, "the clock never stops or jumps between messages (pace %.2f to %.2f)" % [slow, fast])
	jp._hear_clock(500.0, true, int(100e6))
	jp._run_clock(1.0 / HZ, int(105e6))
	check(is_equal_approx(jp.class_t, 500.0), "a paused class holds everything still, and a big gap is met at once")
	jp.free()

func _hall_curve() -> void:
	var hw: GDScript = load("res://scripts/journey/hall_walk.gd")
	var w: RefCounted = hw.new(27.0)
	w.enter(false)
	w.follow(Vector2(0, 10), 10.0, 1.0 / HZ)
	var a: float = w.at
	for i in int(20.0 * HZ):
		var x := 0.05 * sin(float(i) / HZ * 2.0)
		w.follow(Vector2(0, 10.0 + x), 10.0 + x, 1.0 / HZ)
	check(absf(w.at - a) < 0.001, "standing with a swaying head, the size holds")
	for i in int(2.0 * HZ):
		w.follow(Vector2(0, 10.0), 13.0, 1.0 / HZ)
	check(absf(w.at - a) < 0.01, "a corner cut moves nothing until the student walks")

## The way a student really walks the hallway: corners cut, head swaying, a stop to look round.
func _path(speed: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in (load("res://scripts/journey/journey_hall.gd") as GDScript).LINE:
		pts.append(Vector2(p[0], p[1]))
	for k in 3:
		var o := PackedVector2Array([pts[0]])
		for i in pts.size() - 1:
			o.append(pts[i].lerp(pts[i + 1], 0.25))
			o.append(pts[i].lerp(pts[i + 1], 0.75))
		o.append(pts[-1])
		pts = o
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var d := (pts[i + 1] - pts[i]).normalized()
		var n := maxi(1, int(pts[i].distance_to(pts[i + 1]) / speed * HZ))
		for j in n:
			out.append(pts[i].lerp(pts[i + 1], float(j) / n) + d.orthogonal() * 0.04 * sin(float(out.size()) / HZ * TAU))
	return out

func _hall() -> void:
	var hs: GDScript = load("res://scripts/journey/journey_hall.gd")
	for smaller in [2.0, 10.0, 0.2]:
		journey.places[2].smaller = smaller
		var h: Node3D = hs.new()
		h.setup(2, null)
		root.add_child(h)
		h.build()
		await process_frame
		for speed in [0.6, 1.5]:
			for back in [false, true]:
				var ps := _path(speed)
				if back:
					ps.reverse()
				var total: float = hs.length()
				var walk: RefCounted = (load("res://scripts/journey/hall_walk.gd") as GDScript).new(total)
				var s := total if back else 0.0
				h.grow(walk.enter(back))
				var node: Node3D = h.walls[0].node
				var was := node.scale.y
				var worst := 0.0
				for q in ps:
					s = hs.progress(q, -1.0 if walk.fresh() else s)
					h.grow(walk.follow(q, s, 1.0 / HZ))
					worst = maxf(worst, absf(log(node.scale.y / was)))
					was = node.scale.y
				var end: float = walk.eased(walk.at, total) / total
				check(worst < 0.0032 * maxf(speed, 0.7) and absf(end - (0.0 if back else 1.0)) < 0.02,
					"a hallway %s times smaller, %.1f m/s%s: no jump (most %.2f%% a frame), finished by the door" % [smaller, speed, " back" if back else "", worst * 100.0])
		h.free()
	journey.places[2].smaller = 2.0

func _walk() -> void:
	var main := Node3D.new()
	root.add_child(main)
	var gym: Node3D = (load("res://scripts/world/gym_world.gd") as GDScript).new()
	main.add_child(gym)
	gym.build()
	journey.install_world(main, gym)
	var jp: Node3D = (load("res://scripts/journey/journey_play.gd") as GDScript).new()
	jp.gym = gym
	jp.build_kits()
	main.add_child(jp)
	jp.set_process(false)
	jp.place = 1
	jp._show_place()
	var sp: GDScript = load("res://scripts/journey/scene_plan.gd")
	check(not jp._travel(Vector2(6.0, 15.5), 0.1), "the way on is shut until the first jobs are done")
	for m in ["find_bird", "find_beetle", "apart_bird"]:
		jp.kit._mark(m)
	jp.kit.refresh(true)
	check(jp.kit.door and jp.kit.world.door_glow.visible, "then it opens and glows")
	check(jp._travel(Vector2(6.0, 15.5), 0.1) and jp.place == 2, "walking through it leads into the hallway")
	for q in Array(_path(1.0)) + [Vector2(5.7, 1.2)]:
		if jp.place == 2:
			jp._travel(q, 1.0 / HZ)
	check(jp.place == 3, "walking the hallway leads to the second scene (now in %d)" % jp.place)
	check(absf(jp.kits[2].world._u - 1.0) < 0.02, "the hallway has finished changing size by then")
	check(not jp._travel(Vector2(6.0, 0.5), 0.1), "standing in the way in doesn't send a student straight back")
	jp._travel(Vector2(6.0, 8.0), 0.1)
	check(jp._travel(Vector2(6.0, 0.5), 0.1) and jp.place == 2, "walking back to it later does")
	check(absf(jp.kits[2].world._u - 1.0) < 0.001, "into the far end of the hallway")
	var ps := _path(1.0)
	ps.reverse()
	ps.append(Vector2(6.0, 14.0))
	for q in ps:
		if jp.place == 2:
			jp._travel(q, 1.0 / HZ)
	check(jp.place == 1, "and out of its start is the first scene again (now in %d)" % jp.place)
	check(sp.floor_xy(sp.fp(2.0, 3.0)) == Vector2(2.0, 3.0), "the floor plan and the gym agree")
	# a classmate elsewhere is a ghost, one here isn't
	jp.js = {"where": {"5": 3, "6": 1}}
	check(jp.ghost_for(Vector3.ZERO, 5) == 1.0 and jp.ghost_for(Vector3.ZERO, 6) == -1.0, "a classmate in another place is a gold ghost")
	main.free()
	await process_frame

## The speed test changes a part and puts it back exactly.
func _speed_test() -> void:
	var main := Node3D.new()
	root.add_child(main)
	var thing := MeshInstance3D.new()
	thing.name = "Trees"
	thing.mesh = BoxMesh.new()
	main.add_child(thing)
	var st: Node = (load("res://scripts/foundation/speed_test.gd") as GDScript).new()
	st.main = main
	check(st.change("hide:Trees") == 1 and not thing.visible, "the speed test hides a part by name")
	st._put_back()
	check(thing.visible, "and puts it back")
	check(st.change("all_off") == 1 and not thing.visible, "and can hide the whole scene")
	st._put_back()
	st.free()
	main.free()
	var cfg := ConfigFile.new()
	cfg.load("res://config/game.cfg")
	check(not bool(cfg.get_value("performance", "speed_test", false)), "and it is off in config/game.cfg (never ship it on)")
