class_name SimSystem
extends Node
## One piece of the shared rules: a score, who holds the ball, a vote, a timer. Make one by extending this,
## and add it in scripts/game/game.gd (install_sim) with sim.add_system("name", MySystem.new()).
##
## The same rules run on every headset under Core Launcher, so everything here must be deterministic:
##   - decide only from on_event, on_control, on_join/on_leave and step(dt), in the order they come;
##   - never read the local clock, a frame's length, Input, or anything only one headset has;
##   - for randomness use sim.rng("a name for this use"), never randf();
##   - keep state small (it goes to every headset in each state message) and plain (numbers, strings,
##     arrays and dictionaries, so JSON.stringify gives the same text everywhere).
##
## A headset reads what this system says from Net.state_received: state.systems[name] is state().

var sim: Sim
## True for what a facilitator or teacher has chosen: it stays when the game starts over by itself (Sim.start_over), as a new round or
## another floor does. The facilitator's restart still resets it.
var stays := false

## A student did something (Net.send_event(kind, data) on their headset). seat is who.
func on_event(_seat: int, _kind: String, _data: Dictionary) -> void:
	pass

## The facilitator chose something in the Play tab (any kind, including the Sim's own: "scene", "setting_x").
## players is the seats it is for, or empty for everyone.
func on_control(_kind: String, _id: String, _players: Array) -> void:
	pass

## A teacher's headset asked for something of the game's own (Sim._teacher_asks has checked the seat is a teacher).
func on_teacher(_seat: int, _data: Dictionary) -> void:
	pass

## The class moved to another scene (game.json "scenes").
func on_scene(_id: String) -> void:
	pass

## A student joined or left the session, in seat order on every headset.
func on_join(_seat: int) -> void:
	pass

func on_leave(_seat: int) -> void:
	pass

## Class time moved on by dt seconds (0.1 under Core Launcher). Not called while the class is paused.
func step(_dt: float) -> void:
	pass

## What every headset needs to draw this system. Sent with each state message.
func state() -> Dictionary:
	return {}

## What has to agree across headsets, for the digest. By default the whole state.
func digest_data() -> Variant:
	return state()

## Start again from nothing (the facilitator's restart).
func reset() -> void:
	pass

## Something changed that headsets should see soon, not at the next routine state message (2 s).
func mark_dirty() -> void:
	if sim:
		sim.dirty = true
