# Starting a new game from this template

A checklist, in order. Print it and tick it. Steps marked **owner** are decisions; the rest is work in the repository, by a
developer or by Claude Code ([CLAUDE.md](../CLAUDE.md) has the rules it follows).

## 1. Decide what the game is (owner)

- [ ] Fill in [first-questions.md](first-questions.md), a very simple game design document. Questions 1 to 15 are for the
      person whose idea it is, who may never have made a game. Answer 1 to 11 (what it is about, the theme, the level, the
      goal, the floor, the time and what is in each scene) before anything is built. Questions 16 to 20 are for the builder.
- [ ] The game's name, its subject and the grade band (for example grades 3 to 5, or 6 to 8).
- [ ] The scenes, in order, and roughly how long each one is. A class period is usually about an hour of play.
- [ ] What students physically do in each scene: what they pick up, carry, place, pour, build or sort. Nothing
      that would be just as good on paper (CLAUDE.md, design rules).
- [ ] Who the three guides are in this world, if it has them ([guide-trio.md](guide-trio.md)).
- [ ] Does the whole class move from scene to scene together, or does each student go at their own pace through
      hallways? For their own pace, use the Journey kit ([journey.md](journey.md)); steps 6 and 7 get much shorter.
- [ ] The floor a class starts on: the whole gym (12 x 18 m, up to 40 students), 9 x 9 m (about 16) or 6 x 6 m (about 12). For
      a real room, get its Pico map before designing anything ([best-practices.md](best-practices.md#start-from-the-real-room)).
      For several sizes, open ground moves with `PlayArea` (`StarterExample.LAYOUTS` shows how) and rooms with `FloorPlan`.
      The Journey kit needs the whole gym.
- [ ] Which ready-made pieces it wants: getting ready together, a time limit, a teacher's board, cameras on the laptop, things to
      wear ([building-blocks.md](building-blocks.md)).
- [ ] Any rule in CLAUDE.md this game overrules, with the owner's name and the date written next to it.

## 2. Make the repository

- [ ] On GitHub, make a new repository of your own from this one ("Use this template", or copy it). Make it **private** if
      bought art or Mixamo animations will go in it ([adding-your-art.md](adding-your-art.md)).

## 3. Give the game its own names

Every one of these must be new, so two games never mix on a headset or a Wi-Fi network.
`tools/new_game.py` does the renaming in one step; this table is what it changes, for checking afterwards.

| What | Where | Template value |
| --- | --- | --- |
| Title | `game.json` `title`, `project.godot` `config/name`, the presets' `package/name` | New Experience |
| Game id | `game.json` `id`, `scripts/foundation/analytics.gd` `GAME_ID` | `new_experience` |
| Package | `game.json` `package`, the presets' `package/unique_name`, the install scripts | `com.example.newexperience` |
| Laptop ports | `config/game.cfg` `[network]`, `scripts/foundation/config.gd` | 7400 / 7401 |
| Discovery shout | `scripts/foundation/net.gd` `MAGIC` (four letters) | `NEX1` |
| APK name | `tools/build-core.sh`, `tools/install-headsets.sh` and `.ps1` | `NewExperience.apk` |
| Icon and store art | `icon.svg`, `store/` | placeholders |

Some ports and shouts already belong to other games; `tools/new_game.py` keeps the list and picks free ones by itself (ports from
7500 up). Add each game of yours to `TAKEN_PORTS` and `TAKEN_SHOUTS` in your copy of the template, so your next game doesn't take them.

- [ ] Run `python3 tools/new_game.py "The Game's Name" --floor small` (or `medium`, or `large`: the floor from step 1;
      `Game.PLAY_AREA` and the Play tab's first choice). Then search the repo for any leftover "New Experience", `new_experience` or
      `newexperience` and fix what it missed.
- [ ] `bash tools/check.sh` says ALL PASS.

## 4. Write this experience's text guidelines, before any scene (owner approves)

Every word a student sees (boards, signs, speech, subtitles, the floor, name tags, the watch) follows one written
guide, made for this world before its scenes are built. The template's `docs/text-guidelines.md` is the starting
point: it is the VRCORE Experience Text Guidelines 1.0 with blanks for what each world
changes. The code already follows it: `TextBoard` builds every kind of text from `config/text_style.cfg`.

- [ ] Fill in "Make it this experience's own" at the top of `docs/text-guidelines.md`: the style's name, the frame
      (this world's own material and its colour), the one accent (from the key art, and in `game.json`
      `theme.accent`), the names that must always be spelled one way, and anything else this world changes.
- [ ] Change the same values in `config/text_style.cfg`. `bash tools/check.sh` fails until the doc and the file
      agree, and `tests/test_text_style.gd` fails if a colour pair stops being readable.
- [ ] Take a picture of every kind with the new look
      (`xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/text_board_shots.gd -- out.png`) and
      send it to the owner with the doc.
- [ ] The owner reads it and says yes; write their name and the date in `[guideline] approved` in
      `config/text_style.cfg` (check.sh warns until then).
- [ ] From here on, every word goes through a `TextBoard` maker (or `Guides.say` for spoken lines), never a
      one-off Label3D, and each scene is ticked off against the guide's "Before you ship" list.

## 5. Rewrite the top of the docs

`tools/new_game.py` has already put the game's name and floor at the top of both pages. What it can't know is below.

- [ ] `README.md`: the top paragraph says what students learn and do, and how long it takes.
- [ ] `CLAUDE.md`: under "The owner's rules for this game", with a name and the date, anything decided in step 1 that a future
      session must know. Keep every other rule.
- [ ] `docs/ARCHITECTURE.md`: the title, and a line on where the game's own code lives.
- [ ] Delete the parts of `docs/new-game.md` (this file) the game no longer needs, or the whole file.

## 6. Replace the starter example, and the stand-in art

For a game with many scenes at each student's own pace, follow "Turn it on in a new game" in
[journey.md](journey.md) first. Draw the one floor plan for every scene before building any.

- [ ] Set `STARTER := false` in `scripts/game/game.gd` when the game's own first scene goes in. The tables, the blocks, their
      task list on every wrist and their two voice lines all go. Leave `starter_example.gd` and `starter_baskets.gd` where
      they are: the foundation's tests play them, so the checks go on working whatever the game becomes.
- [ ] Everything a student must reach is inside the floor the game starts on, and inside every other size the Play tab offers.
      Take a size out of `game.json` if the game doesn't fit it. Look at each one: `--play-area=small` on a laptop.
- [ ] Swap the stand-in figures, buttons and pictures for your own ([adding-your-art.md](adding-your-art.md)).
- [ ] Choose each scene's light from `SceneLight.moods` and call `GroundShade.show` for its soft shadows (the Journey
      kit does both by itself).
- [ ] Look for the starter's leftovers in the Play tab: the scenes "Free roam" and "Wrap-up", and the button "Send the
      blocks home".
- [ ] Put the game's scenes in `game.json` (`controls.scenes`, ids in lowercase with underscores). Keep the Lobby
      first and the Play tab's standard controls (Pause everyone, Chime, Graphics, Voice, Music & sound effects).
- [ ] Each shared rule is a `SimSystem` added in `Game.install_sim`, with a check in `tests/test_game.gd` (two Sims,
      one log, one digest). Teach the simulated student to do the new thing.
- [ ] Each shared rule also gets a mess in `tests/test_reset.gd`, so a new round is really new.
- [ ] Words, story, voices and wall pictures go in data files, never inside a rule. Numbers that a playtest may change go on the
      teacher's board (`TeacherNumbers`).
- [ ] List the busiest places of each scene in `tools/headset/places.json`, and join the still scenery with `JoinStill`
      ([frame-rate.md](frame-rate.md)).
- [ ] Place the guide trio where they fit the world (`Guides.stand`, outside the play area) and give them their
      first lines (`Guides.say`).
- [ ] One music cue per scene (`Music.play`), or a quiet scene on purpose ([voices-music-sound.md](voices-music-sound.md)).
- [ ] The Avatar UI still comes up from Core Launcher's **Show Avatar UI**, and the avatars still look right in the
      game's world.

## 7. Words, voices and music (owner approves first)

- [ ] Write every spoken line in a script doc (`docs/voice-lines.md` is the usual place), scene by scene, with who
      says it and when, and put them in the game with `Guides.say`.
- [ ] Add any new speaker to `assets/voice/voices.json` (the owner picks their voice).
- [ ] Run `python3 tools/voice_lines.py` and send the owner the approval page, `docs/voice-approval.md`.
- [ ] The owner says which lines are approved; mark them with
      `python3 tools/voice_lines.py --approve all --by Sam`.
- [ ] `python3 tools/make_voices.py --dry-run` for the cost, then the owner says go (ElevenLabs is paid), and `--yes`
      records them. Every line keeps its subtitle. How it all works: [voices-music-sound.md](voices-music-sound.md).
- [ ] Music prompts for each scene in `docs/music.md`, and the owner approves the tracks.

## 8. Analytics and the teacher report

How both work, and every hook, is in [teacher-report.md](teacher-report.md). To get the report on what a visit meant, write
`config/learning.json` too ([student-report.md](student-report.md)).

- [ ] Each scene after the lobby is an activity in Core Portal by itself (`StudentAnalytics`). Set
      `StudentAnalytics.activity_of` only if some scenes shouldn't count.
- [ ] Where a put-down is right or wrong, set `StudentAnalytics.place_check`. Where students answer something by
      what they carry or place, call `answer` (and `hint`). Never with a name in them.
- [ ] Give `ClassReport` the game's words in `Game.install_sim`: `title`, which scenes are reported (`reported`),
      the activity each action belongs to (`activity_of`) and its words (`doing`), the class's sentences
      (`class_lines`) and one question per scene (`ask_for`). It counts what students did, never how well.
- [ ] Check a printed report with `python3 tools/teacher_report.py <session file> --html report.html`.

## 9. Teacher pages (owner checks)

- [ ] Fill in the blank pages in `docs/teacher/` (see [teacher/README.md](teacher/README.md)): the teacher guide,
      cue cards, curriculum links, comfort and access, and the gym-day checklist.
- [ ] Check every curriculum link against the real standards before it goes to a school.
- [ ] Set the game's words for the printed handouts in `docs/teacher/pdf.json`, then make the PDFs:
      `python3 tools/teacher_pdfs/make_pdfs.py` (they land in `docs/teacher/pdf/`). Do this after step 10, since
      the cover uses `store/art.png`.

## 10. Store pictures (owner)

- [ ] Replace `store/art.png` (1536 x 1024) and `store/poster.png` (1024 x 1384) with the game's own, same names
      and shapes. Replace `icon.svg`.
- [ ] Store listings and uploads to the console are seen by schools: the owner does them or says go.

## 11. First headset test (owner says when)

- [ ] Make the game's one signing key on the build PC and write its fingerprint in `tools/signing-key.sh` (the
      steps are at the top of that file). Every build of the game must use it, or headsets refuse the update.
- [ ] `[performance] speed_test` is `false` in `config/game.cfg` for anything a class will use.
- [ ] `whole_game.gd` says PASS ([tools/README.md](../tools/README.md)).
- [ ] In a real room: one person walks the whole edge in the headset with somebody beside them, before anyone plays.
- [ ] `bash tools/bump-version.sh`, then `bash tools/build-core.sh` (and `HEADSET=htc` for the HTC headsets).
- [ ] Upload the build to Core Launcher ([best-practices.md](best-practices.md#uploads-and-versions)). A new version number and an own
      folder each time.
- [ ] Check nobody is using the headsets before installing or launching.
- [ ] Try the spectator screen on a TV (`--role=spectator`, [spectator.md](spectator.md)).
- [ ] Run the frame rate test on a real headset: `bash tools/headset/fps-test.sh pico --wifi IP` (and `htc`). It
      goes through every scene and must say PASS for each: 90 fps held ([frame-rate.md](frame-rate.md)).
- [ ] Look for the `[warmup]` line in the result, and check no scene freezes the first time it appears.
- [ ] Note the build number on the gym floor with your notes, then `bash tools/pull-logs.sh` to copy each
      headset's log ([headset-log.md](headset-log.md)).
- [ ] A class-size test with simulated students on the laptop (`--bots=39`) before the first real class.
