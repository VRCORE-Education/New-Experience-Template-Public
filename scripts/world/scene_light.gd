class_name SceneLight
extends RefCounted
## Every place's light in one table: one mood per place (sun, sky, how the shade is lit, haze, exposure), set on the
## gym's one sun and one Environment, so everything a student sees shares one light.
##
##   - The sky is a dome worked out per vertex (shaders/sky_dome.gdshader), not Godot's per-pixel sky, which cost
##     about 1.7 ms of the Pico's frame. Godot's sky stays only for the ambient light.
##   - Haze: depth fog in each place's own colour, starting past the stations, worked out per vertex (cheap).
##   - Warm shade in the open; under a roof the shade comes almost only from the sky ("share" near 1), because a flat
##     warm tint lights the underside of whatever is overhead.
##   - ACES tone curve and a higher exposure: the sun's side bright, the shade dark.
##   - A hallway blends from the place behind to the place ahead by the student's own progress, so they arrive already
##     in the next scene's light: no jump at a door.
##
## View only: each headset's own light, from where its own student is. Nothing here is a shared rule.
##
##   SceneLight.moods["snow"] = {...}               a game's own mood, all of the keys below (Game.install_world)
##   SceneLight.show(gym, [[0.0, "day"]])           a place's light
##   SceneLight.show(gym, [[0.0, "day"], [1.0, "cave"]], 0.3)    a hallway's, 0.3 of the way along
## With the Journey kit a place's row says its light and all of this is done for you.

## Each mood's keys:
##   sun        the light's rotation in degrees (it shines along its -z; gym frame: +x east, -z north)
##   sun_c, energy  its colour and strength
##   top, horizon   the sky overhead and at the horizon; ground_h, ground_b the sky's lower half (ambient from below)
##   ambient    how bright the shade is;  tint, share  the shade's warm colour and how much of it is the sky's (1 = all sky)
##   fog        [starts m, full m, most 0..1];  fog_c  its colour
##   expo       the tone curve's exposure;  shade  the colour the baked ground shadow multiplies by (GroundShade)
static var moods := {
	# a hazy morning, the sun low in the east
	"morning": {"sun": Vector3(-30, 70, 0), "sun_c": Color(1.0, 0.86, 0.66), "energy": 1.6,
		"top": Color(0.38, 0.6, 0.85), "horizon": Color(0.93, 0.9, 0.8), "ground_h": Color(0.6, 0.6, 0.48), "ground_b": Color(0.3, 0.3, 0.24),
		"ambient": 0.45, "tint": Color(1.0, 0.93, 0.8), "share": 0.6, "fog": [18.0, 160.0, 0.55], "fog_c": Color(0.93, 0.9, 0.8), "expo": 1.5, "shade": Color(0.45, 0.47, 0.4)},
	# bright clear midday, the distance fading into blue
	"day": {"sun": Vector3(-62, -30, 0), "sun_c": Color(1.0, 0.96, 0.86), "energy": 1.8,
		"top": Color(0.16, 0.4, 0.86), "horizon": Color(0.78, 0.88, 0.95), "ground_h": Color(0.55, 0.68, 0.72), "ground_b": Color(0.27, 0.34, 0.36),
		"ambient": 0.42, "tint": Color(0.97, 0.98, 0.9), "share": 0.7, "fog": [20.0, 180.0, 0.6], "fog_c": Color(0.78, 0.88, 0.95), "expo": 1.3, "shade": Color(0.45, 0.5, 0.45)},
	# green-gold gloom under tall trees
	"shade": {"sun": Vector3(-75, -40, 0), "sun_c": Color(1.0, 0.93, 0.72), "energy": 1.0,
		"top": Color(0.1, 0.18, 0.09), "horizon": Color(0.38, 0.48, 0.32), "ground_h": Color(0.25, 0.3, 0.16), "ground_b": Color(0.12, 0.15, 0.08),
		"ambient": 0.38, "tint": Color(1.0, 0.95, 0.75), "share": 0.5, "fog": [9.0, 70.0, 0.6], "fog_c": Color(0.36, 0.46, 0.34), "expo": 1.5, "shade": Color(0.5, 0.53, 0.45)},
	# a warm amber cave, light falling through gaps
	"cave": {"sun": Vector3(-78, -20, 0), "sun_c": Color(1.0, 0.86, 0.62), "energy": 0.95,
		"top": Color(0.2, 0.16, 0.1), "horizon": Color(0.42, 0.33, 0.22), "ground_h": Color(0.3, 0.24, 0.15), "ground_b": Color(0.15, 0.12, 0.08),
		"ambient": 0.45, "tint": Color(1.0, 0.82, 0.58), "share": 0.9, "fog": [6.0, 40.0, 0.7], "fog_c": Color(0.42, 0.33, 0.22), "expo": 1.5, "shade": Color(0.4, 0.36, 0.32)},
	# inside a cloud: soft white all round
	"mist": {"sun": Vector3(-60, -30, 0), "sun_c": Color(1.0, 0.98, 0.94), "energy": 1.2,
		"top": Color(0.82, 0.86, 0.92), "horizon": Color(0.95, 0.96, 0.97), "ground_h": Color(0.9, 0.92, 0.94), "ground_b": Color(0.7, 0.72, 0.75),
		"ambient": 0.8, "tint": Color(1.0, 1.0, 1.0), "share": 0.6, "fog": [5.0, 40.0, 0.85], "fog_c": Color(0.93, 0.95, 0.97), "expo": 1.3, "shade": Color(0.8, 0.82, 0.85)},
	# a clear night, moonlit blue
	"night": {"sun": Vector3(-8, -40, 0), "sun_c": Color(0.55, 0.6, 0.85), "energy": 0.3,
		"top": Color(0.04, 0.06, 0.16), "horizon": Color(0.16, 0.2, 0.34), "ground_h": Color(0.06, 0.08, 0.1), "ground_b": Color(0.03, 0.04, 0.05),
		"ambient": 0.35, "tint": Color(0.42, 0.5, 0.8), "share": 0.5, "fog": [25.0, 260.0, 0.6], "fog_c": Color(0.16, 0.2, 0.34), "expo": 1.3, "shade": Color(0.78, 0.8, 0.88)},
}

