extends Node
## A simulated student under Core Launcher, with every rule and none of the art, so a laptop can run a class of
## them: godot --headless --path . --scene res://scenes/bot.tscn -- --core-console=... (Core-Launcher's cmd/sim
## passes the Core arguments itself). Offline (no console) it plays alone as player 1, which tools/check.sh uses.

var sim: Sim

func _ready() -> void:
	Net.start_core()
	sim = Sim.new()
	sim.name = "Sim"
	add_child(sim)
	# The same systems in the same order as a headset (main.gd): with one missing, a simulated student's digest
	# differed from a real headset's as soon as anything was picked up.
	sim.install_systems()
	add_child(HeadsetAnalytics.new())   # what only a headset knows, written as a real one writes it
	add_child(BotStudent.new())

## What the class has done in the scene so far, as this student's rules see it, every 30 s of class time: a class
## run's game output (cmd/sim -v) then shows that each scene's bots really do its jobs.
var _shown := 0
func _process(_delta: float) -> void:
	if Net.replaying or int(sim.t / 30.0) == _shown:
		return
	_shown = int(sim.t / 30.0)
	var st: Dictionary = sim.state().get("systems", {})
	print("[bot] seat %d, %s at %.0f s: %s" % [Net.my_seat, sim.scene, sim.scene_t, JSON.stringify(st.get(sim.scene, {})).left(700)])

## Where this student got to, so a class run's bots can be compared at a glance (the session files have the rest).
func _exit_tree() -> void:
	print("[bot] seat %d, %d in the class, class time %.1f s, scene %s, digest %s" % [Net.my_seat, Net.players.size(), sim.t, sim.scene, sim.digest()])
	Game.shutdown()   # let go of the hooks before the scripts that made them close (Godot crashed on its way out)
