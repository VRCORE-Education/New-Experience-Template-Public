class_name BoardReveal
extends Node
## A text board that forms as a student walks up to it, and folds away again as they leave: fewer
## word panels in view, each one showing up near the place it's about, forming instead of popping.
## TextBoard adds one to every board of a kind in SHOW_AT. A word the class must see from anywhere calls TextBoard.no_reveal().
## It reads only this headset's camera and its own clock: it changes how things look, never the Sim.
##
## When a board forms (SHOW_AT): far enough to walk to it in a few steps when it's about one spot, further for what
## the whole class reads, and further again for anything high up, which is seen over people's heads from across the gym.

enum { FORM_SPROUT, FORM_GATHER, FORM_WOODWORK, FORM_UNROLL, FORM_POLLEN, FORM_FLIP,
	FORM_SIGNAL }
const NAMES := ["Sprout", "Sparkle gather", "Woodwork", "Unroll", "Pollen", "Flip and shine",
	"Bad signal"]
## Bad signal, off until a game sets `usual`: grey static comes over the board (board_form.gdshader), then the
## words come through it in pieces, their letters in the wrong order until the picture holds. Leaving, the board fades.
const GRAIN_TIME := 0.35     # seconds for the static to come
const CLEAR_TIME := 0.95     # and then for the words to come out of it
const HOLDS := 0.86          # how far through that every letter is in its place
const STEPS := 11.0          # the picture jumps this many times on the way
const SHADER := "res://shaders/board_form.gdshader"
static var usual := -1            # how boards made from now on form: -1 for the look config/look.cfg gives "words" (LookPieces)
static var _warm: ShaderMaterial

## metres from the reader's eyes at which each kind forms (the text guide's 11 kinds; prompts, the watch, speech and
## menus form when they are needed, not by distance)
const SHOW_AT := {
	"floor": 3.0,        # 8  painted on the ground: read when you're standing at it
	"counter": 3.0,      # 10 a live count beside a station
	"how_to": 4.0,       # 5  what to do at one activity
	"board": 6.0,        # 6  a wall panel about this corner of the scene
	"tag": 7.0,          # 3  names over classmates and small labels
	"signpost": 8.0,     # 7  which way to go next
	"scoreboard": 10.0,  # 9  what the whole class has done
	"sign": 14.0,        # 7  the name of a building or a scene
}
const HIGH := 2.6          # a board whose middle is this far up is seen over people's heads...
const HIGH_FACTOR := 1.5   # ...from this much further away
const MARGIN := 1.5        # it folds away this much further out than it formed, so it never flickers at the edge
const IN_TIME := 0.9       # seconds to form (fades are never shorter than 0.35 s)
const OUT_TIME := 0.5      # seconds to fold away

const LEAF := "res://assets/effects/fx_fleck.png"   # small pictures of our own
const SPARK := "res://assets/effects/fx_soft_dot.png"

var style := FORM_SPROUT
var show_at := -1.0        # metres; -1: from SHOW_AT by the board's kind
var paused := false       # a screenshot tool: leave it as settle_all put it
var hold := false          # true: keep it formed whatever the distance (a prompt, speech while it plays)
var t := 0.0               # 0 not there, 1 whole
var _going_in := false
var _board: TextBoard
var _fx: CPUParticles3D
var _fired := false

var _dark := 0.0           # bad signal: how far the static (and the board under it) is there
var _out := 0.0            # bad signal: how far the words are out of it
var _cover: MeshInstance3D

func _init(form_style := -1, at := -1.0) -> void:
	style = form_style if form_style >= 0 else (usual if usual >= 0 else maxi(0, LookPieces.WORDS.find(LookPieces.of("words"))))
	show_at = at

var _auto_at := false

func _ready() -> void:
	add_to_group("board_reveal")
	_board = get_parent() as TextBoard
	if show_at < 0.0 and _board:
		show_at = float(SHOW_AT.get(_board.kind, 6.0))
		_auto_at = true   # raised for a high board on the first frame, once the scene has put it in place
	_apply()

## The board rebuilt its words (a new title or count): show them as far formed as the board is.
func refresh() -> void:
	if _board and is_inside_tree():
		_apply()

## Every board straight to how it looks from the current camera, with no forming in between (screenshot tools).
static func settle_all(tree: SceneTree) -> void:
	for n in tree.get_nodes_in_group("board_reveal"):
		var r := n as BoardReveal
		r._process(0.0)
		r.t = 1.0 if r._going_in else 0.0
		r._dark = r.t
		r._out = r.t
		r._fired = true
		r._apply()
		r.paused = true

