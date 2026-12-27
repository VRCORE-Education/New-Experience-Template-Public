# New Experience: how the base fits together

This is the shared engine code: networking, the rig, alignment, safety, the Core SDK hookup and builds. Comments that
carry a tag such as `S5-M1` or `S4-U9` name the piece of work it was first made in. What it learned on the way here is
in [best-practices.md](best-practices.md).

## One class, one floor

Everything is placed in **the gym's frame**, shared by every headset:

- the origin is the middle of the gym's floor, and y = 0 is the floor;
- x runs across the short side (12 m), z along the long side (18 m);
- **-z is "north", the front wall**: the end a class faces when it lines up.

A headset's own tracking space starts somewhere different every time, so each one has to be lined up with that
frame (`Rig`, `Player`):

| How | When |
| --- | --- |
| Core Launcher's shared map (`Core.map_offset`) | Under Core Launcher, in the gym. The usual way. |
| The headset's boundary rectangle (`Rig.align_boundary`) | No map: its centre is the room's centre, its long side north. |

There is no way for one student to line up on their own: every
headset in a class must share one floor, or students walk into each other. Until a headset that shares the floor is
lined up, a big board in front of the student says to stay put and ask the teacher (`AlignPrompt`). On the laptop
path, `AlignWatch` notices two headsets that keep standing inside each other (one of them has its floor turned) and
tells that one; the teacher's fix is to have the student face the front wall, recentre with the headset's home
button and restart the game.

**Space "room"** is for testing at home: the play space is a home room (10 x 10 ft, 15 x 15 ft, or one 12 ft room
per headset) standing on one fixed part of the gym (`Config.room_centre`, set by `[room] at_x / at_z` in
`config/game.cfg` or `--room-at=x,z`; the middle of the gym by default). It never moves during a test: there is no
pad, hop or teleport. To try another part of the gym, change the setting and restart.

## Two ways to run a class

**Under Core Launcher (Pico, the real way).** There is no host. Every headset runs the same rules (`Sim`) over the
console's group log (up to 40 headsets): what a student does is posted (`Core.group_post`), comes back to every headset in one order,
and steps the rules in fixed 100 ms steps on the console's clock (`Net._core_pump`). So every headset reaches the
same state at the same step, nothing is lost when a laptop or a headset crashes, and a restarted headset reads the
log from the start and lands where the class is (dark until it has, then it fades in). Positions travel as the
SDK's presence (`Core.peers_updated`), ten times a second, drawn between updates.

**The laptop path (desktop tests).** The facilitator laptop runs the Sim and is an ENet server; headsets
find it by its UDP shout (`NEX1` on port 7401) and send their pose 20 times a second; the laptop sends everyone a
snapshot of everyone 20 times a second and its state when it changes. `--role=local` does both in one window.

Either way the rest of the game sees the same `Net` signals and calls:

| | |
| --- | --- |
| `Net.state_received(state)` | The class's state, from the Sim (every 2 s, and soon after any change) |
| `Net.snapshot_received(players)` | Everyone's head, hands, talk level and hold bits, 20 times a second |
| `Net.send_event(kind, data)` | Something this student did that the rules count |
| `Net.welcomed(seat)` | This headset's seat number |
| `Net.names`, `Net.looks` | Everyone's first name (for the tags) and avatar look, by seat |

## The shared rules: Sim and SimSystems

`scripts/foundation/sim.gd` keeps what every machine must agree on: the scene (from `game.json`), class time `t`
(stops while paused), paused, gym or room, the graphics lock. It answers the Play tab's
controls (`core_control`) and writes a **digest** of its whole state to each student's session file every 30 s of
class time and at every scene change, so `node tools/sync_report.js <session folder>` can prove the headsets agreed.

Gameplay adds **SimSystems** (`scripts/foundation/sim_system.gd`), each one piece of the rules: it hears events
(`on_event(seat, kind, data)`), controls and joins, steps with `step(dt)`, and returns its part of the class's state
from `state()` (calling `mark_dirty()` when that changes). The foundation adds one of its own first, `GrabSystem` ("grab", below); `Game.install_sim` adds the game's after
it. A headset's view reads `player.state_changed` -> `state.systems.<name>` and sends `Net.send_event(kind, data)`.
`tests/test_game.gd` proves two Sims with every system agree.

## Picking things up (Grabbable, GrabHands, GrabSystem)

A thing a student can pick up is a `Grabbable`: a Node3D with a unique `id`, a box `size` (its origin is the middle
of its base) and the model under it. On each headset `GrabHands` (made by `main.gd`) closes a hand on the nearest
thing within reach when the grip passes 0.6, and lets go below 0.35; the thing glows softly while a hand is close
enough, a small buzz says it's in hand, and when let go it falls straight down onto the surface under it
(`GrabHands.surface_at`, the floor unless the game says otherwise). A thing let go outside the gym goes back where
it was found.

