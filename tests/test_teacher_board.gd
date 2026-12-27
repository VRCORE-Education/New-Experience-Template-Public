extends SceneTree
## godot --headless --path . -s tests/test_teacher_board.gd
## The teacher's board (docs/teacher-board.md) and the laptop's screen with a camera in each room (docs/room-screen.md): the same pages
## on both, every button does something or says why not, only a teacher is heard, and two machines agree on the numbers.
## With a screen, "-- --pictures=FOLDER" also saves what they look like.

const ROOMS := [{"name": "Kitchen", "at": Vector3(1.8, 2.3, -1.8), "to": Vector3(-0.5, 0.8, 0.5), "area": Rect2(-2, -2, 4, 4)},
	{"name": "Hall", "at": Vector3(2.2, 2.3, 1.8), "to": Vector3(4, 0.8, -1), "area": Rect2(2, -2, 3, 4)},
	{"name": "Cupboard", "at": Vector3(-1.9, 2.3, 1.9), "to": Vector3(-1.4, 0.8, 1.2), "area": Rect2(-2, 1, 1, 1)}]

var fails := 0
var net: Node
var sims: Array = []
var Board: GDScript
var Numbers: GDScript
var Screen: GDScript
var player: Node
var pics := ""

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pictures="):
			pics = arg.trim_prefix("--pictures=")
			DirAccess.make_dir_recursive_absolute(pics)
	_run.call_deferred()

func ask(seat: int, data: Dictionary) -> void:
	var sent: Dictionary = JSON.parse_string(JSON.stringify(data))     # as the class's log brings it
	for s: Node in sims:
		s._teacher_asks(seat, sent.duplicate(true))

func _state() -> Dictionary:
	return JSON.parse_string(JSON.stringify(sims[0].state()))

func picture(called: String) -> void:
	if pics == "":
		return
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [pics, called])

func _run() -> void:
	load("res://scripts/game/starter_example.gd").for_tests()   # the example, whatever the game is
	Board = load("res://scripts/foundation/teacher_board.gd")
	Numbers = load("res://scripts/foundation/teacher_numbers.gd")
	Screen = load("res://scripts/foundation/spectator/room_screen.gd")
	net = root.get_node("Net")
	net.core = true
	net.my_seat = 1
	net.players = {}
	for seat in [1, 2]:
		net.players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.4, 0), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	Numbers.add("round_s", "Each round, seconds", 120.0, 10.0, 30.0, 600.0)
	Numbers.add("speed", "Speed", 1.0, 0.5, 1.0, 3.0)
	for k in 2:
		var s: Node = load("res://scripts/foundation/sim.gd").new()
		root.add_child(s)
		s.set_process(false)
		s.install_systems()
		s.add_system("numbers", Numbers.new())
		s.set_scene("play")
		s.core_step(0.1)
		sims.append(s)
	_numbers()
	_pages()
	await _in_the_headset()
	await _on_the_laptop()
	check(sims[0].digest() == sims[1].digest(), "two machines agree on all of it")
	Board.clear()
	Screen.clear()
	net.core = false
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)

func _numbers() -> void:
	var n: Node = sims[0].system("numbers")
	var to := {"ask": "numbers", "do": "value", "id": "round_s", "v": 130.0}
	ask(1, to)
	check(n.value("round_s") == 120.0, "a student can't change a number")
	for s: Node in sims:
		s.set_teacher(1, true)
	ask(1, to)
	check(n.value("round_s") == 130.0 and Numbers.value_in(_state(), "round_s") == 130.0, "a teacher can, and every headset is told")
	ask(1, {"ask": "numbers", "do": "value", "id": "round_s", "v": 9000.0})
	check(n.value("round_s") == 600.0, "never past the most it may be")
	for s: Node in sims:
		s.start_over()
	check(n.value("round_s") == 600.0, "it stays when a round starts from a clean slate")
	ask(1, {"ask": "numbers", "do": "value", "id": "round_s", "v": null})
	check(n.value("round_s") == 120.0, "Usual is the game's own again")
	ask(1, {"ask": "numbers", "do": "value", "id": "speed", "v": 2.0})
	ask(1, {"ask": "numbers", "do": "normal"})
	check(n.values.is_empty(), "and Back to normal is all of them")

