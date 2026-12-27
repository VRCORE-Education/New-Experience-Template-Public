class_name TextStyle
extends RefCounted
## This experience's text style, read once from config/text_style.cfg: the colours, sizes, fonts and timings every
## word a student sees is built from. TextBoard (boards, signs, speech, prompts, tags), Subtitles, NameTags and the
## watch all take their look from here, so an experience changes its look in one file and never in a scene.
##
## The rules behind the values are the experience's own text guidelines, docs/text-guidelines.md, which every
## experience writes before it builds its scenes (docs/new-game.md). The template's values are the default, from the
## VRCORE Experience Text Guidelines 1.0 (November 2026). A value missing from the file falls back to that default.
##
## Read only by path (no autoloads), so tests can load it. tests/test_text_style.gd checks the file is complete and
## that every pair of colours meant to be read together is readable (at least 4.5 to 1).

const PATH := "res://config/text_style.cfg"
const GAME_JSON := "res://game.json"

static var _cfg := _load()

static var NAME: String = _s("guideline", "name", "Starter Board")
static var APPROVED: String = _s("guideline", "approved", "")

static var FACE: Color = _c("face", "#FBF4E6")
static var FRAME: Color = _c("frame", "#7A4E2D")
static var INK: Color = _c("ink", "#232329")
static var MUTED: Color = _c("muted", "#5F6470")
static var ACCENT: Color = _accent()
static var ACCENT_INK: Color = _c("accent_ink", "#8A5A12")
static var SLOT: Color = _c("slot", "#C9B79A")
static var DONE: Color = _c("done", "#4FB286")
static var PAINT_ON_DARK: Color = _c("paint_on_dark", "#FBF4E6")
static var PAINT_ON_LIGHT: Color = _c("paint_on_light", "#232329")

static var SIGN_DEG: float = _f("size", "sign_deg", 2.5)
static var TITLE_DEG: float = _f("size", "title_deg", 1.8)
static var BODY_DEG: float = _f("size", "body_deg", 1.2)
static var EYEBROW_DEG: float = _f("size", "eyebrow_deg", 1.0)
static var MIN_DEG: float = _f("size", "min_deg", 0.8)
static var FLOATING_CHARS: int = int(_f("size", "floating_chars", 32))
static var BOARD_CHARS: int = int(_f("size", "board_chars", 45))

static var BOLD: String = _s("type", "bold", "res://assets/fonts/Outfit-Bold.ttf")
static var MEDIUM: String = _s("type", "medium", "res://assets/fonts/Outfit-Medium.ttf")
static var EYEBROW_SPACING: float = _f("type", "eyebrow_spacing", 0.12)
static var SIGN_SPACING: float = _f("type", "sign_spacing", 0.08)

static var FADE_IN: float = maxf(_f("timing", "fade_in", 0.35), 0.35)     # never shorter than 0.35 s
static var FADE_OUT: float = maxf(_f("timing", "fade_out", 0.45), 0.35)
static var SPEECH_HOLD: float = _f("timing", "speech_hold", 2.0)

## Every colour the file sets, by its key (for tests and the guideline check).
static func colours() -> Dictionary:
	return {"face": FACE, "frame": FRAME, "ink": INK, "muted": MUTED, "accent": ACCENT, "accent_ink": ACCENT_INK,
		"slot": SLOT, "done": DONE, "paint_on_dark": PAINT_ON_DARK, "paint_on_light": PAINT_ON_LIGHT}

## How readable `a` is on `b` (WCAG contrast ratio, 1 to 21). Words need 4.5 or more.
static func contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

static func _lum(c: Color) -> float:
	var ch := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * ch.call(c.r) + 0.7152 * ch.call(c.g) + 0.0722 * ch.call(c.b)

static func _load() -> ConfigFile:
	var cf := ConfigFile.new()
	if FileAccess.file_exists(PATH):
		cf.load(PATH)
	return cf

static func _s(section: String, key: String, def: String) -> String:
	return str(_cfg.get_value(section, key, def))

static func _f(section: String, key: String, def: float) -> float:
	return float(_cfg.get_value(section, key, def))

static func _c(key: String, def: String) -> Color:
	var v := str(_cfg.get_value("look", key, def)).strip_edges()
	return Color.html(v) if Color.html_is_valid(v) else Color.html(def)

## The accent: the file's, or game.json's theme accent when the file leaves it empty (one accent per experience).
static func _accent() -> Color:
	var v := str(_cfg.get_value("look", "accent", "")).strip_edges()
	if v == "" and FileAccess.file_exists(GAME_JSON):
		var g: Variant = JSON.parse_string(FileAccess.get_file_as_string(GAME_JSON))
		if g is Dictionary and (g as Dictionary).get("theme") is Dictionary:
			v = str(((g as Dictionary)["theme"] as Dictionary).get("accent", ""))
	return Color.html(v) if Color.html_is_valid(v) else Color("e9b44c")
