# The teacher's end-of-class report and Student Analytics

What the teacher gets after a class, what Core Portal gets, how the game makes both, and how a new game gives them
its words. Every game made from this template has both with nothing to set up; the starter example shows the hooks.


**A game that says what it teaches** (`config/learning.json`) gets a different report, a PDF about what the visit meant:
[student-report.md](student-report.md). This page is the older one, which every other game still has.

## What the teacher gets

One printable page (two for a big class):

1. **The class, scene by scene.** For every scene the class played, a few plain sentences the game writes about what
   the class did, and one question for the class talk afterwards, built from what this class did. The starter
   example writes "The class brought 12 blocks to the basket." and asks "How did the class share out the tables?".
2. **Each student, one row.** Their first name (from Core Launcher, never from the game), then one line per scene:
   minutes there, what they did most and second most, and how many of their own things they held. For example:
   "Free roam (9 min): mostly carried blocks to the basket; held 2 objects of their own."
3. **A note for the teacher only**, usually empty. It appears when a student was in a scene for 4 minutes or more and
   picked nothing up ("a check-in may help: it could be the headset's fit, the controllers, or not knowing what to do").

This report counts what students did, never how well. Neither report has scores or grades.

## What Core Portal gets (Student Analytics)

Each student's file has the Core SDK's own lines, which Core Portal's analyzer reads. All automatic, and written through
the Student Analytics kit (`addons/student_analytics`, see [student-report.md](student-report.md)):

