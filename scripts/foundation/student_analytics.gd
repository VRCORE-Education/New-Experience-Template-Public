class_name StudentAnalytics
extends SimSystem
## Student Analytics for Core Portal, written for every game with nothing for the game to do (the "analytics" system,
## added by the foundation just after "grab": Sim.install_systems). Under Core Launcher each headset writes its own
## student's lines into that student's file, through the Student Analytics kit (StudentData.line), which Core Launcher's
## class report and Core Portal's analyzer read:
##
##   activity_join / activity_leave   every scene that is an activity (activity_of: all of game.json's scenes but the
##                                    first, the lobby), as "<scene>#<visit>", so a scene played twice is two runs
##   grab                             a shared thing this student picked up, once the class's rules gave it to them
##   place                            a shared thing this student put down where the game counts it, right or wrong by
##                                    the game's place_check
##   put_down                         a shared thing this student just set down or threw: no right or wrong in it
##   answer_submit, hint              when the game's rules call answer() or hint() (a thing put in the right bin)
##   item_shown, task_done, score     each student's task list (TaskList): a task shown, a task done, and the scene's
##                                    activity_leave with score (tasks done) and max_score (tasks in the list)
##   tasks, area                      the list of tasks a student was given, and the place they are in
##   result                           result(): how a round of a contest ended, for badges against classmates
##   chose, and a game's own choices  chose(): an option with no right answer. tried(): something nobody asked for
##
## grab, place and put_down also carry "thing", the thing's whole id, so a report can see one student pass something to
## another. Core Portal skips fields and lines it doesn't know.
##
## The kit itself adds what the experience teaches (config/learning.json), talking time, the headset coming off and going
## on, and frame-rate and network trouble; headset_analytics.gd adds checkpoints and a student's own (unshared) things.
##
## Like every SimSystem it decides only from the log, so every headset works out every student's lines the same way;
## each one writes only its own student's (Net.my_seat), and nothing at all while it reads the log back after a
## crash. A teacher's headset (Sim.teachers) writes nothing. A name never goes in: objects and activities are short codes made from ids ([a-z0-9_]).

## A game's say, set in Game.install_sim. Both run on every machine in log order, so they must be deterministic.
## Callable(scene_id: String) -> String: the activity code for a scene, or "" for a scene that is not an activity.
static var activity_of := Callable()
## Callable(seat: int, id: String, p: Array) -> int: a shared thing put down at p ([x, y, z, yaw], or [] when it went
## home): 1 in the right place, 0 in a wrong one, -1 just set down. Unset: every put-down is just set down, because
## nobody has said what right is (until 23 Dec 2026 it was written as a right place, which made every student look right).
static var place_check := Callable()
## Callable(seat: int, scene_id: String) -> bool: whether this student finished the scene, asked as the class leaves
## it. Unset: they did every task on their list, or, in a scene with no list, they stayed until the class moved on.
static var done_check := Callable()
## Callable(sim: Sim) -> String: the class's level, for concepts only one level teaches (learning.json's "levels").
static var level_of := Callable()
## Where the lines go: Callable(seat: int, type: String, fields: Dictionary). Unset, StudentData.line. tests/test_analytics.gd catches them here.
static var sink := Callable()
## Which seats this machine writes for: Callable(seat: int) -> bool. Unset: this headset's own student, when the log is
## live (not read back). Without Core Launcher StudentData writes a practice file in the editor, and nothing in a build.
static var writes_for := Callable()

var joined := {}          # "seat" -> the run they're in ("play#0"), or no entry
var visits := {}          # activity -> times the class has started it
var attempts := {}        # "seat|item" -> answers so far
var finished := {}        # "seat|task" -> 1: tasks done since the run started
var run := ""             # the class's run now ("" in a scene that is not an activity)

func _ready() -> void:
	var grab := sim.system("grab") as GrabSystem if sim else null
	if grab:
		grab.grabbed.connect(_on_grabbed)
		grab.dropped.connect(_on_dropped)
	# A headset back from a crash read the log in silence: it joins the run the class is in now.
	if not Net.caught_up.is_connected(_rejoin):
		Net.caught_up.connect(_rejoin)

