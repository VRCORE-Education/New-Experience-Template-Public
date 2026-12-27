class_name UiStyle
extends RefCounted
## Shared sizing helpers, the watch and the screen palette.
##
## Words a student reads in the world (boards, signs, speech, subtitles, prompts, name tags, the watch) are built by
## TextBoard in this experience's text style (TextStyle, config/text_style.cfg; the rules are docs/text-guidelines.md).
## The slate-and-teal palette below is for screens outside the headset (the facilitator panel, the spectator screen,
## which share one plain look) and the Avatar UI, until it is moved to the text style too.
##
## Sizes are set by the angle a letter fills, not by metres: a capital letter should fill at least READ_DEG of view
## where it will be read (Quest 2 shows about 20 pixels per degree, so 1.2 degrees is about 24 pixels; below 0.65
## degrees text breaks up).
##
## Never pure black or white, and never alarm red: the players are children.

const FILL := Color(0.07, 0.085, 0.11, 0.88)    # panel fill: deep slate
const EDGE := Color(0.37, 0.78, 0.86, 0.95)     # thin bright rim: teal
const PLATE := Color(0.1, 0.12, 0.16, 0.92)     # the wrist plate
const TEXT := Color(0.95, 0.97, 1.0)            # body text
const TITLE := Color(0.55, 0.88, 0.95)          # titles and names
const GO := Color(0.45, 0.85, 0.6)              # done, aligned, well done: soft green
const WAIT := Color(0.95, 0.7, 0.35)            # needs doing now: amber
const GLOW := Color(0.6, 0.92, 1.0)             # guiding light (the next thing to do)

const CAP := 0.705            # capital height / font size: Outfit's (0.70 Medium, 0.706 Bold, measured)
const READ_DEG := 1.2         # body text: capitals at least this tall where they are read
const TITLE_DEG := 1.8        # titles and one-word prompts
## The game's fonts: Outfit (SIL Open Font License, assets/fonts/OFL.txt).
## Medium is the project's default font (project.godot, gui/theme/custom_font), so every Label3D, Control and
## draw_string without a font of its own uses it; Bold is the titles', the boards' and the name tags'.
const FONT := "res://assets/fonts/Outfit-Bold.ttf"

const FADE_IN := 0.35         # seconds, every panel (never shorter than 0.35 s, CLAUDE.md); TextStyle.FADE_IN for words
const FADE_OUT := 0.45

## Metres per font pixel so that a font_size's capitals fill `deg` at `dist` metres.
static func pixel_size_for(font_size: int, dist: float, deg := READ_DEG) -> float:
	return 2.0 * dist * tan(deg_to_rad(deg) * 0.5) / (CAP * float(font_size))

## The angle (degrees) a Label3D's capitals fill seen from `dist` metres.
static func cap_deg(l: Label3D, dist: float) -> float:
	var em := l.font_size * l.pixel_size * l.global_transform.basis.get_scale().y if l.is_inside_tree() else l.font_size * l.pixel_size
	return rad_to_deg(2.0 * atan(em * CAP * 0.5 / maxf(dist, 0.01)))

## A bare Label3D sized to read at `dist` metres, for words that already sit on a face of their own (the Avatar UI).
## Words in the world use TextBoard instead: no word floats on its own (docs/text-guidelines.md). on_top: drawn over the world (head-following UI).
static func label(text: String, dist: float, deg := READ_DEG, col := TEXT, on_top := false, font_size := 48) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = pixel_size_for(font_size, dist, deg)
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(FILL.r, FILL.g, FILL.b, 0.9)
	l.shaded = false
	l.double_sided = true
	l.no_depth_test = on_top
	l.render_priority = 62 if on_top else 0
	return l

static func title_font() -> Font:
	return load(FONT) if ResourceLoader.exists(FONT) else ThemeDB.fallback_font

## The rounded panel (shaders/panel.gdshader): a quad of `size` metres, fill and rim.
static func panel(size: Vector2, on_top := true, fill := FILL, edge := EDGE) -> MeshInstance3D:
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	quad.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/panel.gdshader")
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("fill", fill)
	mat.set_shader_parameter("edge", edge)
	mat.render_priority = 60 if on_top else 0
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return quad

static func set_panel_size(quad: MeshInstance3D, size: Vector2) -> void:
	(quad.mesh as QuadMesh).size = size
	(quad.material_override as ShaderMaterial).set_shader_parameter("size", size)

static func set_fade(quad: MeshInstance3D, a: float) -> void:
	(quad.material_override as ShaderMaterial).set_shader_parameter("fade", a)

## A wrist readout in the house style, worn like a watch (it stuck out back along the forearm;
## he wanted it in the watch position). It lies flat on the back of the wrist, just behind the hand, and reads the way
## a watch does when you raise your arm across in front of you and turn the back of the wrist up: lines run along the
## forearm toward the fingers, and the plate faces up off the back of the wrist. Each readout on one hand takes its
## own slot so two never sit on top of each other: slot 0 is the half of the face nearer the eyes (its lines grow
## toward you), slot 1 the far half (its lines grow away). The slots are in the hand model's own frame (HandModel:
## tilted GRIP_TILT from the controller, the forearm running +Z from the wrist, the back of the hand +Y), so they sit
## right on Pico and HTC alike.
const WRIST_AT := Vector3(0, 0.025, 0.215)   # the middle of the watch face: on the back of the wrist
const WRIST_GAP := 0.036                    # metres from the middle to each half: clear of a picture watch (NinjaWatch)
const WRIST_WIDTH := 0.14      # metres of text along the forearm: about a watch face and its strap

static func wrist(hand: Node3D, slot := 0) -> Label3D:
	var l := WristLabel.new()   # on a plate that brightens when the wrist is turned to the eyes
	l.font_size = 40
	l.font = TextBoard.font(false)   # the text style's Medium
	l.pixel_size = 0.00045         # capitals about 1.5 degrees at the 0.4 m a raised wrist sits from the eyes: watch-sized
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = WRIST_WIDTH / l.pixel_size   # lines wrap to a watch-sized plate
	l.outline_size = 0             # text board: Ink on a cream plate, no outline
	l.modulate = TextStyle.INK
	l.shaded = false
	l.double_sided = true
	var at := wrist_frame(hand)
	if clampi(slot, 0, 1) == 0:
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP      # the near half: lines grow toward the eyes
		at.origin += at.basis.y * -WRIST_GAP
	else:
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM   # the far half: lines grow away
		at.origin += at.basis.y * WRIST_GAP
	l.transform = at
	hand.add_child(l)
	return l

## The middle of the watch face on `hand`, in the hand's frame: facing up off the back of the wrist (+Z of the
## result), its x running along the forearm toward the fingers, its y away from the eyes (the little-finger side when
## the wrist is raised across the body). A game's own watch (a picture face) stands here; UiStyle.wrist's slots sit
## either side of it.
static func wrist_frame(hand: Node3D) -> Transform3D:
	var left := true
	for c in hand.get_children():
		if c is HandModel:
			left = (c as HandModel).left
	var side := 1.0 if left else -1.0
	var face := Basis(Vector3(0, 0, -side), Vector3(-side, 0, 0), Vector3(0, 1, 0))
	var at := WRIST_AT
	at.x = -0.03 if left else 0.03   # over the middle of the wrist, as the hand model sits
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(HandModel.GRIP_TILT))
	return Transform3D(tilt * face, tilt * at)

## Which way a basis looks, as a yaw about +Y (0 = toward -z, counter-clockwise), ignoring tilt.
static func yaw_of(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)
