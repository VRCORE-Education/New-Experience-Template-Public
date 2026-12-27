class_name Player
extends Node3D
## Everything on a student's headset that isn't gameplay: the body (rig and hands), the classmates around
## them, keeping them from bumping into each other, lining their floor up with the class's, where the play
## space stands on the gym, the wrist, and sending pose and events to the class.
## On a laptop the Core SDK's desktop test mode drives the same rig from keyboard, mouse or gamepad.
##
## Gameplay on the headset (scripts/game/game.gd, install_player) reads the class's state from state_changed
## (or Net.state_received) and sends what the student does with Net.send_event.
##
## Free roam:
## nothing here ever moves the student across the floor. No teleport, no home-room hop, no stick walking or turning.

signal scene_changed(was: String)
signal state_changed(state: Dictionary)

var world: Node3D
var rig: XRRig
var classmates: Classmates
var proximity: Proximity
var xr: OpenXRInterface

var scene := ""
var paused := false
var space := ""
var seat := 0
var state := {}             # the class's state, as the Sim last sent it
var hold_bits := 0          # gameplay: bit 1 the left hand carries something, bit 2 the right (sent with the pose)
var aim := Vector3.ZERO     # gameplay: the way they point what they carry (Grabbable.aims), or zero (sent with the pose)

var _pose_acc := 0.0
var _pose_log_t := 0.0
var _wrist: Label3D
var _notice: Notice
var _offline := false
var _aligned := false
var _nudged := false        # the teacher pressed Buzz on this seat: the wrist says so for a while
var _align_doubt := false   # the laptop saw this headset stand inside classmates (AlignWatch)
var _show_perf := false
var _room_outline: MeshInstance3D
var _outline_size := 0.0
var _room_check: RoomCheck
var _align_prompt: AlignPrompt
var _quality_lock := -1
var _quality_sent := []
var _state_seen := false
var _welcomed := false
var _avatar_ui_seen := false

func setup(w: Node3D, xr_interface: OpenXRInterface) -> void:
	world = w
	xr = xr_interface

func _ready() -> void:
	rig = XRRig.new()
	add_child(rig)
	rig.setup(xr, Config.color_for(0))
	rig.button_pressed.connect(_on_button)
	if Core.online:
		# The game places its own origin on the gym (Rig), so it applies the shared map itself. Dark until the group log has been read up to now, so a student who rejoins doesn't
		# watch the class's last half hour flash past.
		Core.auto_align = false
		Core.left_hand = rig.hands[0]
		Core.right_hand = rig.hands[1]
		Core.map_changed.connect(_on_map)
		Core.nudged.connect(_on_nudged)
		_aligned = not xr
		rig.fade_to(1.0, 0.01, Color.BLACK)
		Net.caught_up.connect(func(): rig.fade_to(0.55 if paused else 0.0, 0.8, Color(0.03, 0.04, 0.06)))
	else:
		_aligned = not xr   # lined up by the play area's rectangle once the headset reports it
	classmates = Classmates.new()
	classmates.name = "Classmates"
	add_child(classmates)
	proximity = Proximity.new()   # warns before two students walk into each other
	proximity.name = "Proximity"
	proximity.rig = rig
	add_child(proximity)
	_align_prompt = AlignPrompt.new()   # "Line up with your class", big and in the world
	_align_prompt.name = "AlignPrompt"
	_align_prompt.head = rig.head
	add_child(_align_prompt)
	_notice = Notice.new()
	_notice.name = "Notice"
	_notice.head = rig.head
	add_child(_notice)
	if xr:
		# a headset without a room-scale boundary can't walk the gym: say so in the headset
		var rc := RoomCheck.new()
		rc.xr = xr
		rc.head = rig.head
		rc.origin = rig.origin
		rc.measured.connect(_on_room_measured)
		rc.measured.connect(func(_side): _align_from_boundary(rc.area))
		rig.recentre_kept.connect(func(yaw: float, shift: float):
			print("[align] recentred %.0f degrees, %.2f m: the floor kept" % [yaw, shift])
			Net.send_event("recentred", {"yaw": snappedf(yaw, 1.0), "shift": snappedf(shift, 0.01), "method": rig.align_method}))
		rig.recentre_refit.connect(_place_again)   # woke from a pause: the floor was fitted again from the boundary
		_room_check = rc
		add_child(rc)
	# Graphics quality is the Core SDK's (Core.graphics, addons/core_sdk/perf/core_quality.gd): it holds the
	# refresh rate and raises quality when there's room. It exists a frame after this.
	if Core.graphics:
		_on_core_tools()
	else:
		Core.tools_ready.connect(_on_core_tools, CONNECT_ONE_SHOT)
	_make_wrist()
	_make_room_outline()
	Net.state_received.connect(_on_state)
	Net.snapshot_received.connect(_on_snapshot)
	Net.welcomed.connect(_on_welcome)
	Net.nudged.connect(func():   # the laptop's Buzz (under Core Launcher the SDK buzzes and sends Core.nudged)
		rig.haptic(0, 1.0, 0.25)
		rig.haptic(1, 1.0, 0.25)
		_on_nudged())
	Net.align_check.connect(func():
		_align_doubt = true
		_update_wrist()
		rig.haptic(0, 0.3, 0.15)
		rig.haptic(1, 0.3, 0.15))
	Net.connection_changed.connect(func(c: bool):
		_offline = not c
		_update_notice())
	if Config.role == "player":
		Net.join()
		_offline = true
	_apply_space("gym" if Net.core else Config.space)
	_update_notice()
	# Core Launcher sends the shared map the moment the game connects, seconds before a Pico has finished loading
	# this scene, so map_changed has usually fired already: take the map Core is holding (headset 32, 7 Nov 2026).
	# Without this the floor lined up with the boundary rectangle instead and the arena loaded turned.
	if Core.online and Core.map_aligned:
		_on_map(true)

