# The teacher's board

A bigger menu for a teacher's headset, for a game with controls of its own: a board with pages that stands in front of the teacher. A
whole game can be tuned with it from inside the headset. The template's small hand menu
(`TeacherMenu`, [class-controls.md](class-controls.md)) stays the usual one.

**To open it:** make a headset a teacher on the Play tab ("Teacher headset"), then press X on the left controller. Touch a button with the
right index finger, or point the right controller at it and pull the trigger. X closes it.

## Asking for it

```gdscript
static func make_teacher_menu() -> TeacherMenu:      # Game
	TeacherBoard.add_page("Round", _round_page)
	return TeacherBoard.new()
```

A page is worked out from the class's state, and gives rows of buttons:

```gdscript
static func _round_page(st: Dictionary, look: Dictionary, seat: int) -> Array:
	var on: bool = st.systems.ready.on
	return [
		["This round", [["End it", {"ask": "round", "do": "end"}, false, "" if on else "Start a round first"]]],
		["Rounds played", [[str(st.systems.ready.round), {}]]]]
```

Each row is the words on the left and its buttons. Each button is its words, what it sends, whether it is lit, and why it can't work now
(empty when it can; the board says it when the button is pressed). A button that sends `{}` is only something to read.
`{"ui": {"who": "red"}}` changes only what this board remembers, and comes back in `look`.

What a button sends is heard by the shared rules on every headset at once, and only from a teacher:

```gdscript
func on_teacher(_seat: int, data: Dictionary) -> void:      # in any SimSystem
	if data.get("ask") == "round" and data.get("do") == "end":
		finish("stopped")
```

`TeacherBoard.title_for` says the line at the top, and `TeacherBoard.hide_when` takes the board out of sight for a moment. Pages must work
with only the state, never a node of the game, because the laptop's screen shows the same ones ([room-screen.md](room-screen.md)).
There is always a "Class" page: pause, chime, and the scene's own buttons.

## Numbers to try out

```gdscript
static func numbers() -> void:       # called from both install_world and install_sim
	TeacherNumbers.add("round_s", "Each round, seconds", 120.0, 10.0, 30.0, 600.0)     # own number, one press, least, most

sim.add_system("numbers", TeacherNumbers.new())
(sim.system("numbers") as TeacherNumbers).value("round_s")      # in a rule
```

The board then has a "Numbers" page with minus, plus and Usual for each, and "Back to normal" for all. A change lasts from round to
round. Put every number that decides how hard or how long something is here from the first day: a number that can be changed while
people play is settled in one session, and one that needs a new build takes a day.

## Rules for a page

- Every button works at once, or says why it can't. `tests/test_teacher_board.gd` presses each one: do the same for the game's pages.
- "Off" means off until somebody turns it on, whatever else happens.
- A new state or number in the game goes on a page in the same change.
