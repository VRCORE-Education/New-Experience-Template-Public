class_name GymWorld
extends Node3D
## The starter world: the gym's floor at real scale, and nothing on it yet. It's the stage every level
## is built on, so its frame is the one every headset shares:
##   - the origin is the middle of the gym's floor, y = 0 is the floor;
##   - x runs across the short side (12 m), z along the long side (18 m);
##   - -z is "north", the front wall: the end a class faces when it lines up.
##
## What's here is for finding your way, not for play: a 1 m grid so testers can judge distance, the play floor's
## edge as a soft glowing line 0.5 m inside the real walls, a "FRONT" sign at the north end, the build number
## (BuildInfo), a ground that runs on past the walls so the world doesn't stop at them, a sky and one sun. Replace it, or build on top of it, for the
## game's own levels (scripts/game/).
##
## Comfort and headset rules (they apply to a game's own scenery too):
##   - everything is fixed in the world: no view-space effects, nothing that slides when the head turns;
##   - per-vertex lighting (project setting), no real-time shadows, few draw calls: this whole world is about a
##     dozen draws and under 1,000 triangles.

const EDGE_INSET := 0.5      # the play floor's edge stands this far inside the gym's walls
const GROUND := 120.0        # the ground beyond the gym, metres a side
const FLOOR_COLOUR := Color(0.62, 0.66, 0.7)
const LINE_COLOUR := Color(0.85, 0.92, 1.0)
const GROUND_COLOUR := Color(0.42, 0.5, 0.42)

var sun: DirectionalLight3D
var env: WorldEnvironment

func build() -> void:
	_sky()
	_ground()
	_floor()
	_edge()
	_front_sign()
	set_play_area()
	PlayArea.listeners.append(set_play_area)

## The class's play area changed (the Play tab's Play area, PlayArea): the floor ends at it, and the edge line and the FRONT
## sign move to it. Nothing past it may look like floor to walk on: there may be a real wall.
func set_play_area(_id := "") -> void:
	if not is_inside_tree() and get_parent() == null:
		return
	var old := get_node_or_null("PlayEdge")
	if old:
		remove_child(old)
		old.queue_free()
	_edge()
	var sign := get_node_or_null("FrontSign") as Node3D
	if sign:
		# nearer to read in a smaller room, and always clear of the arrow in the middle
		var l := PlayArea.size().y / Config.GYM_L
		sign.scale = Vector3.ONE * maxf(0.5, l)
		sign.position.z = -PlayArea.half(EDGE_INSET).y + maxf(0.45, l)
	var slab := get_node_or_null("GymFloor") as MeshInstance3D
	if slab:
		(slab.mesh as PlaneMesh).size = PlayArea.size()
		(slab.material_override as StandardMaterial3D).uv1_scale = Vector3(PlayArea.size().x, PlayArea.size().y, 1)

func _exit_tree() -> void:
	PlayArea.listeners.erase(set_play_area)

func _sky() -> void:
	env = WorldEnvironment.new()
	env.name = "Environment"
	var e := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.35, 0.55, 0.85)
	mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	mat.ground_horizon_color = Color(0.6, 0.66, 0.62)
	mat.ground_bottom_color = Color(0.3, 0.36, 0.3)
	mat.sun_angle_max = 20.0
	sky.sky_material = mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	add_child(sun)

func _ground() -> void:
	var m := MeshInstance3D.new()
	m.name = "Ground"
	var p := PlaneMesh.new()
	p.size = Vector2(GROUND, GROUND)
	m.mesh = p
	m.position = Vector3(0, -0.01, 0)   # just under the gym floor, so the two never fight
	m.material_override = _mat(GROUND_COLOUR)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

func _floor() -> void:
	var m := MeshInstance3D.new()
	m.name = "GymFloor"
	var p := PlaneMesh.new()
	p.size = Vector2(Config.GYM_W, Config.GYM_L)
	m.mesh = p
	var mat := _mat(FLOOR_COLOUR)
	mat.albedo_texture = grid_texture()
	mat.uv1_scale = Vector3(Config.GYM_W, Config.GYM_L, 1)   # one tile of the texture per metre
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

## One metre of floor: a pale tile with a thin darker line on two edges, so tiled it draws a 1 m grid.
static func grid_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1))
	var line := Color(0.72, 0.76, 0.82)
	for i in n:
		for w in 2:
			img.set_pixel(i, w, line)
			img.set_pixel(w, i, line)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## The play floor's edge, a flat glowing band on the floor: everything the class plays on is inside it. It is the
## class's play area (PlayArea: the whole gym, or a smaller square in its middle), EDGE_INSET in from its sides.
func _edge() -> void:
	var hw := PlayArea.half(EDGE_INSET).x
	var hl := PlayArea.half(EDGE_INSET).y
	var band := 0.06
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [[Vector2(-hw, -hl), Vector2(hw, -hl)], [Vector2(hw, -hl), Vector2(hw, hl)],
			[Vector2(hw, hl), Vector2(-hw, hl)], [Vector2(-hw, hl), Vector2(-hw, -hl)]]:
		var a: Vector2 = side[0]
		var b: Vector2 = side[1]
		var along := (b - a).normalized()
		var out := Vector2(along.y, -along.x) * band * 0.5
		var y := 0.006
		var q := [Vector3(a.x - out.x - along.x * band * 0.5, y, a.y - out.y - along.y * band * 0.5),
			Vector3(b.x - out.x + along.x * band * 0.5, y, b.y - out.y + along.y * band * 0.5),
			Vector3(b.x + out.x + along.x * band * 0.5, y, b.y + out.y + along.y * band * 0.5),
			Vector3(a.x + out.x - along.x * band * 0.5, y, a.y + out.y - along.y * band * 0.5)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(q[i])
	var m := MeshInstance3D.new()
	m.name = "PlayEdge"
	m.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = LINE_COLOUR
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

## "FRONT" on the floor at the north end, and an arrow pointing at it from the middle: the way a class faces
## to line up. The build's number (BuildInfo.plate) lies small just behind the arrow.
func _front_sign() -> void:
	# floor paint in the experience's text style (docs/text-guidelines.md, kind 8), read from the middle of the gym
	var l := TextBoard.floor_paint("FRONT", "", Config.GYM_L * 0.5, false).no_reveal()   # Ink paint: the gym floor is pale; seen from across the gym
	l.name = "FrontSign"
	l.position = Vector3(0, 0.008, -PlayArea.half(EDGE_INSET).y + 1.0)
	add_child(l)
	# which build this is, small on the floor just past the arrow's tail, read standing in the middle of the gym
	var plate := BuildInfo.plate()
	plate.rotation_degrees = Vector3(-90, 0, 0)
	plate.position = Vector3(0, 0.008, 0.75)
	add_child(plate)
	var arrow := MeshInstance3D.new()
	arrow.name = "FrontArrow"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(-0.35, 0.007, -0.6), Vector3(0.35, 0.007, -0.6), Vector3(0, 0.007, -1.4),
			Vector3(-0.1, 0.007, -0.6), Vector3(0.1, 0.007, 0.4), Vector3(0.1, 0.007, -0.6),
			Vector3(-0.1, 0.007, -0.6), Vector3(-0.1, 0.007, 0.4), Vector3(0.1, 0.007, 0.4)]:
		st.set_normal(Vector3.UP)
		st.add_vertex(v)
	arrow.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(LINE_COLOUR, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	arrow.material_override = mat
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arrow)

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m
