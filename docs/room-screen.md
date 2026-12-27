# The laptop's screen with a camera in each room

For a game with rooms and walls. The usual second screen ([spectator.md](spectator.md)) looks down on the class or through a student's eyes,
which shows little once there are walls. This one hangs a camera in every room, with a floor plan to pick one on.

## Asking for it

```gdscript
static func make_spectator() -> SpectatorView:      # Game
	RoomScreen.cameras = [
		{"name": "Kitchen", "at": Vector3(1.8, 2.3, -1.8), "to": Vector3(-0.5, 0.8, 0.5), "area": Rect2(-2, -2, 4, 4)},
		{"name": "Hall", "at": Vector3(2.2, 2.3, 1.8), "to": Vector3(4, 0.8, -1), "area": Rect2(2, -2, 3, 4)}]
	return RoomScreen.new()
```

`at` is where the camera hangs, `to` what it looks at, and `area` the room on the floor (its corner and its size, x and z in metres). Hang
cameras under the ceiling and inside the walls. When rooms move, set the list again and call `RoomScreen.again()`.

| Key | What it does |
| --- | --- |
| Left and right arrow | The camera before and after |
| A | Go to the next one by itself, every 8 seconds |
| M | Sound on or off. It starts off, because the laptop usually stands beside the players |
| P | The floor plan. Click a room to look into it |
| N | Night vision, if the game has it (`RoomScreen.night`) |
| X | The teacher's menu |
| H | Hide everything but the picture |
| F, F11, Alt+Enter | Full screen |

`RoomScreen.time_for` returns a big and a small line for the plate at the bottom right: the time left, the score.

## The teacher's menu on it

The screen only watches. Add this setting to `game.json` and its menu works while somebody has set it to Teacher:

```json
{"id": "laptop", "title": "Laptop screen", "everyone": true, "choices": [
  {"id": "watch", "title": "Spectator"}, {"id": "teacher", "title": "Teacher"}]}
```

It has the same pages as the board in a teacher's headset ([teacher-board.md](teacher-board.md)), read as seat 0: a page that does something to
"me" has to cope with nobody being there. The laptop needs a Core Launcher that passes the presses on (0.1.134 or newer).

## Trying it

`tests/test_teacher_board.gd` checks it. With a screen, this saves pictures of it:

```bash
godot --path . -s tests/test_teacher_board.gd -- --pictures=/tmp/pictures
```

Building the laptop programs and sending them up is in [spectator.md](spectator.md).
