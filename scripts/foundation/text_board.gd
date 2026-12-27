class_name TextBoard
extends Label3D
## Every word a student reads in the world, in this experience's text style: a face in a frame made of the world's
## own material, Ink words in the experience's fonts, and one accent colour used only as marks (a short bar, a rule
## under a title, a dot) and, as accent ink, for eyebrows and values. The look comes from TextStyle
## (config/text_style.cfg) and the rules from the experience's own text guidelines, docs/text-guidelines.md. No
## scene sets its own colours, outlines or fonts: it calls one of these makers and passes the words.
##
## One maker per kind of text (the numbers are the kinds in docs/text-guidelines.md), so every scene looks the same:
##   TextBoard.prompt(title, body, dist)                1  heads-up prompt, drawn over the world (Notice, AlignPrompt)
##   (the watch, 2, is UiStyle.wrist on a TextBoard.plate)
##   TextBoard.tag(text, dist)                          3  a name or a short label on a pill (classmates: NameTags)
##   TextBoard.speech(who, text, dist)                  4  speech over a speaker, tail pointing down at them
##   TextBoard.caption(who, text, dist, width)          4  a subtitle: the speaker in the eyebrow, the line below
##   TextBoard.how_to(title, body, dist)                5  what to do at an activity, hints, readouts
##   TextBoard.board(title, body, eyebrow, dist)        6  station board on a wall or post (fixed)
##   TextBoard.place_sign(text, dist)                   7  buildings, zones, scene titles, flags (capitals)
##   TextBoard.signpost(place, dist, lead)              7  a signpost arm: "NEXT" over the place's name
##   TextBoard.floor_paint(text, eyebrow, dist, dark)   8  painted on the ground, no board, read from +Z
##   TextBoard.scoreboard(title, cols, foot, ..)        9  a board with a slot per number; set_value(i, "12")
##   TextBoard.counter(text, dist)                      10 a small live count ("Honey jars: 3")
##
## A TextBoard is a Label3D with no words of its own, so it can turn to the reader: call `turn_to_reader()` (or set
## billboard = BILLBOARD_FIXED_Y yourself) for words that float; leave boards on walls and posts fixed. Its origin is
## the middle of the board (the tip of the tail for speech, so it can sit right on a head; the middle of the painted
## box for the floor). Change words later with set_title(), set_body(), set_eyebrow(), set_value(): the board
## refits. `fade(a)` fades it (keep fades at least TextStyle.FADE_IN).
##
## Sizes come from the angle a capital letter fills where the words are read (`dist`, metres): TextStyle's
## SIGN_DEG for place signs and the floor, TITLE_DEG for titles, BODY_DEG for body lines and EYEBROW_DEG for
## eyebrows. Pass the distance students stand to read it, not where they first see it. Cost: one quad (no texture)
## plus one draw per line, unshaded, no shadows.
##

const FS := 64                           # font size of every label (pixel_size does the sizing)
const SHADER := "res://shaders/text_board.gdshader"
const SHADER_TOP := "res://shaders/text_board_top.gdshader"

static var _fonts := {}
## false: boards made from now on are always there (a tool, or a check that measures every board)
static var reveal_by_distance := true

# --- what this board shows (kept so it can refit when the words change) ---
var kind := ""
var dist := 2.0
var title_text := ""
var body_text := ""
var eyebrow_text := ""
var cols: Array = []                     # scoreboard: [[name, value], ...]
var on_top := false
var caption_chars := 45                  # caption: longest line, in characters
var flat := false                        # painted on the floor
var paint := TextStyle.PAINT_ON_DARK
var done := false
var alpha := 1.0

var face: MeshInstance3D
var _pivot: Node3D
var _labels: Array[Label3D] = []
var _slots: Array[MeshInstance3D] = []

# ---------------------------------------------------------------- makers

static func board(title: String, body := "", eyebrow := "", read_at := 2.0) -> TextBoard:
	return _make("board", title, body, eyebrow, read_at)

static func scoreboard(title: String, columns: Array, foot := "", eyebrow := "", read_at := 6.0) -> TextBoard:
	var b := TextBoard.new()
	b.cols = columns.duplicate(true)
	return _setup(b, "scoreboard", title, foot, eyebrow, read_at)

static func how_to(title: String, body := "", read_at := 2.0) -> TextBoard:
	return _make("how_to", title, body, "", read_at)

