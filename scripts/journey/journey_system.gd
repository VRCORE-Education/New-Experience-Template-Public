class_name JourneySystem
extends SimSystem
## A Journey's shared rules ("journey"): where each student is, what each has done in each scene, which tracks the
## teacher switched on, and what each student is holding (so classmates see a gold ghost of it). Every headset draws
## from this; everything else (the movers' paths, the doors, the sparkle, the signs) is each headset's own view of
## these few facts.
##
## Each student plays at their own pace with their own copies of everything, so nothing here is
## fought over: a student's marks are theirs alone. The teacher's scene buttons in the Play tab move the whole class;
## otherwise a student moves by walking through a door.
##
## Events (from a student's headset):
##   "where" {w}            now in place w (a row of Journey.places)
##   "mark"  {s, m}         did mark m of scene s (s a place number, m an index into its plan's marks())
##   "try"   {s, k, ok, w}  a try at answer k (plan.answers()): right or not, and which wrong spot (w, -1 for none)
##   "hold"  {h, o, a}      hand h (0 left, 1 right) now holds o ("" for nothing), a = 1 when pulled apart
##
## State: {"where": {"<seat>": w}, "marks": {"<seat>": {"<scene>": [m, ...]}}, "tracks": {"<track>": 1},
##         "holds": {"<seat>": [o_left, a_left, o_right, a_right]}, "tries": {"<seat>": {"<scene>": {"<k>": [n, first_ok]}}}}

const MAX_ID := 40   # longest thing id in a "hold" event

var where := {}
var marks := {}
var tries := {}
var tracks := {}
var holds := {}
var given := {}   # "<seat>" -> the places whose tasks that student has been given (Student Analytics)

func _init() -> void:
	reset()

func on_event(seat: int, kind: String, data: Dictionary) -> void:
	var key := str(seat)
	match kind:
		"where":
			var w := int(data.get("w", -1))
			if not Journey.valid(w) or int(where.get(key, -2)) == w:
				return
			where[key] = w
			_arrived(seat, w)
			holds.erase(key)   # a place change lets go of everything (it floats home)
			mark_dirty()
		"mark":
			var sk := Journey.key_of(int(data.get("s", -1)))
			var m := int(data.get("m", -1))
			if sk == "" or m < 0 or m >= Journey.MAX_MARKS:
				return
			var mine: Dictionary = marks.get(key, {})
			var list: Array = mine.get(sk, [])
			if m in list:
				return
			list.append(m)
			list.sort()
			mine[sk] = list
			marks[key] = mine
			_marked(seat, int(data.get("s", -1)), m)
			mark_dirty()
		"try":
			var s := int(data.get("s", -1))
			var sk := Journey.key_of(s)
			var k := int(data.get("k", -1))
			if sk == "" or k < 0 or k >= Journey.MAX_MARKS:
				return
			var ok := int(data.get("ok", 0)) == 1
			var mine: Dictionary = tries.get(key, {})
			var per: Dictionary = mine.get(sk, {})
			var rec: Array = per.get(str(k), [0, 0])
			if int(rec[0]) == 0:
				rec = [0, 1 if ok else 0]
			rec[0] = int(rec[0]) + 1
			per[str(k)] = rec
			mine[sk] = per
			tries[key] = mine
			mark_dirty()
			_answer(seat, s, k, ok, int(data.get("w", -1)))
		"hold":
			var h := int(data.get("h", -1))
			var o := str(data.get("o", ""))
			if h < 0 or h > 1 or o.length() > MAX_ID:
				return
			var hs: Array = holds.get(key, ["", 0, "", 0])
			if o != "" and str(hs[h * 2]) != o:
				_picked(seat, o)
			hs[h * 2] = o
			hs[h * 2 + 1] = 1 if int(data.get("a", 0)) == 1 and o != "" else 0
			if hs[0] == "" and hs[2] == "":
				holds.erase(key)
			else:
				holds[key] = hs
			mark_dirty()

## Student Analytics (Core Portal): every try is an answer, right or wrong, named "<scene>_<answer>", with the reason
## "w<n>" for which wrong spot, so a report can tell one mistake from another. (The wrong spot was part of the name until
## 23 Dec 2026, so a right answer after a wrong one was numbered as a first try.) The station shows its hint after a wrong
## try, so that is a hint. Never the student's name; never a teacher's.
func _answer(seat: int, s: int, k: int, ok: bool, wrong: int) -> void:
	if sim == null or sim.is_teacher(seat):
		return
	var an := sim.system("analytics") as StudentAnalytics
	var plan := Journey.plan_of(s)
	var names: Array = plan.answers() if plan else []
	if an and k < names.size():
		var item := "%s_%s" % [Journey.key_of(s), names[k]]
		an.answer(seat, item, ok, "" if ok or wrong < 0 else "w%d" % wrong)
		if not ok:
			an.hint(seat, item)

