class_name RoomScreen
extends SpectatorView
## A second screen for a game with rooms: one camera in each, with a floor plan to pick a room on, and the teacher's menu to click. A game
## asks for it in Game.make_spectator (docs/room-screen.md). The screen every
## other game has, which follows the students, is SpectatorView.
##
##   RoomScreen.cameras = [{"name": "Kitchen", "at": Vector3(1.8, 2.2, -1.8), "to": Vector3(0, 0.8, 0), "area": Rect2(-2, -2, 4, 4)}, ...]
##       where each one hangs and looks (metres, the game's own frame), and the room's corner and size on the floor for the plan
##
## It only watches. It has no seat, and nothing it shows changes the game. The one thing it can send is a press on the teacher's menu, and the
## rules hear that only while the Play tab's "Laptop screen" says Teacher (Net.screen_asks, Sim.screen_teacher). The sound is off
## until somebody turns it on, because the laptop usually stands beside the players.
##
## Keys: left and right arrow  the camera before and after    M  sound on or off    X  the teacher's menu    P  the floor plan
##       A  go to the next camera by itself, every AUTO_S seconds    N  night vision, if the game has it
##       H  hide or show everything but the picture    F (or F11, Alt+Enter)  full screen
## --camera=N starts at that camera (1 is the first).

const FOV_ROOM := 78.0
const AUTO_S := 8.0            # how long each camera stays when they switch by themselves
const NOT_TEACHER := "Set Laptop screen to Teacher on the Play tab first"
const TOO_OLD := "This Core Launcher can't send the menu's buttons yet. It needs an update"

## [{"name", "at", "to", "area"?}]. A game that moves its rooms sets it again and calls RoomScreen.again().
static var cameras: Array = []
## Set by a game with dark rooms: called with true or false when night vision goes on or off on this screen, to turn up the light its
## rooms have here. An empty function is enough: the picture itself is made brighter and green. Without one there is no such key.
static var night := Callable()
## Returns [a big line, a small line] for the plate at the bottom right, from the class's state. Without one: the scene, and SpectatorView.status_for.
static var time_for := Callable()
static var inst: RoomScreen

var at := 0                    # which camera
var night_vision := false
var muted := true
var switching := false         # the cameras switch by themselves
var menu: RoomMenu
var map: RoomPlan
var _auto_s := 0.0
var _ui: Control
var _green: ColorRect
var _dark: ColorRect           # over the picture while the graphics warm up, which would show as specks in it
var _middle: VBoxContainer
var _name: Label
var _which: Label
var _big: Label
var _small: Label
var _note: Label
var _note_s := 0.0
var _said: Label
var _said_s := 0.0
var _keys := {}
var _voice: Voice

static func clear() -> void:
	cameras = []
	night = Callable()
	time_for = Callable()

## The cameras are somewhere else now.
static func again() -> void:
	if inst and is_instance_valid(inst):
		inst.map.fit()
		inst.look_through(mini(inst.at, all_cameras().size() - 1))

## The game's, or one high over each corner of the play area until it has said its own.
static func all_cameras() -> Array:
	if not cameras.is_empty():
		return cameras
	var out := []
	for i in 4:
		out.append({"name": ["Front left", "Front right", "Back left", "Back right"][i], "at": corner_spot(PlayArea.size(), i), "to": Vector3(0, 0.8, 0)})
	return out

func _ready() -> void:
	inst = self
	camera = Camera3D.new()
	camera.name = "RoomCamera"
	camera.fov = FOV_ROOM
	camera.near = 0.03
	camera.far = 200.0
	add_child(camera)
	camera.make_current()
	_voice = Voice.new()       # whatever the game says out loud on this screen, with its words
	_voice.name = "Voice"
	Voice.inst = _voice
	add_child(_voice)
	_voice.subtitle.connect(_say)
	_build()
	Net.state_received.connect(_on_room_state)
	PlayArea.listeners.append(_on_area)
	_window_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--camera="):
			at = clampi(int(arg.trim_prefix("--camera=")) - 1, 0, all_cameras().size() - 1)
	look_through(at)
	set_muted(true)
	say_why("The sound is off. Press M to turn it on", 12.0)
	_on_room_state({})
	if Core.perf:
		_hide_perf()
	else:
		Core.tools_ready.connect(_hide_perf, CONNECT_ONE_SHOT)

