class_name SpectatorDirector
extends RefCounted
## The second screen's auto director (docs/spectator.md): nobody has to run the screen. Twice a
## second SpectatorView offers it the shots worth showing now, each with a score (how interesting) and the students
## it shows; the director picks one by rules that human esports observers follow:
##   - hold a shot at least MIN_HOLD seconds and at most MAX_HOLD; never cut away from a "busy" one (a moment playing);
##   - change only for something clearly better (SWITCH times the current shot's score);
##   - come back to the overhead shot every OVERHEAD_EVERY seconds or so, and whenever nothing else scores;
##   - spread the attention: a student shown in the last FAIR_S seconds counts for less, so every child gets a turn.
## Pure (no nodes, no clock of its own: step() is given the time that passed), so tests/test_spectator.gd runs a
## class's worth of made-up offers through it and checks those rules.
##
## An offer: {"key": a name unique to the shot ("chase:105", "side:2", "overhead"), "shot": SpectatorView.Shot,
## "seat": the student (0: none), "corner": a sideline corner, "score": float, "busy": true while it must not be cut}.

const MIN_HOLD := 4.0
const MAX_HOLD := 12.0
const OVERHEAD_EVERY := 30.0
const SWITCH := 1.3
const FAIR_S := 60.0
const BASE := 2.0               # what the overhead shot is always worth

var key := ""                   # the shot on screen now
var held := 0.0                 # seconds it has been on
var _score := 0.0
var _busy := false
var _t := 0.0
var _shown := {}                # seat -> when they were last on screen
var _overhead_at := 0.0         # when the overhead shot was last on

## How much a student counts for after being on screen `since` seconds ago: half just after, all after FAIR_S.
static func fairness(since: float) -> float:
	return 0.5 + 0.5 * clampf(since / FAIR_S, 0.0, 1.0)

## Time passes and the offers come in: the offer to cut to now, or {} to stay on the shot on screen.
func step(dt: float, offers: Array) -> Dictionary:
	_t += dt
	held += dt
	var current: Dictionary = {}
	for o in offers:
		if str(o.key) == key:
			current = o
	if not current.is_empty():
		_score = float(current.score)
		_busy = bool(current.get("busy", false))
	elif key != "":
		_busy = false   # its student left: free to go once held long enough
	if key != "":
		if _busy:
			return {}   # its moment is still playing
		if not current.is_empty() and held < MIN_HOLD:
			return {}
		if current.is_empty() and held < 1.0:
			return {}   # its student left: a moment on it, then on
	var best: Dictionary = {}
	var best_v := -1.0
	for o in offers:
		var v := worth(o)
		if str(o.key) == key and held >= MAX_HOLD:
			continue   # held long enough: something else now
		if v > best_v:
			best_v = v
			best = o
	if best.is_empty() or str(best.key) == key:
		return {}
	var now_v := worth(current) if not current.is_empty() and held < MAX_HOLD else 0.0
	if not current.is_empty() and held < MAX_HOLD and best_v < now_v * SWITCH:
		return {}
	_take(best)
	return best

## What an offer is worth now: its score, lowered for a student shown lately, and the overhead shot raised when it
## hasn't been on for a while.
func worth(o: Dictionary) -> float:
	var v := float(o.get("score", 0.0))
	var seat := int(o.get("seat", 0))
	if seat != 0 and _shown.has(seat):
		v *= fairness(_t - float(_shown[seat]))
	if str(o.get("key", "")) == "overhead":
		v = maxf(v, BASE)
		if _t - _overhead_at > OVERHEAD_EVERY:
			v += 3.0
	return v

func _take(o: Dictionary) -> void:
	key = str(o.key)
	held = 0.0
	_score = float(o.get("score", 0.0))
	_busy = bool(o.get("busy", false))
	var seat := int(o.get("seat", 0))
	if seat != 0:
		_shown[seat] = _t
	for s in o.get("also", []):
		_shown[int(s)] = _t
	if key == "overhead":
		_overhead_at = _t

## A person took the controls: whatever they picked is on screen now (the director takes over again later).
func taken_over(new_key: String) -> void:
	key = new_key
	held = 0.0
	_busy = false