const HIDE := ["Ground", "GymFloor", "PlayEdge", "FrontSign", "FrontArrow"]   # the empty gym's own floor and signs

static var _dome: MeshInstance3D
static var _dome_mat: ShaderMaterial
static var _ready_env: Environment

## The mood t of the way along a light list (a scene's has one).
static func mood_at(light: Array, t := 0.0) -> Dictionary:
	var keys: Array = light if not light.is_empty() else [[0.0, "day"]]
	if keys.size() == 1 or t <= float(keys[0][0]):
		return moods[keys[0][1]]
	for i in range(1, keys.size()):
		var b: Array = keys[i]
		if t <= float(b[0]) or i == keys.size() - 1:
			var a: Array = keys[i - 1]
			var span := float(b[0]) - float(a[0])
			var k := clampf((t - float(a[0])) / span, 0.0, 1.0) if span > 0.0 else 1.0
			return mix(moods[a[1]], moods[b[1]], k * k * (3.0 - 2.0 * k))   # eased at both ends
	return moods[keys[-1][1]]

## Two moods mixed, k from 0 (all a) to 1 (all b). The sun turns the short way.
static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for key in b:
		var x: Variant = a.get(key, b[key])
		var y: Variant = b[key]
		if key == "sun":
			var qa := Quaternion.from_euler((x as Vector3) * (PI / 180.0))
			var qb := Quaternion.from_euler((y as Vector3) * (PI / 180.0))
			out[key] = qa.slerp(qb, k).get_euler() * (180.0 / PI)
		elif y is Color:
			out[key] = (x as Color).lerp(y, k)
		elif y is Array:
			var arr: Array = []
			for i in (y as Array).size():
				arr.append(lerpf(float((x as Array)[i]), float((y as Array)[i]), k))
			out[key] = arr
		else:
			out[key] = lerpf(float(x), float(y), k)
	return out

## Show a light list, t of the way along it. gym_floor: the empty gym's own floor and front sign stay (a lobby).
static func show(gym: GymWorld, light: Array, t := 0.0, gym_floor := false) -> void:
	apply(gym, mood_at(light, t), gym_floor)

