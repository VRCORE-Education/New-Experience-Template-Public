class_name HandModel
extends Node3D
## The player's own hand: a realistic skinned low-poly hand (about 1,000 triangles, CC0 model and
## animations from Godot XR Tools) on the controller's grip pose. The fingers close with the grip
## button and the index finger with the trigger, blended between an open and a closed pose. A
## closed hand with the thumb off the controls stands the thumb up. Holding something, the closed pose can be
## a grip that fits it: set HandModel.grip_for to a Callable(hand: int) -> String naming an animation in the
## XR Tools hand AnimationPlayer ("Grip", "Grip 1".."Grip 5", "Thumb", "Point"...), or "" for the plain fist.
## Then the index finger closes with the others and the thumb stays on the thing. A name ending "+trigger" (e.g.
## "Grip+trigger", for a nail gun) keeps the index finger on the trigger instead, so it still moves with the trigger.

const MODEL := "res://addons/godot-xr-tools/hands/model/Hand_Nails_low_%s.gltf"
const ANIMS := "res://addons/godot-xr-tools/hands/animations/%s/AnimationPlayer.tscn"
const SKIN_TEX := "res://addons/godot-xr-tools/hands/textures/caucasian_realistic_baseColor.png"
## The grip pose is tilted relative to the hand; XR Tools uses -40 degrees for Pico controllers.
const GRIP_TILT := -40.0
## The middle of the closed fist on the controller, measured from the model (right hand; the left
## mirrors it), and the tilt that runs -Y to +Y up through the curled fingers.
const FIST_AT := Vector3(0.012, 0.013, 0.1)
const FIST_TILT := -52.0
## The index finger as it is drawn while the trigger is at rest, on the controller (right hand; the left mirrors it):
## its knuckle and its very tip. Something touched with a finger goes by these, so what the player sees is what counts.
const INDEX_KNUCKLE := Vector3(0.0373, 0.0237, 0.0712)
const INDEX_TIP := Vector3(-0.0099, -0.0075, 0.0062)

var controller: XRController3D
var left := false
var _tree: AnimationTree
var _mat: StandardMaterial3D
var _grip := 0.0
var _trigger := 0.0
var _thumb_up := 0.0
var _look_seen := {}
var _look_t := 0.0
var _closed: Array[AnimationNodeAnimation] = []
var _pose := ""
var _index_free := false   # the pose leaves the index finger on the trigger
## A pose to show whatever the hand holds, for previews and tests; "" follows grip_for.
var forced_pose := ""
## Gameplay's hook: which closed pose each hand (0 left, 1 right) should take for what it holds, "" for none.
## Cleared when the game closes (a static Callable into a freed node crashes the quit; see main.gd).
static var grip_for := Callable()
## Gameplay's hook: how far each hand (0 left, 1 right) tips forward round what it holds, Callable(hand: int) -> float in degrees
## (Grabbable.hand_turn). Cleared when the game closes, as grip_for.
static var turn_for := Callable()
## The same for previews and tests, on top of the hook's.
var forced_turn := 0.0
var _turn := 0.0
## Gameplay's hook: a glove for this student's hands, Callable() -> Color (sRGB): a colour with alpha 0 for bare
## hands in their avatar's skin tone, else gloves in that colour (a team's colour, say). Checked with
## the look, twice a second. Cleared when the game closes, as grip_for.
static var glove_for := Callable()
## Gameplay's hook: a picture over this student's hands, Callable() -> Texture2D, or null for none (The White
## Room's camouflage hands). It wins over a glove, repeats 2.5 times across the hand and is checked as glove_for is.
## Cleared when the game closes, as grip_for.
static var texture_for := Callable()
var _tex: Texture2D
var _glove := Color(0, 0, 0, 0)

## Average colour of SKIN_TEX (sRGB), so a tint can be aimed at an exact skin tone.
const TEX_MEAN := Color(0.98, 0.63, 0.483)

static func create(ctrl: XRController3D, is_left: bool, skin := Color(1, 1, 1)) -> HandModel:
	var h := HandModel.new()
	h.controller = ctrl
	h.left = is_left
	h._build(skin)
	return h

## Something held in the fist, relative to the controller: +Y up through the fingers, -Z out past
## the knuckles.
static func fist(is_left: bool) -> Transform3D:
	var at := FIST_AT
	if is_left:
		at.x = -at.x
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(FIST_TILT)), at)

## Where the index finger is, for a controller at `hand`: [knuckle, tip].
static func index_finger(hand: Transform3D, is_left: bool) -> Array:
	var m := Vector3(-1, 1, 1) if is_left else Vector3.ONE
	return [hand * (INDEX_KNUCKLE * m), hand * (INDEX_TIP * m)]

