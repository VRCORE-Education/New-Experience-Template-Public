class_name StandInGuide
extends Node3D
## A simple figure for a guide who has no model yet (Guides): rounded shapes, one colour each, with the clips a guide
## needs made here in code (breathing, looking round, talking, pointing, nodding, waving, clapping, cheering). Put a
## model in assets/guides/<who>/ and this is no longer used for them (docs/adding-your-art.md).
##
## Feet at the origin, facing +z, about 1.75 m tall. Six draws a figure: the still parts of each limb are joined into
## one mesh, coloured by vertex.

## who -> their clothes' colours and what they wear on their head.
const LOOKS := {
	"leader": {"top": Color(0.20, 0.33, 0.60), "legs": Color(0.13, 0.17, 0.28), "skin": Color(0.55, 0.36, 0.25), "hair": Color(0.12, 0.09, 0.08), "wear": "cap"},
	"scientist": {"top": Color(0.90, 0.93, 0.95), "legs": Color(0.17, 0.42, 0.47), "skin": Color(0.90, 0.70, 0.56), "hair": Color(0.35, 0.18, 0.10), "wear": "glasses"},
	"builder": {"top": Color(0.90, 0.55, 0.20), "legs": Color(0.24, 0.32, 0.45), "skin": Color(0.74, 0.52, 0.37), "hair": Color(0.20, 0.13, 0.09), "wear": "hard hat"},
}
const DARK := Color(0.10, 0.09, 0.10)
const SHOE := Color(0.16, 0.15, 0.17)

