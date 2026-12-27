# The report on what a visit meant

The class report should say what a student's play *means*: how well they understand the
concepts, how they worked with others, whether they explored and used their hands. Core Launcher makes it on the
venue's laptop as a PDF, one page for the class and one for each student. This page is what a game has to do to get it.

**The kit does the writing.** `addons/student_analytics/` is a copy of VRCORE's Student Analytics kit (MIT license,
[github.com/VRCORE-Education/Student-Analytics](https://github.com/VRCORE-Education/Student-Analytics)). Its guides have
every part of the learning file, how badges work, and every line a file can hold. Changes to the kit are made in that
repository first and copied here, never edited here alone. This page is how it fits a game made from this template.

## What a game does

1. **Write `config/learning.json`.** Copy `config/learning_example.json`. It holds, in the words a teacher will read:
   - `concepts`: 3 to 6 things the experience teaches, each with a title and one question to talk about it.
   - `items`: every challenge students answer with their hands, by its code, with a few words for it ("the part that
     flies") and which concepts it shows. **Give each concept three challenges or more** (two is the least): one right
     answer can't show that a student knows something. `guess` is how likely a right answer is by luck.
   - `areas`, `activities`: the places and tasks. Mark `"group": true` where students work together and
     `"optional": true` for extras. A Journey's areas are its places; any other game gives each area a `"rect"`, and a
     `"scene"` when it belongs to one.
   - Only if the game has them: `levels` on a concept that one level teaches, `reasons` for wrong answers, `topics` and
     `choices` (what drew a student in), a `decision` with no right answer, and up to 12 `badges` of the game's own.
2. **Say when an answer is right or wrong**, from the game's rules (`an` is `sim.system("analytics") as StudentAnalytics`):
   `an.answer(seat, "item_code", correct, "reason")`. Use the same item code for a second go. The tries are counted for you.
   A Journey does this by itself from its plans.
3. **Say when a challenge is in front of a student:** `an.shown(seat, "item_code")`, such as when they pick up its piece.
   A Journey does this too.
4. **Plan one group task.** It is a strong suggestion, not a rule: without one the report can say little about how the class
   worked together.
5. **If the game has them:** `an.tried(seat, "choice")`, `an.chose(seat, "option")` and `StudentAnalytics.level_of`.
6. **If it has a contest:** `an.result(seat, "round_code", won, {"hits": 4}, "team")` for every student who played, when a round
   ends. A badge can then be for winning, or for the most or the fewest of something (these are for
   every game). The kit's guide 4 says how to write one.

Always call `StudentAnalytics` from a `SimSystem`, never `StudentData` (the kit's own autoload) from shared rules: every
headset runs the rules for the whole class, and `StudentAnalytics` writes only the lines of the student wearing this one.

`tests/test_learning.gd` says in plain sentences what is missing or doesn't match the game.

A game with no `config/learning.json` keeps the older printed report ([teacher-report.md](teacher-report.md)).

## What is written by itself

| line | when | made by |
|---|---|---|
| `learning`, `badge_art` | what the experience teaches at the start of each student's file, and its own badges' pictures in three of them | the kit |
| `tasks`, `task_done` | the things to do in a scene (a task list, or a Journey scene's marks), and each one done | `StudentAnalytics`, `JourneySystem` |
| `area` | the student is in one of the areas | `JourneySystem`, or the kit for areas with a `rect` |
| `put_down` | a shared thing set down where nobody judges it, so one student passing something to another shows | `StudentAnalytics` |
| `talk` | how long the student talked in the last ten seconds. Only the loudness of the microphone: no sound, no words | the kit |
| `guide_talk` | a guide said a line, and where they stood | `HeadsetAnalytics`, from `Voice` |
| `link_trouble` | the headset fell behind the class or lost the laptop | `HeadsetAnalytics`, the kit |

No name goes in any of them. A teacher's headset writes none.

## What the report never does

No scores, grades or rankings: a badge for winning shows only that this student earned it, never a number or who lost. Nothing about what a student *is* like, only what they did in this visit. How each level
and badge is worked out is in Core Launcher's `docs/class-report.md`.

## Trying it

Run the game at a desk without Core Launcher (in the editor) and the kit writes a practice file, and prints where it is.
From a copy of the Student Analytics repository, `python3 tools/check_session.py <that file>` says what the report could and
couldn't tell from it.

From a Core Launcher checkout, a whole simulated class of the Journey example, through the real console, to the PDF:

```
CORE_TEMPLATE=/path/to/this/repo CORE_REPORT_OUT=/some/folder go test ./console -run TestTemplateClassReport -v
```

The simulated students (`BotStudent.kind_of`) differ: some get things right first time, some stick with a classmate, some
wander, some talk a lot. They walk, look round and turn to the guides, so their files read like a real class's.
