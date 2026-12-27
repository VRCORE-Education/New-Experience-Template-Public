extends Node
## Networking (autoload "Net"). Two ways to run a class, with the same signals and calls for the rest
## of the game:
##
## Under Core Launcher (Pico, the real way). There is no host. Every headset runs the Sim itself over
## the console's group log (Core.group_post): what a student does is posted, comes back in one order
## on every headset, and steps the same rules in fixed steps of 100 ms on the console's clock, so they
## all reach the same answer. Positions come from the SDK's presence (Core.peers_updated).
##
## The laptop path (desktop tests, Quest 2). The facilitator laptop is the server (ENet); headsets are
## clients. Headsets send their pose 20 times a second; the server sends everyone a packed snapshot of
## all players 20 times a second, plus reliable state messages. The server also shouts a UDP broadcast
## every second so headsets can find it with no setup.

signal state_received(state: Dictionary)
signal snapshot_received(players: Array)   # Array of Dictionaries (see unpack_snapshot)
signal welcomed(seat: int)
signal connection_changed(connected: bool)
signal client_event(peer_id: int, kind: String, data: Dictionary)   # the Sim's side: an event from a headset
signal looks_changed()   # `looks` changed (anyone's avatar look)
signal caught_up()       # Core Launcher: this headset has read the group log up to now
signal align_check()     # the laptop thinks this headset's floor is turned: the student asks the teacher
signal nudged()          # the teacher pressed Buzz on this seat on the laptop
signal state_requested(peer_id: int)

const SNAP_HZ := 20.0
const MAX_PEERS := 40
## The laptop's discovery shout. Every game has its own, so its headsets never join another game's laptop (tools/new_game.py, docs/new-game.md).
const MAGIC := "NEX1"
const STEP_MS := 100
const CATCH_UP_MS := 2000
## What a student's game keeps to itself under Core Launcher (logged, not posted). Everything else goes
## through the group log, because something on every headset counts it.
const PRIVATE_EVENTS := ["perf_level", "space", "welcomed", "aligned", "recentred", "room_warning", "room_layout"]

var peer: ENetMultiplayerPeer
var connected := false
var my_seat := 0
var server_found_ip := ""
## Every player's avatar look (Core SDK look record, see CoreLook) by seat, on server and headsets.
var looks := {}
var my_look := {}          # this headset's look, re-sent after a reconnect
var my_name := ""          # this headset's first name for the tags (laptop path), re-sent after a reconnect
## Every player's name by seat, as their classmates read it over their head (NameTags): a first name, with a
## last initial when two share one ("Ava L."). Under Core Launcher it comes with the console's peers;
## simulated students have made-up ones. Never logged or stored.
var names := {}
const BOT_NAMES := ["Ava", "Ben", "Cleo", "Dev", "Eli", "Fay", "Gus", "Hana", "Ivo", "Jun", "Kai", "Lea",
	"Milo", "Nia", "Omar", "Pia", "Quinn", "Rosa", "Sam", "Tess", "Uma", "Vic", "Wren", "Xavi", "Yara", "Zed",
	"Ava M.", "Noah", "Iris", "Leo", "Maya", "Theo", "Zoë-Anne", "Mateo", "Lily", "Jude"]
var _looks_dirty := false
## A spectator screen making its highlights reel (SpectatorReelMaker) plays the session back through the same signals:
## while this is set, the class's live snapshots and state keep the link alive but aren't passed on.
var hold_feed := false

# Under Core Launcher
var core := false          # the console's group log stands in for the laptop server
var sim: Node              # the Sim on this machine, which the log steps
var replaying := false     # reading the log back: none of it is new, so nothing is logged or shown
var catching_up := false   # back behind the class (taken off, asleep, no Wi-Fi): nothing shown until level
var resume := {}           # this student's last checkpoint, when the facilitator chose Resume
var _group: Array = []     # [t, player, data] entries waiting for their step
var _group_i := 0
var _clock := 0            # every entry up to this time (ms) has been applied
var _mark := 0             # the console says every entry up to this time has arrived
var _first_mark := -1
var _peer_from := {}       # seat -> {head, hq, lh, rh, talk}: drawn between the last two updates
var _peer_to := {}
var _peer_at := 0

