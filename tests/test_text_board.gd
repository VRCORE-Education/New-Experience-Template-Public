extends SceneTree
## godot --headless --path . -s tests/test_text_board.gd
## The experience's text style in the world (TextBoard, docs/text-guidelines.md): every kind of text builds with a
## face to read, a new title refits the board, fading reaches every part, the subtitles and the starter sign use it,
## and no word on a board has an outline.

const BOARD := "res://scripts/foundation/text_board.gd"
const SUBS := "res://scripts/foundation/subtitles.gd"

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)

func _labels(n: Node, out: Array) -> Array:
	for c in n.get_children():
		if c is Label3D:
			out.append(c)
		_labels(c, out)
	return out

func _run() -> void:
	var tb: GDScript = load(BOARD)
	var kinds := {
		"prompt": tb.prompt("Line up with your class", "Stay where you are"),
		"tag": tb.tag("Sam R."),
		"speech": tb.speech("The Leader", "Morning, everyone."),
		"caption": tb.caption("The Scientist", "Think of it like a recipe."),
		"how_to": tb.how_to("Bring a block here", "Carry one from the table"),
		"board": tb.board("The plan", "One idea per line", "Station 1"),
		"place_sign": tb.place_sign("The workshop"),
		"signpost": tb.signpost("Station 2"),
		"floor_paint": tb.floor_paint("FRONT", "", 3.0, false),
		"scoreboard": tb.scoreboard("Blocks", [["Red", "12"], ["Blue", "4"]], "Keep going"),
		"counter": tb.counter("Blocks: 3"),
	}
	for k: String in kinds:
		var b: Node3D = kinds[k]
		root.add_child(b)
		var size: Vector2 = b.board_size()
		_check(size.x > 0.0 and size.y > 0.0, k + " has a face to read")
		for l: Label3D in _labels(b, []):
			_check(l.outline_size == 0, k + ": words have no outline")
			_check(not l.shaded, k + ": words are unshaded")
	var sign: Node3D = kinds["place_sign"]
	var before: Vector2 = sign.board_size()
	sign.set_title("The workshop and the yard")
	_check(sign.board_size().y > before.y, "a longer title goes onto a second line")
	_check(tb.short_lines("Ants' nest") == "Ants' nest", "three words or fewer stay on one line")
	# boards in the world form as a student walks up (BoardReveal); prompts show when needed
	var near_tag: Node3D = tb.tag("Ants' nest")
	_check(near_tag.get_children().any(func(c: Node) -> bool: return c.get_class() == "Node" and c.has_method("settle_all")), "a label forms as a student walks up")
	var p2: Node3D = tb.prompt("Line up")
	_check(not p2.get_children().any(func(c: Node) -> bool: return c.has_method("settle_all")), "a prompt is shown when needed, not by distance")
	near_tag.no_reveal()
	_check(not near_tag.get_children().any(func(c: Node) -> bool: return c.has_method("settle_all") and not c.is_queued_for_deletion()), "no_reveal keeps a board always there")
	near_tag.free()
	p2.free()
	# Bad signal: static, then jumbled letters, then exactly the words that were there
	var reveal: GDScript = load("res://scripts/foundation/board_reveal.gd")
	var usual: int = reveal.usual
	reveal.usual = reveal.FORM_SIGNAL
	var bad: Node3D = tb.how_to("Water table", "Fill the jug.\nCarry it with both hands.")
	reveal.usual = usual
	root.add_child(bad)
	var words := _labels(bad, []).map(func(l: Label3D) -> Array: return [l.text, l.position, l.width])
	var r: Node = bad.get_children().filter(func(c: Node) -> bool: return c.has_method("settle_all"))[0]
	r.play(true)
	var jumbled := false
	var hidden := true
	for i in 45:
		r._process(1.0 / 30.0)
		if i == 5:
			hidden = _labels(bad, []).all(func(l: Label3D) -> bool: return l.modulate.a == 0.0)
		jumbled = jumbled or _labels(bad, [])[0].text != "Water table"
	_check(hidden and jumbled, "the words wait for the static, and come out of it jumbled")
	_check(_labels(bad, []).map(func(l: Label3D) -> Array: return [l.text, l.position, l.width]) == words, "then every letter is in its place")
	_check(r.t == 1.0 and not r._cover.visible and _labels(bad, []).all(func(l: Label3D) -> bool: return l.modulate.a == 1.0), "and the static is gone")
	r.play(false)
	for i in 8:
		r._process(1.0 / 30.0)
	_check(r.t > 0.0 and r.t < 1.0 and _labels(bad, [])[0].text == "Water table", "it fades away with its words whole")
	r._process(1.0)
	_check(r.t == 0.0, "and is gone")
	bad.free()
	for t: String in ["Plant a seed in each hole", "Firefly Echo: watch them blink, then touch them in order"]:
		var lines: PackedStringArray = tb.short_lines(t).split("\n")
		_check(lines.size() >= 2, "a long label goes onto two or more lines")
		_check(" ".join(lines) == t, "wrapping keeps every word")
		for ln in lines:
			_check(ln.split(" ").size() <= 4, "no wrapped line is longer than four words")
	var score: Node3D = kinds["scoreboard"]
	score.set_value(0, "13")
	score.set_done(true)
	(kinds["prompt"] as Node3D).fade(0.5)
	for l: Label3D in _labels(kinds["prompt"], []):
		_check(is_equal_approx(l.modulate.a, 0.5), "fading reaches the words")
	var plate: MeshInstance3D = tb.plate(Vector2(0.1, 0.03))
	_check(plate != null and plate.mesh != null, "the watch plate builds")
	plate.free()
	# the subtitles are a caption board, with the speaker in the eyebrow
	var subs: Node3D = load(SUBS).new()
	root.add_child(subs)
	subs.call("show_line", "The Builder", "Grab a block.", 2.0)
	var board: Node = subs.get("_board")
	_check(board != null and str(board.get("eyebrow_text")) == "The Builder" and str(board.get("body_text")) == "Grab a block.", "a subtitle is a caption board with the speaker in the eyebrow")
	subs.queue_free()
	for k: String in kinds:
		(kinds[k] as Node).queue_free()
	print("test_text_board: ", "PASS" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails else 0)
