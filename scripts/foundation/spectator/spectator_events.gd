class_name SpectatorEvents
extends RefCounted
## What just happened in the class, for the second screen's feed, its director and the highlights reel
## (docs/spectator.md), worked out from the class's state as it arrives. Each event is
## {"kind", "a" (a seat, 0 for none), "text" (words for the feed, with %s for the student's first name, or ""),
##  "score" (how worth watching: 3 a thing picked up, 5 to 8 a moment the game names)}.
##
## The foundation's own: the class moving to another scene, and a student picking a shared thing up (no words, so
## it never fills the feed, but the director likes to see who's carrying something). The game adds its own moments
## with SpectatorView.events_for (the starter example: a block brought to the basket). First names are put in on the
## screen only (words()), from the session, never stored or logged.
## Pure over two states (step), so tests/test_spectator.gd checks it.

var _scene := ""
var _held := {}
var _last: Dictionary = {}

## The events between the last state and this one.
func step(st: Dictionary, titles: Dictionary) -> Array:
	var out := []
	var sc := str(st.get("scene", ""))
	if sc != _scene:
		if _scene != "":
			out.append({"kind": "scene", "a": 0, "text": "Now: " + str(titles.get(sc, sc.capitalize())), "score": 3.0, "scene": sc})
		_scene = sc
	var g: Dictionary = (st.get("systems", {}) as Dictionary).get("grab", {})
	var held: Dictionary = g.get("held", {})
	for id in held:
		var h: Array = held[id]
		if not _held.has(id) or int((_held[id] as Array)[0]) != int(h[0]):
			out.append({"kind": "grab", "a": int(h[0]), "text": "", "score": 3.0, "id": str(id)})
	_held = held.duplicate(true)
	if SpectatorView.events_for.is_valid() and not _last.is_empty():
		for e in SpectatorView.events_for.call(_last, st):
			var ev: Dictionary = (e as Dictionary).duplicate()
			ev["kind"] = str(ev.get("kind", "game"))
			ev["a"] = int(ev.get("a", 0))
			ev["text"] = str(ev.get("text", ""))
			ev["score"] = float(ev.get("score", 5.0))
			out.append(ev)
	_last = st
	return out

## An event in words for the feed, with the student's first name from `names` (Net.names). "" for one it doesn't show.
static func words(e: Dictionary, names: Dictionary) -> String:
	var text := str(e.get("text", ""))
	if text == "":
		return ""
	if text.contains("%s"):
		return text % name_of(names, int(e.get("a", 0)))
	return text

## A student's first name as the class sees it over their head, or "Student N" when the session has none yet.
static func name_of(names: Dictionary, seat: int) -> String:
	var n := str(names.get(seat, names.get(str(seat), "")))
	return n if n != "" else "Student %d" % seat
