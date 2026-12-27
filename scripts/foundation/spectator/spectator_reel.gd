class_name SpectatorReel
extends RefCounted
## Which moments of a session go in its highlights reel (docs/spectator.md, "The highlights reel"), from what
## happened when (SpectatorRecord.events). One reel per session, 60 to 120 seconds: an opening card, the best moments
## in order, a closing card. A moment's worth is the event's score, and a student not in the reel yet counts for
## more, so as many children as the time allows have their moment. Pure:
## tests/test_spectator.gd checks it.
##
## A clip: {"from", "to" (record times, seconds), "shot" (SpectatorView.Shot), "seat", "kind", "score"}.

const MAX_S := 110.0          # the moments' share of the reel (the cards come on top)
const GAP := 0.5              # seconds kept between two clips
const NEW_FACE := 1.6         # a moment's worth when its student isn't in the reel yet
const MIN_SCORE := 4.0        # a moment worth less than this (a thing picked up) only fills a short reel

## The clips for a session's events ([t, event] pairs, oldest first), best first until the time is used, then put
## back in the order they happened.
static func plan(events: Array, max_s := MAX_S) -> Array:
	var rest := moments_of(events)
	var chosen := []
	var used := 0.0
	var featured := {}
	while true:
		var best: Dictionary = {}
		var best_v := 0.0
		for m in rest:
			var len_s := float(m.to) - float(m.from)
			if used + len_s > max_s or _overlaps(m, chosen):
				continue
			var v := float(m.score) * (NEW_FACE if int(m.seat) != 0 and not featured.has(int(m.seat)) else 1.0)
			if v > best_v:
				best_v = v
				best = m
		if best.is_empty():
			break
		chosen.append(best)
		rest.erase(best)
		used += float(best.to) - float(best.from)
		if int(best.seat) != 0:
			featured[int(best.seat)] = true
	# the small moments (a turn on screen, a thing picked up) only when the big ones leave the reel short
	var big := 0.0
	for m in chosen:
		if float(m.score) >= MIN_SCORE:
			big += float(m.to) - float(m.from)
	if big > max_s * 0.5:
		chosen = chosen.filter(func(m): return float(m.score) >= MIN_SCORE)
	chosen.sort_custom(func(a, b): return float(a.from) < float(b.from))
	return chosen

## Every moment worth a clip, from the events.
static func moments_of(events: Array) -> Array:
	var out := []
	for pair in events:
		var t := float(pair[0])
		var e: Dictionary = pair[1]
		var seat := int(e.get("a", 0))
		var score := float(e.get("score", 3.0))
		match str(e.get("kind", "")):
			"scene":
				out.append(_clip(t + 0.5, t + 4.5, SpectatorView.Shot.OVERHEAD, 0, "scene", score))
			"grab":
				out.append(_clip(t - 1.0, t + 3.0, SpectatorView.Shot.CHASE, seat, "grab", score))
			"turn":   # the screen showed a student over their shoulder (SpectatorView's director)
				out.append(_clip(t + 0.5, t + 5.0, SpectatorView.Shot.CHASE, seat, "turn", score))
			_:
				if seat != 0:
					out.append(_clip(t - 3.5, t + 1.5, SpectatorView.Shot.CHASE if score < 7.0 else SpectatorView.Shot.EYES,
						seat, str(e.kind), score))
				else:
					out.append(_clip(t - 2.0, t + 2.0, SpectatorView.Shot.OVERHEAD, 0, str(e.kind), score))
	return out

static func _clip(from: float, to: float, shot: int, seat: int, kind: String, score: float) -> Dictionary:
	return {"from": maxf(0.0, from), "to": to, "shot": shot, "seat": seat, "kind": kind, "score": score}

static func _overlaps(m: Dictionary, chosen: Array) -> bool:
	for c in chosen:
		if float(m.from) < float(c.to) + GAP and float(c.from) < float(m.to) + GAP:
			return true
	return false

## The reel's length in seconds: its clips and the two cards.
static func length(clips: Array, cards_s: float) -> float:
	var s := cards_s
	for c in clips:
		s += float(c.to) - float(c.from)
	return s