A **shared** thing (the default) goes through the shared rules: `GrabHands` sends `grab` and `drop` events, and
`GrabSystem` keeps who holds what and where each was put down. The first grab in the log wins: a headset that
picked a thing up at the same moment as a classmate gives it up when the class's state says the other student got
it, and a hand lets go of anything the rules haven't said it holds for 2.5 seconds (a headset that dropped off for a moment). Things classmates hold follow their hands (from the snapshot). A thing marked `shared = false` is each
student's own copy, never sent over the network (a tool every student needs at once).

A game's rules hear every drop through `GrabSystem.on_drop` and can refuse a grab with `GrabSystem.can_grab`, both
on every machine in log order; `GrabSystem.send_home(id)` puts a thing back. The starter example's `StarterBaskets`
counts a block let go over the basket and sends it home.

**Throwing.** Opening a hand while it moves throws the thing: every headset flies it the same arc
(`GrabSystem.fly`) against the game's surfaces, a soft speed cap keeps throws to a few metres, and a throw that
would pass through a classmate's head falls short. The rules hear the drop when it lands. A kind of thing can
bounce, break or splat (`GrabSystem.set_landing`); `Grabbable.throwable = false` makes one only drop. See
[throwing.md](throwing.md).

**The rules must be deterministic**, because up to 40 headsets each run them and must agree:
decide only from events, controls, joins and `step(dt)`; never read the clock, a frame's length, input, or anything
only one headset has; for randomness use `sim.rng("a name")`, never `randf()`; keep state small and plain.
`tests/test_game.gd` shows the test to write for a new system: two Sims fed the same log must give the same digest.
`tests/test_reset.gd` leaves one class in every kind of mess and checks that a new start is really new: add a mess for each new system.
Teach `BotStudent._act` to do the new thing too, so a console class of simulated students exercises it.

## What a headset has (Player)

- **The body** (`XRRig`, `HandModel`): OpenXR camera and controllers on the grip pose, CC0 skinned hands whose
  fingers follow grip and trigger, a fade sphere for cuts and pause. Physical walking and turning only:
  nothing moves a student across the floor (no teleport, hop or stick).
- **Classmates** (`Classmates`): everyone else where they really stand, as the kid avatars they
  picked (`AvatarLook`, `AvatarParts`, the meshes in `assets/avatar/`, the shaders in `shaders/people/`), seen through anything virtual in the way (`people_xray`: the walls are
  virtual, the people are real), with name tags (`NameTags`) and a soft shadow on the floor. Each part variant is one
  MultiMesh, so a class costs a draw call per variant in use, not per student: 40 spread over the gym about 78
  draws (`tests/test_classmates.gd`). Past 6 m a classmate is the far avatar; on
  low and medium graphics they're drawn waist up. A game can light them as its world is lit (`set_light`), put a
  hat on them (`wear`), fade some to a ghost (`Classmates.ghost_for`), dress some in its own body in place of
  their kid avatar while keeping their name tag and shadow (`Classmates.body_for` / `make_body`) or draw them its own way (`drawn = false`).
- **Voice and subtitles** (`Voice`, `Subtitles`): `Voice.say({"id", "who", "text"}, where)` plays
  `assets/voice/<id>.ogg` on the Voice bus from where the speaker stands, one line at a time, and the subtitle shows
  low in front of the student (hung in the room, never stuck to the head, always whole and in view, and never inside a wall of `WallLines`). With no recording yet, the subtitle
  alone shows for as long as the words take, so a game can be written before its lines are recorded. A recording
  made with other words than the line has now isn't played (`assets/voice/manifest.json`). Recording: the owner
  approves lines on `docs/voice-approval.md` (`tools/voice_lines.py`), then `tools/make_voices.py` records only
  those with ElevenLabs (paid: ask the game's owner first).
- **Music** (`Music`): `Music.play("cue")` crossfades to `assets/music/<cue>.ogg` on the Music bus, which ducks
  under the voices by itself. Drive it from the class's state, so every headset plays the same cue.
- **The guide trio** (`Guides`): The Leader, The Scientist and The Builder
  (simple stand-in figures, `StandInGuide`, until a game adds models: [adding-your-art.md](adding-your-art.md)), standing just past the front wall, breathing, talking
  while their lines play. `Guides.say(who, id, text)`, `Guides.play(who, clip)` (wave, point, nod, thumbs up, clap,
  cheer...), `Guides.stand(who, pos, yaw)`; a spot on the play floor is refused (NPCs stay outside the play area).
- **Safety** (`Proximity`): a glow, a floor ring, a buzz and a soft knock when a classmate is close and closing, or
  on a path that will meet yours within 1.2 s. (`RoomCheck`): a message when the headset has no room-scale boundary,
  a too-small one, or a wrong floor height.
- **The wrist** (`WristLabel`): seat, alignment, the teacher's Buzz, and fps and graphics level on B or Y.
- **The Avatar UI** (`AvatarPanel`): Core Launcher's Show Avatar UI puts it up; a student picks a look and types a
  first name (and a last initial). Every Core Launcher game must have one; it's how the console learns names. A game
  gives it its rows, what each shows and a preview of its own avatar through hooks (`AvatarPanel.choices`,
  `value_for`, `preview_for`). The template sets them to the kid avatars' eight rows (`AvatarLook.install_panel`:
  body, top, top colour, bottoms, face, skin tone, hairstyle, hair colour), over CoreLook's own fields so a student
  keeps one look; a game may set its own in `Game.install_player`.
