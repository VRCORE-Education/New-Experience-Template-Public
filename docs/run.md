# Running and testing New Experience

How to try the game on a laptop without a headset, what every key does, and how to run the tests.
Setting up a PC: [install-windows.md](install-windows.md). Headsets and Core Launcher builds: [headsets.md](headsets.md).

`$GODOTU` below is the Godot 4.7.2 program (on a cloud machine or a Mac with it on the path, just `godot`).

## Play on a laptop

```bash
"$GODOTU" --headless --path . --import                       # once per fresh checkout, and after new art arrives
"$GODOTU" --path . -- --role=local --bots=12                 # play and host in one window, with 12 simulated classmates
"$GODOTU" --path .                                           # the facilitator laptop: panel, map, camera on the gym
"$GODOTU" --path . -- --role=player --server=127.0.0.1 --device=b   # a second player against a running laptop
```

### Flags (after `--`)

| Flag | What |
| --- | --- |
| `--role=local / server / player` | both in one window / the facilitator laptop / a second player |
| `--server=IP`, `--port=N` | the laptop to join (laptop path only; it is found on the Wi-Fi by itself otherwise) |
| `--scene=lobby / play` | the first scene, by its id in game.json |
| `--space=gym / room` | the whole gym, or a home test room standing on one fixed part of it |
| `--play-area=large / medium / small` | the floor to start on (12 x 18 m, 9 x 9 m, 6 x 6 m) instead of the game's own |
| `--room-at=X,Z` | where that home room's centre stands on the gym (metres; it never moves during a test) |
| `--room=auto / garage / living / small` | which home test room |
| `--bots=N` | simulated students on the laptop |
| `--device=SUFFIX` | a second player on the same computer gets its own id |
| `--shot=PATH --pos=x,y,z,tx,ty,tz` | save a screenshot from there a few seconds in, then quit |
| `--quit-after=SECONDS` | quit (tests) |
| `--core-controls=avatar_ui:show` | try the Avatar UI (a Core SDK flag) |

The Core SDK has more `--core-...` test flags (first person, no perf panel, and so on): see the Core SDK's
`docs/developers/10-testing.md` and `docs/desktop-test-mode.md`.

## Controls

### Your body (the Core SDK's desktop test mode)

| Key | |
| --- | --- |
| WASD (Shift: hurry) | walk: physical walking, as in the gym |
| mouse, arrow keys | look |
| left click | right trigger |
| right click | right grip: pick up a block in reach of the right hand, let go to drop it |
| E / Q | left trigger / left grip |
| C | crouch (child height) |
| V | first / third person |
| Tab | the headset's predicted frame rate |
| Esc | free the mouse |

### The laptop's facilitator panel

Top left, from the foundation: scenes, pause, restart, bots, graphics, every seat. H hides it; 1, 2 and 3 move the
laptop's camera (above the gym, from the back wall, from the side). Under Core Launcher the Play tab on the console
does this job instead.

### On a headset

| | |
| --- | --- |
| either grip | pick up what that hand touches (it glows when in reach); open the hand to let go |
| B or Y | fps and graphics level on the wrist |

## Tests

```bash
GODOTU="$GODOTU" bash tools/check.sh
```

One PASS or FAIL line per test (logs in `build/check/`): the Sim's determinism (`test_sim`), the game's own
systems and picking up (`test_game`), alignment maths, the room check, network packing, `game.json`'s rules,
the headsets' export settings, the Avatar UI's touch keyboard, the safety glow, and short runs of the whole game and
of a simulated Core Launcher student.

## Proving a class agreed

Every headset writes a digest of the shared rules to its session file. After a test class:

```bash
node tools/sync_report.js <folder of session files>
```