## Whether the thumb is on a button, the stick or a thumb rest. Off all of them, it's up.
## The Pico 4 controller has no thumb-rest sensor, so a thumb lying flat on its face reads as off every control,
## the same as a thumb raised. There a thumb counts as up only for LIFT_KEEP seconds after it last left a control:
## a deliberate thumbs-up lifts it off a button or the stick, and the "Ready?" hold (1 s) fits well inside that.
## A thumb that has never touched anything, or has rested on the face for a while, is down (S5-PK2).
static func thumb_down(c: XRController3D) -> bool:
	var on := c.is_button_pressed("ax_touch") or c.is_button_pressed("by_touch") \
		or c.is_button_pressed("primary_touch") or c.is_button_pressed("thumbrest_touch")  # thumb rest: Quest Touch
	if has_thumb_rest(c):
		return on
	var id := c.get_instance_id()
	var now := Time.get_ticks_msec()   # input feel only: never in a Sim rule
	if on:
		_last_touch[id] = now
		return true
	return not _last_touch.has(id) or now - int(_last_touch[id]) > int(LIFT_KEEP * 1000.0)

## How long a lifted thumb on a controller with no thumb rest still counts as up.
const LIFT_KEEP := 3.0
static var _last_touch := {}

## Whether this controller can tell a resting thumb from a raised one: everything except the Pico 4 (its OpenXR
## profile is /interaction_profiles/bytedance/pico4_controller; a controller with no profile yet is taken as able).
static func has_thumb_rest(c: XRController3D) -> bool:
	var tr := XRServer.get_tracker(c.tracker) as XRPositionalTracker
	if tr == null:
		return true
	var prof := str(tr.profile)
	return not (prof.contains("bytedance") or prof.contains("pico"))

func _build(skin: Color) -> void:
	var side := "L" if left else "R"
	transform.basis = Basis(Vector3.RIGHT, deg_to_rad(GRIP_TILT))
	var model: Node3D = load(MODEL % side).instantiate()
	model.position = Vector3(-0.03 if left else 0.03, -0.05, 0.15)
	add_child(model)
	var player: AnimationPlayer = load(ANIMS % ("left" if left else "right")).instantiate()
	model.add_child(player)
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = load(SKIN_TEX)
	_mat.albedo_color = skin
	_mat.roughness = 1.0
	_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = _mat
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# open hand -> trigger closes the index finger -> grip closes the other fingers and thumb
	# -> a thumb off the controls stands up again
	var bt := AnimationNodeBlendTree.new()
	var open := AnimationNodeAnimation.new(); open.animation = &"Grip 5"
	var closed1 := AnimationNodeAnimation.new(); closed1.animation = &"Grip"
	var closed2 := AnimationNodeAnimation.new(); closed2.animation = &"Grip"
	var raised := AnimationNodeAnimation.new(); raised.animation = &"Thumb"
	_closed = [closed1, closed2]
	var trig := AnimationNodeBlend2.new()
	var grip := AnimationNodeBlend2.new()
	var thumb := AnimationNodeBlend2.new()
	trig.filter_enabled = true
	grip.filter_enabled = true
	thumb.filter_enabled = true
	var skel := "Armature/Skeleton3D:"
	for b in ["Index_Distal", "Index_Intermediate", "Index_Metacarpal", "Index_Proximal"]:
		trig.set_filter_path(NodePath(skel + b + "_" + side), true)
	for f in ["Little", "Middle", "Ring"]:
		for b in ["Distal", "Intermediate", "Metacarpal", "Proximal"]:
			grip.set_filter_path(NodePath(skel + f + "_" + b + "_" + side), true)
	for b in ["Distal", "Metacarpal", "Proximal"]:
		grip.set_filter_path(NodePath(skel + "Thumb_" + b + "_" + side), true)
		thumb.set_filter_path(NodePath(skel + "Thumb_" + b + "_" + side), true)
	bt.add_node(&"Open", open)
	bt.add_node(&"Closed1", closed1)
	bt.add_node(&"Closed2", closed2)
	bt.add_node(&"Raised", raised)
	bt.add_node(&"Trigger", trig)
	bt.add_node(&"Grip", grip)
	bt.add_node(&"Thumb", thumb)
	bt.connect_node(&"Trigger", 0, &"Open")
	bt.connect_node(&"Trigger", 1, &"Closed1")
	bt.connect_node(&"Grip", 0, &"Trigger")
	bt.connect_node(&"Grip", 1, &"Closed2")
	bt.connect_node(&"Thumb", 0, &"Grip")
	bt.connect_node(&"Thumb", 1, &"Raised")
	bt.connect_node(&"output", 0, &"Thumb")
	_tree = AnimationTree.new()
	add_child(_tree)
	_tree.root_node = _tree.get_path_to(model)
	_tree.anim_player = _tree.get_path_to(player)
	_tree.tree_root = bt
	_tree.active = true

