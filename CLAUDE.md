# New Experience Template: rules for every Claude session

This repo is a starting point for a free-roam, multiplayer VR lesson for a whole class in one gym, on Core Launcher. It
holds the shared foundation and no game. A new game starts as a copy of it ([docs/new-game.md](docs/new-game.md)). Read
[README.md](README.md), [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/best-practices.md](docs/best-practices.md) first.

These rules were gathered on real games for real classes. When a game is made from this template, its copy of this file
becomes that game's rules: keep every rule below unless the game's owner overrules it, and write the override down with
their name and the date.

The game's owner may not be a coder. Write to them in plain language, in full sentences.

## Who decides

- **The game's owner** decides what the game is. Until they have said, don't invent gameplay beyond what a task asks for.
- A decision in a chat counts once it is written here or in the game's docs, with the person's name and date.

## The fixed choices

- **Only what every game needs.** No game's own content (story, scenes, characters' lines, art for one game).
- **Godot 4.7.2**, Compatibility renderer, OpenXR on Android. **Core Launcher SDK 0.8.3** in `addons/core_sdk/`.
- **Jolt Physics** is the 3D physics engine (`[physics] 3d/physics_engine` in `project.godot`).
  It does pointer hits on buttons and each headset's own effects only. Grabbing, throwing, landing and anything
  else the class shares stay the Sim's own maths: Godot's Jolt is not built to give the same answer on every kind
  of machine, and it runs on each headset's own clock.
- **Headsets:** Pico 4 Ultra Enterprise (the main one, under Core Launcher), HTC Vive Focus 3 and HTC Vive Focus
  Vision. No Quest presets in the template.
- **No teleport of any kind.** No stick walking, no stick turning, no home-room hop or pad, no seated mode.
  Students walk and turn with their own bodies.
- **Avatars are ready-made kids**, picked, never customised (below). The ones here are simple stand-ins
  ([docs/adding-your-art.md](docs/adding-your-art.md)).
- **Student Analytics:** every game reports to Core Portal through the Core SDK's calls (activities, grabs,
  places, answers, checkpoints, headset on and off). The template makes the common ones automatic; a game adds
  its own answers and checkpoints.
- **Built in from day one:** spoken lines with subtitles, a music player, the guide trio (the Leader, the
  Scientist, the Builder), a spectator screen for a TV or projector, and the
  teacher's end-of-class report for Core Launcher and Core Portal.
- **Up to 40 students** in a 12 x 18 m gym.

## Where things go

- `scripts/foundation/` and `scripts/world/` are the shared foundation. Change them only when the foundation
  itself needs it, and say why in the commit. To fit one piece of gameplay, add a hook instead, as
  `HandModel.grip_for`, `GrabHands.surface_at`, `GrabSystem.on_drop` and `Game.install_player` are.
- Gameplay goes in `scripts/game/`: shared rules as `SimSystem`s added in `Game.install_sim`, each student's own
  view in `Game.install_player`, scenery in `Game.install_world`. The template's starter example
  (`StarterExample`) shows the hooks: a game sets `Game.STARTER` to false and leaves the files, because the tests play them.
- The floor a class starts on is `Game.PLAY_AREA` (`large` 12 x 18 m, `medium` 9 x 9 m, `small` 6 x 6 m), and the first choice
  of `play_area` in `game.json`. Look at the game on every size it offers.
- Things to pick up are `Grabbable`s. Shared ones (the default) are seen by the whole class through `GrabSystem`.
  `shared = false` makes it each student's own copy.
- `addons/core_sdk/` is a copy of the Core Launcher SDK. VRCORE makes its changes: take a newer copy,
  don't edit this one.
- `addons/student_analytics/` is a copy of the Student Analytics kit (its own repo, VRCORE-Education/Student-Analytics).
  Take a newer copy, don't edit this one. A game says what it teaches in `config/learning.json`
  ([docs/student-report.md](docs/student-report.md)); its shared rules call `StudentAnalytics`, never `StudentData`.
- **Every experience writes its own text guidelines first**: `docs/text-guidelines.md`, made
  from the template's copy (the VRCORE Experience Text Guidelines 1.0) before any scene is built, approved by the
  game's owner, and then followed for every word a student sees. Its values live in `config/text_style.cfg`
  (`TextStyle`), and every word in the world is made by a `TextBoard` maker (boards, signs, speech, subtitles,
  floor paint, prompts, tags, counters), never a one-off Label3D with its own colour, outline or font. Change the
  doc and the style file together; `tools/text_check.py` checks they agree and that the words keep its rules.
