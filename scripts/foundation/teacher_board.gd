class_name TeacherBoard
extends TeacherMenu
## A bigger teacher's menu for a game with controls of its own: a board with pages, standing in the room in front of the teacher. X on
## the left controller opens and closes it. They touch a button with the right index finger, or point the right controller at it and
## pull the trigger. A game asks for it in Game.make_teacher_menu (docs/teacher-board.md).
##
##   TeacherBoard.add_page("Round", func(state, look, me): return [...])
##
## A page is a list of rows: [the words on the left, [button, ...]]. A button is [words, what to send, lit?, why it can't work now]; the
## last one may be left out. What to send:
##   {"ask": "...", ...}     to the shared rules, on every headset at once: "pause", "chime" and "action" are the Sim's, and any other
##                           reaches SimSystem.on_teacher(seat, data)
##   {"ui": {...}}           only changes what this board remembers (look): which page, or a game's own "who"
##   {}                      a value to read
## Pages are worked out from the class's state alone, so a test can press every button (tests/test_teacher_board.gd), and the laptop's
## screen shows the same ones (RoomScreen).
##
## All buttons are one mesh, so a page costs about one draw for each word.

const READ_FROM := 0.55        # metres from the eyes to the board
const DEG := 1.0               # how tall a capital looks from there
const TABS_W := 0.135
const ROW_W := 0.56
const LABEL_W := 0.16
const ROW_H := 0.036
const PAD := 0.016
const ROWS := 11               # lines on one page; the rest are behind "More"
const LINE := 0.0012
const OVER := 70               # drawn after subtitles

static var showing := false    # open on this headset: other boards keep out of the way
static var pages: Array = []   # [name, Callable(state, look, seat) -> rows]
## Returns the line at the top of the board for a class state: how things stand. Without one it is the scene's title.
static var title_for := Callable()
## Returns true while the board must be out of sight (something every player has to see is in front of them).
static var hide_when := Callable()

var look := fresh()
var stands := StandsAhead.new()
var _spots: Array = []         # [Rect2 on the board, what to send, lit?, why it can't work now]
var _note := ""                # said at the top for a while: why the button just pressed can't work
var _note_ms := 0
var _labels: Array[Label3D] = []
var _used := 0
var _plate: MeshInstance3D
var _mesh: MeshInstance3D
var _over: MeshInstance3D      # round the button pointed at
var _size := Vector2.ZERO
var _finger := -1

# ------------------------------------------------------------------ what is on it (also for the laptop's screen)
static func add_page(name_of: String, make: Callable) -> void:
	for p: Array in pages:
		if p[0] == name_of:
			p[1] = make
			return
	pages.append([name_of, make])

static func clear() -> void:
	pages = []
	title_for = Callable()
	hide_when = Callable()
	TeacherNumbers.clear()

static func fresh() -> Dictionary:
	return {"page": "", "at": 0}

## The pages there are now: the game's, its numbers if it has any, and the class's own.
static func page_names(st: Dictionary) -> Array:
	var out := pages.map(func(p): return p[0])
	if not TeacherNumbers.list.is_empty() and (st.get("systems", {}) as Dictionary).has("numbers"):
		out.append("Numbers")
	return out + ["Class"]

static func page_of(st: Dictionary, look_now: Dictionary) -> String:
	var all := page_names(st)
	return str(look_now.page) if str(look_now.page) in all else str(all[0])

## The rows of the page that is open. me: the seat of whoever reads it, or 0 on the laptop's screen. Every button has all four parts.
static func rows_of(st: Dictionary, look_now: Dictionary, me: int) -> Array:
	var at := page_of(st, look_now)
	var out := []
	for p: Array in pages:
		if p[0] == at and (p[1] as Callable).is_valid():
			out = p[1].call(st, look_now, me)
	if at == "Numbers":
		out = TeacherNumbers.rows(st, look_now, me)
	elif at == "Class":
		out = class_rows(st)
	return out.map(func(r): return [r[0], (r[1] as Array).map(func(b): return [b[0], b[1], bool(b[2]) if b.size() > 2 else false, str(b[3]) if b.size() > 3 else ""])])

static func class_rows(st: Dictionary) -> Array:
	var on := bool(st.get("paused", false))
	var out := [["The class", [["Resume" if on else "Pause", {"ask": "pause"}, on], ["Chime", {"ask": "chime"}, false]]]]
	var press := []
	for a in Sim.actions_in(str(st.get("scene", ""))):
		press.append([str(a.get("title", a.get("id", ""))), {"ask": "action", "id": str(a.get("id", ""))}, false])
	if not press.is_empty():
		out.append(["Buttons", press])
	return out

