class_name Grabbable
extends Node3D
## A thing a student can pick up: close a hand (grip) on it and it goes with the hand; open the hand and it falls
## straight down onto whatever is under it, or flies if the hand was moving (a throw, GrabHands). How it lands
## (rests, bounces, breaks, splats) is set by id prefix with GrabSystem.set_landing. Put your model under a Grabbable (its origin is the middle of the
## thing's base, +Y up) and set `size` to the box round it. GrabHands (each headset) does the picking up;
## GrabSystem (the shared rules) says who holds which shared thing and where each was put down, so every student
## sees the same apple in the same hand.
##
##   var g := Grabbable.make("apple_3", Vector3(0.09, 0.09, 0.09))
##   g.add_child(apple_mesh)
##   world.add_child(g)
##   g.global_position = Vector3(1, 0.75, -2)   # on a table, at a child's reach
##
## Placing for children (grades 3 to 8): things to pick up sit between about 0.5 m and 1.3 m above the floor
## (a table, a shelf, a low branch). Lower is fine for things meant to be bent down to, like a carrot in a row.

## The same on every headset, so the shared rules can name it ("seed_packet_2"). Unique in the scene.
@export var id := ""
## The box round the thing, metres: x and z across the middle, y up from the base.
@export var size := Vector3(0.1, 0.1, 0.1)
## Shared: the class sees who holds it and where it was put down. Off: each student has their own copy (a tool
## every student needs at once, like a watering can at each station), never sent over the network.
@export var shared := true
## Can be thrown (GrabSystem.fly). Off for a thing whose drop must stay where the hand opened, like a rope's handle.
@export var throwable := true
## The hand pose that fits it (an animation in the XR Tools hand, as HandModel.grip_for): "" for a plain fist.
@export var pose := ""
## How far the drawn hand tips forward round what it holds, in degrees, for a thing that is held along the hand and not across it,
## like a flashlight. 0: the hand stays as it is on the controller.
var hand_turn := 0.0
## It points somewhere, along its own -Z, and the class sees where (a flashlight). Off: classmates see only where it is.
var aims := false
## Where its origin goes from somebody else's hand while it points, in its own frame.
var from_hand := Vector3.ZERO
## Somebody else holds it and this headset knows the way they point it.
var aimed := false
## Heavy: it takes both hands. Close both on it, it goes between them, and it falls when either opens.
var two_hands := false
## Can be picked up now. Off: it stays in the world, drawn as usual, but no hand takes it (an activity
## that is switched off, say).
var usable := true
## Where it starts and goes back to (its gym-frame transform). Taken when it enters the tree unless set before.
var home := Transform3D.IDENTITY
var home_set := false
## Who holds it now as GrabHands last saw it: -1 nobody, else seat * 2 + hand. Drawn, not a rule.
var holder := -1
## They wear it (GrabSystem.wear), so it isn't in that hand.
var worn := false

static var all: Array[Grabbable] = []
static var _glow_mat: StandardMaterial3D

static func make(thing_id: String, box: Vector3, is_shared := true) -> Grabbable:
	var g := Grabbable.new()
	g.id = thing_id
	g.name = "Grab_" + thing_id
	g.size = box
	g.shared = is_shared
	return g

func _enter_tree() -> void:
	if not self in all:
		all.append(self)

func _ready() -> void:
	if not home_set:
		set_home(global_transform)

func _exit_tree() -> void:
	all.erase(self)

func set_home(xf: Transform3D) -> void:
	home = xf
	home_set = true

## How far a point is from this thing's box (0 inside it).
func distance_to(p: Vector3) -> float:
	var local := global_transform.affine_inverse() * p
	var half := size * 0.5
	var q := Vector3(clampf(local.x, -half.x, half.x), clampf(local.y, 0.0, size.y), clampf(local.z, -half.z, half.z))
	return (local - q).length()

## The middle of the thing (its origin is the middle of its base).
func middle() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)

## A soft glow while a hand is close enough to pick it up, so a child can tell before squeezing. Only drawn while
## on (one extra pass on this thing's meshes), so it costs nothing the rest of the time.
func highlight(on: bool) -> void:
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow_mat.albedo_color = Color(0.35, 0.32, 0.18, 1.0)
	for m in find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).material_overlay = _glow_mat if on else null
