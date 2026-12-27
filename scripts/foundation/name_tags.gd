class_name NameTags
extends Node3D
## Names over students' heads, so everyone can see who is around them: a first name (with a
## last initial when two share one) on a small pill in the experience's text style (TextStyle: face, frame-coloured rim) and a bar in the
## student's seat colour. Classmates draws them for every player who has a name, for the whole game.
##
## Readable in VR: each tag turns to face the viewer, and grows with distance (up to MAX_GROW)
## so a name across the gym is about as legible as one nearby. It fades out when someone is
## close enough to talk face to face, and beyond FAR_M.
##
## Cheap for a whole class: one MultiMesh draws every plate with its name, so all the tags cost one draw call (they
## were one per name, about 40 of a full class's 130). Each name is drawn once into a shared texture (the atlas,
## ATLAS_W x ATLAS_H, SLOT_W x SLOT_H a name) when it first appears, from the font's own glyph images on the CPU
## (TextServer), so nothing waits on the GPU; a name's slot is given back when no tag shows it. Only the MAX_TAGS
## nearest are shown.

static var FONT_PATH: String = TextStyle.BOLD   # the text style's Bold, else Godot's own
const FONT_SIZE := 64
const PX := 0.00085            # metres per font pixel at scale 1: capitals about 4 cm tall
const PAD := Vector2(0.032, 0.012)
static var TEXT: Color = TextStyle.INK   # Ink on the face (docs/text-guidelines.md, kind 3)
const ABOVE := 0.25            # metres above the eyes, clear of a hat or helmet
const NEAR_M := 0.8            # fully faded in from here...
const HIDE_M := 0.55           # ...and gone this close
const FAR_M := 18.0            # fade out over the last two metres to here
const GROW_FROM := 2.2         # beyond this, a tag grows with distance, so its capitals stay about 1 degree...
const MAX_GROW := 3.8          # ...out to about 8.5 m, half the gym, before crowds of tags pile up (UI round: was 2.5 and 2.6, 0.57 deg at 10 m)
const MAX_TAGS := 40
## The names' texture: slots of SLOT_W x SLOT_H pixels, the names drawn at ATLAS_FONT px (shown at FONT_SIZE's size).
const ATLAS_W := 2048
const ATLAS_H := 1024
const SLOT_W := 512
const SLOT_H := 64
const ATLAS_FONT := 44
const SLOTS := (ATLAS_W / SLOT_W) * (ATLAS_H / SLOT_H)
## A tag stays where it was put for up to this many frames without being put again (a caller can then renew far
## people's tags every second or third frame only); after that it goes.
const KEEP_FRAMES := 3

var _font: Font
var _tags := {}                # key -> {text, width, slot, px, pos, color, seen}
var _plates: MultiMeshInstance3D
var _sort_t := 0.0
var _shown: Array = []         # keys, nearest first
var _atlas: Image              # RGBA8, white text on black (its luminance is the coverage)
var _tex: ImageTexture
var _dirty := false
var _slot_of := {}             # name text -> slot
var _slot_px := {}             # name text -> its width in the atlas (px)
var _free: Array[int] = []

func _ready() -> void:
	_font = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else ThemeDB.fallback_font
	for s in range(SLOTS - 1, -1, -1):
		_free.append(s)
	_atlas = Image.create(ATLAS_W, ATLAS_H, false, Image.FORMAT_RGBA8)
	_atlas.fill(Color.BLACK)
	_tex = ImageTexture.create_from_image(_upload())
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = MAX_TAGS
	mm.visible_instance_count = 0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/name_plate.gdshader")
	mat.set_shader_parameter("names", _tex)
	mat.set_shader_parameter("text_colour", TEXT)
	mat.set_shader_parameter("fill", TextStyle.FACE)
	mat.set_shader_parameter("edge", TextStyle.FRAME)
	mat.set_shader_parameter("atlas", Vector4(ATLAS_W, ATLAS_H, SLOT_W, SLOT_H))
	# metres per atlas pixel at scale 1, and the text line's height in metres
	mat.set_shader_parameter("m_per_px", PX * FONT_SIZE / ATLAS_FONT)
	mat.set_shader_parameter("pad", PAD)
	quad.material = mat
	_plates = MultiMeshInstance3D.new()
	_plates.multimesh = mm
	_plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plates.extra_cull_margin = 40.0   # one AABB for all the plates: don't let it cull them
	add_child(_plates)

