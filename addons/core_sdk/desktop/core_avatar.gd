class_name CoreAvatar
extends Node3D
## A simple stand-in body: head, torso, legs and hands, animated from a head pose and two hand
## positions, the same data a headset sends. Used for the laptop player's own body in desktop
## test mode and for other players (real or simulated) drawn by CorePeers.
##
## It is deliberately about as heavy as a real game avatar (8 meshes, per-frame bone-free
## animation), so a crowd of them costs the laptop and the predicted headset frame time a
## realistic amount. Games with their own avatars don't need it.

const SKIN := Color(0.93, 0.76, 0.62)

## World-space inputs, set every frame (or as often as presence arrives).
var head_pos := Vector3(0, 1.6, 0)
var head_yaw := 0.0      # radians, Godot convention (0 = looking down -z, counter-clockwise)
var head_pitch := 0.0    # radians, positive = looking up
var left_hand = null     # Vector3 or null (no hand data: the hand hangs at the side)
var right_hand = null
## Smoothing: presence arrives at 10-20 Hz, so ease toward it instead of snapping.
var smooth := 12.0
var show_head := true

var _head: Node3D
var _torso: Node3D
var _legs: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _hips := Vector3.ZERO
var _body_yaw := 0.0
var _phase := 0.0
var _speed := 0.0
var _cur_head := Vector3(0, 1.6, 0)
var _cur_hands := [Vector3.ZERO, Vector3.ZERO]
var _first := true


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m


func setup(color: Color, layer := 1) -> CoreAvatar:
	var skin := _mat(SKIN)
	var cloth := _mat(color)
	var dark := _mat(color.darkened(0.45))
	_torso = _part(_capsule(0.17, 0.62), cloth, layer)
	_head = _part(_sphere(0.115), skin, layer)
	var nose := MeshInstance3D.new()   # shows which way the head faces
	var nb := BoxMesh.new()
	nb.size = Vector3(0.05, 0.04, 0.05)
	nose.mesh = nb
	nose.material_override = cloth
	nose.position = Vector3(0, 0.0, -0.11)
	nose.layers = layer
	_head.add_child(nose)
	for i in 2:
		_legs.append(_part(_capsule(0.07, 0.78), dark, layer))
		var h := _part(_sphere(0.05), skin, layer)
		_hands.append(h)
	return self


func _part(mesh: Mesh, mat: Material, layer: int) -> Node3D:
	var pivot := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	add_child(pivot)
	return pivot


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 10
	c.rings = 3
	return c


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return s


func set_pose(head: Vector3, yaw: float, pitch: float, lh = null, rh = null) -> void:
	head_pos = head
	head_yaw = yaw
	head_pitch = pitch
	left_hand = lh
	right_hand = rh


func _process(delta: float) -> void:
	var k := 1.0 - exp(-smooth * delta)
	if _first:
		k = 1.0
		_first = false
	var prev := _cur_head
	_cur_head = _cur_head.lerp(head_pos, k)
	var v := (_cur_head - prev) / maxf(delta, 0.0001)
	v.y = 0.0
	_speed = lerpf(_speed, v.length(), 1.0 - exp(-8.0 * delta))

	# The body follows the head's yaw lazily, the way a person turns their head before their feet.
	var diff := wrapf(head_yaw - _body_yaw, -PI, PI)
	if absf(diff) > 0.9 or _speed > 0.3:
		_body_yaw += diff * minf(1.0, 4.0 * delta)
	var body := Basis(Vector3.UP, _body_yaw)

	# Hips sit under the head, a little behind it when leaning to look down.
	var height := maxf(_cur_head.y, 0.9)
	_hips = Vector3(_cur_head.x, height * 0.53, _cur_head.z) + body * Vector3(0, 0, 0.04)
	_phase += delta * clampf(_speed, 0.0, 3.0) * 5.5
	var bob := absf(sin(_phase)) * 0.03 * clampf(_speed, 0.0, 1.0)

	var neck := Vector3(_cur_head.x, height - 0.16, _cur_head.z) + body * Vector3(0, 0, 0.03)
	_place_between(_torso, _hips + Vector3(0, bob, 0), neck + Vector3(0, bob, 0))
	_head.global_transform = Transform3D(Basis.from_euler(Vector3(head_pitch, head_yaw, 0)), _cur_head)
	_head.visible = show_head

	# Legs: swing forward and back with the walk, feet on the floor.
	var swing := sin(_phase) * 0.28 * clampf(_speed / 1.2, 0.0, 1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hip := _hips + body * Vector3(side * 0.09, 0, 0)
		var foot := Vector3(hip.x, 0.04 + maxf(0.0, -sin(_phase + PI * i)) * 0.06 * clampf(_speed, 0.0, 1.0), hip.z) + body * Vector3(0, 0, -swing * side)
		_place_between(_legs[i], foot, hip)

	# Hands: tracked if we have data, else hanging at the sides with a little swing.
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var want = left_hand if i == 0 else right_hand
		if want == null:
			want = _hips + body * Vector3(side * 0.24, -0.05, swing * side * 0.6)
		_cur_hands[i] = want if k >= 1.0 else _cur_hands[i].lerp(want, k)
		_hands[i].global_position = _cur_hands[i]


# Stretch a part (whose mesh is centred on its pivot, along y) between two points.
func _place_between(n: Node3D, a: Vector3, b: Vector3) -> void:
	var mid := (a + b) * 0.5
	var up := (b - a)
	var len := up.length()
	if len < 0.001:
		return
	up /= len
	var x := up.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(up)
	n.global_transform = Transform3D(Basis(x, up, z), mid)
