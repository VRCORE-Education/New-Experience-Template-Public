extends SceneTree
## godot --headless --path . -s tests/test_analytics.gd
## Student Analytics (StudentAnalytics, the "analytics" system every game gets): two Sims fed the same log agree
## (one digest) and write the same lines; each scene that is an activity is joined and left, a scene played twice is
## a second run, the lobby is not an activity, a shared thing picked up is a grab only for the student the class's
## rules gave it to, a block in the basket is a right place and one set down elsewhere writes nothing, the game's
## answers are numbered by attempt, a headset writes only its own student's lines, nothing is written while the log
## is read back after a crash, and no student's name is in any line or in the class's state.
## Scripts are loaded by path: they read the autoloads, which aren't up while this script compiles.

var fails := 0
var lines := {0: [], 1: []}
var cur := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	net.names = {}
	# Core Portal leaves out one of its own lines without the fields it must have
	var an: Node = root.get_node("Analytics")
	check(an.line_type("grab") == "sent_grab" and an.line_type("hint") == "sent_hint" and an.line_type("feed_hens") == "feed_hens",
		"what a headset sends to the class never looks like one of Core Portal's own lines")
	var kids := ["Ava", "Benedict", "Clementine", "Dashiell"]
	for seat in [1, 2, 3, 4]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
		net.names[seat] = kids[seat - 1]
	var sa: GDScript = load("res://scripts/foundation/student_analytics.gd")
	sa.sink = func(seat: int, type: String, f: Dictionary): lines[cur].append([type, f, seat])
	var game: GDScript = load("res://scripts/game/game.gd")
	var sims := []
	for n in 2:
		cur = n
		var s: Node = load("res://scripts/foundation/sim.gd").new()
		root.add_child(s)
		s.install_systems()
		sims.append(s)
	load("res://scripts/game/starter_baskets.gd").install_hooks()   # the starter's words, set here so this test still runs in a game that drops them
	await process_frame
	var basket: Vector2 = load("res://scripts/game/starter_example.gd").basket()
	# the lobby (game.json's first scene) is not an activity
	_all(sims, func(s): s.core_step(0.1))
	check(lines[0].is_empty(), "nothing is written in the lobby (%s)" % [lines[0]])
	_all(sims, func(s): s.set_scene("play"))
	for i in 30:
		_all(sims, func(s):
			if i == 2:   # seat 2's grab of the same block reaches the log second: only seat 1 gets a grab line
				s._on_client_event(1, "grab", {"seat": 1, "id": "block_0_1", "hand": 1.0})
				s._on_client_event(2, "grab", {"seat": 2, "id": "block_0_1", "hand": 0.0})
				s._on_client_event(2, "grab", {"seat": 2, "id": "block_3_2", "hand": 0.0})
			if i == 4:   # seat 1 drops it on the floor (no line), then brings it to the basket (a right place)
				s._on_client_event(1, "drop", {"seat": 1, "id": "block_0_1", "p": [1.0, 0.0, 1.0, 0.0]})
				s._on_client_event(1, "grab", {"seat": 1, "id": "block_0_1", "hand": 1.0})
				s._on_client_event(1, "drop", {"seat": 1, "id": "block_0_1", "p": [basket.x, 0.0, basket.y, 0.0]})
			if i == 6:   # the game's rules mark answers: attempts count per student and item
				s.system("analytics").answer(1, "Sort Blue", false, "wrong bin")
				s.system("analytics").answer(1, "Sort Blue", true)
				s.system("analytics").hint(1, "sort_blue")
			s.core_step(0.1))
	check(_types(0) == _types(1) and JSON.stringify(lines[0]) == JSON.stringify(lines[1]),
		"two Sims write the same lines (%d)" % lines[0].size())
	check(sims[0].digest() == sims[1].digest(), "two Sims with Student Analytics agree (%s)" % sims[0].digest())
	var mine := _for_seat(0, 1)
	var types := mine.map(func(l): return l[0])
	print("  seat 1: ", types)
	check(types.count("activity_join") == 1 and _first(mine, "activity_join").run == "play#0", "seat 1 joins the play scene's run")
	check(types.count("grab") == 2 and _first(mine, "grab").obj == "block", "two grabs, named by the thing's kind (block)")
	check(types.count("place") == 1 and bool(_first(mine, "place").correct), "the basket is a right place; set down on the floor writes nothing")
	var ans := mine.filter(func(l): return l[0] == "answer_submit")
	check(ans.size() == 2 and int(ans[0][1].attempt) == 1 and int(ans[1][1].attempt) == 2 and not bool(ans[0][1].correct)
		and str(ans[0][1].reason) == "wrong_bin" and str(ans[0][1].item) == "sort_blue", "answers numbered by attempt, codes made safe (%s)" % [ans])
	check(types.count("hint") == 1, "a hint")
	# each student's task list (TaskList): its tasks shown at the start of the run, a tick writes task_done
	var shown := mine.filter(func(l): return l[0] == "item_shown").map(func(l): return str(l[1].item))
	check(shown == ["pick_block", "bring_block"], "the scene's tasks are items shown to the student (%s)" % [shown])
	var done := mine.filter(func(l): return l[0] == "task_done").map(func(l): return str(l[1].item))
	check(done == ["pick_block", "bring_block"], "each task done once writes task_done (%s)" % [done])
	var two := _for_seat(0, 2).map(func(l): return l[0])
	check(two.count("grab") == 1, "seat 2 only gets the grab the class gave them (%s)" % [two])
	# out and back in: a second run of the scene; the wrap-up is an activity too
	_all(sims, func(s): s.set_scene("lobby"))
	_all(sims, func(s): s.set_scene("play"))
	var joins := _for_seat(0, 1).filter(func(l): return l[0] == "activity_join").map(func(l): return str(l[1].run))
	var leaves := _for_seat(0, 1).filter(func(l): return l[0] == "activity_leave").map(func(l): return str(l[1].run))
	check(joins == ["play#0", "play#1"] and leaves == ["play#0"], "a scene played twice is two runs (%s, %s)" % [joins, leaves])
	var left := _first(_for_seat(0, 1), "activity_leave")
	check(int(left.get("score", -1)) == 2 and int(left.get("max_score", -1)) == 2, "leaving the run carries the task score: 2 of 2 (%s)" % [left])
	var left2 := _first(_for_seat(0, 2), "activity_leave")
	check(int(left2.get("score", -1)) == 1 and int(left2.get("max_score", -1)) == 2, "and seat 2's: 1 of 2 (%s)" % [left2])
	# a student who joins late joins the run the class is in
	net.players[5] = {"seat": 5, "color": 4, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
		"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	net.names[5] = "Evangeline"
	_all(sims, func(s): s.core_step(0.1))
	check(_for_seat(0, 5).map(func(l): return l[0]) == ["activity_join", "tasks", "item_shown", "item_shown"],
		"a student who comes late joins the run the class is in, and is shown its tasks")
	# a teacher's headset (Sim.teachers) writes no student lines
	_all(sims, func(s): s.core_control({"kind": "setting_teacher", "id": "on", "players": [5.0]}))
	var n5 := _for_seat(0, 5).size()
	_all(sims, func(s): s._on_client_event(5, "grab", {"seat": 5, "id": "block_1_0", "hand": 1.0}))
	check(_for_seat(0, 5).size() == n5 and sims[0].is_teacher(5), "a teacher's grab writes nothing")
	check(sims[0].digest() == sims[1].digest(), "two Sims agree on who is a teacher")
	_all(sims, func(s): s._on_client_event(5, "drop", {"seat": 5, "id": "block_1_0", "p": [1.0, 0.0, 1.0, 0.0]}))
	# the real rule: only this headset's own student, only when live
	sa.writes_for = Callable()   # unset: this headset's own student (seat 1), live only
	var before: int = lines[0].size()
	cur = 0
	sims[0]._on_client_event(2, "grab", {"seat": 2, "id": "block_2_0", "hand": 1.0})
	check(lines[0].size() == before, "a headset writes no line for another student")
	sims[0]._on_client_event(1, "grab", {"seat": 1, "id": "block_2_1", "hand": 1.0})
	check(lines[0].size() == before + 2, "and writes its own student's (a grab, and its first task done)")
	before = lines[0].size()
	net.replaying = true
	sims[0]._on_client_event(1, "drop", {"seat": 1, "id": "block_2_1", "p": [basket.x, 0.0, basket.y, 0.0]})
	check(lines[0].size() == before, "nothing while the log is read back after a crash")
	net.replaying = false
	sims[0].system("analytics")._rejoin()
	check(str(lines[0][lines[0].size() - 1][0]) == "activity_join", "back level with the class, it joins the run it is in again")
	# no name anywhere: the lines, the class's state, the teacher's report
	var text := JSON.stringify(lines) + JSON.stringify(sims[0].state()) + JSON.stringify(sims[0].system("report").class_report())
	for seat in range(1, 6):
		text += JSON.stringify(sims[0].system("report").student_report(seat))
	var named := []
	for seat in net.names:
		if text.contains(str(net.names[seat])):
			named.append(net.names[seat])
	check(named.is_empty(), "no student's name is in any line, the state or the report (%s)" % [named])
	sa.sink = Callable()
	sa.writes_for = Callable()
	game.shutdown()
	net.core = false
	net.players = {}
	net.names = {}
	print("analytics: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

## Runs fn on each Sim, catching each one's lines in its own list. Every machine writes for every seat here
## (writes_for), so one machine's lines can be checked for every student.
func _all(sims: Array, fn: Callable) -> void:
	var sa: GDScript = load("res://scripts/foundation/student_analytics.gd")
	for n in sims.size():
		cur = n
		sa.writes_for = func(_seat: int) -> bool: return true
		fn.call(sims[n])

func _types(n: int) -> Array:
	return lines[n].map(func(l): return l[0])

## One Sim's lines for one student.
func _for_seat(n: int, seat: int) -> Array:
	return (lines[n] as Array).filter(func(l): return int(l[2]) == seat)

func _first(list: Array, type: String) -> Dictionary:
	for l in list:
		if l[0] == type:
			return l[1]
	return {}
