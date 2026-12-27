class_name AvatarReach
extends SkeletonModifier3D
## Turns a character's head with the player's head and reaches each arm to the player's real hand, after the body's own move
## (idle, walk) has posed it. For a game's own characters on a rigged body, in place of the stand-in kids (Classmates.body_for and
## make_body), or a mirror. A simple two-bone reach: the
## upper arm and forearm keep their lengths, and the elbow bends down, back and out, the way an arm hangs.
##
##   var reach := AvatarReach.new()
##   skeleton.add_child(reach)                                       a child of the Skeleton3D, as its AnimationPlayer is
##   reach.follow(skeleton's transform, hq, lh, rh)                  each frame, all in one frame (the gym's)
##
## follow sets these, in the character model's own space (the model faces +z, its left is +x):
var look := Basis()                                   # the player's head turn (a camera's: -z ahead)
var hands: Array = [Vector3.INF, Vector3.INF]         # left, right; INF = not tracked: the move's own arm

const ARMS := [["Shoulder_L", "Elbow_L", "Hand_L", Vector3(0.35, -1.0, -0.55)],
	["Shoulder_R", "Elbow_R", "Hand_R", Vector3(-0.35, -1.0, -0.55)]]
const HEAD_SHARE := 0.8   # how much of the player's head turn the head takes (the neck takes the rest)
## The hand bone's origin is at the wrist: the player's hand (the controller's grip) is this far further along.
const PALM := 0.07

var _bones := []          # [shoulder, elbow, hand] per arm
var _head := -1
var _neck := -1

## model: the skeleton's transform in the frame hq, lh and rh are in: the player's head turn and hands. A hand at zero isn't
## tracked, and keeps the move's own arm.
func follow(model: Transform3D, hq: Quaternion, lh: Vector3, rh: Vector3) -> void:
	var to_model := model.affine_inverse()
	look = (to_model.basis * Basis(hq.normalized())).orthonormalized()
	hands = [to_model * lh if lh != Vector3.ZERO else Vector3.INF, to_model * rh if rh != Vector3.ZERO else Vector3.INF]
	active = true

func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for a in ARMS:
			_bones.append([sk.find_bone(a[0]), sk.find_bone(a[1]), sk.find_bone(a[2])])
		_head = sk.find_bone("Head")
		_neck = sk.find_bone("Neck")
	_turn_head(sk)
	for i in 2:
		var t: Vector3 = hands[i]
		if t == Vector3.INF:
			continue
		var b: Array = _bones[i]
		if int(b[0]) < 0 or int(b[1]) < 0 or int(b[2]) < 0:
			continue
		_reach(sk, int(b[0]), int(b[1]), int(b[2]), t, ARMS[i][3])

## The head looks where the player looks: the character faces +z, a camera -z.
func _turn_head(sk: Skeleton3D) -> void:
	if _head < 0:
		return
	var g := sk.get_bone_global_pose(_head)
	var want := (look * Basis(Vector3.UP, PI)).get_rotation_quaternion()
	var now := g.basis.get_rotation_quaternion()
	var q := now.slerp(want, HEAD_SHARE)
	sk.set_bone_global_pose(_head, Transform3D(Basis(q).scaled(g.basis.get_scale()), g.origin))

## Bends one arm so its hand reaches t (model space), the elbow toward pole.
func _reach(sk: Skeleton3D, sh: int, el: int, hd: int, t: Vector3, pole: Vector3) -> void:
	var gs := sk.get_bone_global_pose(sh)
	var ge := sk.get_bone_global_pose(el)
	var gh := sk.get_bone_global_pose(hd)
	var s := gs.origin
	var l1 := s.distance_to(ge.origin)
	var l2 := ge.origin.distance_to(gh.origin)
	if l1 < 0.001 or l2 < 0.001:
		return
	# aim at the wrist: the player's hand is a palm's length beyond it, along the arm
	var to := t - s
	var dist := to.length()
	if dist < 0.001:
		return
	var n := to / dist
	var wrist := t - n * PALM
	var d := clampf(s.distance_to(wrist), 0.05, (l1 + l2) * 0.999)
	var a := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var r := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var p := pole - n * pole.dot(n)
	p = p.normalized() if p.length() > 0.001 else Vector3.DOWN
	var elbow := s + n * a + p * r
	# the upper arm: turn the shoulder so the elbow lands on its new spot
	var q1 := _turn(ge.origin - s, elbow - s)
	var gs2 := Transform3D(Basis(q1) * gs.basis, s)
	sk.set_bone_global_pose(sh, gs2)
	# the forearm: from the elbow's new spot, toward the wrist
	var ge2 := gs2 * (gs.affine_inverse() * ge)
	var gh2 := ge2 * (ge.affine_inverse() * gh)
	var q2 := _turn(gh2.origin - ge2.origin, s + n * d - ge2.origin)
	sk.set_bone_global_pose(el, Transform3D(Basis(q2) * ge2.basis, ge2.origin))

## The shortest turn taking direction a onto b.
static func _turn(a: Vector3, b: Vector3) -> Quaternion:
	if a.length() < 0.0001 or b.length() < 0.0001:
		return Quaternion()
	var an := a.normalized()
	var bn := b.normalized()
	var c := an.cross(bn)
	var dot_ := clampf(an.dot(bn), -1.0, 1.0)
	if c.length() < 0.00001:
		return Quaternion() if dot_ > 0.0 else Quaternion(Vector3.UP, PI)
	return Quaternion(c.normalized(), acos(dot_))
