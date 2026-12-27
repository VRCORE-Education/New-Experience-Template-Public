extends Node
## Settings and role (autoload "Config"). Reads res://config/game.cfg, then user://game.cfg, then
## command-line flags after "--":
##   --role=server|player|local|spectator   --server=IP   --port=N   --space=gym|room   --room=auto|garage|living|small
##   --room-at=X,Z
##   --scene=ID   --bots=N   --quit-after=SECONDS   --device=SUFFIX   --shot=PATH [--pos=x,y,z,tx,ty,tz]
##
## Roles: "player" is a headset (the default on Android), "server" the facilitator laptop (the default
## on a computer), "local" both in one window. Under Core Launcher every headset is "local": it plays and
## runs the shared rules (Net.start_core sets it). "spectator" is a second screen (docs/spectator.md): it watches the
## class without a seat, posts nothing the rules count, and draws its own cameras (SpectatorView).

## The gym every class plays in, metres. x is the short side, z the long one; -z is "north", the front.
const GYM_W := 12.0
const GYM_L := 18.0
const PALETTE := [
	Color("e6194b"), Color("3cb44b"), Color("ffe119"), Color("4363d8"), Color("f58231"), Color("911eb4"),
	Color("46f0f0"), Color("f032e6"), Color("bcf60c"), Color("fabebe"), Color("008080"), Color("e6beff"),
	Color("9a6324"), Color("fffac8"), Color("800000"), Color("aaffc3"), Color("808000"), Color("ffd8b1"),
	Color("000075"), Color("ff7f7f"), Color("7fbf7f"), Color("7f7fff"), Color("ffbf00"), Color("00bfbf"),
	Color("bf00bf"), Color("5f9ea0"), Color("d2691e"), Color("6b8e23"), Color("dc143c"), Color("00ced1"),
	Color("ff1493"), Color("1e90ff"), Color("adff2f"), Color("ff6347"), Color("9370db"), Color("f0e68c"),
	Color("2e8b57"), Color("ff8c69"), Color("4682b4"), Color("daa520"),
]
## The most students in one class: 40 headsets in the 12 x 18 m gym (about 5.4 square metres each).
const MAX_PLAYERS := 40
## Home test rooms, metres a side. "garage" is one room per headset; the others are one room the
## headsets share.
const ROOM_PRESETS := {"garage": 3.66, "living": 4.57, "small": 3.05}

var role := "auto"
var server_ip := ""
var port := 7400
var discovery_port := 7401
var start_scene := "lobby"
var space := "gym"
var gym_yaw := 0.0
var gym_offset := Vector2.ZERO
var room_size := 3.05
var room_preset := "auto"
var room_at := Vector2.ZERO   # space "room": where the home room's centre stands on the gym (room_centre)
var shared_room := true      # every headset stands in the same physical room
var room_auto := true        # "auto": the headset's own boundary picks the room's layout (RoomCheck)
var align_boundary := true
var align_board := true      # the big "Line up with your class" board in the world ([align] board)
var wrist_seat := true       # the wrist's seat and lined-up lines ([wrist] seat)
var refresh_rate := 90.0
var pose_log := false
var only_watch := false      # a released Windows or Mac program is only a spectator screen ([laptop] only_watch)
var speed_test := false      # measure what each part of the world costs ([performance] speed_test, SpeedTest)
var bots := 0
var quit_after := 0.0   # testing: quit after N seconds (0 = never)
var device_suffix := ""  # testing: lets several test players run on one computer
var shot := ""           # testing: save a screenshot to this path, then quit
var shot_pos := ""       # testing: put the camera here, looking there: x,y,z,tx,ty,tz

func _init() -> void:
	_load("res://config/game.cfg")
	_load("user://game.cfg")
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		var v: String = kv[1] if kv.size() > 1 else ""
		match kv[0]:
			"role": role = v
			"server": server_ip = v
			"port": port = int(v); discovery_port = port + 1
			"space": space = v
			"room": set_room(v)
			"room-at":
				var xz := v.split(",")
				if xz.size() == 2:
					room_at = Vector2(float(xz[0]), float(xz[1]))
			"scene": start_scene = v
			"bots": bots = int(v)
			"quit-after": quit_after = float(v)
			"device": device_suffix = v
			"shot": shot = v
			"pos": shot_pos = v
	if role == "auto":
		role = "player" if OS.has_feature("android") else "server"
	role = role_for(role, only_watch, OS.has_feature("template_release"), OS.has_feature("android"))

## With [laptop] only_watch the game's own released Windows and Mac programs only ever watch, whatever they are told, so a
## game that needs headsets can't be played or run with just a laptop. Godot itself and debug builds stay as they are, for tests.
static func role_for(asked: String, watch_only: bool, released: bool, android: bool) -> String:
	return "spectator" if watch_only and released and not android else asked

func _ready() -> void:
	if quit_after > 0.0:
		get_tree().create_timer(quit_after).timeout.connect(func(): get_tree().quit())

func _load(path: String) -> void:
	var c := ConfigFile.new()
	if c.load(path) != OK:
		return
	server_ip = c.get_value("network", "server_ip", server_ip)
	port = c.get_value("network", "port", port)
	discovery_port = c.get_value("network", "discovery_port", discovery_port)
	start_scene = c.get_value("scene", "start", start_scene)
	space = c.get_value("scene", "space", space)
	gym_yaw = c.get_value("gym", "yaw_degrees", gym_yaw)
	gym_offset = Vector2(c.get_value("gym", "offset_x", gym_offset.x), c.get_value("gym", "offset_z", gym_offset.y))
	set_room(c.get_value("room", "preset", room_preset))
	room_at = Vector2(c.get_value("room", "at_x", room_at.x), c.get_value("room", "at_z", room_at.y))
	align_boundary = c.get_value("align", "boundary", align_boundary)
	align_board = c.get_value("align", "board", align_board)
	wrist_seat = c.get_value("wrist", "seat", wrist_seat)
	refresh_rate = c.get_value("performance", "refresh_rate", refresh_rate)
	speed_test = c.get_value("performance", "speed_test", speed_test)
	only_watch = c.get_value("laptop", "only_watch", only_watch)
	pose_log = c.get_value("debug", "pose_log", pose_log)

## A home room preset: auto, garage, living or small.
func set_room(preset: String) -> void:
	room_preset = preset
	room_auto = preset == "auto"
	if room_auto:
		room_size = ROOM_PRESETS["small"]   # until the headset reports its boundary (Player)
		shared_room = true
	elif ROOM_PRESETS.has(preset):
		room_size = ROOM_PRESETS[preset]
		shared_room = preset != "garage"

func color_for(i: int) -> Color:
	return PALETTE[posmod(i, PALETTE.size())]

func is_server() -> bool:
	return role == "server" or role == "local"

func is_player() -> bool:
	return role == "player" or role == "local"

## A second screen that watches the class (docs/spectator.md): no seat, no Player, no Sim of its own.
func is_spectator() -> bool:
	return role == "spectator"

## Space "room": where the home test room's centre stands on the gym (metres, gym frame). Fixed for the whole test:
## there is no hop, pad or teleport to move it, because these games are walked, never jumped across. To test another part of the gym, set [room] at_x / at_z (or --room-at=x,z) and restart.
func room_centre() -> Vector2:
	var half := Vector2(maxf(0.0, (GYM_W - room_size) * 0.5), maxf(0.0, (GYM_L - room_size) * 0.5))
	return Vector2(clampf(room_at.x, -half.x, half.x), clampf(room_at.y, -half.y, half.y))
