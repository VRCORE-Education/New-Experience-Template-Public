class_name BotStudent
extends Node
## A simulated student under Core Launcher: scenes/bot.tscn, run by Core-Launcher's `cmd/sim -game`. It has no
## world and no art, but it runs every rule of the Sim over the group log like a real headset, and does what a
## student does at the foundation's level: types a name when the Avatar UI comes up (a different one if the
## console refuses it), says what it's on, and steps on the home room's pad now and then. So a class of 35 of
## these and one real game is 36 copies of the rules that must all agree, which the digests in each student's
## session file check (node tools/sync_report.js <session folder>).
##
## Gameplay that adds Sim systems should teach this student to do those things too (see _act), so a console
## class run exercises them.
##
## --bot-crash=SEAT:SCENE makes that student's game really crash when that scene starts (a resume test).

## One distinct name per seat for a full class of 40: the console refuses a name already taken in the session.
const NAMES := ["Ann", "Ben", "Cleo", "Dan", "Eva", "Finn", "Gia", "Hugo", "Iris", "Jack", "Kai", "Lena",
	"Milo", "Nora", "Owen", "Pia", "Quinn", "Rosa", "Sam", "Tess", "Uma", "Vic", "Wren", "Xavi",
	"Yara", "Zoe", "Ava L.", "Ben K.", "Cleo M.", "Dan R.", "Eva S.", "Finn T.", "Gia P.", "Hugo B.", "Iris W.", "Jack D.",
	"Kai N.", "Lena F.", "Milo G.", "Nora H."]

## The game's own actions for this student, after the foundation's (Game.install_sim sets it):
## act_hook.call(student, seconds since it started, its random numbers), every frame once it has a seat and has
## read the log back. Cleared when the student closes (main.gd says why statics are).
static var act_hook: Callable

var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _name_at := -1.0     # when this student presses the green check
var _name_tries := 0
var _scene := ""
var _space := ""
var _crash_seat := 0
var _crash_scene := ""
var _eyes: Camera3D          # this student's head: the Core SDK writes where it is and which way it looks
var _goal := Vector3.ZERO
var _pause := 0.0
var _talk_left := 0.0
var _ready_at := -1.0        # when it says it is ready, in a game with a lobby (ReadyUp)

## What kind of student this one is, 0 to 1 each, the same every run for the same seat, so a class has every kind:
##   skill    how often a try is right         social  how much they stay with a classmate and do what they did
##   roam     how much they wander and look    chatty  how much they talk
##   listens  whether they turn to a guide who is talking
static func kind_of(seat: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = 1000 + seat * 77
	return {"skill": r.randf_range(0.3, 0.98), "social": r.randf(), "roam": r.randf(), "chatty": r.randf(), "listens": r.randf()}

func _init() -> void:
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot-crash="):
			var kv := a.trim_prefix("--bot-crash=").split(":")
			_crash_seat = int(kv[0])
			_crash_scene = kv[1] if kv.size() > 1 else ""

func _enter_tree() -> void:
	_eyes = Camera3D.new()
	_eyes.position = _anywhere() + Vector3(0, _rng.randf_range(1.2, 1.5), 0)
	add_child(_eyes)
	_eyes.make_current()
	_goal = _eyes.position
	Core.mic_enabled = false   # it has no microphone: _move says how loudly it talks
	Net.state_received.connect(_on_state)
	Core.avatar_ui_changed.connect(func(showing: bool):
		_name_at = _t + _rng.randf_range(0.5, 4.0) if showing else -1.0)
	# refused (taken, or not allowed): try the next name a moment later, as a student would retype
	Core.name_result.connect(func(ok: bool, _kept: String, _why: String):
		if not ok:
			_name_tries += 1
			_name_at = _t + 1.0)

func _on_state(st: Dictionary) -> void:
	_scene = str(st.get("scene", ""))
	if not PlayArea.inside(_goal, 0.2):
		go(_goal)     # the play area got smaller
	_space = str(st.get("space", ""))
	var lobby: Dictionary = (st.get("systems", {}) as Dictionary).get("ready", {})
	if lobby.is_empty() or bool(lobby.on) or (lobby.ready as Array).any(func(x): return int(x) == Net.my_seat):
		_ready_at = -1.0
	elif _ready_at < 0.0:
		_ready_at = _t + _rng.randf_range(2.0, 6.0)
	Core.report_state(_scene, "pause" if st.get("paused", false) else "")

func _process(delta: float) -> void:
	if Net.replaying or Net.my_seat == 0:
		return
	_t += delta
	if Net.my_seat == _crash_seat and _scene == _crash_scene:
		OS.crash("a test crash")
	if _name_at >= 0.0 and _t >= _name_at:
		_name_at = -1.0
		Core.set_avatar(CoreLook.random(_rng))
		Core.submit_name(NAMES[(Net.my_seat - 1 + _name_tries * 7) % NAMES.size()])
	_move(delta)
	_act()

## Where this student goes next, inside the class's play area: a game's act_hook says.
func go(p: Vector3) -> void:
	_goal = PlayArea.clamp_to(Vector3(p.x, 0, p.z), 0.3)

func _anywhere() -> Vector3:
	var h := PlayArea.half(1.0)
	return Vector3(_rng.randf_range(-h.x, h.x), 0, _rng.randf_range(-h.y, h.y))

## Turns to a spot and stays a while (a guide who is talking, a classmate).
func face(p: Vector3, secs: float) -> void:
	var d := p - _eyes.position
	if Vector2(d.x, d.z).length() > 0.05:
		_eyes.rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	_pause = secs

## Walks, looks and talks like a student would, so its file has real places and turns in it.
func _move(delta: float) -> void:
	var kind := kind_of(Net.my_seat)
	_talk_left -= delta
	if _talk_left < -20.0 + 18.0 * float(kind.chatty):
		_talk_left = _rng.randf_range(1.0, 2.0 + 5.0 * float(kind.chatty))
	Core.talk = 0.5 if _talk_left > 0.0 else 0.0
	_pause -= delta
	var d := Vector2(_goal.x - _eyes.position.x, _goal.z - _eyes.position.z)
	if _pause > 0.0:
		return
	if d.length() < 0.3:
		if not act_hook.is_valid() or _rng.randf() < delta * 0.1 * float(kind.roam):
			go(_anywhere())
		_eyes.rotation.y += sin(_t * 1.3) * delta * 0.4   # looking round
		return
	var step := d.normalized() * minf(d.length(), delta * (0.6 + 0.5 * float(kind.roam)))
	_eyes.position += Vector3(step.x, 0, step.y)
	_eyes.rotation.y = lerp_angle(_eyes.rotation.y, atan2(-d.x, -d.y), minf(1.0, delta * 4.0))

## What this student does in the game: the foundation has no shared action of its own, so the game's come through
## act_hook.
func _act() -> void:
	if _ready_at >= 0.0 and _t >= _ready_at:      # it gets ready like everybody else (ReadyUp), in its own time
		_ready_at = -1.0
		Net.send_event("ready", {"on": true})
	if act_hook.is_valid():
		act_hook.call(self, _t, _rng)

func _exit_tree() -> void:
	act_hook = Callable()