## The joints that turn, with where each sits on the one before it. ArmR is the figure's own right (-x, as it faces +z).
const JOINTS := {
	"Body": Vector3(0, 0, 0),
	"Body/Head": Vector3(0, 1.46, 0),
	"Body/ArmR": Vector3(-0.235, 1.36, 0),
	"Body/ArmR/Fore": Vector3(0, -0.27, 0),
	"Body/ArmL": Vector3(0.235, 1.36, 0),
	"Body/ArmL/Fore": Vector3(0, -0.27, 0),
}
## The pose at rest (degrees about x, y, z); a clip starts from this and says only what differs. A negative x turns an
## arm up and forward; on the right arm a negative z takes it out to the side, on the left a positive one.
const REST := {
	"Body": Vector3.ZERO, "Body/Head": Vector3.ZERO,
	"Body/ArmR": Vector3(0, 0, -9), "Body/ArmR/Fore": Vector3(-14, 0, 0),
	"Body/ArmL": Vector3(0, 0, 9), "Body/ArmL/Fore": Vector3(-14, 0, 0),
}
## clip -> [seconds, {joint: [[when 0 to 1, degrees], ...]}]. Each clip begins and ends at the same pose, so it can loop.
const CLIPS := {
	"idle_breathing": [4.0, {"Body": [[0.0, Vector3.ZERO], [0.5, Vector3(1.2, 0, 0)], [1.0, Vector3.ZERO]],
		"Body/ArmR": [[0.0, Vector3(0, 0, -9)], [0.5, Vector3(-1, 0, -11)], [1.0, Vector3(0, 0, -9)]],
		"Body/ArmL": [[0.0, Vector3(0, 0, 9)], [0.5, Vector3(-1, 0, 11)], [1.0, Vector3(0, 0, 9)]]}],
	"idle_look_around": [6.0, {"Body/Head": [[0.0, Vector3.ZERO], [0.2, Vector3(0, 32, 0)], [0.4, Vector3(0, 32, 0)], [0.65, Vector3(0, -32, 0)], [0.85, Vector3(0, -32, 0)], [1.0, Vector3.ZERO]]}],
	"talk": [3.2, {"Body/Head": [[0.0, Vector3.ZERO], [0.25, Vector3(5, 6, 0)], [0.5, Vector3(-2, 0, 0)], [0.75, Vector3(5, -6, 0)], [1.0, Vector3.ZERO]],
		"Body/ArmR": [[0.0, Vector3(-12, 0, -9)], [0.3, Vector3(-34, 0, -12)], [0.6, Vector3(-20, 0, -10)], [1.0, Vector3(-12, 0, -9)]],
		"Body/ArmR/Fore": [[0.0, Vector3(-60, 0, 0)], [0.3, Vector3(-82, 0, 0)], [0.6, Vector3(-58, 0, 0)], [1.0, Vector3(-60, 0, 0)]]}],
	"talk_explain": [3.2, {"Body/Head": [[0.0, Vector3.ZERO], [0.5, Vector3(6, 0, 0)], [1.0, Vector3.ZERO]],
		"Body/ArmR": [[0.0, REST_R], [0.3, Vector3(-30, 0, -24)], [0.7, Vector3(-34, 0, -16)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.3, Vector3(-72, 0, 0)], [0.7, Vector3(-64, 0, 0)], [1.0, REST_F]],
		"Body/ArmL": [[0.0, REST_L], [0.3, Vector3(-30, 0, 24)], [0.7, Vector3(-34, 0, 16)], [1.0, REST_L]],
		"Body/ArmL/Fore": [[0.0, REST_F], [0.3, Vector3(-72, 0, 0)], [0.7, Vector3(-64, 0, 0)], [1.0, REST_F]]}],
	"talk_question": [2.6, {"Body/Head": [[0.0, Vector3.ZERO], [0.3, Vector3(0, 0, 12)], [0.75, Vector3(0, 0, 12)], [1.0, Vector3.ZERO]],
		"Body/ArmR": [[0.0, REST_R], [0.3, Vector3(-18, 0, -34)], [0.75, Vector3(-18, 0, -34)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.3, Vector3(-78, 0, 0)], [0.75, Vector3(-78, 0, 0)], [1.0, REST_F]],
		"Body/ArmL": [[0.0, REST_L], [0.3, Vector3(-18, 0, 34)], [0.75, Vector3(-18, 0, 34)], [1.0, REST_L]],
		"Body/ArmL/Fore": [[0.0, REST_F], [0.3, Vector3(-78, 0, 0)], [0.75, Vector3(-78, 0, 0)], [1.0, REST_F]]}],
	"nod_yes": [1.6, {"Body/Head": [[0.0, Vector3.ZERO], [0.2, Vector3(18, 0, 0)], [0.4, Vector3(-4, 0, 0)], [0.6, Vector3(18, 0, 0)], [0.8, Vector3(-2, 0, 0)], [1.0, Vector3.ZERO]]}],
	"point": [2.4, {"Body/ArmR": [[0.0, REST_R], [0.25, Vector3(0, 0, -86)], [0.75, Vector3(0, 0, -86)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.25, Vector3.ZERO], [0.75, Vector3.ZERO], [1.0, REST_F]],
		"Body/Head": [[0.0, Vector3.ZERO], [0.25, Vector3(0, -38, 0)], [0.75, Vector3(0, -38, 0)], [1.0, Vector3.ZERO]]}],
	"point_forward": [2.4, {"Body/ArmR": [[0.0, REST_R], [0.25, Vector3(-86, 0, 0)], [0.75, Vector3(-86, 0, 0)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.25, Vector3.ZERO], [0.75, Vector3.ZERO], [1.0, REST_F]]}],
	"thumbs_up": [2.2, {"Body/ArmR": [[0.0, REST_R], [0.25, Vector3(-52, 0, -10)], [0.75, Vector3(-52, 0, -10)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.25, Vector3(-58, 0, 0)], [0.75, Vector3(-58, 0, 0)], [1.0, REST_F]],
		"Body/Head": [[0.0, Vector3.ZERO], [0.3, Vector3(8, 0, 0)], [0.5, Vector3.ZERO], [1.0, Vector3.ZERO]]}],
	"wave_both": [2.4, {"Body/ArmR": [[0.0, REST_R], [0.2, Vector3(0, 0, -150)], [0.4, Vector3(0, 0, -128)], [0.6, Vector3(0, 0, -152)], [0.8, Vector3(0, 0, -130)], [1.0, REST_R]],
		"Body/ArmL": [[0.0, REST_L], [0.2, Vector3(0, 0, 150)], [0.4, Vector3(0, 0, 128)], [0.6, Vector3(0, 0, 152)], [0.8, Vector3(0, 0, 130)], [1.0, REST_L]]}],
	"clap": [2.0, {"Body/ArmR": [[0.0, REST_R], [0.15, Vector3(-52, 0, -14)], [0.3, Vector3(-52, 0, 14)], [0.45, Vector3(-52, 0, -14)], [0.6, Vector3(-52, 0, 14)], [0.75, Vector3(-52, 0, -14)], [1.0, REST_R]],
		"Body/ArmR/Fore": [[0.0, REST_F], [0.15, Vector3(-44, 0, 0)], [0.8, Vector3(-44, 0, 0)], [1.0, REST_F]],
		"Body/ArmL": [[0.0, REST_L], [0.15, Vector3(-52, 0, 14)], [0.3, Vector3(-52, 0, -14)], [0.45, Vector3(-52, 0, 14)], [0.6, Vector3(-52, 0, -14)], [0.75, Vector3(-52, 0, 14)], [1.0, REST_L]],
		"Body/ArmL/Fore": [[0.0, REST_F], [0.15, Vector3(-44, 0, 0)], [0.8, Vector3(-44, 0, 0)], [1.0, REST_F]]}],
	"cheer": [2.0, {"Body/ArmR": [[0.0, REST_R], [0.2, Vector3(-20, 0, -160)], [0.8, Vector3(-20, 0, -160)], [1.0, REST_R]],
		"Body/ArmL": [[0.0, REST_L], [0.2, Vector3(-20, 0, 160)], [0.8, Vector3(-20, 0, 160)], [1.0, REST_L]],
		"Body/Head": [[0.0, Vector3.ZERO], [0.3, Vector3(-12, 0, 0)], [0.8, Vector3(-12, 0, 0)], [1.0, Vector3.ZERO]]}],
}
const REST_R := Vector3(0, 0, -9)
const REST_L := Vector3(0, 0, 9)
const REST_F := Vector3(-14, 0, 0)

