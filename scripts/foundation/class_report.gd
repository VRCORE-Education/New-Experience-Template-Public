class_name ClassReport
extends SimSystem
## The teacher's end-of-class report (docs/teacher-report.md): what the class did, scene by scene, and what each
## student did. The "report" system, added by the foundation after the game's own (Sim.install_systems), so every
## game has one; the game only gives it words (the hooks below, set in Game.install_sim).
##
## Every headset counts the same things from the same events (like every SimSystem), so every headset could write
## any student's part. Each one writes only its own student's line and the class's line into its own file
## (Analytics drops another seat's line under Core Launcher). On the laptop path the laptop writes them all.
##
## What it writes, each time the class leaves a reported scene, every two minutes of one (so a class that stops
## partway still has a report), and when the class reaches the last scene in game.json (the final one):
##   teacher_report_class   for the whole class: "title", "subtitle", "sections" [{"heading", "lines", "ask"}],
##                          "final", and "game" (the game's own numbers, from facts_for, for anyone who wants them)
##   teacher_report         for one student (seat, and "student_seat" in a Core Launcher file): "lines" (what they
##                          did, scene by scene, ready to print), "note" (for the teacher only, often empty), and
##                          "scenes" {scene: {"min", "acts": {activity: count}, "own"}}
## Core Launcher's Past sessions page prints them (Print class report), putting each student's first name from their
## file's header on their row. A name never goes in here.
##
## The report counts what students did, never how well: no scores, no grades.

## ------------------------------------------------------------------------------------------- the game's words
## All optional. Set in Game.install_sim; the Callables run on every machine, so they must be deterministic.
## The report's title. "" uses game.json's title: "<title>: class report".
static var title := ""
## Callable(scene_id) -> bool: whether a scene goes in the report. Unset: every scene that is an activity in Student
## Analytics (StudentAnalytics.activity_for: all but game.json's first, the lobby).
static var reported := Callable()
## Callable(scene_id, kind, data) -> String: the activity a student's event belongs to ("" to leave it out). Unset:
## a "grab" is the thing's word (its id up to the first "_": "block_0_2" is "block"), any other event its kind.
static var activity_of := Callable()
## Each activity in words, as it finishes "mostly ..." on the printout: {"block": "carried blocks to the basket"}.
## An activity not here reads "worked with the <activity>".
static var doing := {}
## Callable(sim: Sim, scene_id) -> Array of Strings: a few plain sentences on what the class did in that scene,
## from the game's own systems (sim.system("...")). Unset: none.
static var class_lines := Callable()
## Callable(sim: Sim, scene_id) -> String: one question for the class talk afterwards, built from what this class did.
static var ask_for := Callable()
## Callable(sim: Sim) -> Dictionary: the game's own numbers, kept in the class line for anyone who wants more.
static var facts_for := Callable()
## How a student's own (unshared) things they held are named on their line: "held 2 objects of their own".
static var own_word := "object"

## Events that are not work (picking things up counts, putting them down does not, so nothing counts twice).
const SKIP := ["home", "drop", "perf_level", "space", "welcomed", "aligned", "recentred", "room_warning",
	"room_layout", "own_held"]
const QUIET_MIN := 4.0      # minutes in a scene with nothing picked up before the teacher's note mentions it
const EVERY := 120.0        # seconds of a scene between reports

## A student's own things this headset's student held, by scene (filled by HeadsetAnalytics). A student's own copy
## is never sent to the class, so only this headset knows: only this headset's line has it.
static var my_own := {}

var here: Array = []         # seats in the session now
var seen: Array = []         # every seat that has been in it, in the order they came
var minutes := {}            # "seat" -> {scene: seconds}
var acts := {}               # "seat" -> {scene: {activity: count}}
var own := {}                # laptop path only: "seat" -> {scene: [ids]} (the laptop hears own_held)
var played: Array = []       # reported scenes this class has been in, in order
var scene := ""
var final := false           # the class has reached the last scene
var _next := EVERY
var _titles := {}
var _last := ""

func _ready() -> void:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	if g is Dictionary:
		if title == "":
			title = str(g.get("title", "New Experience")) + ": class report"
	for s in Sim._controls().get("scenes", []):
		_titles[str(s.get("id", ""))] = str(s.get("title", s.get("id", "")))
	var ids := Sim.scene_ids()
	_last = str(ids[ids.size() - 1]) if ids.size() > 1 else ""

func is_reported(id: String) -> bool:
	if reported.is_valid():
		return bool(reported.call(id))
	return StudentAnalytics.activity_for(id) != ""

func title_of(id: String) -> String:
	return str(_titles.get(id, id.capitalize()))

func on_scene(id: String) -> void:
	if _titles.is_empty():
		_ready()
	if is_reported(scene) and id != scene:
		write()
	scene = id
	_next = EVERY
	if is_reported(id) and not id in played:
		played.append(id)
	if id != "" and id == _last and not final:
		final = true
		write()
	mark_dirty()

func on_join(seat: int) -> void:
	if not seat in here:
		here.append(seat)
	if not seat in seen:
		seen.append(seat)

func on_leave(seat: int) -> void:
	here.erase(seat)

func on_event(seat: int, kind: String, data: Dictionary) -> void:
	if not is_reported(scene) or not seat in seen:
		return
	if kind == "own_held":
		var p := str(data.get("id", "")).left(40)
		var by: Dictionary = own.get(str(seat), {})
		var list: Array = by.get(scene, [])
		if p != "" and not p in list:
			list.append(p)
		by[scene] = list
		own[str(seat)] = by
		return
	if kind in SKIP:
		return
	var a := activity(scene, kind, data)
	if a == "":
		return
	var by: Dictionary = acts.get(str(seat), {})
	var here_acts: Dictionary = by.get(scene, {})
	here_acts[a] = int(here_acts.get(a, 0)) + 1
	by[scene] = here_acts
	acts[str(seat)] = by

