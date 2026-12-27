extends Node
## Core Launcher SDK. Add this script as an autoload named "Core".
##
## When Core Launcher starts a game it passes the console's address, the
## headset's serial and the session (see docs/protocol.md). The SDK connects to
## the console, learns who is playing, keeps the shared clock, and turns calls
## like Core.answer(...) into analytics lines in Core Portal's vrcore.headset/1
## format. Every line is written to a local file first and sent to the console
## until the console confirms it, so a dropped Wi-Fi link loses nothing.
##
## Started without those arguments (in the editor, say) the SDK stays offline:
## session_started still fires with no resume state, and every call is a no-op,
## so a game runs the same with or without Core Launcher.
##
## Use:
##   Core.session_started.connect(func(resume): ...)   # resume is {} or your last checkpoint
##   Core.activity_join("quiz")
##   Core.item_shown("quiz", "element_carbon")
##   Core.answer("quiz", "element_carbon", 1, false, "atombuilder_error_neutrons_low")
##   Core.checkpoint({"scene": "temple", "item": 4})    # resume point, also save data
##   Core.control.connect(func(kind, id, catch_up): ...) # the facilitator's choices
##   Core.report_state("temple", "quiz")                # what the facilitator sees you on
##   Core.avatar_ui_changed.connect(func(showing): ...)  # every game has an Avatar UI
##   Core.submit_name(typed)                            # its green check; the answer is name_result
##   Core.session_ended.connect(...)                     # then the SDK quits unless auto_quit is false

const SDK_VERSION := "0.8.3"
const PROTOCOL := 1
## Look helpers and palettes (also available as the global class CoreLook).
const Look := preload("res://addons/core_sdk/look/core_look.gd")
## What a control can be about. Your game.json lists the ids for each.
const CONTROL_KINDS := ["scene", "activity", "audio"]
## A setting's kind starts with this: "setting_band". Each one keeps its own choice.
const CONTROL_SETTING := "setting_"
## The Avatar UI is a control too, but it has signals of its own and no game.json entry.
const CONTROL_AVATAR_UI := "avatar_ui"
## The console's own rule for a first name, so a game offline answers the same way.
const NAME_RULE := "^\\p{L}[\\p{L}'-]{0,39}$"
## The largest photo send_photo() takes.
const PHOTO_MAX_BYTES := 2 << 20
const PHOTOS_WAITING := 10   # the most a headset holds while the laptop is out of reach
const PHOTO_TRIES := 20

## Fired once the console has said who is playing. resume is the state passed
## to the last Core.checkpoint() when the facilitator chose Resume, else {}.
signal session_started(resume: Dictionary)
## Fired when the facilitator ends the session or sends the headset back to
## the lobby. The footer is already written.
signal session_ended
## The other players in this session, about ten times a second. Each entry:
## {player, name, head: [x, y, z, yaw, pitch], l: [x, y, z] or null, r: ...}.
signal peers_updated(peers: Array)
## The game's place on the shared map arrived, or was lost. See map_aligned.
signal map_changed(aligned: bool)
signal connection_changed(connected: bool)
## This student's look changed (the facilitator reset it, or set_avatar()).
signal avatar_changed(look: Dictionary)
## Every assigned student's look, by player number: {player(int): look}. Sent
## on connect and whenever a look changes. Peers also carry "avatar".
signal looks_updated(looks: Dictionary)
## The facilitator chose something for this student. kind is "scene", "activity" or
## "audio", and id is one from your game.json; "" stops the activity or audio. catch_up is
## true when this is where the group has got to, not a choice made just now: the game has
## started, resumed or reconnected. A one-shot sound should stay quiet then.
signal control(kind: String, id: String, catch_up: bool)
## The facilitator put the Avatar UI up for this student, or it came down: the facilitator hid
## it, or the console took their name. Every game has one (see docs/sdk.md): the student's
## look, a keyboard for their first name and a green check that calls submit_name().
## Core.avatar_ui says the same at any moment, so a game that starts late can just read it.
signal avatar_ui_changed(showing: bool)
## The console's answer to submit_name(). ok means it's taken: Core.first_name is first_name
## already, and avatar_ui_changed closes the panel next. If not, why says so in words to show
## the student. Nothing was stored, so keep the keyboard up.
signal name_result(ok: bool, first_name: String, why: String)
## One entry from the group log (see group_post). Every game in the group gets every entry,
## in this order, from the start of the log after a crash. player is who posted it, or 0 for
## the console's own: {"core": "join" or "leave", "player": n}, and for each control
## {"core": "control", "kind": k, "id": i, "rev": r, "players": [only some students]}.
signal group_event(rev: int, t: int, player: int, data: Dictionary)
## Every entry up to t has now arrived, so it's safe to act on that time. t is in ms since
## the session started, like network_ms(). It comes about ten times a second.
signal group_time(t: int)
## The SDK's local tools (desktop, perf, graphics) exist now, a frame after the game's _ready.
signal tools_ready
## The facilitator pressed Buzz for this student (a nudge from the Play tab). The SDK has already
## buzzed both controllers; a game may also show something, such as "Look for your teacher".
signal nudged

