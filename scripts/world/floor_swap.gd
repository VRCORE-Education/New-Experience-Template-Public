class_name FloorSwap
extends Node
## Builds the rooms again on this machine when the class changes floor (FloorSystem), in the dark, so nobody sees walls jump.
##
##   main.add_child(FloorSwap.new().setup(main, func(): ...))      in Game.install_world, for every machine with a screen
##
## The Callable takes the old rooms away and builds them again. By then FloorPlan is on the new size.

signal swapped

const DARK_S := 0.35

var main: Node
var rebuild := Callable()
var built := ""
var _last := {}
var _busy := false

func setup(m: Node, how: Callable) -> FloorSwap:
	main = m
	rebuild = how
	name = "FloorSwap"
	built = FloorPlan.size_on()
	return self

func _ready() -> void:
	Net.state_received.connect(_state)

func _state(st: Dictionary) -> void:
	var f: Dictionary = (st.get("systems", {}) as Dictionary).get("floor", {})
	if f.is_empty():
		return
	_last = f
	if not _busy and str(f.id) != built:
		_busy = true
		_swap.call_deferred()

func _swap() -> void:
	var player: Player = main.get("player")
	var rig: Rig = player.rig if player else null
	var fades := rig != null and not rig.is_faded()     # it is dark already while a headset starts
	if fades:
		await rig.fade_to(1.0, DARK_S).finished
		await get_tree().process_frame     # the dark is on the screen before the long frame
	built = str(_last.id)
	FloorPlan.use(built)
	rebuild.call()
	ShaderWarmup.again()
	swapped.emit()
	if fades:
		for i in ShaderWarmup.AFTER_FRAMES + ShaderWarmup.KEEP_FRAMES:
			await get_tree().process_frame
		rig.fade_to(0.55 if player.paused else 0.0, DARK_S * 2.0)
	_busy = false
	if str(_last.id) != built:     # they changed their mind meanwhile
		_busy = true
		_swap.call_deferred()