func _on_map(found: bool) -> void:
	print("[align] map from Core Launcher: found=%s, turned %.1f degrees" % [found, rad_to_deg(Core.map_offset.basis.get_euler().y)])
	if found:
		rig.set_map(Core.map_offset)
	_aligned = found or not xr
	_update_wrist()

func _on_core_tools() -> void:
	if Core.graphics == null:
		return
	Core.graphics.changed.connect(func(st: Dictionary):
		var now := [st.level, st.refresh, st.locked]
		if now != _quality_sent:
			_quality_sent = now
			_send_quality())
	_send_quality()
	if _quality_lock >= 0:
		_apply_quality_lock()

## Tells the facilitator this headset's graphics level (the laptop's panel shows it).
func _send_quality() -> void:
	var g := Core.graphics
	if g:
		Net.send_event("perf_level", {"level": g.level, "max": g.max_level, "refresh": g.refresh,
			"device": g.device, "locked": g.locked >= 0, "fps": snappedf(g.fps, 0.1), "why": g.reason})

func _apply_quality_lock() -> void:
	if Core.graphics == null:
		return
	if _quality_lock >= 0:
		Core.graphics.lock(_quality_lock)
	else:
		Core.graphics.unlock()

func _fps() -> float:
	return Core.graphics.fps if Core.graphics else Engine.get_frames_per_second()

func _on_welcome(s: int) -> void:
	seat = s
	rig.color = Config.color_for(s - 1)
	_send_quality.call_deferred()
	_update_wrist()

func _on_state(st: Dictionary) -> void:
	state = st
	var was := scene
	var was_paused := paused
	scene = str(st.get("scene", scene))
	paused = bool(st.get("paused", false))
	var room := str(st.get("room", Config.room_preset))
	if room != Config.room_preset:
		Config.set_room(room)
		_place_again()
	if str(st.get("space", space)) != space:
		_apply_space(str(st.space))
	var ql := int(st.get("quality_lock", -1))
	if ql != _quality_lock:
		_quality_lock = ql
		_apply_quality_lock()
	# The laptop path's Show Avatar UI (under Core Launcher the console sends it to the SDK itself).
	if not Core.online and bool(st.get("avatar_ui", false)) != _avatar_ui_seen:
		_avatar_ui_seen = bool(st.get("avatar_ui", false))
		Core.try_control("avatar_ui", "show" if _avatar_ui_seen else "")
	if st.has("audio"):
		var sound := str(st.audio)
		Tones.play(self, sound if sound in Tones.NAMES else "chime", -6.0)
	if scene != was:
		if not _welcomed:
			_welcomed = true
			Net.send_event("welcomed", {})
		if Core.graphics:
			Core.graphics.scene_changed()   # a refresh-rate switch happens here, not mid-moment
		scene_changed.emit(was)
	Core.report_state(scene, "pause" if paused else "")
	# Fade only when the pause itself changes (and on the first state), never on a routine state message.
	if paused != was_paused or not _state_seen:
		if paused:
			rig.fade_to(0.55, 0.6, Color(0.03, 0.04, 0.06))
		elif not (Core.online and Net.replaying):
			rig.fade_to(0.0, 0.6)
	_state_seen = true
	_update_notice()
	_update_wrist()
	state_changed.emit(st)