- **Gloves** (`HandModel.glove_for`): a game's colour for the student's own hands (a team's, say), bare hands
  in the look's skin tone otherwise. `HandModel.texture_for` puts a picture over the hands instead (camouflage,
  say).
- **Holding things a set way** (`GrabHands.hold_at`): a game can snap a thing into a set grip when it is picked up
  (a sword, a bow), and `GrabHands.keep_on_open` keeps a thing in the hand when the hand opens because the game used
  the opening itself (one star thrown from a pouch).
- **The wrist** is worn like a watch, flat on the back of the wrist. `UiStyle.wrist_frame` is the
  watch face's middle, where a game's own watch picture can sit. `[wrist] seat=false` in `config/game.cfg` leaves
  off the seat and lined-up lines, and `[align] board=false` the big line-up board, for a game whose owner says so.
- **Graphics** are the Core SDK's (`Core.graphics`): each headset holds its refresh rate (90 Hz) and raises quality
  when there's room; the Play tab's Graphics setting locks the class to one level.

## The Play tab (game.json)

`game.json` is the manifest Core Launcher reads (the Core Launcher developer documentation has every rule). This game uses the standard layout: the Lobby, Free roam and Wrap-up scenes,
Pause everyone, the Chime, the one-tap buttons Save pictures and Send the blocks home (Free roam only), and the
settings Narration, Play area, Teacher headset, Graphics, Voice and Music & sound effects ([class-controls.md](class-controls.md)). A gameplay setting is a new
entry in `settings` and a case in a system's `on_control` (kind `setting_<id>`). `tests/test_game_json.gd` checks
the console's rules for ids. The `"layout": "round"` dashboard is for round-based games only; add it if
a game here becomes one.

**Volumes.** The two volume settings are local, never shared rules: `GameAudio` (scripts/foundation/game_audio.gd)
listens to the SDK's controls for this headset, applies the current values again after a reconnect, and sets the
buses from `default_bus_layout.tres`: Voice for spoken lines, Music, Ambience and Sfx for
the rest. Play a sound on the right bus and both sliders work with no more code.

## Pieces every game gets

Beyond the foundation above, every game made from the template starts with these, each with its own game's
content taken out. All of them are in `scripts/foundation/`.