func _exit_tree() -> void:
	if Net.caught_up.is_connected(_rejoin):
		Net.caught_up.disconnect(_rejoin)

## The activity code for a scene: the game's, or every scene but game.json's first.
static func activity_for(scene_id: String) -> String:
	if activity_of.is_valid():
		return Analytics.code(str(activity_of.call(scene_id)))
	var ids := Sim.scene_ids()
	if ids.is_empty() or scene_id == str(ids[0]) or scene_id == "":
		return ""
	return Analytics.code(scene_id)

static func level_now(s: Sim) -> String:
	return str(level_of.call(s)) if level_of.is_valid() else ""

## A thing's code for Core Portal, from its Grabbable id: the id without its numbers ("block_0_2" is "block").
static func object_code(id: String) -> String:
	var parts := id.split("_")
	var keep := []
	for p in parts:
		if p.is_valid_int():
			continue
		keep.append(p)
	return Analytics.code("_".join(keep) if not keep.is_empty() else id)

func on_scene(id: String) -> void:
	var act := activity_for(id)
	var was := run
	if act == "":
		run = ""
	else:
		visits[act] = int(visits.get(act, 0)) + 1
		run = "%s#%d" % [act, int(visits[act]) - 1]
	if run == was:
		return
	finished = {}
	var tl: TaskList = sim.system("tasks") as TaskList if sim else null
	var left := tl.scene if tl else ""   # the tasks system still holds the scene being left (it hears on_scene after this)
	for k in _seats():
		var seat := int(k)
		if was != "":
			var most := TaskList.ids_for(left).size()
			var done := most == 0 or tl.done_by(seat).size() >= most
			if done_check.is_valid():
				done = bool(done_check.call(seat, left))
			var f := {"run": was, "completed": done}
			if most > 0:   # a scene with a task list: the student's score is the tasks they did
				f["score"] = tl.done_by(seat).size()
				f["max_score"] = most
			_write(seat, "activity_leave", f)
		if run != "":
			joined[k] = run
			_write(seat, "activity_join", {"run": run})
			_show_tasks(seat, id)
		else:
			joined.erase(k)

func on_join(seat: int) -> void:
	var k := str(seat)
	if run != "" and joined.get(k, "") != run:
		joined[k] = run
		_write(seat, "activity_join", {"run": run})
		_show_tasks(seat, sim.scene if sim else "")

## Each task of the scene is an item shown to the student (Core Portal's item_shown), when the run starts for them.
func _show_tasks(seat: int, scene_id: String) -> void:
	give_tasks(seat, TaskList.ids_for(scene_id))
	for t in TaskList.ids_for(scene_id):
		_write(seat, "item_shown", {"run": run, "item": Analytics.code(str(t))})

## The tasks a student has just been given (short codes), so a report can say whether they finished them all.
func give_tasks(seat: int, items: Array) -> void:
	if run != "" and not items.is_empty():
		_write(seat, "tasks", {"run": run, "items": items.map(func(t): return Analytics.code(str(t)))})

## A student is looking at a challenge now (they picked up the piece it asks about): how long they take to answer is
## counted from here. Call it from a SimSystem, on every machine.
func shown(seat: int, item: String) -> void:
	if run != "":
		_write(seat, "item_shown", {"run": run, "item": Analytics.code(item)})

## A student walked into a place of the experience (learning.json's "areas"). Call it from a SimSystem.
func area(seat: int, id: String) -> void:
	if id != "":
		_write(seat, "area", {"area": Analytics.code(id)})

## A task of the student's list done (TaskList.tick): a "task_done" event, the first time in each run.
func task_done(seat: int, item: String) -> void:
	var key := "%d|%s" % [seat, Analytics.code(item)]
	if run != "" and not finished.has(key):
		finished[key] = 1
		_write(seat, "task_done", {"run": run, "item": Analytics.code(item)})

func on_leave(seat: int) -> void:
	joined.erase(str(seat))   # their file has closed: nothing more to write in it

