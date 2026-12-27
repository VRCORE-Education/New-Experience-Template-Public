class_name Sim
extends Node
## The shared rules: the one state of the class that every machine agrees on (which scene, paused or not,
## the gym or a home room, and whatever the game's systems count: scores, who holds what, a vote).
##
## Where it runs:
##   Under Core Launcher, on every headset. Net steps it from the console's group log in fixed steps of
##   100 ms on the console's clock (core_step), so every headset reaches the same state at the same step and
##   a crashed headset replays the log back to where the class is. Nothing in here, or in a SimSystem, may
##   use a frame's length, the local clock or a local random number: use `t`, `rng()` and the log.
##   On the laptop path, on the laptop only (the server), stepped every frame; it sends its state to the headsets.
##
## Gameplay adds SimSystems (scripts/game/game.gd, install_sim) and reads their state on every headset from
## Net.state_received: state.systems[<system name>]. A student's action goes in with Net.send_event and
## arrives here, on every machine, at each system's on_event.

signal changed
signal scene_changed(id: String)
## A one-tap Play tab button (game.json "actions") or the same button on the teacher's hand menu, as it happens: for
## a headset's own one-off reaction (a picture, a sound). Not sent again while the log is read back. The shared rules
## hear it through SimSystem.on_control("action", id, players) instead, which is read back like any event.
signal action_fired(id: String, players: Array)

const SYNC_EVERY := 2.0      # seconds between state messages when nothing has changed
const DIRTY_EVERY := 0.2     # and the soonest one goes again after a system marks a change
const DIGEST_EVERY := 30.0   # seconds of class time between digests in each student's file
const POSE_EVERY := 1.0      # laptop path: a pose line per student per second in the session file

var scene := ""
var t := 0.0          # seconds the class has played (stops while paused)
var scene_t := 0.0    # seconds into the current scene (stops while paused)
var paused := false
var space := "gym"
var room := "auto"    # the home room preset, for space "room" (Config.set_room on every headset)
var quality_lock := -1   # graphics level every headset is locked to; -1 = each tunes itself (Core.graphics)
var avatar_ui := false   # laptop path: the facilitator's Show Avatar UI (under Core Launcher it's the console's)
## Seats the facilitator made teachers (game.json setting "teacher", "picker": "headsets"). A teacher's headset gets the
## hand menu (TeacherMenu), its name tag says Teacher, and it is left out of the class report, analytics, task lists
## and counts of students (Sim.students()).
var teachers: Array = []
## The laptop's own screen (role "spectator") is a teacher too (setting "laptop"): its menu is heard, as seat 0. It has no
## seat, so it is in no count or report. Off, whatever it sends is ignored, as the console does.
var screen_teacher := false
var narration := true    # setting "narration": spoken lines play (off: subtitles only)
var language := ""       # setting "language": a language id from game.json ("" = the game's first, its own words)
var play_area := "large" # setting "play_area": how much of the floor the class uses (PlayArea)
## The last one-tap button pressed and how many have been: a headset on the laptop path reacts to it from the state.
var last_action := {"id": "", "n": 0}
## A system changed something the headsets should hear about soon (SimSystem.mark_dirty).
var dirty := false
## A game's own reason for its rules to stand still as they do in a pause, with nobody told that the class is paused: returns true meanwhile.
## It may go only by the shared state (a teacher is trying something out and the game waits behind it).
var hold := Callable()

var _systems: Array[SimSystem] = []
var _by_name := {}       # the same by name: the rules look each other up all the time
var _roster: Array = []
var _sync := 0.0
var _digest_next := DIGEST_EVERY
var _pose_t := 0.0
var _ctx := HashingContext.new()

func _ready() -> void:
	Net.sim = self
	space = "gym" if Net.core else Config.space
	room = Config.room_preset
	play_area = PlayArea.first()
	PlayArea.set_current(play_area)
	var ids := scene_ids()
	scene = Config.start_scene if Config.start_scene in ids else (str(ids[0]) if ids.size() > 0 else "play")
	Net.state_requested.connect(func(id: int): Net.broadcast_state(state(), id))
	Net.client_event.connect(_on_client_event)
	Analytics.start_session()
	Analytics.log_event("scene", {"scene": scene, "space": space})
	broadcast.call_deferred()

## Every system a class runs, in the one order every machine uses (main.gd, bot_main.gd and the tests all call this):
## the foundation's "grab" (who holds what) and "analytics" (Student Analytics for Core Portal), then the game's own
## (Game.install_sim), then the teacher's "report" (ClassReport), last so it hears everything the game's rules did.
func install_systems() -> void:
	add_system("grab", GrabSystem.new())
	add_system("analytics", StudentAnalytics.new())
	add_system("tasks", TaskList.new())   # each student's task list (TaskList.lists, set in Game.install_sim)
	Game.install_sim(self)
	add_system("report", ClassReport.new())