func _process(delta: float) -> void:
	# the big board until a shared-room headset is lined up; green "Lined up!" the moment it is (a game can turn the
	# board off with [align] board=false in config/game.cfg: the wrist still says so)
	var need := align_needed() and Config.align_board
	if _align_prompt.needed and not need:
		_align_prompt.done()
	_align_prompt.needed = need
	_align_prompt.doubt = _align_doubt
	_pose_acc += delta
	if _pose_acc >= 0.05:
		_pose_acc = 0.0
		Net.send_pose(rig.head_pos(), rig.head_quat(), rig.hand_pos(0), rig.hand_pos(1), roundi(_fps()), hold_bits, aim)
	if _show_perf:
		_update_wrist()
	if Config.pose_log:
		_pose_log_t += delta
		if _pose_log_t >= 1.0:
			_pose_log_t = 0.0
			print("[pose] seat %d head %s align %s space %s" % [seat, rig.head_pos().snappedf(0.01), rig.align_method, space])

func _on_snapshot(players: Array) -> void:
	var others := []
	for p in players:
		if int(p.seat) == seat and seat != 0:
			continue
		others.append(p)
	classmates.update(others, rig.head_pos())
	# Separate home rooms ("garage") put classmates on the same spot of the gym from different rooms: no warnings.
	proximity.update_others(others if (space == "gym" or Config.shared_room) else [])

## A headset that shares its floor with the class (the gym, or a home room two headsets share) and isn't lined
## up yet. Separate home rooms each keep their own mark, so they never ask.
func align_needed() -> bool:
	return xr != null and (not _aligned or _align_doubt) and (space == "gym" or Config.shared_room)

# ------------------------------------------------------------------ where the play space stands
func _apply_space(s: String) -> void:
	space = s
	_place_again()
	Net.send_event("space", {"space": s})

func _place_again() -> void:
	if space == "gym":
		_place(Config.gym_offset, deg_to_rad(Config.gym_yaw))
		_room_outline.visible = false
	else:
		_place_home_room()

func _place(p: Vector2, yaw := 0.0) -> void:
	rig.place_room_at(p, yaw)

## Automatic alignment: without Core Launcher's shared map, a headset in a shared home room or the gym aligns to
## its play area's rectangle (Rig.boundary_frame), the same for the whole class. No student can line up on their
## own. When the laptop thinks this floor is turned (AlignWatch), a boundary measured again
## is taken afresh rather than kept the old way round. The teacher's fix for a turned floor: the student faces the
## front wall, holds the headset's own home button to recentre, and the game is restarted (docs/headsets.md).
## [align] boundary=false in game.cfg turns it off.
func _align_from_boundary(area: PackedVector3Array) -> void:
	if not xr or not Config.align_boundary or rig.align_method == "map":
		return
	if space != "gym" and not Config.shared_room:
		return   # separate home rooms: each keeps its own mark
	if _align_doubt:
		rig.align_method = ""   # the old alignment may be the turned one: don't let it pick the ends
	if rig.align_boundary(area):
		_place_again()
		_aligned = true
		_align_doubt = false
		_update_wrist()
		print("[align] from the boundary (%d points, %s)" % [area.size(), rig.align_method])
		Net.send_event("aligned", {"method": rig.align_method})

