class_name SpectatorView
extends Node3D
## The second screen (docs/spectator.md): a TV or projector in the gym showing the class from cameras of its own,
## with the scene, the clock and what just happened over them (SpectatorHud), and a highlights reel at the end
## (SpectatorReelMaker). Started with --role=spectator on a
## computer that can reach the facilitator laptop: it has no Player and no seat, and posts nothing.
##
## Players mode (the start): through each connected student's eyes in turn, CYCLE_S seconds each,
## in seat order, a short dissolve between students, never a teacher's headset. Space stays on this student, the left
## and right arrows go to the last and next one, P switches to the auto director's mixed shots and back. Any shot key
## below leaves Players mode too. --director starts on the director instead, --cycle=SECONDS sets the time per student.
##
## The window: F11 (or Alt+Enter) switches full screen and back. --fullscreen starts full screen, --screen=N opens it
## on screen N (1 is the main one, 2 a TV or projector plugged into the laptop), --screen=auto on the last screen, full
## screen when there are two (Core Launcher's Spectator pill starts it so). tools/spectator-window.bat starts it.
##
## Shots (keys on the spectator's keyboard):
##   1  Overhead: high above the middle of the gym looking down, the long side across the screen, drifting slowly
##   2  Eyes: one student's view, steadied (SpectatorTrack): a fifth of a second behind, the turn and tilt eased,
##      the horizon level, a calmer field of view
##   3  Chase: over that student's shoulder, eased more, their own avatar in shot
##   4  Sideline: high in a corner of the gym, panning slowly to keep the class in frame (again: the next corner)
##   5  Sweep: a slow circle round the whole gym, looking in
##   0  Free: fly anywhere (W A S D, Q down, E up, right mouse button to look, Shift faster)
##   Tab / Shift+Tab   the next / the last student;   A   the auto director on or off (on at the start)
##   H   clean (the top bar only);   Shift+H   no HUD at all;   M   make the highlights reel of the session so far
## Any shot key takes over for MANUAL_S seconds, then the director (SpectatorDirector) carries on.
## --spectate=overhead|eyes|chase|free|sideline|sweep[@SECONDS] starts in that shot (default 3 s in), --follow=SEAT
## on that student, --stills=FOLDER@SECONDS saves a picture that often, --reel-after=SECONDS makes the reel then quits.
##
## Changes of shot: a glide when the two spots are close, a dissolve between unrelated shots, and a drop from above
## into a student. Nothing here is a rule: this machine posts nothing, and every headset is unaffected.

enum Shot { OVERHEAD, EYES, CHASE, FREE, SIDELINE, SWEEP }

## ------------------------------------------------------------------ the game's say (Game.install_spectator)
## Callable(before: Dictionary, now: Dictionary) -> Array of events: the game's own moments between two class states,
## each {"kind", "a": seat or 0, "text": words with %s for the student's first name, "score": 5 to 8}. The starter
## example: "%s brought a block to the basket!".
static var events_for := Callable()
## Callable(state: Dictionary) -> String: one line under the top bar ("The class has brought 12 blocks").
static var status_for := Callable()
## Callable(state: Dictionary) -> String: the reel's closing card's line. Unset: the status line.
static var summary_for := Callable()
## The reel's music (an AudioStreamMP3's path), "" for none.
static var music := ""
## Callable(seat: int) -> String: where that student is, for the name card ("Masonry"). Unset: nothing.
static var place_for := Callable()

const GLIDE := 0.8
const GLIDE_M := 6.0
const DISSOLVE := 0.4
const DROP := 0.8
const MAX_TURN := 90.0
const FOV := 40.0
const EYES_FOV := 62.0
const CHASE_FOV := 55.0
const OVERHEAD_MARGIN := 1.15
const OVERHEAD_TILT := 10.0
const DRIFT_M := 0.6
const DRIFT_S := 40.0
const FREE_SPEED := 3.0
const LOOK_RAD := 0.004
const EYES_POS_TAU := 0.10
const EYES_YAW_TAU := 0.22
const EYES_PITCH_TAU := 0.35
const EYES_BACK := 0.10
const CHASE_TAU := 0.35
const CHASE_BACK := 2.3
const CHASE_UP := 0.9
const CHASE_SIDE := 0.6
const CHASE_AHEAD := 2.5
const SIDE_OUT := 1.2
const SIDE_UP := 6.0
const SIDE_TAU := 1.6
const SWEEP_UP := 6.5
const SWEEP_TURN_S := 75.0
const DIRECT_EVERY := 0.5
const MANUAL_S := 20.0
const HOT_S := 5.0            # seconds a moment keeps its student worth watching
const EYES_NEAR := 0.3        # metres: in a student's eyes, nothing nearer is drawn (their own head)
const CYCLE_S := 8.0          # seconds on each student in Players mode