# Server side
var players := {}          # peer id -> Dictionary (seat, color, device, head, hq, lh, rh, fps, bot, last, talk)
var seats_by_device := {}  # device id -> seat number, so a headset that reconnects keeps its seat
var next_seat := 1
var _snap_accum := 0.0
var _bcast: PacketPeerUDP
var _bcast_accum := 0.0

# Client side
var _listen: PacketPeerUDP
var _join_retry := 0.0
## The laptop sends 20 snapshots a second. When none has come for this long the link is dead (the headset
## slept behind the system menu, was taken off, or walked out of Wi-Fi): reconnect at once rather than wait
## out ENet's own timeout (up to 30 s), so a student is back in seconds.
const SILENT_MS := 2500
var _last_heard := 0
var reconnects := 0
## Server: how long a silent headset keeps its place before it counts as gone.
const PEER_TIMEOUT_MS := 6000

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func():
		_last_heard = Time.get_ticks_msec()
		_set_connected(true)
		if Config.is_spectator():
			c_watch.rpc_id(1)   # a second screen (docs/spectator.md): the class's state and positions, no seat
		else:
			c_hello.rpc_id(1, OS.get_unique_id() + Config.device_suffix)
		_flush_unsent())
	multiplayer.connection_failed.connect(func(): _drop_client())
	multiplayer.server_disconnected.connect(func(): _drop_client())
	# The laptop path: a name typed at the Avatar UI goes to the laptop, which hands it to every headset for
	# the tags. Under Core Launcher the console does this (names come with its peers).
	Core.name_result.connect(func(ok: bool, kept: String, _why: String):
		if ok and not core:
			send_name(kept))

func is_server() -> bool:
	return core or (peer != null and multiplayer.is_server())

# ---------------------------------------------------------------- Core Launcher
## This machine plays and also runs the shared rules, like every other headset in the group.
## A spectator window (Core.watching, docs/spectator.md) runs the rules too, from the same log, so it sees what the
## class sees, but it has no seat and posts nothing (send_event and send_pose return first).
func start_core() -> void:
	core = true
	replaying = true
	if not Config.is_spectator():
		Config.role = "local"
	Core.session_started.connect(_core_started)
	Core.group_event.connect(func(_rev: int, t: int, player: int, data: Dictionary): _group.append([t, player, data]))
	Core.group_time.connect(_core_time)
	Core.peers_updated.connect(_core_peers)
	Core.connection_changed.connect(_set_connected)
	Core.looks_updated.connect(func(all: Dictionary):
		looks = all
		looks_changed.emit())

func _core_started(saved: Dictionary) -> void:
	resume = saved
	# With no console (a simulated student run alone) the SDK puts this game's posts in the log as player 1.
	my_seat = Core.player if Core.player > 0 else (0 if Config.is_spectator() else 1)
	looks = Core.looks
	_set_connected(true)
	welcomed.emit(my_seat)

func _core_time(t: int) -> void:
	_mark = t
	if _first_mark < 0:
		_first_mark = t

## Steps the rules up to the console's time. After a crash that can be an hour of it, so it takes a
## little of each frame rather than freezing the headset.
func _core_pump() -> void:
	if not replaying and not catching_up and _mark - _clock > CATCH_UP_MS:
		catching_up = true
	var from := Time.get_ticks_usec()
	while _clock + STEP_MS <= _mark:
		_clock += STEP_MS
		while _group_i < _group.size() and int(_group[_group_i][0]) <= _clock:
			_core_apply(_group[_group_i])
			_group_i += 1
		if sim:
			sim.core_step(STEP_MS / 1000.0)
		if Time.get_ticks_usec() - from > 6000:
			break
	if _group_i > 2048:
		_group = _group.slice(_group_i)
		_group_i = 0
	if replaying and _first_mark >= 0 and _clock + STEP_MS > _first_mark:
		replaying = false
		if sim:
			sim.broadcast()
		caught_up.emit()
	if catching_up and _mark - _clock <= STEP_MS:
		catching_up = false
		if sim:
			sim.broadcast()

