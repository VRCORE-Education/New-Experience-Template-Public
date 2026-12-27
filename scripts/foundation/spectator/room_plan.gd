class_name RoomPlan
extends Control
## The floor plan on the room screen (RoomScreen): every room with a camera, seen from above with the front wall at the top. Click a room
## to look into it. The one on the screen is lit, with an arrow from where its camera hangs. It shows rooms only, never who is where.

signal picked(camera: int)

const MOST := Vector2(420.0, 300.0)     # as big as the plan may be, in pixels, round the edge and the title
const EDGE := 8.0              # left free all round the plan
const TITLE := 34.0            # the band on top

var _now := 0
var _over := -1
var _whole := Rect2()          # what the plan covers, metres (x and z)
var _scale := 1.0

func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_exited.connect(func():
		_over = -1
		queue_redraw())
	fit()

## Whether there is a plan to draw: at least one camera says which room it looks into ("area").
static func any() -> bool:
	return RoomScreen.all_cameras().any(func(c): return c.has("area"))

func fit() -> void:
	_whole = Rect2()
	for c: Dictionary in RoomScreen.all_cameras():
		if c.has("area"):
			_whole = c.area if _whole.size == Vector2.ZERO else _whole.merge(c.area)
	var s := _whole.size.max(Vector2(0.1, 0.1))
	_scale = minf(MOST.x / s.x, MOST.y / s.y)
	custom_minimum_size = Vector2(maxf(s.x * _scale, 220.0), s.y * _scale) + Vector2(EDGE * 2.0, TITLE + EDGE * 2.0)
	queue_redraw()

func look(camera: int) -> void:
	_now = camera
	queue_redraw()

func spot(p: Vector2) -> Vector2:
	return (p - _whole.position) * _scale + Vector2(EDGE, TITLE + EDGE)

func area(i: int) -> Rect2:
	var c: Dictionary = RoomScreen.all_cameras()[i]
	if not c.has("area"):
		return Rect2()
	var r: Rect2 = c.area
	return Rect2(spot(r.position), r.size * _scale)

## The smallest room there, because a cupboard may stand inside a room. -1: none.
func at_point(p: Vector2) -> int:
	var best := -1
	for i in RoomScreen.all_cameras().size():
		if area(i).has_point(p) and (best < 0 or area(i).get_area() < area(best).get_area()):
			best = i
	return best

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var i := at_point((event as InputEventMouseMotion).position)
		if i != _over:
			_over = i
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := at_point((event as InputEventMouseButton).position)
		if i >= 0:
			picked.emit(i)
		accept_event()

func _draw() -> void:
	var font := get_theme_default_font()
	draw_style_box(RoomScreen.box(Color(TextStyle.FACE, 0.94), TextStyle.SLOT), Rect2(Vector2.ZERO, size))
	draw_string(UiStyle.title_font(), Vector2(14.0, 23.0), "Floor plan", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, TextStyle.INK)
	draw_string(font, Vector2(0.0, 22.0), "Click a room", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14.0, 14, TextStyle.MUTED)
	var all := RoomScreen.all_cameras()
	for i in all.size():
		if not all[i].has("area"):
			continue
		var on := i == _now
		draw_rect(area(i), TextStyle.FACE.lerp(TextStyle.DONE, 0.45) if on else TextStyle.FACE.lerp(TextStyle.SLOT, 0.6 if i == _over else 0.25))
		draw_rect(area(i), TextStyle.INK if on else TextStyle.MUTED, false, 2.5 if on else 1.5)
	if all[_now].has("area"):
		var from: Vector3 = all[_now].at
		var aim: Vector3 = all[_now].to
		var a := spot(Vector2(from.x, from.z)).clamp(Vector2(EDGE, TITLE + EDGE), size - Vector2(EDGE, EDGE))
		var to := Vector2(aim.x - from.x, aim.z - from.z).normalized()
		draw_circle(a, 5.0, Color(TextStyle.INK, 0.45))
		draw_colored_polygon(PackedVector2Array([a + to * 17.0, a + to * 7.0 + to.orthogonal() * 6.0, a + to * 7.0 - to.orthogonal() * 6.0]), Color(TextStyle.INK, 0.45))
	for i in all.size():
		var r := area(i)
		if r.size.x <= 0.0:
			continue
		var fs := 13
		var says := str(all[i].name)
		var lines: Array = [says] if font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x < r.size.x - 4.0 else Array(says.split(" "))
		if r.size.x < 34.0:     # a narrow one: its name runs up it
			draw_set_transform(Vector2(r.get_center().x + fs * 0.36, r.end.y), -PI / 2.0)
			draw_string(font, Vector2.ZERO, says, HORIZONTAL_ALIGNMENT_CENTER, r.size.y, fs, TextStyle.INK)
			draw_set_transform(Vector2.ZERO)
			continue
		var y := r.get_center().y + fs * 0.36 - (lines.size() - 1) * fs * 0.55
		for l: String in lines:
			draw_string(font, Vector2(r.position.x, y), l, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, TextStyle.INK)
			y += fs * 1.1
