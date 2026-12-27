class_name LookPieces
extends RefCounted
## Looks that can go back one at a time, for when new art comes in and nobody is sure of it yet. One word in config/look.cfg says which look a piece has, the old one or the new one, and both stay
## in the game until somebody is sure. Only what is drawn asks this, never a rule.
##
##   LookPieces.add("pictures", ["office", "house"])      in Game.install_world: the looks a piece can have, the usual one first
##   if LookPieces.of("pictures") == "house": ...         where it is built
##
## config/look.cfg:  [look]  pictures="house"             or for one run on a computer:  -- --look=pictures:house,words:signal
##
## "words" is there already: how text boards form as a student walks up to them (BoardReveal).

const FILE := "res://config/look.cfg"
const WORDS := ["sprout", "sparkle", "woodwork", "unroll", "pollen", "flip", "signal"]     # BoardReveal's forms, in its order

static var _choices := {"words": WORDS}
static var _look := {}

static func add(piece: String, choices: Array) -> void:
	_choices[piece] = choices
	_look = {}

static func of(piece: String) -> String:
	if _look.is_empty():
		_read()
	return str(_look.get(piece, ""))

## Whether this piece has its usual look.
static func usual(piece: String) -> bool:
	return of(piece) == str((_choices.get(piece, [""]) as Array)[0])

## For a check or a picture: these pieces like this, the others as in the file.
static func try(look: Dictionary) -> void:
	_read()
	_look.merge(look, true)

## The words in a look file that mean nothing to this game, for a check: a piece nobody added, or a look it can't have.
static func mistakes(path := FILE) -> Array:
	var out := []
	var c := ConfigFile.new()
	if c.load(path) == OK and c.has_section("look"):
		for piece in c.get_section_keys("look"):
			if not str(c.get_value("look", piece)) in _choices.get(piece, []):
				out.append("%s=%s" % [piece, c.get_value("look", piece)])
	return out

static func clear() -> void:
	_choices = {"words": WORDS}
	_look = {}

static func _read() -> void:
	_look = {}
	for piece: String in _choices:
		_look[piece] = str(_choices[piece][0])
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		for piece: String in _choices:
			_pick(piece, str(c.get_value("look", piece, _look[piece])))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			for one in a.trim_prefix("--look=").split(",", false):
				_pick(one.get_slice(":", 0), one.get_slice(":", 1))

static func _pick(piece: String, look: String) -> void:
	if look in _choices.get(piece, []):
		_look[piece] = look
	else:
		push_warning("[look] %s can't be %s: %s" % [piece, look, ", ".join(PackedStringArray(_choices.get(piece, ["no such piece"])))])
