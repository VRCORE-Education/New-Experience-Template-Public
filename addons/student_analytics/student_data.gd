extends Node
## Student Analytics for a Godot game on Core Launcher (autoload "StudentData", added by the plugin).
##
## Say what this headset's student does, as it happens. The kit writes it into that student's own file through the Core
## Launcher SDK ("Core"), and from there Core Launcher makes the class report and Core Portal gets the raw data.
##
##   StudentData.start("quiz")                  they went into an activity (an id from learning.json's "activities")
##   StudentData.shown("sort_carrot")           a challenge is in front of them now
##   StudentData.answer("sort_carrot", true)    they solved it, or got it wrong; the tries are counted for you
##   StudentData.hint("sort_carrot")            they were given a hint
##   StudentData.grabbed("carrot_3")            they picked a thing up
##   StudentData.put_down("carrot_3")           and put it down
##   StudentData.finish(true)                   they left the activity, finished or not
##
## Each headset speaks only for its own student: in a multiplayer game, call these where player == Core.player. A few
## things are written with no call: what the experience teaches, talking time (loudness only, never words), the area they
## are in, the headset coming off, a low frame rate and a lost link.
##
## Never pass a student's name, or anything they typed or said. Every value here is a short code from your own game.
##
## Without Core Launcher the same calls go to a practice file (see practice), so a game can be tried at a desk and checked
## with tools/check_session.py. All of it is explained in docs/ of the Student Analytics repository.

## Fired for every line, after it is written. For a game's own tests or an on-screen log.
signal written(type: String, fields: Dictionary)

const LOW_FPS := 0.8          # of the refresh rate
const LOW_FOR := 1.0          # seconds low before it counts
const TALK_LEVEL := 0.1       # microphone loudness (0..1) that counts as talking
const TALK_EVERY := 10.0      # seconds between talk lines (none for a quiet stretch)
const AREA_FOR := 2           # looks (one a second) in the same area before it counts, so passing by doesn't
const ART_FILES := 3          # students whose files carry the badges' pictures: one would do, but a headset can run flat
const STATE := "student_analytics"   # the key in a checkpoint that restore() reads by itself
## Line types with fields Core Portal insists on. A game's own line can't use these names.
const TAKEN := ["activity_join", "activity_leave", "item_shown", "answer_change", "answer_submit", "hint", "grab", "place",
	"content_dwell", "hmd_off", "hmd_on", "teacher_action", "quality", "learning", "badge_art", "tasks", "task_done", "area",
	"put_down", "talk", "guide_talk", "chose", "link_trouble", "pose", "launch", "checkpoint",
	"name_set", "result"]

## The run the student is in ("quiz#0", the second time "quiz#1"), or "". start() and finish() set it. A game with its own
## shared rules for this can set it directly instead.
var run := "":
	set(v):
		run = v
		if v != "":
			_open_file()
## The scene the student is in, when learning.json's areas belong to scenes. Set it when the scene changes.
var scene := ""
## The class's level, when learning.json's concepts belong to levels ("levels"). Set it when the teacher picks one.
var level := "":
	set(v):
		if level != v:
			level = v
			if _taught:
				_teach()
## True to write nothing: a teacher's headset, a replay, a menu.
var paused := false:
	set(v):
		paused = v
		if not v and run != "":
			_open_file()
## Write a practice file when Core Launcher isn't running the game. On in the editor, off in a build.
var practice := OS.has_feature("editor")
var practice_path := "user://student_analytics/practice.jsonl"
var practice_player := 1

## The Core Launcher SDK's autoload, or null.
var core: Node

var _visits := {}             # activity -> times this student has started it
var _attempts := {}           # item -> answers so far
var _done := {}               # job -> true, since the run started
var _taught := false
var _drawn := false
var _warned := {}
var _off := false
var _low := 0.0
var _offline_ms := -1
var _talk := 0.0
var _talk_t := 0.0
var _area := ""
var _area_seen := ""
var _area_n := 0
var _look := 0.0
var _pose := 0.0
var _file: FileAccess
var _seq := 1
var _clock := 0.0             # seconds since the practice run began

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	core = get_node_or_null("/root/Core")
	if core:
		core.connection_changed.connect(_on_link)
		core.session_started.connect(_on_started)
		if core.started:
			_on_started({})
	else:
		_begin.call_deferred()
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr:
		xr.session_visible.connect(_set_off.bind(true))     # lost focus: off the head, or the system menu
		xr.session_focussed.connect(_set_off.bind(false))
		xr.session_stopping.connect(_set_off.bind(true))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED: _set_off(true)
		NOTIFICATION_APPLICATION_RESUMED: _set_off(false)