static func speech(who: String, text: String, read_at := 6.0) -> TextBoard:
	var b := _make("speech", "", text, who, read_at)
	b.turn_to_reader()
	return b

## A subtitle (Subtitles): who is speaking in the eyebrow, in accent ink, and the line below, on a board with no
## accent bar and no tail, drawn over the world so nothing hides it. `chars` is the longest line, in characters.
static func caption(who: String, text: String, read_at := 1.1, chars := 0) -> TextBoard:
	var b := TextBoard.new()
	b.on_top = true
	b.caption_chars = chars if chars > 0 else TextStyle.BOARD_CHARS
	return _setup(b, "caption", "", text, who, read_at)

static func place_sign(text: String, read_at := 4.0) -> TextBoard:
	return _make("sign", text, "", "", read_at)

static func signpost(place: String, read_at := 3.0, lead := "NEXT") -> TextBoard:
	return _make("signpost", place + "  →", "", lead, read_at)

static func floor_paint(text: String, eyebrow := "", read_at := 3.0, dark_ground := true) -> TextBoard:
	var b := TextBoard.new()
	b.flat = true
	b.paint = TextStyle.PAINT_ON_DARK if dark_ground else TextStyle.PAINT_ON_LIGHT
	return _setup(b, "floor", text, "", eyebrow, read_at)

static func counter(text: String, read_at := 1.5) -> TextBoard:
	return _make("counter", text, "", "", read_at)

static func tag(text: String, read_at := 3.0) -> TextBoard:
	return _make("tag", text, "", "", read_at)

static func prompt(title: String, body := "", read_at := 1.5) -> TextBoard:
	var b := TextBoard.new()
	b.on_top = true
	return _setup(b, "prompt", title, body, "", read_at)

static func _make(k: String, title: String, body: String, eyebrow: String, read_at: float) -> TextBoard:
	return _setup(TextBoard.new(), k, title, body, eyebrow, read_at)

static func _setup(b: TextBoard, k: String, title: String, body: String, eyebrow: String, read_at: float) -> TextBoard:
	b.kind = k
	b.title_text = title
	b.body_text = body
	b.eyebrow_text = eyebrow
	b.dist = maxf(read_at, 0.3)
	b.text = ""
	b._build()
	# every board in the world forms as a student walks up to it; prompts
	# and speech show when they are needed instead
	if reveal_by_distance and BoardReveal.SHOW_AT.has(k):
		b.add_child(BoardReveal.new())   # the way config/look.cfg says ("words"), Sprout at first
	return b

## Always there, whatever the distance (a board the game shows at a moment, a marker the class must see from afar,
## or a menu).
func no_reveal() -> TextBoard:
	for c in get_children():
		if c is BoardReveal:
			remove_child(c)
			(c as BoardReveal).restore()
			c.queue_free()
	return self

## The parts a BoardReveal moves while the board forms: [pivot, face, labels, slots].
func form_parts() -> Array:
	return [_pivot, face, _labels, _slots]

## A plain plate in the text board look (cream face, thin frame), for readouts that lay out their own words, such
## as the watch (WristLabel). Resize it with UiStyle.set_panel_size().
static func plate(size: Vector2, frame_w := 0.003) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	quad.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = load(SHADER)
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("frame", frame_w)
	mat.set_shader_parameter("bar", 0.0)
	mat.set_shader_parameter("face_col", TextStyle.FACE)
	mat.set_shader_parameter("frame_col", TextStyle.FRAME)
	mat.set_shader_parameter("accent_col", TextStyle.ACCENT)
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return quad

# ---------------------------------------------------------------- changing it later

## A place sign wraps after about this many characters. Lower it for a sign with little room beside it.
var sign_chars := 60:
	set(v):
		sign_chars = v
		if is_inside_tree() or face != null:
			_build()

func turn_to_reader(tip := false) -> TextBoard:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED if tip else BaseMaterial3D.BILLBOARD_FIXED_Y
	set_process(true)
	return self

## A Label3D's own billboard turns only its own (empty) text, not the face and words under _pivot, so words that
## float are turned here, every frame, to face this headset's eyes as the student walks round them. Only this headset's view changes; nothing is shared.
func _ready() -> void:
	set_process(billboard != BaseMaterial3D.BILLBOARD_DISABLED)

