# Writing for the three guides

Three guides can stand beside the class in every scene and speak to it. Each has one job in the conversation, so a class
soon knows who to listen to for what. Give them names, looks and voices of your own: in this template they are only the
Leader, the Scientist and the Builder. A game without guides sets `GUIDES := false` in `scripts/game/game.gd`.

| | The Leader | The Scientist | The Builder |
| --- | --- | --- | --- |
| Science strand (NGSS) | Crosscutting Concepts | Disciplinary Core Ideas | Science and Engineering Practices |
| Role | The big picture | The explainer | The hands-on one |
| Does | Frames the task, notices patterns, asks the big question, sums up, decides | Explains what is going on, with context first and an analogy at the student's level | Proposes the hands-on step, shows how, talks while doing |
| Sounds like | Calm, short plain sentences. "So what we're seeing is..." | Warm and curious. "It's kind of like..." | Quick and playful. "Let's try it!" |

## How a conversation goes

1. **The Leader frames it**: the situation, or a big-picture question. They don't give the facts themselves.
2. **The Scientist explains**: the facts, with an analogy where it helps, and corrects mistakes gently.
3. **The Builder proposes the action**: anything carried, counted, built or tried.
4. **The Leader sums up** and moves the class on, linking what was explained to what the students just did.

## Rules for every line

- Short. Most lines are one or two sentences, under about 8 seconds spoken.
- Every line has a subtitle with exactly the words spoken.
- Strict accuracy: check every fact before it goes in.
- Children are listening: no alarm, morbid moments softened, nothing that makes a child feel they failed.
- The guides stand outside the play area, so nobody walks into one.
- The game's owner approves lines on the approval page (`docs/voice-approval.md`, made by `tools/voice_lines.py`) before
  any are recorded. ElevenLabs is paid.

## In the game

`Guides` (`scripts/foundation/guides.gd`) puts the three just past the front wall, facing the class:

```
Guides.say("leader", "welcome", "Welcome, explorers.")       # their voice and subtitle, and they talk while it plays
Guides.play("builder", "wave_both")                          # a gesture: wave, point, nod, thumbs up, clap, cheer
Guides.stand("scientist", Vector3(-7.5, 0, 2), 90.0)         # somewhere else outside the play area, facing that way
Guides.home()                                                # all three back on their spots
```

A spot on the play floor is refused. Drive them from the class's state so every headset shows the same moment.

Their models: [adding-your-art.md](adding-your-art.md). Their voices: put the id of a voice from your ElevenLabs account
beside each in `assets/voice/voices.json` ([voices-music-sound.md](voices-music-sound.md)).