## Quit the game after session_ended (Core Launcher then shows the lobby).
var auto_quit := true
## Talking: how loudly this player is talking into the headset's microphone (0..1, CoreMic), sent
## with presence so other headsets can move their avatar's mouth (peers carry it as "t"). Set
## mic_enabled false before the session starts to keep the microphone off; a game may also set talk
## itself (e.g. desktop test mode). Needs audio/driver/enable_input and, on Android, RECORD_AUDIO.
var mic_enabled := true
var talk := 0.0
## A few bits the game defines for what other headsets should see of this player (for example
## "holding something in the left hand"), sent with presence; peers carry them as "f". 0 sends nothing.
var pose_flags := 0
var mic: CoreMic

## A test session (the Test session box on the Play tab) never bills, and every game shows
## "Test Session Running" in the middle of the view while one runs (CoreWatermark). This is
## true while it's showing.
var test_watermark_shown := false

## Hands for presence, if the game has them (e.g. XRController3D nodes).
var left_hand: Node3D
var right_hand: Node3D

## True once world coordinates are the shared map's, the same on every headset in the
## gym. Each headset's own floor restarts at zero with its tracking, so until then
## students aren't where they appear to each other.
var map_aligned := false
## Where this headset's own floor sits on the map. Core puts the game's XROrigin3D there.
var map_offset := Transform3D.IDENTITY
## Set this false if the game moves its XROrigin3D itself, and apply map_offset first.
var auto_align := true
## The game's XROrigin3D. Core finds it if this is left empty.
var xr_origin: Node3D

## Desktop test mode (no headset): drives the game's own XR rig from keyboard, mouse or
## gamepad, with a third-person camera. null on a headset. See desktop/core_desktop.gd.
var desktop: CoreDesktop
## Frame-rate measurement: calibration samples on a headset, predicted Pico fps on a laptop.
var perf: CorePerf
## Adaptive graphics quality: holds the refresh rate, raises quality when there's room.
## See perf/core_quality.gd. null with --core-no-quality.
var graphics: CoreQuality
## Draw other players (real and simulated) with the SDK's stand-in avatars. Turn on if your
## game doesn't draw them itself; the Sample Quiz does.
var draw_peers := false:
	set(v):
		draw_peers = v
		_update_peer_drawing()
var _peers_node: Node3D
var _peer_count := 0
var _peer_names := {}   # player -> name, kept between relays that leave names out

# Who and where. Filled from the console's "start" message.
var online := false          # launched by Core Launcher
## A spectator window (--core-watch): the laptop's view of the group, which Core Launcher starts while its Play tab's
## Spectator pill is on. It hears what every game in the group hears (session_started as player 0, the group log,
## peers_updated with every student, the looks) and says nothing back: no seat, no analytics, no presence, no posts.
## The one exception is watch_post.
var watching := false
## This spectator window's watch_post is heard: false on a Core Launcher from before it.
var watch_posts := false
var started := false
var session := ""
var player := 0
var player_count := 0
## What the student typed in the Avatar UI. Empty until then, and nothing depends on it.
var first_name := ""
var homeroom := ""
var field_trip_id := ""
var synthetic := true
var game_id := ""
## This student's look (see look/core_look.gd). Random when offline.
var avatar: Dictionary = {}
## Every student's look in the session, by player number.
var looks: Dictionary = {}
## How long the facilitator gives students at the mirror (seconds, 0 = no limit).
var look_seconds := 120
## What the facilitator has chosen for this student, by kind, as the control signal said.
var controls: Dictionary = {}
## True while the Avatar UI should be up for this student.
var avatar_ui := false
## How much of the group log this game has read.
var group_rev := 0

var _group_n := 0            # the last event this student posted
var _group_unseen: Array[Dictionary] = []  # {n, data} posted, not yet back in the log
var _group_sent := 0         # the last n sent on this connection
var _group_offline: Array = []   # [player, data] waiting to loop back, with no console
var _group_timer := 0.0
var _control_rev := 0        # the last control in this student's analytics
var _name_unanswered := ""   # the name sent, until the console answers
var _name_waiting := false
var _scene := ""             # what the game says it's on (report_state)
var _activity := ""
var _host := ""
var _device := ""
var _resume_requested := false
var _packs := ""
var _token := "" # this launch's token, on a secure console
var _local := StreamPeerTCP.new()      # to the launcher: closes when this process ends
var _local_port := 0
var _local_text := ""                   # what the launcher has sent, up to the next line end
var _stage_timer := 0.0
var _fps_timer := 0.0
var _ws := WebSocketPeer.new()
var _connected := false
var _reconnect_at := 0.0
var _offset_ms := 0          # console clock minus local clock
var _best_rtt := 1 << 30
var _started_ms := 0
var _seq := 1
var _pending: Array[Dictionary] = []   # {seq, text} not yet confirmed by the console
var _sent_up_to := 0
var _file: FileAccess
var _send_timer := 0.0
var _pose_timer := 0.0
var _presence_timer := 0.0
var _time_pings := 0
var _time_timer := 0.0
var _ending := false
var _avatar_unsent := false
var _watermark: CoreWatermark
var _photos: Array[Dictionary] = []    # {body, scene, t, tries} not yet taken by the console
var _photo_http: HTTPRequest
var _photo_busy := false
var _photo_wait := 0.0       # seconds until the next one may go


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := _args()
	_host = args.get("core-console", "")
	_device = args.get("core-device", "")
	session = args.get("core-session", "")
	_resume_requested = args.has("core-resume")
	_token = args.get("core-token", "")
	_packs = args.get("core-packs", "")
	watching = args.has("core-watch")
	online = _host != "" and session != "" and (_device != "" or watching)
	_start_local_tools.call_deferred()
	if not online:
		# Not launched by Core Launcher: run as a normal game.
		_emit_offline_start.call_deferred()
		return
	_local_port = int(args.get("core-local", 0))
	if _local_port > 0:
		_local.connect_to_host("127.0.0.1", _local_port)
	_connect()


