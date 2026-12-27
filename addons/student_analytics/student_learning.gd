class_name StudentLearning
extends RefCounted
## What this experience teaches, in its maker's own words: res://config/learning.json. Every part of the file is
## explained in docs/2-learning-file.md of the Student Analytics repository. Each student's session file carries a copy
## as its "learning" line, so the class report can be made on any laptop with nothing else to install.
##
## problems() says everything wrong with a file in plain sentences. tools/check_learning.py and the Unity kit's
## StudentLearning.cs hold the same rules; tests/cases proves all three agree, so change them together.

const PATH := "res://config/learning.json"
const ART := "res://config/badge_art.json"   # {"badge id": a square PNG in base64}, made by tools/badge_art.py
const MAX_BYTES := 24 * 1024      # it travels in one line, and a line can be 64 KB
const MAX_CONCEPTS := 6           # what fits on a student's page
const AGAINST := ["won", "most", "least"]   # what a badge against classmates can ask for
const NEEDS := ["solve", "chose", "jobs", "won", "most", "least"]
const MAX_BADGES := 12

static var path := PATH
static var art_path := ART
static var _data := {}
static var _read := ""

## What the file says, or {} when there is none: then there is nothing to report on, and no learning line is sent.
static func data() -> Dictionary:
	if _read != path:
		_read = path
		_data = {}
		if FileAccess.file_exists(path):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if v is Dictionary and shape(v).is_empty():
				_data = v
			else:
				push_warning("[student analytics] %s can't be used: %s" % [path, " ".join(shape(v)) if v is Dictionary else "it isn't valid JSON."])
	return _data

## Forgets the file, so the next data() reads it again.
static func clear() -> void:
	path = PATH
	art_path = ART
	_data = {}
	_read = ""

## What the file says for a class on this level ("" for a game with no levels): concepts of other levels, and the
## challenges that show nothing else, are left out, so nobody is told they missed something they were never offered.
static func for_level(level: String) -> Dictionary:
	var d := data()
	if d.is_empty() or level == "":
		return d
	var keep := {}
	var concepts := []
	for c: Dictionary in d.get("concepts", []):
		var levels: Array = c.get("levels", [level])
		if levels.has(level):
			keep[str(c.get("id", ""))] = true
			concepts.append(c)
	var items := {}
	var all: Dictionary = d.get("items", {})
	for code: String in all:
		var it: Dictionary = all[code]
		var shows := []
		for c in it.get("concepts", []):
			if keep.has(str(c)):
				shows.append(c)
		if not shows.is_empty():
			items[code] = it.merged({"concepts": shows}, true)
	return d.merged({"concepts": concepts, "items": items}, true)

## The badges' pictures, {"id": base64}, for the badges this experience has.
static func badge_art() -> Dictionary:
	var out := {}
	var badges: Array = data().get("badges", [])
	if badges.is_empty() or not FileAccess.file_exists(art_path):
		return out
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(art_path))
	if v is Dictionary:
		for b: Dictionary in badges:
			if v.has(b.get("id", "")):
				out[str(b.id)] = str(v[b.id])
	return out

## The area of this scene with a "rect" round a spot on the floor (Godot's own x and z), or "". The first one listed wins
## where two overlap.
static func area_at(p: Vector3, scene := "") -> String:
	for a: Dictionary in data().get("areas", []):
		if str(a.get("scene", scene)) != scene:
			continue
		var r: Variant = a.get("rect")
		if r is Array and r.size() == 4 and p.x >= float(r[0]) and p.x <= float(r[1]) and p.z >= float(r[2]) and p.z <= float(r[3]):
			return str(a.get("id", ""))
	return ""

