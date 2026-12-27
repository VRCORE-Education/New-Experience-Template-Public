extends SceneTree
## godot --headless --path . -s tests/test_spectator.gd
## The second screen (docs/spectator.md): a spectator only watches (nothing it does is sent), the overhead shot frames
## the whole gym with the front wall on the left, glides are smooth, a student's head is drawn between updates and
## steadied, the mini-map, the sideline corners and the sweep, what-just-happened events from the class's state (the
## scene changing, a thing picked up, the game's own moments with first names in the words), the director's rules
## (every shot held 4 to 12 s, every student gets a turn, back to the overhead shot often), the record, and the
## highlights reel's choice of moments.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var view: GDScript = load("res://scripts/foundation/spectator/spectator_view.gd")
	var config := root.get_node("Config")
	var net := root.get_node("Net")

	# It only watches.
	var was: String = config.role
	config.role = "spectator"
	check(config.is_spectator() and not config.is_player() and not config.is_server(), "a spectator is neither a player nor the server")
	var seen := []
	net.client_event.connect(func(_id: int, kind: String, _d: Dictionary): seen.append(kind))
	net.send_event("shot", {"x": 1})
	check(seen.is_empty() and net._unsent.is_empty(), "an event from a spectator goes nowhere, not even into the unsent queue")
	config.role = was

	# The overhead shot frames the whole gym, the front wall (north) on the left.
	var screen := SubViewport.new()
	screen.size = Vector2i(1920, 1080)
	screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(screen)
	var cam := Camera3D.new()
	cam.fov = view.FOV
	screen.add_child(cam)
	cam.make_current()
	var size_px := Vector2(screen.size)
	var aspect := size_px.x / size_px.y
	var s: Vector2 = view.gym_size()
	for t in [0.0, 10.0, 30.0]:
		cam.global_transform = view.overhead_for(s, aspect, t)
		var inside := true
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				var p := cam.unproject_position(Vector3(cx * s.x * 0.5, 0.0, cz * s.y * 0.5))
				inside = inside and p.x >= 0.0 and p.y >= 0.0 and p.x <= size_px.x and p.y <= size_px.y
		check(inside, "at %.0f s: all four corners of the gym's floor on screen" % t)
	cam.global_transform = view.overhead_for(s, aspect, 0.0)
	var north := cam.unproject_position(Vector3(0, 0, -s.y * 0.4))
	var south := cam.unproject_position(Vector3(0, 0, s.y * 0.4))
	check(north.x < size_px.x * 0.5 and south.x > size_px.x * 0.5, "the front wall (north) on the left")

	# A glide is smooth: halfway is between the two, the ends are the ends.
	var a0 := Transform3D(Basis(), Vector3(0, 10, 0))
	var b0 := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4, 2, 0))
	check(view.blend(a0, b0, 0.0).origin.is_equal_approx(a0.origin) and view.blend(a0, b0, 1.0).origin.is_equal_approx(b0.origin), "a glide starts and ends where it should")
	var mid: Transform3D = view.blend(a0, b0, 0.5)
	check(mid.origin.is_equal_approx(Vector3(2, 6, 0)) and absf(mid.basis.get_euler().y - PI * 0.25) < 0.01, "halfway: halfway along, half turned")

	# Following a student: drawn between updates, a fifth of a second behind.
	var track_s: GDScript = load("res://scripts/foundation/spectator/spectator_track.gd")
	var tr: Object = track_s.new()
	var q0 := Quaternion.IDENTITY
	tr.add([{"seat": 3, "head": Vector3(0, 1.5, 0), "hq": q0}, {"seat": 7, "head": Vector3(1, 1.5, 1), "hq": q0}], 1.0)
	tr.add([{"seat": 3, "head": Vector3(1, 1.5, 0), "hq": q0}, {"seat": 7, "head": Vector3(1, 1.5, 1), "hq": q0}], 1.1)
	check(tr.seats() == [3, 7], "every student in the snapshots, lowest seat first")
	check((tr.sample(3, 1.05).head as Vector3).is_equal_approx(Vector3(0.5, 1.5, 0)), "halfway between two updates: halfway")
	check((tr.sample(3, 5.0).head as Vector3).is_equal_approx(Vector3(1, 1.5, 0)), "past the last update: the last update")
	check(tr.sample(9, 1.0).is_empty(), "nobody in seat 9: nothing")
	tr.add([{"seat": 3, "head": Vector3(1, 1.5, 0), "hq": q0}], 1.2)
	check(not tr.has(7), "a student who left is dropped")
	# Their look: yaw and pitch, never roll.
	var look: Vector2 = track_s.look_of(Quaternion(Vector3.UP, 0.5) * Quaternion(Vector3.RIGHT, 0.3) * Quaternion(Vector3.FORWARD, 0.4))
	check(absf(look.x - 0.5) < 0.01 and absf(look.y - 0.3) < 0.01, "a head turned 0.5 and tilted 0.3 (and rolled): yaw 0.5, pitch 0.3")
	check(absf(track_s.soft_pitch(0.05) - 0.05) < 0.001 and track_s.soft_pitch(3.0) < deg_to_rad(45.0) and track_s.soft_pitch(-3.0) > -deg_to_rad(45.0), "the tilt: small ones kept, never past 45 degrees")
	var k60: float = 1.0 - pow(1.0 - track_s.ease_k(1.0 / 60.0, 0.22), 60)
	var k90: float = 1.0 - pow(1.0 - track_s.ease_k(1.0 / 90.0, 0.22), 90)
	check(absf(k60 - k90) < 0.001, "easing feels the same at 60 and 90 frames a second")
	check(absf(track_s.angle_step(3.0, -3.0) - (TAU - 6.0)) < 0.001, "a yaw eases the short way round the half turn")

	# The mini-map turns as the overhead shot does: the front wall (north) on the left, +x up.
	var map_s: GDScript = load("res://scripts/foundation/spectator/spectator_map.gd")
	var px := Vector2(330, 220)
	var gym := Vector2(12, 18)
	check((map_s.to_map(0.0, -9.0, gym, px) as Vector2).is_equal_approx(Vector2(0, 110)), "the north wall's middle is the map's left edge")
	check((map_s.to_map(6.0, 0.0, gym, px) as Vector2).is_equal_approx(Vector2(165, 0)), "+x is the map's top")

	# The sideline corners and the sweep stay outside the gym, looking in.
	var big := Vector2(12, 18)
	for c in 4:
		var at: Vector3 = view.corner_spot(big, c)
		check(absf(at.x) > 6.0 and absf(at.z) > 9.0 and at.y > 4.0, "sideline corner %d stands outside the gym, high up" % c)
	var corners := {}
	for c in 4:
		corners[str(view.corner_spot(big, c))] = true
	check(corners.size() == 4, "four different corners")
	for t in [0.0, 20.0, 40.0, 60.0]:
		var sw: Transform3D = view.sweep_for(big, t)
		var flat := Vector2(sw.origin.x / 6.0, sw.origin.z / 9.0)
		var looks_in := (-sw.basis.z).dot((Vector3(0, 0.3, 0) - sw.origin).normalized()) > 0.99
		check(flat.length() > 1.0 and looks_in, "the sweep at %.0f s: outside the gym, looking at its middle" % t)

	# What just happened: the scene, a thing picked up, the game's own moments.
	var ev_s: GDScript = load("res://scripts/foundation/spectator/spectator_events.gd")
	var ev: Object = ev_s.new()
	var titles := {"lobby": "Lobby", "play": "Free roam"}
	check(ev.step({"scene": "lobby"}, titles).is_empty(), "the first state: nothing to say")
	var got: Array = ev.step({"scene": "play"}, titles)
	check(got.size() == 1 and str(got[0].kind) == "scene" and ev_s.words(got[0], {}) == "Now: Free roam", "the class moves on: the scene's name")
	got = ev.step({"scene": "play", "systems": {"grab": {"held": {"block_0_1": [7, 1]}}}}, titles)
	check(got.size() == 1 and str(got[0].kind) == "grab" and int(got[0].a) == 7 and ev_s.words(got[0], {}) == "",
		"a thing picked up: who, with no words for the feed")
	check(ev.step({"scene": "play", "systems": {"grab": {"held": {"block_0_1": [7, 1]}}}}, titles).is_empty(), "still held: not counted twice")
	view.events_for = func(before: Dictionary, now: Dictionary) -> Array:
		if int(now.get("n", 0)) > int(before.get("n", 0)):
			return [{"kind": "brought", "a": 7, "text": "%s brought a block!", "score": 6.0}]
		return []
	ev.step({"scene": "play", "n": 0}, titles)
	got = ev.step({"scene": "play", "n": 1}, titles)
	check(got.size() == 1 and str(got[0].kind) == "brought" and ev_s.words(got[0], {7: "Mia"}) == "Mia brought a block!",
		"the game's own moment, with the student's first name put in on the screen (%s)" % [got])
	check(ev_s.words(got[0], {}) == "Student 7 brought a block!", "no name yet: Student and their seat")
	view.events_for = Callable()

	# The director: a made-up round of offers, half a second at a time.
	var dir_s: GDScript = load("res://scripts/foundation/spectator/spectator_director.gd")
	var d: Object = dir_s.new()
	var log := []          # [key, seconds held]
	var on_for := {}       # seat -> times on screen
	var last_overhead := 0.0
	var worst_gap := 0.0
	var t := 0.0
	var start_key := ""
	var start_t := 0.0
	for i in 480:   # four minutes
		t += 0.5
		var offers := [{"key": "overhead", "shot": 0, "seat": 0, "score": 2.0}]
		for seat in [21, 22, 23, 24, 25, 26]:
			# every student is worth something; 21 always a little more (the one a dumb director would never leave)
			offers.append({"key": "chase:%d" % seat, "shot": 2, "seat": seat, "score": 5.0 if seat == 21 else 4.0 + 0.1 * (seat % 3)})
		var busy := i >= 100 and i < 116   # a moment that must not be cut, 8 s from 50 s in
		if busy:
			offers.append({"key": "eyes:23", "shot": 1, "seat": 23, "score": 7.0, "busy": true})
		var pick: Dictionary = d.step(0.5, offers)
		if not pick.is_empty():
			if start_key != "":
				log.append([start_key, t - start_t])
			start_key = str(pick.key)
			start_t = t
			if int(pick.seat) != 0:
				on_for[int(pick.seat)] = int(on_for.get(int(pick.seat), 0)) + 1
		if d.key == "overhead":
			last_overhead = t
		worst_gap = maxf(worst_gap, t - last_overhead)
	var holds_ok := true
	for e in log:
		if str(e[0]) != "eyes:23" and (float(e[1]) < dir_s.MIN_HOLD - 0.01 or float(e[1]) > dir_s.MAX_HOLD + 0.51):
			holds_ok = false
			print("      held %s for %.1f s" % [e[0], e[1]])
	check(log.size() > 10 and holds_ok, "every shot held between 4 and 12 s (%d shots)" % log.size())
	check(log.any(func(e): return str(e[0]) == "eyes:23" and float(e[1]) >= 7.5), "a busy moment stays on until it's over")
	check(on_for.size() == 6, "every student had a turn on screen (%s)" % str(on_for))
	check(worst_gap <= 45.0, "back to the overhead shot at least every 45 s (longest gap %.0f s)" % worst_gap)
	# The record: a student's head and hands kept in 31 bytes, and finding a time in it.
	var rec_s: Script = load("res://scripts/foundation/spectator/spectator_record.gd")
	var rec_who := [{"seat": 7, "hold": 2, "head": Vector3(1.23, 1.5, -4.56), "hq": Quaternion(Vector3.UP, 0.7),
		"lh": Vector3(1.0, 1.1, -4.2), "rh": Vector3(1.4, 1.0, -4.3), "aim": Vector3(-0.8, 0.0, 0.6)}]
	var rec_back: Array = rec_s.unpack(rec_s.pack(rec_who))
	var kept: Dictionary = rec_back[0]
	check(rec_back.size() == 1 and int(kept.seat) == 7 and int(kept.hold) == 2 and (kept.head as Vector3).distance_to(rec_who[0].head) < 0.006
		and (kept.hq as Quaternion).angle_to(rec_who[0].hq) < 0.01 and (kept.rh as Vector3).distance_to(rec_who[0].rh) < 0.006 and (kept.aim as Vector3).angle_to(rec_who[0].aim) < 0.01,
		"the record keeps a student's head, hands and where they point to the centimetre (%d bytes)" % rec_s.pack(rec_who).size())
	var rec_times := [[0.0], [0.1], [0.2], [0.35], [0.5]]
	check(rec_s.index_at(rec_times, -1.0) == -1 and rec_s.index_at(rec_times, 0.0) == 0 and rec_s.index_at(rec_times, 0.3) == 2
		and rec_s.index_at(rec_times, 9.0) == 4, "finding a time in the record")
	var rec: RefCounted = rec_s.new()
	rec.add_snapshot(0.0, rec_who); rec.add_snapshot(0.05, rec_who); rec.add_snapshot(0.1, rec_who)
	rec.add_state(0.0, {"scene": "play", "systems": {"starter": {"brought": 3}}})
	check(rec.snaps.size() == 2 and int(rec.state_at(0).systems.starter.brought) == 3,
		"the record keeps ten snapshots a second and the states as they were")

	# The highlights reel: a calm class (only turns on screen and things picked up) and a busy one.
	var reel_s: GDScript = load("res://scripts/foundation/spectator/spectator_reel.gd")
	var calm := []
	for i in 30:
		calm.append([10.0 + i * 12.0, {"kind": "turn", "a": 21 + i % 8, "score": 2.0}])
	var calm_clips: Array = reel_s.plan(calm)
	var calm_faces := {}
	for c in calm_clips:
		calm_faces[int(c.seat)] = true
	check(calm_clips.size() >= 8 and calm_faces.size() == 8, "a calm class still gets a reel with every student in it (%d clips)" % calm_clips.size())
	var busy := calm.duplicate()
	for i in 20:
		busy.append([15.0 + i * 17.0, {"kind": "brought", "a": 31 + i % 10, "score": 6.0}])
	busy.append([200.0, {"kind": "scene", "a": 0, "score": 3.0}])
	busy.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var clips: Array = reel_s.plan(busy)
	var total := 0.0
	var ordered := true
	for i in clips.size():
		total += float(clips[i].to) - float(clips[i].from)
		if i > 0 and float(clips[i].from) < float(clips[i - 1].to):
			ordered = false
	var faces := {}
	for c in clips:
		if str(c.kind) == "brought":
			faces[int(c.seat)] = true
	check(total <= reel_s.MAX_S + 0.01 and total > 60.0, "the reel's moments fit in its time (%.0f s)" % total)
	check(ordered, "the moments in the order they happened, none overlapping")
	check(faces.size() == 10, "every student with a moment of their own is in it (%d)" % faces.size())
	check(not clips.any(func(c): return float(c.score) < reel_s.MIN_SCORE), "a full reel leaves out the small moments")

	# Players mode: each student's eyes in turn, never a teacher, round again.
	check(view.students_of([3, 5, 7, 9], [5.0]) == [3, 7, 9], "the teacher's seat is left out")
	check(view.next_of([3, 7, 9], 3, 1) == 7 and view.next_of([3, 7, 9], 9, 1) == 3, "the next student, then round to the first")
	check(view.next_of([3, 7, 9], 3, -1) == 9, "the last student, round the other way")
	check(view.next_of([3, 7, 9], 5, 1) == 7 and view.next_of([3, 7, 9], 5, -1) == 3, "a student who left: on from where they were")
	check(view.next_of([], 3, 1) == 0, "nobody in: nobody")
	var sv: Node3D = view.new()
	root.add_child(sv)
	check(sv.players_mode and sv.cycle_s == 8.0, "it starts in Players mode, 8 seconds a student")
	var who := func(seats: Array) -> Array:
		var out := []
		for seat in seats:
			out.append({"seat": seat, "head": Vector3(float(seat), 1.5, 0), "hq": Quaternion.IDENTITY})
		return out
	sv.state = {"teachers": [5]}
	sv.track.add(who.call([3, 5, 7]), 0.0)
	var seen_seats := []
	for i in 300:   # 30 s, a tenth of a second at a time
		sv._cycle(0.1)
		if seen_seats.is_empty() or seen_seats[seen_seats.size() - 1] != sv.follow:
			seen_seats.append(sv.follow)
	check(seen_seats == [3, 7, 3, 7], "30 s: student 3, 7, 3, 7, eight seconds each, the teacher never (%s)" % [seen_seats])
	check(sv.shot == view.Shot.EYES, "always through a student's eyes")
	sv.track.add(who.call([5, 9]), 1.0)
	sv._cycle(0.1)
	check(sv.follow == 9, "the student on screen left: straight on to the next (%d)" % sv.follow)
	sv.hold = true
	for i in 200:
		sv._cycle(0.1)
	check(sv.follow == 9, "Space: stays on this student")
	sv.track.add(who.call([5]), 2.0)
	sv._cycle(0.1)
	check(sv.shot == view.Shot.OVERHEAD, "only the teacher left: the whole gym from above")
	sv.set_players_mode(false)
	check(not sv.players_mode and sv.auto, "P: the auto director takes the screen")
	sv.queue_free()

	print("spectator: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