## Adds a piece of the shared rules. Call it straight after the Sim is made (Game.install_sim), on every
## machine in the same order: a system added later or on some machines only would make them disagree.
func add_system(system_name: String, system: SimSystem) -> SimSystem:
	system.name = system_name
	system.sim = self
	_systems.append(system)
	_by_name[system_name] = system
	add_child(system)
	system.on_scene(scene)
	return system

func system(system_name: String) -> SimSystem:
	return _by_name.get(system_name)

## The scene ids the Play tab offers, from game.json (the one list, so the two can't drift apart).
static func scene_ids() -> Array:
	var out := []
	for s in _controls().get("scenes", []):
		out.append(str(s.get("id", "")))
	return out

## The one-tap buttons the Play tab offers (game.json "actions": {"id", "title", "scenes"?, ...}).
static func actions() -> Array:
	return _controls().get("actions", [])

static func action_ids() -> Array:
	return actions().map(func(a): return str(a.get("id", "")))

## Whether the Play tab has this setting in this game (game.json "settings").
static func has_setting(id: String) -> bool:
	return (_controls().get("settings", []) as Array).any(func(s): return str(s.get("id", "")) == id)

## The actions to offer in a scene: those whose "scenes" names it, and those with no "scenes" at all. (The Play tab's
## own "during" names activities; "scenes" is this template's, for scenes. The Play tab shows a button with "scenes"
## all the time, so the rules ignore one pressed in another scene.)
static func actions_in(scene_id: String) -> Array:
	return actions().filter(func(a): return not a.has("scenes") or scene_id in a.scenes)

## The languages the game speaks (game.json setting "language"), its own first. One, with no setting.
static func languages() -> Array:
	for st in _controls().get("settings", []):
		if str(st.get("id", "")) == "language":
			return (st.get("choices", []) as Array).map(func(c): return str(c.get("id", "")))
	return [""]

static var _controls_cache: Dictionary = {}
static func _controls() -> Dictionary:
	if _controls_cache.is_empty():
		var g: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
		_controls_cache = (g.get("controls", {}) as Dictionary) if g is Dictionary else {}
	return _controls_cache