func _exit_tree() -> void:
	AudioServer.set_bus_mute(0, false)
	PlayArea.listeners.erase(_on_area)
	if inst == self:
		inst = null

func _on_area(_id: String) -> void:
	again()

func _on_room_state(st: Dictionary) -> void:
	if st.has("audio") and st.size() <= 1:
		return
	state = st
	_voice.hold(bool(st.get("paused", false)))
	var said: Array = time_for.call(st) if time_for.is_valid() and not st.is_empty() \
		else ["Waiting", "The game isn't connected yet"] if st.is_empty() else [TeacherBoard.title_of(st), str(status_for.call(st)) if status_for.is_valid() else ""]
	_big.text = str(said[0])
	_small.text = str(said[1])
	_small.visible = _small.text != ""
	if not is_teacher():
		menu.visible = false
	menu.show_state(st)
	_light()

func is_teacher() -> bool:
	return bool(state.get("screen_teacher", false))

## No student is ever left out of the picture.
func own_seat() -> int:
	return 0

# ------------------------------------------------------------------ what the keys do
func look_through(i: int) -> void:
	var all := all_cameras()
	at = posmod(i, all.size())
	_auto_s = AUTO_S     # a camera picked by hand stays as long as any other
	var c: Dictionary = all[at]
	camera.global_transform = Transform3D(Basis(), c.at).looking_at(c.to)
	_name.text = str(c.name)
	_which.text = "Camera %d of %d" % [at + 1, all.size()]
	map.look(at)
	_light()

func step(by: int) -> void:
	look_through(at + by)

func set_night_vision(on: bool) -> void:
	if not night.is_valid():
		return
	night_vision = on
	night.call(on)
	_light()

func set_auto(on: bool) -> void:
	switching = on
	_auto_s = AUTO_S
	_light()

func set_muted(on: bool) -> void:
	muted = on
	AudioServer.set_bus_mute(0, on)
	_note_s = 0.0
	_light()

func toggle_map() -> void:
	map.visible = not map.visible and RoomPlan.any()
	_light()

func toggle_menu() -> void:
	if not is_teacher():
		say_why(NOT_TEACHER)
		return
	menu.visible = not menu.visible
	_note_s = 0.0
	menu.show_state(state)
	_light()

func hide_all(on: bool) -> void:
	_ui.visible = not on

## A press on the teacher's menu.
func ask(send: Dictionary) -> void:
	if not is_teacher():
		say_why(NOT_TEACHER)
	elif not Net.screen_asks(send):
		say_why(TOO_OLD if Net.core and Net.connected else "The game isn't connected")

func say_why(words_now: String, seconds := 4.0) -> void:
	_note.text = words_now
	_note_s = seconds

func _say(who: String, text: String, seconds: float) -> void:
	_said.text = text if who == "" else who + ": " + text
	_said_s = seconds + 0.5 if text != "" else 0.0

## Everything that follows from the switches.
func _light() -> void:
	_green.visible = night_vision
	for on: Array in [["auto", switching], ["night", night_vision], ["sound", not muted], ["map", map.visible], ["menu", menu.visible]]:
		(_keys[on[0]] as RoomKey).lit = on[1]
	(_keys.sound as RoomKey).text = "Sound off" if muted else "Sound on"
	(_keys.auto as RoomKey).along = 0.0
	(_keys.night as RoomKey).visible = night.is_valid()
	(_keys.map as RoomKey).visible = RoomPlan.any()
	(_keys.menu as RoomKey).visible = Sim.has_setting("laptop")
	(_keys.menu as RoomKey).modulate.a = 1.0 if is_teacher() else 0.45
	_middle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if menu.visible else Control.SIZE_SHRINK_END     # the menu stands where the words were