- Text is Outfit: Medium is the default font, Bold is `UiStyle.FONT` (titles, boards, name tags). The files in
  `assets/fonts/` are free under the SIL Open Font License: keep `OFL.txt` beside them.
- Sound goes on the buses in `default_bus_layout.tres`: `Voice` for spoken lines, `Music`, `Ambience` or `Sfx` for
  the rest, so the Play tab's two volume settings reach it. See [docs/voices-music-sound.md](docs/voices-music-sound.md).
- Every placed sound names how far it carries (`SoundReach`: `PERSONAL`, `NEARBY` 1.5 m, `AREA` 4 m, `CLASS`), so 40
  students don't hear each other's breaks and clinks. Pick the smallest reach that makes sense.
- Opening a hand while it moves throws what it holds; every headset flies it the same way ([docs/throwing.md](docs/throwing.md)).
- **Class controls** ([docs/class-controls.md](docs/class-controls.md)): a
  teacher headset (`TeacherMenu`; teachers stay out of reports, analytics, task lists and counts, so check
  `sim.is_teacher(seat)` in a game's own scoring), scene-only buttons (`game.json` `"actions"` with `"scenes"`),
  narration and a second language, the play area (`PlayArea`: keep spots a student must reach inside the 6 x 6 m
  size, or move them with it), Save pictures, "go here" markers (`Waypoints`) and each student's task list
  (`TaskList`). `tools/size_check.py` keeps the download small.
- **Many scenes, each student at their own pace** ([docs/journey.md](docs/journey.md)): the Journey kit in `scripts/journey/`, off until a game sets `Game.JOURNEY`. A
  scene is a plan of lists (`ScenePlan`); all places share one floor plan; `tools/journey_check.gd` plays every activity.
- **Building blocks** ([docs/building-blocks.md](docs/building-blocks.md)): getting ready together, a time limit, several sizes of floor, things to wear, a teacher's
  board ([docs/teacher-board.md](docs/teacher-board.md)) and a laptop screen with cameras ([docs/room-screen.md](docs/room-screen.md)).
  All are off until a game asks. Look there before building one of your own.
- **A system's `reset()` puts back all it keeps**, and `tests/test_reset.gd` gets a mess for each new system. What a facilitator or
  teacher chose says `stays = true`.
- **Every activity** has a clear next step, a hint after a wrong try and a clear finish.
- Light is `SceneLight` (one mood per place) and shadows are `GroundShade` (drawn once) and `GroundBlobs`. `[performance]
  speed_test` is for one test build at a time and is never shipped on. `JoinStill` joins still scenery into a few
  meshes: name everything that moves, hides or changes later.
- Store pictures live in `store/` (Godot ignores the folder, so they add nothing to the headset build).
- Teacher pages live in `docs/teacher/`. Rules and how-tos for builders live in `docs/`.

## Art

- Art that is bought (a Synty pack, say) or from Mixamo may go inside a game but not be handed out as files. A repository
  that holds any is kept **private**, and a pack's zip is never committed ([docs/adding-your-art.md](docs/adding-your-art.md)).
- `assets/Synty/` is gitignored, for a game that uses a Synty pack. Git keeps **only the pieces the game uses**:
  `godot --headless --path . -s tools/synty_used.gd -- --add` stages exactly those. Never `git add -f` the folder.
- Paths are lowercase (`res://assets/Synty/...`), because Android and Linux are case-sensitive.
- A game that loads pack pieces by a name it builds in code keeps those paths in `Game.loaded`, so the tool finds them.
- Shapes made by script are made in `tools/`, as `tools/make_stand_in_avatars.gd` does, not by hand in game code.

## Rules that keep a class together

- **The Sim and every SimSystem are deterministic.** Under Core Launcher up to 40 headsets each run them over the
  class's shared log and must agree. Decide only from events, controls, joins and `step(dt)`, which runs in fixed
  100 ms steps on the console's clock. Never the clock, a frame's length, `Input`, `randf()` or anything only one
  headset has; use `sim.rng("name")`. Add every system on every machine in the same order.
- A new system gets a check in `tests/test_game.gd`: two Sims, one log, one digest. Teach the simulated student
  (`BotStudent`) to do the new thing too, so a class of bots exercises it.
- Events are small (4 KB at most) and few: everything posted goes to every headset. Positions are never events.
  Numbers in an event come back from the log as floats: cast with `int()` before using one as an index.
- **A student's name never goes in an event, a log line or an analytics event.** A session file's header is the
  only place one lives. Name tags show a first name and an optional last initial.
- Spoken lines, music and sound effects are each headset's own: they play from what that headset sees and never
  change the shared rules.
- Godot 4.7 rejects `:=` on a Variant value (dictionary or untyped access): type the variable instead.
- Test scripts (`tests/*.gd`, run with `-s`) load scripts that read autoloads by path at runtime, not by class name.
- A new `class_name` needs `godot --headless --import` once before the tests see it.

## Rules for the headset

- **Comfort.** Every shader stable in world space: no view-space effects that slide when the head turns (a matcap
  by view normal, screen-space UVs). Nothing head-locked except the wrist and fades. Fades are never shorter than
  0.35 s.
- **Classmates stay visible** through anything virtual (the x-ray pass), because the people are real. Safety
  warnings (the glow, floor ring and buzz when a classmate is close and closing) stay on in every game.
- **Lining up the gym.** Every headset shares one floor, through Core Launcher's shared map or the boundary
  rectangle. No student can line up on their own (there is no button for it).
- Controller pointers use the OpenXR aim pose (`CoreAim.of`), so they point right on Pico and HTC.
- **Hold 90 fps** on Pico 4 Ultra with a full class of 40 in view, and on the HTC headsets. Judge by on-screen
  triangles and draw calls and by the real headset's frame rate per scene, never desktop numbers. Compatibility
  renderer, per-vertex lighting, no real-time shadows, render scale 1.0. Textures 1024 px for the headset (2048
  only for a hero piece), GLBs under about 4 MB. Classmates' avatars are part of the budget.
- Every Core Launcher game has an Avatar UI (`AvatarPanel`) and **no quit-to-home option** (`Core.end_session()`
  is the console's job).
- **Play space:** a gym of 12 x 18 m with up to 40 students. Home tests use one fixed home room standing on part of
  the gym (`[room] at_x / at_z` in `config/game.cfg`); it never moves during a test.

## Design rules

- **No multiple choice, point-and-click or anything better done on paper.** Students pick things up, carry them,
  walk, place and use their bodies ("carry your answer").
- **NPCs stay outside the play area**, so nobody walks into a virtual person where a real one might be. No seats.
- **Students pick, never customise.** Avatars are chosen by touching one of a set of ready-made kids (body and
  outfit), and every pair must look good. Kids: no beards, swimwear or crop tops.
- **The players are children** (elementary and middle school): no alarm red in the UI, morbid moments softened,
  things to pick up within a child's reach (about 0.5 to 1.3 m off the floor).
- **Strict accuracy** in whatever the lesson teaches (history, science, maths). Check facts before they go in.
- **Every spoken line has a subtitle.** A line played only to one student is also written where they can read it.
- **Three guides, three jobs:** the Leader frames and sums up, the Scientist explains, the Builder tries things. How to
  write for them is [docs/guide-trio.md](docs/guide-trio.md).

## Ask first (queue it, keep working on other things)

- **Installing on or launching headsets.** Bringing a game forward closes whatever VR app is open: check nobody is in a session.
- **Anything a class already uses:** store listings, uploads to the console.
- **Paid services:** ElevenLabs voices (only lines the owner approved, marked with `tools/voice_lines.py --approve`;
  `tools/make_voices.py` records nothing else, and nothing at all without `--yes`), music, 3D or image generation.
- **Changes to this file's rules**, in a game made from the template (ask that game's owner).

## Landing changes

- `bash tools/check.sh` must print ALL PASS before every push.
- Commit with one or two plain sentences on what changed and why. The commit message is the log: no LOG.md or
  TASKS.md files.
- After joining work from another thread or game, compare with the last joined version line by line: old files can take out somebody's work
  with every check still passing ([docs/best-practices.md](docs/best-practices.md)).
- Never force-push or rewrite pushed history. On a conflict in someone else's file, keep theirs and redo yours.
- Bump the version with `tools/bump-version.sh`, which changes `game.json`, `project.godot` and the export presets
  together (a test checks they match). A console only moves a headset to a new build when the version changes.
- Binaries lean: headset textures 1024 px, GLBs under about 4 MB, no zips.

Setup on a fresh cloud machine: `bash tools/cloud-setup.sh` (add `--android` to build APKs).
