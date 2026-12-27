class_name TeacherNumbers
extends SimSystem
## The game's own numbers on the teacher's board, to try out while everybody plays: how long a round is, how fast something moves.
## Off until a game adds it. A whole game can be tuned this way between two rounds.
##
##   static func numbers() -> void:                                      in the game, called from install_world and from install_sim
##       TeacherNumbers.add("round_s", "Each round, seconds", 120.0, 10.0, 30.0, 600.0)
##                                       the words, the game's own number, one press of + or -, the least, the most
##   sim.add_system("numbers", TeacherNumbers.new())                     in install_sim; "Numbers" is then a page of the board
##   (sim.system("numbers") as TeacherNumbers).value("round_s")          in a rule
##   TeacherNumbers.value_in(player.state, "round_s")                    in what a headset draws
##
## A press goes through the class's log and only from a teacher, so every headset has the same number at the same step. What was changed stays
## when the game starts over by itself, and goes with "Back to normal" or the facilitator's restart.

static var list := {}          # id -> [words, the game's own number, step, least, most]

var values := {}               # id -> what a teacher made of it

func _init() -> void:
	stays = true

static func add(id: String, words: String, own: float, step: float, least: float, most: float) -> void:
	list[id] = [words, own, step, least, most]

static func clear() -> void:
	list = {}

func value(id: String) -> float:
	return float(values.get(id, list[id][1]))

static func value_in(st: Dictionary, id: String) -> float:
	var set_: Dictionary = ((st.get("systems", {}) as Dictionary).get("numbers", {}) as Dictionary).get("values", {})
	return float(set_.get(id, list[id][1]))

func on_teacher(_seat: int, data: Dictionary) -> void:
	if str(data.get("ask", "")) != "numbers":
		return
	var id := str(data.get("id", ""))
	if str(data.get("do", "")) == "normal":
		values = {}
	elif not list.has(id):
		return
	elif data.get("v") == null:
		values.erase(id)
	else:
		values[id] = snappedf(clampf(float(data.v), list[id][3], list[id][4]), 0.001)
	Analytics.log_event("facilitator", {"action": "number", "id": id, "v": data.get("v")})     # what was tried, to read back later
	mark_dirty()

func state() -> Dictionary:
	return {"values": values.duplicate()}

func reset() -> void:
	values = {}

## The board's page (TeacherBoard).
static func rows(st: Dictionary, _look: Dictionary, _me: int) -> Array:
	var set_: Dictionary = ((st.get("systems", {}) as Dictionary).get("numbers", {}) as Dictionary).get("values", {})
	var out := [["Everything", [["Back to normal", {"ask": "numbers", "do": "normal"}, set_.is_empty()]]]]
	for id: String in list:
		var it: Array = list[id]
		var v := value_in(st, id)
		var to := func(x: Variant) -> Dictionary: return {"ask": "numbers", "do": "value", "id": id, "v": x}
		out.append([it[0], [["-", to.call(maxf(v - it[2], it[3])), false, "This is the least" if v <= it[3] else ""], [words(v), {}, set_.has(id)],
			["+", to.call(minf(v + it[2], it[4])), false, "This is the most" if v >= it[4] else ""], ["Usual", to.call(null), not set_.has(id)]]])
	return out

static func words(v: float) -> String:
	return String.num(v, 3).trim_suffix(".0")
