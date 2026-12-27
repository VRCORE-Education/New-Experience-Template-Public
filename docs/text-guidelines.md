# Text guidelines: New Experience

How every word looks and reads inside this experience: boards, signs, speech, subtitles, the floor, name tags, the
watch and heads-up prompts. One style, the **Starter Board**, used by every scene.

> **This file belongs to the experience, and it comes first.** Every experience writes its own text
> guidelines before it builds its scenes (docs/new-game.md, step 4), and then follows them for every word it adds.
> The template's copy is the default: the VRCORE Experience Text Guidelines 1.0 (November 2026). Keep what fits the new world, change what doesn't, and write each change
> down here with who decided it and when. The values the code uses live in `config/text_style.cfg`; this doc and
> that file must say the same thing (`tools/text_check.py`, run by `tools/check.sh`, checks the colours and the
> style's name, and checks the words students see against the rules in section 1.5).

## Make it this experience's own

Fill these in for the new experience (the game's owner approves), then change the matching values in
`config/text_style.cfg`:

| Choice | Template default | This experience |
| --- | --- | --- |
| The style's name | Starter Board | |
| The frame: the world's own material | wood, `#7A4E2D` | |
| The one accent, from the key art | harvest amber, `#e9b44c` (game.json `theme.accent`) | |
| Names that must always be spelled one way | VRCORE | add the world's own |
| Languages | English (Canadian spelling); French later | |
| Anything else this world changes | | |

Approved by: (the game's owner, with the date; also set `[guideline] approved` in `config/text_style.cfg`)

The face, Ink words and Outfit rarely need to change: they were chosen to be easy to read in a headset.

### When sources disagree

1. Your own brand's guidelines win on the logo, the name, the colours and the typeface.
2. The game's owner decides what the game is, and the game's own rules (its CLAUDE.md) win on comfort and fps.
3. This guide wins on how words look and sit inside the headset.

---

## 1. Foundations

### 1.1 The look: words painted onto the world

Every word sits on a board: an opaque face in a frame made from the world's own material. The words are Ink, in
Outfit. One accent marks what matters.

- **Part of the world.** A board looks like something the world built. Students read it as a sign, not as a menu
  stuck to their face.
- **A face behind every word.** No word floats on its own. A solid face keeps it readable over sky, scenery and
  people. (Floor paint is the one exception: it is painted on the ground.)
- **Flat and clean.** No outlines on letters, no glows, no drop shadows, no see-through faces. Depth comes from the
  world around it.
- **One accent.** Each experience brings one accent colour from its key art. It marks things (a bar, a rule, a dot)
  and never fills a board.

### 1.2 The board

| Part | Rule |
| --- | --- |
| Frame | The world's material. 6% of the board's short side, at least 1.5 cm. |
| Accent bar | A short accent bar on the top frame, at the left, about 3 times as long as it is tall. |
| Eyebrow | What the board is about, or who is speaking. Bold capitals, spaced +0.12em, in accent ink. |
| Title | Bold, Ink, sentence case. The biggest words on the board. |
| Title rule | A thin accent rule under the title, on boards only. |
| Slots | Things to fill in or compare sit in thin slot-line boxes, never coloured fills. |
| Body | Medium, Ink. One idea per line. |
| Values | Numbers and answers in Bold, accent ink. |

Inside the frame, keep one title capital height of space on every side. Corners are rounded by the frame's width.
A board is as small as its words allow, and never wider than 1.5 m.

### 1.3 Colour

| Colour | Hex | Used for | `text_style.cfg` key |
| --- | --- | --- | --- |
| Face | `#FBF4E6` | every board's face (opaque) | `face` |
| Frame | `#7A4E2D` | the frame: this world's material | `frame` |
| Ink | `#232329` | all words | `ink` |
| Muted | `#5F6470` | second lines | `muted` |
| Accent ink | `#8A5A12` | eyebrows and values | `accent_ink` |
| Accent | `#e9b44c` | marks only: the bar, the rule, a dot | `accent` (empty: game.json's) |
| Slot line | `#C9B79A` | slot boxes | `slot` |
| Done | `#4FB286` | "done" swaps the accent marks to this soft green | `done` |
| Paint on dark ground | `#FBF4E6` | floor words on soil, grass, wood | `paint_on_dark` |
| Paint on light ground | `#232329` | floor words on the gym floor, stone, sand | `paint_on_light` |

Readable pairs (at least 4.5 to 1, checked by `tests/test_text_style.gd` whenever a colour changes): Ink on the face
14.3:1, Muted on the face 5.4:1, accent ink on the face 5.4:1, face on the frame 6.5:1, Ink on the accent 8.3:1.
White on the accent does not read: never use it.

- Words are Ink on the face. Second lines are Muted. Nothing lighter than Muted on a board.
- Accent ink is for eyebrows and values. The accent itself is for marks only: never words in the accent colour.
- The face is always opaque. Fades are the only time a board is see-through.
- No pure white and no pure black in the headset, and never alarm red: the players are children.

### 1.4 Type and size

**Outfit Bold** for titles, eyebrows, names, values, place signs and the floor. **Outfit Medium** for body lines,
speech and second lines. Outfit is free under the SIL Open Font License (`assets/fonts/OFL.txt`).

In a headset, what matters is how big a letter looks from where the student stands, so every word is sized by the
angle its capital letters fill. Pico shows about 20 pixels per degree; below 0.65 degrees letters break up.

| Role | Capitals fill | Lines | `text_style.cfg` |
| --- | --- | --- | --- |
| Place sign, floor | 2.5 degrees or more | 1, at most 4 words | `sign_deg` |
| Title, name tag, value | 1.8 degrees | 1, at most 32 characters | `title_deg` |
| Body, speech | 1.2 degrees (never less) | at most 3 floating, 6 on a board | `body_deg` |
| Eyebrow, second line | 1.0 degrees | 1 | `eyebrow_deg` |
| Nothing | below 0.8 degrees | | `min_deg` |

How tall the capitals are, in cm, at each distance:

| Angle | 0.4 m | 1 m | 2 m | 4 m | 8 m | 15 m |
| --- | --- | --- | --- | --- | --- | --- |
| 1.0 | 0.7 | 1.7 | 3.5 | 7.0 | 14.0 | 26.2 |
| 1.2 | 0.8 | 2.1 | 4.2 | 8.4 | 16.8 | 31.4 |
| 1.8 | 1.3 | 3.1 | 6.3 | 12.6 | 25.1 | 47.1 |
| 2.5 | 1.7 | 4.4 | 8.7 | 17.5 | 34.9 | 65.5 |

0.4 m is the watch. 1 to 2 m is a board or an item in hand. 4 to 8 m is across a station. 15 m is across the gym.
Use the distance where the words will be read, not where they can first be seen. The code does this for you:
every TextBoard maker takes that distance.

Eyebrows are Bold capitals spaced +0.12em. Titles are sentence case. Keep lines under about 32 characters floating
(`floating_chars`) and 45 on a board (`board_chars`).

### 1.5 Words: speak to the student, in as few words as it takes

- Ten words or fewer per sentence (`max_words`), one idea each. Students read while walking and talking.
- Spoken lines and their subtitles may run to 25 words a sentence (`max_spoken_words`). keep
  the recorded lines as they are. The voice carries them, so the subtitle is read along with it, not alone.
- Start with what to do. "Carry a block to the basket."
- Sentence case. Capitals only for eyebrows and place signs.
- Numbers as digits with their unit: 12 mm, 350 g, 40 L.
- Who is talking goes in the eyebrow, not before the line. Not "the Leader: Morning!" but THE LEADER above
  "Morning, explorers."
- One exclamation mark per board at most (`max_exclaim`). No emoji.
- Canadian English: colour, centre, litres.
- No placeholders in a build. "(placeholder: giant bean)" never reaches students.

Names always written the same way (`names` in `text_style.cfg`; add this world's own):

| Write | Never |
| --- | --- |
| VRCORE | VRCore, VR Core, Vrcore |

Words and habits we leave out (`leave_out`): hype and filler,
"quietly", "here's the thing", "worth noting", "honestly", "genuinely", "meaningfully", "pressure test", "table
stakes", rhetorical questions answered in the next line, "it's not X, it's Y", and long dashes that split
sentences in two.

---

## 2. Where words go

Text lives in five places. Each has a height, a reading distance and a way of facing the reader.

| Place | Height | Faces | Read at |
| --- | --- | --- | --- |
| 1 Wall or post | centre 1.1 to 1.5 m | fixed, square to the path | 1 to 3 m |
| 2 Overhead | 2.2 to 3.0 m, tipped about 15 degrees down | turns to the reader, up axis only | 3 to 8 m |
| 3 Floor | flat on the ground | fixed, upright from the near side | 1.5 to 4 m |
| 4 Watch | left forearm | fixed to the arm | 0.35 to 0.45 m |
| 5 In hand | on or just above the item | turns to the eye | 0.4 to 0.6 m |

Instructions for a station go on a wall or post board at the station. Who is speaking and what they say go
overhead. Names of zones and spots to stand go on the floor. Things only one student needs (their seat, their
score) go on the watch. What a held thing is, or how full it is, goes in hand. The players are children (eye height
1.1 to 1.5 m for grades 3 to 8): put boards where a grade 3 student can read them without looking up, and things to
touch within a child's reach.

**Facing.** Boards on walls and posts are fixed, square to the path students walk. Overhead and in-hand words turn
to the reader around the up axis only (`turn_to_reader()`); they never roll or tip with the head. Nothing is
head-locked except the watch and fades. A heads-up prompt is placed in the world about 1.4 m ahead and moves only
after a big look away. The floor is read from the near side, facing into the play area.

**Depth.** Keep 15 cm clear of posts, beams, roofs and leaves on every side of a board, checked from three spots
students stand. Words are hidden by the world like any object; only heads-up prompts and subtitles draw on top of
everything. Classmates stay visible through boards (the x-ray pass), because the people are real. Fades are never
shorter than 0.35 s.

**Forming as a student walks up**. Every board, sign, label and
floor word forms as a student walks up to it and folds away as they leave, so a student sees only the words near
them (`BoardReveal`, added by every `TextBoard` maker). The face grows up from the bottom with a thin amber edge, a
few leaves rise from its foot, then the lines fade in one after another (0.9 s in, 0.5 s out). Distance from the
student's eyes: floor words and counters 3 m, how-to signs 4 m, boards 6 m, labels and name tags 7 m, signposts 8 m,
scoreboards 10 m, place signs 14 m, and half as far again for anything whose middle is over 2.6 m up. Heads-up
prompts, subtitles, speech and the watch show when they are needed instead. A word the class must see from anywhere
(the FRONT mark, "go here" markers, the teacher's menu) calls `no_reveal()`.

**Short lines**. A floating label or sign of 4 or more words goes onto 2 or more lines of about
3 words each, balanced so the label is narrow (`TextBoard.short_lines`). Words broken by hand with a new line stay
as written.

**Habits to leave behind**: words cut in pieces by scenery in front of them; floating
outlined words with no face, lost over busy backgrounds; three different looks in one view. Every word on a board,
every board clear of the world, one look everywhere.

---

## 3. The eleven kinds of text

Every kind is the same board, sized and trimmed for its job. Each has one maker in the code; no scene builds its
own.

| # | Kind | What it is | Maker | Look and size |
| --- | --- | --- | --- | --- |
| 1 | Heads-up prompt | The few messages every student must see now: "Paused", "Line up with your class", "Reconnecting" | `TextBoard.prompt` (Notice, AlignPrompt, RoomCheck) | Board with frame and accent bar. Title 1.8, one line of body 1.2. "Lined up!" turns the marks to Done green. The only kind drawn over the world. |
| 2 | Watch | What only this student needs: their seat, their score, "Not lined up" | `UiStyle.wrist` on a `TextBoard.plate` | Small plate, thin frame, Ink words. Dims when not looked at, a short pop when the words change. |
| 3 | Name tag | A classmate's first name, with a last initial when two share one ("Sam R."); the guides' names | `NameTags` (one draw for the class), `TextBoard.tag` | Face pill, thin frame rim, Ink Bold name. Grows with distance to stay 1.8; fades under 0.8 m and past 18 m. Names never in events or logs. |
| 4 | Speech and subtitles | What the guides and other characters say | `TextBoard.speech` (over the speaker), `TextBoard.caption` (Subtitles) | Thin frame, no accent bar. Speaker in the eyebrow in accent ink. At most 3 lines of 32 characters; longer lines show one part after another with the voice. Always whole and in view, and never in a wall: with one close by it comes nearer and smaller, so it looks the same size. Up while the voice plays, plus 2 s (`speech_hold`). |
| 5 | How-to sign | What to do at an activity, hints, a held item's readout | `TextBoard.how_to` | Frame with accent bar, Bold title, up to 2 Muted lines. A hint uses the same sign; never red. If students must read it to start, it is a How-to sign. |
| 6 | Board | Station boards, choice boards, maps, chalkboards | `TextBoard.board` | Full board: frame, accent bar, eyebrow, title and rule, slots, body, values. Title plus at most 6 short lines. |
| 7 | Place sign | Buildings, zones, scene titles, signposts, flags | `TextBoard.place_sign`, `TextBoard.signpost` | Frame and face only. Bold capitals spaced +0.08em. 2.5 from where students first need it. Signposts: NEXT in accent ink above the place. |
| 8 | On the floor | FRONT, zone names, spots to stand | `TextBoard.floor_paint` | Painted on the ground, no board: a rounded outline, the words and a short accent rule. 2.5 from 1.5 to 4 m away (7 to 17 cm capitals). One or two words. |
| 9 | Scoreboard | Tallies, gauges, a round's summary | `TextBoard.scoreboard` | A full board, each number in its own slot in Bold accent ink. A number that changes gives a short pop, never a flash. |
| 10 | Counter | Small live counts at an activity ("Blocks: 3") | `TextBoard.counter` | A pill, thin frame, accent dot, one Bold line, on or just above the object it counts. |
| 11 | Button and menu | The Avatar UI and its keyboard | `AvatarPanel` | Menu panel is a board; buttons are face pills with a frame rim; the chosen one fills with the accent and keeps Ink words. Title Case on buttons. Buttons within a child's reach. (The template's Avatar UI still uses the older slate look: moving it is a follow-up.) |

**Printed on things.** Art on objects (packets, labels, signs from a bought pack) keeps its own look when it says the right thing
in plain English; hide or cover it with a board when it doesn't. Small labels and price tiles are small boards.
Developer tags never ship.

**Outside the headset.** The facilitator panel, the spectator screen, Core Launcher pages and the teacher report
follow the Experience Brand Guidelines (the website look), not the in-headset board. Screenshots and trailers show
the board as it is in the game.

**French, later.** French lines run about 20% longer. Size every board for its longest language, and keep line
breaks in the words, not in code.

---

## 4. Building it and checking it

### One look, built once

- `config/text_style.cfg` holds this experience's values: colours, sizes, fonts, timings and word rules.
  `TextStyle` (scripts/foundation/text_style.gd) reads it once.
- `TextBoard` (scripts/foundation/text_board.gd) has one maker per kind (section 3). Every scene calls them and
  passes the words. No scene sets its own colours, outlines or fonts.
- Frame and face are one quad with one small shader (shaders/text_board.gdshader): rounded face, frame, accent bar.
  No texture.
- Words are Label3D in Outfit, outline 0, unshaded, sized from the angle in section 1.4.
- Faces are opaque. Transparency only during a fade.
- Changes to the shared base (scripts/foundation) say why in the commit.

| Do | Don't |
| --- | --- |
| Call `TextBoard.board("Title", "Body", "EYEBROW", 2.0)` and pass the words. | Build a one-off Label3D with its own outline and colour for one sign. |
| Change a colour in `config/text_style.cfg` and in this doc together. | Change a colour in a scene's code. |

### The 90 fps budget

| Item | Cost |
| --- | --- |
| A board | 2 draw calls (face quad and words), a few triangles |
| 40 name tags | 1 draw call together (one MultiMesh, one name atlas) |
| Words in view | aim for 25 boards or fewer in any one view |
| Textures | none for boards |
| Shadows | none: boards are unshaded and cast no shadow |

After moving a scene to the board look, run the class-of-40 frame rate test (docs/frame-rate.md): a scene's worst
view must not get worse, and every scene must hold 90 fps.

### Tools

- `bash tools/check.sh` runs `tests/test_text_style.gd` (the style file is complete and readable),
  `tests/test_text_board.gd` (every kind builds, no outlines, subtitles are captions) and `tools/text_check.py`
  (this doc matches the style file; no misspelled names, leave-out words, long dashes or emoji in the words
  students see; warnings for long sentences).
- `xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/text_board_shots.gd -- out.png` takes one
  picture of every kind, to check the look after changing the style.

### Before you ship: one checklist for every scene

**Look**
- [ ] Every word sits on a face, or is floor paint.
- [ ] The frame is this world's material.
- [ ] The accent only as a bar, rule, dot or value.
- [ ] No outlines, glows or drop shadows on letters.
- [ ] Outfit Bold and Medium only.

**Size and place**
- [ ] Capitals at least 1.2 degrees where read (titles 1.8, place signs and floor 2.5).
- [ ] Boards centred 1.1 to 1.5 m, within a child's reach to touch.
- [ ] 15 cm clear of posts, beams and roofs from three spots.
- [ ] Overhead words turn on the up axis only.
- [ ] Nothing head-locked except the watch and fades.

**Words**
- [ ] Ten words or fewer per sentence, one idea each.
- [ ] Speaker in the eyebrow, not before the line.
- [ ] Digits with units. Names spelled as in section 1.5.
- [ ] No placeholders, no emoji, one exclamation mark at most.
- [ ] Fits in its longest language.

**Headset**
- [ ] Read in a headset from where students stand.
- [ ] Read over the brightest and darkest parts of the scene.
- [ ] Classmates still visible through boards.
- [ ] Fades at least 0.35 s.
- [ ] The frame rate test holds 90 fps with a full class.

Ask the game's owner first before changing the look itself: a new frame, a new accent, a new kind of text, or words
in a language other than English and French.

---

Based on the VRCORE Experience Text Guidelines 1.0 (November 2026).
