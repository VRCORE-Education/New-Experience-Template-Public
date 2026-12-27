# Building blocks a game can ask for

Pieces made for any game. Each one is off or
unused until a game asks for it, so a new game that wants none of them looks and plays as before.

| Block | Ask for it with | Try or test it |
| --- | --- | --- |
| [Things you wear](#things-you-wear) | `GrabSystem.wear` | `tests/test_carry.gd` |
| [Heavy things for both hands](#heavy-things-for-both-hands) | `Grabbable.two_hands` | `tests/test_carry.gd` |
| [Pointing that everyone sees](#pointing-that-everyone-sees) | `Grabbable.aims` | `tests/test_carry.gd` |
| [Characters whose arms follow the player](#characters-whose-arms-follow-the-player) | `AvatarReach` | `tests/test_in_view.gd` |
| [Looks that can go back](#looks-that-can-go-back) | `config/look.cfg`, `LookPieces.add` | `-- --look=words:signal` |
| [Walls that captions keep out of](#walls-that-captions-keep-out-of) | `WallLines.use` | `tests/test_in_view.gd` |
| [Buttons that fit their words](#buttons-that-fit-their-words) | `WordButton.make` | `tests/test_rounds.gd` |
| [Players and a time limit](#players-and-a-time-limit) | `PlaySettings`, two settings in `game.json` | `tests/test_rounds.gd` |
| [Getting ready together](#getting-ready-together) | `ReadyUp`, `ReadyBoard` | `tests/test_rounds.gd` |
| [One plan, several sizes of floor](#one-plan-several-sizes-of-floor) | `FloorPlan`, `FloorSystem`, `FloorSwap` | `tests/test_rounds.gd` |
| Many still pieces joined into a few | `JoinStill.join`, [frame-rate.md](frame-rate.md#many-still-pieces-join-them) | `tests/test_join_still.gd` |
| A teacher's board with pages and numbers | `TeacherBoard`, [teacher-board.md](teacher-board.md) | `tests/test_teacher_board.gd` |
| A laptop screen with a camera in each room | `RoomScreen`, [room-screen.md](room-screen.md) | `tests/test_teacher_board.gd` |

## Things you wear

A mask, a hat, goggles. The game's shared rules decide when it goes on, so the whole class agrees and nobody can take it off someone.

```gdscript
# in a SimSystem, when a student's headset says they held it to their face:
var grab := sim.system("grab") as GrabSystem
grab.wear(seat, "goggles")          # true: it is on, and that hand is free
grab.take_off(seat, 1)              # into the right hand if that is empty, else back where it was found (-1: always back)
```

On the student's own headset, `GrabHands.give_up(hand)` lets it leave the hand without falling (the game then places it on the
face), and `GrabHands.take(thing, hand)` puts it back. On everyone else's it follows the wearer's head by itself, and
`Grabbable.worn` says so. In the class's state a worn thing is `held[id] = [seat, hand, true]`, so a game that reads `held` should
look for that third entry. For a hat that is only a look and never a rule, use `Classmates.wear` as before. A game's own bodies can
say where their face is with `wear_at()`.

## Heavy things for both hands

`thing.two_hands = true`. Both hands have to be on it and closed. It then goes between them, always upright, its long side from one hand
to the other, and it comes down when either hand opens or slips off. One hand alone feels a buzz and nothing lifts.
`GrabHands.busy(hand)` says whether a hand holds or helps to hold something. Keep heavy things at waist height or lower, where a child can
reach both sides.

## Pointing that everyone sees

`thing.aims = true` for a flashlight, a pointer or a hose: it points along its own -Z. Classmates then see it turn the way it is
really pointed. Without this, others see only where a hand is, never how it is turned. `thing.from_hand` moves it in a classmate's
hand if its origin isn't where the hand goes, and `thing.hand_turn` tips the drawn hand round something held along the hand.
`p.aim` in `Net.snapshot_received` is the direction itself, for a light or a beam.

Every headset, and the laptop, must be on the same version of the game: this made their messages three bytes longer.

## Characters whose arms follow the player

For a game with its own characters on a rigged body in place of the stand-in kids (`Classmates.body_for` and `make_body`,
[adding-your-art.md](adding-your-art.md)). `AvatarReach` turns the character's head with the player's and bends each arm to the player's real hand, after the idle or
walk animation has moved the body.

```gdscript
var reach := AvatarReach.new()
skeleton.add_child(reach)
# each frame, in the body's own follow(head, hq, lh, rh, stand, dt), after the body has been placed:
reach.follow(transform * skeleton.transform, hq, lh, rh)
```

## Looks that can go back

When the owner isn't sure of a new look, keep the old one and let one word choose, instead of deleting it.

```gdscript
LookPieces.add("pictures", ["photos", "posters"])     # Game.install_world: the usual look first
if LookPieces.of("pictures") == "posters": ...         # where it is built
```

`config/look.cfg` then takes `pictures="posters"`, and a build has the old look back. On a computer, `-- --look=pictures:posters`
tries it without changing the file. Only what is drawn may ask, never a rule. `tests/test_in_view.gd` fails if the file holds a word
the game doesn't know.

One piece is there from the start: `words`, how text on boards appears as a student walks up. `sprout` is the usual one. With `signal`,
grey static comes over the board and the letters jump about until they fall into place.

## Walls that captions keep out of

A game with walls says where they are once, in `Game.install_world`:

```gdscript
WallLines.use([[Vector2(-3, 0), Vector2(1, 0)], [Vector2(2, 0), Vector2(3, 0)]], [Rect2(1.0, 3.0, 0.8, 0.4)])
```

Each wall is a line on the floor from one end to the other (x and z, metres), then boxes for what stands out into a room. A caption with a
wall in its way comes nearer and smaller, so it looks the same size and is never inside the wall. The teacher's board uses the same list.
When walls or rooms change during play, call it again.

## Buttons that fit their words

```gdscript
var b := WordButton.make(["I'm ready", "Not yet"], 0.6)     # every wording it can have, and how far away it is read (metres)
b.rig = player.rig                                          # either index finger presses it
b.pressed.connect(func(hand): ...)
b.show_words("Not yet", true)                               # what it says now, and whether it is lit
```

It takes the size of its longest words and keeps it, so a finger always finds it in the same place.

## Players and a time limit

Two settings for the Play tab, so a game doesn't always need a teacher and a booked group ends on time. Put these in `game.json` under
`"settings"`, with as many players and as many times as the game needs:

```json
{"id": "players", "title": "Number of players", "everyone": true, "top": true, "choices": [
  {"id": "auto", "title": "Automatic"}, {"id": "p1", "title": "1"}, {"id": "p2", "title": "2"},
  {"id": "p3", "title": "3"}, {"id": "p4", "title": "4"}]},
{"id": "time_limit", "title": "Time limit", "everyone": true, "top": true, "choices": [
  {"id": "off", "title": "Unlimited"}, {"id": "m30", "title": "30 minutes"}, {"id": "m45", "title": "45 minutes"},
  {"id": "m60", "title": "60 minutes"}]}
```

```gdscript
var settings := sim.add_system("settings", PlaySettings.new()) as PlaySettings     # Game.install_sim
settings.time_up.connect(func(): ...)     # end the round and say goodbye, instead of being cut off
settings.ending_s = 30.0                  # if that takes half a minute, it comes half a minute early
settings.expected()                       # how many players the game is for
```

Automatic comes first, and no limit is shorter than half an hour (`tests/test_game_json.gd` checks both).

## Getting ready together

Students can play with everything while they wait. When all who are here have pressed "I'm ready", five seconds are counted down, everything
goes back to its place, and the round starts.

```gdscript
# Game.install_sim
var ready_up := sim.add_system("ready", ReadyUp.new()) as ReadyUp
ready_up.settings = settings                      # wait for the number of players on the Play tab (leave out: whoever is here)
settings.counts = ready_up.playing                # the time limit runs only during rounds
# Game.install_player
player.add_child(ReadyBoard.new().setup(player))
```

A rule asks `ready_up.playing()`, and says `ready_up.finish("won")` when the round is over. **Every system's `reset()` has to put back
all it keeps**, because that is what a new round starts from. What a facilitator chose must not go: such a system says `stays = true`
(`PlaySettings`, `TeacherNumbers` and `FloorSystem` do). Two buttons can go in `game.json` under `"actions"`: `start_now` starts without waiting
and `back_to_lobby` ends the round. Nothing starts with no headset in the game. Simulated students get ready by themselves.

## One plan, several sizes of floor

For a game with rooms that has to fit other floors. Every place is written once, for the first floor, and passed through
`FloorPlan.put()`. What stands beside a wall stays as far beside it, and only the middle of a room is stretched.

```gdscript
static func floors() -> void:             # called at the start of both install_world and install_sim
	FloorPlan.first = "12x18"
	FloorPlan.add("6x6", {"x": [[-6, -3], [0.5, 0.25], [6, 3]], "z": [[-9, -3], [9, 3]],
		"moved": {Vector2(2, 1): Vector2(1.2, 2)}})     # walls: where each is there, and here. moved: places set by hand

table.position = FloorPlan.put(Vector3(2, 0, 1))
```

```gdscript
var floor_of := sim.add_system("floor", FloorSystem.new()) as FloorSystem     # Game.install_sim
floor_of.busy = ready_up.playing                                              # the walls never move during a round
main.add_child(FloorSwap.new().setup(main, func(): Game.build_rooms(main)))   # Game.install_world: takes the old rooms away, builds the new
```

The setting in `game.json` takes the place of `play_area`, and its ids are the ones given to `FloorPlan`:

```json
{"id": "floor", "title": "Floor size", "everyone": true, "top": true, "choices": [
  {"id": "12x18", "title": "12 x 18 m"}, {"id": "6x6", "title": "6 x 6 m"}]}
```

Each size is also the play area it is (`PlayArea`: throws, guides, simulated students, maps). `6x6`, `9x9` and `12x18` are known by
name; another name gives its own, `"area": "small"`. Look at every room on every size, because a few places always land badly. Those go in `moved`. A game that uses `WallLines` or
`RoomScreen.cameras` sets them again in the same function that builds the rooms.