var everyone: Classmates
var hud: SpectatorHud
var camera: Camera3D
var track := SpectatorTrack.new()
var events := SpectatorEvents.new()
var record := SpectatorRecord.new()
var reel: SpectatorReelMaker
var director := SpectatorDirector.new()
var auto := true
var replay := false
var shot := Shot.OVERHEAD
var follow := 0
var corner := 0
var state: Dictionary = {}       # the class's state as last heard
var state_at := 0.0              # this screen's time it was heard
var titles := {}                 # scene id -> title, from game.json
var first_scene := ""
var last_scene := ""

var _wall_us := 0
var _t := 0.0
var _from := Transform3D.IDENTITY
var _from_fov := FOV
var _glide := 1.0
var _glide_len := GLIDE
var _drop := -1.0
var _free := Transform3D.IDENTITY
var _free_set := false
var _yaw := 0.0
var _pitch := -0.5
var _looking := false
var _sp := Vector3.INF
var _sy := 0.0
var _sx := 0.0
var _cp := Vector3.INF
var _cl := Vector3.ZERO
var _act := Vector3.INF
var _spread := 4.0
var _manual_until := -1.0
var _direct_t := 0.0
var _stills_dir := ""
var _stills_every := 3.0
var _stills_t := 0.0
var _stills_n := 0
var _hot := {}                   # seat -> [until when, score]
var players_mode := true         # each student's eyes in turn (the start); false: the auto director's mixed shots
var cycle_s := CYCLE_S
var hold := false                # Space: stay on this student
var _cycle_t := 0.0

func _ready() -> void:
	var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
	if g is Dictionary:
		var list: Array = g.get("controls", {}).get("scenes", [])
		for s in list:
			titles[str(s.get("id", ""))] = str(s.get("title", ""))
		if not list.is_empty():
			first_scene = str(list[0].get("id", ""))
			last_scene = str(list[list.size() - 1].get("id", ""))
	camera = Camera3D.new()
	camera.name = "SpectatorCamera"
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 400.0
	add_child(camera)
	camera.make_current()
	camera.global_transform = overhead_xform(0.0)
	hud = SpectatorHud.new()
	hud.name = "SpectatorHud"
	hud.view = self
	add_child(hud)
	Net.snapshot_received.connect(func(players: Array):
		track.add(players, _t)
		if not replay:
			record.add_snapshot(_t, players))
	Net.state_received.connect(_on_state)
	reel = SpectatorReelMaker.new()
	reel.name = "Reel"
	reel.view = self
	add_child(reel)
	_window_args()
	for arg in OS.get_cmdline_user_args():
		if arg == "--director":
			players_mode = false
		if arg.begins_with("--cycle="):
			cycle_s = maxf(2.0, float(arg.trim_prefix("--cycle=")))
		if arg.begins_with("--stills="):
			var bits := arg.trim_prefix("--stills=").split("@")
			_stills_dir = bits[0]
			_stills_every = float(bits[1]) if bits.size() > 1 else 3.0
			DirAccess.make_dir_recursive_absolute(_stills_dir)
		if arg.begins_with("--reel-after="):
			get_tree().create_timer(float(arg.trim_prefix("--reel-after="))).timeout.connect(reel.make)
			reel.finished.connect(func(_path: String): get_tree().quit(), CONNECT_ONE_SHOT)
		if arg.begins_with("--spectate="):
			var bits := arg.trim_prefix("--spectate=").split("@")
			var names := ["overhead", "eyes", "chase", "free", "sideline", "sweep"]
			if names.has(bits[0]):
				var s: Shot = names.find(bits[0]) as Shot
				auto = false
				players_mode = false
				get_tree().create_timer(float(bits[1]) if bits.size() > 1 else 3.0).timeout.connect(func(): set_shot(s, _arg_follow()))
	if Core.perf:
		_hide_perf()
	else:
		Core.tools_ready.connect(_hide_perf, CONNECT_ONE_SHOT)