## Every button of every page: it changes the class, or the menu, or it says why it can't.
func _pages() -> void:
	Board.add_page("Round", func(_st: Dictionary, look: Dictionary, me: int) -> Array:
		return [["Who", [["Red", {"ui": {"who": "red"}}, look.get("who", "red") == "red"], ["Blue", {"ui": {"who": "blue"}}, look.get("who", "red") == "blue"]]],
			["Seat", [[str(me), {}]]], ["Later", [["Not yet", {"ask": "game"}, false, "Start a round first"]]]])
	var look: Dictionary = Board.fresh()
	check(Board.page_names(_state()) == ["Round", "Numbers", "Class"], "the game's pages come first, then its numbers and the class")
	check(Board.page_of(_state(), look) == "Round", "it opens on the first")
	var pressed := 0
	var dead := []
	for page: String in Board.page_names(_state()):
		look.page = page
		for r: Array in Board.rows_of(_state(), look, 1):
			for b: Array in r[1]:
				if b.size() != 4:
					dead.append(b)
				elif not (b[1] as Dictionary).is_empty() and not b[1].has("ui") and b[3] == "" and not (b[1].ask in ["chime", "action"]) and not b[2]:
					var was := JSON.stringify(_strip(_state()))
					ask(1, b[1])
					pressed += 1
					if JSON.stringify(_strip(_state())) == was:
						dead.append(b)
	check(dead.is_empty() and pressed >= 4, "every button does what it says (%d pressed, %s)" % [pressed, dead])
	ask(1, {"ask": "numbers", "do": "normal"})
	for s: Node in sims:
		s.set_paused(false)

func _strip(st: Dictionary) -> Dictionary:
	st.erase("t")
	return st

func _in_the_headset() -> void:
	var rig: Node3D = load("res://tests/fake_rig.gd").new()
	root.add_child(rig)
	player = load("res://scripts/foundation/player.gd").new()     # never in the tree: only its seat, state and rig are used
	player.rig = rig
	player.seat = 1
	player.scene = "play"
	player.state = _state()
	var menu: Node3D = Board.new().setup(player)
	root.add_child(menu)
	var cam: Camera3D
	if pics != "":
		cam = Camera3D.new()
		rig.head.add_child(cam)
		cam.fov = 80.0
		cam.make_current()
	rig.button_pressed.emit(0, "ax_button")
	await process_frame
	await process_frame
	check(menu.visible and Board.showing and menu.global_position.distance_to(rig.head.global_position) < 0.7, "X opens it in front of their eyes")
	await picture("teacher_board")
	await _touch(menu, rig, "Numbers")
	check(menu.look.page == "Numbers", "a finger on a page's name opens that page")
	await picture("teacher_board_numbers")
	net.core = false      # with no class to send to, a press waits in the unsent queue, where the test can read it
	net._unsent.clear()
	await _touch(menu, rig, "+")
	check(net._unsent.size() == 1 and net._unsent[0].k == "teacher" and net._unsent[0].d.v == 130.0, "a press on + is sent to the rules, once")
	net._unsent.clear()
	net.core = true
	menu.look.page = "Round"
	menu._refresh()
	await _touch(menu, rig, "Not yet")
	check(menu._note == "Start a round first", "one that can't work now says why")
	await picture("teacher_board_note")
	var at := menu.global_position
	rig.head.rotate_y(0.4)
	await process_frame
	check(menu.global_position.distance_to(at) < 0.001, "it isn't stuck to the head")
	Board.hide_when = func() -> bool: return true
	await process_frame
	check(not menu.visible, "a game can have it out of sight for a moment")
	Board.hide_when = Callable()
	player.state.teachers = []
	menu._refresh()
	check(not menu.visible and not Board.showing, "no longer a teacher: it is gone")
	menu.free()
	player.free()
	rig.free()

