class_name Game
extends RefCounted
## Where a game's own content plugs into the foundation. Everything under scripts/foundation/ and scripts/world/
## is the shared base for gym games (networking for up to 40 headsets, the shared rules, the headset rig
## and hands, picking things up, classmates, safety, alignment to the gym, Core Launcher, the Avatar UI, volumes);
## the game itself starts here.
##
## Four parts, because under Core Launcher every headset runs all of them and on the laptop path they're on
## different machines:
##
##   install_world(main, world)    the scenery every machine with a screen shows. Built before the Sim and the Player.
##
##   install_sim(sim)              the shared rules. Add SimSystems: sim.add_system("name", MySystem.new()).
##                                 Runs on every headset under Core Launcher, on the laptop otherwise, and in every
##                                 simulated student (scenes/bot.tscn). Must add the same systems in the same order
##                                 everywhere, and they must be deterministic (see SimSystem). The foundation's
##                                 "grab" (GrabSystem) and "analytics" (StudentAnalytics) are already there, and its
##                                 "report" (ClassReport) comes after: give those two their words here.
##
##   install_spectator(main, view) the second screen (docs/spectator.md): what the class's moments are, in words, for
##                                 its feed, director and highlights reel. The scenery is install_world's.
##
##   install_player(player, main)  what one student sees, hears and does. Read the class's state from
##                                 player.state_changed (state.systems.<name> is each system's state()), and send
##                                 what the student does with Net.send_event("kind", {...}).
##
## A new game sets the four choices below, then writes its own game where each function says "The game's own".
## StarterExample (starter_example.gd) uses every hook once: read it, copy from it, and leave its files where they are,
## because the foundation's own tests play it.

## The starter example (four tables, blocks and a basket) is the game for now. false: it is gone from the headset, the
## Play tab's scene buttons are the game's to change (game.json), and the game's own code below runs instead.
const STARTER := true

## The floor a class starts on: "large" (12 x 18 m), "medium" (9 x 9 m) or "small" (6 x 6 m), PlayArea.SIZES. The first
## choice of the Play tab's "play_area" setting (game.json) must be the same (tests/test_game_json.gd checks), and
## tools/new_game.py --floor sets both. A game made for one size only takes that setting out of game.json.
const PLAY_AREA := "large"

## Pack pieces the game loads by a path it puts together in code: loaded[path] = true, so tools/synty_used.gd finds them
## and Git keeps them (docs/adding-your-art.md).
static var loaded := {}

## The guide trio (Guides) stands in the world. Set this false for a game without them. Guides.say still shows its subtitles with the trio off.
const GUIDES := true

## A game of many scenes that each student walks through at their own pace (docs/journey.md): true uses the Journey kit,
## here with the small example in scripts/game/example/. `--journey` turns it on for one run on the laptop. It needs the
## whole gym (PLAY_AREA "large"): its hallways are 27 m long.
const JOURNEY := false

## The foundation's own tests set this (StarterExample.for_tests): they play the starter example, on the whole gym, whatever
## the game has become.
static var starter_only := false

static func journey() -> bool:
	if starter_only or not (JOURNEY or OS.get_cmdline_user_args().has("--journey")):
		return false
	if not Journey.on():
		JourneyExample.setup()   # the game's own list of places
	return true

static func starter() -> bool:
	return STARTER or starter_only

static func install_world(main: Node3D, world: GymWorld) -> void:
	if journey():
		Journey.install_world(main, world)
	elif starter():
		StarterExample.install_world(main)
	else:
		pass   # The game's own scenery

static func install_sim(sim: Sim) -> void:
	if journey():
		Journey.install_sim(sim)
	elif starter():
		StarterExample.install_sim(sim)
	else:
		pass   # The game's own shared rules

static func install_player(player: Player, main: Node3D) -> void:
	if journey():
		Journey.install_player(player, main)
	elif starter():
		StarterExample.install_player(player, main)
	else:
		pass   # The game's own view for each student

static func install_spectator(_main: Node3D, _view: SpectatorView) -> void:
	if journey():
		return
	elif starter():
		StarterExample.install_spectator()
	else:
		pass   # The game's own words for the second screen

## A one-tap button (game.json "actions") fired on this machine, for its own one-off reaction: a sound, a picture, a
## flash. The shared rules hear the same press in SimSystem.on_control("action", id, players). The foundation's own
## "save_screenshots" has already saved this headset's picture (Pictures) before this is called.
static func on_action(id: String, main: Node3D) -> void:
	if starter():
		StarterExample.on_action(id, main)

## The Avatar UI's panel. A game with its own way of choosing a character returns its own AvatarPanel here, or sets
## AvatarPanel's space_key, start_empty and name_caption.
static func make_avatar_panel() -> AvatarPanel:
	return AvatarPanel.new()

## A teacher's hand menu. A game with controls of its own for a teacher returns TeacherBoard.new() here (docs/teacher-board.md).
static func make_teacher_menu() -> TeacherMenu:
	return TeacherMenu.new()

## The second screen (role "spectator"). A game with rooms that have cameras returns RoomScreen.new() here (docs/room-screen.md).
static func make_spectator() -> SpectatorView:
	return SpectatorView.new()

## The game is closing: clear any static Callable or reference into a node here (see main.gd).
static func shutdown() -> void:
	StarterExample.clear()
	Journey.clear()
	StudentLearning.clear()
	ModelKit.clear()
	GroundShade.clear()
	SceneLight.clear()
	SpeedTest.clear()
	BotStudent.act_hook = Callable()
	Bots.pick_target = Callable()
	Bots.walkable = Callable()
	StudentAnalytics.place_check = Callable()
	StudentAnalytics.done_check = Callable()
	StudentAnalytics.level_of = Callable()
	GrabSystem.landing = {}
	ClassReport.clear_hooks()
	SpectatorView.clear_hooks()
	RoomScreen.clear()
	TeacherBoard.clear()
	FloorPlan.clear()
