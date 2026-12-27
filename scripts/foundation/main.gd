extends Node3D
## Starts the right pieces for this machine's role (Config):
##   under Core Launcher: every headset plays and runs the shared rules (Sim) over the console's group log
##   player (a headset on the laptop path): XR, the Player, the Avatar UI
##   server (a computer on the laptop path): the Sim, the network, the facilitator panel, a camera on the gym
##   local: both in one window (quick tests: the Core SDK's desktop test mode drives the player)
##   spectator: a second screen that watches the laptop's class (SpectatorView, docs/spectator.md)
## Then hands the world, the Sim and the Player to the game (scripts/game/game.gd).

var world: GymWorld
var sim: Sim
var player: Player
var avatar_panel: AvatarPanel
var facilitator: Facilitator
var grab: GrabHands
var voice: Voice
var subtitles: Subtitles
var music: Music
var guides: Guides

func _ready() -> void:
	PlayArea.set_current(PlayArea.first())   # before the world is built on it
	if Core.online:
		Net.start_core()
	var xr: OpenXRInterface = null
	if Config.is_player() and (Config.role == "player" or Core.online):
		xr = XRRig.start_xr(get_viewport())
	var headless := DisplayServer.get_name() == "headless"
	world = GymWorld.new()
	world.name = "World"
	add_child(world)
	world.build()
	if not headless and Game.GUIDES:
		guides = Guides.install(self)   # the guide trio, outside the play area (a game moves them; Game.GUIDES)
	Game.install_world(self, world)   # the game's scenery, on every machine that shows the gym
	# a spectator window under Core Launcher runs the rules from the log as a headset does (docs/spectator.md)
	if Config.is_server() or (Config.is_spectator() and Net.core):
		sim = Sim.new()
		sim.name = "Sim"
		add_child(sim)
		sim.install_systems()   # the foundation's, the game's (Game.install_sim) and the report: the same everywhere
		Net.host()
		var bots: Bots = null
		if not Net.core:
			bots = Bots.new()
			bots.name = "Bots"
			bots.sim = sim
			add_child(bots)
			bots.set_count(Config.bots)
		if not headless and not Net.core:   # under Core Launcher the Play tab is the facilitator
			facilitator = Facilitator.new().setup(sim, bots)
			facilitator.name = "Facilitator"
			add_child(facilitator)
			if Config.role == "server":
				var cam := Camera3D.new()
				cam.name = "LaptopCamera"
				cam.far = 400.0
				add_child(cam)
				cam.make_current()
				facilitator.cam = cam
				facilitator.view(1)
				# the laptop has no Player, so it draws the class itself
				var everyone := Classmates.new()
				everyone.name = "Class"
				add_child(everyone)
				Net.snapshot_received.connect(func(players: Array): everyone.update(players, Vector3.ZERO))
			# the Core SDK's predicted-fps panel sits where the facilitator panel is: off until F1
			if Core.perf:
				_hide_perf_panel()
			else:
				Core.tools_ready.connect(_hide_perf_panel, CONNECT_ONE_SHOT)
	if Config.is_spectator():
		# a second screen (docs/spectator.md): watches the class without a seat, through its own cameras: the laptop's
		# on the laptop path, or under Core Launcher the console's log and presence (Net.start_core, Core.watching)
		if not Net.core:
			Net.join()
		GameAudio.install()
		var everyone := Classmates.new()
		everyone.name = "Class"
		add_child(everyone)
		grab = GrabHands.new()   # no hands of its own: only so things classmates hold follow their hands
		grab.name = "GrabHands"
		add_child(grab)
		var view := Game.make_spectator()
		view.name = "SpectatorView"
		view.everyone = everyone
		add_child(view)
		# in a student's eyes, their own body is left out, as their headset leaves it out
		Net.snapshot_received.connect(func(players: Array):
			var own: int = view.own_seat()
			everyone.update(players.filter(func(p): return int(p.seat) != own), Vector3.ZERO))
		Game.install_spectator(self, view)
	if Config.is_player():
		player = Player.new()
		player.name = "Player"
		player.setup(world, xr)
		add_child(player)
		avatar_panel = Game.make_avatar_panel()
		avatar_panel.name = "AvatarPanel"
		add_child(avatar_panel)
		GameAudio.install()         # the Play tab's Voice and Music & sound effects volumes
		voice = Voice.new()         # spoken lines on the Voice bus (Voice.say, Guides.say)...
		voice.name = "Voice"
		Voice.inst = voice
		add_child(voice)
		subtitles = Subtitles.new()   # ...with their subtitles, low in front of the student
		subtitles.name = "Subtitles"
		subtitles.head = player.rig.head
		subtitles.voice = voice
		add_child(subtitles)
		music = Music.new()         # the score on the Music bus (Music.play)
		music.name = "Music"
		Music.inst = music
		add_child(music)
		player.state_changed.connect(func(st: Dictionary):   # a paused class pauses the voice and the music
			var on := bool(st.get("paused", false))
			voice.hold(on)
			music.hold(on))
		Tones.bus = GameAudio.SFX
		grab = GrabHands.new()      # picking things up with either hand (Grabbable)
		grab.name = "GrabHands"
		grab.player = player
		add_child(grab)
		AvatarLook.install_panel()   # the Avatar UI picks a kid avatar; a game may set its own rows after
		var watch := HeadsetAnalytics.new()   # checkpoints, resume, headset off and on, frame-rate trouble
		watch.name = "HeadsetAnalytics"
		watch.main = self
		watch.grab = grab
		add_child(watch)
		var marks := Waypoints.new()   # "go here" markers a game shows its student (Waypoints.go_here)
		marks.name = "Waypoints"
		Waypoints.inst = marks
		add_child(marks)
		add_child(Game.make_teacher_menu().setup(player))
		player.add_child(TaskView.new().setup(player))   # the student's own task list on the wrist (TaskList)   # only a teacher's headset opens it (X on the left controller)
		add_child(PerfMarks.new().setup(player))   # scene marks beside the headset's frame rate samples (fps-test.sh)
		Game.install_player(player, self)
		if SpeedTest.wanted():
			SpeedTest.start(player, self)   # what the scene costs, part by part (docs/frame-rate.md): test builds only
	if not headless and not OS.get_cmdline_user_args().has("--no-warmup"):
		# the graphics warm-up (scripts/foundation/shader_warmup.gd): every shader compiled now, behind the start-up
		# fade, not the first time a student sees it; again a few frames after each change of scene
		var warmup := ShaderWarmup.new()
		warmup.name = "ShaderWarmup"
		add_child(warmup)
		var last_scene := [""]
		var on_state := func(st: Dictionary) -> void:
			var sc := str(st.get("scene", ""))
			if sc != last_scene[0]:
				last_scene[0] = sc
				ShaderWarmup.again()
		if player:
			player.state_changed.connect(on_state)
		elif Config.is_spectator():
			Net.state_received.connect(on_state)
		if sim:
			sim.scene_changed.connect(func(_id: String): ShaderWarmup.again())
	Net.state_received.connect(follow_class)
	if sim:
		sim.action_fired.connect(_on_action)
	elif Config.is_player() or Config.is_spectator():
		Net.state_received.connect(_action_from_state)
	print("[main] role=%s xr=%s headless=%s core=%s, ready %d ms after launch" % [Config.role, xr != null, headless, Net.core, Time.get_ticks_msec()])
	if Config.shot != "":
		_take_shot()