func _on_started(resume: Dictionary) -> void:
	var was: Variant = resume.get(STATE)
	if was is Dictionary:
		restore(was)
	_begin()

func _begin() -> void:
	if StudentLearning.data().is_empty() and not FileAccess.file_exists(StudentLearning.path):
		_warn("learning", "there is no %s, so there can't be a class report. docs/2-learning-file.md says how to write one." % StudentLearning.path)
	if practice and not _live():
		_open_practice()
	_teach()
	if run != "":
		_open_file()   # back from a crash, partway through a run

# ---- What the student does ----

## The student went into an activity. Leaves the one they were in, if there is one. tasks: the jobs they were given.
func start(activity: String, tasks := []) -> void:
	if run != "":
		finish(false)
	var a := StudentLearning.code(activity)
	_visits[a] = int(_visits.get(a, 0)) + 1
	_done = {}
	run = "%s#%d" % [a, int(_visits[a]) - 1]
	line("activity_join", {"run": run})
	if not tasks.is_empty():
		give_tasks(tasks)

## The student left the activity they were in: true when they finished it.
func finish(completed: bool) -> void:
	if not _in_run("finish"):
		return
	line("activity_leave", {"run": run, "completed": completed})
	run = ""

## A challenge is in front of this student now, such as when they pick up its piece. How long they think is counted from
## here.
func shown(item: String) -> void:
	if _in_run("shown"):
		line("item_shown", {"run": run, "item": _item(item)})

## The student answered a challenge with their hands. Use the same item for a second go: the tries are counted for you.
## reason: a code from learning.json's "reasons" for what a wrong answer got wrong, if the game knows.
func answer(item: String, correct: bool, reason := "") -> void:
	if not _in_run("answer"):
		return
	var it := _item(item)
	_attempts[it] = int(_attempts.get(it, 0)) + 1
	var f := {"run": run, "item": it, "attempt": mini(int(_attempts[it]), 99), "correct": correct}
	if reason != "":
		f["reason"] = StudentLearning.code(reason)
	line("answer_submit", f)

## The student was given a hint for a challenge, or shown the answer.
func hint(item: String) -> void:
	if _in_run("hint"):
		line("hint", {"run": run, "item": _item(item)})

## The jobs this student was just given (codes), so the report can say whether they finished them all.
func give_tasks(tasks: Array) -> void:
	if _in_run("give_tasks") and not tasks.is_empty():
		line("tasks", {"run": run, "items": tasks.map(func(t): return StudentLearning.code(str(t)))})

## The student did one of their jobs. Written the first time in each run.
func task_done(task: String) -> void:
	var t := StudentLearning.code(task)
	if _in_run("task_done") and not _done.has(t):
		_done[t] = true
		line("task_done", {"run": run, "item": t})

## The student picked a thing up. id is that one thing's own ("carrot_3"); its numbers are left off to name its kind.
func grabbed(id: String) -> void:
	if _in_run("grabbed"):
		line("grab", {"run": run, "obj": kind_of(id), "thing": StudentLearning.code(id)})

## The student put a thing down where nobody judges it. A classmate picking it up next shows a hand-off.
func put_down(id: String) -> void:
	if _in_run("put_down"):
		line("put_down", {"run": run, "obj": kind_of(id), "thing": StudentLearning.code(id)})

## The student put a thing where it is right or wrong. If it answers a challenge, call answer() too.
func placed(id: String, correct: bool) -> void:
	if _in_run("placed"):
		line("place", {"run": run, "obj": kind_of(id), "thing": StudentLearning.code(id), "correct": correct})

## The student tried something nobody asked them to (a code from learning.json's "choices").
func tried(choice: String) -> void:
	var c := StudentLearning.code(choice)
	if c in TAKEN:
		push_warning("[student analytics] tried(\"%s\"): that name is one of the kit's own. Pick another code." % c)
	elif _in_run("tried"):
		line(c, {"run": run})

## The student picked an option that has no right answer (learning.json's "decision").
func chose(option: String) -> void:
	if _in_run("chose"):
		line("chose", {"run": run, "option": StudentLearning.code(option)})

