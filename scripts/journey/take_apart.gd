class_name TakeApart
extends Node3D
## A take-apart set a student can pull apart with two hands (outside parts only). Built from one
## take-apart model (a GLB with one node per part) and its parts file (<name>.parts.json: each
## part's label, one fact and how far it moves when pulled apart). Animals, flowers, machines, a cell: anything with
## parts worth a look.
##
##   var ta := TakeApart.make("res://assets/models/frog_parts.glb")
##   ta.spread = 1.0                     # 0 together, 1 pulled apart (parts at their explode offsets)
##   var i := ta.part_near(hand_pos)      # the part a hand touches, or -1; ta.parts[i].label, .info
##   ta.show_labels(true)                # a small tag over each kind of part while pulled apart
##
## Each headset's own: nothing here goes near the shared rules.

const SPREAD_K := 1.6   # the parts file's explode offsets are small: pull them this much further, to be seen clearly

var model: Node3D
var parts: Array = []   # [{node, rest: Vector3, explode: Vector3, label, info, group}]
var set_name_ := ""
var title := ""
var spread := 0.0:
	set(v):
		spread = clampf(v, 0.0, 1.0)
		_place()
var _tags: Array = []
## The parts that make a bendy body, head end first (the parts file's "chain": the anaconda), as indices into parts.
var chain: Array[int] = []
var _bent := false
var _following := false
var _labels_on := false

static func make(path: String) -> TakeApart:
	var node := ModelKit.load_any(path)
	if node == null:
		return null
	var ta := TakeApart.new()
	ta.name = "TakeApart"
	ta.model = node
	ta.add_child(node)
	var info := ModelKit.parts_of(path, node)
	ta.title = str(info.get("label", ""))
	ta.set_name_ = str(info.get("set", path.get_file().get_basename()))
	for p in info.get("parts", info.get("pieces", [])):
		var nd := node.find_child(str(p.get("node", "")), true, false) as Node3D
		if nd == null:
			continue
		var ex: Array = p.get("explode", [0, 0, 0])
		ta.parts.append({"node": nd, "rest": nd.position, "explode": Vector3(float(ex[0]), float(ex[1]), float(ex[2])) * SPREAD_K,
			"label": str(p.get("label", "")), "info": str(p.get("info", "")), "group": str(p.get("group", p.get("label", "")))})
	var ch: Dictionary = info.get("chain", {})
	for n in ch.get("nodes", []):
		for i in ta.parts.size():
			if (ta.parts[i].node as Node3D).name == str(n):
				ta.chain.append(i)
	return ta

## Bends a chain body side to side in a wave that runs from the head to the tail, as a snake swims and crawls: the
## front stays steady and the swing grows toward the tail. t is the class clock (seconds). Only while the set is
## together; pulled apart, every part goes back to straight.
func wave(t: float, amp := 0.32, per_part := 0.75, speed := 3.0) -> void:
	if chain.size() < 3 or spread > 0.005:
		if _bent:
			_bent = false
			_following = false
			for p in parts:
				(p.node as Node3D).transform = Transform3D(Basis(), p.rest)
			_place()
		return
	if _following:
		_following = false
		for p in parts:
			(p.node as Node3D).transform = Transform3D(Basis(), p.rest)
	_bent = true
	var n := chain.size()
	var prev_pos: Vector3 = parts[chain[0]].rest
	var prev_turn := 0.0
	for j in range(1, n):
		var turn := amp * (float(j) / float(n - 1)) * sin(speed * t - per_part * float(j))
		var d: Vector3 = (parts[chain[j]].rest as Vector3) - (parts[chain[j - 1]].rest as Vector3)
		var nd: Node3D = parts[chain[j]].node
		var pos := prev_pos + d.rotated(Vector3.UP, prev_turn)
		nd.position = pos
		nd.rotation = Vector3(0, turn, 0)
		prev_pos = pos
		prev_turn = turn

## Lays a chain body along its path, as a real snake moves: every joint follows the head along the same track, so at
## a turn the body curves round after it instead of the whole snake spinning on the spot. at(s)
## gives the path's point (gym frame) s metres along it; head_s is where the model's origin is on it now; ws is the
## set's size in the world. Each joint is eased toward its spot (blend, 0 to 1), so coming off the hand or out of a
## float the body settles onto the path smoothly. Only while the set is together.
func follow(at: Callable, head_s: float, ws: float, blend := 1.0) -> void:
	if chain.size() < 3 or spread > 0.005:
		wave(0.0)
		return
	_bent = true
	_following = true
	var inv := model.global_transform.affine_inverse()
	var lift := Vector3(0, model.position.y * ws, 0)
	var seg := absf(float((parts[chain[0]].rest as Vector3).z) - float((parts[chain[1]].rest as Vector3).z)) * ws
	var first := Transform3D.IDENTITY
	for k in chain.size():
		var rest: Vector3 = parts[chain[k]].rest
		var s := head_s + (rest.z + model.position.z) * ws
		var p: Vector3 = (at.call(s) as Transform3D).origin
		var behind: Vector3 = (at.call(s - seg) as Transform3D).origin
		var dir := p - behind
		if dir.length() < 0.0001:
			dir = (at.call(s) as Transform3D).basis.z
		var b := Basis.looking_at(-dir.normalized(), Vector3.UP).scaled(Vector3.ONE * ws)
		var want := inv * Transform3D(b, p + lift)
		var nd: Node3D = parts[chain[k]].node
		nd.transform = nd.transform.interpolate_with(want, blend) if blend < 1.0 else want
		if k == 0:
			first = nd.transform
	# the head, jaw and tongue ride on the first joint
	var r0: Vector3 = parts[chain[0]].rest
	for i in parts.size():
		if i in chain:
			continue
		(parts[i].node as Node3D).transform = first * Transform3D(Basis(), (parts[i].rest as Vector3) - r0)

