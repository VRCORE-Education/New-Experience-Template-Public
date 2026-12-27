class_name StarterBaskets
extends SimSystem
## The starter example's shared rule: a block let go over the basket at the front wall counts for the class, and
## goes back to its table so it can be brought again. Shows how a game's rule listens to the foundation's
## GrabSystem (on_drop) instead of sending its own events.

var brought := 0
var by := 0      # who brought the last one (a seat: the second screen puts their first name in its feed)

func _ready() -> void:
	var grab := sim.system("grab") as GrabSystem
	if grab:
		grab.grabbed.connect(_on_grabbed)

## The starter's task list (TaskList.lists, set in install_hooks): picking up a block ticks "pick_block".
func _on_grabbed(seat: int, id: String, _hand: int) -> void:
	if id.begins_with("block_"):
		(sim.system("tasks") as TaskList).tick(seat, "pick_block")

func on_drop(seat: int, id: String, p: Array) -> void:
	if not id.begins_with("block_"):
		return
	if StarterExample.in_basket(p):
		brought += 1
		by = seat
		(sim.system("tasks") as TaskList).tick(seat, "bring_block")
		(sim.system("grab") as GrabSystem).send_home(id)
		mark_dirty()

## The starter's scene button (game.json "actions": "send_blocks_home", only in the "play" scene): every block nobody is
## holding goes back to its table. Shows how a game's rule hears a Play tab button (Sim.actions_in, docs/ARCHITECTURE.md).
func on_control(kind: String, id: String, _players: Array) -> void:
	if kind != "action" or id != "send_blocks_home":
		return
	var grab := sim.system("grab") as GrabSystem
	var ids: Array = grab.placed.keys() + grab.flying.keys() + grab.gone.keys()
	ids.sort()
	for b in ids:
		if str(b).begins_with("block_") and not grab.held.has(b):
			grab.send_home(str(b))

func state() -> Dictionary:
	return {"brought": brought, "by": by}

func reset() -> void:
	brought = 0
	by = 0

## The starter's words for the foundation: each student's task list, which put-downs are right, and the teacher's
## report. They go with the example (Game.STARTER). The foundation's own tests call it for themselves, so they
## still have something to count in a game that no longer uses the starter.
static func install_hooks() -> void:
	# each student's own task list for the free-roam scene (TaskList): ticked above, shown on the wrist
	TaskList.lists = {"play": [{"id": "pick_block", "text": "Pick up a block"},
		{"id": "bring_block", "text": "Bring a block to the basket"}]}
	# Student Analytics (Core Portal): a block let go in the basket is a right place; one set down anywhere else is
	# just put down, so it writes no place line. Activities, grabs, checkpoints and the rest are automatic.
	StudentAnalytics.place_check = func(_seat: int, id: String, p: Array) -> int:
		return 1 if id.begins_with("block_") and StarterExample.in_basket(p) else -1
	# The teacher's end-of-class report: what each student did, in words, and a line and a question per scene.
	ClassReport.doing = {"block": "carried blocks to the basket"}
	ClassReport.class_lines = func(s: Sim, scene_id: String) -> Array:
		var st := s.system("starter") as StarterBaskets
		if scene_id != "play" or st == null:
			return []
		return ["The class brought %d %s to the basket." % [st.brought, "block" if st.brought == 1 else "blocks"]]
	ClassReport.ask_for = func(_s: Sim, scene_id: String) -> String:
		return "How did the class share out the tables? What would make it faster?" if scene_id == "play" else ""
	ClassReport.facts_for = func(s: Sim) -> Dictionary:
		var st := s.system("starter") as StarterBaskets
		return {"brought": st.brought} if st else {}