## Skin tone multiplier (white = the texture's own tone), e.g. to match the player's avatar.
func set_skin(c: Color) -> void:
	_mat.albedo_color = c

## Tint the texture so its average lands on `tone` (a CoreLook skin colour), keeping its detail.
func match_tone(tone: Color) -> void:
	var t := tone.srgb_to_linear()
	var m := TEX_MEAN.srgb_to_linear()
	set_skin(Color(t.r / m.r, t.g / m.g, t.b / m.b).linear_to_srgb())

## A glove in `c` (sRGB) over the whole hand, flat so it reads as a glove; alpha 0 takes it off, back to the skin
## texture in the avatar's tone.
func set_glove(c: Color) -> void:
	if c == _glove:
		return
	_glove = c
	if c.a > 0.0:
		_mat.albedo_texture = null
		_mat.albedo_color = Color(c, 1.0)
	else:
		_mat.albedo_texture = load(SKIN_TEX)
		_mat.albedo_color = Color.WHITE
		_look_seen = {}   # the skin tone again at the next check

## Follow the skin tone this student picked at the Avatar UI (checked twice a second): Core.avatar under
## Core Launcher, Net.my_look on the laptop path.
func _follow_look(delta: float) -> void:
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = 0.5
	var tex: Texture2D = texture_for.call() if texture_for.is_valid() else null
	if tex != _tex:
		_tex = tex
		_mat.uv1_scale = Vector3(2.5, 2.5, 2.5) if tex else Vector3.ONE
		if tex:
			_mat.albedo_texture = tex
			_mat.albedo_color = Color.WHITE
		else:
			_mat.albedo_texture = load(SKIN_TEX)   # bare hands again; a glove goes back on just below
			_mat.albedo_color = Color.WHITE
			_glove = Color(0, 0, 0, 0)
			_look_seen = {}
	if _tex:
		return
	if glove_for.is_valid():
		set_glove(glove_for.call())
	if _glove.a > 0.0:
		return
	var net := get_node_or_null("/root/Net")
	var core := get_node_or_null("/root/Core")
	if net == null:
		return
	var look: Dictionary = net.my_look
	if look.is_empty() and core != null:
		look = core.avatar
	if look.is_empty() or look == _look_seen:
		return
	_look_seen = look.duplicate()
	match_tone(CoreLook.colours(_look_seen).skin)

## The closed pose: the grip that fits what this hand holds, or the plain fist.
func _set_pose(want: String) -> void:
	_index_free = want.ends_with("+trigger")
	want = want.trim_suffix("+trigger")
	if want == _pose:
		return
	_pose = want
	for c in _closed:
		c.animation = StringName(want if want != "" else "Grip")

## Tips the drawn hand forward round the middle of its fist, which stays where it is on the controller.
func _tip_over(to: float, delta: float) -> void:
	if is_equal_approx(_turn, to):
		return
	_turn = lerpf(_turn, to, minf(1.0, delta * 18.0))
	if absf(_turn - to) < 0.1:
		_turn = to
	var at := fist(left).origin
	var b := Basis(Vector3.RIGHT, deg_to_rad(_turn))
	transform = Transform3D(b * Basis(Vector3.RIGHT, deg_to_rad(GRIP_TILT)), at - b * at)

func _process(delta: float) -> void:
	_follow_look(delta)
	var want := forced_pose
	if want == "" and grip_for.is_valid():
		want = str(grip_for.call(0 if left else 1))
	_set_pose(want)
	_tip_over(forced_turn + (float(turn_for.call(0 if left else 1)) if turn_for.is_valid() else 0.0), delta)
	var g := 0.0
	var t := 0.0
	var up := 0.0
	if controller:
		g = controller.get_float("grip")
		t = controller.get_float("trigger")
		up = 0.0 if thumb_down(controller) else g
	elif forced_pose != "":
		g = 1.0
	if _pose != "":
		if not _index_free:
			t = maxf(t, g)   # the whole hand wraps the thing, the index finger too
		up = 0.0         # and the thumb holds it, never a thumbs-up round a jar
	var k := minf(1.0, delta * 18.0)   # a touch of smoothing so fingers don't snap
	_grip = lerpf(_grip, g, k)
	_trigger = lerpf(_trigger, t, k)
	_thumb_up = lerpf(_thumb_up, up, k)
	_tree.set("parameters/Grip/blend_amount", _grip)
	_tree.set("parameters/Trigger/blend_amount", _trigger)
	_tree.set("parameters/Thumb/blend_amount", _thumb_up)