func _on_state(st: Dictionary) -> void:
	if st.has("audio") and st.size() <= 1:
		return
	state = st
	state_at = _t
	if not replay:
		record.add_state(_t, st)
	for e in events.step(st, titles):
		hud.on_event(e)
		if not replay:
			record.add_event(_t, e)
		var seat := int(e.get("a", 0))
		if seat != 0:
			var was: Array = _hot.get(seat, [0.0, 0.0])
			_hot[seat] = [_t + HOT_S, maxf(float(e.score), float(was[1]) if float(was[0]) > _t else 0.0)]

## Seconds into the class's scene now (between state messages, counted on).
func scene_time() -> float:
	var t := float(state.get("scene_t", 0.0))
	if not bool(state.get("paused", false)) and not replay:
		t += _t - state_at
	return t

func held_by(seat: int) -> String:
	var held: Dictionary = (state.get("systems", {}) as Dictionary).get("grab", {}).get("held", {})
	for id in held:
		if int((held[id] as Array)[0]) == seat:
			return str(id)
	return ""

# ------------------------------------------------------------------ the auto director
## The shots worth showing now, for the director.
func offers() -> Array:
	var out := []
	var sc := str(state.get("scene", ""))
	out.append({"key": "overhead", "shot": Shot.OVERHEAD, "seat": 0, "score": 5.0 if sc == last_scene else 2.0})
	out.append({"key": "sweep", "shot": Shot.SWEEP, "seat": 0, "score": 4.0 if sc == first_scene else 2.2})
	if sc == first_scene or track.seats().is_empty():
		return out
	for seat in track.seats():
		var s := int(seat)
		var hot: Array = _hot.get(s, [0.0, 0.0])
		if float(hot[0]) > _t:
			out.append({"key": "eyes:%d" % s if float(hot[1]) >= 6.0 else "chase:%d" % s,
				"shot": Shot.EYES if float(hot[1]) >= 6.0 else Shot.CHASE, "seat": s, "score": float(hot[1])})
		elif held_by(s) != "":
			out.append({"key": "chase:%d" % s, "shot": Shot.CHASE, "seat": s, "score": 3.2})
		else:
			out.append({"key": "chase:%d" % s, "shot": Shot.CHASE, "seat": s, "score": 3.0})   # everyone gets a turn
	var a := action()
	var mid: Vector3 = a[0]
	var c := (0 if mid.x < 0.0 else 1) + (0 if mid.z < 0.0 else 2)
	out.append({"key": "side:%d" % (3 - c), "shot": Shot.SIDELINE, "corner": 3 - c, "seat": 0, "score": 2.6})
	return out

func _direct(delta: float) -> void:
	_direct_t += delta
	if _direct_t < DIRECT_EVERY:
		return
	var dt := _direct_t
	_direct_t = 0.0
	if replay or players_mode or not auto or _t < _manual_until:
		return
	var o := director.step(dt, offers())
	if o.is_empty():
		return
	if o.has("corner"):
		corner = int(o.corner)
	set_shot(int(o.shot) as Shot, int(o.get("seat", 0)))
	if shot != int(o.shot):
		director.taken_over(_key_now())
	elif on_student():
		# a student's turn on screen: kept for the highlights reel, so a calm class still has a reel of every child
		record.add_event(_t, {"kind": "turn", "a": follow, "text": "", "score": 2.0})

# ------------------------------------------------------------------ Players mode
## The students to go through: everyone in the last snapshot, lowest seat first, without the teachers.
func cycle_seats() -> Array:
	return SpectatorView.students_of(track.seats(), state.get("teachers", []))

## `seats` without any in `teachers`, lowest first. Pure (tested).
static func students_of(seats: Array, teachers: Array) -> Array:
	var out := []
	for s in seats:
		var already := false
		for t in teachers:
			already = already or int(t) == int(s)
		if not already:
			out.append(int(s))
	out.sort()
	return out