# Once the game's own _ready has run (it may start OpenXR there), decide whether this is a
# headset or a laptop.
func _start_local_tools() -> void:
	await get_tree().process_frame
	if watching:   # a spectator window draws its own cameras: no desktop test mode or headset tools
		tools_ready.emit()
		return
	var args := _args()
	var xr := XRServer.primary_interface
	var on_headset := xr != null and xr.is_initialized()
	var headless := DisplayServer.get_name() == "headless"
	if not on_headset and not args.has("core-no-desktop") and (not headless or args.has("core-desktop")):
		desktop = CoreDesktop.new()
		desktop.name = "CoreDesktop"
		add_child(desktop)
	if (on_headset or desktop) and not args.has("core-no-perf"):
		perf = CorePerf.new()
		perf.name = "CorePerf"
		add_child(perf)
	if (on_headset or desktop) and not args.has("core-no-quality"):
		graphics = CoreQuality.new()
		graphics.name = "CoreQuality"
		add_child(graphics)
	_update_peer_drawing()
	tools_ready.emit()


# Keeps "Test Session Running" on whichever camera the game is drawing with, for a test session
# Core Launcher started. Offline (in the editor) there's no session, so nothing shows.
func _update_watermark() -> void:
	var want := online and started and synthetic
	var cam := get_viewport().get_camera_3d() if want else null
	if cam == null:
		if is_instance_valid(_watermark):
			_watermark.queue_free()
		_watermark = null
		test_watermark_shown = false
		return
	if not is_instance_valid(_watermark) or _watermark.is_queued_for_deletion():
		_watermark = CoreWatermark.new()
	if _watermark.get_parent() != cam:
		if _watermark.get_parent():
			_watermark.get_parent().remove_child(_watermark)
		cam.add_child(_watermark)
	test_watermark_shown = true


func _update_peer_drawing() -> void:
	if not is_inside_tree():
		return
	if draw_peers and _peers_node == null:
		_peers_node = CorePeers.new()
		_peers_node.name = "CorePeers"
		get_tree().root.add_child.call_deferred(_peers_node)
	elif not draw_peers and _peers_node:
		_peers_node.queue_free()
		_peers_node = null


## How many other players are in the session right now.
func peers_count() -> int:
	return _peer_count


func _emit_offline_start() -> void:
	avatar = Look.random()
	_started_ms = int(Time.get_unix_time_from_system() * 1000.0)
	started = true
	session_started.emit({})
	_group_offline.append([0, {"core": "join", "player": 1}])
	# --core-controls=scene:garden,audio:bell tries your handlers with no console.
	for pair in str(_args().get("core-controls", "")).split(",", false):
		var kv := pair.split(":", true, 1)
		try_control(kv[0], kv[1] if kv.size() > 1 else "")


# Arguments arrive as --key=value. On a desktop they are command-line arguments;
# Godot gives those after "--" separately, so read both lists. On a headset they
# are the launcher's intent extra.
func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_args() + OS.get_cmdline_user_args() + _android_args():
		if not a.begins_with("--core-"):
			continue
		var kv := a.substr(2).split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


# Godot drops command_line_params from anything another app starts, so the
# launcher sends its own extra and the SDK reads it from the launch intent.
func _android_args() -> PackedStringArray:
	if not Engine.has_singleton("AndroidRuntime"):
		return PackedStringArray()
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return PackedStringArray()
	var extra = activity.getIntent().getStringArrayExtra("core_args")
	return PackedStringArray() if extra == null else PackedStringArray(extra)


## Where a file from this game's content pack is on this device, for
## ProjectSettings.load_resource_pack(). "" when no launcher started the game.
func pack_path(file: String) -> String:
	return "" if _packs == "" else _packs.path_join(file)


# Sent to the console with everything the game asks it for. Empty on a dev console.
func _token_headers() -> PackedStringArray:
	return PackedStringArray() if _token == "" else PackedStringArray(["X-Core-Token: %s" % _token])


func _connect() -> void:
	var url := "ws://%s/ws/game?device=%s&session=%s&group=%d%s" % [_host, _device.uri_encode(), session.uri_encode(), group_rev, "&resume=1" if _resume_requested else ""]
	if watching:
		url = "ws://%s/ws/watch?session=%s&group=%d" % [_host, session.uri_encode(), group_rev]
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	_ws.handshake_headers = _token_headers()
	var err := _ws.connect_to_url(url)
	if err != OK:
		_reconnect_at = Time.get_ticks_msec() / 1000.0 + 2.0