## A round of a contest ended for this student: a game of tag, a race, two teams throwing. For badges against classmates
## (learning.json's "badges" with won, most or least). Call it once, for everyone who played, before finish().
## round_id: the same code on every headset in that round, and another one for the next round ("1", "2").
## numbers: how it went, by code ({"hits": 4, "outs": 1}). team: their team's code, if there are teams.
func result(round_id: String, won: bool, numbers := {}, team := "") -> void:
	if not _in_run("result"):
		return
	var f := {"run": run, "round": StudentLearning.code(round_id), "won": won}
	if team != "":
		f["team"] = StudentLearning.code(team)
	if not numbers.is_empty():
		f["numbers"] = {}
		for k in numbers:
			f.numbers[StudentLearning.code(str(k))] = numbers[k]
	line("result", f)

## The student walked into an area. Only for areas with no "rect": the others are noticed by themselves.
func entered(area: String) -> void:
	var a := StudentLearning.code(area)
	if run != "" and a != _area:
		_area = a
		line("area", {"run": run, "area": a})

## A guide said a line from this spot (in the world) for this many seconds, so the report can see who turned to listen.
func guide_spoke(who: String, at: Vector3, seconds: float) -> void:
	if run != "":
		line("guide_talk", {"run": run, "who": StudentLearning.code(who), "x": snappedf(at.x, 0.01), "z": snappedf(-at.z, 0.01),
			"ms": roundi(seconds * 1000.0)})

# ---- After a crash ----

## What the kit has counted so far. Put it in your checkpoint under StudentData.STATE and the kit takes it back by itself
## when the teacher taps Resume:  Core.checkpoint({"scene": scene, StudentData.STATE: StudentData.state()})
func state() -> Dictionary:
	return {"run": run, "visits": _visits.duplicate(), "attempts": _attempts.duplicate(), "done": _done.keys()}

func restore(s: Dictionary) -> void:
	_visits = (s.get("visits", {}) as Dictionary).duplicate()
	_attempts = (s.get("attempts", {}) as Dictionary).duplicate()
	_done = {}
	for t in s.get("done", []):
		_done[str(t)] = true
	run = str(s.get("run", ""))

# ---- Underneath ----

## One line in this student's file, as it is. The calls above are made of these; a game only needs it for a line of its own.
func line(type: String, fields := {}) -> void:
	if paused:
		return
	if _live():
		# The SDK's own calls where it has one, so a line always has the fields Core Portal insists on.
		match type:
			"activity_join": core.activity_join(fields.run)
			"activity_leave": core.activity_leave(fields.run, fields.completed, int(fields.get("score", -1)), int(fields.get("max_score", -1)))
			"item_shown": core.item_shown(fields.run, fields.item)
			"answer_submit": core.answer(fields.run, fields.item, int(fields.attempt), fields.correct, str(fields.get("reason", "")))
			"hint": core.hint(fields.run, fields.item)
			"hmd_off": core.hmd_off()
			"hmd_on": core.hmd_on()
			"quality": core.quality(fields.issue, int(fields.ms))
			"checkpoint": core.checkpoint(fields.state)
			_: core.event(type, fields)
	elif _file:
		var f := {"kind": "ev", "type": type}
		f.merge(fields)
		if type == "item_shown":
			f["phase"] = "main"
		_practice_line(f)
	else:
		return
	written.emit(type, fields)

## "carrot_3" is a "carrot": an id without its numbers.
static func kind_of(id: String) -> String:
	var keep := []
	for p in id.split("_"):
		if not p.is_valid_int():
			keep.append(p)
	return StudentLearning.code("_".join(keep) if not keep.is_empty() else id)

func _live() -> bool:
	return core != null and core.online and not core.watching

func _in_run(what: String) -> bool:
	if run == "":
		_warn(what, "%s() was called before start(), so nothing was written. Say which activity the student is in first." % what)
	return run != ""

func _item(item: String) -> String:
	var it := StudentLearning.code(item)
	var known: Dictionary = StudentLearning.data().get("items", {})
	if not known.is_empty() and not known.has(it):
		_warn(it, "the challenge \"%s\" isn't in learning.json, so the report can't say what it shows." % it)
	return it

