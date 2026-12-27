# The spectator screen and highlights reel

A second screen for the gym: a TV or projector that shows the class from cameras of its own, so a waiting class,
a teacher or a parent can follow what is happening without a headset. At the end it can make a highlights reel
(an MP4) of the session. Every game made from this template has it. A game with rooms can have one with a camera in each instead ([room-screen.md](room-screen.md)). It shows first names and an auto director picks the camera.

## Running it

On a computer that can reach the facilitator laptop (the laptop path, or the same machine):

```bash
godot --path . -- --role=spectator                       # finds the laptop by its shout, like a headset
godot --path . -- --role=spectator --server=127.0.0.1    # or names it (the same machine here)
```

On the facilitator laptop, `tools/spectator-window.bat` does the same with a double-click (make a desktop shortcut to
it). It opens as a normal window; **F11** (or Alt+Enter) makes it full screen and back. `--fullscreen` starts it full
screen, `--screen=2` opens it on a second screen such as a TV or projector:
`tools\spectator-window.bat --fullscreen --screen=2`.

It takes no seat, posts nothing, and no headset is affected.

**On Windows and a Mac:** `bash tools/build-laptop.sh` builds both programs and prints the options for uploading
them. They go up with the headset build and the same version number. Send them with `-server-spectator`, never
`-server-window`: a program Core Launcher takes for a game server can hold each launch up for 45 seconds. A game whose owner says it must
never be played with just a laptop sets `[laptop] only_watch=true` in `config/game.cfg`, and those two programs then only ever
watch, however they are opened. It is off in the template, because its laptop program can also run a class.

**Under Core Launcher** (Core Launcher with the watcher link, Core SDK 0.8.0): the game's Windows build goes in the
games list as its spectator window (a server entry with `"spectator": true`, Core Launcher's docs/protocol.md,
"Spectator windows"). The Play tab then shows a **Spectator window** pill with the game's other controls. On, and
launching the group opens the window on the laptop, full screen on a second screen if one is plugged in; Off closes it.
Core Launcher remembers the choice for that game. The window connects with `--core-watch`, runs the class's rules from
the group log as a headset does (`Net.start_core` keeps its role, `Main` gives it a Sim), and posts nothing.

## Players mode (how it starts)

The window starts in Players mode: through each connected student's eyes in turn, 8 seconds each,
in seat order, with a short dissolve between students, then round again. A student who joins is added, one who leaves
is skipped, and a teacher's headset is never shown. The student's first name is in the corner, with where they are
when the game says (`SpectatorView.place_for`) and what they hold. Before anyone joins it shows the gym from above.

Keys: **Space** stays on this student (again to carry on), **Right** and **Left** (or Tab and Shift+Tab) the next and
last student, **P** the auto director's mixed shots below and back, **F11** full screen. `--cycle=SECONDS` changes the
time on each student; `--director` starts on the auto director instead.

The view is redrawn on the PC from where the student's head is, a fifth of a second behind and steadied: no video
comes from the headsets, so it costs them and the Wi-Fi nothing, and things only that headset shows (the wrist, its
subtitles) are not in it.

## What it shows

- **The cameras.** Overhead (the whole gym, the front wall on the left, drifting slowly), a student's eyes (a fifth
  of a second behind, turn and tilt eased, the horizon level), over a student's shoulder, a sideline corner that pans
  with the class, and a slow sweep round the gym. Changes of shot glide, dissolve, or drop from above into a student.
- **The auto director** picks the shots, so nobody has to run the screen: each held 4 to 12 seconds, back to the
  overhead shot about every 30 seconds, every student gets a turn, and a student who just did something the game
  calls a moment is shown first.
- **On top:** the game's name, the scene, its clock and how many students are in; the game's own line under it (the
  starter example: "The class has brought 12 blocks to the basket"); a feed of the moments, with first names; the
  followed student's name and what they hold; a mini-map of the gym.

In the auto director's mode (P, or `--director`): keys, for a person who wants to point at something (the director takes over again 20 s after the last key):
1 overhead, 2 eyes, 3 over the shoulder, 4 a sideline corner (again for the next), 5 the sweep, 0 free camera (W A S D,
Q and E down and up, right mouse button to look, Shift faster), Tab and Shift+Tab the next and last student, A the
director on or off, H clean (the top bar only), Shift+H no HUD, F1 the Core SDK's frame-rate panel, M make the reel.

## The highlights reel

M (or `--reel-after=SECONDS`) plays the session back from the screen's memory, films the best moments from the best
cameras with an opening and a closing card, and makes an MP4 with the free ffmpeg tool. A calm class with few
moments still gets a reel: the screen remembers every student's turn on screen, so every child is in it. The MP4 is
saved in the game's user folder, `reels/` (on Windows `%APPDATA%\Godot\app_userdata\<game title>\reels`), named by
the date and time, never by a name. ffmpeg is looked for as `--ffmpeg=PATH`, then
`C:\GameDev\tools\ffmpeg\bin\ffmpeg.exe`, then on the PATH; without it the pictures are kept and the screen says where.

## What a game gives it (Game.install_spectator)

```gdscript
static func install_spectator(main: Node3D, view: SpectatorView) -> void:
	Net.state_received.connect(show_state)                       # the game's scenery follows the class, as on a headset
	SpectatorView.status_for = func(st) -> String: ...            # one line under the top bar
	SpectatorView.events_for = func(before, now) -> Array: ...    # the game's moments between two states:
	#   [{"kind": "brought", "a": seat, "text": "%s brought a block to the basket!", "score": 6.0}]
	SpectatorView.summary_for = func(st) -> String: ...           # the reel's closing line (optional)
	SpectatorView.music = "res://assets/music/....mp3"            # the reel's music (optional)
	SpectatorView.place_for = func(seat) -> String: ...           # where that student is, for their name card (optional)
```

`%s` in a moment's words is the student's first name, put in on the screen only. A moment's score (5 to 8) says how
much the director and the reel want it; the foundation's own events are the scene changing and a shared thing picked
up. The scenery is `install_world`'s; classmates are drawn by `Classmates`, and things they hold follow their hands.

## Files

`scripts/foundation/spectator/`: `spectator_view.gd` (the cameras and the director's offers), `spectator_director.gd`
(the rules for picking shots), `spectator_track.gd` (everyone's last two seconds, steadied), `spectator_events.gd`
(moments from the class's state), `spectator_hud.gd` and `spectator_map.gd` (what's drawn on top),
`spectator_record.gd` (the session in memory, about 45 MB an hour for 40), `spectator_reel.gd` (which moments go in
the reel) and `spectator_reel_maker.gd` (filming and the MP4). `tests/test_spectator.gd` checks the pure parts.
