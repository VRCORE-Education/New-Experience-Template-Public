class_name JourneyFx
extends RefCounted
## The small effects every Journey uses, each made by one call:
##
##   add_child(JourneyFx.hand_sparkle(0.12))     glints rising off something a hand can pick up
##   JourneyFx.make_ghost(model)                 a classmate's copy, in see-through gold
##   thing.add_child(JourneyFx.float_home_trail())
##
## Every effect is fixed in the world (particles stay where they were born), nothing slides when the head turns,
## nothing flashes, and each is a handful of particles, small enough for a full class. Each headset's own: they never
## touch the shared rules. The pictures are assets/effects/fx_*.png.

const TEX := "res://assets/effects/fx_%s.png"
const GOLD := Color(1.0, 0.82, 0.35)
const WARM_WHITE := Color(1.0, 0.95, 0.78)

static var _mats := {}
static var _ghost_mat: ShaderMaterial

## One see-through billboard material per picture, shared by every effect that uses it.
static func _mat(picture: String) -> StandardMaterial3D:
	if _mats.has(picture):
		return _mats[picture]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = load(TEX % picture)
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.disable_fog = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	_mats[picture] = m
	return m

static func _fade(c: Color, top: float, t_in: float, t_out: float) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, t_in, t_out, 1.0])
	g.colors = PackedColorArray([Color(c, 0.0), Color(c, top), Color(c, top), Color(c, 0.0)])
	return g

static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	return c

static func _particles(name: String, picture: String, amount: int, life: float, size: Vector2) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = name
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.gravity = Vector3.ZERO
	p.spread = 180.0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _mat(picture)
	p.mesh = quad
	p.scale_amount_min = size.x
	p.scale_amount_max = size.y
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## About 12 small warm glints rising off a thing roughly `radius` metres big. Turn `emitting` off when the hand leaves.
static func hand_sparkle(radius: float = 0.2) -> CPUParticles3D:
	var p := _particles("HandSparkle", "star", 12, 1.3, Vector2(0.06, 0.11))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.06
	p.initial_velocity_max = 0.16
	p.color_ramp = _fade(GOLD.lerp(WARM_WHITE, 0.4), 1.0, 0.25, 0.6)
	p.scale_amount_curve = _curve([Vector2(0, 0.3), Vector2(0.3, 1.0), Vector2(1, 0.2)])
	return p

## A soft gold streak left along the path of a thing floating home: add it to the thing.
static func float_home_trail() -> CPUParticles3D:
	var p := _particles("FloatHomeTrail", "star", 16, 0.8, Vector2(0.03, 0.055))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.04
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.03
	p.color_ramp = _fade(GOLD, 0.9, 0.05, 0.3)
	p.scale_amount_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.15)])
	return p

## Gives every mesh under `node` the one shared see-through gold material.
static func make_ghost(node: Node) -> ShaderMaterial:
	if _ghost_mat == null:
		_ghost_mat = ShaderMaterial.new()
		_ghost_mat.shader = load("res://shaders/journey/object_ghost.gdshader")
	for mi: MeshInstance3D in ModelKit.meshes(node):
		mi.material_override = _ghost_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return _ghost_mat
