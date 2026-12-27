class_name WordButton
extends Node3D
## A button to touch with words on it, made to their size. The plate, its edge and the width a finger can touch are worked out from
## the longest words it will ever show, so they always fit, and it never changes size under a finger.
##
##   var b := WordButton.make(["I'm ready", "Wait for me"], 0.6)      every wording it can have, and how far away it is read (metres)
##   b.rig = player.rig                                               then either index finger presses it by itself
##   b.pressed.connect(func(hand): ...)
##   b.show_words("Wait for me", true)                                what it says now, and whether it is lit
##
## Its middle is this node's middle and it faces +Z. The words are in the text style (TextBoard).

signal pressed(hand: int)

const DEEP := 0.022            # metres from its back to its front
const EDGE := 0.007            # what shows round the plate
const ROOM := Vector2(1.1, 0.62)     # room beside the words, and over and under them, in heights of a capital letter
const LEAST := 0.056           # a finger's button is never lower than this
const GOES_IN := 0.012         # how far it goes in
const TOUCH := 0.008           # a finger this near its front presses it ...
const LET_GO := 0.03           # ... and has to come this far away before it can press again

var rig: Rig                   # whose fingers press it (Player.rig), or null: the game calls press_by itself
var label: TextBoard
var size := Vector2.ZERO       # all of it, edge and all
var enabled := true
var _all: Array[String] = []
var _edge: MeshInstance3D
var _plate: MeshInstance3D
var _mat: StandardMaterial3D
var _front := Node3D.new()     # what goes in when it is pressed
var _down := -1                # the hand on it

static func make(words: Array, read_at := 0.6) -> WordButton:
	var b := WordButton.new()
	b.add_child(b._front)
	b._mat = StandardMaterial3D.new()
	b._mat.roughness = 1.0
	b._mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	b._edge = MeshInstance3D.new()
	b._edge.mesh = BoxMesh.new()
	b._edge.material_override = b._mat
	b._edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b._front.add_child(b._edge)
	b._plate = TextBoard.plate(Vector2.ONE, 0.002)
	b._plate.position.z = DEEP * 0.5 + 0.0015
	b._front.add_child(b._plate)
	b.label = TextBoard.tag(str(words[0]), read_at)
	b.label.no_reveal()
	b.label.face.visible = false      # the plate is its board
	b.label.position.z = DEEP * 0.5 + 0.002
	b._front.add_child(b.label)
	for w in words:
		b._all.append(str(w))
	b._fit()
	b.show_words(b._all[0], false)
	return b

## What it says now, and whether it is lit.
func show_words(words: String, on := false) -> void:
	if not words in _all:
		_all.append(words)
		_fit()
	label.set_title(words)
	_mat.albedo_color = TextStyle.DONE if on else TextStyle.FRAME

## How wide and high these words are drawn, in metres.
func words_size(words: String) -> Vector2:
	var ps := TextBoard.px(TextStyle.TITLE_DEG, label.dist)
	return TextBoard.font(true).get_multiline_string_size(TextBoard.short_lines(words), HORIZONTAL_ALIGNMENT_CENTER, -1, TextBoard.FS) * ps

func _fit() -> void:
	var most := Vector2.ZERO
	for w in _all:
		most = most.max(words_size(w))
	var capital := TextBoard.FS * UiStyle.CAP * TextBoard.px(TextStyle.TITLE_DEG, label.dist)
	var plate := Vector2(most.x + capital * ROOM.x * 2.0, maxf(most.y + capital * ROOM.y * 2.0, LEAST - EDGE * 2.0))
	size = plate + Vector2.ONE * EDGE * 2.0
	UiStyle.set_panel_size(_plate, plate)
	(_plate.material_override as ShaderMaterial).set_shader_parameter("size", plate)
	(_edge.mesh as BoxMesh).size = Vector3(size.x, size.y, DEEP)

## How far a finger ([knuckle, tip], HandModel.index_finger) is from it, in metres: 0 while it is anywhere in it.
func far(finger: Array) -> float:
	var to := global_transform.affine_inverse()
	var half := Vector3(size.x, size.y, DEEP) * 0.5
	var from: Vector3 = to * (finger[0] as Vector3)
	var tip: Vector3 = to * (finger[1] as Vector3)
	var best := INF
	for i in 9:      # along the finger, so one held flat along it counts too
		var p := from.lerp(tip, i / 8.0)
		best = minf(best, (p - p.clamp(-half, half)).length())
	return best * global_transform.basis.get_scale().x

## Whether a finger is on it.
func held_down() -> bool:
	return _down >= 0

func _process(_delta: float) -> void:
	if rig == null:
		return
	if not is_visible_in_tree() or not enabled:
		_down = -1
		_front.position.z = 0.0
		return
	if _down >= 0:
		if far(_finger(_down)) > LET_GO:
			_down = -1
			_front.position.z = 0.0
		return
	for i in rig.hands.size():
		if far(_finger(i)) <= TOUCH:
			press_by(i)
			return

func _finger(hand: int) -> Array:
	return HandModel.index_finger((rig.hands[hand] as Node3D).global_transform, hand == 0)

## One press, by this hand.
func press_by(hand: int) -> void:
	_down = hand
	_front.position.z = -GOES_IN
	if rig:
		rig.haptic(hand, 0.3, 0.06)
	Tones.play(self, "knock", -18.0)
	pressed.emit(hand)