## Put the board back whole and visible (when this is taken off it).
func restore() -> void:
	t = 1.0
	_dark = 1.0
	_out = 1.0
	_going_in = true
	if _board:
		_apply()

## Start forming now (or folding away), whatever the distance: for a board the game shows at a moment.
func play(show: bool) -> void:
	hold = show
	_going_in = show

func _process(delta: float) -> void:
	if _board == null:
		return
	if _auto_at:
		_auto_at = false
		if _board.global_position.y > HIGH:
			show_at *= HIGH_FACTOR
	var cam := get_viewport().get_camera_3d()
	if cam and not hold and not paused:
		var d := cam.global_position.distance_to(_board.global_position)
		if d < show_at:
			_going_in = true
		elif d > show_at + MARGIN:
			_going_in = false
	var was := t
	if style == FORM_SIGNAL:
		_tune(delta)
		if t != was or (t > 0.0 and t < 1.0):
			_apply()
		return
	t = clampf(t + (delta / IN_TIME if _going_in else -delta / OUT_TIME), 0.0, 1.0)
	if t != was:
		if _going_in and was == 0.0 and t > 0.0:
			_fired = false
		_apply()

## For ShaderWarmup: the static is made when a board first forms, and must not stop the picture then.
func warm_materials() -> Array:
	if style != FORM_SIGNAL:
		return []
	if _warm == null:
		_warm = _static()
	return [_warm]

func _static() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	m.render_priority = 3          # after the words (2)
	return m

## Bad signal's clock: in, the static first and then the words; out, all of it fades together.
func _tune(delta: float) -> void:
	if _going_in:
		var left := maxf(delta - (1.0 - _dark) * GRAIN_TIME, 0.0)
		_dark = minf(_dark + delta / GRAIN_TIME, 1.0)
		_out = minf(_out + left / CLEAR_TIME, 1.0)
	else:
		_dark = maxf(_dark - delta / OUT_TIME, 0.0)
		if _dark == 0.0:
			_out = 0.0
	t = 0.0 if _dark == 0.0 else (1.0 if _dark == 1.0 and _out == 1.0 else clampf(0.2 * _dark + 0.79 * _out, 0.01, 0.99))

