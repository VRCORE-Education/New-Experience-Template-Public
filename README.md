# New Experience Template

A free starting point for a VR lesson a whole class walks through together. It is a working, empty VR experience: up to
40 students in one gym (12 x 18 m), or a smaller group on 9 x 9 m or 6 x 6 m, each walking the same virtual world with
their own body. It is made in Godot 4.7.2 and runs on Pico 4 Ultra Enterprise and HTC Vive Focus 3 / Focus Vision
headsets under VRCORE's Core Launcher, or on a laptop for testing. Everything a game needs underneath is already here
and tested. The game itself is not: that is what you add.

**To start, answer [the first questions](docs/first-questions.md), then follow [docs/new-game.md](docs/new-game.md).**

It is under the [MIT license](LICENSE), so you may use it, change it and sell what you make with it. The people and buttons
in it are plain stand-ins on purpose. [Adding your own art](docs/adding-your-art.md) says what to buy or make and where it
goes. A few parts were made by others: [who made what](THIRD_PARTY.md).

## What is already built in

| Piece | What it does |
| --- | --- |
| Core Launcher connection | The console starts the game on every headset, the Play tab drives scenes, pause, chime and settings |
| Multiplayer | Every headset runs the same rules over the class's shared log, so 40 headsets agree and a crashed one catches up |
| Walking and hands | Physical walking only (no teleport), skinned hands that follow the controllers |
| Picking things up | Shared objects the whole class sees in the same hand, with a soft glow when in reach |
| Classmates | Kid avatars (simple stand-ins) with name tags, always visible through virtual walls |
| Safety | A glow, floor ring and buzz when a classmate is close and closing; a message when the headset's boundary is wrong |
| Lining up the gym | Core Launcher's shared map, or the headset's boundary rectangle |
| Avatar UI | Students touch a ready-made avatar and type a first name; required by every Core Launcher game |
| Many scenes at each student's own pace | Off until a game turns it on: scenes written as lists, hallways that change a student's size, things to catch, pull apart and sort, signs that say what to do next ([docs/journey.md](docs/journey.md)) |
| Light and soft shadows | Ready moods from morning to night, and shadows drawn once so they cost the headset almost nothing |
| Guide trio | The Leader, the Scientist and the Builder: three figures ready to name, place and give lines |
| Text guidelines | Every word in the headset (boards, signs, speech, subtitles, floor paint, name tags, prompts) built by `TextBoard` from the experience's own text style; each game writes its own guidelines first ([docs/text-guidelines.md](docs/text-guidelines.md)) |
| Voices and subtitles | Spoken lines in each character's voice, with a caption, at the same moment on every headset, and a tool that records the lines the owner approved with ElevenLabs |
| Music player | One track per scene, looping, fading between scenes, ducking under voices |
| Spectator screen | A TV or projector view of the class for the gym |
| Teacher report | An end-of-class page for the teacher, printed from Core Launcher or Core Portal |
| Student Analytics | The Core SDK's standard events (joins, grabs, places, checkpoints, headset on and off) sent for you |
| Ready-made building blocks | Off until a game asks: getting ready together, a time limit, several sizes of floor, things to wear, a teacher's board with pages, a laptop screen with a camera in each room ([docs/building-blocks.md](docs/building-blocks.md)) |
| Volumes and graphics | The Play tab's Voice and Music & sound effects sliders; graphics tuned to hold 90 fps |
| Frame rate | A one-command test on a real headset, scene by scene against 90 fps, and a graphics warm-up so nothing freezes the first time it is seen |
| Simulated students | Bots that walk and grab like a class, for testing without 40 headsets |
| Builds and tests | One command for all tests, one for headset installs, one for the Core Launcher build |

## The guides

| For | Page |
| --- | --- |
| The questions to answer before building anything | [docs/first-questions.md](docs/first-questions.md) |
| Starting a new game from this template | [docs/new-game.md](docs/new-game.md) |
| How the pieces fit together | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| What classes, playtests and real headsets taught | [docs/best-practices.md](docs/best-practices.md) |
| Ready-made pieces a game can ask for | [docs/building-blocks.md](docs/building-blocks.md), [the teacher's board](docs/teacher-board.md), [the laptop's room cameras](docs/room-screen.md) |
| Testing the frame rate on a headset, and the graphics warm-up | [docs/frame-rate.md](docs/frame-rate.md) |
| The rules to build by (written so Claude Code can follow them too) | [CLAUDE.md](CLAUDE.md) |
| Adding your own art, and what may be shared | [docs/adding-your-art.md](docs/adding-your-art.md) |
| Setting up a computer | [Windows](docs/install-windows.md), [Mac](docs/setup-mac.md), [cloud session](docs/setup-cloud.md) |
| Headsets (Pico, HTC) and Core Launcher builds | [docs/headsets.md](docs/headsets.md) |
| Playing and testing on a laptop | [docs/run.md](docs/run.md) |
| Voices, subtitles, music and sound | [docs/voices-music-sound.md](docs/voices-music-sound.md) |
| The spectator screen for a TV or projector | [docs/spectator.md](docs/spectator.md) |
| The teacher report and Student Analytics | [docs/teacher-report.md](docs/teacher-report.md) |
| The report on what a visit meant | [docs/student-report.md](docs/student-report.md) |
| The build number and each headset's log | [docs/headset-log.md](docs/headset-log.md) |
| Every tool, in one table | [tools/README.md](tools/README.md) |
| Writing for the three guides | [docs/guide-trio.md](docs/guide-trio.md) |
| Teachers (blank pages to fill in per game, and the PDF handout maker) | [docs/teacher/](docs/teacher/README.md) |
| Store pictures | [store/README.md](store/README.md) |

