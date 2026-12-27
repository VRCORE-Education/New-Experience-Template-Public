class_name SpectatorHud
extends CanvasLayer
## What the second screen shows over its cameras (docs/spectator.md): a top bar with the game's name, the scene, its
## clock and how many students are in, the game's own line under it (SpectatorView.status_for), a feed of what just
## happened (first names from the session), the shot's name, the followed student's card and a mini-map of the gym,
## and the dissolve between shots. The reel maker's title cards and notes go here too. Only the screen sees any of
## it: the headsets never do. Calm colours, no alarm red (the players are children).

const FEED_MAX := 4
const FEED_S := 6.0
const SHOT_S := 3.0
const MAP_W := 300.0

var view: SpectatorView
var clean := false
var reel_mode := false

var _bar: PanelContainer
var _game: Label
var _scene: Label
var _clock: Label
var _count: Label
var _status: Label
var _feed: VBoxContainer
var _feed_t: Array[float] = []
var _shot: Label
var _shot_t := 0.0
var _card: PanelContainer
var _card_name: Label
var _card_line: Label
var _map: SpectatorMap
var _fade: TextureRect
var _fade_t := 0.0
var _fade_len := 0.4
var _title_card: PanelContainer
var _title: Label
var _sub: Label
var _note: Label
var _note_t := 0.0

func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_fade = TextureRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.stretch_mode = TextureRect.STRETCH_SCALE
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	root.add_child(_fade)
	# the top bar
	_bar = PanelContainer.new()
	_bar.add_theme_stylebox_override("panel", _style(UiStyle.FILL, 14))
	_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_bar.position = Vector2(-450, 18)
	_bar.custom_minimum_size = Vector2(900, 0)
	root.add_child(_bar)
	var col := VBoxContainer.new()
	_bar.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	_game = _label("", 26, UiStyle.TITLE, true)
	_scene = _label("", 34, UiStyle.TEXT, true)
	_clock = _label("0:00", 34, UiStyle.TEXT, true)
	_count = _label("", 24, UiStyle.TEXT, false)
	for l in [_game, _scene, _clock, _count]:
		row.add_child(l)
	_status = _label("", 24, UiStyle.GO, false)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_status)
	# the feed, top right
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-620, 150)
	_feed.custom_minimum_size = Vector2(600, 0)
	root.add_child(_feed)
	# the shot's name, bottom left
	_shot = _label("", 22, UiStyle.TEXT, false)
	_shot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_shot.position = Vector2(24, -48)
	root.add_child(_shot)
	# the followed student's card, bottom left, above the shot's name
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", _style(UiStyle.FILL, 12))
	_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_card.position = Vector2(24, -170)
	_card.custom_minimum_size = Vector2(380, 0)
	root.add_child(_card)
	var cv := VBoxContainer.new()
	_card.add_child(cv)
	_card_name = _label("", 34, UiStyle.TITLE, true)
	_card_line = _label("", 22, UiStyle.TEXT, false)
	cv.add_child(_card_name)
	cv.add_child(_card_line)
	# the mini-map, bottom right
	_map = SpectatorMap.new()
	_map.view = view
	_map.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	root.add_child(_map)
	_fit_map()
	PlayArea.listeners.append(_fit_map)
	# the reel's title cards and notes, in the middle
	_title_card = PanelContainer.new()
	_title_card.add_theme_stylebox_override("panel", _style(Color(UiStyle.FILL, 0.94), 18))
	_title_card.set_anchors_preset(Control.PRESET_CENTER)
	_title_card.position = Vector2(-420, -110)
	_title_card.custom_minimum_size = Vector2(840, 220)
	_title_card.visible = false
	root.add_child(_title_card)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	_title_card.add_child(tv)
	_title = _label("", 60, UiStyle.TITLE, true)
	_sub = _label("", 28, UiStyle.TEXT, false)
	for l in [_title, _sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tv.add_child(l)
	_note = _label("", 22, UiStyle.WAIT, false)
	_note.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_note.position = Vector2(-500, -90)
	_note.custom_minimum_size = Vector2(1000, 0)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_note)
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	_game.text = str(g.get("title", "")) if g is Dictionary else ""

