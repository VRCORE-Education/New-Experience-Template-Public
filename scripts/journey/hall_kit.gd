class_name HallKit
extends SceneKit
## One student's hallway: how far along it they are and what size that makes them. A hallway has no marks and no tries:
## nothing here reaches the shared rules, so a small game in its gallery (built in _build_extra by a kit that extends
## this) can be played as often as a student likes and never counts for or against them.

var s := 0.0                                     # metres along the path
var walk := HallWalk.new(JourneyHall.length())   # the size follows s smoothly

func hall() -> JourneyHall:
	return world as JourneyHall

## Which end the student comes in at.
func enter(from_end: bool) -> void:
	s = JourneyHall.length() if from_end else 0.0
	hall().grow(walk.enter(from_end))

## The student's head is at floor point q.
func follow(q: Vector2, delta: float) -> void:
	s = JourneyHall.progress(q, -1.0 if walk.fresh() else s)
	hall().grow(walk.follow(q, s, delta))

func at_start(q: Vector2) -> bool:
	return s < 4.0 and JourneyHall.at_start(q)

func at_end(q: Vector2) -> bool:
	return s > JourneyHall.length() - 4.0 and JourneyHall.at_far_end(q)

func _set_door(_open: bool, _live: bool) -> void:
	pass