## Run it on a laptop

```
godot --headless --import                       # once per fresh copy, and after new art arrives
godot --path . -- --role=local --bots=12        # play and host in one window, with 12 simulated classmates
godot --path .                                  # the facilitator laptop: panel, map, camera on the gym
godot --path . -- --role=player --server=127.0.0.1 --device=b   # a second player against a running laptop
```

In this test mode the keyboard and mouse drive your body: WASD to walk, the mouse to look, right click to close
the right hand on something. Every key and flag is in [docs/run.md](docs/run.md).

## Tests

```
bash tools/check.sh
```

One PASS or FAIL line per test (logs in `build/check/`).

## Build for headsets

```
bash tools/install-headsets.sh pico [--wifi 192.168.1.39] [--launch]   # laptop path, no Core Launcher
bash tools/build-core.sh                                            # what Core Launcher ships: APK + content pack
bash tools/install-headsets.sh htc  [--wifi IP]                      # HTC Vive Focus 3 and Focus Vision
HEADSET=htc bash tools/build-core.sh                                # the Core Launcher build for HTC
```

On Windows: `powershell -ExecutionPolicy Bypass -File tools\install-headsets.ps1 pico`. Before a build that goes
to headsets, run `bash tools/bump-version.sh`: it moves the version forward in `game.json`, `project.godot` and
every export preset together (a test checks they match), and a console only moves a headset to a new build when
the version changes. Each headset shows its build number (for example `v0.1.4 build 5 6e75add`) on the gym floor
and keeps its own log of every run; after a test, `bash tools/pull-logs.sh` copies the logs off. See
[docs/headset-log.md](docs/headset-log.md).

## Layout

| Folder | What |
| --- | --- |
| `scripts/foundation/` | The shared base: config and launch flags, networking (`net.gd`), the shared rules (`sim.gd`, `sim_system.gd`), the rig and hands, picking up (`grabbable.gd`, `grab_hands.gd`, `grab_system.gd`), the player, classmates (kid avatars), the guide trio, voice with subtitles, music, safety, alignment, the Avatar UI, the facilitator panel, volumes, bots |
| `scripts/journey/` | The kit for many scenes at each student's own pace ([docs/journey.md](docs/journey.md)) |
| `scripts/world/` | The gym's floor at real scale (`gym_world.gd`), the light (`scene_light.gd`) and the soft shadows (`ground_shade.gd`, `ground_blobs.gd`) |
| `scripts/game/` | The game: `game.gd` (where it plugs in, and which floor it starts on), the starter example (`starter_example.gd`, `starter_baskets.gd`) and the small Journey example (`example/`) |
| `scenes/` | `boot.tscn` (opens the content pack), `main.tscn` (everything), `bot.tscn` (a headless simulated student) |
| `shaders/` | Fade, UI panel, name plate, x-ray, ghost |
| `addons/` | Core Launcher SDK 0.8.3, the Student Analytics kit 1.1.0, OpenXR vendors (Pico, Khronos), Godot XR Tools hands (CC0) |
| `assets/` | `fonts/` (Outfit, SIL Open Font License), `interface/avatar_panel/` (the Avatar UI's pictures), `avatar/` (the kid avatars' parts), `effects/` (sparkles), `voice/` and `music/` (a game's recordings, by line id and cue) |
| `config/game.cfg` | Settings copied into the APK (laptop-path network ports, first scene, gym or room) |
| `game.json` | The manifest Core Launcher reads: id, package, version, the Play tab's controls |
| `tools/` | Builds, headset installs, tests, the session sync report, helpers for bought art, cloud setup |
| `tests/` | Headless tests |
| `docs/` | Guides for builders, blank teacher pages (`docs/teacher/`) |
| `store/` | The Library tile and poster for Core Launcher and the store (placeholders until a game has its own) |

## Under Core Launcher

Core Launcher is VRCORE's console: it starts the game on every headset in a gym and gives the teacher the controls. The
SDK (0.8.3) is in `addons/core_sdk/`, ready to use. The Core Launcher developer documentation says how to upload a
build. Without Core Launcher the game still runs on a laptop and on headsets on the same Wi-Fi.
