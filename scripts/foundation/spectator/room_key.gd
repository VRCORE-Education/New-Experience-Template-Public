class_name RoomKey
extends Button
## A key on the room screen (RoomScreen): a lamp that is lit while what it does is on, its words, and the keyboard's letter for it on a
## small cap. It never takes the keyboard: the arrows are for the cameras.

const HIGH := 42.0
const CAP := 22.0

var letter := ""
var lamp := true
var lit := false:
	set(on):
		if on != lit:
			lit = on
			_dress()
## How far along something is, 0 to 1, as a line along the key's foot. Nothing at 0.
var along := 0.0:
	set(to):
		if not is_equal_approx(to, along):
			along = to
			queue_redraw()

static func make(words: String, cap: String, press: Callable, with_lamp := true) -> RoomKey:
	var k := RoomKey.new()
	k.text = words
	k.letter = cap
	k.lamp = with_lamp
	k.focus_mode = Control.FOCUS_NONE
	k.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	k.alignment = HORIZONTAL_ALIGNMENT_LEFT if with_lamp else HORIZONTAL_ALIGNMENT_CENTER
	k.custom_minimum_size = Vector2(HIGH, HIGH)
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	k.add_theme_font_size_override("font_size", 16 if with_lamp else 22)
	k.pressed.connect(press)
	k._dress()
	return k

func _dress() -> void:
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		add_theme_color_override(c, TextStyle.INK)
	for s in ["normal", "hover", "pressed"]:
		var b := RoomScreen.box(TextStyle.FACE.lerp(TextStyle.SLOT, {"normal": 0.0, "hover": 0.35, "pressed": 0.7}[s]), TextStyle.DONE if lit else TextStyle.SLOT)
		if lit:
			b.set_border_width_all(2)
		if lamp:
			b.content_margin_left = 30.0
			b.content_margin_right = CAP + 18.0
		add_theme_stylebox_override(s, b)
	queue_redraw()

func _draw() -> void:
	if lamp:
		draw_circle(Vector2(16.0, size.y * 0.5), 5.0, TextStyle.DONE if lit else TextStyle.SLOT, true, -1.0, true)
	if letter != "":
		var r := Rect2(size.x - CAP - 10.0, (size.y - CAP) * 0.5, CAP, CAP)
		draw_style_box(RoomScreen.box(TextStyle.FACE.lerp(TextStyle.SLOT, 0.35), TextStyle.SLOT), r)
		draw_string(UiStyle.title_font(), Vector2(r.position.x, r.get_center().y + 4.6), letter, HORIZONTAL_ALIGNMENT_CENTER, CAP, 13, TextStyle.INK)
	if along > 0.0:
		draw_line(Vector2(6.0, size.y - 4.0), Vector2(6.0 + (size.x - 12.0) * minf(along, 1.0), size.y - 4.0), TextStyle.DONE, 2.0)