## The student after (dir 1) or before (dir -1) `current` in `list`, round to the start again. A `current` no longer in
## the list (they left) gives the next one up from where they were. 0 when the list is empty. Pure (tested).
static func next_of(list: Array, current: int, dir: int) -> int:
	if list.is_empty():
		return 0
	var i := list.find(current)
	if i >= 0:
		return int(list[posmod(i + dir, list.size())])
	if dir > 0:
		for s in list:
			if int(s) > current:
				return int(s)
		return int(list[0])
	for k in range(list.size() - 1, -1, -1):
		if int(list[k]) < current:
			return int(list[k])
	return int(list[list.size() - 1])

func _cycle(delta: float) -> void:
	if replay or not players_mode:
		return
	var list := cycle_seats()
	if list.is_empty():
		# nobody in yet: the whole gym from above until the first student arrives
		if shot != Shot.OVERHEAD:
			set_shot(Shot.OVERHEAD)
		return
	if shot != Shot.EYES or not list.has(follow):
		_show_student(next_of(list, follow, 1))
		return
	if hold:
		return
	_cycle_t += delta
	if _cycle_t >= cycle_s:
		_show_student(next_of(list, follow, 1))

func _show_student(seat: int) -> void:
	_cycle_t = 0.0
	if seat == 0:
		return
	set_shot(Shot.EYES, seat)
	# a student's turn on screen: kept for the highlights reel, so a calm class still has a reel of every child
	record.add_event(_t, {"kind": "turn", "a": seat, "text": "", "score": 2.0})

## P: Players mode on or off. Off hands the screen to the auto director.
func set_players_mode(on: bool) -> void:
	players_mode = on
	hold = false
	_cycle_t = 0.0
	if not on:
		auto = true
		_manual_until = -1.0
	hud.set_shot_name("Players" if on else "Auto director")

# ------------------------------------------------------------------ the window
func _window_args() -> void:
	DisplayServer.window_set_title(str(ProjectSettings.get_setting("application/config/name", "")) + ": spectator")
	var full := OS.get_cmdline_user_args().has("--fullscreen")
	for arg in OS.get_cmdline_user_args():
		if arg == "--screen=auto":
			# Core Launcher's Spectator pill: the last screen, full screen when there is a second one (a TV or projector)
			var screens := DisplayServer.get_screen_count()
			if screens > 1:
				DisplayServer.window_set_current_screen(screens - 1)
				full = true
		elif arg.begins_with("--screen="):
			var n := int(arg.trim_prefix("--screen=")) - 1
			if n >= 0 and n < DisplayServer.get_screen_count():
				DisplayServer.window_set_current_screen(n)
	if full:
		set_fullscreen(true)

