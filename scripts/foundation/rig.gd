class_name Rig
extends Node3D
## What the rest of the game needs from "the player's body": a headset (XRRig), or the same rig driven from
## keyboard, mouse or gamepad by the Core SDK's desktop test mode on a laptop.

signal button_pressed(hand: int, name: String)

var origin: Node3D            # placed on the gym by alignment, never moved to carry anyone across the floor
var head: Node3D              # the camera
var hands: Array[Node3D] = [] # [left, right]
var color := Color.WHITE
var room_centre := Vector3.ZERO   # where place_room_at last put the room's centre (scene)
var _fade_mesh: MeshInstance3D
var _fade_mat: ShaderMaterial

func grip(_i: int) -> float: return 0.0
func trigger(_i: int) -> float: return 0.0
func haptic(_i: int, _strength := 0.5, _seconds := 0.05) -> void: pass
func is_xr() -> bool: return false

func head_pos() -> Vector3: return head.global_position
func head_quat() -> Quaternion: return head.global_transform.basis.get_rotation_quaternion()
func hand_pos(i: int) -> Vector3: return hands[i].global_position
func hand_velocity(_i: int) -> Vector3: return Vector3.ZERO
## Where something held in this hand goes: +Y up through the fingers, -Z out past the knuckles.
func hold(i: int) -> Transform3D: return hands[i].global_transform

## Moves the play space so the physical room's centre lands at world (x, z), facing north (-z).
## The room's centre and "north" come from the class's shared alignment (Core Launcher's map, or the play
## area's rectangle), so every headset agrees on where the room is.
func place_room_at(p: Vector2, yaw := 0.0) -> void:
	room_centre = Vector3(p.x, 0, p.y)
	_place = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0, p.y))
	_set_origin()

var _place := Transform3D.IDENTITY
var _align := Transform3D.IDENTITY   # tracking space -> room space
## How this headset is aligned to the class's shared floor: "" (not yet), "boundary" (the play area's
## rectangle, S5-T1) or "map" (Core Launcher's map). There is no way for one student to line themselves
## up on their own: every headset takes the class's alignment, so nobody's floor can
## end up shifted from their classmates' and walk them into each other.
var align_method := ""

## Under Core Launcher the shared map says where this headset's floor sits, which the game's own
## moves are made on top of.
func set_map(offset: Transform3D) -> void:
	align_method = "map"
	_align = offset
	_set_origin()

## The room's frame from the headset's play area (S5-T1): the runtime fits a rectangle to the boundary,
## so every headset whose boundary covers the same room gets the same centre and the same long axis.
## Its centre becomes the room's centre and its long axis "north", taking the end nearest the
## tracking space's own forward (-z); a square takes whichever side is nearest it. Returns the frame
## in tracking space. Pure, for tests.
static func boundary_frame(area: PackedVector3Array) -> Transform3D:
	return boundary_frames(area)[0]

## A room whose short side is at least this share of its long one counts as a square. Drawn by hand, a 6 x 6 m boundary is
## 6.0 x 5.7 on one headset and 5.7 x 6.0 on the next: going by the long side would turn those two a quarter apart.
const SQUARE := 0.9

## Every frame the rectangle could stand for: its two ends (a rectangle) or its four sides (a square),
## because a rectangle looks the same turned round. The first is boundary_frame's pick; the rest follow
## in turn. Which one is the room's real north only an alignment this headset already has can say
## (S5-M1). Pure, for tests.
static func boundary_frames(area: PackedVector3Array) -> Array:
	var c := Vector3.ZERO
	for p in area:
		c += Vector3(p.x, 0, p.z)
	c /= maxf(1.0, area.size())
	var axes := []
	if area.size() >= 3:
		var e0 := Vector3(area[1].x - area[0].x, 0, area[1].z - area[0].z)
		var e1 := Vector3(area[2].x - area[1].x, 0, area[2].z - area[1].z)
		var longest := maxf(e0.length(), e1.length())
		for e in [e0, e1]:
			if e.length() >= longest * SQUARE:   # the long side, or both sides of a square
				axes.append(e.normalized())
				axes.append(-e.normalized())
	var h := Vector3(0, 0, -1)
	var best := -INF
	for a: Vector3 in axes:
		var score := a.dot(Vector3(0, 0, -1)) + a.dot(Vector3(1, 0, 0)) * 0.001   # ties: +x
		if score > best:
			best = score
			h = a
	var out := []
	var base := atan2(-h.x, -h.z)
	var turns := 4 if axes.size() >= 4 else 2
	for k in turns:
		out.append(Transform3D(Basis(Vector3.UP, base + k * TAU / turns), c))
	return out