func _process(_delta: float) -> void:
	if billboard == BaseMaterial3D.BILLBOARD_DISABLED or _pivot == null or flat:
		set_process(false)
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var d := to_local(cam.global_position)
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_pivot.rotation.y = atan2(d.x, d.z)
	if billboard == BaseMaterial3D.BILLBOARD_ENABLED:
		_pivot.rotation.x = -atan2(d.y, Vector2(d.x, d.z).length())

func set_title(t: String) -> void:
	if t != title_text:
		title_text = t
		_build()

func set_body(t: String) -> void:
	if t != body_text:
		body_text = t
		_build()

func set_eyebrow(t: String) -> void:
	if t != eyebrow_text:
		eyebrow_text = t
		_build()

func set_value(i: int, v: String) -> void:
	if i >= 0 and i < cols.size() and str(cols[i][1]) != v:
		cols[i][1] = v
		_build()

func set_done(on: bool) -> void:
	if on != done:
		done = on
		_colour()

func fade(a: float) -> void:
	alpha = clampf(a, 0.0, 1.0)
	if face:
		(face.material_override as ShaderMaterial).set_shader_parameter("fade", alpha)
	for s in _slots:
		(s.material_override as ShaderMaterial).set_shader_parameter("fade", alpha)
	for l in _labels:
		l.modulate.a = alpha
	visible = alpha > 0.001

## The board's size in metres (width, height), without a speech tail.
func board_size() -> Vector2:
	if face == null:
		return Vector2.ZERO
	var v: Vector2 = (face.material_override as ShaderMaterial).get_shader_parameter("size")
	return v

# ---------------------------------------------------------------- building

static func font(bold: bool, spacing_em := 0.0) -> Font:
	var key := "%s%.2f" % [bold, spacing_em]
	if _fonts.has(key):
		return _fonts[key]
	var path := TextStyle.BOLD if bold else TextStyle.MEDIUM
	var base: Font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	var f: Font = base
	if spacing_em != 0.0:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = roundi(spacing_em * FS)
		f = fv
	_fonts[key] = f
	return f

static func px(deg: float, at: float) -> float:
	return UiStyle.pixel_size_for(FS, at, deg)

## One line style: [text, bold, deg, colour, spacing_em, max_chars]
func _parts() -> Array:
	var out: Array = []
	var cap_title := eyebrow_text.to_upper()
	match kind:
		"board", "scoreboard":
			if eyebrow_text != "":
				out.append([cap_title, true, TextStyle.EYEBROW_DEG, TextStyle.ACCENT_INK, TextStyle.EYEBROW_SPACING, 60])
			out.append([title_text, true, TextStyle.TITLE_DEG, TextStyle.INK, 0.0, 40])
			if body_text != "" and kind == "board":
				out.append([body_text, false, TextStyle.BODY_DEG, TextStyle.INK, 0.0, TextStyle.BOARD_CHARS])
		"how_to", "prompt":
			out.append([title_text, true, TextStyle.TITLE_DEG, TextStyle.INK, 0.0, TextStyle.FLOATING_CHARS + 8])
			if body_text != "":
				out.append([body_text, false, TextStyle.BODY_DEG, TextStyle.MUTED if kind == "how_to" else TextStyle.INK, 0.0, TextStyle.FLOATING_CHARS + (6 if kind == "how_to" else 14)])
		"speech", "caption":
			if eyebrow_text != "":
				out.append([cap_title, true, TextStyle.EYEBROW_DEG, TextStyle.ACCENT_INK, TextStyle.EYEBROW_SPACING, 60])
			out.append([body_text, false, TextStyle.BODY_DEG, TextStyle.INK, 0.0, TextStyle.FLOATING_CHARS if kind == "speech" else caption_chars])
		"sign":
			out.append([short_lines(title_text).to_upper(), true, TextStyle.SIGN_DEG, TextStyle.INK, TextStyle.SIGN_SPACING, sign_chars])
		"signpost":
			out.append([cap_title, true, TextStyle.EYEBROW_DEG, TextStyle.ACCENT_INK, TextStyle.EYEBROW_SPACING, 60])
			out.append([title_text, true, TextStyle.TITLE_DEG, TextStyle.INK, 0.0, 60])
		"floor":
			if eyebrow_text != "":
				out.append([cap_title, true, TextStyle.EYEBROW_DEG * 1.4, paint, TextStyle.EYEBROW_SPACING, 60])
			out.append([title_text, true, TextStyle.SIGN_DEG, paint, 0.0, 30])
		"counter":
			out.append([title_text, true, TextStyle.TITLE_DEG, TextStyle.INK, 0.0, 60])
		"tag":
			out.append([short_lines(title_text), true, TextStyle.TITLE_DEG, TextStyle.INK, 0.0, 60])
	return out

