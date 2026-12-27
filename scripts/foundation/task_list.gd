class_name TaskList
extends SimSystem
## Each student's own task list: a few short things to do in a scene, ticked off one by one for each student as they do them. The
## "tasks" system, added by the foundation just after "analytics" (Sim.install_systems).
##
## The game lists the tasks per scene in Game.install_sim, and ticks them from its own rules (a SimSystem, on every
## machine in log order, so every headset agrees):
##   TaskList.lists = {"play": [{"id": "pick_block", "text": "Pick up a block"}, ...]}
##   (sim.system("tasks") as TaskList).tick(seat, "pick_block")
## What follows from it, with nothing more for the game to do:
##   - the student's wrist shows their list, a done one marked Done (TaskView, each headset's own);
##   - Student Analytics: each task is an item shown when the scene starts, a tick writes a "task_done" event, and the
##     scene's activity_leave carries the student's score (tasks done) and the most there was (Core Portal);
##   - the teacher's report: how many tasks each student finished in each scene, and how many finished them all;
##   - a teacher's headset (Sim.teachers) has no list and is never ticked.
## Task ids are short codes ([a-z0-9_]); the text is what a student reads (docs/text-guidelines.md: a few words, a verb
## first). Keep a list to three to five tasks.

## scene id -> [{"id", "text"}]. Set in Game.install_sim, the same on every machine.
static var lists := {}

var scene := ""
var ticks := {}          # "seat" -> [task ids] done in this visit to the scene
var history := {}        # "seat" -> {scene id: [task ids]}, every visit, for the report

## The tasks of a scene ([] for none).
static func list_for(scene_id: String) -> Array:
	return lists.get(scene_id, [])

static func ids_for(scene_id: String) -> Array:
	return list_for(scene_id).map(func(t): return str(t.get("id", "")))

func on_scene(id: String) -> void:
	scene = id
	ticks = {}
	mark_dirty()

## Ticks a task for a student. Returns whether it was newly done. Call it from a SimSystem (every machine, log order).
func tick(seat: int, id: String) -> bool:
	if seat <= 0 or sim.is_teacher(seat) or not id in ids_for(scene):
		return false
	var k := str(seat)
	var mine: Array = ticks.get(k, [])
	if id in mine:
		return false
	mine.append(id)
	ticks[k] = mine
	var by: Dictionary = history.get(k, {})
	var all: Array = by.get(scene, [])
	if not id in all:
		all.append(id)
	by[scene] = all
	history[k] = by
	var an := sim.system("analytics") as StudentAnalytics
	if an:
		an.task_done(seat, id)
	mark_dirty()
	return true

## The tasks a student has done in this visit to the scene.
func done_by(seat: int) -> Array:
	return ticks.get(str(seat), [])

## Whether a student has done every task of the scene (false where the scene has none).
func all_done(seat: int) -> bool:
	var ids := ids_for(scene)
	return not ids.is_empty() and done_by(seat).size() >= ids.size()

## How many tasks of a scene a student has done, on any visit (the report).
func done_in(seat: int, scene_id: String) -> int:
	return (history.get(str(seat), {}).get(scene_id, []) as Array).size()

func state() -> Dictionary:
	return {"ticks": ticks} if lists.has(scene) else {}

func digest_data() -> Variant:
	return [scene, ticks, history]

func reset() -> void:
	ticks = {}
	history = {}
	mark_dirty()

## The game is closing (main.gd), or a test is done.
static func clear_hooks() -> void:
	lists = {}