## Where a person's tag goes this frame: the top of their head, their name and seat colour.
## Call it for each named person, then end_frame().
func put(key: Variant, name_text: String, head: Vector3, color: Color) -> void:
	var t: Dictionary = _tags.get(key, {})
	if t.is_empty():
		t = {"text": "", "width": 0.0, "slot": -1, "px": 0.0}
		_tags[key] = t
	if t.text != name_text:
		_release(str(t.text), key)
		t.text = name_text
		t.width = _font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x * PX
		t.slot = _claim(name_text)
		t.px = float(_slot_px.get(name_text, 0.0))
	t.pos = head + Vector3(0, ABOVE, 0)
	t.color = color
	t.seen = KEEP_FRAMES

## Places what put() was given this frame, facing the camera, and hides everyone else.
func end_frame(delta: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for key in _tags.keys():
		var t: Dictionary = _tags[key]
		if int(t.get("seen", 0)) <= 0:
			_tags.erase(key)
			_release(str(t.text), key)
		else:
			t.seen = int(t.seen) - 1
	if _dirty:
		_dirty = false
		_tex.update(_upload())
	if cam == null:
		_plates.multimesh.visible_instance_count = 0
		return
	var eye := cam.global_position
	_sort_t -= delta
	if _sort_t <= 0.0 or _shown.size() != mini(_tags.size(), MAX_TAGS):
		_sort_t = 0.25
		_shown = _tags.keys()
		_shown.sort_custom(func(a, b): return eye.distance_squared_to(_tags[a].pos) < eye.distance_squared_to(_tags[b].pos))
		_shown = _shown.slice(0, MAX_TAGS)
	var mm := _plates.multimesh
	var n := 0
	for key in _shown:
		if not _tags.has(key):
			continue
		var t: Dictionary = _tags[key]
		var to: Vector3 = t.pos - eye
		var d := to.length()
		var fade := smoothstep(HIDE_M, NEAR_M, d) * (1.0 - smoothstep(FAR_M - 2.0, FAR_M, d))
		if fade <= 0.01 or t.text == "":
			continue
		var grow := clampf(d / GROW_FROM, 1.0, MAX_GROW)
		# upright, turned to face the viewer (+Z toward them)
		var flat := Vector3(to.x, 0, to.z)
		var basis := Basis.looking_at(flat if flat.length() > 0.01 else Vector3.FORWARD, Vector3.UP)
		basis = basis.scaled(Vector3.ONE * grow)
		var w: float = t.width + PAD.x * 2.0
		var h: float = FONT_SIZE * PX * 0.95 + PAD.y * 2.0
		# a grown tag rises by its extra half-height, so its lower edge stays clear of the head and hat
		var lift := Vector3(0, h * 0.5 * (grow - 1.0), 0)
		mm.set_instance_transform(n, Transform3D(basis, t.pos + lift + basis.y * (-0.003 * grow)))
		mm.set_instance_color(n, t.color)
		# the plate's size, the fade, and which slot holds the name with its width there (slot + px / 1024)
		mm.set_instance_custom_data(n, Color(w, h, fade, float(t.slot) + float(t.px) / 1024.0 if int(t.slot) >= 0 else -1.0))
		n += 1
	mm.visible_instance_count = n

## Shown now (for tests): [{"text", "slot", "px"}] of every tag with a name.
func names() -> Array:
	var out := []
	for key in _tags:
		out.append({"text": _tags[key].text, "slot": _tags[key].slot, "px": _tags[key].px})
	return out

## The names' texture as it is now (for tests and screenshots of the atlas).
func atlas_image() -> Image:
	return _atlas

# ------------------------------------------------------------------ the atlas
## The slot showing this name: the one it has, else a free one with the name drawn into it (-1 when all are taken).
func _claim(text: String) -> int:
	if text == "":
		return -1
	if _slot_of.has(text):
		return int(_slot_of[text])
	if _free.is_empty():
		return -1
	var s: int = _free.pop_back()
	_slot_of[text] = s
	_slot_px[text] = _draw_name(text, s)
	_dirty = true
	return s

## Gives a name's slot back once no other tag shows it.
func _release(text: String, except_key: Variant) -> void:
	if text == "" or not _slot_of.has(text):
		return
	for key in _tags:
		if key != except_key and _tags[key].text == text:
			return
	_free.append(int(_slot_of[text]))
	_slot_of.erase(text)
	_slot_px.erase(text)

static func slot_rect(s: int) -> Rect2i:
	var cols := ATLAS_W / SLOT_W
	return Rect2i((s % cols) * SLOT_W, (s / cols) * SLOT_H, SLOT_W, SLOT_H)

## Draws `text` into slot s, its line centred in the slot's height, from the left edge; squeezed sideways if it is
## wider than the slot. Returns its width in atlas pixels.
func _draw_name(text: String, s: int) -> float:
	var r := slot_rect(s)
	_atlas.fill_rect(r, Color.BLACK)
	var ts := TextServerManager.get_primary_interface()
	var line := TextLine.new()
	line.add_string(text, _font, ATLAS_FONT)
	var rid := line.get_rid()
	var ascent := ts.shaped_text_get_ascent(rid)
	var descent := ts.shaped_text_get_descent(rid)
	var width := ceilf(ts.shaped_text_get_width(rid)) + 2.0
	var tmp := Image.create(maxi(int(width), 1), SLOT_H, false, Image.FORMAT_RGBA8)
	tmp.fill(Color.BLACK)
	var base := (SLOT_H - (ascent + descent)) * 0.5 + ascent
	var pen := 1.0
	for g in ts.shaped_text_get_glyphs(rid):
		var gl: Dictionary = g
		var font_rid: RID = gl.font_rid
		var idx := int(gl.index)
		var at := Vector2(pen, base) + (gl.offset as Vector2)
		pen += float(gl.advance) * int(gl.get("repeat", 1))
		if not font_rid.is_valid() or idx == 0:
			continue
		var size := Vector2i(int(gl.font_size), 0)
		ts.font_render_glyph(font_rid, size, idx)
		var tex_i := ts.font_get_glyph_texture_idx(font_rid, size, idx)
		if tex_i < 0:
			continue
		var uv := ts.font_get_glyph_uv_rect(font_rid, size, idx)
		var off := ts.font_get_glyph_offset(font_rid, size, idx)
		if uv.size.x < 1.0 or uv.size.y < 1.0:
			continue
		var src := ts.font_get_texture_image(font_rid, size, tex_i)
		if src == null or src.is_empty():
			continue
		var glyph := src.get_region(Rect2i(uv.position, uv.size))
		glyph.convert(Image.FORMAT_RGBA8)
		# the cache is white with the coverage in alpha: blended over black, the coverage is left as luminance
		tmp.blend_rect(glyph, Rect2i(Vector2i.ZERO, glyph.get_size()), Vector2i(roundi(at.x + off.x), roundi(at.y + off.y)))
	var w := mini(tmp.get_width(), SLOT_W - 4)
	if tmp.get_width() > SLOT_W - 4:
		tmp.resize(w, SLOT_H, Image.INTERPOLATE_BILINEAR)
	_atlas.blit_rect(tmp, Rect2i(0, 0, w, SLOT_H), r.position + Vector2i(2, 0))
	return float(w)

## The atlas as the GPU takes it: one channel (the coverage), mipmapped so a far name stays steady.
func _upload() -> Image:
	var img := _atlas.duplicate() as Image
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	return img
