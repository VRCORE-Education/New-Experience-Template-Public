# Voices, subtitles, music and sound

How a game made from this template sounds, and how to add lines, music and effects.

## In the code

- `Voice.say({"id": "welcome", "who": "leader", "text": "..."}, where)` plays `assets/voice/<id>.ogg` on the Voice
  bus from where the speaker stands, one line at a time, with its subtitle (`Subtitles`). `Voice.say_once` plays a
  line once per student; `Voice.stop()` clears what's playing and waiting.
- `Guides.say("leader", "welcome", "...")` does the same in a guide's voice, from where they stand, and they talk
  while it plays. `Guides.play(who, "wave_both")`, `Guides.stand(who, pos, yaw)`.
- `Music.play("lobby")` crossfades to `assets/music/lobby.ogg` and loops it; `Music.play("finale", 2.0, "outro")`
  plays "outro" after it instead of looping; `Music.stop()`.
- The voice and the music pause with the class. Lines are queued on each headset as the class's state reaches it;
  the shared-clock timing and late-joiner skip below are for a game to add when it needs lines at exact moments.

## The four kinds of sound

| Kind | Bus | Play tab slider | What |
| --- | --- | --- | --- |
| Voices | `Voice` | Voice | The three guides and anyone else who speaks |
| Music | `Music` | Music & sound effects | One calm track per scene, looping |
| Background | `Ambience` | Music & sound effects | Each scene's place sound (wind, birds, a crowd far off), looping, the same in both ears |
| Effects | `Sfx` | Music & sound effects | Small sounds placed where they happen: picking up, putting down, a bell |

The two volume settings in `game.json` keep `"style": "slider"`, and `controls` keeps `"panel": "tiles"`, so the
Play tab draws them as sliders and not as a row of 0% to 100% buttons. A scene given an
`"icon"` (and a `"colour"`) shows as a large button with its picture there; the icon names are in Core Launcher's
`docs/developers/04-play-controls.md`.

Play a sound on the right bus and both Play tab sliders work with no more code (`GameAudio`). Music, background
and effects dip a little while someone speaks, so the voices stay clear.

Sound is each headset's own: every headset plays what it sees, at the moment the shared rules say. Sound never
changes the rules, so headsets can't disagree because of it.

## Spoken lines and subtitles

- **Every spoken line has a subtitle** with exactly the words spoken (`Subtitles`, hung in the room in front of the
  student, never stuck to the head). A line with no recording yet shows its subtitle alone for as long as the words
  take, so a game can be written and tested before any voice work is paid for.
- A line plays from where its speaker stands, one at a time; lines queue and never cut each other off.
- Drive lines from the class's shared state (a scene starting, something the class did), so every headset says
  the same thing. Lines that must start at an exact class time, and skipping old lines for a late joiner, are for a
  game to add when it needs them.
- A line meant for one student (the thing they are holding) goes through `Voice.say_once` on that student's
  headset only, and the same words should be written where they can read them.

### Adding lines

1. Write the lines in the game's script doc (`docs/voice-lines.md`), scene by scene: when, who, the words.
2. Give each line an id (lowercase letters, digits and `_`) and call it from the game with its words written out:
   `Guides.say("scientist", "soil_1", "Soil is kind of like a sponge.")`. The game plays it straight away with its
   subtitle and no voice, so it can be tried before anything is recorded.
3. Run `python3 tools/voice_lines.py`. It finds every line in the game and writes the approval page,
   [voice-approval.md](voice-approval.md): every line waiting for approval, who says it, the words, where it is in
   the game, and what recording it would cost.
4. The game's owner reads that page and says in writing which lines are approved. Claude then runs
   `python3 tools/voice_lines.py --approve all --by <name>` (or `--approve id1,id2`). Nothing is recorded before
   that.
5. `python3 tools/make_voices.py --dry-run` shows what would be recorded and about how many ElevenLabs credits it
   uses. ElevenLabs is paid: with the owner's go-ahead, `python3 tools/make_voices.py --yes` records the approved
   lines into `assets/voice/<id>.ogg`. The key is `ELEVENLABS_API_KEY` or `--key-file`, never in the repo.
6. Commit the recordings with `assets/voice/manifest.json`, `lines.json`, `approved.json` and the page.

### The voice files

| File | What | Made by |
| --- | --- | --- |
| `assets/voice/voices.json` | The cast: each speaker's ElevenLabs voice, the model and settings, lines on hold | by hand |
| `assets/voice/lines.json` | Every line in the game | `voice_lines.py` |
| `assets/voice/extra_lines.json` | Lines the game puts together in code, which the tool can't read | by hand |
| `assets/voice/approved.json` | Each approved line's exact words, who approved it and when | `voice_lines.py --approve` |
| `assets/voice/manifest.json` | What each recording says | `make_voices.py` |
| `assets/voice/<id>.ogg` | The recordings | `make_voices.py` |
| `docs/voice-approval.md` | The approval page | `voice_lines.py` |

### Rules the tools keep

- Only approved lines are ever sent, with exactly the approved words and speaker. If a line's words or speaker
  change, it goes back on the approval page.
- Without `--yes`, `make_voices.py` only shows the plan, so it can't spend credits by accident. A line recorded
  before with the same words, voice and settings is skipped, so running it again only pays for new or changed lines.
- If a line's words change after it was recorded, the game stops playing the old recording (it checks the
  manifest) and shows the subtitle alone until the new words are recorded. Nobody hears words that don't match.
- `bash tools/check.sh` fails if a line can't be read (its words aren't written out in quotes), an id is used for
  two different lines, a speaker has no voice, or the list and page weren't brought up to date. A line built in
  code goes in `extra_lines.json`, with `# voice: extra` at the end of the line that says it.
