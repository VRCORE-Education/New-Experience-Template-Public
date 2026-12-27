extends "res://scripts/foundation/xr_rig.gd"
## A pretend headset for tests/test_playthrough.gd: the real XRRig's body (camera, two controllers, the fade), with
## hands a test moves and closes by hand. hold() is the hand node itself, so a test puts a palm exactly where it means.

var grips := [0.0, 0.0]
var triggers := [0.0, 0.0]
var buzzes := 0

func grip(i: int) -> float:
	return grips[i]

func trigger(i: int) -> float:
	return triggers[i]

func haptic(_i: int, _strength := 0.5, _seconds := 0.05) -> void:
	buzzes += 1

func hold(i: int) -> Transform3D:
	return hands[i].global_transform