func _place() -> void:
	for p in parts:
		var nd: Node3D = p.node
		if is_instance_valid(nd):
			nd.position = (p.rest as Vector3) + (p.explode as Vector3) * spread
	if _labels_on:
		_place_tags()

## The part (index) whose middle is nearest a point within `reach` metres, or -1. Only parts still shown count.
func part_near(at: Vector3, reach := 0.08) -> int:
	var best := -1
	var best_d := reach
	for i in parts.size():
		var nd: Node3D = parts[i].node
		if not is_instance_valid(nd) or not nd.visible:
			continue
		var d := _middle(nd).distance_to(at)
		if d < best_d:
			best = i
			best_d = d
	return best

## The middle of a part in the world (its meshes' boxes).
func _middle(nd: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in ModelKit.meshes(nd):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.get_center() if not first else nd.global_position

func part_middle(i: int) -> Vector3:
	return _middle(parts[i].node)

## A small tag over each kind of part (one per group), on while pulled apart.
func show_labels(on: bool) -> void:
	if on == _labels_on:
		return
	_labels_on = on
	for t in _tags:
		if is_instance_valid(t):
			t.queue_free()
	_tags = []
	if not on:
		return
	# one tag per kind of part, over the middle one of its kind (a snake's body tag over its middle, not its neck)
	var groups := {}
	var order: Array = []
	for i in parts.size():
		var g: String = parts[i].group
		if not groups.has(g):
			groups[g] = []
			order.append(g)
		groups[g].append(i)
	for g in order:
		var members: Array = groups[g]
		var pi: int = members[members.size() / 2]
		var p: Dictionary = parts[pi]
		var tag := TextBoard.tag(_short(str(p.label)), 0.9)
		tag.set_meta("part", pi)
		tag.top_level = true   # its own size, whatever size the set is shown at
		tag.turn_to_reader()
		add_child(tag)
		_tags.append(tag)
	_place_tags()

## Labels like "Eye (left)" read as "Eye" on the tag (the fact says which).
static func _short(label: String) -> String:
	var i := label.find(" (")
	return label.substr(0, i) if i > 0 else label

## Each tag sits just over its part. Where parts lie close together (a snake's head, jaw and tongue), tags that would
## cover each other are stacked upward instead, each with a thin line down to its own part, so every word can be read
## (the snake's labels clipped into each other).
const TAG_GAP := 0.035
func _place_tags() -> void:
	var placed: Array = []   # [position, size]
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for t in _tags:
		if not is_instance_valid(t):
			continue
		var p: Dictionary = parts[int(t.get_meta("part"))]
		var nd: Node3D = p.node
		if not is_instance_valid(nd):
			continue
		var mid := _middle(nd)
		var at := mid + Vector3(0, 0.05, 0)
		var size := (t as TextBoard).board_size()
		var guard := 0
		while guard < 40 and _covers(cam, at, size, placed):
			at.y += 0.02
			guard += 1
		(t as Node3D).global_position = at
		placed.append([at, size])
		_leader(t, mid, at)

## Whether a tag at `at` would cover one already placed, as the reader sees them (on their screen), or by plain
## distance when there is no camera.
func _covers(cam: Camera3D, at: Vector3, size: Vector2, placed: Array) -> bool:
	for q in placed:
		var qp: Vector3 = q[0]
		var qs: Vector2 = q[1]
		if cam and not cam.is_position_behind(at) and not cam.is_position_behind(qp):
			var a := _on_screen(cam, at, size)
			var b := _on_screen(cam, qp, qs)
			var pad := 0.15 * minf(a.size.y, b.size.y)
			if a.grow(pad).intersects(b):
				return true
		else:
			var flat := Vector2(at.x - qp.x, at.z - qp.z).length()
			if flat < (size.x + qs.x) * 0.5 + TAG_GAP and absf(at.y - qp.y) < (size.y + qs.y) * 0.55 + TAG_GAP:
				return true
	return false

static func _on_screen(cam: Camera3D, at: Vector3, size: Vector2) -> Rect2:
	var right := cam.global_transform.basis.x
	var c := cam.unproject_position(at)
	var hx := absf(cam.unproject_position(at + right * size.x * 0.5).x - c.x)
	var hy := absf(cam.unproject_position(at + Vector3.UP * size.y * 0.5).y - c.y)
	return Rect2(c - Vector2(hx, hy), Vector2(hx, hy) * 2.0)

## A thin line from a raised tag down to its part (hidden while the tag sits right over it).
func _leader(t: Node3D, from: Vector3, to: Vector3) -> void:
	var ln: MeshInstance3D = t.get_meta("leader") if t.has_meta("leader") else null
	var length := to.y - from.y - 0.04
	if ln == null:
		if length < 0.04:
			return
		ln = MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0015
		c.bottom_radius = 0.0015
		c.height = 1.0
		c.radial_segments = 4
		c.rings = 1
		ln.mesh = c
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1, 1, 1, 0.85)
		ln.material_override = m
		ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ln.top_level = true
		add_child(ln)
		t.set_meta("leader", ln)
		t.tree_exiting.connect(ln.queue_free)
	ln.visible = length >= 0.04
	if ln.visible:
		ln.global_transform = Transform3D(Basis().scaled(Vector3(1, length, 1)), Vector3(to.x, from.y + 0.02 + length * 0.5, to.z))

func _process(_delta: float) -> void:
	if _labels_on:
		_place_tags()

## Hide or show one part (a part carried away to its job).
func set_part_shown(i: int, on: bool) -> void:
	if i >= 0 and i < parts.size():
		(parts[i].node as Node3D).visible = on