func set_fullscreen(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

func _key_now() -> String:
	match shot:
		Shot.OVERHEAD: return "overhead"
		Shot.SWEEP: return "sweep"
		Shot.EYES: return "eyes:%d" % follow
		Shot.CHASE: return "chase:%d" % follow
		Shot.SIDELINE: return "side:%d" % corner
	return "free"

func _arg_follow() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--follow="):
			return int(arg.trim_prefix("--follow="))
	return 0

func _hide_perf() -> void:
	if Core.perf:
		Core.perf.show_panel = false
		if Core.perf._panel_bg:
			Core.perf._panel_bg.visible = false

static func shot_name(s: Shot) -> String:
	return ["Overhead", "Eyes", "Over the shoulder", "Free camera", "Sideline", "Sweep"][s]

## The student whose eyes the screen is in, or 0: their own body isn't drawn (a headset doesn't draw its own).
func own_seat() -> int:
	return follow if shot == Shot.EYES else 0

func on_student() -> bool:
	return shot == Shot.EYES or shot == Shot.CHASE

# ------------------------------------------------------------------ picking a shot
func set_shot(s: Shot, seat := 0) -> void:
	if (s == Shot.EYES or s == Shot.CHASE) and seat == 0:
		seat = follow if track.has(follow) else _first_student()
		if seat == 0:
			return
	var new_student := seat != 0 and seat != follow
	if s == shot and not new_student:
		return
	if s == Shot.FREE and not _free_set:
		_free = camera.global_transform
		_free_set = true
		var e := _free.basis.get_euler()
		_pitch = e.x
		_yaw = e.y
	var was := shot
	shot = s
	if seat != 0:
		follow = seat
	if new_student or not (was == Shot.EYES or was == Shot.CHASE):
		_reset_steady()
	var want := _target(0.0)
	if was == Shot.OVERHEAD and on_student():
		_drop = DROP
		_start_glide(DROP)
	elif camera.global_position.distance_to(want.origin) < GLIDE_M and not new_student:
		var turn := rad_to_deg(camera.global_basis.get_rotation_quaternion().angle_to(want.basis.get_rotation_quaternion()))
		_start_glide(maxf(GLIDE, turn / MAX_TURN))
	else:
		hud.dissolve(DISSOLVE)
		_glide = 1.0
	hud.set_shot_name(shot_name(s) + ("" if not on_student() else ": " + SpectatorEvents.name_of(Net.names, follow)))

func _start_glide(seconds: float) -> void:
	_from = camera.global_transform
	_from_fov = camera.fov
	_glide = 0.0
	_glide_len = seconds

func step_student(dir: int) -> void:
	var list := track.seats()
	if list.is_empty():
		return
	var i := list.find(follow)
	var next: int
	if i < 0:
		next = int(list[0] if dir > 0 else list[list.size() - 1])
	else:
		next = int(list[posmod(i + dir, list.size())])
	set_shot(shot if on_student() else Shot.EYES, next)

func _first_student() -> int:
	var list := track.seats()
	return int(list[0]) if not list.is_empty() else 0

func _reset_steady() -> void:
	_sp = Vector3.INF
	_cp = Vector3.INF

# ------------------------------------------------------------------ where each shot wants the camera
static func gym_size() -> Vector2:
	return PlayArea.size()

func overhead_xform(t: float) -> Transform3D:
	var aspect := 16.0 / 9.0
	var vp := get_viewport()
	if vp and vp.get_visible_rect().size.y > 0.0:
		aspect = vp.get_visible_rect().size.x / vp.get_visible_rect().size.y
	return overhead_for(gym_size(), aspect, t)

## The overhead shot for a floor of `size` (x across, z along) on a screen of `aspect`, at time t. Pure (tested).
static func overhead_for(size: Vector2, aspect: float, t: float) -> Transform3D:
	var half_v := deg_to_rad(FOV) * 0.5
	var half_h := atan(tan(half_v) * aspect)
	var need := maxf(size.y * 0.5 * OVERHEAD_MARGIN / tan(half_h), size.x * 0.5 * OVERHEAD_MARGIN / tan(half_v))
	var spare := maxf(0.0, need * tan(half_h) - size.y * 0.5)
	var drift := sin(TAU * t / DRIFT_S) * minf(DRIFT_M, spare * 0.5)
	var tilt := deg_to_rad(OVERHEAD_TILT)
	var target := Vector3(0.0, 0.0, drift)
	# screen right is +z (the front wall, north, on the left): the camera's up is +x, leaning back towards -x
	var at := target + Vector3(-sin(tilt) * need, cos(tilt) * need, 0.0)
	return Transform3D(Basis(), at).looking_at(target, Vector3(1, 0, 0))

func _target(delta: float) -> Transform3D:
	match shot:
		Shot.FREE:
			return _free
		Shot.EYES:
			return _eyes(delta)
		Shot.CHASE:
			return _chase(delta)
		Shot.SIDELINE:
			return _sideline(delta)
		Shot.SWEEP:
			return sweep_for(gym_size(), _t)
	return overhead_xform(_t)

func fov() -> float:
	match shot:
		Shot.EYES: return EYES_FOV
		Shot.CHASE: return CHASE_FOV
		Shot.SIDELINE: return clampf(22.0 + _spread * 3.2, 28.0, 52.0)
		Shot.SWEEP: return 48.0
	return FOV

## Where a sideline camera stands: outside corner c (0..3) of a floor of `size`, high up. Pure (tested).
static func corner_spot(size: Vector2, c: int) -> Vector3:
	var sx := -1.0 if c % 2 == 0 else 1.0
	var sz := -1.0 if c < 2 else 1.0
	return Vector3(sx * (size.x * 0.5 + SIDE_OUT), SIDE_UP, sz * (size.y * 0.5 + SIDE_OUT))

## The middle of the class and how far it spreads, from the last snapshot.
func action() -> Array:
	var sum := Vector3.ZERO
	var heads := []
	for seat in track.seats():
		var h := track.head_now(int(seat))
		if h != Vector3.INF:
			heads.append(h)
			sum += h
	if heads.is_empty():
		return [Vector3(0, 1.0, 0), 6.0]
	var mid := sum / heads.size()
	var spread := 0.0
	for h in heads:
		spread = maxf(spread, Vector2((h as Vector3).x - mid.x, (h as Vector3).z - mid.z).length())
	return [Vector3(mid.x, 1.0, mid.z), spread]

func _sideline(delta: float) -> Transform3D:
	var a := action()
	if _act == Vector3.INF:
		_act = a[0]
		_spread = a[1]
	var k := SpectatorTrack.ease_k(delta, SIDE_TAU)
	_act = _act.lerp(a[0], k)
	_spread = lerpf(_spread, float(a[1]), k)
	return Transform3D(Basis(), corner_spot(gym_size(), corner)).looking_at(_act, Vector3.UP)

## The sweep at time t: a slow circle outside a floor of `size`, high up, looking at its middle. Pure (tested).
static func sweep_for(size: Vector2, t: float) -> Transform3D:
	var r := size.length() * 0.5 + 2.5
	var a := TAU * t / SWEEP_TURN_S
	var at := Vector3(sin(a) * r * 0.75, SWEEP_UP + sin(a * 2.0) * 0.4, cos(a) * r)
	return Transform3D(Basis(), at).looking_at(Vector3(0, 0.3, 0), Vector3.UP)

func _eyes(delta: float) -> Transform3D:
	var p := track.sample(follow, _t - SpectatorTrack.DELAY)
	if p.is_empty():
		return camera.global_transform
	var look := SpectatorTrack.look_of(p.hq)
	if _sp == Vector3.INF:
		_sp = p.head
		_sy = look.x
		_sx = look.y
	_sp = _sp.lerp(p.head, SpectatorTrack.ease_k(delta, EYES_POS_TAU))
	_sy += SpectatorTrack.angle_step(_sy, look.x) * SpectatorTrack.ease_k(delta, EYES_YAW_TAU)
	_sx = lerpf(_sx, look.y, SpectatorTrack.ease_k(delta, EYES_PITCH_TAU))
	var b := Basis.from_euler(Vector3(SpectatorTrack.soft_pitch(_sx), _sy, 0.0))
	return Transform3D(b, _sp + b * Vector3(0, 0, EYES_BACK))

func _chase(delta: float) -> Transform3D:
	var p := track.sample(follow, _t - SpectatorTrack.DELAY)
	if p.is_empty():
		return camera.global_transform
	var yaw := SpectatorTrack.look_of(p.hq).x
	var flat := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var head: Vector3 = p.head
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var want := head - flat * CHASE_BACK + right * CHASE_SIDE + Vector3(0, CHASE_UP, 0)
	var look := head + flat * CHASE_AHEAD - Vector3(0, 0.4, 0)
	if _cp == Vector3.INF:
		_cp = want
		_cl = look
	var k := SpectatorTrack.ease_k(delta, CHASE_TAU)
	_cp = _cp.lerp(want, k)
	_cl = _cl.lerp(look, k)
	return Transform3D(Basis(), _cp).looking_at(_cl, Vector3.UP)

# ------------------------------------------------------------------ each frame
func _process(delta: float) -> void:
	# the clock is real time (Godot shortens a slow frame's delta); the record and the reel play back by it
	var now := Time.get_ticks_usec()
	var real := float(now - _wall_us) / 1e6 if _wall_us > 0 else delta
	_wall_us = now
	if not replay:
		_t += real
	else:
		delta = 1.0 / SpectatorReelMaker.FPS
	_direct(delta)
	if _stills_dir != "":
		_stills_t += delta
		if _stills_t >= _stills_every:
			_stills_t = 0.0
			_stills_n += 1
			var img := get_viewport().get_texture().get_image()
			img.save_jpg("%s/%03d_%s.jpg" % [_stills_dir, _stills_n, _key_now().replace(":", "_")], 0.8)
	if shot == Shot.FREE:
		_fly(delta)
	_cycle(delta)
	if on_student() and not track.has(follow):
		set_shot(Shot.OVERHEAD)
	var want := _target(delta)
	var want_fov := fov()
	if _drop >= 0.0:
		_drop -= delta
		var over := Transform3D(Basis(), want.origin + Vector3(0, 3.0, 0) - want.basis.z * 2.0).looking_at(want.origin, Vector3.UP)
		_glide = minf(1.0, _glide + delta / _glide_len)
		camera.global_transform = blend(_from, over, smoothstep(0.0, 1.0, _glide))
		camera.fov = lerpf(_from_fov, want_fov, smoothstep(0.0, 1.0, _glide))
		if _drop < 0.0:
			hud.dissolve(DISSOLVE)
			_glide = 1.0
			camera.global_transform = want
	elif _glide < 1.0:
		_glide = minf(1.0, _glide + delta / _glide_len)
		var k := smoothstep(0.0, 1.0, _glide)
		camera.global_transform = blend(_from, want, k)
		camera.fov = lerpf(_from_fov, want_fov, k)
	else:
		camera.global_transform = want
		camera.fov = want_fov
	# in a student's eyes their own head would fill the screen: the camera starts drawing past it
	camera.near = EYES_NEAR if shot == Shot.EYES and _glide >= 1.0 and _drop < 0.0 else 0.05

static func blend(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), k)
	return Transform3D(Basis(q), a.origin.lerp(b.origin, k))