func _process(delta: float) -> void:
	_update_watermark()
	if not online:
		_offline_group(delta)
		return
	_poll_local(delta)
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _connected:
			_connected = true
			_sent_up_to = 0  # resend everything unconfirmed
			_group_sent = 0
			_time_pings = 0
			connection_changed.emit(true)
			if _avatar_unsent:
				_avatar_unsent = false
				_send({"op": "avatar", "avatar": avatar})
		while _ws.get_available_packet_count() > 0:
			_on_message(_ws.get_packet().get_string_from_utf8())
	elif state == WebSocketPeer.STATE_CLOSED:
		if _connected:
			_connected = false
			connection_changed.emit(false)
		if _ending:
			return
		var t := Time.get_ticks_msec() / 1000.0
		if _reconnect_at == 0.0:
			_reconnect_at = t + 1.0
		elif t >= _reconnect_at:
			_reconnect_at = 0.0
			# A reconnect after start must not ask to resume again.
			_resume_requested = _resume_requested and not started
			_connect()
		return
	if not _connected or not started:
		return

	# Quickly at first, then on and on. A ping taken as the game loads says little, because the
	# answer sits waiting for a frame, and clocks drift over an hour.
	_time_timer -= delta
	if _time_timer <= 0.0:
		_time_pings += 1
		_time_timer = 0.2 if _time_pings < 30 else 5.0
		_send({"op": "time", "c": Time.get_unix_time_from_system() * 1000.0})
	if watching:   # the shared clock is all a spectator window asks for
		return

	_send_timer += delta
	if _send_timer >= 0.25:
		_send_timer = 0.0
		_flush()

	if mic_enabled and mic == null and online and started and desktop == null:
		mic = CoreMic.new()
		mic.name = "CoreMic"
		add_child(mic)
	if mic:
		talk = mic.level

	_send_photos(delta)

	_presence_timer += delta
	if _presence_timer >= 0.05:
		_presence_timer = 0.0
		_send_presence()
		_flush_group()

	_pose_timer += delta
	if _pose_timer >= 0.5:
		_pose_timer = 0.0
		_write_pose()


# The launcher watches this socket: it closing is how it learns this process
# ended, and a "bye" first is how it tells a clean finish from a crash.
func _poll_local(delta: float) -> void:
	if _local_port == 0:
		return
	_local.poll()
	if _local.get_status() == StreamPeerTCP.STATUS_CONNECTED and _local.get_available_bytes() > 0:
		_local_text += _local.get_utf8_string(_local.get_available_bytes())
		while _local_text.contains("\n"):
			var cut := _local_text.find("\n")
			_on_launcher(_local_text.substr(0, cut))
			_local_text = _local_text.substr(cut + 1)
	_fps_timer += delta
	if _fps_timer >= 2.0:
		_fps_timer = 0.0
		_tell_launcher({"op": "fps", "v": Engine.get_frames_per_second()})
	_stage_timer += delta
	if _stage_timer >= 0.5:
		_stage_timer = 0.0
		_tell_launcher_stage()
		_follow_map()


func _on_launcher(text: String) -> void:
	var m = JSON.parse_string(text)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match m.get("op"):
		"quit":
			end_session("lobby")
		"map":
			var aligned: bool = not m.get("lost", false)
			if aligned:
				var turn := Basis(Vector3.UP, deg_to_rad(float(m.yaw)))
				map_offset = Transform3D(turn, Vector3(float(m.x), 0.0, float(m.z)))
				map_aligned = true
				_follow_map()
			else:
				map_aligned = false
			map_changed.emit(aligned)


# Where this headset is on its own floor. The launcher holds that against the map, which
# picks up a recentre by itself. XROrigin3D's own move mustn't count, so this is raw.
func _tell_launcher_stage() -> void:
	var xr := XRServer.primary_interface
	if xr and xr.is_initialized():
		var t := XRServer.get_hmd_transform()
		_tell_launcher({"op": "stage", "x": t.origin.x, "z": t.origin.z, "yaw": _yaw_pitch(t).x, "tracked": _head_tracked()})


# False while the headset tracks rotation only, as one whose cameras can't see enough does: its
# position stops moving, and on an HTC the launcher calls it lost until it's tracked again.
func _head_tracked() -> bool:
	var head := XRServer.get_tracker("head") as XRPositionalTracker
	var pose: XRPose = head.get_pose("default") if head else null
	return pose == null or pose.tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_HIGH


func _follow_map() -> void:
	if not map_aligned or not auto_align:
		return
	if not is_instance_valid(xr_origin):
		var found := get_tree().root.find_children("*", "XROrigin3D", true, false)
		xr_origin = found[0] if found.size() > 0 else null
	if xr_origin:
		xr_origin.global_transform = map_offset


func _tell_launcher(d: Dictionary) -> void:
	if _local.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		_local.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())