## A random number generator every machine seeds the same way, for anything the rules pick at random.
## Same session and salt, same numbers, on every headset; never use randf() in a rule.
func rng(salt: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = ("%s|%s" % [Core.session, salt]).hash()
	return r

func state() -> Dictionary:
	var s := {"scene": scene, "t": t, "scene_t": scene_t, "paused": paused, "space": space, "room": room,
		"quality_lock": quality_lock, "avatar_ui": avatar_ui,
		"players": Net.real_players().filter(func(id): return not int(Net.players[id].seat) in teachers).size(),
		"teachers": teachers, "screen_teacher": screen_teacher, "narration": narration, "language": language, "play_area": play_area,
		"action": last_action}
	var systems := {}
	for x in _systems:
		var st := x.state()
		if not st.is_empty():
			systems[String(x.name)] = st
	s["systems"] = systems
	return s

func broadcast() -> void:
	Net.broadcast_state(state())
	changed.emit()

func _process(delta: float) -> void:
	if not Net.core:
		_step(delta)

## One step of the group log (Net). With nobody in the game the rules wait for them.
func core_step(delta: float) -> void:
	if not Net.players.is_empty():
		_step(delta)

## Seconds into the scene right now: between the log's steps, a frame's worth of the console's clock, so
## sound and movement run smoothly on every headset. For drawing only, never for a rule.
func now_scene_t() -> float:
	if not Net.core or paused or Net.players.is_empty():
		return scene_t
	return scene_t + clampf((Core.network_ms() - Net._clock) / 1000.0, -0.5, 1.5)

func _step(delta: float) -> void:
	_roster_changes()
	if not paused and not (hold.is_valid() and bool(hold.call())):
		t += delta
		scene_t += delta
		for s in _systems:
			s.step(delta)
	Analytics.sim_time = t
	if t >= _digest_next:
		_digest_next = (floorf(t / DIGEST_EVERY) + 1.0) * DIGEST_EVERY
		Analytics.log_event("digest", {"at": "%s@%d" % [scene, int(t)], "hash": digest()})
	_sync += delta
	if _sync >= SYNC_EVERY or (dirty and _sync >= DIRTY_EVERY):
		_sync = 0.0
		dirty = false
		broadcast()
	if not Net.core:
		_pose_t += delta
		if _pose_t >= POSE_EVERY:
			_pose_t = 0.0
			_sample_poses()

## How many headsets are in the game now, teachers' too. _roster still names the last ones to leave, as the rules stand still
## with nobody here (core_step).
func headsets() -> int:
	return Net.real_players().size()

# Who's here, told to the systems in seat order. Under Core Launcher Net.players only changes inside the
# log's own entries ({"core": "join"/"leave"}), so every headset sees the same changes at the same step.
func _roster_changes() -> void:
	var now := Net.real_players().map(func(id): return int(Net.players[id].seat))
	now.sort()
	if now == _roster:
		return
	for seat in now:
		if not seat in _roster:
			for s in _systems:
				s.on_join(seat)
	for seat in _roster:
		if not seat in now:
			for s in _systems:
				s.on_leave(seat)
	_roster = now
	dirty = true

func _on_client_event(_id: int, kind: String, data: Dictionary) -> void:
	var seat := int(data.get("seat", 0))
	if kind == "teacher":
		_teacher_asks(seat, data)
		return
	for s in _systems:
		s.on_event(seat, kind, data)

## What the facilitator chose in the Play tab, in order with everything the students did.
## d is {"core": "control", "kind": …, "id": …, "rev": …, "players": [only those seats, or empty for all]}.
func core_control(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	var id := str(d.get("id", ""))
	var some: Array = d.get("players", [])
	match kind:
		"scene":
			if some.is_empty() and id in scene_ids():
				set_scene(id)
		"activity":
			if some.is_empty():
				set_paused(id == "pause")
		"audio":
			# a sound is a moment, not a state: not when reading the log back, and only for the seats chosen
			if not Net.replaying and not Net.catching_up and (some.is_empty() or float(Net.my_seat) in some):
				play_audio(id)
		"setting_space": set_space(id)
		"setting_room": set_room(id)
		"setting_graphics": set_quality_lock({"low": 2, "medium": 5, "high": 8}.get(id, -1))
		"setting_teacher":
			# the Play tab's headset picker sends "on" or "off" to the headsets picked. "off" to nobody in particular
			# clears every teacher; "on" to nobody in particular makes nobody a teacher.
			var seats: Array = some.map(func(x): return int(x))
			if seats.is_empty() and id != "on":
				seats = teachers.duplicate()
			for seat in seats:
				set_teacher(int(seat), id == "on")
		"setting_laptop": set_screen_teacher(id == "teacher")
		"setting_narration": set_narration(id != "off")
		"setting_language": set_language(id)
		"setting_play_area": set_play_area(id)
		"action":
			if id == "" or not actions_in(scene).any(func(a): return str(a.get("id", "")) == id):
				return   # not one of the game's buttons, or one for another scene
			Analytics.log_event("facilitator", {"action": "button", "id": id})
			last_action = {"id": id, "n": int(last_action.n) + 1}
			broadcast()
			if not Net.replaying and not Net.catching_up:
				action_fired.emit(id, some)
	for s in _systems:
		s.on_control(kind, id, some)

# ------------------------------------------------------------------ what the facilitator can change
func set_teacher(seat: int, on: bool) -> void:
	if seat <= 0 or (seat in teachers) == on:
		return
	if on:
		teachers.append(seat)
		teachers.sort()
	else:
		teachers.erase(seat)
	Classmates.teachers = teachers.duplicate()
	Analytics.log_event("facilitator", {"action": "teacher", "seat": seat, "on": on})
	broadcast()

func set_screen_teacher(on: bool) -> void:
	if on == screen_teacher:
		return
	screen_teacher = on
	Analytics.log_event("facilitator", {"action": "laptop_teacher", "on": on})
	broadcast()

func is_teacher(seat: int) -> bool:
	return seat in teachers

## The seats here that are students: everyone but the teachers. Counts, reports and task lists use this.
func students() -> Array:
	return _roster.filter(func(x): return not x in teachers)

func set_narration(on: bool) -> void:
	if on == narration:
		return
	narration = on
	Analytics.log_event("facilitator", {"action": "narration", "on": on})
	broadcast()

func set_language(id: String) -> void:
	var langs := languages()
	if id == language or not id in langs:
		return
	language = "" if langs.find(id) == 0 else id
	Analytics.log_event("facilitator", {"action": "language", "language": id})
	broadcast()

func set_play_area(id: String) -> void:
	if id == play_area or not PlayArea.SIZES.has(id):
		return
	play_area = id
	PlayArea.set_current(id)   # here too, not only from the state: a throw's flight reads it (GrabSystem.fly)
	var grab := system("grab") as GrabSystem
	if grab:
		grab.keep_inside()
	Analytics.log_event("facilitator", {"action": "play_area", "area": id})
	broadcast()

## A one-tap button pressed: the rules hear it as a control (on_control "action"), and a headset's view hears
## action_fired. Used by the laptop's facilitator panel and the teacher's hand menu; under Core Launcher the Play tab's
## buttons come in through core_control.
func press_action(id: String, players: Array = []) -> void:
	core_control({"kind": "action", "id": id, "players": players})

func set_scene(id: String) -> void:
	if id == scene:
		return
	var was := scene
	Analytics.log_event("digest", {"at": "%s@%d" % [was, int(t)], "hash": digest()})
	scene = id
	scene_t = 0.0
	for s in _systems:
		s.on_scene(id)
	Analytics.log_event("scene", {"scene": id, "from": was})
	scene_changed.emit(id)
	broadcast()

func set_paused(p: bool) -> void:
	if p == paused:
		return
	paused = p
	Analytics.log_event("facilitator", {"action": "pause" if p else "resume"})
	broadcast()

func set_space(s: String) -> void:
	if not s in ["gym", "room"]:
		return
	space = s
	Analytics.log_event("facilitator", {"action": "space", "space": s})
	broadcast()

func set_room(r: String) -> void:
	room = r
	Analytics.log_event("facilitator", {"action": "room", "room": r})
	broadcast()

func set_quality_lock(l: int) -> void:
	quality_lock = clampi(l, -1, 9)
	Analytics.log_event("facilitator", {"action": "quality_lock", "level": quality_lock})
	broadcast()

func set_avatar_ui(on: bool) -> void:
	avatar_ui = on
	broadcast()

## A one-shot sound for everyone (game.json "audio"). It rides on one state message, so a headset that
## joins later doesn't hear it.
func play_audio(id: String) -> void:
	Net.broadcast_state(state().merged({"audio": id}))

func restart() -> void:
	_fresh()
	paused = false
	Analytics.log_event("facilitator", {"action": "restart"})
	var ids := scene_ids()
	if ids.size() > 0 and scene != str(ids[0]):
		set_scene(str(ids[0]))
	else:
		for s in _systems:
			s.on_scene(scene)
		broadcast()

func _fresh(all := true) -> void:
	for s in _systems:
		if all or not s.stays:
			s.reset()
	t = 0.0
	scene_t = 0.0
	_digest_next = DIGEST_EVERY

## The scene the class is in begins again from nothing: a game that changes its map or its floor in the middle of one (FloorSystem),
## or starts a new round (ReadyUp). A system that `stays` keeps what a facilitator or teacher chose.
func start_over() -> void:
	_fresh(false)
	for s in _systems:
		s.on_scene(scene)
	broadcast()

## Every headset has to reach the same state at the same step, and this says whether they did. It goes in
## each student's file every DIGEST_EVERY seconds of class time and at every scene change, so two files can
## be compared after a session (tools/sync_report.js).
func digest() -> String:
	var parts := [snappedf(t, 0.1), scene, paused, space, _roster, teachers, screen_teacher, narration, language, play_area]
	for s in _systems:
		parts.append([String(s.name), s.digest_data()])
	_ctx.start(HashingContext.HASH_MD5)
	_ctx.update(JSON.stringify(parts).to_utf8_buffer())
	return _ctx.finish().hex_encode().substr(0, 12)

static func _yaw(q: Quaternion) -> float:
	var f := Basis(q) * Vector3(0, 0, -1)
	return atan2(-f.x, -f.z)

func _sample_poses() -> void:
	for id in Net.players:
		var pl: Dictionary = Net.players[id]
		if pl.bot:
			continue
		var h: Vector3 = pl.head
		Analytics.log_event("pose", {"seat": pl.seat, "x": snappedf(h.x, 0.01), "z": snappedf(h.z, 0.01),
			"y": snappedf(h.y, 0.01), "yaw": snappedf(_yaw(pl.hq), 0.01), "fps": pl.fps, "scene": scene})

## A teacher's hand menu (TeacherMenu) asks for something through the log, so every headset does it at the same step.
## Only a seat the facilitator made a teacher is heard, or the laptop's screen (seat 0) while that is one. data: {"ask": "pause" | "chime" | "action", "id": action id}, or
## any other "ask" for the game's own systems.
func _teacher_asks(seat: int, data: Dictionary) -> void:
	if not (is_teacher(seat) or (seat == 0 and screen_teacher)):
		return
	match str(data.get("ask", "")):
		"pause":
			set_paused(not paused)
		"chime":
			play_audio("chime")
		"action":
			var id := str(data.get("id", ""))
			if actions_in(scene).any(func(a): return str(a.id) == id):
				press_action(id)
		_:   # one of the game's own (SimSystem.on_teacher)
			for s in _systems:
				s.on_teacher(seat, data)