## Floating labels and signs keep their lines short ("when the line has 4-6 or more words it
## should go to 2 or more lines"). Up to three words stay on one line; more are split into lines of about three
## words each, balanced by length, breaking after a colon, comma or question mark where one is near, and never
## leaving a small word such as "a" or "the" at the end of a line.
const WORDS_PER_LINE := 3
const _ARTICLES := ["a", "an", "the"]
const _SMALL := ["of", "to", "in", "on", "at", "for", "and", "or", "by", "from", "with", "into", "if", "over", "between"]

static func short_lines(text: String, most := WORDS_PER_LINE) -> String:
	if "\n" in text:
		return text   # broken by hand already
	var words := text.split(" ", false)
	var n := words.size()
	if n <= most:
		return text
	var pick := []
	var pick_cost := INF
	for k in range(ceili(float(n) / (most + 1)), ceili(float(n) / most) + 1):
		var r := _split(words, maxi(k, 2), most)
		if not r.is_empty() and float(r[0]) < pick_cost:
			pick_cost = r[0]
			pick = r[1]
	return text if pick.is_empty() else "\n".join(pick)

## The best way to put `words` on `k` lines: [cost, lines], or [] if it can't be done.
static func _split(words: PackedStringArray, k: int, most: int) -> Array:
	var n := words.size()
	var total := 0
	for wd in words:
		total += wd.length()
	var aim := float(total + n - k) / k
	# best[i][j]: the lowest cost of putting the first i words on j lines; from[i][j]: where that last line began
	var best := []
	var from := []
	for i in n + 1:
		best.append([])
		from.append([])
		for j in k + 1:
			best[i].append(INF)
			from[i].append(-1)
	best[0][0] = 0.0
	for j in range(1, k + 1):
		for i in range(1, n + 1):
			for a in range(maxi(0, i - (most + 1)), i):
				if best[a][j - 1] == INF:
					continue
				var ln := i - a - 1
				for q in range(a, i):
					ln += words[q].length()
				var c: float = best[a][j - 1] + pow(ln - aim, 2.0)
				if i - a == 1:
					c += 50.0   # a word alone on a line looks lost
				if i - a > most:
					c += 25.0   # four words on a line only when it reads much better
				if i < n:
					var last := words[i - 1]
					if last.ends_with(":") or last.ends_with(",") or last.ends_with("?"):
						c -= 70.0
					if last.to_lower() in _ARTICLES:
						c += 100.0
					elif last.to_lower() in _SMALL:
						c += 45.0
				if c < best[i][j]:
					best[i][j] = c
					from[i][j] = a
	if best[n][k] == INF:
		return []
	var lines: Array[String] = []
	var i := n
	for j in range(k, 0, -1):
		var a: int = from[i][j]
		lines.push_front(" ".join(words.slice(a, i)))
		i = a
	return [best[n][k] + 15.0 * k, lines]

func _clear() -> void:
	for l in _labels:
		l.queue_free()
	for s in _slots:
		s.queue_free()
	_labels.clear()
	_slots.clear()

func _label(t: String, bold: bool, ps: float, col: Color, spacing: float, width_px: float) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font = font(bold, spacing)
	l.font_size = FS
	l.pixel_size = ps
	l.modulate = Color(col.r, col.g, col.b, alpha)
	l.outline_size = 0
	l.shaded = false
	l.double_sided = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.width = width_px
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if kind in ["sign", "tag", "counter"] else HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.no_depth_test = on_top
	l.render_priority = 63 if on_top else 2
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return l