func _on_message(text: String) -> void:
	var m = JSON.parse_string(text)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match m.get("op", ""):
		"start":
			_on_start(m)
		"time":
			var local := Time.get_unix_time_from_system() * 1000.0
			var rtt := local - float(m.c)
			_best_rtt += 1   # the fastest round trip is the truest, but not for ever
			if rtt <= _best_rtt:
				_best_rtt = int(rtt)
				_offset_ms = int(float(m.s) - (float(m.c) + rtt / 2.0))
		"lines_ack":
			var upto := int(m.seq)
			while _pending.size() > 0 and int(_pending[0].seq) <= upto:
				_pending.pop_front()
		"nudge":
			for hand in [left_hand, right_hand]:
				if hand is XRController3D:
					(hand as XRController3D).trigger_haptic_pulse("haptic", 0.0, 1.0, 0.25, 0.0)
			nudged.emit()
		"peers":
			var peers: Array = m.peers if typeof(m.get("peers")) == TYPE_ARRAY else []
			_peer_count = peers.size()
			for p in peers:
				if typeof(p) == TYPE_DICTIONARY:
					p["avatar"] = looks.get(int(p.get("player", 0)), {})
					# the console sends a name when it's new or changed (and every few seconds): fill in the rest
					if p.has("name"):
						_peer_names[int(p.get("player", 0))] = str(p.name)
					else:
						p["name"] = _peer_names.get(int(p.get("player", 0)), "")
			peers_updated.emit(peers)
		"looks":
			var got: Dictionary = m.get("looks", {}) if typeof(m.get("looks")) == TYPE_DICTIONARY else {}
			looks = {}
			for k in got:
				if typeof(got[k]) == TYPE_DICTIONARY:
					looks[int(k)] = Look.normalise(got[k])
			looks_updated.emit(looks)
		"avatar":
			if typeof(m.get("avatar")) == TYPE_DICTIONARY:
				avatar = Look.normalise(m.avatar)
				avatar_changed.emit(avatar)
		"control":
			# Volume goes through the launcher, so a game only needs it in its analytics.
			if _record_control(m, false):
				if m.kind == CONTROL_AVATAR_UI:
					_set_avatar_ui(m.id == "show")
				elif _for_game(m.kind):
					controls[m.kind] = m.id
					control.emit(m.kind, m.id, false)
		"name_result":
			_on_name_result(m)
		"group":
			_on_group(m)
		"end":
			end_session("end")


func _for_game(kind: String) -> bool:
	return kind in CONTROL_KINDS or kind.begins_with(CONTROL_SETTING)


func _on_group(m: Dictionary) -> void:
	var events: Array = m.events if typeof(m.get("events")) == TYPE_ARRAY else []
	for e in events:
		var rev := int(e.rev)
		if rev <= group_rev:
			continue
		group_rev = rev
		if int(e.player) == player:
			while _group_unseen.size() > 0 and int(_group_unseen[0].n) <= int(e.get("n", 0)):
				_group_unseen.pop_front()
		group_event.emit(rev, int(e.t), int(e.player), e.data)
	if int(m.get("t", 0)) > 0:
		group_time.emit(int(m.t))


func _on_start(m: Dictionary) -> void:
	watch_posts = watching and bool(m.get("watch_posts", false))
	if started:
		first_name = str(m.get("first_name", first_name))
		_catch_up(m.get("controls"))  # a reconnect: the session carries on
		if _name_waiting:
			_send({"op": "name", "first_name": _name_unanswered})
		return
	session = m.session
	player = int(m.player)
	player_count = int(m.player_count)
	_group_n = int(m.get("group_n", 0))
	first_name = m.first_name
	homeroom = m.get("homeroom", "")
	field_trip_id = m.field_trip_id
	synthetic = bool(m.get("synthetic", true))
	game_id = m.get("game", "")
	_started_ms = int(m.started_ms)
	_seq = int(m.next_seq)
	_offset_ms = int(float(m.server_ms) - Time.get_unix_time_from_system() * 1000.0)
	look_seconds = int(m.get("look_seconds", look_seconds))
	avatar = Look.normalise(m.avatar) if typeof(m.get("avatar")) == TYPE_DICTIONARY else Look.random()
	if not watching:
		_open_file()
	started = true
	var resume: Dictionary = m.get("resume", {}) if typeof(m.get("resume")) == TYPE_DICTIONARY else {}
	_line({"kind": "ev", "type": "launch", "resume": not resume.is_empty(), "sdk": SDK_VERSION})
	session_started.emit(resume)
	_catch_up(m.get("controls"))


# Writes a control into the student's analytics, once, whatever happens to the game. A
# control already written, by this run or an earlier one, comes back false.
func _record_control(c: Dictionary, late: bool) -> bool:
	var rev := int(c.get("rev", 0))
	if rev <= _control_rev:
		return false
	_control_rev = rev
	var f := {"action": c.get("action", ""), "rev": rev}
	if late:
		f.catch_up = true
	_ev("teacher_action", f)
	return true