func _warn(key: String, words: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning("[student analytics] " + words)

## What a file needs before a run says much: written now if it couldn't be at the start (paused, or no learning.json yet).
func _open_file() -> void:
	if not _taught:
		_teach()
	_give_art()

## What the experience teaches, at the start of the file, and again when the level changes (the last one counts).
func _teach() -> void:
	var d := StudentLearning.for_level(level)
	_taught = not d.is_empty() and not paused and (_live() or _file != null)
	if _taught:
		line("learning", d)

## The pictures of the experience's own badges, once. They can be 48 KB each, so a few students' files carry them
## and Core Launcher takes them from any of the class's.
func _give_art() -> void:
	if _drawn or paused or not (_live() or _file) or not _carries_art():
		return
	_drawn = true
	var art := StudentLearning.badge_art()
	for id: String in art:
		line("badge_art", {"badge": id, "png": art[id]})

func _carries_art() -> bool:
	if not _live():
		return practice_player <= ART_FILES
	var ahead := 0
	for p in core.looks:   # every assigned student, by number
		if int(p) < int(core.player):
			ahead += 1
	return ahead < ART_FILES

func _process(delta: float) -> void:
	if not (_live() or _file):
		return
	_talk_t += delta
	if core and not _off and core.talk >= TALK_LEVEL:
		_talk += delta
	if _talk_t >= TALK_EVERY:
		if _talk >= 0.5 and run != "":
			line("talk", {"run": run, "ms": roundi(_talk * 1000.0)})
		_talk_t = 0.0
		_talk = 0.0
	_look += delta
	if _look >= 1.0:
		_look = 0.0
		_where()
	var g: Variant = core.graphics if core else null
	if g and g.refresh > 0 and not _off:
		if g.fps > 0.0 and g.fps < g.refresh * LOW_FPS:
			_low += delta
		elif _low > 0.0:
			if _low >= LOW_FOR:
				line("quality", {"issue": "low_fps", "ms": roundi(_low * 1000.0)})
			_low = 0.0
	if _file and not _live():
		_clock += delta
		_pose += delta
		if _pose >= 0.5:
			_pose = 0.0
			_practice_pose()

func _where() -> void:
	var head: Variant = _head()
	var a := StudentLearning.area_at(head.origin, scene) if head != null and not _off and run != "" else ""
	_area_n = _area_n + 1 if a == _area_seen else 1
	_area_seen = a
	if a != "" and _area_n >= AREA_FOR:
		entered(a)

## Where the student's head is in the world, or null with no camera. In the SDK's desktop test mode the camera on the
## screen follows behind the student, so the head is asked for.
func _head() -> Variant:
	var desk: Variant = core.get("desktop") if core else null
	if desk != null and is_instance_valid(desk) and is_instance_valid(desk.origin):
		return desk.head_global()
	var cam := get_viewport().get_camera_3d()
	return cam.global_transform if cam else null

func _set_off(off: bool) -> void:
	if off != _off:
		_off = off
		_low = 0.0
		line("hmd_off" if off else "hmd_on")

func _on_link(up: bool) -> void:
	if not up and _offline_ms < 0:
		_offline_ms = Time.get_ticks_msec()
	elif up and _offline_ms >= 0:
		var ms := Time.get_ticks_msec() - _offline_ms
		_offline_ms = -1
		line("link_trouble", {"issue": "offline", "ms": ms})

# ---- The practice file ----

func _open_practice() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(practice_path.get_base_dir()))
	_file = FileAccess.open(practice_path, FileAccess.WRITE)
	if _file == null:
		return
	_clock = 0.0
	_seq = 1
	# The header a laptop writes, with a made-up session and no student's name in it.
	_file.store_line(JSON.stringify({"kind": "header", "schema": "vrcore.headset/1", "session_id": "practice",
		"field_trip_id": "00000000-0000-4000-8000-000000000000", "player": practice_player, "player_count": practice_player,
		"first_name": "Practice", "device": "practice", "synthetic": true, "clock": "network_ms"}))
	print("[student analytics] no Core Launcher, so this is a practice run: ", ProjectSettings.globalize_path(practice_path))

func _practice_line(f: Dictionary) -> void:
	f["seq"] = _seq
	f["t"] = roundi(_clock * 1000.0)
	_seq += 1
	_file.store_line(JSON.stringify(f))
	_file.flush()

func _practice_pose() -> void:
	var head: Variant = _head()
	if head == null:
		return
	var t: Transform3D = head
	var f := -t.basis.z
	_practice_line({"kind": "pose", "v": [snappedf(t.origin.x, 0.001), snappedf(-t.origin.z, 0.001), snappedf(t.origin.y, 0.001),
		snappedf(fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0), 0.1), snappedf(rad_to_deg(-asin(clampf(f.y, -1.0, 1.0))), 0.1)]})

func _exit_tree() -> void:
	if _file:
		_file.store_line(JSON.stringify({"kind": "footer", "seq": _seq, "t": roundi(_clock * 1000.0), "last_seq": _seq - 1}))
		_file = null