## Set the gym's sun, sky and Environment from mood m.
static func apply(gym: GymWorld, m: Dictionary, gym_floor := false) -> void:
	if gym == null:
		return
	for nm in HIDE:
		var node := gym.get_node_or_null(nm) as Node3D
		if node:
			node.visible = gym_floor
	if gym.sun:
		gym.sun.rotation_degrees = m.sun
		gym.sun.light_color = m.sun_c
		gym.sun.light_energy = float(m.energy)
		gym.sun.light_specular = 0.0
		gym.sun.shadow_enabled = false
	if gym.env == null or gym.env.environment == null:
		return
	var e := gym.env.environment
	_setup(gym, e)
	var sky_mat := e.sky.sky_material as ProceduralSkyMaterial if e.sky else null
	if sky_mat:   # the ambient light still reads Godot's sky
		sky_mat.sky_top_color = m.top
		sky_mat.sky_horizon_color = m.horizon
		sky_mat.ground_horizon_color = m.ground_h
		sky_mat.ground_bottom_color = m.ground_b
	e.ambient_light_energy = float(m.ambient)
	e.ambient_light_color = m.tint
	e.ambient_light_sky_contribution = float(m.share)
	e.tonemap_exposure = float(m.expo)
	GroundShade.set_tint(m.get("shade", Color.WHITE))
	GroundBlobs.set_shade(m.get("shade", Color.WHITE))
	var f: Array = m.fog
	e.fog_depth_begin = float(f[0])
	e.fog_depth_end = float(f[1])
	e.fog_density = float(f[2])
	e.fog_light_color = m.fog_c
	e.background_mode = Environment.BG_COLOR
	e.background_color = m.horizon
	_dome.visible = true
	var cam := gym.get_viewport().get_camera_3d() if gym.is_inside_tree() else null
	_dome_mat.set_shader_parameter("radius", (cam.far if cam else 400.0) * 0.9)
	_dome_mat.set_shader_parameter("sky_top", m.top)
	_dome_mat.set_shader_parameter("sky_horizon", m.horizon)
	_dome_mat.set_shader_parameter("ground_horizon", m.ground_h)
	_dome_mat.set_shader_parameter("ground_bottom", m.ground_b)
	_dome_mat.set_shader_parameter("to_sun", to_sun(m.sun))
	_dome_mat.set_shader_parameter("sun_colour", m.sun_c)
	_dome_mat.set_shader_parameter("sun_energy", float(m.energy))

## The sun's turn for a scene's baked shadows (GroundShade).
static func sun_basis(light: Array) -> Basis:
	return Basis.from_euler((mood_at(light).sun as Vector3) * (PI / 180.0))

## Where the light comes from (a unit vector towards the sun), from its rotation in degrees.
static func to_sun(rot_deg: Vector3) -> Vector3:
	return Basis.from_euler(rot_deg * (PI / 180.0)).z.normalized()

## The game is closing.
static func clear() -> void:
	_dome = null
	_dome_mat = null
	_ready_env = null

## The settings every mood shares, set once on the gym's Environment, and the dome.
static func _setup(gym: GymWorld, e: Environment) -> void:
	if _ready_env != e:
		_ready_env = e
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		e.tonemap_white = 6.0
		e.fog_enabled = true
		e.fog_mode = Environment.FOG_MODE_DEPTH
		e.fog_depth_curve = 1.0
		e.fog_sky_affect = 0.0     # the dome brings its own horizon
		e.fog_aerial_perspective = 0.0
		e.fog_sun_scatter = 0.2
		e.fog_light_energy = 1.0
		if e.sky:
			e.sky.radiance_size = Sky.RADIANCE_SIZE_32   # only the ambient reads it
	if _dome == null or not is_instance_valid(_dome) or _dome.get_parent() != gym:
		_dome = MeshInstance3D.new()
		_dome.name = "SkyDome"
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 64
		s.rings = 40
		_dome.mesh = s
		_dome_mat = ShaderMaterial.new()
		_dome_mat.shader = load("res://shaders/sky_dome.gdshader")
		_dome_mat.render_priority = -127   # first in the opaque queue; it writes no depth
		_dome.material_override = _dome_mat
		_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dome.extra_cull_margin = 16384.0   # placed in the shader: never culled
		gym.add_child(_dome)