static var _mat: StandardMaterial3D      # one for all three figures
static var _clips: AnimationLibrary

var anim: AnimationPlayer

## The figure for a guide, with its clips ready in `anim`.
static func make(who: String) -> StandInGuide:
	var g := StandInGuide.new()
	g.name = "StandIn"
	var look: Dictionary = LOOKS.get(who, LOOKS["leader"])
	for path: String in JOINTS:
		var mi := MeshInstance3D.new()
		mi.name = path.get_file()
		mi.position = JOINTS[path]
		mi.mesh = _mesh(path, look)
		mi.material_override = _material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var up := path.get_base_dir()
		(g if up == "" else g.get_node(up)).add_child(mi)
	g.anim = AnimationPlayer.new()
	g.add_child(g.anim)
	g.anim.root_node = NodePath("..")
	g.anim.add_animation_library("", _library())
	return g

static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		_mat.roughness = 1.0
	return _mat

static func _library() -> AnimationLibrary:
	if _clips == null:
		_clips = AnimationLibrary.new()
		for clip: String in CLIPS:
			var seconds: float = CLIPS[clip][0]
			var moves: Dictionary = CLIPS[clip][1]
			var a := Animation.new()
			a.length = seconds
			for path: String in JOINTS:      # every joint in every clip, so one clip blends cleanly into the next
				var t := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(t, NodePath(path))
				for key: Array in moves.get(path, [[0.0, REST[path]]]):
					var deg: Vector3 = key[1]
					a.rotation_track_insert_key(t, float(key[0]) * seconds, Quaternion.from_euler(deg * (PI / 180.0)))
			_clips.add_animation(clip, a)
	return _clips

# ------------------------------------------------------------------ the shapes