func step(dt: float) -> void:
	if not is_reported(scene):
		return
	for seat in here:
		var by: Dictionary = minutes.get(str(seat), {})
		by[scene] = float(by.get(scene, 0.0)) + dt
		minutes[str(seat)] = by
	if sim and sim.scene_t >= _next:
		_next += EVERY
		write()

func reset() -> void:
	here = here.duplicate()
	minutes = {}
	acts = {}
	own = {}
	played = [scene] if is_reported(scene) else []
	final = false

## The activity an event belongs to, in this scene ("" to leave it out).
static func activity(scene_id: String, kind: String, data: Dictionary) -> String:
	if activity_of.is_valid():
		return str(activity_of.call(scene_id, kind, data))
	if kind == "grab":
		var id := str(data.get("id", ""))
		return Analytics.code(id.get_slice("_", 0)) if id != "" else ""
	return Analytics.code(kind)

func state() -> Dictionary:
	return {"played": played, "final": final}

func digest_data() -> Variant:
	return [here, seen, minutes, acts, played, final]

# ------------------------------------------------------------------------------------------------ writing

## Writes the class's line and every student's line (Analytics keeps only this headset's own student under Core
## Launcher). The last one in a file is the one that prints.
func write() -> void:
	Analytics.log_event("teacher_report_class", class_report())
	for seat: int in seen:
		if sim.is_teacher(seat):
			continue   # a teacher's headset (Sim.teachers) is not a student: no report line for it
		var r := student_report(seat)
		r["seat"] = seat
		r["student_seat"] = seat
		Analytics.log_event("teacher_report", r)

func class_report() -> Dictionary:
	var sections := []
	for id: String in played:
		var lines: Array = class_lines.call(sim, id) if class_lines.is_valid() else []
		var tl := sim.system("tasks") as TaskList
		var most := TaskList.ids_for(id).size()
		if tl and most > 0:   # each student's task list (TaskList): how many did every task
			var kids := seen.filter(func(x): return not sim.is_teacher(int(x)))
			var all := kids.filter(func(x): return tl.done_in(int(x), id) >= most).size()
			lines = lines + ["%d of %d %s did every task on their list." % [all, kids.size(), "student" if kids.size() == 1 else "students"]]
		var ask: String = str(ask_for.call(sim, id)) if ask_for.is_valid() else ""
		sections.append({"heading": title_of(id), "lines": lines, "ask": ask})
	var reportable := 0
	for id in Sim.scene_ids():
		if is_reported(str(id)):
			reportable += 1
	var took := seen.filter(func(x): return not sim.is_teacher(int(x))).size()
	var sub := "%d %s took part. Scenes played: %d of %d." % [took, "student" if took == 1 else "students",
		played.size(), reportable]
	if not final:
		sub += " The class had not reached the end when this was written."
	var facts: Dictionary = facts_for.call(sim) if facts_for.is_valid() else {}
	return {"title": title, "subtitle": sub, "sections": sections, "game": facts, "final": final}

func student_report(seat: int) -> Dictionary:
	var lines := []
	var quiet := []
	var scenes := {}
	var mine := Net.core and seat == Net.my_seat
	for id: String in played:
		var mins := float(minutes.get(str(seat), {}).get(id, 0.0)) / 60.0
		if mins < 0.5:
			continue
		var a: Dictionary = acts.get(str(seat), {}).get(id, {})
		var held: Array = (my_own.get(id, []) as Array) if mine else own.get(str(seat), {}).get(id, [])
		scenes[id] = {"min": snappedf(mins, 0.1), "acts": a.duplicate(), "own": held.size()}
		var line := "%s (%d min): " % [title_of(id), roundi(mins)]
		var order := a.keys()
		order.sort_custom(func(x, y): return int(a[x]) > int(a[y]) or (int(a[x]) == int(a[y]) and str(x) < str(y)))
		if order.is_empty():
			line += "watched and explored"
			if mins >= QUIET_MIN:
				quiet.append(title_of(id))
		else:
			line += "mostly " + words(str(order[0]))
			if order.size() > 1:
				line += "; also " + words(str(order[1]))
		var tl := sim.system("tasks") as TaskList
		var most := TaskList.ids_for(id).size()
		if tl and most > 0:
			line += "; did %d of %d tasks" % [mini(tl.done_in(seat, id), most), most]
		if held.size() > 0:
			line += "; held %d %s of their own" % [held.size(), own_word if held.size() == 1 else own_word + "s"]
		lines.append(line + ".")
	var note := ""
	if not quiet.is_empty():
		note = "Picked nothing up in %s. A check-in may help: it could be the headset's fit, the controllers, or not knowing what to do." % \
			_and(quiet)
	if lines.is_empty():
		lines.append("Joined, but was in no scene for long.")
	return {"lines": lines, "note": note, "scenes": scenes}

## An activity in words.
static func words(act: String) -> String:
	if doing.has(act):
		return str(doing[act])
	return "worked with the " + act.replace("_", " ")

static func _and(a: Array) -> String:
	if a.size() <= 1:
		return "".join(a)
	return ", ".join(a.slice(0, a.size() - 1)) + " and " + str(a[a.size() - 1])

## The game is closing, or a test is done: the hooks back to nothing (main.gd).
static func clear_hooks() -> void:
	title = ""
	reported = Callable()
	activity_of = Callable()
	doing = {}
	class_lines = Callable()
	ask_for = Callable()
	facts_for = Callable()
	own_word = "object"
	my_own = {}