func _core_apply(e: Array) -> void:
	var player: int = e[1]
	var d: Dictionary = e[2]
	if player > 0:
		if players.has(player):
			_log_client_event(player, str(d.get("k", "")), d.get("d", {}))
		return
	match str(d.get("core", "")):
		"join":
			_core_join(int(d.player))
		"leave":
			Analytics.log_event("leave", {"seat": int(d.player)})
			players.erase(int(d.player))
			_peer_to.erase(int(d.player))
		"control":
			if sim:
				sim.core_control(d)
		"screen":     # the laptop's own screen (screen_asks). The console writes this name, so no headset can pretend to be it
			var asked: Variant = d.get("d")
			if sim and asked is Dictionary:
				sim._teacher_asks(0, asked)

# The console says who is here, in one order on every headset, so everyone counts the same people.
func _core_join(seat: int) -> void:
	players[seat] = {"seat": seat, "color": seat - 1, "device": "", "head": Vector3(0, 1.6, 0),
		"hq": Quaternion.IDENTITY, "lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": false, "joined": 0}
	Analytics.log_event("join", {"seat": seat})

func _core_peers(peers: Array) -> void:
	_peer_from = _peer_to
	_peer_to = {}
	_peer_at = Time.get_ticks_msec()
	for p in peers:
		if str(p.get("name", "")) != "":
			names[int(p.player)] = str(p.name)
		var h: Array = p.head
		_peer_to[int(p.player)] = {"head": Vector3(h[0], h[1], h[2]),
			"hq": Quaternion(Basis(Vector3.UP, deg_to_rad(h[3])) * Basis(Vector3.RIGHT, deg_to_rad(h[4]))),
			"lh": _vec(p.get("l")), "rh": _vec(p.get("r")), "talk": float(p.get("t", 0.0)), "hold": int(p.get("f", 0)) & 3,
			"aim": PoseAim.unpack(int(p.get("f", 0)) >> 2)}

