class_name JourneyWorld
extends Node3D
## A Journey scene's scenery, on every machine with a screen. Built straight from the scene's plan it is a plain room:
## a floor, a table under each station with its sign and slots, a stand under each piece, the way out and the way in.
## That is enough to play a scene through before any art is made. A game's scene extends this, keeps what suits it and
## swaps the rest:
##
##   func build() -> void:
##       super.build()                                       # or build your own from the makers below
##       put(self, TREE, ScenePlan.fp(2, 14), 30.0)     # any prefab's path
##   func make_table(at, size) -> Node3D: return fit(LOG, at, size)      # a real piece in place of the plain box
##
## Only scenery: each student's own movers and pieces are their SceneKit's. Every piece's triangles are counted
## (`triangles`) for the headset's budget.

const STEP_IN := 0.3       # how far inside the wall the way in stands

var place := -1
var plan: ScenePlan
var gym: GymWorld
var triangles := 0
var door_glow: MeshInstance3D
var door_at := Vector3.ZERO
var station_signs := {}    # station id -> its sign (TextBoard); the student's kit keeps its words up to date
var ground_c := Color(0.42, 0.45, 0.36)
var wood_c := Color(0.55, 0.4, 0.26)
var stone_c := Color(0.62, 0.6, 0.56)

func setup(w: int, g: GymWorld) -> void:
	place = w
	gym = g
	plan = Journey.plan_of(w)
	name = "Place_" + str(Journey.row(w).get("id", w))

## Called once, in the tree, while the game loads.
func build() -> void:
	ground(Vector2(60, 70), ground_c)
	if plan == null:
		return
	for id in plan.stations():
		station(str(id))
	for sd: Array in plan.has_list("SOLIDS", []):
		make_solid(sd)
	for k in plan.spots():
		var s: Array = plan.spots()[k]
		if float(s[2]) > 0.05:
			make_stand(ScenePlan.fp(float(s[0]), float(s[1])), float(s[2]))
	if Journey.valid(place + 1):
		way_out()
	if Journey.is_hall(place - 1) or Journey.is_scene(place - 1):
		var m := ScenePlan.middle(plan.way_back())
		make_doorway(ScenePlan.fp(m.x, STEP_IN), "Back to " + Journey.title(place - 1))

# ------------------------------------------------------------------ the pieces a plan needs (override to dress them)
## A station's table, its slots, the words on it and its sign.
func station(id: String) -> void:
	var st: Dictionary = plan.stations()[id]
	var top := float(st.get("top", 0.0))
	var r: Array = st.get("rect", [])
	var at := Vector3.ZERO
	if not r.is_empty():
		var m := ScenePlan.middle(r)
		at = ScenePlan.fp(m.x, m.y)
		if top > 0.05:
			make_table(at, Vector3(float(r[1]) - float(r[0]), top, float(r[3]) - float(r[2])))
	for sid in st.get("slots", {}):
		var s: Array = plan.slots()[sid]
		make_slot(s[0], float(s[1]))
	for i in plan.jobs().size():
		if str(plan.jobs()[i].station) == id:
			make_slot(plan.job_slot(i), SceneKit.JOB_R)
			flat_word(plan.job_slot(i) + Vector3(0, 0.012, SceneKit.JOB_R + 0.07), str(plan.jobs()[i].text))
	var words: Dictionary = st.get("words", {})
	for sid in words:
		flat_word((plan.slots()[sid][0] as Vector3) + Vector3(0, 0.012, float(plan.slots()[sid][1]) + 0.07), str(words[sid]))
	var sign_at: Vector3 = ScenePlan.fp(st.sign[0], st.sign[1], st.sign[2]) if st.has("sign") else at + Vector3(0, top + 0.75, 0)
	station_sign(id, sign_at, str(st.get("first", "")))

## A table (or log, or counter) whose top is flat at size.y, standing at `at`.
func make_table(at: Vector3, size: Vector3) -> Node3D:
	return box(at + Vector3(0, size.y * 0.5, 0), size, wood_c)

