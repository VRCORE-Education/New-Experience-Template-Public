class_name AvatarLook
extends RefCounted
## A student's avatar from their look (CoreLook, picked at the Avatar UI; docs/graphics.md): which of AvatarParts'
## meshes make it and its colours packed for the shader (shaders/game/people_body.gdshaderinc). Chosen from the look
## alone, so every headset draws a student the same way. A student with no look yet gets one from their seat.
## A classmate's hands are bare fists (AvatarParts.HANDS).
##
## The parts are the stand-in children's (tools/make_stand_in_avatars.gd): an interchangeable body, head, hairstyle and
## skin tone, a top and bottoms. CoreLook's fields, as this template reads them:
##   build     0 boy, 1 girl: the body and head shapes, and which hairstyles (seven boys', nine girls') are offered
##   face      the face: one of the build's eight (nose, ears, brows and eyes)
##   hat       the top (AvatarParts.TOP_NAMES): the field's name is CoreLook's; a game's own hat is worn with
##             Classmates.wear, not through the look
##   cloth     the bottoms: trousers, shorts or a skirt, with their shoes (AvatarParts.BOTTOM_NAMES)
##   hair      the hairstyle, among the build's own (AvatarParts.HAIRS)
##   hair_col  the hair's colour (and the eyebrows')
##   skin      the skin tone: CoreLook's tones, less the two darkest (SKIN_TONES)
##   trim      the top's colour (its main colour), also the student's colour on their name tag, x-ray and ghost

static var _meshes := {}

## The top a look wears (AvatarParts.TOP_NAMES).
static func top_of(lk: Dictionary) -> int:
	return posmod(int(lk.hat), AvatarParts.TOP_NAMES.size())

## The bottoms a look wears (AvatarParts.BOTTOM_NAMES).
static func bottom_of(lk: Dictionary) -> int:
	return posmod(int(lk.cloth), AvatarParts.BOTTOM_NAMES.size())

## The meshes a look is made of: {"body" (the top), "legs" (the bottoms; "" when `legs` is false), "head", "hair",
## "hand" (the left hand), "hand_r" (the right)}, each a res:// path into assets/avatar/.
static func parts(look: Dictionary, legs := true) -> Dictionary:
	var lk := normalised(look)
	var build := int(lk.build) % 2
	var heads: Array = AvatarParts.HEADS[build]
	var hairs: Array = AvatarParts.HAIRS[build]
	return {"body": str(AvatarParts.TOPS[build][top_of(lk)][0]), "legs": str(AvatarParts.BOTTOMS[build][bottom_of(lk)][0]) if legs else "",
		"head": str(heads[int(lk.face) % heads.size()][0]),
		"hair": str(hairs[int(lk.hair) % hairs.size()][1]), "hand": str(AvatarParts.HANDS_L[build]),
		"hand_r": str(AvatarParts.HANDS[build])}

## The far avatar's parts (AvatarParts.LODS): the build's first top and bottoms with a face and hair in one mesh, posed by the
## body, in the look's colours, with its hands. For ghosts and students far across the gym, where the cut of the hair
## can't be told apart but the draw calls of every variant would still be paid.
static func lod_parts(look: Dictionary, legs := true) -> Dictionary:
	var build := int(normalised(look).build) % 2
	return {"body": str(AvatarParts.LODS[build] if legs else AvatarParts.LODS_TOP[build]), "legs": "", "head": "", "hair": "",
		"hand": AvatarParts.HAND_FAR_L, "hand_r": AvatarParts.HAND_FAR}


## Whether classmates are drawn with their legs at a graphics level (Core.graphics.level: legs on
## high graphics only, off on low and medium, to save about a quarter of the avatars' triangles and a sixth of their
## draws). The facilitator's Low, Medium and High lock levels 2, 5 and 8 (a Quest 2's High is its top, 7), so legs show
## from LEGS_LEVEL up; a headset tuning itself shows them once it has climbed that far. No graphics tuner (a desktop
## run, a test): legs on.
const LEGS_LEVEL := 7
static func legs_at(level: int) -> bool:
	return level >= LEGS_LEVEL

## The look's colours for the shader (INSTANCE_CUSTOM.w): skin + 10 hair colour + 80 clothes, 959 at most. A headset
## keeps a MultiMesh's custom data as half floats, whole numbers exact only up to 2048: with the trim in here too (up to
## 11,519) the skin tone was rounded away, four tones drawing as one. The trim is in z (trim_z).
static func packed(look: Dictionary) -> float:
	var lk := normalised(look)
	return float(int(lk.skin) % 10 + 10 * (int(lk.hair_col) % 8) + 80 * (int(lk.cloth) % 12))

## The trim's share of INSTANCE_CUSTOM.z (a worn
## "hat" adds Classmates.HAT_FLAG).
static func trim_z(look: Dictionary) -> float:
	return 16.0 * float(int(normalised(look).trim) % 12)

## A valid look: the one given, or (none yet) one from the seat, the same on every headset.
static func normalised(look: Dictionary, seat := 0) -> Dictionary:
	var lk := CoreLook.normalise(look)
	if not CoreLook.is_valid(lk):
		lk = for_seat(seat)
	lk.skin = mini(int(lk.skin), int(SKIN_TONES[-1]))
	return lk

## The skin tones offered: CoreLook's ten less the two darkest, which drew so dark on these
## avatars you couldn't see the student. A darker tone from the console draws as the darkest here.
const SKIN_TONES := [0, 1, 2, 3, 4, 5, 6, 7]