# Brings the game up to where its group has got to, after a start, resume or reconnect.
func _catch_up(m: Variant) -> void:
	if typeof(m) != TYPE_DICTIONARY:
		return
	_control_rev = maxi(_control_rev, int(m.get("rev", 0)))
	var missed: Variant = m.get("missed")
	if typeof(missed) == TYPE_ARRAY:
		for c in missed:
			_record_control(c, true)
	var state: Variant = m.get("state")
	if typeof(state) == TYPE_DICTIONARY:
		var kinds: Array = CONTROL_KINDS.duplicate()
		for kind in state:
			if str(kind).begins_with(CONTROL_SETTING):
				kinds.append(kind)
		for kind in kinds:
			var id := str(state.get(kind, ""))
			if id != controls.get(kind, ""):
				controls[kind] = id
				control.emit(kind, id, true)
		_set_avatar_ui(str(state.get(CONTROL_AVATAR_UI, "")) == "show")
	_send_state()


## Tells the facilitator which scene and activity this student is on. Call it when they
## change. The SDK repeats it on every reconnect.
func report_state(scene_id: String, activity_id := "") -> void:
	_scene = scene_id
	_activity = activity_id
	_send_state()


## Offline only: acts as if the facilitator had sent a control, so you can try your
## handlers in the editor or in desktop test mode. "avatar_ui" with "show" or "" works too.
func try_control(kind: String, id := "") -> void:
	if online:
		push_warning("Core.try_control: the facilitator sends controls here")
		return
	if kind == CONTROL_AVATAR_UI:
		_set_avatar_ui(id == "show")
	else:
		controls[kind] = id
		control.emit(kind, id, false)
	_group_offline.append([0, {"core": "control", "kind": kind, "id": id}])


func _set_avatar_ui(showing: bool) -> void:
	if showing != avatar_ui:
		avatar_ui = showing
		avatar_ui_changed.emit(showing)


## The Avatar UI's green check: sends the name the student typed, the first word of it.
## A student can send a new one at any time, and it replaces the old. name_result answers,
## so leave the keyboard up until then. A dropped connection only delays it. Never put a
## name in an event: a session file's header is the only place one lives.
func submit_name(typed: String) -> void:
	if not online:
		_offline_name(typed)
		return
	_name_unanswered = typed
	_name_waiting = true
	_send({"op": "name", "first_name": typed})


func _on_name_result(m: Dictionary) -> void:
	_name_waiting = false
	var ok := bool(m.get("ok", false))
	var kept := str(m.get("first_name", ""))
	if ok:
		first_name = kept
		_ev("name_set", {})  # that it happened, and not the name
	name_result.emit(ok, kept, str(m.get("why", "")))


# With no console the rule is the same, and the panel closes the same way.
func _offline_name(typed: String) -> void:
	var words := typed.strip_edges().split(" ", false)
	var word := words[0] if words.size() > 0 else ""
	var rule := RegEx.create_from_string(NAME_RULE)
	var why := ""
	if word == "":
		why = "Type your first name."
	elif word.length() > 40:
		why = "That name is too long. Use 40 letters or fewer."
	elif rule.search(word) == null:
		why = "Start with a letter, and use only letters, hyphens and apostrophes."
	if why != "":
		name_result.emit(false, "", why)
		return
	# A last name keeps its first letter only, as the console does: "Ava Lee" is "Ava L.".
	if words.size() > 1 and RegEx.create_from_string("^\\p{L}").search(words[1]) != null:
		word += " " + words[1].left(1).to_upper() + "."
	first_name = word
	name_result.emit(true, word, "")
	_set_avatar_ui(false)


## Adds an event to the group log, for what every headset has to agree on: a vote, who got
## to something first. The console numbers it and sends it to every game in the group, this
## one included, through group_event, so wait for it there. Run the same rules over the log on
## every headset and they all reach the same answer, with no host to lose. Offline it
## comes straight back, as player 1. Keep data small (4 KB at most).
func group_post(data: Dictionary) -> void:
	if watching:
		return   # a spectator window only watches
	if not online:
		_group_offline.append([1, data])
		return
	_group_n += 1
	_group_unseen.append({"n": _group_n, "data": data})


## A spectator window's press on a menu of the game's own, for the facilitator at the laptop. It comes to every game in the
## group through group_event, from player 0, as {"core": "screen", "d": data}: a name only the console can write, so rules can
## tell it from anything a headset posts. Let the facilitator allow it first, with a setting. Says whether it was sent: false when
## this isn't a spectator window, when Core Launcher is too old (watch_posts) and while the connection is down. It isn't sent
## again, as a press is for now. Keep data small (4 KB at most), without a "core" of its own.
func watch_post(data: Dictionary) -> bool:
	if not watch_posts or not _connected or _ending:
		return false
	_send({"op": "screen_post", "data": data})
	return true


# Kept until the event comes back in the log, so a dropped connection loses nothing.
func _flush_group() -> void:
	var batch: Array[Dictionary] = []
	for e in _group_unseen:
		if int(e.n) > _group_sent:
			batch.append(e)
			_group_sent = int(e.n)
		if batch.size() >= 100:
			break
	if batch.size() > 0:
		_send({"op": "group_post", "events": batch})


