class_name AssetCatalog
extends RefCounted
## Picks Synty pieces by what they are instead of by file name. Reads the catalogs tools/synty_catalog.gd writes
## (res://data/assets/*.json, kept in Git, so this works on a machine without the pack; instancing a piece still needs
## the pack or the piece committed). Every entry has id, path (the prefab to instance), kind, category, tags, size_m
## [x, y, z] in metres, pivot, tris, materials, variants and a one-line look.
##
##   AssetCatalog.find(["cone"])                                  every traffic cone
##   AssetCatalog.find(["can_carry", "tool"], Vector3(0.5, 0.5, 0.5))   tools a child can pick up, under 0.5 m
##   AssetCatalog.find(["walkable", "concrete"])                  concrete floors and slabs
##   AssetCatalog.get_asset("SM_Prop_Cone_01").path               the scene to instance
##
## A tag matches a tag, the kind, the category or the id (case-insensitive), so "excavator" and "SM_Prop_Cone" both work.
## Results are sorted by id, so every headset picks the same piece from the same query.

const DIR := "res://data/assets"

static var _assets: Array[Dictionary] = []
static var _by_id: Dictionary = {}
static var _loaded := false

## Every asset that has all the tags and fits inside max_size (each axis of size_m no bigger than the same axis).
static func find(tags: Array, max_size := Vector3.INF) -> Array[Dictionary]:
	_load()
	var out: Array[Dictionary] = []
	for a in _assets:
		if not _fits(a, max_size):
			continue
		var ok := true
		for t in tags:
			if not _has(a, str(t).to_lower()):
				ok = false
				break
		if ok:
			out.append(a)
	return out

## One asset by id (the prefab's file name without .tscn), or an empty dictionary.
static func get_asset(id: String) -> Dictionary:
	_load()
	var a: Dictionary = _by_id.get(id, {})
	return a

## The asset's bounding box size in metres.
static func size_of(asset: Dictionary) -> Vector3:
	var s: Array = asset.get("size_m", [0, 0, 0])
	return Vector3(float(s[0]), float(s[1]), float(s[2]))

## Every asset in every catalog.
static func all() -> Array[Dictionary]:
	_load()
	return _assets

## Drop what was read, so the next call reads the files again (after a catalog was rebuilt).
static func reload() -> void:
	_assets.clear()
	_by_id.clear()
	_loaded = false

static func _has(a: Dictionary, t: String) -> bool:
	var tags: Array = a.get("tags", [])
	if t in tags:
		return true
	if str(a.get("kind", "")) == t or str(a.get("category", "")) == t:
		return true
	return str(a.get("id", "")).to_lower().contains(t)

static func _fits(a: Dictionary, max_size: Vector3) -> bool:
	var s := size_of(a)
	return s.x <= max_size.x and s.y <= max_size.y and s.z <= max_size.z

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not DirAccess.dir_exists_absolute(DIR):
		return
	var files := DirAccess.get_files_at(DIR)
	files.sort()
	for f in files:
		if f.get_extension() != "json":
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/" + f))
		if not (parsed is Dictionary):
			push_warning("AssetCatalog: %s isn't a catalog" % f)
			continue
		var doc: Dictionary = parsed
		var list: Array = doc.get("assets", [])
		for item in list:
			if item is Dictionary:
				var a: Dictionary = item
				a["pack"] = doc.get("pack", "")
				_assets.append(a)
				_by_id[str(a.get("id", ""))] = a
	_assets.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return str(x.id) < str(y.id))