- A new speaker (a shopkeeper, a narrator) goes in `voices.json`'s `cast` with the key the game uses for them;
  `voice_id: null` until they have a voice. Give them a shown name in `Voice.names` too, for the subtitle. A
  speaker whose voice needs another model or settings (a livelier hero on a more expressive model) carries its own
  `"model"` and `"settings"` in `cast`; the rest use the file's.
- Mark a line to keep back for now in `voices.json`'s `hold` (`"id": "why"`).
- No ffmpeg on the computer? `--fetch-to DIR` only downloads the MP3s, and `--from-mp3 DIR` on another computer
  turns them into the game's files.

### Narration off, and a second language

The Play tab's Narration setting turns every recording off for the class; the subtitles still show for as long as
the words take to say. A second language is a `"language"` setting in `game.json`, its words in
`assets/voice/text_<language>.json` and its recordings in `assets/voice/<language>/` (`make_voices.py --language`).
A line with no translation yet is shown and heard in the game's own words. See [class-controls.md](class-controls.md).

Recordings are mono Vorbis at quality 2 (spoken lines) and 3 (sound effects), about half the size of the old quality
4; `tools/size_check.py` warns about anything bigger.

The three guides have a place in `voices.json` with no voice yet: put in the ids of voices from your own ElevenLabs
account ([guide-trio.md](guide-trio.md)).

## Music

- One track per scene, about 2 to 3 minutes, instrumental, calm enough to sit under the voices and loop without a
  gap. A scene with no file is quiet.
- The music player (`Music`) loops the cue's track, crossfades to the next, and dips under the voices by itself.
  Play the scene's cue from the class's state, so every headset plays the same one.
- Tracks can be made in Suno (a paid plan allows using the music in a game that is sold) or by a composer. Write each
  scene's prompt in `docs/music.md`: Instrumental on, and exclude vocals,
  singing, choir, heavy drums, distortion.
- Each track is evened out in loudness (-18 LUFS), its fade-out trimmed, its end blended into its start so it loops,
  and saved as `assets/music/<cue>.ogg` (usually the scene's id).

## Background and effects

- `tools/make_sfx.py` makes sound effects and backgrounds with ElevenLabs from a written list,
  `assets/sfx/plan.json` (a name, the words describing the sound, its length, and whether it loops). Without
  `--yes` it only shows what it would make; ElevenLabs is paid, so the owner says go first. A sound already made
  from the same words is skipped. Each file lands at `assets/sfx/<name>.ogg`, where `Tones` and the game's code find it.
- A headset's small speakers play nothing under about 100 Hz, so the tool takes that out before it sets the loudness (deep
  thumps are silent there and make everything else too quiet). In the plan, `"cue": true` starts a sound at its first
  loud moment so it lands on the action, `"keep": 1.2` keeps only that many seconds, `"loud": true` is for a fright, and `"done": true`
  marks one finished by hand that must never be made again.
- A better recording replaces a made one: put an OGG with the same name in `assets/sfx/`.
- Picking something up and putting it down make a soft sound heard only by that student, so 40 students don't
  make a racket.
- Effects are quiet and short. Background sits around -10 dB on its bus.

- `GameSounds` plays a game's sounds by name, on the bus and with the reach its list gives (`assets/sfx/sounds.json`),
  and is silent where a file is missing. `SceneMusic` fades a scene's track in after the place's own sounds have played
  alone, and rests between plays ([journey.md](journey.md)).

## How far each sound carries (SoundReach)

A class of up to 40 shares one gym, and every headset plays its own sounds. A sound every headset plays once (the
music, the Leader talking to the class) is one sound in each student's ears. A sound that happens all over the room (a
cup breaking, a coin dropping) would reach every student 40 times over, so those only reach the students standing
near them (breaking sounds within 4 to 5 feet, for example).

Every placed sound picks one of four reaches (`SoundReach`, `scripts/foundation/sound_reach.gd`):

| Reach | How far | For |
|---|---|---|
| `PERSONAL` | only the student doing it | feedback on your own action: picking up, putting down, your own progress chime, the soft knock when a classmate is close |
| `NEARBY` | 1.5 m (about 5 feet) | things that happen in the shared world: breaking, splats, coins, plops, a pour |
| `AREA` | 4 m (about one station) | a machine's hum, an animal's call, a station's own spoken line |
| `CLASS` | everyone | the music, each scene's background, the guide trio speaking to the class, a bell everyone must hear |

`NEARBY` and `AREA` sounds play at their own loudness out to half their reach, fade smoothly to nothing at the
edge and stop there. Distance is measured flat across the floor from the student's head. Out of reach costs the
headset nothing: a one-shot is never started and a loop is paused until the student walks back in.

A `PERSONAL` sound must only be played on that student's own headset (from their own hands, `GrabHands.picked`, or
their own progress). A sound made from the shared rules plays on every headset, so it is `NEARBY`, `AREA` or `CLASS`.

```gdscript
Tones.play_at(node, "knock", where, -8.0, SoundReach.PERSONAL)
SoundReach.play(node, stream, where, SoundReach.NEARBY, -5.0)   # a one-shot
SoundReach.hold(my_player, SoundReach.AREA)   # a loop you made yourself; set its volume_db first
SoundReach.heard(where, SoundReach.NEARBY)    # whether this student is in reach (to skip other work too)
```

Pick the smallest reach that makes sense. `tests/test_sound_reach.gd` fails if a placed sound in `scripts/` doesn't
name its reach, or a script makes its own `AudioStreamPlayer3D` without `SoundReach.hold`. A game's own sound helper
takes the reach as its last argument, like `Tones.play_at`, and adds its name to that test's list.

## Keep it kind

No alarms, sirens or sudden loud sounds. The players are children, and a whole class is in one room.
