extends Node
## For tests/test_warmup.gd: a node whose material sits on no node yet (as Classmates' ghost and x-ray do).

var mat := StandardMaterial3D.new()

func warm_materials() -> Array:
	return [mat]