func _style(fill: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = UiStyle.EDGE
	s.set_border_width_all(2)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s

func _label(text: String, size: int, colour: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 4)
	if bold:
		var f := load(UiStyle.FONT) as Font
		if f:
			l.add_theme_font_override("font", f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## The last picture fades out over the new shot.
func dissolve(seconds: float) -> void:
	if DisplayServer.get_name() == "headless":   # tests: no picture to fade from
		return
	var tex := get_viewport().get_texture() if is_inside_tree() else null
	var img := tex.get_image() if tex else null
	if img == null or img.is_empty():
		return
	_fade.texture = ImageTexture.create_from_image(img)
	_fade.visible = true
	_fade.modulate.a = 1.0
	_fade_t = seconds
	_fade_len = seconds

## Something happened (SpectatorEvents): a line in the feed when it has words.
func on_event(e: Dictionary) -> void:
	var text := SpectatorEvents.words(e, Net.names)
	if text == "":
		return
	var l := _label(text, 26, UiStyle.TEXT if int(e.get("a", 0)) == 0 else UiStyle.TITLE, float(e.get("score", 0.0)) >= 6.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(l)
	_feed_t.append(FEED_S)
	while _feed.get_child_count() > FEED_MAX:
		_feed.get_child(0).free()
		_feed_t.pop_front()

func set_shot_name(text: String) -> void:
	_shot.text = text
	_shot_t = SHOT_S

## A short note in the middle of the screen (the reel maker's progress).
func note(text: String, seconds := 5.0) -> void:
	_note.text = text
	_note_t = seconds

## The reel's opening or closing card ("" hides it).
func show_card(title: String, sub := "") -> void:
	_title_card.visible = title != ""
	_title.text = title
	_sub.text = sub

func _process(delta: float) -> void:
	if view == null:
		return
	var st := view.state
	var sc := str(st.get("scene", ""))
	_scene.text = str(view.titles.get(sc, sc.capitalize()))
	var t := int(view.scene_time())
	_clock.text = "%d:%02d" % [t / 60, t % 60] + ("  paused" if bool(st.get("paused", false)) else "")
	var n := view.track.seats().size()
	_count.text = "%d %s" % [n, "student" if n == 1 else "students"]
	_status.text = str(SpectatorView.status_for.call(st)) if SpectatorView.status_for.is_valid() and not st.is_empty() else ""
	_status.visible = _status.text != ""
	var covered := _title_card.visible
	_bar.visible = not covered
	_feed.visible = not clean and not covered and not view.players_mode
	_shot_t -= delta
	_shot.visible = not clean and not reel_mode and _shot_t > 0.0
	var on := view.on_student() and not clean and not covered
	_card.visible = on
	_map.visible = on and not view.players_mode
	if on:
		_card_name.text = SpectatorEvents.name_of(Net.names, view.follow)
		var held := view.held_by(view.follow)
		var lines := []
		var place := str(SpectatorView.place_for.call(view.follow)) if SpectatorView.place_for.is_valid() else ""
		if place != "":
			lines.append(place)
		if held != "":
			lines.append("Holding: " + StudentAnalytics.object_code(held).replace("_", " "))
		elif place == "" and view.shot == SpectatorView.Shot.EYES:
			lines.append("Through %s's eyes" % _card_name.text)
		_card_line.text = "\n".join(lines)
		_map.queue_redraw()
	for i in range(_feed_t.size() - 1, -1, -1):
		_feed_t[i] -= delta
		if _feed_t[i] <= 0.0:
			_feed.get_child(i).free()
			_feed_t.remove_at(i)
	if _fade_t > 0.0:
		_fade_t -= delta
		_fade.modulate.a = clampf(_fade_t / _fade_len, 0.0, 1.0)
		if _fade_t <= 0.0:
			_fade.visible = false
	_note_t -= delta
	_note.visible = _note_t > 0.0

## The mini-map has the shape of the floor the class plays on, turned as the overhead shot is.
func _fit_map(_id := "") -> void:
	var s := SpectatorView.gym_size()
	var px := Vector2(MAP_W, MAP_W * s.x / s.y) * minf(1.0, 200.0 / (MAP_W * s.x / s.y))
	_map.custom_minimum_size = px
	_map.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_map.offset_left = -px.x - 24
	_map.offset_top = -px.y - 24
	_map.offset_right = -24
	_map.offset_bottom = -24

func _exit_tree() -> void:
	PlayArea.listeners.erase(_fit_map)