func _seats() -> Array:
	var out := []
	for seat in Net.real_players().map(func(id): return int(Net.players[id].seat)):
		out.append(str(seat))
	for k in joined:
		if not k in out:
			out.append(k)
	out.sort_custom(func(a, b): return int(a) < int(b))
	return out

func _on_grabbed(seat: int, id: String, _hand: int) -> void:
	if run != "":
		_write(seat, "grab", {"run": run, "obj": object_code(id), "thing": Analytics.code(id)})

func _on_dropped(seat: int, id: String, p: Array) -> void:
	if run == "":
		return
	var verdict := -1
	if place_check.is_valid():
		verdict = int(place_check.call(seat, id, p))
	var f := {"run": run, "obj": object_code(id), "thing": Analytics.code(id)}
	if verdict >= 0:
		f["correct"] = verdict == 1
	_write(seat, "place" if verdict >= 0 else "put_down", f)

## The game's rules saying a student answered something with their hands (a sorted crop, a block in the right bin):
## Core Portal's answer_submit, numbered by attempt. item is a short code. Call it from a SimSystem, on every machine.
func answer(seat: int, item: String, correct: bool, reason := "") -> void:
	if run == "":
		return
	var key := "%d|%s" % [seat, Analytics.code(item)]
	attempts[key] = int(attempts.get(key, 0)) + 1
	var f := {"run": run, "item": Analytics.code(item), "attempt": int(attempts[key]), "correct": correct}
	if reason != "":
		f["reason"] = Analytics.code(reason)
	_write(seat, "answer_submit", f)

## The game's rules giving a student a hint (a guide pointing at the right shelf). Call it from a SimSystem.
func hint(seat: int, item: String) -> void:
	if run != "":
		_write(seat, "hint", {"run": run, "item": Analytics.code(item)})

## An option with no right answer that a student acted on (learning.json's "decision"). Call it from a SimSystem.
func chose(seat: int, option: String) -> void:
	if run != "":
		_write(seat, "chose", {"run": run, "option": Analytics.code(option)})

## Something a student tried that nobody asked them to (learning.json's "choices"). Call it from a SimSystem.
func tried(seat: int, choice: String) -> void:
	var c := Analytics.code(choice)
	if c in StudentData.TAKEN:
		push_warning("[analytics] tried(\"%s\"): that name is one of the kit's own lines. Pick another code." % c)
	elif run != "":
		_write(seat, c, {"run": run})

## A round of a contest ended for a student, for badges against classmates (learning.json's "badges" with won, most or
## least). Call it from a SimSystem for everyone who played, before the scene changes. round_id: a code for that round,
## another for the next. numbers: how it went, by code ({"hits": 4, "outs": 1}). team: their team's code, if any.
func result(seat: int, round_id: String, won: bool, numbers := {}, team := "") -> void:
	if run == "":
		return
	var f := {"run": run, "round": Analytics.code(round_id), "won": won}
	if team != "":
		f["team"] = Analytics.code(team)
	if not numbers.is_empty():
		f["numbers"] = {}
		for k in numbers:
			f.numbers[Analytics.code(str(k))] = numbers[k]
	_write(seat, "result", f)

func _rejoin() -> void:   # a headset that joined partway read its own join in silence
	if run != "" and joined.get(str(Net.my_seat), "") == run:
		_write(Net.my_seat, "activity_join", {"run": run}, true)

func _write(seat: int, type: String, f: Dictionary, live := false) -> void:
	if sim and sim.is_teacher(seat):
		return   # a teacher's headset (Sim.teachers) writes no student lines
	if writes_for.is_valid():
		if not bool(writes_for.call(seat)):
			return
	elif seat != Net.my_seat or (Net.replaying and not live):
		return
	if sink.is_valid():
		sink.call(seat, type, f)
		return
	StudentData.line(type, f)

func digest_data() -> Variant:
	return [joined, visits, attempts, run, finished]

func reset() -> void:
	attempts = {}
	finished = {}
	# the runs carry on: a restart is the next visit of the first scene
