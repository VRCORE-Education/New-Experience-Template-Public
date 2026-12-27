class_name AlignWatch
extends RefCounted
## Spots a headset whose floor is turned or shifted, with nobody having to check (S5-M1).
## Two real students can't stand inside each other, so when two headsets keep reporting heads closer
## than a body's width, at least one of them has its floor in the wrong place (a rectangle taken the
## wrong way round, a square a quarter turn off). The laptop runs this on the snapshots
## it already gets; the seat that keeps overlapping different classmates is the one to fix. With only
## two students in the room both are named, because either could be the turned one.
## Pure (no scene, no clock of its own), for tests: feed it snapshots and the time.

const NEAR := 0.30     # metres between two heads: closer than two bodies can stand
const HOLD := 2.0      # seconds they must stay that close (a hug or a whisper is shorter, or wider)
const FORGET := 180.0  # an overlap older than this no longer counts
const MIN_OTHERS := 2  # in a class: overlaps with this many different classmates name a seat

var _together := {}    # "a:b" -> seconds those two have been inside each other
var _hits := {}        # seat -> {other seat: time of the last overlap}
var flagged := {}      # seat -> time it was named (cleared by clear(seat) after a fresh alignment)

## players: snapshot entries ({seat, head, bot}); now: seconds. Returns the seats named just now.
func update(players: Array, dt: float, now: float) -> Array:
	var real := []
	for p in players:
		if not p.get("bot", false):
			real.append(p)
	var seen := {}
	for i in real.size():
		for j in range(i + 1, real.size()):
			var a: Dictionary = real[i]
			var b: Dictionary = real[j]
			var ha: Vector3 = a.head
			var hb: Vector3 = b.head
			if Vector2(ha.x - hb.x, ha.z - hb.z).length() >= NEAR:
				continue
			var key := _key(int(a.seat), int(b.seat))
			seen[key] = true
			_together[key] = float(_together.get(key, 0.0)) + dt
			if _together[key] >= HOLD and _together[key] - dt < HOLD:   # once per overlap
				_hit(int(a.seat), int(b.seat), now)
				_hit(int(b.seat), int(a.seat), now)
	for key in _together.keys():
		if not seen.has(key):
			_together.erase(key)
	var named := []
	for seat in _hits:
		var others: Dictionary = _hits[seat]
		for o in others.keys():
			if now - float(others[o]) > FORGET:
				others.erase(o)
		var enough := others.size() >= MIN_OTHERS or (real.size() <= 2 and others.size() >= 1)
		if enough and not flagged.has(seat):
			flagged[seat] = now
			named.append(seat)
	return named

## The seat aligned again (a new boundary): start counting afresh.
func clear(seat: int) -> void:
	flagged.erase(seat)
	_hits.erase(seat)
	for s in _hits:
		(_hits[s] as Dictionary).erase(seat)

func _hit(seat: int, other: int, now: float) -> void:
	if not _hits.has(seat):
		_hits[seat] = {}
	_hits[seat][other] = now

static func _key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]
