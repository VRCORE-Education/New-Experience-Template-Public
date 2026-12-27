class_name Proximity
extends Node3D
## Nobody bumps into anyone (goal G2, S5-G1). 36 students walk freely in a 12 x 18 m gym with the
## headset on; when another student is close and closing, make them impossible to miss:
##   - a warm glow round their body and a ring on the floor at their feet, placed in the world where
##     they stand (nothing head-locked, nothing that moves the view);
##   - a soft pulse in both controllers, at most once every PULSE_EVERY seconds per classmate.
## Uses the positions every headset already sends 20 times a second (Player's snapshot), so it costs
## nothing on the network and a few vector maths per classmate per frame.
## Shared player safety, run by player.gd.

## A warning pulse went off for a classmate standing at `at` (floor): for a game's own sound or tracking.
signal pulsed(at: Vector3)

const NEAR := 0.7            # metres between heads: closer than this and closing -> warn
const TOO_NEAR := 0.45       # closer than this -> warn even standing still
const CLEAR := 0.9           # the warning goes away beyond this (hysteresis, so it doesn't flicker)
const CLOSING := 0.15        # metres a second towards each other that counts as closing
const PULSE_EVERY := 2.0     # seconds between pulses for the same classmate
const MAX_SHOWN := 6
const COLOR := Color(1.0, 0.72, 0.3)

const AHEAD := 1.2           # seconds: warn when we'd come within MISS of each other this soon
const MISS := 0.6            # metres: the closest the two paths may come without a warning
const LOOK := 2.0            # metres: no prediction beyond this distance

## Whether to warn about a classmate at distance d (m), closing at speed c (m/s, positive when
## getting nearer), who on the current paths comes closest (dmin, m) in t_min seconds, given whether
## we already were. Pure, for tests.
static func should_warn(d: float, c: float, was: bool, dmin := INF, t_min := INF) -> bool:
	if d < TOO_NEAR:
		return true
	if d < NEAR and c > CLOSING:
		return true
	if d < LOOK and dmin < MISS and t_min >= 0.0 and t_min <= AHEAD:
		return true   # a fast approach, warned in time to stop
	return was and d < CLEAR

## Closest approach of two straight paths: [distance, seconds from now] for relative position r
## (them minus me) and relative velocity v.
static func closest(r: Vector3, v: Vector3) -> Array:
	var vv := v.length_squared()
	if vv < 0.0001:
		return [r.length(), INF]
	var t := -r.dot(v) / vv
	return [(r + v * maxf(t, 0.0)).length(), t]

var rig: Node   # Rig: head_pos(), haptic()
var knock := true   # the soft knock with each pulse. A game where players stand close all the time may turn it off
var _tracks := {}   # seat -> {"pos": Vector3 (floor), "vel": Vector3, "t": float, "warn": bool, "pulse_t": float, "glow": float}
var _clock := 0.0
var _glows: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var warned := 0     # how many are warned now (tests and the wrist)
var _me_prev := Vector3.INF
var _me_vel := Vector3.ZERO

func _ready() -> void:
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.cull_mode = BaseMaterial3D.CULL_FRONT   # the far inside of the shell: a soft halo round them
	glow_mat.albedo_color = Color(COLOR, 0.0)
	glow_mat.disable_fog = true
	var ring_mat := glow_mat.duplicate() as StandardMaterial3D
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	capsule.radial_segments = 16
	capsule.rings = 4
	var ring := TorusMesh.new()
	ring.inner_radius = 0.42
	ring.outer_radius = 0.5
	ring.rings = 24
	ring.ring_segments = 4
	for i in MAX_SHOWN:
		var g := MeshInstance3D.new()
		g.mesh = capsule
		g.material_override = glow_mat.duplicate()
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.visible = false
		add_child(g)
		_glows.append(g)
		var r := MeshInstance3D.new()
		r.mesh = ring
		r.material_override = ring_mat.duplicate()
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.visible = false
		add_child(r)
		_rings.append(r)

## The classmates drawn this snapshot: [{seat, head}] in scene coordinates (same place as us).
func update_others(others: Array) -> void:
	var seen := {}
	for p in others:
		var key = p.get("seat", p.get("key", 0))
		var h: Vector3 = p.head
		var floor_pos := Vector3(h.x, 0.0, h.z)
		seen[key] = true
		var tr: Dictionary = _tracks.get(key, {"pos": floor_pos, "vel": Vector3.ZERO, "t": _clock, "warn": false, "pulse_t": -99.0, "glow": 0.0, "head_y": h.y})
		var dt: float = _clock - float(tr.t)
		if dt > 0.01:
			var v: Vector3 = (floor_pos - (tr.pos as Vector3)) / dt
			tr.vel = (tr.vel as Vector3).lerp(v, 0.5)   # smoothed over a couple of snapshots
		tr.pos = floor_pos
		tr.t = _clock
		tr.head_y = h.y
		_tracks[key] = tr
	for key in _tracks.keys():
		if not seen.has(key):
			_tracks.erase(key)

func _process(delta: float) -> void:
	_clock += delta
	if rig == null:
		return
	var me: Vector3 = rig.head_pos()
	me.y = 0.0
	if _me_prev != Vector3.INF and delta > 0.0:
		_me_vel = _me_vel.lerp((me - _me_prev) / delta, minf(1.0, delta * 8.0))
	_me_prev = me
	var shown := []
	warned = 0
	for key in _tracks:
		var tr: Dictionary = _tracks[key]
		var pos: Vector3 = (tr.pos as Vector3) + (tr.vel as Vector3) * minf(_clock - float(tr.t), 0.1)   # glide between snapshots
		var to_me := me - pos
		var d := to_me.length()
		# closing speed: how fast the gap shrinks, from both our velocities
		var c := ((tr.vel as Vector3) - _me_vel).dot(to_me.normalized()) if d > 0.01 else 0.0
		var cl := closest(pos - me, (tr.vel as Vector3) - _me_vel)
		tr.warn = should_warn(d, c, tr.warn, cl[0], cl[1])
		tr.glow = move_toward(float(tr.glow), 1.0 if tr.warn else 0.0, delta / 0.15)
		if tr.warn:
			warned += 1
			if _clock - float(tr.pulse_t) >= PULSE_EVERY:
				tr.pulse_t = _clock
				if rig.has_method("haptic"):
					rig.haptic(0, 0.35, 0.12)
					rig.haptic(1, 0.35, 0.12)
				# a soft knock where the classmate stands, so you hear which way they are
				if knock:
					Tones.play_at(self, "knock", pos, -8.0, SoundReach.PERSONAL)
				pulsed.emit(pos)
		if tr.glow > 0.0:
			shown.append([d, pos, float(tr.glow), float(tr.head_y)])
	shown.sort_custom(func(a, b): return a[0] < b[0])
	for i in MAX_SHOWN:
		var on := i < shown.size()
		_glows[i].visible = on
		_rings[i].visible = on
		if on:
			var pos: Vector3 = shown[i][1]
			var k: float = shown[i][2]
			var tall: float = clampf(float(shown[i][3]) + 0.12, 1.0, 2.0)
			_glows[i].scale = Vector3(1, tall / 1.8, 1)
			_glows[i].global_position = pos + Vector3(0, tall * 0.5, 0)
			(_glows[i].material_override as StandardMaterial3D).albedo_color = Color(COLOR, 0.28 * k)
			_rings[i].global_position = pos + Vector3(0, 0.02, 0)
			(_rings[i].material_override as StandardMaterial3D).albedo_color = Color(COLOR, 0.7 * k)