# With no console the log is this game alone, on the same ten-a-second beat.
func _offline_group(delta: float) -> void:
	_group_timer += delta
	if not started or _group_timer < 0.1:
		return
	_group_timer = 0.0
	var t := network_ms()
	for e in _group_offline:
		group_rev += 1
		group_event.emit(group_rev, t, e[0], e[1])
	_group_offline.clear()
	group_time.emit(t)


func _send_state() -> void:
	_send({"op": "state", "scene": _scene, "activity": _activity})


## Saves the student's look for the rest of the trip (call it when they
## finish at the mirror). Every other game in the session redraws them.
func set_avatar(look: Dictionary) -> bool:
	look = Look.normalise(look)
	if not Look.is_valid(look):
		push_warning("Core.set_avatar: a choice is out of range")
		return false
	avatar = look
	if player > 0:
		looks[player] = look
	avatar_changed.emit(look)
	if online and _connected:
		_send({"op": "avatar", "avatar": look})
	else:
		_avatar_unsent = online
	return true


## Milliseconds since the session started, on the console's clock. Every
## headset agrees on it, so two students' events can be compared.
func network_ms() -> int:
	return max(0, int(Time.get_unix_time_from_system() * 1000.0) + _offset_ms - _started_ms)


# ---- Analytics API (event names follow vrcore.headset/1) ----
# run is the activity id with its repeat, "atom_builder#0"; pass just the
# activity and #0 is added. item, reason, obj and target are short codes
# ([a-z0-9_]), used as localisation keys by Core Portal.

func activity_join(run: String) -> void:
	_ev("activity_join", {"run": _run(run)})

func activity_leave(run: String, completed: bool, score := -1, max_score := -1) -> void:
	var f := {"run": _run(run), "completed": completed}
	if score >= 0:
		f.score = score
	if max_score >= 0:
		f.max_score = max_score
	_ev("activity_leave", f)

func item_shown(run: String, item: String, phase := "main") -> void:
	_ev("item_shown", {"run": _run(run), "item": item, "phase": phase})

func answer_change(run: String, item: String) -> void:
	_ev("answer_change", {"run": _run(run), "item": item})

func answer(run: String, item: String, attempt: int, correct: bool, reason := "") -> void:
	var f := {"run": _run(run), "item": item, "attempt": attempt, "correct": correct}
	if reason != "":
		f.reason = reason
	_ev("answer_submit", f)

func hint(run: String, item: String) -> void:
	_ev("hint", {"run": _run(run), "item": item})

func grab(run: String, obj: String) -> void:
	_ev("grab", {"run": _run(run), "obj": obj})

func place(run: String, obj: String, correct: bool) -> void:
	_ev("place", {"run": _run(run), "obj": obj, "correct": correct})

func content_dwell(target: String, ms: int) -> void:
	_ev("content_dwell", {"target": target, "ms": ms})

func hmd_off() -> void:
	_ev("hmd_off", {})

func hmd_on() -> void:
	_ev("hmd_on", {})

func quality(issue: String, ms: int) -> void:
	_ev("quality", {"issue": issue, "ms": ms})

## Saves a resume point. The console keeps the latest one per student; when the
## facilitator taps Resume, session_started receives this state.
func checkpoint(state: Dictionary) -> void:
	_ev("checkpoint", {"state": state})

## Any other event type. Core Portal skips types it doesn't know.
func event(type: String, fields := {}) -> void:
	_ev(type, fields)


## Sends a photo of the game to the class's laptop, for the teacher's results page: jpeg is a JPEG
## file's bytes (Image.save_jpg_to_buffer), up to 2 MB, and scene the name of the place it shows, if
## any. The laptop knows whose headset it is, so never put a student's name in the picture. It goes
## in the background, and again after a Wi-Fi drop. False: it can't go (no Core Launcher, a test
## session, a spectator screen, not a JPEG or too large, or too many waiting).
func send_photo(jpeg: PackedByteArray, scene := "") -> bool:
	if not online or not started or watching or synthetic or _ending:
		return false
	if jpeg.size() < 5 or jpeg.size() > PHOTO_MAX_BYTES or jpeg[0] != 0xFF or jpeg[1] != 0xD8:
		return false
	if _photos.size() >= PHOTOS_WAITING:
		return false
	if _photos.is_empty():
		_photo_wait = player * 0.1   # a whole class takes its photos at the same moment
	_photos.append({"body": jpeg, "scene": scene, "t": network_ms(), "tries": 0})
	return true


