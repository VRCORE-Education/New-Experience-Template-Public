extends "res://scripts/foundation/xr_rig.gd"
## A headset's body for a test: two hands and a head that are put where the test wants them, and grips it closes and opens.

var grips := [0.0, 0.0]
var buzzes := [0, 0]

func _init() -> void:
	head = Node3D.new()
	add_child(head)
	head.position = Vector3(0, 1.6, 0)
	for i in 2:
		var h := Node3D.new()
		h.position = Vector3([-0.2, 0.2][i], 1.1, -0.3)
		add_child(h)
		hands.append(h)

func grip(i: int) -> float: return grips[i]
func trigger(_i: int) -> float: return 0.0
func haptic(i: int, _strength := 0.5, _seconds := 0.05) -> void: buzzes[i] += 1
func hold(i: int) -> Transform3D: return hands[i].global_transform
func hand_velocity(_i: int) -> Vector3: return Vector3.ZERO
func _physics_process(_delta: float) -> void: pass
func _process(_delta: float) -> void: pass
