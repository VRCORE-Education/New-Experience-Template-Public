class_name RoomMenu
extends PanelContainer
## The teacher's menu on the room screen (RoomScreen): the same pages and buttons as the board in a teacher's headset (TeacherBoard), to
## click. The rules hear it only while the Play tab's "Laptop screen" says Teacher.

const TABS_W := 128.0
const ROWS := Vector2(706, 460)
const LABEL_W := 196.0

var view: RoomScreen
var look := TeacherBoard.fresh()
var _st := {}
var _sig := ""
var _tabs: VBoxContainer
var _title: Label
var _rows: VBoxContainer
var _scroll: ScrollContainer

func _init() -> void:
	add_theme_stylebox_override("panel", RoomScreen.box(Color(TextStyle.FACE, 0.97), TextStyle.SLOT, 14.0))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 12)
	add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	all.add_child(top)
	var called := RoomScreen.words(22, TextStyle.INK, true)
	called.text = "Teacher menu"
	called.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(called)
	_title = RoomScreen.words(16, TextStyle.MUTED)
	top.add_child(_title)
	top.add_child(_make("Close", false, "", func(): view.toggle_menu()))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	all.add_child(h)
	_tabs = VBoxContainer.new()
	_tabs.custom_minimum_size.x = TABS_W
	_tabs.add_theme_constant_override("separation", 4)
	h.add_child(_tabs)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = ROWS
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)

func show_state(st: Dictionary) -> void:
	_st = st
	if not visible:
		return
	_title.text = TeacherBoard.title_of(st)
	var rows := TeacherBoard.rows_of(st, look, 0)
	var sig := JSON.stringify([rows, look, TeacherBoard.page_names(st)])
	if sig == _sig:     # the buttons are made again only when they change, so a click is never lost
		return
	_sig = sig
	for old in _tabs.get_children() + _rows.get_children():
		old.get_parent().remove_child(old)
		old.queue_free()
	for p: String in TeacherBoard.page_names(st):
		_tabs.add_child(_make(p, TeacherBoard.page_of(st, look) == p, "", press.bind({"ui": {"page": p, "at": 0}})))
	for r: Array in rows:
		var line := HBoxContainer.new()
		line.custom_minimum_size.y = 33.0
		var name_of := RoomScreen.words(16, TextStyle.INK)
		name_of.text = str(r[0])
		name_of.custom_minimum_size.x = LABEL_W
		name_of.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(name_of)
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(flow)
		for b: Array in r[1]:
			if (b[1] as Dictionary).is_empty():     # only to read
				var t := RoomScreen.words(16, TextStyle.ACCENT_INK, true)
				t.text = " %s " % b[0]
				t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				flow.add_child(t)
			else:
				flow.add_child(_make(str(b[0]), bool(b[2]), str(b[3]), press.bind(b[1], str(b[3]))))
		_rows.add_child(line)

func _make(text: String, lit: bool, why: String, does: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 15)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, TextStyle.INK)
	var fill := TextStyle.FACE.lerp(TextStyle.DONE, 0.35) if lit else TextStyle.FACE.lightened(0.3)
	b.add_theme_stylebox_override("normal", RoomScreen.box(fill, TextStyle.DONE if lit else TextStyle.SLOT, 8.0))
	b.add_theme_stylebox_override("hover", RoomScreen.box(fill.lerp(TextStyle.SLOT, 0.3), TextStyle.MUTED, 8.0))
	b.add_theme_stylebox_override("pressed", RoomScreen.box(fill.lerp(TextStyle.SLOT, 0.7), TextStyle.INK, 8.0))
	b.pressed.connect(does)
	if why != "":
		b.modulate.a = 0.5
		b.tooltip_text = why
	return b

## why: the reason it can't work now, or "".
func press(send: Dictionary, why := "") -> void:
	if why != "":
		view.say_why(why)
	elif send.has("ui"):
		look.merge(send.ui, true)
		_scroll.scroll_vertical = 0
		show_state(_st)
	else:
		view.ask(send)
