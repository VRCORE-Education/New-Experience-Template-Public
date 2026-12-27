class_name PoseAim
extends RefCounted
## The way somebody points what they hold (Grabbable.aims, a flashlight), small enough to go with their position: the console passes
## on one whole number beside each player's head and hands, and says nothing of how a hand is turned.

const THERE := 1 << 19         # set for any direction, so that 0 is none

## A direction as a whole number of 20 bits, to about a third of a degree: which way round (10 bits) and how high (9 bits).
static func pack(aim: Vector3) -> int:
	if not aim.is_finite() or aim.length() < 0.5:
		return 0
	aim = aim.normalized()
	var turn := posmod(roundi(atan2(aim.x, aim.z) / TAU * 1024.0), 1024)
	var up := roundi((asin(clampf(aim.y, -1.0, 1.0)) / PI + 0.5) * 511.0)
	return THERE | (turn << 9) | up

static func unpack(n: int) -> Vector3:
	if (n & THERE) == 0:
		return Vector3.ZERO
	var turn := float((n >> 9) & 1023) / 1024.0 * TAU
	var up := (float(n & 511) / 511.0 - 0.5) * PI
	return Vector3(sin(turn) * cos(up), sin(up), cos(turn) * cos(up))

## Part of the way from one direction to another, turning rather than cutting across. With none to start from, the new one.
static func between(a: Vector3, b: Vector3, k: float) -> Vector3:
	if a == Vector3.ZERO or b == Vector3.ZERO or a.dot(b) < -0.99:
		return b
	return a.normalized().slerp(b.normalized(), k)
