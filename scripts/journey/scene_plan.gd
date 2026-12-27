class_name ScenePlan
extends RefCounted
## One place of a Journey as data: what moves, what is carried where, the stations and their signs, the doors. The
## scenery (JourneyWorld), each student's copies (SceneKit), the shared rules, the simulated students and the checks
## (tools/journey_check.gd) all read the same plan, so a thing is written down once.
##
## A place's plan is a script that extends this and says only what it has, each as a const:
##
##   MOVERS   things on a path that a student catches: {"id", "title", "model", "path": [[x, y, height, pause s], ...],
##            "life": scale on the path, "study": scale in the hand, "times": how many times bigger than real it is
##            shown, "speed": m/s, "smooth": curved or straight legs, "hop", "flutter", "follow", "per_seat",
##            "on_ground": true (checked: it touches what it walks on), "sound"}
##   PIECES   things to carry: {"id", "track", "model", "scale", "at": a SPOTS key or [x, y, height], "label",
##            "goes": [slot ids that are right], "station": where a piece with no right slot is judged}
##   TAKE_APARTS  things to pull apart where they stand: {"id", "track", "model", "scale", "at", "after": a mark}
##   STATIONS {id: {"rect": [x0, x1, y0, y1], "top": height, "track", "first": what to do, "more": "%d of %d ...",
##            "done": the finish, "hint": after a wrong try, "slots": {slot id: [x, y, radius, "patch" or "spread"]}}}
##   JOBS     body part jobs: {"id", "text", "parts": [part labels that do it], "station", "at": [x, y]}
##   SPOTS    stands a piece waits on: {key: [x, y, height]}
##   SOLIDS   anything else solid: ["rect", x0, x1, y0, y1, top] or ["circ", x, y, r, top]
##   GUIDES   the guide trio's places: {"leader": [x, y, facing degrees], ...}, outside the gym's walls
##   EXTRA_MARKS  marks a kit of the game's own gives: [["name", "track"], ...]
##   CORE     what opens the way on: {"found": 2, "apart": 1}
##   DOOR, WAY_IN_ZONE, WAY_BACK   floor rects, where the usual ones don't suit
##
## Places are written on the floor plan: x metres from the west wall (0 to 12), y metres from the south wall (0 to 18).
## fp() turns that into the gym's frame. Marks and answers are numbered from the lists above in order, so add to the
## end of a list once real classes have played.

const FLOOR_W := 12.0
const FLOOR_L := 18.0
const STAND_R := 0.16          # a stand's radius
## Where the ways on and back are on every floor plan (docs/journey.md): out at the north, in at the south, which is
## where JourneyHall's own route begins and ends. Every place shares the floor, so these stay the same in all of them.
const STD_DOOR := [5.4, 6.6, 14.9, 16.4]
const STD_WAY_IN_ZONE := [4.6, 7.4, 0.0, 2.9]
const STD_WAY_BACK := [5.0, 7.0, 0.0, 0.75]

var _memo := {}

