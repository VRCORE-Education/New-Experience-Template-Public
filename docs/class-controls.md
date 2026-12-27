# Class controls

Eight controls every game made from this template gets. This page says what each one does and what a game does
with it. Each is checked by `tests/test_game.gd`, `tests/test_analytics.gd`, `tests/test_voice.gd` or
`tests/test_game_json.gd`.

## 1. A teacher in a headset

The Play tab's **Teacher headset** setting (`game.json`, `"picker": "headsets"`) makes the headsets picked teachers;
on the laptop path, each seat has a Teacher button. A teacher's headset:

- opens a hand menu with **X** on the left controller (`TeacherMenu`): Pause or Resume the class, a Chime, and the
  game's one-tap buttons for the scene the class is in. Press with the right trigger while pointing, or touch a
  button with the right hand. It never changes the scene: the Play tab owns that.
- shows **Teacher** on its name tag to everyone (`Classmates.teachers`), never the teacher's name;
- is left out of the class report, Student Analytics, the task lists and the count of students (`Sim.students()`,
  `Sim.is_teacher(seat)`).

Every press goes through the class's log as a `teacher` event, and the shared rules do it only if that seat is a
teacher, so every headset does it at the same moment. A game's own system can ask `sim.is_teacher(seat)` wherever a
teacher should be treated differently (not scored, not counted as a team member).

## 2. Buttons that only show in one scene

One-tap buttons go in `game.json`'s `"actions"`: `{"id", "title"}`, and `"scenes": ["play"]` for a button that
belongs to some scenes only. The laptop panel and the teacher's menu show only the current scene's buttons
(`Sim.actions_in(scene)`), and the shared rules ignore a button pressed in another scene.

The shared rules hear a press in `SimSystem.on_control("action", id, players)` (the starter's "Send the blocks home"
is in `StarterBaskets.on_control`). A headset's own one-off reaction (a sound, a flash) goes in `Game.on_action`.

Core Launcher's Play tab only knows `"during"` for activities, so it shows a scene button all the time. The game
itself ignores the button in any other scene.

## 3. Narration on or off, and a second language

The Play tab's **Narration** (`"top": true`, near the scene buttons) turns spoken lines off for everyone; subtitles
still show for as long as the words take to say (`Voice.narration`).

A second language: add a `"language"` setting to `game.json` with the game's own language first, for example

```json
{"id": "language", "title": "Language", "everyone": true,
 "choices": [{"id": "en", "title": "English"}, {"id": "fr", "title": "Français"}]}
```

then put the translated words in `assets/voice/text_fr.json` (`{"line id": "words"}`) and the recordings in
`assets/voice/fr/<id>.ogg` (`python3 tools/make_voices.py --language fr`, paid, only with the owner's go-ahead and
after the owner has checked the translations). A line with no translation yet shows and plays in the game's own
language. The template has no language setting while the game speaks only one.

## 4. Play area size

The Play tab's **Play area**: Whole gym (12 x 18 m), Half gym (9 x 9 m) or Classroom (6 x 6 m), each in the middle
of the gym (`PlayArea`). The floor ends there, the glowing edge line and the FRONT sign move to it, a throw stops at its
edge, things lying past it go home, simulated students stay in it, the guides stand just past it, and the laptop's map draws it.

A class starts on `Game.PLAY_AREA`, which is also the setting's first choice in `game.json` (a test checks they agree;
`tools/new_game.py --floor small` sets both). On a laptop, `--play-area=small` tries another. The numbers of students in the
choices (`PlayArea.STUDENTS`) are the most each size suits: 40, 12 and 8; the laptop's panel says when a class is over it.

A game fits its own spots to it: `PlayArea.size()`, `PlayArea.inside(p)`, `PlayArea.clamp_to(p)`, and
`PlayArea.listeners` to hear a change. Anything a student must reach should sit inside the Classroom size, or move
with the size: `StarterExample.LAYOUTS` has one row of spots for each size. A game with walls uses `FloorPlan`
([building-blocks.md](building-blocks.md#one-plan-several-sizes-of-floor)), which sets the play area to match.

## 5. Save pictures

The Play tab's **Save pictures** button (action `save_screenshots`) makes every headset save a picture of what its
student sees (`Pictures`): level, wider than one eye, 1920 x 1080, with name tags hidden. They go to
`user://pictures/` on the headset (the newest 60 are kept), named by time, scene and seat, never a name.
`bash tools/pull-logs.sh` copies them onto the computer with the logs. The spectator screen saves its own view too.

Under Core Launcher each headset also sends its picture to the laptop (`Core.send_photo`). For a booked
class the laptop passes them to Core Portal, and the visit's thank-you email links the teacher to one private page with the
students' results and their pictures. A picture never holds a name: name tags and the name keyboard are hidden in it, and
only the headset's player number goes with it. A new thing that shows a student's name must be hidden in `Pictures` too.
Test sessions send nothing.

## 6. "Go here" markers

`Waypoints.go_here(id, at, label)` puts a glowing ring on the floor with a marker bobbing over it, for this
student only; `Waypoints.done(id)` greys it and `Waypoints.remove(id)` takes it away. The starter shows one over the
basket while the student carries a block. Everything stands in the world; nothing follows the head.

## 7. Smaller download

- `tools/size_check.py` (in `tools/check.sh`) warns about .wav files, stereo spoken lines, audio above about 112 kbps,
  pictures over 1024 px and models over 4 MB, lists the biggest files, and fails on a zip in Git.
- `tools/make_voices.py` now encodes spoken lines at Vorbis quality 2 (about half the size), and `tools/make_sfx.py`
  sound effects at quality 3.
- `project.godot` holds new pictures to 1024 px and makes no shadow meshes for new models (the game has no real-time
  shadows).

## 8. Each student's own task list

A game lists a few tasks per scene in `Game.install_sim`:

```gdscript
TaskList.lists = {"play": [{"id": "pick_block", "text": "Pick up a block"},
	{"id": "bring_block", "text": "Bring a block to the basket"}]}
```

and ticks them from its own rules: `(sim.system("tasks") as TaskList).tick(seat, "pick_block")`. Then, with nothing
more to do:

- the student's wrist shows the list, a done task marked "Done", with a soft bell (`TaskView`);
- Student Analytics writes each task as an item shown, a `task_done` event for each tick, and the scene's score
  (tasks done out of the list) when the scene ends. Core Portal reads the score and the items shown already;
  `task_done` stays in the student's file until Core Portal learns that event;
- the teacher's report says how many tasks each student did and how many students did every task.