## Anything else solid in the plan (SOLIDS): a plain block or post until the game gives it a real shape.
func make_solid(sd: Array) -> Node3D:
	var top := float(sd[-1])
	if sd[0] == "rect":
		var m := ScenePlan.middle(sd.slice(1, 5))
		return box(ScenePlan.fp(m.x, m.y, top * 0.5), Vector3(float(sd[2]) - float(sd[1]), top, float(sd[4]) - float(sd[3])), stone_c)
	return post(ScenePlan.fp(float(sd[1]), float(sd[2])), float(sd[3]), top, stone_c)

## The stand a piece waits on, its top `top` metres up.
func make_stand(at: Vector3, top: float) -> Node3D:
	return post(at, ScenePlan.STAND_R, top, wood_c)

## A spot a piece clicks into: a pale disc.
func make_slot(at: Vector3, r: float) -> Node3D:
	return post(at, r, 0.006, Color(0.93, 0.9, 0.82))

## A doorway a student walks through, 1.6 m wide, with a sign over it.
func make_doorway(at: Vector3, words: String, yaw := 0.0) -> Node3D:
	var d := Node3D.new()
	d.position = at
	d.rotation.y = yaw
	d.name = "Doorway"
	d.set_meta("ok_overhead", true)   # tools/journey_check.gd: meant to be at head height
	add_child(d)
	for x in [-0.9, 0.9]:
		post(Vector3(x, 0, 0), 0.1, 2.3, stone_c, d)
	box(Vector3(0, 2.4, 0), Vector3(2.1, 0.2, 0.24), stone_c, d)
	var t := TextBoard.tag(words, 3.0)
	t.turn_to_reader()
	t.position = Vector3(0, 2.75, 0)
	d.add_child(t)
	return d

## The way on, at the far edge of the plan's DOOR: gold light fills it once a student's first jobs are done (gold means
## go; no floor arrows).
func way_out() -> void:
	var r := plan.door()
	door_at = ScenePlan.fp((float(r[0]) + float(r[1])) * 0.5, float(r[3]), 1.1)
	make_doorway(Vector3(door_at.x, 0, door_at.z), "To " + Journey.title(place + 1))
	glow(door_at, Vector2(1.6, 2.2), 0.0)

# ------------------------------------------------------------------ makers
## Places a model (ModelKit path: a bought pack's prefab, the game's own GLB) and counts its triangles.
func put(parent: Node, path: String, at: Vector3, yaw_deg := 0.0, s: Variant = 1.0) -> Node3D:
	var n := ModelKit.load_any(path)
	if n == null:
		push_warning("[journey] missing piece " + path)
		return null
	n.position = at
	n.rotation.y = deg_to_rad(yaw_deg)
	n.scale = s if s is Vector3 else Vector3.ONE * float(s)
	parent.add_child(n)
	for mi: MeshInstance3D in ModelKit.meshes(n):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh:
			triangles += mi.mesh.get_faces().size() / 3
	return n

## Places a model stretched to fill `size` (x across, y up from the floor, z along), turned yaw degrees.
func fit(path: String, at: Vector3, size: Vector3, yaw := 0.0) -> Node3D:
	var n := put(self, path, at)
	if n == null:
		return null
	var b := ModelKit.local_box(n)
	n.scale = Vector3(size.x / maxf(b.size.x, 0.01), size.y / maxf(b.end.y, 0.01), size.z / maxf(b.size.z, 0.01))
	n.rotation.y = deg_to_rad(yaw)
	n.position = at - n.basis * Vector3(b.get_center().x, 0, b.get_center().z)
	return n

static func flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m