| Piece | Where | What a game does with it |
| --- | --- | --- |
| Kid avatars | `AvatarLook`, `AvatarParts`, `AvatarPreview`, `Classmates`, `assets/avatar/`, `shaders/people/` | Nothing: students pick one in the Avatar UI. A game can light them (`set_light`) or give them a hat (`wear`) |
| The guide trio | `Guides` (`leader`, `scientist`, `builder`), `StandInGuide` | `Guides.say`, `Guides.play`, `Guides.stand`; they refuse a spot on the play floor |
| Text guidelines | `TextStyle` (`config/text_style.cfg`), `TextBoard`, `tools/text_check.py` | Write its own [text-guidelines.md](text-guidelines.md) first, set its frame and accent in the style file, and make every word with a `TextBoard` maker |
| Voices and subtitles | `Voice`, `Subtitles`, `tools/voice_lines.py`, `tools/make_voices.py` | `Voice.say({"id", "who", "text"}, where)`; recordings in `assets/voice/<id>.ogg`; the cast in `assets/voice/voices.json` |
| Music | `Music` | `Music.play("cue")`; tracks in `assets/music/<cue>.ogg` |
| Spectator screen | `scripts/foundation/spectator/` | Run with `--role=spectator`; a game can name its own moments. See [spectator.md](spectator.md) |
| Teacher report | `ClassReport` (the "report" Sim system), `tools/teacher_report.py` | Give it words through its hooks in `Game.install_sim`. See [teacher-report.md](teacher-report.md) |
| Frame rate test and graphics warm-up | `tools/headset/fps-test.sh`, `PerfMarks`, `ShaderWarmup` | Run the test on a real headset; call `ShaderWarmup.again()` after building something new. See [frame-rate.md](frame-rate.md) |
| Student Analytics | `StudentAnalytics` (the "analytics" Sim system), `HeadsetAnalytics` | Nothing for the common events; call `answer` and `hint` where they matter. See [teacher-report.md](teacher-report.md) |
| What the visit meant | the Student Analytics kit in `addons/student_analytics` (`StudentData`, `StudentLearning`) reads `config/learning.json` | Write that file: the concepts, and which challenge shows which. See [student-report.md](student-report.md) |
| Build number | `BuildInfo`, `tools/stamp-build.sh` | Nothing in the starter gym (the plate is on the floor). A game with its own world places `BuildInfo.plate()`. See [headset-log.md](headset-log.md) |
| Headset log | `SessionLog` (autoload, first in the list), `tools/pull-logs.sh` | Add the game's own print tags to `SessionLog.KEEP`; `SessionLog.doing("...")` around slow work. See [headset-log.md](headset-log.md) |
| Teacher headset | `TeacherMenu`, `Sim.teachers`, `Classmates.teachers` | Nothing: the Play tab's Teacher headset setting. Ask `sim.is_teacher(seat)` where a teacher counts differently |
| Scene buttons | `game.json` `"actions"` with `"scenes"`, `Sim.actions_in`, `Sim.action_fired` | A button's rule in a system's `on_control("action", id, ...)`; its local reaction in `Game.on_action` |
| Narration, language | `Voice.narration`, `Voice.language`, `Voice.words_of` | Nothing for narration; a second language is a setting and `assets/voice/text_<id>.json` |
| Play area | `PlayArea` | Say which size it starts on (`Game.PLAY_AREA`). Keep spots a student must reach inside the smallest size, or move them with `PlayArea.listeners` |
| Save pictures | `Pictures` | Nothing: the Play tab's Save pictures button |
| "Go here" markers | `Waypoints` | `Waypoints.go_here(id, at, label)`, `done`, `remove` |
| Many scenes at each student's own pace | `scripts/journey/` (`Journey`, `ScenePlan`, `SceneKit`, `JourneyWorld`, `JourneyHall`, the "journey" Sim system) | Set `Game.JOURNEY`, list its places and write a plan for each. See [journey.md](journey.md) |
| Light and soft shadows | `SceneLight`, `GroundShade`, `GroundBlobs` (`scripts/world/`) | `SceneLight.show(gym, [[0.0, "day"]])` and `GroundShade.show(...)`; the Journey kit calls both |
| Many still pieces drawn as a few | `JoinStill` (`scripts/world/join_still.gd`) | `JoinStill.join(room, moving, changing)` at the end of `install_world`. See [frame-rate.md](frame-rate.md#many-still-pieces-join-them) |
| Speed test | `SpeedTest` | Say what to look at in `SpeedTest.views`, for one test build. See [frame-rate.md](frame-rate.md) |
| Wearing, two hands, pointing, arms that follow, looks that go back, walls | `GrabSystem.wear`, `Grabbable.two_hands` and `aims`, `AvatarReach`, `LookPieces`, `WallLines` | Off until a game asks. See [building-blocks.md](building-blocks.md) |
| Rounds, a time limit, sizes of floor, buttons with words | `ReadyUp`, `ReadyBoard`, `PlaySettings`, `FloorPlan`, `FloorSystem`, `FloorSwap`, `WordButton` | Off until a game asks. See [building-blocks.md](building-blocks.md) |
| A teacher's board with pages, and numbers to try | `TeacherBoard`, `TeacherNumbers` | `Game.make_teacher_menu`. See [teacher-board.md](teacher-board.md) |
| A laptop screen with room cameras | `RoomScreen` (`scripts/foundation/spectator/`) | `Game.make_spectator`. See [room-screen.md](room-screen.md) |
| Task lists | `TaskList` (the "tasks" Sim system), `TaskView` | `TaskList.lists` per scene, and `tick(seat, id)` from its rules |

[class-controls.md](class-controls.md) says how the teacher headset, buttons, narration, play area, pictures, markers and task lists work.
How to use the sound pieces is in [voices-music-sound.md](voices-music-sound.md), and writing for the trio is in
[guide-trio.md](guide-trio.md). The starter example (`scripts/game/starter_example.gd`) uses each hook once; `Game.STARTER := false` turns it off.

## Why it is built this way

See [best-practices.md](best-practices.md): what classes, playtests and real headsets taught.
