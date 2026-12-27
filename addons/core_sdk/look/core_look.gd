class_name CoreLook
extends RefCounted
## A student's look, shared by every VRCore game. Mirrors protocol.Avatar in
## protocol/protocol.go; keep the two in step.
##
## A look is a Dictionary of small menu numbers:
##   {v, build, skin, face, hair, hair_col, hat, cloth, trim}
## Colour fields index the palettes below, so a colour reads the same in every
## game. Shape fields (build, face, hair, hat) index the game's own parts for
## its era; a game with fewer parts wraps with pick(). hat 0 is no hat.
## Nothing else about the student is stored, and the console clears looks after
## the trip.

const VERSION := 1
const BUILDS := 2
const FACES := 8
const HAIRS := 14
const HATS := 11

const SKIN: Array[Color] = [Color("#f1d0b4"), Color("#efc6a5"), Color("#e3b18b"), Color("#d29b72"), Color("#bd845c"),
	Color("#a26b46"), Color("#8a5636"), Color("#704329"), Color("#56321e"), Color("#3f2416")]
## Natural hair colours only: black to blond, plus grey.
const HAIR: Array[Color] = [Color("#1b1410"), Color("#3a2618"), Color("#5a3a22"), Color("#7b5233"), Color("#a0703f"),
	Color("#c99a5b"), Color("#e2c58c"), Color("#9a9590")]
const CLOTH: Array[Color] = [Color("#f1ead8"), Color("#d8c9a3"), Color("#b5543c"), Color("#8e2f2a"), Color("#c98a2e"),
	Color("#6f7d3c"), Color("#3f6b4f"), Color("#3b6e8f"), Color("#2f4a7a"), Color("#5b4a7d"), Color("#7a5a3a"), Color("#4a4a48")]

## How many choices each field has, in the order the mirror shows them.
static func counts() -> Dictionary:
	return {"build": BUILDS, "skin": SKIN.size(), "face": FACES, "hair": HAIRS, "hair_col": HAIR.size(),
		"hat": HATS, "cloth": CLOTH.size(), "trim": CLOTH.size()}


static func random(rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var out := {"v": VERSION}
	var c := counts()
	for k in c:
		out[k] = rng.randi_range(0, c[k] - 1)
	return out


static func is_valid(look: Dictionary) -> bool:
	if int(look.get("v", 0)) != VERSION:
		return false
	var c := counts()
	for k in c:
		if not look.has(k):
			return false
		var v := int(look[k])
		if v < 0 or v >= c[k]:
			return false
	return true


## Cleans a look from JSON (numbers arrive as floats) into ints.
static func normalise(look: Dictionary) -> Dictionary:
	var out := {"v": int(look.get("v", 0))}
	for k in counts():
		out[k] = int(look.get(k, 0))
	return out


## The four colours a recolour shader needs.
static func colours(look: Dictionary) -> Dictionary:
	return {"skin": SKIN[int(look.skin) % SKIN.size()], "hair": HAIR[int(look.hair_col) % HAIR.size()],
		"cloth": CLOTH[int(look.cloth) % CLOTH.size()], "trim": CLOTH[int(look.trim) % CLOTH.size()]}


const SHADER := preload("res://addons/core_sdk/look/core_look.gdshader")

## A recolour material for one character: the game's atlas plus a mask texture
## that marks skin (R), hair (G), clothing (B) and trim (A) on the same UVs.
## One material per character, so it costs no extra draw calls (skinned meshes
## are drawn one by one anyway). Call apply() again when the look changes.
static func material(albedo: Texture2D, mask: Texture2D, look: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_tex", albedo)
	m.set_shader_parameter("mask_tex", mask)
	apply(m, look)
	return m


static func apply(m: ShaderMaterial, look: Dictionary) -> void:
	var c := colours(look)
	m.set_shader_parameter("skin_color", c.skin)
	m.set_shader_parameter("hair_color", c.hair)
	m.set_shader_parameter("cloth_color", c.cloth)
	m.set_shader_parameter("trim_color", c.trim)


## Maps a shape field onto a game's own list of n parts (n may be smaller than
## the shared count). For hats, pass the number of hats excluding "none";
## the result is -1 for no hat.
static func pick(look: Dictionary, field: String, n: int) -> int:
	var v := int(look.get(field, 0))
	if field == "hat":
		return -1 if v == 0 or n <= 0 else (v - 1) % n
	return v % max(n, 1)
