# Voice lines: what needs approval

Made by `python3 tools/voice_lines.py` from the game's own files, so it always matches what students see
and hear. Don't edit it by hand: change the lines in the game, then run the tool again.

Nothing is recorded until the game's owner approves it. To approve, write in the game's thread which
lines are approved ("all of them", or their ids). Claude then runs
`python3 tools/voice_lines.py --approve all --by <name>`. A line whose words change comes back here.

## Summary

| | Lines | Characters |
| --- | ---: | ---: |
| Waiting for approval | 2 | 112 |
| Recorded, but the words changed (needs approval again) | 0 | 0 |
| Approved, not recorded yet | 0 | 0 |
| On hold (`hold` in voices.json) | 0 | 0 |
| Recorded | 0 | 0 |
| **Every line** | **2** | **112** |

Recording everything that isn't recorded yet would use about **112 ElevenLabs credits** (about 1 per character with `eleven_multilingual_v2`). ElevenLabs is a paid service: recording needs the owner's go-ahead as well as approved lines.

## Waiting for approval

Read each line as the character would say it.

| Id | Who | Words | In the game |
| --- | --- | --- | --- |
| `starter_welcome` | The Leader | Welcome, explorers. Every block on those tables belongs in the basket. | scripts/game/starter_example.gd:119 |
| `starter_how` | The Builder | Grab a block, walk it over and drop it in! | scripts/game/starter_example.gd:120 |

## Recorded, but the words changed

None.

## Approved, not recorded yet

None.

## On hold

None.

## Recorded

None.