## room = "auto": the headset reported its boundary, so the home room takes the layout that fits it.
func _on_room_measured(side: Vector2) -> void:
	if not Config.room_auto:
		return
	var layout := RoomCheck.layout_for(side)
	var size: float = Config.ROOM_PRESETS[layout]
	print("[room] boundary %.2f x %.2f m: the %s layout (%.2f m)" % [side.x, side.y, layout, size])
	if is_equal_approx(size, Config.room_size):
		return
	Config.room_size = size
	if space == "room":
		_place_again()
	Net.send_event("room_layout", {"layout": layout, "w": snappedf(side.x, 0.1), "d": snappedf(side.y, 0.1)})

## Space "room": the home test room stands on one fixed part of the gym (Config.room_centre), outlined on the floor.
## It never moves during a test (no teleporting in these games).
func _place_home_room() -> void:
	var p := Config.room_centre()
	_place(p)
	if not is_equal_approx(_outline_size, Config.room_size):
		_make_room_outline()
	_room_outline.global_transform = Transform3D(Basis(), Vector3(p.x, 0.012, p.y))
	_room_outline.visible = space == "room"

func _make_room_outline() -> void:
	if _room_outline:
		_room_outline.queue_free()
	_outline_size = Config.room_size
	_room_outline = MeshInstance3D.new()
	_room_outline.name = "RoomOutline"
	_room_outline.top_level = true
	var im := ImmediateMesh.new()
	var s := Config.room_size * 0.5
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for c in [Vector3(-s, 0, -s), Vector3(s, 0, -s), Vector3(s, 0, s), Vector3(-s, 0, s), Vector3(-s, 0, -s)]:
		im.surface_add_vertex(c)
	im.surface_end()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(UiStyle.GLOW, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_set_material(0, m)
	_room_outline.mesh = im
	_room_outline.visible = false
	add_child(_room_outline)

# ------------------------------------------------------------------ the wrist and the notice
func _make_wrist() -> void:
	_wrist = UiStyle.wrist(rig.hands[0], 0)
	_update_wrist()

func _update_wrist() -> void:
	# Says what it is in plain words (a bare "Seat 3" didn't say what it was for): the seat is
	# this headset's number on the teacher's laptop, so a student can tell the teacher which one is theirs.
	# A game can leave the seat and lining-up lines off ([wrist] seat=false in config/game.cfg): the wrist then shows
	# only the teacher's Buzz and the frame-rate readout, and is empty (no plate) the rest of the time.
	var t := ""
	if Config.wrist_seat:
		t = "You are seat %d" % seat if seat > 0 else "Finding your seat..."
	if seat > 0 and seat in (state.get("teachers", []) as Array).map(func(x): return int(x)):
		t = "Teacher headset: X opens your menu"   # TeacherMenu
	if _nudged:
		t += "\nYour teacher is checking on you: look up and find them"
	if Config.wrist_seat:
		if not _aligned:
			t += "\nNot lined up: ask your teacher"   # the big board ahead says so too
		elif _align_doubt:
			t += "\nFloor may be turned: ask your teacher"
		elif rig.align_method == "boundary":
			t += "\nLined up with the room"
	if _show_perf:
		t += "\n%.0f fps  quality %s" % [_fps(), "%d/%d" % [Core.graphics.level, Core.graphics.max_level] if Core.graphics else "-"]
	_wrist.text = t.strip_edges()

func _update_notice() -> void:
	if _offline and Config.role == "player":
		_notice.text = "Looking for the class's laptop..."
	elif _offline and Core.online:
		_notice.text = "Reconnecting to the class..."
	elif paused:
		_notice.text = "Paused: look at your teacher"
	else:
		_notice.text = ""

## The teacher pressed Buzz on this seat. The SDK (or the laptop) has buzzed both controllers; a soft bell and
## the wrist say why, for eight seconds.
func _on_nudged() -> void:
	_nudged = true
	Tones.play(self, "bell", -12.0)
	_update_wrist()
	get_tree().create_timer(8.0).timeout.connect(func():
		_nudged = false
		_update_wrist())

func _on_button(_hand: int, button: String) -> void:
	if button == "by_button":
		_show_perf = not _show_perf
		_update_wrist()
