class_name JourneyExample
extends RefCounted
## A small Journey to look at and copy: a lobby, two scenes and a hallway between them that makes the student twice as
## small. It is off (Game.JOURNEY); `--journey` on the laptop turns it on to try. Its models are toys built in code, so
## it needs no art. A real game replaces this file with its own list and its plans (docs/journey.md).

const MEADOW := preload("res://scripts/game/example/meadow_plan.gd")
const TOY_TABLE := preload("res://scripts/game/example/toy_table_plan.gd")

static func setup() -> void:
	StudentLearning.path = "res://config/learning_example.json"   # what it teaches, for the class report (docs/student-report.md)
	ModelKit.makers["bird"] = bird
	ModelKit.makers["beetle"] = beetle
	ModelKit.makers["car"] = car
	ModelKit.makers["ball"] = func() -> Node3D: return _model([["Ball", _ball(0.06), Vector3(0, 0.06, 0), Color(0.86, 0.45, 0.35)]])
	ModelKit.makers["block"] = func() -> Node3D: return _model([["Block", _box(0.1, 0.1, 0.1), Vector3(0, 0.05, 0), Color(0.35, 0.55, 0.8)]])
	ModelKit.makers["battery"] = func() -> Node3D: return _model([["Battery", _rod(0.03, 0.12), Vector3(0, 0.06, 0), Color(0.3, 0.62, 0.45)]])
	ModelKit.makers["wheel"] = func() -> Node3D: return _model([["Wheel", _rod(0.05, 0.03, true), Vector3(0, 0.05, 0), Color(0.25, 0.25, 0.28)]])
	Journey.setup([
		{"id": "lobby", "title": "Lobby", "kind": "lobby", "scene": "lobby", "light": [[0.0, "day"]]},
		{"id": "meadow", "title": "The Meadow", "kind": "scene", "scene": "play", "plan": MEADOW, "light": [[0.0, "morning"]]},
		{"id": "tunnel", "title": "The Tunnel", "kind": "hall", "smaller": 2.0, "light": [[0.0, "morning"], [0.5, "cave"], [1.0, "shade"]]},
		{"id": "toys", "title": "The Toy Table", "kind": "scene", "scene": "wrap", "plan": TOY_TABLE, "light": [[0.0, "shade"]]},
	])

# ------------------------------------------------------------------ the toys
## Each thing's parts: [node name, mesh, where, colour, label, one fact, which way it moves when pulled apart]. The
## head faces +z. A real take-apart model is a GLB with a <name>.parts.json beside it (docs/journey.md).
static func bird() -> Node3D:
	var red := Color(0.8, 0.4, 0.33)
	return _model([
		["Body", _ball(0.07), Vector3(0, 0.07, 0), red, "Body", "The body holds the heart and lungs", [0, 0, 0]],
		["Beak", _box(0.025, 0.02, 0.05), Vector3(0, 0.08, 0.085), Color(0.95, 0.75, 0.3), "Beak", "The beak picks up food", [0, 0.02, 0.1]],
		["WingL", _box(0.13, 0.012, 0.07), Vector3(0.12, 0.09, 0), red.darkened(0.2), "Wing", "Wings push down on the air", [0.12, 0.02, 0]],
		["WingR", _box(0.13, 0.012, 0.07), Vector3(-0.12, 0.09, 0), red.darkened(0.2), "Wing", "Wings push down on the air", [-0.12, 0.02, 0]],
		["Tail", _box(0.05, 0.012, 0.08), Vector3(0, 0.07, -0.1), red.darkened(0.3), "Tail", "The tail helps it steer", [0, 0.02, -0.1]]])

static func beetle() -> Node3D:
	var green := Color(0.3, 0.55, 0.42)
	return _model([
		["Shell", _ball(0.06), Vector3(0, 0.06, 0), green, "Shell", "The hard shell covers its wings", [0, 0.09, 0]],
		["Head", _ball(0.03), Vector3(0, 0.05, 0.075), green.darkened(0.4), "Head", "Two feelers on the head smell and touch", [0, 0.02, 0.09]],
		["Legs", _box(0.14, 0.02, 0.07), Vector3(0, 0.01, 0), green.darkened(0.5), "Legs", "Every beetle has six legs", [0, -0.02, 0]]])

static func car() -> Node3D:
	return _model([
		["Body", _box(0.12, 0.07, 0.22), Vector3(0, 0.075, 0), Color(0.9, 0.65, 0.3), "Body", "The body holds it all together", [0, 0.1, 0]],
		["Front", _rod(0.035, 0.15, true), Vector3(0, 0.035, 0.07), Color(0.25, 0.25, 0.28), "Wheels", "Wheels turn on an axle", [0, 0, 0.08]],
		["Back", _rod(0.035, 0.15, true), Vector3(0, 0.035, -0.07), Color(0.25, 0.25, 0.28), "Wheels", "Wheels turn on an axle", [0, 0, -0.08]],
		["Motor", _box(0.05, 0.04, 0.06), Vector3(0, 0.06, 0), Color(0.6, 0.6, 0.65), "Motor", "The motor turns the back wheels", [0.12, 0, 0]]])

static func _model(rows: Array) -> Node3D:
	var root := Node3D.new()
	var parts := []
	for r: Array in rows:
		var m := MeshInstance3D.new()
		m.name = r[0]
		m.mesh = r[1]
		m.position = r[2]
		m.material_override = JourneyWorld.flat_mat(r[3])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		if r.size() > 4:
			parts.append({"node": r[0], "label": r[4], "info": r[5], "explode": r[6]})
	if not parts.is_empty():
		root.set_meta("parts", parts)
	return root

static func _box(x: float, y: float, z: float) -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b

static func _ball(r: float) -> Mesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 16
	s.rings = 8
	return s

static func _rod(r: float, length: float, across := false) -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = length
	c.radial_segments = 14
	c.rings = 1
	if not across:
		return c
	var st := SurfaceTool.new()   # lying along x, as an axle does
	st.append_from(c, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
	return st.commit()