static func fp(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3(x - FLOOR_W * 0.5, h, FLOOR_L * 0.5 - y)

## The floor plan point under a gym point.
static func floor_xy(p: Vector3) -> Vector2:
	return Vector2(p.x + FLOOR_W * 0.5, FLOOR_L * 0.5 - p.z)

static func in_rect(q: Vector2, r: Array, margin := 0.0) -> bool:
	return q.x >= float(r[0]) - margin and q.x <= float(r[1]) + margin and q.y >= float(r[2]) - margin and q.y <= float(r[3]) + margin

static func middle(r: Array) -> Vector2:
	return Vector2((float(r[0]) + float(r[1])) * 0.5, (float(r[2]) + float(r[3])) * 0.5)

# ------------------------------------------------------------------ reading the lists
## One of the plan's consts, or `otherwise` when the plan doesn't have it.
func has_list(name: String, otherwise: Variant) -> Variant:
	var v: Variant = get(name)
	return v if v != null else otherwise

func movers() -> Array: return has_list("MOVERS", [])
func pieces() -> Array: return has_list("PIECES", [])
func take_aparts() -> Array: return has_list("TAKE_APARTS", [])
func stations() -> Dictionary: return has_list("STATIONS", {})
func jobs() -> Array: return has_list("JOBS", [])
func spots() -> Dictionary: return has_list("SPOTS", {})
func guides() -> Dictionary: return has_list("GUIDES", {})
func door() -> Array: return has_list("DOOR", STD_DOOR)
func way_in_zone() -> Array: return has_list("WAY_IN_ZONE", STD_WAY_IN_ZONE)
func way_back() -> Array: return has_list("WAY_BACK", STD_WAY_BACK)

func piece(id: String) -> Dictionary:
	for p: Dictionary in pieces():
		if str(p.id) == id:
			return p
	return {}

# ------------------------------------------------------------------ marks and answers
## The mark a piece earns in its right slot ("" for none), and the answer its tries are kept under.
static func piece_mark(p: Dictionary) -> String:
	return str(p.get("mark", "place_" + str(p.id) if not (p.get("goes", []) as Array).is_empty() else ""))

static func piece_answer(p: Dictionary) -> String:
	var judged := not (p.get("goes", []) as Array).is_empty() or p.has("station")
	return str(p.get("answer", p.id if judged else ""))

static func apart_mark(t: Dictionary) -> String:
	return str(t.get("mark", "apart_" + str(t.id)))

## Every mark a student can earn here: [[name, track], ...], numbered by its place in the list.
func marks() -> Array:
	if not _memo.has("marks"):
		var out := [["achievement", ""]]   # first, so its number never changes
		for m: Dictionary in movers():
			out.append(["find_" + str(m.id), str(m.get("track", "always"))])
			out.append(["apart_" + str(m.id), str(m.get("track", "always")) if m.get("parts", true) else ""])
		for j: Dictionary in jobs():
			out.append([str(j.id), str(j.get("track", "always"))])
		for p: Dictionary in pieces():
			if piece_mark(p) != "":
				out.append([piece_mark(p), str(p.get("track", "always"))])
		for t: Dictionary in take_aparts():
			out.append([apart_mark(t), str(t.get("track", "always"))])
		out.append_array(has_list("EXTRA_MARKS", []))
		_memo.marks = out
	return _memo.marks

func mark(name: String) -> int:
	var all := marks()
	for i in all.size():
		if all[i][0] == name:
			return i
	return -1

func answers() -> Array:
	if not _memo.has("answers"):
		var out := []
		for j: Dictionary in jobs():
			out.append(str(j.id))
		for p: Dictionary in pieces():
			if piece_answer(p) != "" and not piece_answer(p) in out:
				out.append(piece_answer(p))
		out.append_array(has_list("EXTRA_ANSWERS", []))
		_memo.answers = out
	return _memo.answers

func answer(name: String) -> int:
	return answers().find(name)

## The first jobs, that open the way on: CORE's number of movers found and pulled apart (2 and 1 where the plan has
## that many). Override for a scene with first jobs of its own.
func core_done(got: Array) -> bool:
	var core: Dictionary = has_list("CORE", {"found": 2, "apart": 1})
	var found := 0
	var apart := 0
	for m: Dictionary in movers():
		if mark("find_" + str(m.id)) in got:
			found += 1
		if mark("apart_" + str(m.id)) in got:
			apart += 1
	return found >= mini(int(core.get("found", 0)), movers().size()) and apart >= mini(int(core.get("apart", 0)), movers().size())

## Everything a student can do here with the tracks that are on: the scene's achievement.
func all_done(got: Array, tracks_on: Dictionary) -> bool:
	var all := marks()
	for i in all.size():
		var tr: String = all[i][1]
		if tr != "" and bool(tracks_on.get(tr, true)) and not i in got:
			return false
	return true

# ------------------------------------------------------------------ where things are (gym frame)
func spot(at: Variant) -> Vector3:
	var s: Variant = spots().get(at) if at is String else at
	return fp(float(s[0]), float(s[1]), float(s[2])) if s is Array else Vector3.ZERO

func station_top(id: String) -> float:
	return float((stations().get(id, {}) as Dictionary).get("top", 0.0))

## Every slot a piece can go in: id -> [middle, radius, "patch" or "spread" or ""].
func slots() -> Dictionary:
	if not _memo.has("slots"):
		var out := {}
		for sid in stations():
			var st: Dictionary = stations()[sid]
			var sl: Dictionary = st.get("slots", {})
			for id in sl:
				var s: Array = sl[id]
				out[id] = [fp(float(s[0]), float(s[1]), float(st.get("top", 0.0))), float(s[2])] + ([str(s[3])] if s.size() > 3 else [])
		_memo.slots = out
	return _memo.slots

## The station a piece is judged at: any slot there counts as a try. "" for a piece that isn't judged.
func station_of(p: Dictionary) -> String:
	if p.has("station"):
		return str(p.station)
	var goes: Array = p.get("goes", [])
	if goes.is_empty():
		return ""
	for sid in stations():
		if (stations()[sid].get("slots", {}) as Dictionary).has(goes[0]):
			return str(sid)
	return ""

func slots_at(station: String) -> Array:
	return ((stations().get(station, {}) as Dictionary).get("slots", {}) as Dictionary).keys()

func job_slot(i: int) -> Vector3:
	var j: Dictionary = jobs()[i]
	return fp(float(j.at[0]), float(j.at[1]), station_top(str(j.station)))

## Everything solid on the floor: ["rect", x0, x1, y0, y1, top] or ["circ", x, y, r, top].
func solids() -> Array:
	if not _memo.has("solids"):
		var out: Array = (has_list("SOLIDS", []) as Array).duplicate()
		for sid in stations():
			var st: Dictionary = stations()[sid]
			if st.has("rect") and float(st.get("top", 0.0)) > 0.05:
				var r: Array = st.rect
				out.append(["rect", r[0], r[1], r[2], r[3], st.top])
		for k in spots():
			var s: Array = spots()[k]
			if float(s[2]) > 0.05:
				out.append(["circ", s[0], s[1], STAND_R, s[2]])
		_memo.solids = out
	return _memo.solids

## Whether a floor plan point at height h is inside something solid.
func in_solid(x: float, y: float, h: float, margin := 0.0) -> bool:
	for s: Array in solids():
		if h > float(s[-1]):
			continue
		if s[0] == "rect":
			if in_rect(Vector2(x, y), s.slice(1, 5), margin):
				return true
		elif Vector2(x - float(s[1]), y - float(s[2])).length() <= float(s[3]) + margin:
			return true
	return false

## Every spot a student stops at, for the simulated students and the crowding check: {"at": floor plan point,
## "stay": seconds, "track", "what"}. A piece's stand and its slot follow each other ("then").
func visits() -> Array:
	var out: Array = []
	for m: Dictionary in movers():
		for c in m.path:
			out.append({"at": Vector2(float(c[0]), float(c[1])), "stay": 12.0, "track": str(m.get("track", "always")), "what": str(m.id), "one_of": str(m.id)})
	for j in jobs().size():
		var s := floor_xy(job_slot(j))
		out.append({"at": s, "stay": 6.0, "track": str(jobs()[j].get("track", "always")), "what": str(jobs()[j].id)})
	for p: Dictionary in pieces():
		var v := {"at": floor_xy(spot(p.at)), "stay": 5.0, "track": str(p.get("track", "always")), "what": str(p.id)}
		var goes: Array = p.get("goes", [])
		if not goes.is_empty():
			v.then = floor_xy(slots()[goes[0]][0])
		out.append(v)
	for t: Dictionary in take_aparts():
		out.append({"at": floor_xy(spot(t.at)), "stay": 15.0, "track": str(t.get("track", "always")), "what": str(t.id)})
	return out