func _fly(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): dir.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): dir.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_Q): dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_E): dir.y += 1.0
	var speed := FREE_SPEED * (3.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	_free = Transform3D(b, _free.origin + b * dir.limit_length(1.0) * speed * delta)

## Straight to a shot with no transition (the reel maker's clips; it dissolves between them itself).
func cut_to(s: Shot, seat := 0) -> void:
	shot = s
	if seat != 0:
		follow = seat
	_reset_steady()
	_act = Vector3.INF
	_glide = 1.0
	_drop = -1.0

func set_clock(t: float) -> void:
	_t = t

func directing() -> bool:
	return auto and _t >= _manual_until

func _manual() -> void:
	_manual_until = _t + MANUAL_S

func _unhandled_input(event: InputEvent) -> void:
	if reel and reel.busy:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_F11 or (k.physical_keycode == KEY_ENTER and k.alt_pressed):
			set_fullscreen(not is_fullscreen())
			return
		if players_mode:
			match k.physical_keycode:
				KEY_SPACE:
					hold = not hold
					_cycle_t = 0.0
					hud.set_shot_name("Staying on this student" if hold else "Players")
					return
				KEY_RIGHT, KEY_TAB:
					_show_student(next_of(cycle_seats(), follow, -1 if k.shift_pressed else 1))
					return
				KEY_LEFT:
					_show_student(next_of(cycle_seats(), follow, -1))
					return
			if k.physical_keycode in [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
				players_mode = false   # a shot key: the person at the keyboard picks shots, then the director carries on
		if k.physical_keycode in [KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_TAB]:
			_manual()
		match k.physical_keycode:
			KEY_P:
				set_players_mode(not players_mode)
			KEY_M:
				reel.make()
			KEY_A:
				auto = not auto
				_manual_until = -1.0
				hud.set_shot_name("Auto director " + ("on" if auto else "off"))
			KEY_1: set_shot(Shot.OVERHEAD)
			KEY_2: set_shot(Shot.EYES)
			KEY_3: set_shot(Shot.CHASE)
			KEY_4:
				if shot == Shot.SIDELINE:
					corner = (corner + 1) % 4
					hud.dissolve(DISSOLVE)
				set_shot(Shot.SIDELINE)
			KEY_5: set_shot(Shot.SWEEP)
			KEY_0: set_shot(Shot.FREE)
			KEY_TAB: step_student(-1 if k.shift_pressed else 1)
			KEY_H:
				if k.shift_pressed:
					hud.visible = not hud.visible
				else:
					hud.clean = not hud.clean
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_looking = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _looking and shot == Shot.FREE:
		var m := event as InputEventMouseMotion
		_yaw -= m.relative.x * LOOK_RAD
		_pitch = clampf(_pitch - m.relative.y * LOOK_RAD, -1.5, 1.5)

static func clear_hooks() -> void:
	events_for = Callable()
	status_for = Callable()
	summary_for = Callable()
	music = ""
	place_for = Callable()
