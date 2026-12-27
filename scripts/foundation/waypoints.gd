class_name Waypoints
extends Node3D
## "Go here" markers: a
## glowing ring on the floor, a marker bobbing gently over it and a short label, so a student can see across the gym
## where to walk next. Each headset's own view: a game puts up a marker from what its student should do (the class's
## state in Game.install_player), and the shared rules never hear about it.
##
##   Waypoints.go_here("well", Vector3(2, 0, -4), "Fill a bucket here")   a marker (the same id again moves it)
##   Waypoints.done("well")                                             greys it, so the student sees it is done
##   Waypoints.remove("well")                                           takes it away (Waypoints.remove_all(): all)
##
## Comfort: everything stands in the world (nothing follows the head), the bob is slow and small, and markers fade
## in and out over TextStyle's fade times. Keep a marker inside the play area (PlayArea.inside) so every student can
## reach it, and the label to a few words (docs/text-guidelines.md, kind 3).

const RING_R := 0.45            # metres
const MARK_UP := 1.9            # the marker's height over the floor: over the heads of a class around it
const BOB_M := 0.06             # how far it bobs, up and down
const BOB_S := 2.4              # seconds for one bob
const READ_AT := 4.0            # the label is read from a few steps away

## The one Waypoints of this headset (main.gd makes it).
static var inst: Waypoints

var _marks := {}                # id -> {"node", "label", "fade", "to", "done"}
var _t := 0.0

static func go_here(id: String, at: Vector3, label := "") -> void:
	if inst:
		inst.put(id, at, label)

static func done(id: String, on := true) -> void:
	if inst and inst._marks.has(id):
		inst._set_done(id, on)

static func remove(id: String) -> void:
	if inst and inst._marks.has(id):
		inst._marks[id].to = 0.0

static func remove_all() -> void:
	if inst:
		for id in inst._marks:
			inst._marks[id].to = 0.0

## Whether a marker is up (tests).
static func showing(id: String) -> bool:
	return inst != null and inst._marks.has(id) and float(inst._marks[id].to) > 0.0

func put(id: String, at: Vector3, label: String) -> void:
	var m: Dictionary = _marks.get(id, {})
	if m.is_empty():
		m = _make(id, label)
		_marks[id] = m
	var n: Node3D = m.node
	n.position = Vector3(at.x, 0.0, at.z)
	var tb: TextBoard = m.label
	if tb and label != "" and tb.title_text != label:
		tb.set_title(label)
	tb.visible = label != ""
	m.to = 1.0
	_set_done(id, false)

func _make(id: String, label: String) -> Dictionary:
	var n := Node3D.new()
	n.name = "Waypoint_" + id.validate_node_name()
	add_child(n)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = RING_R - 0.04
	tm.outer_radius = RING_R
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.15, 1)
	ring.position.y = 0.012
	ring.name = "Ring"
	n.add_child(ring)
	var mark := MeshInstance3D.new()
	var cm := CylinderMesh.new()   # a cone pointing down at the ring
	cm.top_radius = 0.13
	cm.bottom_radius = 0.0
	cm.height = 0.24
	cm.radial_segments = 4
	cm.rings = 1
	mark.mesh = cm
	mark.position.y = MARK_UP
	mark.name = "Marker"
	n.add_child(mark)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = TextStyle.ACCENT
	ring.material_override = mat
	mark.material_override = mat
	var tb := TextBoard.tag(label if label != "" else " ", READ_AT).no_reveal()   # a "go here" marker is seen from across the gym
	tb.turn_to_reader()   # upright, turned to the reader; never follows the head
	tb.position.y = MARK_UP + 0.35
	tb.visible = label != ""
	n.add_child(tb)
	return {"node": n, "label": tb, "mat": mat, "mark": mark, "fade": 0.0, "to": 1.0, "done": false}

func _set_done(id: String, on: bool) -> void:
	var m: Dictionary = _marks[id]
	m.done = on
	(m.label as TextBoard).set_done(on)
	var c: Color = TextStyle.MUTED if on else TextStyle.ACCENT
	(m.mat as StandardMaterial3D).albedo_color = Color(c, (m.mat as StandardMaterial3D).albedo_color.a)

func _process(delta: float) -> void:
	_t += delta
	var gone := []
	for id in _marks:
		var m: Dictionary = _marks[id]
		var step := delta / (TextStyle.FADE_IN if float(m.to) > float(m.fade) else TextStyle.FADE_OUT)
		m.fade = move_toward(float(m.fade), float(m.to), step)
		var a := float(m.fade)
		var mat: StandardMaterial3D = m.mat
		mat.albedo_color.a = a * (0.5 if bool(m.done) else 0.9)
		(m.label as TextBoard).fade(a if (m.label as TextBoard).title_text.strip_edges() != "" else 0.0)
		(m.mark as Node3D).position.y = MARK_UP + (0.0 if bool(m.done) else sin(_t * TAU / BOB_S) * BOB_M)
		(m.node as Node3D).visible = a > 0.001
		if a <= 0.0 and float(m.to) <= 0.0:
			gone.append(id)
	for id in gone:
		(_marks[id].node as Node).queue_free()
		_marks.erase(id)

func _exit_tree() -> void:
	if inst == self:
		inst = null