static func _mesh(path: String, look: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Color = look.top
	var skin: Color = look.skin
	match path:
		"Body":
			for side: float in [-1.0, 1.0]:
				_add(st, _pill(0.085, 0.86), look.legs, Vector3(0.1 * side, 0.47, 0))
				_add(st, _ball(0.09), SHOE, Vector3(0.1 * side, 0.055, 0.045), Vector3(0.95, 0.6, 1.6))
			_add(st, _pill(0.19, 0.66), top, Vector3(0, 1.12, 0), Vector3(1.08, 1.0, 0.72))
			_add(st, _ball(0.18), look.legs, Vector3(0, 0.86, 0), Vector3(1.05, 0.62, 0.78))
			_add(st, _pill(0.06, 0.2), skin, Vector3(0, 1.45, 0))
			_add(st, _box(Vector3(0.012, 0.42, 0.01)), look.legs, Vector3(0, 1.17, 0.137))
		"Body/Head":
			_add(st, _ball(0.125), skin, Vector3(0, 0.13, 0), Vector3(0.94, 1.12, 0.98))
			for side: float in [-1.0, 1.0]:
				_add(st, _ball(0.017), DARK, Vector3(0.043 * side, 0.145, 0.112), Vector3(1.0, 1.25, 0.6))
				_add(st, _ball(0.026), skin, Vector3(0.118 * side, 0.125, 0.0), Vector3(0.6, 1.1, 0.9))
			_add(st, _ball(0.02), skin, Vector3(0, 0.112, 0.124))
			for k in range(-3, 4):   # a smile
				var x := 0.009 * k
				_add(st, _ball(0.0065), Color(0.50, 0.24, 0.21), Vector3(x, 0.062 + 10.0 * x * x, 0.107 - 4.0 * x * x))
			_add(st, _ball(0.135), look.hair, Vector3(0, 0.168, -0.028), Vector3(0.98, 1.0, 0.92))
			_wear(st, str(look.wear))
		"Body/ArmR", "Body/ArmL":
			_add(st, _pill(0.062, 0.36), top, Vector3(0, -0.13, 0))
		_:
			_add(st, _pill(0.052, 0.3), top, Vector3(0, -0.11, 0))
			_add(st, _ball(0.058), skin, Vector3(0, -0.29, 0), Vector3(0.8, 1.15, 1.0))
	return st.commit()

static func _wear(st: SurfaceTool, what: String) -> void:
	match what:
		"cap":
			_add(st, _ball(0.142), Color(0.15, 0.24, 0.46), Vector3(0, 0.205, -0.012), Vector3(1.0, 0.72, 1.0))
			_add(st, _ball(0.1), Color(0.10, 0.16, 0.32), Vector3(0, 0.2, 0.125), Vector3(1.0, 0.12, 0.95))
		"hard hat":
			_add(st, _ball(0.15), Color(0.97, 0.78, 0.25), Vector3(0, 0.228, -0.016), Vector3(1.0, 0.75, 1.0))
			_add(st, _ball(0.175), Color(0.97, 0.78, 0.25), Vector3(0, 0.222, 0.004), Vector3(0.98, 0.09, 1.08))
		"glasses":
			for side: float in [-1.0, 1.0]:
				var ring := TorusMesh.new()
				ring.inner_radius = 0.027
				ring.outer_radius = 0.035
				ring.rings = 12
				ring.ring_segments = 6
				_add(st, ring, Color(0.16, 0.55, 0.60), Vector3(0.043 * side, 0.145, 0.125), Vector3.ONE, Vector3(90, 0, 0))
			_add(st, _box(Vector3(0.022, 0.008, 0.008)), Color(0.16, 0.55, 0.60), Vector3(0, 0.148, 0.128))
			_add(st, _ball(0.07), Color(0.35, 0.18, 0.10), Vector3(0, 0.24, -0.13))   # hair tied up behind

static func _pill(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 12
	m.rings = 3
	return m

static func _ball(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 14
	m.rings = 8
	return m

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

## One shape joined into the mesh being built, in one colour.
static func _add(st: SurfaceTool, shape: PrimitiveMesh, colour: Color, at: Vector3, stretch := Vector3.ONE, turn := Vector3.ZERO) -> void:
	var parts := shape.get_mesh_arrays()
	var points: PackedVector3Array = parts[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = parts[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = parts[Mesh.ARRAY_INDEX]
	var basis := Basis.from_euler(turn * (PI / 180.0)).scaled(stretch)
	var turned := basis.inverse().transposed()
	st.set_color(colour)
	for i in order:
		st.set_normal((turned * normals[i]).normalized())
		st.add_vertex(basis * points[i] + at)
