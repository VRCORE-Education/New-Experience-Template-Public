class_name PlaySettings
extends SimSystem
## Two settings of the Play tab many games want: how many players the game waits for, "because the
## game shouldn't always need a teacher", and a time limit, after which the game ends properly instead of being cut off. Off until a
## game adds it and puts the settings in game.json (docs/building-blocks.md has the lines to copy).
##
##   var settings := sim.add_system("settings", PlaySettings.new()) as PlaySettings
##   settings.expected()                 how many players the game is for
##   settings.time_up.connect(...)       the time limit is reached: end the round, say goodbye
##   settings.left()                     seconds until then, INF without a limit
##
## "players": "auto" counts who is here; "p1", "p2", ... is that many. "time_limit": "off", or "m" and the minutes, never under
## LEAST_MINUTES. Time runs without a limit too, so one can be set at any moment.

signal time_up

const LEAST_MINUTES := 30

## Seconds before the limit that time_up comes, for a game whose ending takes a while.
var ending_s := 0.0
## Returns whether time runs now. Without one it always does (never while the class is paused).
var counts := Callable()

var count := 0                 # how many players, or 0: as many as are here
var limit_s := 0.0             # or 0: no limit
var used_s := 0.0
var up := false

func _init() -> void:
	stays = true

func expected() -> int:
	return count if count > 0 else sim.students().size()

func left() -> float:
	return maxf(limit_s - ending_s - used_s, 0.0) if limit_s > 0.0 else INF

func on_control(kind: String, id: String, _players: Array) -> void:
	if kind == "setting_players":
		count = maxi(id.trim_prefix("p").to_int(), 0) if id.begins_with("p") else 0
	elif kind == "setting_time_limit":
		limit_s = maxi(id.trim_prefix("m").to_int(), LEAST_MINUTES) * 60.0 if id.begins_with("m") else 0.0
		up = up and left() <= 0.0      # a longer limit calls it off
	else:
		return
	mark_dirty()

## A facilitator lets them go on after the end: the limit counts from the start again.
func again() -> void:
	used_s = 0.0
	up = false
	mark_dirty()

func step(dt: float) -> void:
	if not counts.is_valid() or bool(counts.call()):
		used_s += dt
	if not up and left() <= 0.0:
		up = true
		mark_dirty()
		time_up.emit()

func state() -> Dictionary:
	return {"count": count, "expected": expected(), "limit": limit_s, "used": snappedf(used_s, 0.1), "up": up}

func reset() -> void:
	used_s = 0.0
	up = false
