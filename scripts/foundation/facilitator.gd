class_name Facilitator
extends CanvasLayer
## The laptop's panel on the laptop path (desktop tests, Quest 2): what Core Launcher's Play tab does for a
## class under Core Launcher. Scenes from game.json, pause, gym or home room, the Avatar UI, play area, narration,
## language, the scene's one-tap buttons, simulated students, graphics, restart, a chime, every seat (fps, graphics
## level, Buzz, Teacher), a map of the gym with
## everyone on it, live, and which build this is (BuildInfo). It also watches for a headset whose floor looks
## turned (AlignWatch) and tells that headset to ask the teacher.
##
## H hides the panel. 1 / 2 / 3 pick the laptop's camera (above, from the front, from the side) when the laptop
## isn't playing itself. Not used under Core Launcher.

const WIDTH := 330.0

var sim: Sim
var bots: Bots
var cam: Camera3D
var watch := AlignWatch.new()

var _panel: PanelContainer
var _seats: VBoxContainer
var _status: Label
var _flagged := {}
var _seat_t := 0.0
var _map: Control
var _actions: HBoxContainer

func setup(s: Sim, b: Bots) -> Facilitator:
	sim = s
	bots = b
	return self

func _ready() -> void:
	layer = 10
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiStyle.FILL, 0.92)
	style.border_color = UiStyle.EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	var title := Label.new()
	title.text = "New Experience: facilitator"
	title.add_theme_color_override("font_color", UiStyle.TITLE)
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	_status = Label.new()
	_status.add_theme_color_override("font_color", UiStyle.TEXT)
	box.add_child(_status)
	var addr := Label.new()
	addr.text = "Laptop: %s  port %d" % [", ".join(Net.local_addresses()), Config.port]
	addr.add_theme_color_override("font_color", Color(UiStyle.TEXT, 0.7))
	addr.add_theme_font_size_override("font_size", 12)
	box.add_child(addr)
	var build := Label.new()
	build.name = "Build"
	build.text = "Build: " + BuildInfo.text()
	build.add_theme_color_override("font_color", Color(UiStyle.TEXT, 0.7))
	build.add_theme_font_size_override("font_size", 12)
	box.add_child(build)
	var scenes := _row(box, "Scene")
	for id in Sim.scene_ids():
		_button(scenes, str(id), func(): sim.set_scene(str(id)))
	var cls := _row(box, "Class")
	_button(cls, "Pause", func(): sim.set_paused(not sim.paused))
	_button(cls, "Restart", func(): sim.restart())
	_button(cls, "Chime", func(): sim.play_audio("chime"))
	var sp := _row(box, "Space")
	_button(sp, "Gym", func(): sim.set_space("gym"))
	_button(sp, "Room", func(): sim.set_space("room"))
	_button(sp, "Avatar UI", func(): sim.set_avatar_ui(not sim.avatar_ui))
	var pa := _row(box, "Play area")
	for id in PlayArea.SIZES:
		_button(pa, str(id).capitalize(), func(): sim.core_control({"kind": "setting_play_area", "id": str(id)}))   # as the Play tab: the game's rules hear it too
	var vo := _row(box, "Narration")
	_button(vo, "On", func(): sim.set_narration(true))
	_button(vo, "Off", func(): sim.set_narration(false))
	if Sim.has_setting("laptop"):     # the second screen (role "spectator") may use the teacher's menu (docs/room-screen.md)
		var ls := _row(box, "Screen")
		_button(ls, "Watches", func(): sim.set_screen_teacher(false))
		_button(ls, "Teacher", func(): sim.set_screen_teacher(true))
	var langs := Sim.languages()
	if langs.size() > 1:
		var lg := _row(box, "Language")
		for id in langs:
			_button(lg, str(id), func(): sim.set_language(str(id)))
	# the game's one-tap buttons for the scene the class is in (game.json "actions", Sim.actions_in)
	_actions = _row(box, "Buttons")
	sim.scene_changed.connect(func(_id: String): _update_actions())
	_update_actions()
	var bt := _row(box, "Bots")
	_button(bt, "-6", func(): bots.set_count(bots.count() - 6))
	_button(bt, "+6", func(): bots.set_count(bots.count() + 6))
	_button(bt, "34", func(): bots.set_count(34))
	_button(bt, "0", func(): bots.set_count(0))
	var gr := _row(box, "Graphics")
	_button(gr, "-", func(): sim.set_quality_lock(maxi(0, (sim.quality_lock if sim.quality_lock >= 0 else 5) - 1)))
	_button(gr, "+", func(): sim.set_quality_lock(mini(9, (sim.quality_lock if sim.quality_lock >= 0 else 4) + 1)))
	_button(gr, "Auto", func(): sim.set_quality_lock(-1))
	_map = Control.new()
	_map.custom_minimum_size = Vector2(WIDTH - 20, (WIDTH - 20) * Config.GYM_L / Config.GYM_W * 0.62)
	_map.draw.connect(_draw_map)
	box.add_child(_map)
	_seats = VBoxContainer.new()
	box.add_child(_seats)
	Net.snapshot_received.connect(_on_snapshot)
	sim.changed.connect(_update_status)
	_update_status()

