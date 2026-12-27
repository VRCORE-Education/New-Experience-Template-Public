class_name ReadyBoard
extends Node3D
## The board a student gets ready on (ReadyUp): who is ready, one big button, and the countdown. It stands in the room in front of
## them, low, and comes along only when they walk away. It is gone while a round is on, and on a teacher's headset.
##
##   player.add_child(ReadyBoard.new().setup(player))      in Game.install_player
##   board.aside = func(): return ...                      true while they are at something they can try, so it is out of the way

## The words, for a game to change before setup. {n} of {all} are ready; {s} seconds.
static var words := {"title": "Ready to start?", "again": "Play again?", "wait": "You are ready", "counts": "{n} of {all} are ready", "go": "Starting in {s}",
	"ready": "I'm ready", "undo": "Not yet"}

const GAP := 0.018             # between the board and its button

var player: Player
var aside := Callable()
var button: WordButton
var _board: TextBoard
var _stands := StandsAhead.new()
var _shown := 0.0
var _st := {}
var _age := 0.0                # seconds since the state came: the countdown goes on between two of them

func setup(p: Player) -> ReadyBoard:
	player = p
	name = "ReadyBoard"
	return self

func _ready() -> void:
	top_level = true
	visible = false
	_stands.from = 0.5
	_stands.drop = 0.25
	_stands.tilt = 24.0
	_board = TextBoard.board(words.title, _say("counts", 0, 1), "", 0.6)
	_board.no_reveal()
	add_child(_board)
	button = WordButton.make([words.ready, words.undo], 0.6)
	button.rig = player.rig
	button.pressed.connect(func(_hand: int): Net.send_event("ready", {"on": not mine()}))
	add_child(button)
	player.state_changed.connect(_state)
	_state(player.state)

## Whether this student has said they are ready.
func mine() -> bool:
	return (_st.get("ready", []) as Array).any(func(x): return int(x) == player.seat)

func _say(id: String, n: int, all: int, s := 0) -> String:
	return str(words[id]).format({"n": n, "all": all, "s": s})

func _state(st: Dictionary) -> void:
	_st = (st.get("systems", {}) as Dictionary).get("ready", {})
	_age = 0.0
	_write()

func _write() -> void:
	if _st.is_empty():
		return
	var n := (_st.ready as Array).size()
	var left := float(_st.count) - _age
	if float(_st.count) > 0.0:
		_board.set_title(_say("go", n, int(_st.wanted), maxi(ceili(left), 1)))
	else:
		_board.set_title(words.wait if mine() else (words.again if int(_st.round) > 0 else words.title))
	_board.set_body(_say("counts", n, int(_st.wanted)))
	button.show_words(words.undo if mine() else words.ready, mine())
	button.position = Vector3(0, -_board.board_size().y * 0.5 - GAP - button.size.y * 0.5, 0)

func _process(delta: float) -> void:
	_age += delta
	var use: bool = not _st.is_empty() and not bool(_st.on) and player.seat > 0 and not TeacherBoard.showing \
		and not player.seat in (player.state.get("teachers", []) as Array).map(func(x): return int(x)) \
		and not (aside.is_valid() and bool(aside.call()))
	if use and _shown <= 0.0:
		_stands.placed = false
	_shown = move_toward(_shown, 1.0 if use else 0.0, delta / TextStyle.FADE_IN)
	visible = _shown > 0.0
	if not visible:
		return
	_board.fade(_shown)
	button.visible = _shown > 0.5
	button.enabled = use
	if float(_st.count) > 0.0:
		_write()
	var near := false
	for i in player.rig.hands.size():
		near = near or button.far(HandModel.index_finger((player.rig.hands[i] as Node3D).global_transform, i == 0)) < 0.25
	_stands.half = _board.board_size().x * 0.5
	_stands.follow(self, player.rig.head, delta, near)