func _analytics(seat: int) -> StudentAnalytics:
	return sim.system("analytics") as StudentAnalytics if sim and not sim.is_teacher(seat) else null

## A student is in a new place: the area they are in, and the scene's things to do as their tasks (each once).
func _arrived(seat: int, w: int) -> void:
	var an := _analytics(seat)
	if an == null or not Journey.valid(w):
		return
	an.area(seat, str(Journey.row(w).id))
	var plan := Journey.plan_of(w)
	if plan and an.run != "" and Journey.is_scene(w) and not (w in (given.get(str(seat), []) as Array)):
		given[str(seat)] = (given.get(str(seat), []) as Array) + [w]
		an.give_tasks(seat, plan.marks().filter(func(m: Array) -> bool:
			return str(m[1]) != "" and bool(tracks.get(str(m[1]), true))).map(func(m: Array) -> String:
			return "%s_%s" % [Journey.key_of(w), m[0]]))

func _marked(seat: int, s: int, m: int) -> void:
	var an := _analytics(seat)
	var plan := Journey.plan_of(s)
	if an and plan and m < plan.marks().size():
		an.task_done(seat, "%s_%s" % [Journey.key_of(s), plan.marks()[m][0]])

## A piece in a student's hand is the challenge in front of them, until they have it right.
func _picked(seat: int, id: String) -> void:
	var an := _analytics(seat)
	var w := int(where.get(str(seat), -1))
	var plan := Journey.plan_of(w)
	if an == null or plan == null or not Journey.is_scene(w):
		return
	var p := plan.piece(id)
	var ans := ScenePlan.piece_answer(p) if not p.is_empty() else ""
	if ans != "" and not (plan.mark(ScenePlan.piece_mark(p)) in marks_of({"marks": marks}, seat, Journey.key_of(w))):
		an.shown(seat, "%s_%s" % [Journey.key_of(w), ans])

func on_control(kind: String, id: String, _players: Array) -> void:
	var tr := kind.trim_prefix("setting_")
	if kind.begins_with("setting_") and tr in Journey.tracks:
		var on := 0 if id == "off" else 1
		if int(tracks.get(tr, 1)) != on:
			tracks[tr] = on
			mark_dirty()

## A scene picked in the Play tab moves every student there, wherever they were.
func on_scene(id: String) -> void:
	var w := Journey.place_of_scene(id)
	if w < 0:
		return
	for s in where.keys():
		where[s] = w
		_arrived(int(s), w)
	holds = {}
	mark_dirty()

## A student who joins in the middle starts where the class's scene is; one who comes back carries on.
func on_join(seat: int) -> void:
	if not where.has(str(seat)) and sim:
		where[str(seat)] = maxi(Journey.place_of_scene(sim.scene), 0)
		_arrived(seat, int(where[str(seat)]))
		mark_dirty()

func on_leave(seat: int) -> void:
	holds.erase(str(seat))
	mark_dirty()

func state() -> Dictionary:
	return {"where": where.duplicate(), "marks": marks.duplicate(true), "tracks": tracks.duplicate(),
		"holds": holds.duplicate(true), "tries": tries.duplicate(true)}

func reset() -> void:
	where = {}
	marks = {}
	tries = {}
	holds = {}
	given = {}
	tracks = {}
	for tr in Journey.tracks:
		tracks[str(tr)] = 1
	mark_dirty()

# ------------------------------------------------------------------ reading the state (any machine)
static func track_on(js: Dictionary, track: String) -> bool:
	return int((js.get("tracks", {}) as Dictionary).get(track, 1)) == 1

static func marks_of(js: Dictionary, seat: int, scene_key: String) -> Array:
	var out: Array = []
	for m in ((js.get("marks", {}) as Dictionary).get(str(seat), {}) as Dictionary).get(scene_key, []):
		out.append(int(m))
	return out

## A seat's place, or -1.
static func where_of(js: Dictionary, seat: int) -> int:
	return int((js.get("where", {}) as Dictionary).get(str(seat), -1))