func _row(parent: Control, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(72, 0)
	l.add_theme_color_override("font_color", Color(UiStyle.TEXT, 0.75))
	h.add_child(l)
	parent.add_child(h)
	return h

func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _update_actions() -> void:
	for i in range(_actions.get_child_count() - 1, 0, -1):   # keep the row's label
		_actions.get_child(i).queue_free()
	for a in Sim.actions_in(sim.scene):
		var id := str(a.get("id", ""))
		_button(_actions, str(a.get("title", id)), func(): sim.press_action(id))

func _update_status() -> void:
	if _status == null or sim == null:
		return
	var teach := sim.teachers.size()
	_status.text = "%s%s, %s%s  |  %d students%s, %d bots  |  %d:%02d" % [sim.scene, "  PAUSED" if sim.paused else "",
		sim.space, " (%s)" % sim.room if sim.space == "room" else "", Net.real_players().size() - teach,
		" + %d teacher%s" % [teach, "" if teach == 1 else "s"] if teach > 0 else "", bots.count() if bots else 0,
		int(sim.t) / 60, int(sim.t) % 60]
	var here := Net.players.size()
	if here > int(PlayArea.STUDENTS[PlayArea.current]):
		_status.text += "\nCrowded: this play area suits about %d" % PlayArea.STUDENTS[PlayArea.current]

func _on_snapshot(players: Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for seat in watch.update(players, 1.0 / Net.SNAP_HZ, now):
		_flagged[seat] = now
		print("[align] seat %d keeps standing inside classmates: its floor may be turned (face the front, recentre, restart the game)" % seat)
		Net.ask_align_check(seat)
	_map.queue_redraw()

func _process(delta: float) -> void:
	_seat_t -= delta
	if _seat_t <= 0.0:
		_seat_t = 1.0
		_update_status()
		_update_seats()

func _update_seats() -> void:
	for c in _seats.get_children():
		c.queue_free()
	var ids := Net.real_players()
	ids.sort_custom(func(a, b): return int(Net.players[a].seat) < int(Net.players[b].seat))
	for id in ids:
		var p: Dictionary = Net.players[id]
		var seat := int(p.seat)
		var row := HBoxContainer.new()
		var l := Label.new()
		var q: Dictionary = p.get("quality", {})
		var gfx := "Q%d/%d %d Hz%s" % [q.level, q.max, q.refresh, " L" if q.get("locked", false) else ""] if not q.is_empty() else "Q -"
		var quiet: bool = Time.get_ticks_msec() - int(p.get("last", Time.get_ticks_msec())) > 2000 and int(id) != 1
		l.text = "Seat %d  %s  %d fps  %s%s%s" % [seat, ("TEACHER " if sim.is_teacher(seat) else "") + str(Net.names.get(seat, "")), int(p.fps), gfx,
			"  quiet" if quiet else "", "  FLOOR?" if _flagged.has(seat) else ""]
		l.add_theme_color_override("font_color", UiStyle.WAIT if quiet or _flagged.has(seat) else UiStyle.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		_button(row, "Buzz", func(): Net.nudge(seat))
		_button(row, "Student" if sim.is_teacher(seat) else "Teacher", func(): sim.set_teacher(seat, not sim.is_teacher(seat)))
		_seats.add_child(row)

# The gym from above, north up: real students in their colour, bots grey, everyone's facing as a tick.
func _draw_map() -> void:
	var size := _map.size
	var scale := minf(size.x / Config.GYM_W, size.y / Config.GYM_L)
	var origin := size * 0.5
	var r := Rect2(origin - Vector2(Config.GYM_W, Config.GYM_L) * 0.5 * scale, Vector2(Config.GYM_W, Config.GYM_L) * scale)
	_map.draw_rect(r, Color(0.12, 0.14, 0.18), true)
	_map.draw_rect(r, UiStyle.EDGE, false, 1.0)
	_map.draw_string(ThemeDB.fallback_font, r.position + Vector2(r.size.x * 0.5 - 18, 14), "FRONT", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(UiStyle.TEXT, 0.6))
	if PlayArea.current != PlayArea.DEFAULT:
		var a := PlayArea.size()
		_map.draw_rect(Rect2(origin - a * 0.5 * scale, a * scale), Color(UiStyle.GLOW, 0.8), false, 1.5)
	if sim and sim.space == "room":
		var s := Config.room_centre()
		var half := Config.room_size * 0.5
		_map.draw_rect(Rect2(origin + (s - Vector2(half, half)) * scale, Vector2(Config.room_size, Config.room_size) * scale), Color(UiStyle.GLOW, 0.5), false, 1.5)
	for id in Net.players:
		var p: Dictionary = Net.players[id]
		var h: Vector3 = p.head
		var at := origin + Vector2(h.x, h.z) * scale
		var col: Color = Color(0.6, 0.6, 0.6) if p.bot else Classmates.colour_of(int(p.seat))
		_map.draw_circle(at, 4.0, col)
		var f := Basis(p.hq as Quaternion) * Vector3(0, 0, -1)
		_map.draw_line(at, at + Vector2(f.x, f.z).normalized() * 8.0, col, 1.5)

func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_H:
			_panel.visible = not _panel.visible
		KEY_1, KEY_2, KEY_3:
			if cam:
				view(k.keycode - KEY_1)

## The laptop's own camera: 0 above the gym, 1 from behind the back wall looking to the front, 2 from the side.
func view(i: int) -> void:
	if cam == null:
		return
	match i:
		0: cam.global_transform = Transform3D(Basis(), Vector3(0, 22, 0.01)).looking_at(Vector3.ZERO, Vector3.FORWARD)
		1: cam.global_transform = Transform3D(Basis(), Vector3(0, 7, 15)).looking_at(Vector3(0, 0, -2), Vector3.UP)
		2: cam.global_transform = Transform3D(Basis(), Vector3(14, 6, 0)).looking_at(Vector3.ZERO, Vector3.UP)
