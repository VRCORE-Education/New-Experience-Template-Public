extends SceneTree
## godot --headless --path . -s tests/test_text_style.gd
## The experience's text style file (config/text_style.cfg, read by TextStyle) is complete and readable: every value
## the text code needs is set, every pair of colours meant to be read together reaches 4.5 to 1, no word colour is
## alarm red, sizes never drop below the smallest readable angle, and fades are at least 0.35 s.

const STYLE := "res://scripts/foundation/text_style.gd"
const CFG := "res://config/text_style.cfg"

var _fails := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: " + what)

func _red(c: Color) -> bool:   # a strong, saturated red (alarm red); warm browns and ambers are fine
	return c.s > 0.6 and c.v > 0.5 and (c.h < 0.03 or c.h > 0.95)

func _run() -> void:
	var cf := ConfigFile.new()
	_check(cf.load(CFG) == OK, "config/text_style.cfg loads")
	for key in ["face", "frame", "ink", "muted", "accent", "accent_ink", "slot", "done", "paint_on_dark", "paint_on_light"]:
		_check(cf.has_section_key("look", key), "[look] sets " + key)
	for key in ["sign_deg", "title_deg", "body_deg", "eyebrow_deg", "min_deg", "floating_chars", "board_chars"]:
		_check(cf.has_section_key("size", key), "[size] sets " + key)
	_check(str(cf.get_value("guideline", "name", "")) != "", "the style has a name")
	var ts: GDScript = load(STYLE)
	var c: Dictionary = ts.colours()
	var pairs := [["ink", "face", "words on a board"], ["muted", "face", "second lines"],
		["accent_ink", "face", "eyebrows and values"], ["paint_on_dark", "frame", "floor paint on dark ground"],
		["ink", "accent", "words on a chosen button"]]
	for p: Array in pairs:
		var r: float = ts.contrast(c[p[0]], c[p[1]])
		_check(r >= 4.5, "%s (%s on %s) reads at %.1f to 1, needs 4.5" % [p[2], p[0], p[1], r])
	for key in ["ink", "muted", "accent_ink", "done", "accent"]:
		_check(not _red(c[key]), key + " is not alarm red")
	var face: Color = c["face"]
	_check(face.a > 0.99, "the face is opaque")
	var degs := [ts.get("SIGN_DEG"), ts.get("TITLE_DEG"), ts.get("BODY_DEG"), ts.get("EYEBROW_DEG")]
	for d: float in degs:
		_check(d >= float(ts.get("MIN_DEG")) and float(ts.get("MIN_DEG")) >= 0.65, "every size is at least the smallest readable angle")
	_check(float(ts.get("FADE_IN")) >= 0.35 and float(ts.get("FADE_OUT")) >= 0.35, "fades are at least 0.35 s")
	for path: String in [ts.get("BOLD"), ts.get("MEDIUM")]:
		_check(ResourceLoader.exists(path), "the font is in the game: " + path)
	print("test_text_style: ", "PASS" if _fails == 0 else "FAILED (%d)" % _fails)
	quit(1 if _fails else 0)