func _send_photos(delta: float) -> void:
	_photo_wait -= delta
	if _photos.is_empty() or _photo_busy or _photo_wait > 0.0:
		return
	if _photo_http == null:
		_photo_http = HTTPRequest.new()
		_photo_http.name = "CorePhotos"
		_photo_http.use_threads = true
		_photo_http.timeout = 30.0
		add_child(_photo_http)
		_photo_http.request_completed.connect(_on_photo_sent)
	var p := _photos[0]
	p.tries = int(p.tries) + 1
	var url := "http://%s/photos?device=%s&session=%s" % [_host, _device.uri_encode(), session.uri_encode()]
	var headers := _token_headers()
	headers.append("Content-Type: image/jpeg")
	headers.append("X-Core-Scene: %s" % str(p.scene).uri_encode())
	headers.append("X-Core-T: %d" % int(p.t))
	_photo_busy = true
	if _photo_http.request_raw(url, headers, HTTPClient.METHOD_PUT, p.body) != OK:
		_on_photo_sent(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


# Any answer about the photo itself ends it, a refusal too: only a lost connection or a laptop
# in trouble is worth another go.
func _on_photo_sent(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_photo_busy = false
	var again := result != HTTPRequest.RESULT_SUCCESS or code >= 500
	if again and int(_photos[0].tries) < PHOTO_TRIES:
		_photo_wait = 5.0
		return
	if again or code >= 400:
		push_warning("Core: a photo wasn't taken (result %d, answer %d)" % [result, code])
	_photos.pop_front()


## Ends the session from the game's side (also called when the console says so):
## writes the footer, tells the console, and quits if auto_quit.
func end_session(reason := "quit") -> void:
	if _ending:
		return
	_ending = true
	_tell_launcher({"op": "bye"})
	if online and started:
		_flush()
		if _file:
			_file.store_line(JSON.stringify({"kind": "footer", "seq": _seq, "t": network_ms(), "last_seq": _seq - 1}))
			_file.flush()
		_send({"op": "bye", "reason": reason})
		_ws.close()
	session_ended.emit()
	if auto_quit:
		# Let the close frame go out before the process ends.
		await get_tree().create_timer(0.3).timeout
		get_tree().quit()


# ---- Internals ----

func _run(run: String) -> String:
	return run if run.contains("#") else run + "#0"

func _ev(type: String, fields: Dictionary) -> void:
	var d := fields.duplicate()
	d.kind = "ev"
	d.type = type
	_line(d)

func _line(d: Dictionary) -> void:
	if not online or not started or _ending or watching:
		return
	d.seq = _seq
	d.t = network_ms()
	_seq += 1
	var text := JSON.stringify(d)
	if _file:
		_file.store_line(text)
		_file.flush()
	_pending.append({"seq": d.seq, "text": text})

func _flush() -> void:
	if not _connected:
		return
	var batch: PackedStringArray = []
	for p in _pending:
		if int(p.seq) > _sent_up_to:
			batch.append(p.text)
			_sent_up_to = int(p.seq)
		if batch.size() >= 200:
			break
	if batch.size() > 0:
		_ws.send_text('{"op":"lines","lines":[' + ",".join(batch) + "]}")

func _send(d: Dictionary) -> void:
	if watching and not d.get("op") in ["time", "screen_post"]:
		return
	if _connected and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(d))

func _open_file() -> void:
	var dir := "user://core_sessions/%s" % session
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%d.jsonl" % [dir, player]
	_file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if _file:
		_file.seek_end()

## Sends a headset performance sample to the console (CorePerf calls this).
func _send_perf(sample: Dictionary) -> void:
	if online and started:
		_send({"op": "perf", "sample": sample})

func _head() -> Transform3D:
	if desktop and is_instance_valid(desktop.origin):
		return desktop.head_global()
	var cam := get_viewport().get_camera_3d()
	return cam.global_transform if cam else Transform3D.IDENTITY

# Godot: y up, -z forward, yaw counter-clockwise seen from above.
func _yaw_pitch(t: Transform3D) -> Vector2:
	var f := -t.basis.z
	return Vector2(rad_to_deg(atan2(-f.x, -f.z)), rad_to_deg(asin(clampf(f.y, -1.0, 1.0))))

func _send_presence() -> void:
	var t := _head()
	var yp := _yaw_pitch(t)
	# a millimetre and a tenth of a degree: Godot writes 17 digits otherwise, and 36 headsets send this 20 times a second
	var m := {"op": "presence", "head": [snappedf(t.origin.x, 0.001), snappedf(t.origin.y, 0.001), snappedf(t.origin.z, 0.001), snappedf(yp.x, 0.1), snappedf(yp.y, 0.1)]}
	if left_hand:
		var l := left_hand.global_position
		m.l = [snappedf(l.x, 0.001), snappedf(l.y, 0.001), snappedf(l.z, 0.001)]
	if right_hand:
		var r := right_hand.global_position
		m.r = [snappedf(r.x, 0.001), snappedf(r.y, 0.001), snappedf(r.z, 0.001)]
	if talk > 0.02:
		m.t = snappedf(talk, 0.01)
	if pose_flags != 0:
		m.f = pose_flags
	_send(m)

# vrcore.headset/1 pose: [x, z, y, yaw, pitch] in Unity's convention (z
# forward, yaw clockwise from +z, pitch positive looking down), so files from
# Unity and Godot titles read the same.
func _write_pose() -> void:
	var t := _head()
	var f := -t.basis.z
	var yaw := rad_to_deg(atan2(f.x, -f.z))
	var pitch := rad_to_deg(-asin(clampf(f.y, -1.0, 1.0)))
	_line({"kind": "pose", "v": [snappedf(t.origin.x, 0.001), snappedf(-t.origin.z, 0.001), snappedf(t.origin.y, 0.001), snappedf(fposmod(yaw, 360.0), 0.1), snappedf(pitch, 0.1)]})