func shape(mesh: PrimitiveMesh, at: Vector3, c: Color, parent: Node = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = flat_mat(c)
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(m)
	triangles += mesh.get_faces().size() / 3
	return m

func box(middle: Vector3, size: Vector3, c: Color, parent: Node = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return shape(b, middle, c, parent)

func post(foot: Vector3, r: float, h: float, c: Color, parent: Node = null) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 16
	m.rings = 1
	return shape(m, foot + Vector3(0, h * 0.5, 0), c, parent)

func ground(size: Vector2, c: Color) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = size
	var g := shape(pm, Vector3(0, -0.01, 0), c)
	g.name = "Ground"
	return g

## A station's sign: what to do next there, then that it is done. The words come from the student's own kit
## (SceneKit.station_words), which writes them as things happen (clear next steps and a finish).
func station_sign(id: String, at: Vector3, words: String) -> TextBoard:
	var b := TextBoard.tag(words, 1.5)
	b.turn_to_reader()
	b.position = at
	add_child(b)
	station_signs[id] = b
	return b

## Words lying flat on a station's top, read from the south.
func flat_word(at: Vector3, text: String) -> TextBoard:
	var w := TextBoard.tag(text, 0.8)
	w.position = at
	w.rotation.x = -PI * 0.5
	add_child(w)
	return w

## The soft gold light that fills a way out.
func glow(at: Vector3, size: Vector2, yaw := 0.0) -> void:
	var q := QuadMesh.new()
	q.size = size
	door_glow = shape(q, at, Color.WHITE)
	door_glow.name = "DoorGlow"
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/journey/door_glow.gdshader")
	door_glow.material_override = sm
	door_glow.rotation.y = yaw
	door_glow.visible = false

func set_door(open: bool) -> void:
	if door_glow:
		door_glow.visible = open

## A distant row of flat cut-out pictures (trees, houses, hills) that turn to face where the student stands, hundreds
## in one draw call. Real trees out there cost River's Edge half its triangles. picture: a 2 x 2 sheet of cut-outs;
## heights: how tall each of the four stands, in metres. from: metres past the gym's walls (15 or more, so nobody
## sees one turn). bands: rows. big: times life size, for a scene whose student is small or large.
func far_cards(picture: String, heights: Array, from := 15.0, bands := 5, big := 1.0, shade := Color(1, 1, 1), floor_y := 0.0) -> MultiMeshInstance3D:
	if not ResourceLoader.exists(picture) or heights.size() < 4:
		return null
	var r := RandomNumberGenerator.new()
	r.seed = 4177
	var spots: Array[Vector2] = []   # gym x and z
	for band in bands:
		var d := from + float(band) * 5.5 * big
		var gap := (3.0 + float(band) * 0.6) * big
		var half := Vector2(6.0 + d, 9.0 + d)
		for side in 4:
			var along := half.x if side < 2 else half.y
			var out := half.y if side < 2 else half.x
			var at := -along
			while at < along:
				var a := at + r.randf_range(-0.3, 0.3) * gap
				var o := (out + r.randf_range(-0.35, 0.35) * 5.5 * big) * (1.0 if side % 2 == 0 else -1.0)
				spots.append(Vector2(a, o) if side < 2 else Vector2(o, a))
				at += gap * r.randf_range(0.8, 1.2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [0, 1, 2, 0, 2, 3]:
		var c: Vector2 = [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(-0.5, 1)][k]
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(c.x + 0.5, 1.0 - c.y))
		st.add_vertex(Vector3(c.x, c.y, 0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = spots.size()
	for i in spots.size():
		var cell := r.randi_range(0, 3)
		var h := float(heights[cell]) * r.randf_range(0.85, 1.4) * big
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(h, h, h)), Vector3(spots[i].x, floor_y - h * 0.06, spots[i].y)))
		var v := r.randf_range(0.82, 1.04)
		mm.set_instance_color(i, Color(v * shade.r, v * shade.g, v * shade.b))
		mm.set_instance_custom_data(i, Color(float(cell), 1.0 if r.randf() < 0.5 else -1.0, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.name = "FarCards"
	mi.multimesh = mm
	var reach := from + float(bands) * 5.5 * big + 40.0 * big
	mi.custom_aabb = AABB(Vector3(-reach, -10, -reach), Vector3(reach * 2.0, 10.0 + 40.0 * big, reach * 2.0))   # the cards turn: a wide box
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/journey/far_card.gdshader")
	mat.set_shader_parameter("atlas", load(picture))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	triangles += spots.size() * 2
	return mi
