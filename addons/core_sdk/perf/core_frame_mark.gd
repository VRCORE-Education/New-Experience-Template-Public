extends Node
## Runs before every other node's _process and _physics_process (CorePerf runs after them),
## so CorePerf can time the game's own per-frame CPU work: scripts, physics callbacks,
## animation and anything else that runs in the process step.

var process_start := 0
var physics_start := 0
var physics_us := 0   # physics work since CorePerf last read it


func _ready() -> void:
	process_priority = -1000000
	process_physics_priority = -1000000
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_d: float) -> void:
	process_start = Time.get_ticks_usec()


func _physics_process(_d: float) -> void:
	physics_start = Time.get_ticks_usec()