static func _vec(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a is Array and a.size() == 3 else Vector3.ZERO

# The console relays ten times a second and the game draws people twenty times a second, so each
# person is drawn between their last two positions.
func _core_snapshot() -> void:
	var k := clampf((Time.get_ticks_msec() - _peer_at) / 100.0, 0.0, 1.0)
	var out := []
	for seat in _peer_to:
		var to: Dictionary = _peer_to[seat]
		var was: Dictionary = _peer_from.get(seat, to)
		var v := {"seat": seat, "color": seat - 1, "bot": false, "head": was.head.lerp(to.head, k),
			"hq": was.hq.slerp(to.hq, k), "lh": was.lh.lerp(to.lh, k), "rh": was.rh.lerp(to.rh, k),
			"talk": lerpf(was.get("talk", 0.0), to.get("talk", 0.0), k), "hold": int(to.get("hold", 0)),
			"aim": PoseAim.between(was.get("aim", Vector3.ZERO), to.get("aim", Vector3.ZERO), k)}
		out.append(v)
		if players.has(seat):
			players[seat].head = v.head
			players[seat].hq = v.hq
	snapshot_received.emit(out)

# ---------------------------------------------------------------- hosting
func host() -> Error:
	if core:
		return OK
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(Config.port, MAX_PEERS)
	if err != OK:
		push_error("Could not start server on port %d (%s)" % [Config.port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	_bcast = PacketPeerUDP.new()
	_bcast.set_broadcast_enabled(true)
	_bcast.set_dest_address("255.255.255.255", Config.discovery_port)
	_set_connected(true)
	if Config.is_player():   # local mode: the facilitator machine also plays, as peer 1
		_register(1, "local")
		my_seat = players[1].seat
		welcomed.emit.call_deferred(my_seat)
	print("[net] server on port %d, addresses %s" % [Config.port, local_addresses()])
	return OK

static func local_addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

# ---------------------------------------------------------------- joining
func join() -> void:
	_listen = PacketPeerUDP.new()
	var err := _listen.bind(Config.discovery_port)
	if err != OK:
		push_warning("[net] cannot listen for discovery (%s); using configured IP only" % error_string(err))
		_listen = null
	_join_retry = 0.5

func _try_connect(ip: String) -> void:
	if peer != null:
		return
	peer = ENetMultiplayerPeer.new()
	if peer.create_client(ip, Config.port) != OK:
		peer = null
		return
	server_found_ip = ip
	multiplayer.multiplayer_peer = peer
	print("[net] connecting to ", ip)

## This machine stood still for longer than `ms` (Android pauses a headset's game behind the system menu or
## when it is taken off): the laptop has let go of it by now, so don't wait to notice.
var _last_frame := 0
func _woke_after(ms: int) -> bool:
	var now := Time.get_ticks_msec()
	var gap := now - _last_frame
	_last_frame = now
	return gap > ms and gap < now

## The link went quiet: drop it and dial the same laptop straight away (no discovery wait). The laptop gives
## the same seat back (seats_by_device) and sends the state as it stands now.
func _reconnect_now(why: String) -> void:
	var ip := server_found_ip
	print("[net] %s: reconnecting to %s" % [why, ip])
	reconnects += 1
	if peer:
		peer.close()
	multiplayer.multiplayer_peer = null
	peer = null
	_set_connected(false)
	if ip != "":
		_try_connect(ip)
	_join_retry = 2.0

func _drop_client() -> void:
	if is_server():
		return
	multiplayer.multiplayer_peer = null
	peer = null
	_set_connected(false)
	_join_retry = 2.0

func _set_connected(c: bool) -> void:
	connected = c
	connection_changed.emit(c)

func _process(delta: float) -> void:
	if core:
		_core_pump()
		_snap_accum += delta
		if _snap_accum >= 1.0 / SNAP_HZ:
			_snap_accum = 0.0
			_core_snapshot()
		return
	var woke := _woke_after(PEER_TIMEOUT_MS)
	if is_server():
		_bcast_accum += delta
		if _bcast_accum >= 1.0 and _bcast:
			_bcast_accum = 0.0
			_bcast.put_packet(("%s|%d" % [MAGIC, Config.port]).to_utf8_buffer())
		if _looks_dirty:
			_looks_dirty = false
			if multiplayer.get_peers().size() > 0:
				s_looks.rpc(looks)
				s_names.rpc(names)
			looks_changed.emit()
		_snap_accum += delta
		if _snap_accum >= 1.0 / SNAP_HZ:
			_snap_accum = 0.0
			var snap := pack_snapshot()
			if multiplayer.get_peers().size() > 0:
				s_snap.rpc(snap)
			snapshot_received.emit(unpack_snapshot(snap))
	elif peer != null and connected and (Time.get_ticks_msec() - _last_heard > SILENT_MS or woke):
		_reconnect_now("woke after a pause" if woke else "nothing from the laptop for %.1f s" % [(Time.get_ticks_msec() - _last_heard) / 1000.0])
	elif peer == null and (Config.role == "player" or Config.is_spectator()):
		if _listen:
			while _listen.get_available_packet_count() > 0:
				var pkt := _listen.get_packet().get_string_from_utf8()
				if pkt.begins_with(MAGIC):
					_try_connect(_listen.get_packet_ip())
		_join_retry -= delta
		if _join_retry <= 0.0 and peer == null:
			_join_retry = 3.0
			if Config.server_ip != "":
				_try_connect(Config.server_ip)

# ---------------------------------------------------------------- players (server)
func _on_peer_connected(id: int) -> void:
	if is_server():
		print("[net] peer connected ", id)
		if peer and not core:
			var p := peer.get_peer(id)
			if p:
				p.set_timeout(32, PEER_TIMEOUT_MS / 2, PEER_TIMEOUT_MS)

func _on_peer_disconnected(id: int) -> void:
	if is_server() and players.has(id):
		Analytics.log_event("leave", {"seat": players[id].seat})
		players.erase(id)

func _register(id: int, device: String) -> void:
	# The same headset coming back before its old link timed out: the old one is a ghost. Drop it, so the
	# class sees one of this student, not a frozen copy where they paused.
	if device != "":
		for old_id in players.keys():
			if old_id != id and str(players[old_id].get("device", "")) == device:
				print("[net] seat %d is back (peer %d replaces %d)" % [players[old_id].seat, id, old_id])
				players.erase(old_id)
				if peer and peer.get_peer(old_id):
					peer.disconnect_peer(old_id, true)
	var seat: int
	if seats_by_device.has(device) and device != "":
		seat = seats_by_device[device]
	else:
		seat = next_seat
		next_seat += 1
		seats_by_device[device] = seat
	players[id] = {"seat": seat, "color": seat - 1, "device": device, "head": Vector3(0, 1.6, 0),
		"hq": Quaternion.IDENTITY, "lh": Vector3(-0.2, 1.0, 0), "rh": Vector3(0.2, 1.0, 0),
		"fps": 0, "bot": false, "joined": Time.get_unix_time_from_system()}
	Analytics.log_event("join", {"seat": seat, "device": device.sha256_text().substr(0, 12)})

## A simulated student (Bots), with the same look and name every run.
func add_bot(id: int) -> void:
	var seat := 100 + (-id)
	players[id] = {"seat": seat, "color": seat, "device": "", "head": Vector3(0, 1.6, 0),
		"hq": Quaternion.IDENTITY, "lh": Vector3.ZERO, "rh": Vector3.ZERO, "fps": 0, "bot": true, "joined": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = seat
	looks[seat] = CoreLook.random(rng)
	names[seat] = BOT_NAMES[posmod(-id - 1, BOT_NAMES.size())]
	_looks_dirty = true

func remove_bot(id: int) -> void:
	if players.has(id):
		looks.erase(players[id].seat)
		names.erase(players[id].seat)
		_looks_dirty = true
	players.erase(id)

func real_players() -> Array:
	return players.keys().filter(func(k): return not players[k].bot)

# ---------------------------------------------------------------- client API
## How loudly this player is talking into the headset's microphone (0..1). Only this number goes to the
## other headsets, never the audio. Under Core Launcher the SDK measures it (Core.talk); on the laptop path
## a CoreMic is made here, on headsets only (the facilitator laptop never opens its microphone).
var _mic: CoreMic
func my_talk() -> float:
	if core:
		return Core.talk
	if _mic == null and OS.has_feature("android") and Core.mic_enabled:
		_mic = CoreMic.new()
		_mic.name = "Mic"
		add_child(_mic)
	return _mic.level if _mic else 0.0

## Called by the local Player 20 times a second.
## hold: bit 1 the left hand carries something, bit 2 the right (the game decides what that means).
## aim: the way they point what they carry (Grabbable.aims, a flashlight), or zero for nothing, so that the others see where
## somebody shines a light: the pose says where a hand is, not how it is turned.
func send_pose(head: Vector3, hq: Quaternion, lh: Vector3, rh: Vector3, fps: int, hold := 0, aim := Vector3.ZERO) -> void:
	if Config.is_spectator():
		return
	var talk := my_talk()
	if core:   # the SDK sends it; this headset just needs to know where it is itself
		Core.pose_flags = (hold & 3) | PoseAim.pack(aim) << 2     # the console passes this number on as it is
		if players.has(my_seat):
			players[my_seat].head = head
			players[my_seat].hq = hq
			players[my_seat].talk = talk
		return
	var b := PackedByteArray()
	b.resize(26)
	_put_v(b, 0, head); _put_q(b, 6, hq); _put_v(b, 14, lh); _put_v(b, 20, rh)
	b.append(clampi(fps, 0, 255))
	b.append(clampi(roundi(talk * 255.0), 0, 255))
	b.append(hold & 3)
	b.resize(32)
	_put_24(b, 29, PoseAim.pack(aim))
	if is_server():
		if players.has(1):
			_apply_pose(1, b)
	elif connected:
		c_pose.rpc_id(1, b)

## This headset's avatar look (from the Avatar UI).
func send_look(look: Dictionary) -> void:
	my_look = CoreLook.normalise(look)
	if core:
		Core.set_avatar(my_look)
	elif is_server():
		if players.has(1):
			_set_look(1, my_look)
	elif connected:
		c_look.rpc_id(1, my_look)

func _set_look(id: int, look: Dictionary) -> void:
	look = CoreLook.normalise(look)
	if not players.has(id) or not CoreLook.is_valid(look):
		return
	players[id].look = look
	if looks.get(players[id].seat) != look:
		looks[players[id].seat] = look
		_looks_dirty = true

## This headset's first name (laptop path): to the laptop, which shares it with the class for the tags.
## Never logged: a name stays out of analytics.
func send_name(n: String) -> void:
	my_name = n.strip_edges().left(24)
	if is_server():
		if players.has(1):
			_set_name(1, my_name)
	elif connected:
		c_name.rpc_id(1, my_name)

func _set_name(id: int, n: String) -> void:
	n = n.strip_edges().left(24)
	if not players.has(id) or n == "" or names.get(players[id].seat) == n:
		return
	names[players[id].seat] = n
	_looks_dirty = true

## Something this student did that the shared rules count (a Sim system's on_event gets it, on every
## machine). Under Core Launcher it goes through the group log; on the laptop path to the laptop.
func send_event(kind: String, data: Dictionary) -> void:
	if Config.is_spectator():   # a second screen only watches: nothing it does counts
		return
	if core:
		if kind in PRIVATE_EVENTS:
			Analytics.log_event(kind, data.merged({"seat": my_seat}))
		else:
			Core.group_post({"k": kind, "d": data})
	elif is_server():
		_log_client_event(1, kind, data)
	elif connected:
		c_event.rpc_id(1, kind, data)
	else:
		# The link is down (system menu, headset off, Wi-Fi blip): keep the event and send it, in order, the
		# moment the seat is back, so nothing the student did is lost. Oldest dropped at the cap.
		if _unsent.size() >= UNSENT_MAX:
			_unsent.pop_front()
		_unsent.append({"k": kind, "d": data, "t": Time.get_ticks_msec()})

## The one thing a spectator screen may ever send: a press on its teacher's menu. The rules hear it as seat 0 and only while the
## facilitator has made that screen a teacher (Sim.screen_teacher). Returns whether it could be sent.
func screen_asks(data: Dictionary) -> bool:
	if not can_screen_ask():
		return false
	if core:
		return bool(Core.call("watch_post", data))
	c_event.rpc_id(1, "teacher", data)
	return true

## Whether a press can reach the class at all: Core Launcher has to be new enough to pass it on.
func can_screen_ask() -> bool:
	if not Config.is_spectator() or not connected:
		return false
	return not core or (Core.has_method("watch_post") and bool(Core.get("watch_posts")))

const UNSENT_MAX := 200
var _unsent: Array = []

func _flush_unsent() -> void:
	if _unsent.is_empty() or is_server() or multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	var now := Time.get_ticks_msec()
	for e in _unsent:
		var d: Dictionary = (e.d as Dictionary).duplicate()
		d["late_ms"] = now - int(e.t)
		c_event.rpc_id(1, String(e.k), d)
	print("[net] sent %d events held while the link was down" % _unsent.size())
	_unsent.clear()

# ---------------------------------------------------------------- RPCs
@rpc("any_peer", "call_remote", "reliable")
func c_hello(device: String) -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	_register(id, device)
	s_welcome.rpc_id(id, players[id].seat)
	s_looks.rpc_id(id, looks)
	s_names.rpc_id(id, names)
	state_requested.emit(id)

## A second screen joining to watch (docs/spectator.md): it gets everyone's looks, names and the state now, then the
## same snapshots and state messages every headset gets. It takes no seat, so the rules and the facilitator panel
## never count it.
@rpc("any_peer", "call_remote", "reliable")
func c_watch() -> void:
	if not is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	print("[net] a spectator screen is watching (peer %d)" % id)
	s_looks.rpc_id(id, looks)
	s_names.rpc_id(id, names)
	state_requested.emit(id)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func c_pose(b: PackedByteArray) -> void:
	if is_server():
		_apply_pose(multiplayer.get_remote_sender_id(), b)

@rpc("any_peer", "call_remote", "reliable")
func c_event(kind: String, data: Dictionary) -> void:
	if is_server():
		var id := multiplayer.get_remote_sender_id()
		if not players.has(id):     # a spectator screen has no seat: only its teacher's menu is heard, as seat 0
			if kind != "teacher":
				return
			data["seat"] = 0
		_log_client_event(id, kind, data)

@rpc("any_peer", "call_remote", "reliable")
func c_look(look: Dictionary) -> void:
	if is_server():
		_set_look(multiplayer.get_remote_sender_id(), look)

@rpc("any_peer", "call_remote", "reliable")
func c_name(n: String) -> void:
	if is_server():
		_set_name(multiplayer.get_remote_sender_id(), n)

@rpc("authority", "call_remote", "reliable")
func s_names(all: Dictionary) -> void:
	names = all

@rpc("authority", "call_remote", "reliable")
func s_looks(all: Dictionary) -> void:
	looks = all
	looks_changed.emit()

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func s_snap(b: PackedByteArray) -> void:
	_last_heard = Time.get_ticks_msec()
	if not hold_feed:
		snapshot_received.emit(unpack_snapshot(b))

@rpc("authority", "call_remote", "reliable")
func s_state(state: Dictionary) -> void:
	_last_heard = Time.get_ticks_msec()
	if not hold_feed:
		state_received.emit(state)

@rpc("authority", "call_remote", "reliable")
func s_welcome(seat: int) -> void:
	my_seat = seat
	print("[net] welcomed as seat %d" % seat)
	if not my_look.is_empty():
		c_look.rpc_id(1, my_look)
	if my_name != "":
		c_name.rpc_id(1, my_name)
	welcomed.emit(seat)

## Server: tell one seat's headset its floor looks turned (AlignWatch), so it tells the student to ask the teacher.
func ask_align_check(seat: int) -> void:
	if not is_server() or core:
		return
	for id in players:
		if int(players[id].seat) == seat and not players[id].bot:
			if id == 1:
				align_check.emit()
			else:
				s_align_check.rpc_id(id)

@rpc("authority", "call_remote", "reliable")
func s_align_check() -> void:
	align_check.emit()

## Server: the teacher pressed Buzz on this seat. Under Core Launcher the console's Buzz does it (Core.nudged).
func nudge(seat: int) -> void:
	if not is_server() or core:
		return
	for id in players:
		if int(players[id].seat) == seat and not players[id].bot:
			if id == 1:
				nudged.emit()
			else:
				s_nudge.rpc_id(id)

@rpc("authority", "call_remote", "reliable")
func s_nudge() -> void:
	nudged.emit()

## The Sim's side: send state to one peer (id > 0) or everyone (id = 0), and to itself.
func broadcast_state(state: Dictionary, id := 0) -> void:
	if not is_server():
		return
	if core:
		if not replaying and not catching_up:
			state_received.emit(state)
		return
	if id > 0:
		if id != 1:
			s_state.rpc_id(id, state)
	else:
		if multiplayer.get_peers().size() > 0:
			s_state.rpc(state)
		state_received.emit(state)

func _apply_pose(id: int, b: PackedByteArray) -> void:
	if not players.has(id) or b.size() < 27:
		return
	var p: Dictionary = players[id]
	p.head = _get_v(b, 0); p.hq = _get_q(b, 6); p.lh = _get_v(b, 14); p.rh = _get_v(b, 20)
	p.fps = b[26]
	p.talk = b[27] / 255.0 if b.size() > 27 else 0.0
	p.hold = b[28] & 3 if b.size() > 28 else 0
	p.aim = PoseAim.unpack(_get_24(b, 29)) if b.size() > 31 else Vector3.ZERO
	p.last = Time.get_ticks_msec()

func _log_client_event(id: int, kind: String, data: Dictionary) -> void:
	if players.has(id):
		data["seat"] = players[id].seat
	if kind == "perf_level" and players.has(id):
		players[id]["quality"] = data.duplicate()   # shown per headset in the facilitator panel
	Analytics.log_event(kind, data)
	client_event.emit(id, kind, data)

# ---------------------------------------------------------------- packing
## Snapshot: per player 34 bytes: seat u16, color u8, flags u8 (1 bot, 2 left hand holds, 4 right hand holds),
## head 3xs16 (cm), head quat 4xs16, lh, rh, talk u8 (mic loudness, 0..255),
## aim u24 (PoseAim).
const SNAP := 34
func pack_snapshot() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2 + players.size() * SNAP)
	b.encode_u16(0, players.size())
	var o := 2
	var seen := {}
	for id in players:
		var p: Dictionary = players[id]
		if seen.has(p.seat):
			push_warning("[net] GHOST: seat %d held twice (peers %d and %d)" % [p.seat, seen[p.seat], id])
		seen[p.seat] = id
		b.encode_u16(o, p.seat)
		b[o + 2] = posmod(p.color, 256)
		b[o + 3] = (1 if p.bot else 0) | ((int(p.get("hold", 0)) & 3) << 1)
		_put_v(b, o + 4, p.head); _put_q(b, o + 10, p.hq); _put_v(b, o + 18, p.lh); _put_v(b, o + 24, p.rh)
		b[o + 30] = clampi(roundi(float(p.get("talk", 0.0)) * 255.0), 0, 255)
		_put_24(b, o + 31, PoseAim.pack(p.get("aim", Vector3.ZERO)))
		o += SNAP
	return b

static func unpack_snapshot(b: PackedByteArray) -> Array:
	var out := []
	if b.size() < 2:
		return out
	var n := b.decode_u16(0)
	var o := 2
	for i in n:
		if o + SNAP > b.size():
			break
		out.append({"seat": b.decode_u16(o), "color": b[o + 2], "bot": b[o + 3] & 1 == 1, "hold": (b[o + 3] >> 1) & 3,
			"head": _get_v(b, o + 4), "hq": _get_q(b, o + 10), "lh": _get_v(b, o + 18), "rh": _get_v(b, o + 24),
			"talk": b[o + 30] / 255.0, "aim": PoseAim.unpack(_get_24(b, o + 31))})
		o += SNAP
	return out

static func _put_24(b: PackedByteArray, o: int, n: int) -> void:
	b.encode_u16(o, n & 0xFFFF)
	b[o + 2] = n >> 16 & 0xFF

static func _get_24(b: PackedByteArray, o: int) -> int:
	return b.decode_u16(o) | b[o + 2] << 16

static func _put_v(b: PackedByteArray, o: int, v: Vector3) -> void:
	b.encode_s16(o, clampi(roundi(v.x * 100.0), -32767, 32767))
	b.encode_s16(o + 2, clampi(roundi(v.y * 100.0), -32767, 32767))
	b.encode_s16(o + 4, clampi(roundi(v.z * 100.0), -32767, 32767))

static func _get_v(b: PackedByteArray, o: int) -> Vector3:
	return Vector3(b.decode_s16(o), b.decode_s16(o + 2), b.decode_s16(o + 4)) * 0.01

static func _put_q(b: PackedByteArray, o: int, q: Quaternion) -> void:
	q = q.normalized()
	b.encode_s16(o, roundi(q.x * 32767.0)); b.encode_s16(o + 2, roundi(q.y * 32767.0))
	b.encode_s16(o + 4, roundi(q.z * 32767.0)); b.encode_s16(o + 6, roundi(q.w * 32767.0))

static func _get_q(b: PackedByteArray, o: int) -> Quaternion:
	return Quaternion(b.decode_s16(o) / 32767.0, b.decode_s16(o + 2) / 32767.0,
		b.decode_s16(o + 4) / 32767.0, b.decode_s16(o + 6) / 32767.0).normalized()