## The right index finger's tip on the button with these words, then away again.
func _touch(menu: Node3D, rig: Node3D, words: String) -> void:
	for i in menu._spots.size():
		var on: Vector3 = menu._on((menu._spots[i][0] as Rect2).get_center())
		if menu._labels.any(func(l): return l.visible and l.text == words and Vector2(l.position.x - on.x, l.position.y - on.y).length() < 0.001):
			var tip: Vector3 = load("res://scripts/foundation/hand_model.gd").index_finger(Transform3D.IDENTITY, false)[1]
			var into := Basis.looking_at(-menu.global_basis.z.normalized())
			rig.hands[1].global_transform = Transform3D(into, menu.to_global(on) - into * tip)
			await process_frame
			await process_frame
			rig.hands[1].global_transform = Transform3D(into, menu.to_global(on) - into * tip + menu.global_basis.z.normalized() * 0.3)
			await process_frame
			await process_frame
			return
	check(false, "no button '%s'" % words)

func _on_the_laptop() -> void:
	check(Screen.all_cameras().size() == 4, "before a game says where its cameras are, there is one at each corner")
	Screen.cameras = ROOMS
	if pics != "":
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.25, 0.28, 0.32)
		root.add_child(env)
		for i in 9:
			var m := MeshInstance3D.new()
			m.mesh = BoxMesh.new()
			m.position = Vector3(-2 + i * 0.8, 0.5, sin(i * 2.0))
			root.add_child(m)
	var v: Node = Screen.new()
	root.add_child(v)
	v._on_room_state(_state())
	check(v._name.text == "Kitchen" and v.camera.global_position == ROOMS[0].at and v.map.visible, "it starts in the first room, with the floor plan")
	v.step(-1)
	check(v._name.text == "Cupboard", "the arrows go round")
	var i: int = v.map.at_point(v.map.area(2).get_center())
	check(i == 2, "a click on a cupboard inside a room is the cupboard")
	check(v.map.at_point(v.map.area(1).get_center()) == 1, "and one on the hall is the hall")
	check(v.muted and AudioServer.is_bus_mute(0), "the sound is off at the start")
	v.set_night_vision(true)
	check(not v.night_vision and not v._keys.night.visible, "no night vision unless the game has it")
	var lamps := [false]
	Screen.night = func(on: bool): lamps[0] = on
	v.set_night_vision(true)
	check(lamps[0] and v._keys.night.visible, "and the game turns up its lamps when it has")
	v.set_night_vision(false)
	v.toggle_menu()
	check(not v.menu.visible and v._note.text == Screen.NOT_TEACHER, "the menu stays shut on a screen that only watches")
	for s: Node in sims:
		s.set_teacher(1, false)
	ask(0, {"ask": "pause"})
	check(not sims[0].paused, "and the rules don't hear it")
	for s: Node in sims:
		s.core_control({"kind": "setting_laptop", "id": "teacher"})
	v._on_room_state(_state())
	v.look_through(0)
	v.toggle_menu()
	check(v.menu.visible and v.menu._tabs.get_child_count() == 3, "as a teacher it opens, with the headset's own pages")
	await picture("room_screen_menu")
	ask(0, {"ask": "pause"})
	check(sims[0].paused, "and its presses are heard")
	ask(0, {"ask": "pause"})
	v.toggle_menu()
	v.set_auto(true)
	v._process(8.1)
	check(v.at == 1, "Auto switch goes to the next room by itself")
	v._process(0.0)
	await picture("room_screen")
	Screen.cameras = ROOMS.slice(0, 1)
	Screen.again()
	check(v.at == 0 and v._name.text == "Kitchen", "when the rooms change it looks again")
	v.free()
	check(not AudioServer.is_bus_mute(0), "and it leaves the sound as it was")