| line | when | made by |
|---|---|---|
| `activity_join`, `activity_leave` | the class enters and leaves a scene that is an activity (every scene but game.json's first, the lobby). A scene played twice is two runs, `play#0` and `play#1`. A student who comes late, or whose headset restarts, joins the run the class is in. | `StudentAnalytics` (shared rules) |
| `grab` | the student picked up a shared thing and the class's rules gave it to them (not a classmate who grabbed it first); or a thing of their own | `StudentAnalytics`, `HeadsetAnalytics` |
| `place` | the student put a shared thing down where the game counts it: right or wrong, by the game's `place_check`. With no `place_check`, or where it says -1, the line is `put_down`, with no right or wrong in it | `StudentAnalytics` |
| `answer_submit`, `hint` | the game's rules call `answer(seat, item, correct)` or `hint(seat, item)`, numbered by attempt | the game, through `StudentAnalytics` |
| `checkpoint` | every scene change and every 30 s: the scene, the class time and the game's own part for this student | `HeadsetAnalytics` |
| `hmd_off`, `hmd_on` | the headset came off (or the system menu, or sleep) and went back on | the kit |
| `quality` | `low_fps` (under 80% of the refresh rate for a second or more), with how long in ms. Core Portal leaves out any other kind it doesn't know | the kit |
| `link_trouble` | `behind` (catching up with the class) or `offline` (the console's link lost), with how long in ms | `HeadsetAnalytics`, the kit |

Objects and activities are short codes made from ids (`block_0_2` is `block`). A name never goes in a line.
What a headset sends to the class is written too, by its own name. One named like a line Core Portal reads gets `sent_` in front
(`Analytics.line_type`), because Core Portal leaves out one of its own lines without the right fields.

**Resume.** When the facilitator taps Resume, the game gets back its part of the student's last checkpoint
(`HeadsetAnalytics.resume_with`), once the headset has read the class's log up to now. Where the class has got to
is never in a checkpoint: that comes from the log, so a student who comes back lands where everyone is now.

## How the game makes them

- `scripts/foundation/student_analytics.gd` (`StudentAnalytics`, the Sim system `analytics`, added just after
  `grab`) works out every student's lines on every headset from the same log; each headset writes only its own
  student's, and nothing while it reads the log back after a crash.
- `scripts/foundation/headset_analytics.gd` (`HeadsetAnalytics`, made by `main.gd` for every player) tells the
  kit which run and scene the student is in, and writes checkpoints and the student's own things.
- `scripts/foundation/class_report.gd` (`ClassReport`, the Sim system `report`, added after the game's own systems)
  counts each student's seconds in each scene and everything they did (picking a thing up and the game's own events;
  putting things down is not counted, so nothing counts twice). It writes the report into the session files when the
  class leaves each reported scene, every two minutes of one (so a class that stops partway still has one), and when
  the class reaches the last scene in game.json (the final one, `"final": true`). The last line in a file is the one
  that prints. Under Core Launcher each headset writes the class's line and its own student's line only; on the
  laptop path the laptop writes everyone's.

`Sim.install_systems()` adds them all in one order on every machine: `grab`, `analytics`, the game's, `report`.

## Giving them the game's words (Game.install_sim)

```gdscript
# a thing put down: 1 the right place, 0 a wrong one, -1 just set down
StudentAnalytics.place_check = func(seat, id, p) -> int: return 1 if in_basket(p) else -1
StudentAnalytics.activity_of = func(scene_id) -> String: ...   # optional: which scenes are activities
StudentAnalytics.done_check = func(seat, scene_id) -> bool: ...   # optional: whether this student finished the scene
ClassReport.doing = {"block": "carried blocks to the basket"}  # each activity in words
ClassReport.class_lines = func(sim, scene_id) -> Array: ...    # what the class did, from the game's systems
ClassReport.ask_for = func(sim, scene_id) -> String: ...       # a question for the class talk
ClassReport.activity_of = func(scene_id, kind, data) -> String: ...   # optional: group events into activities
ClassReport.facts_for = func(sim) -> Dictionary: ...           # optional: the game's numbers, kept in the line
ClassReport.own_word = "object"                                # what a student's own things are called
```

and in `Game.install_player`, for a student's own state across a Resume:

```gdscript
HeadsetAnalytics.save_for = func() -> Dictionary: return {"tool": my_tool}
HeadsetAnalytics.resume_with = func(saved: Dictionary): give_back(saved.tool)
```

The Callables set in `install_sim` run on every machine in log order, so they must be deterministic like any rule.
A rule that judges a student's work calls `sim.system("analytics").answer(seat, "item", correct)`.

## The two report lines

`teacher_report_class`, in every student's file:

| field | what |
|---|---|
| `title` | "<game.json title>: class report" (or `ClassReport.title`) |
| `subtitle` | how many students took part, how many scenes were played, and a note if the class stopped early |
| `sections` | one per scene played, in order: `heading`, `lines` (sentences, ready to print), `ask` (a question for the class) |
| `game` | the game's own numbers (`ClassReport.facts_for`), for anyone who wants more |
| `final` | true once the class has reached the last scene |

`teacher_report`, in that student's own file (every student's, by `seat`, in a laptop log):

| field | what |
|---|---|
| `student_seat` | the student's seat (in a Core Launcher file the name comes from the file's header) |
| `lines` | one sentence per scene they were in for at least half a minute, ready to print |
| `note` | for the teacher's eyes; empty for most students |
| `scenes` | `{scene id: {"min", "acts": {activity: count}, "own"}}` |

No name, ever. Both are plain `Core.event` lines, which Core Portal's analyzer keeps and skips.

## Printing it

- **From Core Launcher:** Play, Past sessions, the class's session, **Print class report**. It puts each student's first
  name from their file's header on their row and prints the page. It reads the same two lines from any game that
  writes them.
- **From session files** (a laptop-path test, or a dev console's plain files):
  `python3 tools/teacher_report.py <session file or folder> --html report.html`.

## Tests

`tests/test_analytics.gd`: two Sims write the same Student Analytics lines and agree; runs, grabs, places, answers;
a headset writes only its own student's lines and nothing while reading the log back; no name in any line, the
state or the report. `tests/test_report.gd`: four students through the starter example on two Sims: their lines, the
teacher's note, the class's line and question from the hooks, the final report, and every line small.