static func title_of(st: Dictionary) -> String:
	if title_for.is_valid():
		return str(title_for.call(st))
	if bool(st.get("paused", false)):
		return "The class is paused"
	for s in Sim._controls().get("scenes", []):
		if str(s.get("id", "")) == str(st.get("scene", "")):
			return str(s.get("title", ""))
	return "Teacher menu"

# ------------------------------------------------------------------ in the headset
func _ready() -> void:
	top_level = true
	stands.from = READ_FROM
	stands.half = 0.04       # it may lean over a wall's corner: it is drawn over everything

func _exit_tree() -> void:
	showing = false

func _refresh() -> void:
	if not is_teacher():
		_open = false
	if showing != _open:
		visible = _open
		showing = _open
		stands.placed = false
	if not _open:
		return
	var rows := rows_of(player.state, look, player.seat)
	var title := _note if Time.get_ticks_msec() < _note_ms else title_of(player.state)
	var sig := JSON.stringify([rows, title, look, page_names(player.state)])
	if sig != _signature:
		_signature = sig
		_lay_out(rows, title)

## Puts the words and buttons on the board, from the top left. y runs down while laying out.
func _lay_out(rows: Array, title: String) -> void:
	if _plate == null:
		_make()
	_spots = []
	_used = 0
	var x0 := TABS_W + PAD * 2.0
	_word(title, Vector2(x0, PAD + ROW_H * 0.5), false, TextStyle.ACCENT_INK)
	var names := page_names(player.state)
	var here := page_of(player.state, look)
	for i in names.size():
		_button(Rect2(PAD, PAD + i * (ROW_H + 0.004), TABS_W, ROW_H), names[i], {"ui": {"page": names[i], "at": 0}}, here == names[i])
	# each row takes as many lines as its buttons need
	var lines := []     # [label, [[words, send, lit, width, why], ...]]
	for r: Array in rows:
		var line := [str(r[0]), []]
		var x := LABEL_W
		for b: Array in r[1]:
			var w := maxf(_width(str(b[0])) + 0.018, 0.042)
			if x + w > ROW_W and not (line[1] as Array).is_empty():
				lines.append(line)
				line = ["", []]
				x = LABEL_W
			(line[1] as Array).append([b[0], b[1], b[2], w, b[3]])
			x += w + 0.006
		lines.append(line)
	var room := ROWS if lines.size() <= ROWS else ROWS - 1
	var at := clampi(int(look.at), 0, maxi(0, (lines.size() - 1) / room))
	var y := PAD + ROW_H + 0.008
	for line: Array in lines.slice(at * room, (at + 1) * room):
		if line[0] != "":
			_word(line[0], Vector2(x0, y + ROW_H * 0.5), false, TextStyle.MUTED)
		var x := x0 + LABEL_W
		for b: Array in line[1]:
			_button(Rect2(x, y, b[3], ROW_H), str(b[0]), b[1], bool(b[2]), str(b[4]))
			x += float(b[3]) + 0.006
		y += ROW_H + 0.004
	if lines.size() > ROWS:
		var many := ceili(float(lines.size()) / room)
		_button(Rect2(x0 + LABEL_W, y, 0.12, ROW_H), "More: %d of %d" % [at + 1, many], {"ui": {"at": (at + 1) % many}}, false)
	for i in range(_used, _labels.size()):
		_labels[i].visible = false
	_draw_buttons()

func _make() -> void:
	_size = Vector2(TABS_W + ROW_W + PAD * 3.0, PAD * 2.0 + (ROWS + 1) * (ROW_H + 0.004) + 0.008)
	_plate = TextBoard.plate(_size)
	_mesh = MeshInstance3D.new()
	_over = MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.render_priority = OVER + 1
	(_plate.material_override as ShaderMaterial).render_priority = OVER
	for n: MeshInstance3D in [_plate, _mesh, _over]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	_mesh.material_override = m
	_over.material_override = m.duplicate()
	_over.material_override.render_priority = OVER + 2
	_mesh.position.z = 0.001
	_over.position.z = 0.0015

static func _em() -> float:
	return UiStyle.pixel_size_for(TextBoard.FS, READ_FROM, DEG)

func _width(t: String) -> float:
	return TextBoard.font(false).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, TextBoard.FS).x * _em()

