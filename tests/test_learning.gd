extends SceneTree
## godot --headless --path . -s tests/test_learning.gd
## What the class report needs from a game (docs/student-report.md): the game's own learning file is complete, the
## example's too, and matches the challenges its scenes really ask; a Journey's tries are numbered by challenge (a right
## answer after a wrong one is a second try, with the wrong spot as its reason and the hint the station showed); a
## student's places, tasks, finished tasks and pieces in hand are written; a finished scene is only one they finished;
## something just set down is neither right nor wrong; the Student Analytics kit is told the run, scene, level and who is
## a teacher; and two Sims still agree.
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
	var learning: GDScript = load("res://addons/student_analytics/student_learning.gd")
	var journey: GDScript = load("res://scripts/journey/journey.gd")
	var game: GDScript = load("res://scripts/game/game.gd")
	# the game's own file, once it has one
	if FileAccess.file_exists(learning.PATH):
		if game.JOURNEY:
			game.journey()
		learning.path = learning.PATH
		var own: Array = _problems(learning.data(), _asked(journey))
		check(own.is_empty(), "config/learning.json is complete (%s)" % [own])
		learning.clear()
		journey.clear()
	load("res://scripts/game/example/journey_example.gd").setup()
	var wrong: Array = _problems(learning.data(), _asked(journey))
	check(wrong.is_empty(), "the example's learning file is complete and matches its scenes (%s)" % [wrong])
	var bad: Array = _problems({"concepts": [{"id": "Big Idea", "title": "", "ask": "Say it"}], "items": {"x": {"title": "x", "concepts": ["nope"]}}}, ["y"])
	check(bad.size() >= 6, "a broken one says what is wrong with it (%d things)" % bad.size())
	await _journey(journey)
	await _put_down()
	await _headset()
	game.shutdown()
	print("learning: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

## What is wrong with a learning file, by the kit's own rules, and any challenge the game asks that the file leaves out.
func _problems(d: Dictionary, asked: Array) -> Array:
	var out: Array = load("res://addons/student_analytics/student_learning.gd").problems(d)
	var items: Dictionary = d.get("items", {})
	for a in asked:
		if not items.has(a):
			out.append("The game asks %s, and the file doesn't say what it shows." % a)
	if not asked.is_empty():
		for k in items:
			if not k in asked:
				out.append("The challenge %s is in the file, and no scene asks it." % k)
	return out

## Every challenge a Journey's scenes ask.
func _asked(journey: GDScript) -> Array:
	var out := []
	for w in journey.places.size():
		if journey.is_scene(w):
			for a in journey.plan_of(w).answers():
				out.append("%s_%s" % [journey.key_of(w), a])
	return out

func _class(seats: Array) -> Node:
	var net: Node = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in seats:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	var sa: GDScript = load("res://scripts/foundation/student_analytics.gd")
	lines = {0: [], 1: []}
	sa.sink = func(seat: int, type: String, f: Dictionary): lines[cur].append([type, f, seat])
	sa.writes_for = func(_seat: int) -> bool: return true
	return net

func _of(seat: int, type: String) -> Array:
	return (lines[0] as Array).filter(func(l): return int(l[2]) == seat and str(l[0]) == type).map(func(l): return l[1])

func _journey(journey: GDScript) -> void:
	_class([1, 2])
	var sims := []
	for i in 2:
		cur = i
		var s: Node = (load("res://scripts/foundation/sim.gd") as GDScript).new()
		root.add_child(s)
		for add in [["grab", "grab_system"], ["analytics", "student_analytics"], ["tasks", "task_list"]]:
			s.add_system(add[0], (load("res://scripts/foundation/%s.gd" % add[1]) as GDScript).new())
		journey.install_sim(s)
		sims.append(s)
	await process_frame
	var plan: RefCounted = journey.plan_of(1)
	var ball: int = plan.answer("ball")
	for i in 2:
		cur = i
		var s: Node = sims[i]
		s.core_step(0.1)
		s.set_scene("play")
		s._on_client_event(1, "hold", {"seat": 1, "h": 1.0, "o": "ball", "a": 0.0})
		s._on_client_event(1, "try", {"seat": 1, "s": 1.0, "k": float(ball), "ok": 0.0, "w": 1.0})
		s._on_client_event(1, "hold", {"seat": 1, "h": 1.0, "o": ""})
		s._on_client_event(1, "hold", {"seat": 1, "h": 1.0, "o": "ball", "a": 0.0})
		s._on_client_event(1, "try", {"seat": 1, "s": 1.0, "k": float(ball), "ok": 1.0, "w": -1.0})
		s._on_client_event(1, "mark", {"seat": 1, "s": 1.0, "m": float(plan.mark("place_ball"))})
		s._on_client_event(1, "where", {"seat": 1, "w": 2.0})
		s._on_client_event(1, "where", {"seat": 1, "w": 1.0})
		s._on_client_event(1, "hold", {"seat": 1, "h": 1.0, "o": "ball", "a": 0.0})   # already home: no challenge now
	check(JSON.stringify(lines[0]) == JSON.stringify(lines[1]) and sims[0].digest() == sims[1].digest(), "two Sims write the same lines and agree")
	var ans := _of(1, "answer_submit")
	check(ans.size() == 2 and ans[0].item == "meadow_ball" and ans[1].item == "meadow_ball" and int(ans[1].attempt) == 2
		and ans[0].reason == "w1" and not ans[1].has("reason"), "a right answer after a wrong one is the second try at the same challenge (%s)" % [ans])
	check(_of(1, "hint").size() == 1, "the hint after a wrong try is written")
	check(_of(1, "item_shown").map(func(f): return f.item) == ["meadow_ball", "meadow_ball"], "a piece in hand is a challenge shown, until it is right (%s)" % [_of(1, "item_shown")])
	check(_of(1, "area").map(func(f): return f.area) == ["lobby", "meadow", "tunnel", "meadow"], "the places a student is in (%s)" % [_of(1, "area")])
	var tasks := _of(1, "tasks")
	check(tasks.size() == 1 and (tasks[0].items as Array).has("meadow_place_ball") and not (tasks[0].items as Array).has("meadow_achievement"), "a scene's things to do, given once (%s)" % [tasks])
	check(_of(1, "task_done").map(func(f): return f.item) == ["meadow_place_ball"], "and each one done")
	for s in sims:
		s.queue_free()
	await process_frame

func _put_down() -> void:
	_class([1])
	cur = 0
	var tl: GDScript = load("res://scripts/foundation/task_list.gd")
	tl.lists = {"play": [{"id": "one", "text": "One"}, {"id": "two", "text": "Two"}]}
	var s: Node = (load("res://scripts/foundation/sim.gd") as GDScript).new()
	root.add_child(s)
	for add in [["grab", "grab_system"], ["analytics", "student_analytics"], ["tasks", "task_list"]]:
		s.add_system(add[0], (load("res://scripts/foundation/%s.gd" % add[1]) as GDScript).new())
	await process_frame
	s.core_step(0.1)
	s.set_scene("play")
	s._on_client_event(1, "grab", {"seat": 1, "id": "cup_0_4", "hand": 1.0})
	s._on_client_event(1, "drop", {"seat": 1, "id": "cup_0_4", "p": [1.0, 0.0, 1.0, 0.0]})
	check(_of(1, "place").is_empty() and _of(1, "put_down").size() == 1 and _of(1, "put_down")[0].thing == "cup_0_4" and _of(1, "grab")[0].obj == "cup",
		"with nobody to say what right is, a thing put down is just put down")
	s.system("tasks").tick(1, "one")
	s.set_scene("lobby")
	s.set_scene("play")
	s.system("tasks").tick(1, "one")
	s.system("tasks").tick(1, "two")
	s.set_scene("lobby")
	check(_of(1, "activity_leave").map(func(f): return f.completed) == [false, true], "a scene is finished only when its tasks are (%s)" % [_of(1, "activity_leave")])
	tl.lists = {}
	s.queue_free()
	await process_frame

## What only the headset knows, through the Student Analytics kit (the StudentData autoload): its practice file stands in
## for the student's own.
func _headset() -> void:
	var net := _class([1])
	var kit: Node = root.get_node("StudentData")
	var out := []
	kit.written.connect(func(type: String, f: Dictionary): out.append([type, f]))
	var sa: GDScript = load("res://scripts/foundation/student_analytics.gd")
	sa.sink = Callable()
	sa.writes_for = Callable()
	sa.level_of = func(_s: Node) -> String: return "explorer"
	var s: Node = (load("res://scripts/foundation/sim.gd") as GDScript).new()
	root.add_child(s)
	var an: Node = s.add_system("analytics", sa.new())
	net.sim = s
	net.replaying = true
	var h: Node = (load("res://scripts/foundation/headset_analytics.gd") as GDScript).new()
	root.add_child(h)
	await process_frame
	an.run = "play#0"
	an.joined["1"] = "play#0"
	h.follow()
	check(kit.run == "" and _none(out), "nothing while the log is read back (%s)" % [out])
	net.replaying = false
	an._rejoin()
	h.follow()
	check(kit.run == "play#0" and kit.scene == s.scene and kit.level == "explorer", "the kit knows the student's run, scene and level")
	check(out.map(func(l): return l[0]) == ["activity_join", "learning"], "the file says what the experience teaches (%s)" % [out.map(func(l): return l[0])])
	an.answer(1, "meadow_ball", true)
	an.answer(2, "meadow_ball", true)
	an.tried(1, "Rang the Bell")
	an.tried(1, "grab")
	an.chose(1, "keep_it")
	an.result(1, "Round 1", true, {"Hits": 4, "outs": 0}, "Red")
	an.result(2, "Round 1", false, {"hits": 2}, "blue")
	h.own_held("flower_3")
	out = out.slice(2)
	check(out.map(func(l): return l[0]) == ["answer_submit", "rang_the_bell", "chose", "result", "grab"] and out[4][1] == {"run": "play#0", "obj": "flower", "thing": "flower_3"},
		"the shared rules' lines and a thing of the student's own go into this student's file, and no one else's (%s)" % [out])
	check(out.size() > 3 and out[3][1] == {"run": "play#0", "round": "round_1", "won": true, "team": "red", "numbers": {"hits": 4, "outs": 0}},
		"how a contest ended for them, in codes (%s)" % [out])
	out.clear()
	s.core_control({"kind": "setting_teacher", "id": "on", "players": [1.0]})
	h.follow()
	an.answer(1, "meadow_ball", true)
	h.own_held("flower_4")
	kit.guide_spoke("scientist", Vector3.ZERO, 4.0)
	check(kit.paused and _none(out), "a teacher's headset writes nothing (%s)" % [out])
	s.core_control({"kind": "setting_teacher", "id": "off", "players": [1.0]})
	h.follow()
	an.joined.erase("1")
	h.follow()
	check(kit.run == "" and not kit.paused, "back in the lobby, the run is over")
	s.queue_free()
	h.queue_free()
	sa.level_of = Callable()
	net.sim = null
	net.core = false
	net.players = {}
	await process_frame

## Nothing about the student: the desk these tests run on can add a line of its own (a slow frame, a lost link).
func _none(out: Array) -> bool:
	return out.filter(func(l): return not l[0] in ["quality", "link_trouble", "hmd_off", "hmd_on"]).is_empty()
