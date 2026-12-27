class_name ReadyUp
extends SimSystem
## A lobby to play in, everybody saying they are ready, and a start from a clean slate.
## Off until a game adds it.
##
##   var ready_up := sim.add_system("ready", ReadyUp.new()) as ReadyUp      in Game.install_sim
##   ready_up.settings = settings                                          the "Number of players" setting, if the game has it
##   ready_up.playing()                                                    in a rule: whether a round is on
##   ready_up.finish("won")                                                the round is over: back to getting ready
##   player.add_child(ReadyBoard.new().setup(player))                      in Game.install_player: the board with the button
##
## Before the first round and between two rounds nothing counts yet, so students can try everything. When all who are here are ready,
## and there are as many as the game is set for, COUNT_S seconds are counted down. Somebody who takes it back, joins or leaves starts
## that again. Then every system resets (Sim.start_over), so whatever was thrown about in the lobby is back in its place, and the
## round begins. The systems hear it as reset() and on_scene(), then `started`.
##
## A Play tab button {"id": "start_now"} starts without waiting, and "back_to_lobby" ends a round: put either in game.json "actions".
## Nothing starts with no headset in the game.

signal started
signal finished(how: String)

const COUNT_S := 5.0

var settings: PlaySettings     # how many players the game waits for, or null: whoever is here
var in_scene := ""             # only in this scene of the class, or "": in any
var on := false                # a round is being played
var rounds := 0                # how many have started
var how := ""                  # how the last one ended, as the game said it (finish)
var ready_seats := {}          # seat -> true
var count_s := -1.0            # seconds until it starts, or below 0: not counting
var _begins := false

func playing() -> bool:
	return on

func on_event(seat: int, kind: String, data: Dictionary) -> void:
	if kind != "ready" or on or sim.is_teacher(seat):
		return
	if bool(data.get("on", true)):
		ready_seats[seat] = true
	else:
		ready_seats.erase(seat)
		count_s = -1.0
	mark_dirty()

func on_control(kind: String, id: String, _players: Array) -> void:
	if kind != "action":
		return
	if id == "start_now" and not on and sim.headsets() > 0 and _here():
		begin()
	elif id == "back_to_lobby" and on:
		finish("stopped")

func on_scene(id: String) -> void:
	if in_scene != "" and id != in_scene and on:
		finish("stopped")

func on_join(_seat: int) -> void:
	count_s = -1.0
	mark_dirty()

func on_leave(seat: int) -> void:
	ready_seats.erase(seat)
	count_s = -1.0
	mark_dirty()

func _here() -> bool:
	return in_scene == "" or sim.scene == in_scene

## How many have to be ready: everybody here, and at least as many as the game is set for.
func wanted() -> int:
	return maxi(sim.students().size(), settings.count if settings else 0)

func step(dt: float) -> void:
	if on or not _here():
		return
	var all := sim.students()
	if sim.headsets() == 0 or all.is_empty() or all.size() < wanted() or not all.all(func(s): return ready_seats.has(int(s))):
		if count_s >= 0.0:
			count_s = -1.0
			mark_dirty()
		return
	var was := ceili(count_s)
	count_s = COUNT_S if count_s < 0.0 else count_s - dt
	if count_s <= 0.0:
		begin()
	elif ceili(count_s) != was:
		mark_dirty()

## The round starts now, everything in its place.
func begin() -> void:
	_begins = true
	sim.start_over()
	_begins = false
	Analytics.log_event("facilitator", {"action": "round", "n": rounds})
	started.emit()
	mark_dirty()

## The round is over. What it left behind stays to be looked at until the next one starts.
func finish(how_it_ended := "") -> void:
	if not on:
		return
	on = false
	how = how_it_ended
	ready_seats = {}
	count_s = -1.0
	finished.emit(how)
	mark_dirty()

func state() -> Dictionary:
	var seats := ready_seats.keys()
	seats.sort()
	return {"on": on, "round": rounds, "how": how, "ready": seats, "wanted": wanted(), "count": snappedf(count_s, 0.1)}

## Sim.start_over (a round begins, or another floor) and the facilitator's restart both come here.
func reset() -> void:
	on = _begins
	rounds = rounds + 1 if _begins else 0
	how = ""
	ready_seats = {}
	count_s = -1.0