static func for_seat(seat: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("class look %d" % seat)
	var lk := CoreLook.random(rng)
	if int(lk.build) % 2 == 0:
		lk.cloth = int(lk.cloth) % BOY_BOTTOMS   # a boy given a look starts in trousers or shorts; any bottoms can be picked
	return lk

## A seat's own look (for_seat) puts a boy in one of the first this many bottoms: the trousers and shorts.
const BOY_BOTTOMS := 7

## Every part's mesh path (AvatarParts), to load them all at the start.
static func all_paths() -> Array:
	var out := []
	for build in AvatarParts.TOPS + AvatarParts.BOTTOMS:
		for b in build:
			out.append(b[0])
	for build in AvatarParts.HEADS:
		for h in build:
			out.append(h[0])
	for build in AvatarParts.HAIRS:
		for h in build:
			if not out.has(h[1]):
				out.append(h[1])
	out.append_array(AvatarParts.HANDS)
	out.append_array(AvatarParts.HANDS_L)
	out.append_array(AvatarParts.LODS)
	out.append_array(AvatarParts.LODS_TOP)
	out.append(AvatarParts.HAND_FAR)
	out.append(AvatarParts.HAND_FAR_L)
	return out

## A part's mesh, loaded once.
static func mesh(path: String) -> Mesh:
	if not _meshes.has(path):
		_meshes[path] = load(path)
	return _meshes[path]

## Lets go of the cached meshes (when the game closes).
static func release() -> void:
	_meshes.clear()

## The scale of a student's avatar: from the stand-in child (AvatarParts.EYE_REST) to their standing eye height, so every
## student's avatar is their own size with its feet on the floor (a tall teacher is a big child).
static func scale_for(stand: float) -> float:
	return clampf(stand / AvatarParts.EYE_REST, 0.7, 1.45)

## A student's colour (sRGB): their top's colour, for their name tag, x-ray outline and ghost.
static func colour(look: Dictionary, seat := 0) -> Color:
	return CoreLook.CLOTH[int(normalised(look, seat).trim) % CoreLook.CLOTH.size()]

# ------------------------------------------------------------------ the Avatar UI
## Puts these avatars' choices and a preview of the student's own avatar on the Avatar UI (AvatarPanel's hooks).
## main.gd calls it before Game.install_player, so a game can still set its own rows after.
static func install_panel() -> void:
	AvatarPanel.choices = AVATAR_ROWS
	AvatarPanel.value_for = avatar_value
	AvatarPanel.step_for = avatar_step
	AvatarPanel.count_for = avatar_count
	AvatarPanel.preview_for = AvatarPreview.make

## The Avatar UI's rows: the interchangeable parts, each over CoreLook's own fields (AvatarLook): body (boy or girl: build), top (hat), top
## colour (trim), bottoms (cloth), face, skin tone, hairstyle (the body's own: boys' hair for boys, girls' for girls)
## and hair colour. "body", "top" and "bottom" are UI names only: their steps write CoreLook's fields, never a new
## serialized one, so a student's look stays the same.
const AVATAR_ROWS := [["body", "Body"], ["top", "Top"], ["trim", "Top colour"], ["bottom", "Bottoms"], ["face", "Face"],
	["skin", "Skin tone"], ["hair", "Hairstyle"], ["hair_col", "Hair colour"]]
## Which CoreLook field each UI-only row writes.
const AVATAR_FIELDS := {"body": "build", "top": "hat", "bottom": "cloth"}

## How many choices a row has, for a look (the hairstyles are the look's build's).
static func avatar_count(field: String, look: Dictionary) -> int:
	var lk := normalised(look)
	match field:
		"body":
			return 2
		"top":
			return AvatarParts.TOP_NAMES.size()
		"bottom":
			return AvatarParts.BOTTOM_NAMES.size()
		"face":
			return (AvatarParts.HEADS[int(lk.build) % 2] as Array).size()
		"hair":
			return (AvatarParts.HAIRS[int(lk.build) % 2] as Array).size()
		"skin":
			return SKIN_TONES.size()
		"hair_col":
			return CoreLook.HAIR.size()
		"trim":
			return CoreLook.CLOTH.size()
	return 0

## A fresh CoreLook with just the chosen control changed (a UI-only row writes its CoreLook field, AVATAR_FIELDS).
static func avatar_step(field: String, look: Dictionary, direction: int) -> Dictionary:
	var lk := normalised(look).duplicate()
	var count := avatar_count(field, lk)
	if count <= 0 or direction == 0:
		return lk
	var key: String = AVATAR_FIELDS.get(field, field)
	lk[key] = posmod(int(lk[key]) % count + direction, count)
	return lk

## What an Avatar UI row shows for a look ("" for the colour rows, which show a swatch, and the panel's number).
static func avatar_value(field: String, look: Dictionary) -> String:
	var lk := normalised(look)
	match field:
		"trim":
			return ["IVORY", "SAND", "RUST", "BRICK", "YELLOW", "OLIVE", "GREEN", "BLUE", "NAVY", "PURPLE", "BROWN", "GRAPHITE"][int(lk.trim) % 12]
		"body":
			return "GIRL" if int(lk.build) % 2 == 1 else "BOY"
		"top":
			return str(AvatarParts.TOP_NAMES[top_of(lk)]).to_upper()
		"bottom":
			return str(AvatarParts.BOTTOM_NAMES[bottom_of(lk)]).to_upper()
		"face", "hair", "skin":
			return "%02d" % (int(lk[field]) % avatar_count(field, lk) + 1)
		"hair_col":
			return ["BLACK", "DARK BROWN", "BROWN", "CHESTNUT", "AUBURN", "LIGHT BROWN", "BLOND", "GREY"][int(lk.hair_col) % 8]
	return ""