## A short code for a line: small letters, numbers and _, 60 at most.
static func code(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" else "_"
	return out.left(60)

static func is_code(s: String, most := 60) -> bool:
	return s != "" and s.length() <= most and code(s) == s

## Parts of the file that are the wrong kind of thing. Nothing else is looked at until these are right.
static func shape(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for key: String in ["concepts", "activities", "areas", "topics", "badges"]:
		var v: Variant = d.get(key, [])
		if not v is Array or not (v as Array).all(func(e): return e is Dictionary):
			out.append("\"%s\" must be a list of { } entries." % key)
	for key: String in ["items", "choices"]:
		var v: Variant = d.get(key, {})
		if not v is Dictionary or not (v as Dictionary).values().all(func(e): return e is Dictionary):
			out.append("\"%s\" must be { } with one { } entry for each code." % key)
	for key: String in ["reasons", "decision"]:
		if not d.get(key, {}) is Dictionary:
			out.append("\"%s\" must be { }." % key)
	if not d.get("talk", []) is Array:
		out.append("\"talk\" must be a list of questions.")
	if not out.is_empty():
		return out
	var items: Dictionary = d.get("items", {})
	for c: String in items:
		if not items[c].get("concepts", []) is Array:
			out.append("The challenge %s needs \"concepts\" as a list." % c)
	var dec: Dictionary = d.get("decision", {})
	for key: String in ["options", "sides"]:
		var v: Variant = dec.get(key, {})
		if not v is Dictionary or (key == "options" and not (v as Dictionary).values().all(func(e): return e is Dictionary)):
			out.append("The decision's \"%s\" must be { }." % key)
	for b: Dictionary in d.get("badges", []):
		var need: Variant = b.get("need", [])
		var right := func(n: Variant) -> bool:
			return n is Dictionary and NEEDS.all(func(k): return not n.has(k) or n[k] is Array)
		if not need is Array or not (need as Array).all(right):
			out.append("The badge %s needs \"need\" as a list of { } entries, each with a list of codes." % _text(b.get("id")))
	return out

## Everything wrong with a learning file, in plain sentences. An empty list means it is ready.
static func problems(d: Dictionary) -> Array[String]:
	var out := shape(d)
	if not out.is_empty():
		return out
	var concepts: Array = d.get("concepts", [])
	var items: Dictionary = d.get("items", {})
	if concepts.is_empty():
		out.append("There are no concepts. Say what your experience teaches.")
	if concepts.size() > MAX_CONCEPTS:
		out.append("There are %d concepts, and a page holds %d." % [concepts.size(), MAX_CONCEPTS])
	var shown := {}
	for c: Dictionary in concepts:
		var id := _text(c.get("id"))
		if not is_code(id):
			out.append("The concept id \"%s\" can only have small letters, numbers and _." % id)
		if shown.has(id):
			out.append("Two concepts have the id %s." % id)
		shown[id] = 0
		if not _fits(c.get("title"), 44):
			out.append("The concept %s needs a title of 44 letters or fewer." % id)
		var ask := _text(c.get("ask"))
		if not ask.ends_with("?") or ask.length() > 150:
			out.append("The concept %s needs a question to talk about (\"ask\"), 150 letters or fewer, ending in a question mark." % id)
	for k: String in items:
		var it: Dictionary = items[k]
		if not is_code(k):
			out.append("The challenge \"%s\" can only have small letters, numbers and _." % k)
		if _text(it.get("title")) == "":
			out.append("The challenge %s needs a title." % k)
		var guess: Variant = it.get("guess", 0.2)
		if not _number(guess) or guess < 0.05 or guess > 0.6:
			out.append("The challenge %s needs a \"guess\" from 0.05 to 0.6." % k)
		var shows: Array = it.get("concepts", [])
		if shows.is_empty():
			out.append("The challenge %s doesn't say which concept it shows." % k)
		for c in shows:
			if shown.has(c):
				shown[c] += 1
			else:
				out.append("The challenge %s names a concept that isn't there: %s." % [k, c])
	for id: String in shown:
		if int(shown[id]) < 2:
			out.append("The concept %s has %d of the 2 challenges it needs at least." % [id, shown[id]])
	var reasons: Dictionary = d.get("reasons", {})
	for r: String in reasons:
		if not shown.has(reasons[r]):
			out.append("The reason %s names a concept that isn't there." % r)
	for pair: Array in [["activities", "activity"], ["areas", "area"]]:
		for a: Dictionary in d.get(pair[0], []):
			var id := _text(a.get("id"))
			if not is_code(id) or _text(a.get("title")) == "":
				out.append("The %s \"%s\" needs an id of small letters, numbers and _, and a title." % [pair[1], id])
			var r: Variant = a.get("rect")
			if r != null and not (r is Array and r.size() == 4 and r.all(_number) and r[0] < r[1] and r[2] < r[3]):
				out.append("The area %s needs its rect as [x from, x to, z from, z to]." % id)
	var topics := {}
	for t: Dictionary in d.get("topics", []):
		var id := _text(t.get("id"))
		topics[id] = 0
		if not is_code(id) or not _fits(t.get("title"), 30):
			out.append("The topic \"%s\" needs an id of small letters, numbers and _, and a title of 30 letters or fewer." % id)
	var choices: Dictionary = d.get("choices", {})
	for k: String in choices:
		var topic := _text(choices[k].get("topic"))
		if not is_code(k) or _text(choices[k].get("title")) == "" or not topics.has(topic):
			out.append("The choice \"%s\" needs a code of small letters, numbers and _, a title and one of the topics." % k)
		else:
			topics[topic] += 1
	for id: String in topics:
		if int(topics[id]) < 3:
			out.append("The topic %s has %d of the 3 choices it needs at least." % [id, topics[id]])
	var dec: Dictionary = d.get("decision", {})
	var options: Dictionary = dec.get("options", {})
	var sides: Dictionary = dec.get("sides", {})
	if not dec.is_empty() and (_text(dec.get("title")) == "" or _text(dec.get("start")) == "" or options.is_empty()):
		out.append("The decision needs a \"title\", a \"start\" and \"options\".")
	for k: String in options:
		if not is_code(k) or _text(options[k].get("title")) == "" or not sides.has(_text(options[k].get("side"))):
			out.append("The option \"%s\" needs a code of small letters, numbers and _, a title and one of the sides." % k)
	out.append_array(_badge_problems(d))
	if JSON.stringify(d, "", false).to_utf8_buffer().size() > MAX_BYTES:
		out.append("The file is over %d KB. Shorten the titles or take some choices out." % (MAX_BYTES / 1024))
	return out

static func _badge_problems(d: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var badges: Array = d.get("badges", [])
	if badges.size() > MAX_BADGES:
		out.append("There are %d badges, and a game can have %d." % [badges.size(), MAX_BADGES])
	var known := {
		"solve": (d.get("items", {}) as Dictionary).keys(),
		"chose": ((d.get("decision", {}) as Dictionary).get("options", {}) as Dictionary).keys(),
		"jobs": (d.get("activities", []) as Array).map(func(a): return a.get("id")),
	}
	known["won"] = known["jobs"]
	var seen := {}
	for b: Dictionary in badges:
		var id := _text(b.get("id"))
		if not is_code(id, 40):
			out.append("The badge id \"%s\" can only have small letters, numbers and _, 40 at most." % id)
		if seen.has(id):
			out.append("Two badges have the id %s." % id)
		seen[id] = true
		if not _fits(b.get("title"), 20):
			out.append("The badge %s needs a title of 20 letters or fewer." % id)
		if not _fits(b.get("why"), 70):
			out.append("The badge %s needs a sentence (\"why\") of 70 letters or fewer." % id)
		var needs: Array = b.get("need", [])
		if needs.is_empty():
			out.append("The badge %s doesn't say how to earn it (\"need\")." % id)
		for n: Dictionary in needs:
			var kinds := NEEDS.filter(func(k): return n.has(k))
			if kinds.size() != 1:
				out.append("Each need of the badge %s is one of solve, chose, jobs, won, most or least." % id)
				continue
			var codes: Array = n[kinds[0]]
			var against: bool = kinds[0] in AGAINST
			var compares: bool = against and kinds[0] != "won"
			if compares and not codes.all(func(c): return c is String and is_code(c)):
				out.append("The badge %s compares a number whose code isn't small letters, numbers and _." % id)
			for c in codes:
				if not compares and not c in known[kinds[0]]:
					out.append("The badge %s needs %s, which isn't there." % [id, c])
			var count: Variant = n.get("count", 1)
			if not _number(count) or count < 1 or count > codes.size():
				out.append("The badge %s has a \"count\" that its list can't reach." % id)
			if n.has("among") and not (compares and n.among is String and n.among == "team"):
				out.append("The badge %s has an \"among\" that isn't \"team\" beside most or least." % id)
			var beside: Variant = n.get("with", {})
			if n.has("with") and not (against and beside is Dictionary and (beside as Dictionary).keys().all(func(k): return is_code(str(k)) and _number(beside[k]))):
				out.append("The badge %s has a \"with\" that isn't a number for each code, beside won, most or least." % id)
			if against and is_same(n, needs[-1]) and "{n}" in _text(b.get("why")):
				out.append("The badge %s is for beating classmates, so its sentence can't have {n}. A page has no scores." % id)
	return out

static func _text(v: Variant) -> String:
	return (v as String).strip_edges() if v is String else ""

static func _fits(v: Variant, most: int) -> bool:
	return _text(v) != "" and _text(v).length() <= most

static func _number(v: Variant) -> bool:
	return v is float or v is int