func _build() -> void:
	_clear()
	if _pivot == null:
		_pivot = Node3D.new()
		add_child(_pivot)
		if flat:
			_pivot.rotation.x = -PI * 0.5   # lying on the ground, read from the +Z side
	var parts := _parts()
	var title_ps := px(TextStyle.TITLE_DEG, dist)
	var pad := FS * 0.73 * title_ps * (0.75 if kind in ["counter", "tag", "signpost"] else 1.0)   # one title capital
	if kind == "sign":
		pad = FS * 0.73 * px(TextStyle.SIGN_DEG, dist) * 0.7
	var gap := pad * 0.35
	# measure
	var sizes: Array[Vector2] = []
	var widest := 0.0
	for p in parts:
		var ps := px(p[2], dist)
		var f := font(p[1], p[4])
		var max_px: float = float(p[5]) * FS * 0.52
		var s := f.get_multiline_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, max_px, FS) if p[0] != "" else Vector2.ZERO
		s.x = minf(s.x, max_px) + 2.0
		sizes.append(s * ps)
		widest = maxf(widest, s.x * ps)
	var slot_w := 0.0
	var slot_h := 0.0
	var vps := px(TextStyle.TITLE_DEG, dist)
	var nps := px(TextStyle.EYEBROW_DEG, dist)
	if kind == "scoreboard" and not cols.is_empty():
		for c in cols:
			slot_w = maxf(slot_w, font(true).get_string_size(str(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x * nps)
			slot_w = maxf(slot_w, font(true).get_string_size(str(c[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x * vps)
		slot_w += pad * 1.2
		slot_h = FS * 1.25 * (nps + vps) + pad * 0.6
		widest = maxf(widest, cols.size() * slot_w + (cols.size() - 1) * gap)
	var inner_h := 0.0
	for i in sizes.size():
		inner_h += sizes[i].y + (gap if i > 0 else 0.0)
	var has_rule := kind in ["board", "scoreboard"]
	var rule_gap := pad * 0.5 if has_rule else 0.0
	if slot_h > 0.0:
		inner_h += gap + slot_h
	if has_rule:
		inner_h += rule_gap
	var foot_s := Vector2.ZERO
	if kind == "scoreboard" and body_text != "":
		var fps := px(TextStyle.BODY_DEG, dist)
		foot_s = font(false).get_multiline_string_size(body_text, HORIZONTAL_ALIGNMENT_LEFT, TextStyle.BOARD_CHARS * FS * 0.52, FS) * fps
		inner_h += gap + foot_s.y
		widest = maxf(widest, foot_s.x)
	var w := widest + pad * 2.0
	var h := inner_h + pad * 2.0
	var one_h := 0.0   # a one-line pill's height: sets the round ends and the side room when a tag has more lines
	if kind in ["tag", "counter"]:
		h = sizes[0].y + pad * 1.1
		one_h = font(parts[0][1], parts[0][4]).get_height(FS) * px(parts[0][2], dist) + pad * 1.1
		one_h = minf(one_h, h)
		w = widest + one_h * (1.4 if kind == "counter" else 0.9)
	var frame_w := clampf(minf(w, h) * 0.06, 0.004, 0.08)
	if kind in ["tag", "counter"]:
		frame_w = clampf(h * 0.08, 0.003, 0.03)
	if kind == "floor":
		frame_w = clampf(sizes[sizes.size() - 1].y * 0.07, 0.01, 0.06)
	var tail := pad * 1.1 if kind == "speech" else 0.0
	# the face
	var shader: Shader = load(SHADER_TOP if on_top else SHADER)
	if face == null:
		face = MeshInstance3D.new()
		face.mesh = QuadMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = 62 if on_top else 0
		face.material_override = mat
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pivot.add_child(face)
	var qm := face.mesh as QuadMesh
	qm.size = Vector2(w, h + tail)
	var y0 := 0.0   # the box's middle, in the pivot
	if kind == "tag" and h > one_h + 0.0001:
		y0 = (h - one_h) * 0.5         # a tag of more lines grows upward: its bottom stays where one line's would be
	if kind == "speech":
		y0 = tail + h * 0.5            # the origin is the tail's tip: set it just over the speaker's head
	face.position = Vector3(0, y0 - tail * 0.5, 0)
	var m := face.material_override as ShaderMaterial
	m.set_shader_parameter("size", Vector2(w, h))
	m.set_shader_parameter("frame", frame_w)
	m.set_shader_parameter("tail", tail)
	m.set_shader_parameter("tail_x", 0.0)
	m.set_shader_parameter("bar", 1.0 if kind in ["board", "scoreboard", "how_to", "prompt"] else 0.0)
	m.set_shader_parameter("ring", 1.0 if kind == "floor" else 0.0)
	m.set_shader_parameter("pill", 1.0 if kind in ["tag", "counter"] else 0.0)
	m.set_shader_parameter("pill_r", one_h * 0.5)
	m.set_shader_parameter("dot_r", h * 0.16 if kind == "counter" else 0.0)
	m.set_shader_parameter("dot_at", Vector2(h * 0.62, h * 0.5))
	m.set_shader_parameter("fade", alpha)
	_colour()
	# the words, top to bottom
	var top := y0 + h * 0.5 - pad
	var left := -w * 0.5 + pad
	var z := 0.0 if on_top else 0.002
	for i in parts.size():
		var p: Array = parts[i]
		if i > 0:
			top -= gap
		var s: Vector2 = sizes[i]
		if p[0] != "":
			var ps := px(p[2], dist)
			var l := _label(p[0], p[1], ps, p[3], p[4], s.x / ps)
			var cx := left   # Label3D puts a left-aligned block's left edge at its origin
			if kind in ["sign", "tag"]:
				cx = 0.0
			elif kind == "counter":
				cx = (h * 0.45 + (w - h * 0.45) * 0.5) - w * 0.5 + h * 0.1
			var cy := top - s.y * 0.5
			if kind in ["tag", "counter"]:
				cy = y0   # a pill holds one line: its middle is the pill's middle
			if kind in ["sign", "tag", "counter"]:
				# A line box has more room above the capitals than below, so centring the box sets the words low.
				# Lift one-line pills and signs so the capitals sit in the middle.
				var f := font(p[1], p[4])
				cy += (f.get_ascent(FS) - f.get_descent(FS) - FS * 0.73) * 0.5 * ps
			l.position = Vector3(cx, cy, z)
			_pivot.add_child(l)
			_labels.append(l)
		top -= s.y
		if has_rule and i == parts.size() - 1 - (1 if kind == "board" and body_text != "" else 0):
			# the thin accent rule under the title
			m.set_shader_parameter("rule", Vector4(pad, (y0 + h * 0.5) - top + rule_gap * 0.35, minf(s.x, pad * 3.0), maxf(frame_w * 0.3, 0.002)))
			top -= rule_gap
	if not has_rule:
		m.set_shader_parameter("rule", Vector4.ZERO)
	if kind == "floor":
		m.set_shader_parameter("rule", Vector4(pad, h - pad * 0.75, pad * 2.5, frame_w * 0.8))
	if slot_h > 0.0:
		top -= gap
		var x := left
		for c in cols:
			var slot := MeshInstance3D.new()
			var sq := QuadMesh.new()
			sq.size = Vector2(slot_w, slot_h)
			slot.mesh = sq
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.render_priority = 62 if on_top else 1
			sm.set_shader_parameter("size", sq.size)
			sm.set_shader_parameter("frame", maxf(frame_w * 0.15, 0.0015))
			sm.set_shader_parameter("frame_col", TextStyle.SLOT)
			sm.set_shader_parameter("ring", 1.0)
			sm.set_shader_parameter("bar", 0.0)
			sm.set_shader_parameter("fade", alpha)
			slot.material_override = sm
			slot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			slot.position = Vector3(x + slot_w * 0.5, top - slot_h * 0.5, 0.001)
			_pivot.add_child(slot)
			_slots.append(slot)
			var nl := _label(str(c[0]), true, nps, TextStyle.INK, 0.0, 4000)
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			nl.width = slot_w / nps
			nl.position = Vector3(x + pad * 0.3, top - pad * 0.3 - FS * 0.6 * nps, z)
			_pivot.add_child(nl)
			_labels.append(nl)
			var vl := _label(str(c[1]), true, vps, TextStyle.ACCENT_INK, 0.0, 4000)
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			vl.width = slot_w / vps
			vl.position = Vector3(x + pad * 0.3, top - slot_h + pad * 0.3 + FS * 0.62 * vps, z)
			_pivot.add_child(vl)
			_labels.append(vl)
			x += slot_w + gap
		top -= slot_h
	if foot_s != Vector2.ZERO:
		top -= gap
		var fps := px(TextStyle.BODY_DEG, dist)
		var fl := _label(body_text, false, fps, TextStyle.INK, 0.0, foot_s.x / fps + 4.0)   # a little room, or the last word wraps
		fl.position = Vector3(left, top - foot_s.y * 0.5, z)
		_pivot.add_child(fl)
		_labels.append(fl)
	for c in get_children():
		if c is BoardReveal:
			(c as BoardReveal).refresh()

func _colour() -> void:
	if face == null:
		return
	var m := face.material_override as ShaderMaterial
	m.set_shader_parameter("face_col", TextStyle.FACE)
	m.set_shader_parameter("frame_col", paint if kind == "floor" else TextStyle.FRAME)
	m.set_shader_parameter("accent_col", TextStyle.DONE if done else TextStyle.ACCENT)