## A place on the board, measured from its top left with y down, in the board's own frame.
func _on(p: Vector2) -> Vector3:
	return Vector3(p.x - _size.x * 0.5, _size.y * 0.5 - p.y, 0.0)

func _word(t: String, at: Vector2, middle: bool, col: Color) -> void:
	if _used == _labels.size():
		var l := Label3D.new()
		l.font = TextBoard.font(false)
		l.font_size = TextBoard.FS
		l.pixel_size = _em()
		l.outline_size = 0
		l.shaded = false
		l.double_sided = false
		l.render_priority = OVER + 3
		add_child(l)
		_labels.append(l)
	var w := _labels[_used]
	_used += 1
	w.text = t
	w.modulate = col
	w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT
	w.position = _on(at) + Vector3(0, 0, 0.003)
	w.visible = true

func _button(r: Rect2, words: String, send: Dictionary, lit: bool, why := "") -> void:
	_word(words, r.get_center(), true, TextStyle.ACCENT_INK if send.is_empty() else (TextStyle.INK if why == "" else TextStyle.MUTED))
	if not send.is_empty():
		_spots.append([r, send, lit, why])

func _quad(st: SurfaceTool, r: Rect2, z: float, c: Color) -> void:
	st.set_color(c)
	var a := _on(r.position) + Vector3(0, 0, z)
	var b := _on(r.end) + Vector3(0, 0, z)
	for p in [a, Vector3(b.x, a.y, z), b, a, b, Vector3(a.x, b.y, z)]:
		st.add_vertex(p)

## A lit button has a thick edge in the done colour and stays light, so its words read the same.
func _draw_buttons() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Array in _spots:
		_quad(st, s[0], 0.0, TextStyle.DONE if s[2] else TextStyle.SLOT)
		_quad(st, (s[0] as Rect2).grow(-LINE * (3.0 if s[2] else 1.0)), 0.0006, TextStyle.FACE.lerp(TextStyle.DONE, 0.25) if s[2] else TextStyle.FACE)
	_mesh.mesh = st.commit()

func _press(i: int) -> void:
	var send: Dictionary = _spots[i][1]
	_note = str(_spots[i][3])
	_note_ms = Time.get_ticks_msec() + 4000 if _note != "" else 0
	if send.has("ui"):
		look.merge(send.ui, true)
	elif _note == "":
		Net.send_event("teacher", send)
	Tones.play(self, "knock", -18.0)
	if player.rig.hands.size() > 1:
		player.rig.haptic(1, 0.25, 0.06)
	_refresh()

func _button_at(p: Vector3) -> int:
	if not visible:
		return -1
	var q := Vector2(p.x + _size.x * 0.5, _size.y * 0.5 - p.y)
	for i in _spots.size():
		if (_spots[i][0] as Rect2).has_point(q):
			return i
	return -1

func _process(delta: float) -> void:
	if not _open or _plate == null or player.rig.hands.size() < 2:
		_finger = -1
		return
	visible = not (hide_when.is_valid() and bool(hide_when.call()))
	if not visible:
		_finger = -1
		return
	if _note_ms > 0 and Time.get_ticks_msec() >= _note_ms:
		_note_ms = 0
		_refresh()
	stands.follow(self, player.rig.head, delta)
	var tip := to_local(HandModel.index_finger((player.rig.hands[1] as Node3D).global_transform, false)[1])     # where the finger is seen
	var i := _button_at(tip) if absf(tip.z) < TOUCH_M else -1
	if i >= 0 and _finger < 0:
		_press(i)
	_finger = i
	_mark(i if i >= 0 else _aimed())

## A frame round the button the hand is on or points at.
var _marked := -2
var _marked_in := ""
func _mark(i: int) -> void:
	if i == _marked and _marked_in == _signature:
		return
	_marked = i
	_marked_in = _signature
	_over.visible = i >= 0 and i < _spots.size()
	if not _over.visible:
		return
	var r: Rect2 = _spots[i][0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.003
	for q in [Rect2(r.position, Vector2(r.size.x, w)), Rect2(r.position + Vector2(0, r.size.y - w), Vector2(r.size.x, w)),
			Rect2(r.position, Vector2(w, r.size.y)), Rect2(r.position + Vector2(r.size.x - w, 0), Vector2(w, r.size.y))]:
		_quad(st, q, 0.0, TextStyle.INK)
	_over.mesh = st.commit()