func _apply_signal(pivot: Node3D, face: MeshInstance3D, labels: Array, slots: Array) -> void:
	pivot.visible = t > 0.0
	(face.material_override as ShaderMaterial).set_shader_parameter("form", 1.0)
	(face.material_override as ShaderMaterial).set_shader_parameter("fade", _dark * _board.alpha)
	for s in slots:
		((s as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("fade", _dark * _board.alpha)
	# the words wait until the static hides them, and go with the board
	var words := _board.alpha * (_dark if not _going_in or _out > 0.0 else 0.0)
	for i in labels.size():
		var l := labels[i] as Label3D
		l.modulate.a = words
		_jumble(l, i)
	var covered := t > 0.0 and _out < 1.0
	if covered:
		if _cover == null:
			_cover = MeshInstance3D.new()
			_cover.mesh = QuadMesh.new()
			_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cover.material_override = _static()
			pivot.add_child(_cover)
		var size := _board.board_size()
		var h := size.y
		(_cover.mesh as QuadMesh).size = size
		_cover.position = face.position + Vector3(0, 0, 0.004)
		var m := _cover.material_override as ShaderMaterial
		var fm := face.material_override as ShaderMaterial
		var pill: float = fm.get_shader_parameter("pill")
		var frame: float = fm.get_shader_parameter("frame")
		var round_r: float = fm.get_shader_parameter("pill_r")
		m.set_shader_parameter("size", size)
		m.set_shader_parameter("radius", minf(round_r, h * 0.5) if pill > 0.5 else frame * 1.4)
		m.set_shader_parameter("seed", float(get_instance_id() % 97))
		m.set_shader_parameter("slab", _dark if _going_in else 1.0)
		m.set_shader_parameter("fade", _board.alpha * (1.0 if _going_in else _dark))
		m.set_shader_parameter("u", _out)
	if _cover:
		_cover.visible = covered

## A line's letters stand in the wrong order and jump sideways, a step at a time, until they hold. Only
## letters of the same word change places, so a line keeps its length.
func _jumble(l: Label3D, line: int) -> void:
	if not l.has_meta("words"):
		l.set_meta("words", l.text)
		l.set_meta("x", l.position.x)
		l.set_meta("step", -1)
		l.set_meta("width", l.width)
	var k := int(_out * STEPS) if _out < HOLDS and _going_in else 99
	if int(l.get_meta("step")) == k:
		return
	l.set_meta("step", k)
	var right := str(l.get_meta("words"))
	var x: float = l.get_meta("x")
	if k == 99:
		l.text = right
		l.position.x = x
		l.width = l.get_meta("width")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([right, line, k])
	var out: PackedStringArray = []
	for row in right.split("\n"):
		var ws: PackedStringArray = []
		for w in row.split(" "):
			var letters := Array(w.split(""))
			for n in letters.size():
				if rng.randf() > _out:
					var o := rng.randi_range(0, letters.size() - 1)
					var keep: String = letters[n]
					letters[n] = letters[o]
					letters[o] = keep
			ws.append("".join(PackedStringArray(letters)))
		out.append(" ".join(ws))
	l.width = float(l.get_meta("width")) * 1.08   # a jumbled word can be a hair wider: never onto another line
	l.text = "\n".join(out)
	l.position.x = x + rng.randf_range(-0.5, 0.5) * 64.0 * l.pixel_size * (1.0 - _out)

static func _back(x: float) -> float:   # ease out with a small overshoot
	var c := 1.4
	return 1.0 + (c + 1.0) * pow(x - 1.0, 3.0) + c * pow(x - 1.0, 2.0)

func _apply() -> void:
	var parts := _board.form_parts()
	var pivot: Node3D = parts[0]
	var face: MeshInstance3D = parts[1]
	if pivot == null or face == null:
		return
	if style == FORM_SIGNAL:
		_apply_signal(pivot, face, parts[2], parts[3])
		return
	pivot.visible = t > 0.0
	if _fx:
		_fx.visible = t > 0.0
	var size := _board.board_size()
	var e := clampf(t / 0.75, 0.0, 1.0)            # the face forms in the first three quarters
	var m := face.material_override as ShaderMaterial
	m.set_shader_parameter("form_style", style)
	var face_f := e
	pivot.scale = Vector3.ONE
	if style == FORM_FLIP:
		pivot.rotation.y = 0.0   # (other styles leave the turn to the reader that TextBoard sets every frame)
	if not _board.flat:
		pivot.position = Vector3.ZERO
	match style:
		FORM_SPROUT:
			var g := _back(e) if _going_in else e
			pivot.scale = Vector3(lerpf(0.7, 1.0, g), maxf(g, 0.001), 1.0)
			if not _board.flat:
				pivot.position.y = -(1.0 - pivot.scale.y) * size.y * 0.5
		FORM_GATHER:
			var g := _back(clampf((e - 0.25) / 0.75, 0.0, 1.0))
			pivot.scale = Vector3.ONE * lerpf(0.82, 1.0, g)
			face_f = clampf((e - 0.25) / 0.75, 0.0, 1.0)
		FORM_UNROLL:
			var g := _back(e) if _going_in else e
			pivot.scale = Vector3(1.0, maxf(g, 0.001), 1.0)
			if not _board.flat:
				pivot.position.y = (1.0 - pivot.scale.y) * size.y * 0.5
		FORM_FLIP:
			var g := _back(e) if _going_in else e
			pivot.rotation.y = (1.0 - g) * -PI * 0.5
			pivot.scale = Vector3.ONE * lerpf(0.6, 1.0, minf(e * 1.5, 1.0))
			face_f = clampf((t - 0.55) / 0.45, 0.0, 0.999) if _going_in else 0.999
	m.set_shader_parameter("form", face_f if t < 1.0 else 1.0)
	# the words come in one line after another once the face is mostly there, and leave first
	var labels: Array = parts[2]
	for i in labels.size():
		var l := labels[i] as Label3D
		var start := 0.5 + 0.08 * i
		var a := clampf((t - start) / 0.25, 0.0, 1.0) if _going_in else clampf((t - 0.3) / 0.4, 0.0, 1.0)
		l.modulate.a = a * _board.alpha
	for s in parts[3]:
		var sm := (s as MeshInstance3D).material_override as ShaderMaterial
		sm.set_shader_parameter("fade", clampf((t - 0.45) / 0.3, 0.0, 1.0) * _board.alpha)
	if _going_in and not _fired and t > 0.0:
		_fired = true
		_burst(size)

## A few sparkles or leaves (assets/effects/), once, as the board starts to form.
func _burst(size: Vector2) -> void:
	if _fx == null:
		_fx = CPUParticles3D.new()
		_fx.one_shot = true
		_fx.emitting = false
		_fx.local_coords = true
		_fx.explosiveness = 0.85
		var q := QuadMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = load(LEAF if style == FORM_SPROUT else SPARK)
		mat.render_priority = 3
		q.material = mat
		_fx.mesh = q
		_board.add_child(_fx)
	var q := _fx.mesh as QuadMesh
	var w := size.x
	var h := size.y
	var spark := clampf(h * 0.09, 0.012, 0.06)
	q.size = Vector2.ONE * spark
	_fx.gravity = Vector3.ZERO
	_fx.color = TextStyle.ACCENT
	_fx.color_ramp = null
	_fx.position = Vector3(0, 0, 0.02)
	_fx.scale_amount_min = 0.5
	_fx.scale_amount_max = 1.2
	_fx.damping_min = 0.0
	_fx.damping_max = 0.0
	_fx.radial_accel_min = 0.0
	_fx.radial_accel_max = 0.0
	_fx.lifetime = 0.9
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	match style:
		FORM_SPROUT:
			q.size = Vector2.ONE * spark * 2.2
			_fx.amount = 14
			_fx.color = Color("6aa84f")
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			_fx.emission_box_extents = Vector3(w * 0.45, 0.01, 0.01)
			_fx.position = Vector3(0, -h * 0.5, 0.03)
			_fx.direction = Vector3(0, 1, 0.3)
			_fx.spread = 35.0
			_fx.initial_velocity_min = h * 1.2
			_fx.initial_velocity_max = h * 2.4
			_fx.gravity = Vector3(0, -h * 2.0, 0)
			_fx.angular_velocity_min = -180.0
			_fx.angular_velocity_max = 180.0
			_fx.lifetime = 1.1
		FORM_GATHER:
			_fx.amount = 24
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			_fx.emission_ring_axis = Vector3(0, 0, 1)
			_fx.emission_ring_radius = maxf(w, h) * 0.75
			_fx.emission_ring_inner_radius = maxf(w, h) * 0.55
			_fx.emission_ring_height = 0.02
			_fx.direction = Vector3.ZERO
			_fx.spread = 0.0
			_fx.initial_velocity_min = 0.0
			_fx.initial_velocity_max = 0.0
			_fx.radial_accel_min = -maxf(w, h) * 3.2
			_fx.radial_accel_max = -maxf(w, h) * 2.6
			_fx.lifetime = 0.65
		FORM_WOODWORK:
			_fx.amount = 16
			_fx.color = Color("c9a97a")
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
			_fx.emission_points = PackedVector3Array([Vector3(-w * 0.5, h * 0.5, 0), Vector3(w * 0.5, h * 0.5, 0),
				Vector3(w * 0.5, -h * 0.5, 0), Vector3(-w * 0.5, -h * 0.5, 0)])
			_fx.direction = Vector3(0, 0, 1)
			_fx.spread = 80.0
			_fx.initial_velocity_min = h * 0.4
			_fx.initial_velocity_max = h * 1.0
			_fx.gravity = Vector3(0, -h * 1.5, 0)
			_fx.explosiveness = 0.2
			_fx.lifetime = 0.8
		FORM_UNROLL:
			_fx.amount = 16
			_fx.color = Color("d8c7a6")
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			_fx.emission_box_extents = Vector3(w * 0.5, 0.01, 0.01)
			_fx.position = Vector3(0, -h * 0.5, 0.02)
			_fx.direction = Vector3(0, -0.3, 1)
			_fx.spread = 60.0
			_fx.initial_velocity_min = h * 0.3
			_fx.initial_velocity_max = h * 0.8
			_fx.damping_min = h * 0.5
			_fx.damping_max = h * 1.0
			_fx.explosiveness = 0.0
			_fx.lifetime = 0.9
		FORM_POLLEN:
			_fx.amount = 22
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			_fx.emission_box_extents = Vector3(w * 0.5, h * 0.5, 0.01)
			_fx.direction = Vector3(0, 1, 0.4)
			_fx.spread = 40.0
			_fx.initial_velocity_min = h * 0.15
			_fx.initial_velocity_max = h * 0.45
			_fx.explosiveness = 0.1
			_fx.lifetime = 1.3
		FORM_FLIP:
			_fx.amount = 20
			_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			_fx.emission_ring_axis = Vector3(0, 0, 1)
			_fx.emission_ring_radius = maxf(w, h) * 0.45
			_fx.emission_ring_inner_radius = maxf(w, h) * 0.4
			_fx.emission_ring_height = 0.02
			_fx.direction = Vector3.ZERO
			_fx.spread = 0.0
			_fx.initial_velocity_min = 0.0
			_fx.initial_velocity_max = 0.0
			_fx.radial_accel_min = maxf(w, h) * 1.5
			_fx.radial_accel_max = maxf(w, h) * 2.5
			_fx.lifetime = 0.7
	_fx.color_ramp = fade
	_fx.restart()
	_fx.emitting = true