## Of the rectangle's possible frames, the one that turns `current` least: an alignment this headset
## already has (one kept through a recentre) picks the ends. Pure, for tests.
static func nearest_frame(frames: Array, current: Transform3D) -> Transform3D:
	var best: Transform3D = (frames[0] as Transform3D).affine_inverse()
	var least := INF
	var cf := current.basis.z
	for f: Transform3D in frames:
		var a: Transform3D = f.affine_inverse()
		var d := absf(cf.signed_angle_to(a.basis.z, Vector3.UP))
		if d < least - 0.01:
			least = d
			best = a
	return best

## Align to the play area's frame. An alignment this headset already has (one kept through a recentre)
## picks which end of the rectangle is north; otherwise the end it faces (S5-M1).
func align_boundary(area: PackedVector3Array) -> bool:
	if area.size() < 3:
		return false
	var frames := boundary_frames(area)
	if align_method != "":
		_align = nearest_frame(frames, _align)
	else:
		_align = (frames[0] as Transform3D).affine_inverse()
	_set_origin()
	align_method = "boundary"
	return true

## The headset's tracking space jumped (the Meta / Pico button held to recentre). `delta` takes a
## point's old tracking position to its new one; the floor stays where it physically was (S5-M1).
func recentred(delta: Transform3D) -> void:
	if align_method == "" or align_method == "map":
		return   # nothing to keep, or Core Launcher's map, which follows the headset's own tracking
	_align = _align * delta.affine_inverse()
	_set_origin()

# ------------------------------------------------------------------ placing the tracking space
## Free roam only: the tracking space is placed once on the gym (alignment) and never moved to carry a student
## somewhere. No teleport, no stick walking, no stick turning: students walk and turn with their own bodies.
func _set_origin() -> void:
	origin.global_transform = _place * _align

## The head's height above the physical floor (tracking space).
func eye_height() -> float:
	return (origin.global_transform.affine_inverse() * head.global_transform).origin.y

func make_fade() -> void:
	_fade_mesh = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.25; s.height = 0.5; s.radial_segments = 12; s.rings = 6
	_fade_mat = ShaderMaterial.new()
	_fade_mat.shader = preload("res://shaders/fade.gdshader")
	_fade_mat.render_priority = 100
	s.material = _fade_mat
	_fade_mesh.mesh = s
	_fade_mesh.visible = false
	head.add_child(_fade_mesh)

## True while the view is fully covered by a fade (the time a world change happens in).
func is_faded() -> bool:
	if _fade_mesh == null or not _fade_mesh.visible:
		return false
	var c = _fade_mat.get_shader_parameter("color")
	return c != null and (c as Color).a > 0.95

func fade_to(alpha: float, seconds := 0.35, color := Color.BLACK) -> Tween:
	_fade_mesh.visible = true
	var from: Color = _fade_mat.get_shader_parameter("color") if _fade_mat.get_shader_parameter("color") != null else Color(0, 0, 0, 0)
	var t := create_tween()
	t.tween_method(func(a: float): _fade_mat.set_shader_parameter("color", Color(color, a)), from.a, alpha, seconds)
	if alpha <= 0.01:
		t.tween_callback(func(): _fade_mesh.visible = false)
	return t