# ------------------------------------------------------------------ building it
static func box(fill: Color, edge: Color, pad := 10.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

static func words(size: int, colour: Color, bold := false) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if bold:
		l.add_theme_font_override("font", UiStyle.title_font())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## A plate with a big line and a small one.
func _plate(row: HBoxContainer) -> Array:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 236.0
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", box(TextStyle.FACE, TextStyle.SLOT, 12.0))
	row.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	p.add_child(v)
	var big := words(20, TextStyle.INK, true)
	var small := words(14, TextStyle.MUTED)
	v.add_child(big)
	v.add_child(small)
	return [big, small]

func _build() -> void:
	var w := get_window()      # the words keep their size on a TV, and the picture its sharpness
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = Vector2i(1600, 900)
	var under := CanvasLayer.new()
	under.layer = 1
	add_child(under)
	_green = ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/night_vision.gdshader")
	_green.material = m
	_dark = ColorRect.new()
	_dark.color = Color.BLACK
	for r: ColorRect in [_green, _dark]:
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		under.add_child(r)
	var over := CanvasLayer.new()
	over.layer = 2
	add_child(over)
	_ui = VBoxContainer.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_theme_constant_override("separation", 10)
	over.add_child(_ui)
	# the floor plan on the left, the teacher's menu on the right, and what is said between them
	var above := MarginContainer.new()
	above.size_flags_vertical = Control.SIZE_EXPAND_FILL
	above.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top"]:
		above.add_theme_constant_override("margin_" + side, 16)
	_ui.add_child(above)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	above.add_child(row)
	map = RoomPlan.new()
	map.size_flags_vertical = Control.SIZE_SHRINK_END
	map.visible = RoomPlan.any()
	map.picked.connect(look_through)
	row.add_child(map)
	_middle = VBoxContainer.new()
	_middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_middle.add_theme_constant_override("separation", 10)
	row.add_child(_middle)
	_note = words(18, TextStyle.ACCENT_INK)
	_said = words(22, TextStyle.INK)
	for l: Label in [_note, _said]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		l.add_theme_stylebox_override("normal", box(Color(TextStyle.FACE, 0.92), TextStyle.SLOT))
		l.visible = false
		_middle.add_child(l)
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_said.custom_minimum_size.x = 700.0
	menu = RoomMenu.new()
	menu.view = self
	menu.visible = false
	menu.size_flags_horizontal = Control.SIZE_SHRINK_END
	menu.size_flags_vertical = Control.SIZE_SHRINK_END
	above.add_child(menu)
	var bar := PanelContainer.new()
	var bar_box := box(Color(TextStyle.FACE.darkened(0.12), 0.95), TextStyle.SLOT, 12.0)
	bar_box.set_corner_radius_all(0)
	bar.add_theme_stylebox_override("panel", bar_box)
	_ui.add_child(bar)
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 8)
	bar.add_child(keys)
	var cam := _plate(keys)
	_name = cam[0]
	_which = cam[1]
	_keys.back = RoomKey.make("<", "", step.bind(-1), false)
	_keys.next = RoomKey.make(">", "", step.bind(1), false)
	_keys.auto = RoomKey.make("Auto switch", "A", func(): set_auto(not switching))
	_keys.night = RoomKey.make("Night vision", "N", func(): set_night_vision(not night_vision))
	_keys.sound = RoomKey.make("Sound off", "M", func(): set_muted(not muted))
	_keys.map = RoomKey.make("Floor plan", "P", toggle_map)
	_keys.menu = RoomKey.make("Teacher menu", "X", toggle_menu)
	for id: String in ["back", "next", "auto", "night", "sound", "map", "menu"]:
		keys.add_child(_keys[id])
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keys.add_child(gap)
	var now := _plate(keys)
	_big = now[0]
	_small = now[1]

# ------------------------------------------------------------------ each frame
func _process(delta: float) -> void:
	if switching:
		_auto_s -= delta
		if _auto_s <= 0.0:
			step(1)
		(_keys.auto as RoomKey).along = 1.0 - _auto_s / AUTO_S
	_dark.modulate.a = 1.0 if ShaderWarmup.busy() else maxf(_dark.modulate.a - delta / 0.5, 0.0)
	_note_s -= delta
	_note.visible = _note_s > 0.0
	if not bool(state.get("paused", false)):
		_said_s -= delta
	_said.visible = _said_s > 0.0

func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	match k.physical_keycode:     # held down, the arrows go on
		KEY_LEFT:
			step(-1)
			return
		KEY_RIGHT:
			step(1)
			return
	if k.echo:
		return
	match k.physical_keycode:
		KEY_F, KEY_F11:     # a Mac keeps F11 for itself
			set_fullscreen(not is_fullscreen())
		KEY_ENTER:
			if k.alt_pressed:
				set_fullscreen(not is_fullscreen())
		KEY_A:
			set_auto(not switching)
		KEY_N:
			set_night_vision(not night_vision)
		KEY_M:
			set_muted(not muted)
		KEY_P:
			toggle_map()
		KEY_X:
			toggle_menu()
		KEY_H:
			hide_all(_ui.visible)