## The class's choices every machine shows the same way, from the state it is sent (the Sim sets them itself too):
## the play area (PlayArea), who is a teacher (their name tag says Teacher), narration and the language (Voice).
static func follow_class(st: Dictionary) -> void:
	PlayArea.set_current(str(st.get("play_area", PlayArea.current)))
	Classmates.teachers = (st.get("teachers", []) as Array).map(func(x): return int(x))
	Voice.narration = bool(st.get("narration", true))
	Voice.language = str(st.get("language", ""))

## A one-tap button (game.json "actions") fired on this machine: the foundation's own, then the game's.
func _on_action(id: String, _players: Array) -> void:
	if id == "save_screenshots":
		Pictures.save_now(self)
	Game.on_action(id, self)

## A headset on the laptop path hears a button press from the state's "action" (a count, so one press is one picture).
var _action_n := -1
func _action_from_state(st: Dictionary) -> void:
	var a: Dictionary = st.get("action", {})
	var n := int(a.get("n", 0))
	if _action_n < 0:
		_action_n = n   # the first state: a button pressed before this headset joined is not done again
		return
	if n != _action_n:
		_action_n = n
		_on_action(str(a.get("id", "")), [])

func _hide_perf_panel() -> void:
	if Core.perf:
		Core.perf.show_panel = false
		if Core.perf._panel_bg:
			Core.perf._panel_bg.visible = false

## Testing: --shot=PATH saves a picture of the window a few seconds in, then quits (with --pos=x,y,z,tx,ty,tz
## to put the camera somewhere).
func _take_shot() -> void:
	await get_tree().create_timer(4.0).timeout
	var cam := get_viewport().get_camera_3d()
	if Config.shot_pos != "" and cam:
		var v := Config.shot_pos.split(",")
		if facilitator:
			facilitator.cam = null
		cam.global_transform = Transform3D(Basis(), Vector3(float(v[0]), float(v[1]), float(v[2]))).looking_at(Vector3(float(v[3]), float(v[4]), float(v[5])), Vector3.UP)
	await get_tree().create_timer(1.0).timeout
	var img := get_viewport().get_texture().get_image()
	img.save_png(Config.shot)
	print("[main] screenshot saved ", Config.shot)
	get_tree().quit()

## Static callables that point into a node are cleared when the game closes: left set, the engine frees the
## lambda's script before the static holding it, and quitting crashes.
func _exit_tree() -> void:
	HandModel.grip_for = Callable()
	HandModel.turn_for = Callable()
	WallLines.clear()   # and Subtitles.room
	LookPieces.clear()
	HandModel.glove_for = Callable()
	HandModel.texture_for = Callable()
	Classmates.ghost_for = Callable()
	Classmates.body_for = Callable()
	Classmates.make_body = Callable()
	Classmates.own_ghosts = false
	Classmates.ghost_tint = Color(0, 0, 0, 0)
	Classmates.ghost_sparkle = 0.0
	AvatarPanel.preview_for = Callable()
	AvatarPanel.value_for = Callable()
	AvatarPanel.step_for = Callable()
	AvatarPanel.count_for = Callable()
	AvatarPanel.space_key = true
	AvatarPanel.start_empty = false
	AvatarPanel.name_caption = "ENTER YOUR NAME"
	StudentAnalytics.activity_of = Callable()
	StudentAnalytics.place_check = Callable()
	PlayArea.clear()
	Classmates.teachers = []
	Voice.narration = true
	Voice.language = ""
	Pictures.clear()
	TaskList.clear_hooks()
	ClassReport.clear_hooks()
	SpectatorView.clear_hooks()
	Game.shutdown()
