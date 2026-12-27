extends SceneTree
## godot --headless --path . -s tools/make_stand_in_avatars.gd
##
## Makes the student avatars' parts in assets/avatar/ from simple rounded shapes: 11 tops, 12 bottoms, 8 faces and 7 or
## 9 hairstyles for each of two builds, the hands and the far avatars (AvatarParts has the list). They are plain on
## purpose: stand-ins, free to use, so the template runs without any bought art. To change them, change the shapes
## here and run this again, then `godot --headless --path . --import`. Art of your own: docs/adding-your-art.md.
##
## What every part must have, whoever makes it (shaders/people/people_body.gdshaderinc reads it):
##   place    metres of a child 1.36 m tall, the eyes at the origin, -Z ahead, the floor at -AvatarParts.EYE_REST;
##            a hand's origin is where the controller is
##   UV.x     the vertex's own colour (sRGB, r + 256 g + 65536 b, each 0 to 255); UV.y a shade, 1 as it is
##   UV2.x    what colours it: 0 its own colour, 1 the skin tone, 2 the hair colour, 4 the top colour, 10 a bare hand
##   UV2.y    4 for the legs from the hips down (they bend when a student crouches), else 0
## One surface, one mesh, saved without compression.

const OUT := "res://assets/avatar/"
const EYE := 1.2566
const HIP := 0.71
const OWN := 0
const SKIN := 1
const HAIR := 2
const TOP := 4
const HAND := 10
const WHITE := Color("f4f1ea")
const DARK := Color("2e3440")
const MID := Vector3(0, 0, 0.01)       # the middle of the body, under the eyes
const SKULL := Vector3(0, -0.027, -0.015)

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()
var _detail := 1.0      # fewer sides for the far avatars

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for b in 2:
		for t in 11:
			_top(b, t)
			_save("sk_top_%d_%d" % [b, t])
		for t in 12:
			_bottom(b, t)
			_save("sk_bottom_%d_%d" % [b, t])
		for f in 8:
			_head(b, f)
			_save("sk_head_%d_%d" % [b, f])
		_hand(1.0)
		_save("sk_hand_%d" % b)
		_hand(-1.0)
		_save("sk_hand_%d_l" % b)
	for h in ["b02", "b06", "b03", "b08", "c03", "b01", "c06"]:
		_hair(h)
		_save("sk_hair_0_" + h)
	for h in ["b09", "c04", "c02", "b05", "c01", "c05", "b07", "b04", "b10"]:
		_hair(h)
		_save("sk_hair_1_" + h)
	_detail = 0.5
	for b in 2:
		for legs in [true, false]:
			_top(b, 10)
			if legs:
				_bottom(b, 0 if b == 0 else 8)
			_skull()
			_hair("b02" if b == 0 else "c02")
			_save("sk_lod_%d" % b if legs else "sk_lod_top_%d" % b)
	_hand(1.0)
	_save("hand_far")
	_hand(-1.0)
	_save("hand_far_l")
	quit()

# ------------------------------------------------------------------ the parts
## The trunk from the neck to the hips, by height: [y, half width, half depth].
func _trunk(b: int, wide := 1.0) -> Array:
	var w := 1.0 if b == 0 else 0.94
	return [[-0.185, 0.045, 0.045], [-0.205, 0.085 * w, 0.06], [-0.235, 0.128 * w * wide, 0.078 * wide], [-0.29, 0.14 * w * wide, 0.09 * wide],
		[-0.38, 0.13 * w * wide, 0.09 * wide], [-0.47, 0.125 * w * wide, 0.088 * wide], [-0.54, 0.135 * wide, 0.092 * wide]]

func _top(b: int, t: int) -> void:
	_tube([[-0.13, 0.042, 0.042], [-0.2, 0.046, 0.046]], MID, SKIN)   # the neck
	var body := _trunk(b)
	match t:
		0:      # tank top: bare shoulders over a narrower top
			_tube(body.slice(0, 4), MID, SKIN)
			_tube([[-0.25, 0.126, 0.088], [-0.29, 0.143, 0.094], [-0.38, 0.134, 0.093], [-0.54, 0.138, 0.095]], MID, TOP, WHITE, 1.0, true)
			for x in [-0.07, 0.07]:
				_ball(Vector3(x, -0.235, 0.01), Vector3(0.014, 0.03, 0.082), TOP)
		1:      # V-neck
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_front_v(SKIN, WHITE, 1.0)
		2:      # shirt with a collar and buttons
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_collar(OWN, WHITE)
			_buttons(4)
		3:      # puffer vest: three rolls over a light shirt
			_tube(body.slice(0, 4), MID, OWN, WHITE)
			for y in [-0.29, -0.375, -0.46]:
				_ball(MID + Vector3(0, y, 0), Vector3(0.15, 0.056, 0.108), TOP)
			_tube([[-0.47, 0.13, 0.092], [-0.54, 0.138, 0.095]], MID, TOP, WHITE, 0.9, true)
		4:      # hooded vest: light sleeves, a hood at the back
			_tube(body, MID, OWN, WHITE, 1.0, true)
			_ball(MID + Vector3(0, -0.4, 0.006), Vector3(0.137, 0.17, 0.1), TOP)
			_hood(TOP)
		5:      # open shirt over a white one
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_ball(MID + Vector3(0, -0.4, -0.062), Vector3(0.05, 0.17, 0.042), OWN, WHITE)
		6:      # scarf
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_ring(MID + Vector3(0, -0.2, 0), 0.062, 0.028, OWN, Color("d9a441"))
			_ball(MID + Vector3(0.045, -0.29, -0.082), Vector3(0.024, 0.075, 0.018), OWN, Color("d9a441"))
		7:      # polo: a collar of its own colour, two buttons
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_collar(TOP, WHITE, 0.75)
			_buttons(2)
		8:      # hoodie: a hood and a front pocket
			_tube(_trunk(b, 1.05), MID, TOP, WHITE, 1.0, true)
			_hood(TOP)
			_ball(MID + Vector3(0, -0.465, -0.078), Vector3(0.075, 0.04, 0.03), TOP, WHITE, 0.78)
		9:      # vest top: dark sides, the top colour down the middle
			_tube(body, MID, OWN, DARK, 1.0, true)
			_ball(MID + Vector3(0, -0.385, -0.01), Vector3(0.088, 0.17, 0.099), TOP)
		_:      # T-shirt
			_tube(body, MID, TOP, WHITE, 1.0, true)
			_ring(MID + Vector3(0, -0.2, 0), 0.055, 0.012, TOP, WHITE, 0.75)

func _front_v(cls: int, col: Color, tone: float) -> void:
	for k in 3:
		_ball(MID + Vector3(0, -0.212 - 0.022 * k, -0.062 - 0.008 * k), Vector3(0.036 - 0.011 * k, 0.018, 0.016), cls, col, tone)

func _collar(cls: int, col: Color, tone := 1.0) -> void:
	_ring(MID + Vector3(0, -0.192, 0), 0.056, 0.015, cls, col, tone)
	for x in [-0.03, 0.03]:
		_ball(MID + Vector3(x, -0.215, -0.066), Vector3(0.022, 0.02, 0.012), cls, col, tone)

func _buttons(n: int) -> void:
	for k in n:
		_ball(MID + Vector3(0, -0.255 - 0.06 * k, -0.084 - (0.008 if k > 0 else 0.0)), Vector3(0.008, 0.008, 0.006), OWN, WHITE)

func _hood(cls: int) -> void:
	_ring(MID + Vector3(0, -0.195, 0.012), 0.07, 0.026, cls, WHITE, 0.85)
	_ball(MID + Vector3(0, -0.225, 0.085), Vector3(0.075, 0.062, 0.035), cls, WHITE, 0.92)

const LOOKS := [["trousers", "3d5a80"], ["trousers", "b59d73"], ["star", "5b4b8a"], ["shorts", "4f7d5c"], ["bootshorts", "8a6a3d"], ["capri", "6b7350"],
	["capri", "3f7f8c"], ["long", "7a4f7d"], ["skirt", "c07a3e"], ["frill", "4a86b5"], ["belted", "56637a"], ["laced", "94566b"]]

func _bottom(b: int, t: int) -> void:
	var kind: String = LOOKS[t][0]
	var col := Color(str(LOOKS[t][1]))
	var skirt: bool = kind in ["long", "skirt", "frill", "belted", "laced"]
	_tube([[-0.505, 0.128, 0.088], [-0.56, 0.138, 0.095], [-0.62, 0.135, 0.095], [-0.655, 0.1, 0.075]], MID, OWN, col, 1.0, true)
	var hem := -EYE + 0.075      # where the cloth ends on the leg
	match kind:
		"shorts", "bootshorts":
			hem = -0.86
		"capri":
			hem = -1.02
	for x in [-0.066, 0.066]:
		var at := MID + Vector3(x, 0, 0)
		_tube([[-0.6, 0.06, 0.064], [-0.85, 0.043, 0.046], [-1.0, 0.044, 0.046], [-EYE + 0.05, 0.032, 0.034]], at, SKIN)
		if not skirt:
			var r := 0.058 if kind.contains("shorts") else 0.05
			_tube([[-0.6, 0.068, 0.076], [-0.8, r + 0.006, r + 0.01], [hem, r, r + 0.002], [hem + 0.001, 0.03, 0.03]], at, OWN, col)
		if kind == "star":
			_ball(at + Vector3(0, -0.93, -0.05), Vector3(0.018, 0.018, 0.008), OWN, Color("f2cf63"))
		var boot: bool = kind in ["bootshorts", "laced", "long"]
		var shoe := Color("6b4a35") if boot else (WHITE if t % 2 == 0 else DARK)
		_ball(at + Vector3(0, -EYE + 0.036, -0.03), Vector3(0.044, 0.036, 0.085), OWN, shoe, 1.0, true)
		if boot:
			_tube([[-1.09, 0.047, 0.05], [-EYE + 0.03, 0.043, 0.048]], at, OWN, shoe, 0.92)
	if skirt:
		var end := -1.06 if kind == "long" else -0.83
		_tube([[-0.54, 0.13, 0.092], [-0.62, 0.15, 0.11], [end, 0.185, 0.155], [end + 0.002, 0.12, 0.1]], MID, OWN, col)
		if kind == "frill":
			_ring(MID + Vector3(0, -0.72, 0), 0.158, 0.017, OWN, col.lightened(0.35))
			_ring(MID + Vector3(0, end, 0), 0.17, 0.017, OWN, col.lightened(0.35))
		if kind == "laced":
			for k in 4:
				_ball(MID + Vector3(0, -0.6 - 0.05 * k, -0.115 - 0.012 * k), Vector3(0.022, 0.006, 0.008), OWN, WHITE)
	if kind in ["belted", "bootshorts", "trousers"]:
		_ring(MID + Vector3(0, -0.555, 0), 0.118, 0.018, OWN, Color("4a3426"))
		_ball(MID + Vector3(0, -0.555, -0.108), Vector3(0.02, 0.016, 0.01), OWN, Color("d8b75a"))

func _skull() -> void:
	_ball(SKULL, Vector3(0.108, 0.13, 0.112), SKIN)

func _head(b: int, f: int) -> void:
	_skull()
	var wide := 0.036 + 0.003 * (f % 3)       # the eyes, further apart on some
	var big := 0.017 + 0.0015 * (f % 4) + (0.0015 if b == 1 else 0.0)
	var iris: Color = [Color("3b2414"), Color("5a3a1e"), Color("3f5b3a"), Color("35506b")][f % 4]
	for s in [-1.0, 1.0]:
		_ball(Vector3(s * wide, 0, -0.112), Vector3(big, big * 1.25, 0.012), OWN, Color("fbfaf6"))
		_ball(Vector3(s * wide, -0.001, -0.122), Vector3(big * 0.6, big * 0.8, 0.006), OWN, iris)
		_ball(Vector3(s * wide + 0.003, 0.005, -0.1275), Vector3(0.0032, 0.0032, 0.002), OWN, Color.WHITE)
		_ball(Vector3(s * (wide + 0.002), 0.034 + 0.002 * (f % 3), -0.112), Vector3(0.021, 0.0045 + 0.0012 * (f % 2), 0.008), HAIR, WHITE, 0.8)
		_ball(Vector3(s * 0.107, -0.022, -0.008), Vector3(0.017, 0.027, 0.02), SKIN, WHITE, 0.94)
	_ball(Vector3(0, -0.033, -0.13), Vector3(0.012 + 0.002 * (f % 3), 0.011 + 0.002 * (f % 2), 0.013), SKIN, WHITE, 0.95)
	for k in range(-3, 4):      # a smile
		var x := 0.0085 * k
		_ball(Vector3(x, -0.083 + 9.0 * x * x, -0.1165 + 5.0 * x * x), Vector3(0.0062, 0.0045, 0.006), OWN, Color("9a5a50"))

## A hairstyle: a cap over the skull, then what makes it that style.
func _hair(h: String) -> void:
	_cap(0.0 if h != "b08" else -0.008)
	match h:
		"b02":      # short, swept to one side
			for k in 4:
				_ball(Vector3(-0.055 + 0.036 * k, 0.078 + 0.006 * k, -0.095), Vector3(0.036, 0.026, 0.032), HAIR)
		"b06":      # spikes
			for k in 9:
				var a := TAU * k / 8.0
				var at := Vector3(sin(a) * 0.062, 0.105, cos(a) * 0.062 - 0.01) if k < 8 else Vector3(0, 0.125, -0.01)
				_ball(at, Vector3(0.022, 0.05, 0.022), HAIR, WHITE, 1.05)
		"b03":      # curls
			_curls(0.034)
		"b08":      # cropped
			pass
		"c03", "b05":      # a big round afro, larger for the second
			_ball(SKULL + Vector3(0, 0.075, 0.07), Vector3(0.165, 0.145, 0.135) * (1.0 if h == "c03" else 1.1), HAIR, WHITE, 0.95)
		"b01":      # a fringe
			_ball(Vector3(0, 0.067, -0.09), Vector3(0.088, 0.024, 0.045), HAIR)
		"c06":      # a strip along the top
			for k in 5:
				_ball(Vector3(0, 0.118 - 0.012 * absf(k - 1.5), -0.085 + 0.045 * k), Vector3(0.022, 0.05, 0.034), HAIR, WHITE, 1.08)
		"b09":      # a ponytail
			_ball(Vector3(0, 0.05, 0.12), Vector3(0.03, 0.03, 0.03), HAIR, WHITE, 0.8)
			_ball(Vector3(0, -0.045, 0.145), Vector3(0.04, 0.1, 0.036), HAIR)
		"c04":      # two bunches
			for s in [-1.0, 1.0]:
				_ball(Vector3(s * 0.135, 0.045, 0.02), Vector3(0.05, 0.055, 0.05), HAIR)
		"c02":      # a bob to the chin
			_back(-0.13, 0.122)
		"c01":      # long, down the back
			_back(-0.33, 0.115)
		"c05":      # a bun on top
			_ball(Vector3(0, 0.145, 0.03), Vector3(0.055, 0.05, 0.055), HAIR)
		"b07":      # two plaits
			for s in [-1.0, 1.0]:
				for k in 5:
					_ball(Vector3(s * (0.112 - 0.002 * k), -0.055 - 0.04 * k, 0.03), Vector3(0.024, 0.026, 0.024) * (1.0 - 0.07 * k), HAIR)
		"b04":      # short, with a band
			_ring(Vector3(0, 0.045, 0.0), 0.119, 0.009, OWN, Color("e9b44c"))
		"b10":      # curls to the shoulders
			_curls(0.036)
			_detail *= 0.7
			for k in 7:
				var a := -1.3 + 2.6 * k / 6.0
				for j in 2:
					_ball(Vector3(sin(a) * 0.115, -0.07 - 0.062 * j, cos(a) * 0.105), Vector3.ONE * 0.04, HAIR)
			_detail /= 0.7

func _cap(lift: float) -> void:
	# a shell a little larger than the skull, open at the face
	_ball(SKULL + Vector3(0, 0.022 + lift, 0.022), Vector3(0.121, 0.123 + lift, 0.113), HAIR, WHITE, 1.0)

func _back(y: float, half: float) -> void:
	_tube([[0.04, half * 0.92, 0.07], [-0.05, half, 0.076], [y + 0.03, half * 0.95, 0.06], [y, half * 0.7, 0.03]], Vector3(0, 0, 0.058), HAIR, WHITE, 0.95, true)

func _curls(r: float) -> void:
	_detail *= 0.7      # many small curls: fewer sides each
	for ring in [[0.06, 0.1, 9], [0.1, 0.062, 6]]:
		for k in int(ring[2]):
			var a := TAU * k / float(ring[2])
			_ball(Vector3(sin(a) * float(ring[1]), float(ring[0]), cos(a) * float(ring[1]) + 0.005), Vector3.ONE * r, HAIR)
	_ball(Vector3(0, 0.122, 0.0), Vector3.ONE * r, HAIR)
	_detail /= 0.7

## A closed fist, the thumb on its inner side (side 1 the right hand, -1 the left).
func _hand(side: float) -> void:
	_ball(Vector3(0, 0.062, 0.022), Vector3(0.034, 0.046, 0.044), HAND)
	for k in 4:
		_ball(Vector3(-side * 0.004, 0.028 + 0.022 * k, -0.012), Vector3(0.03, 0.0125, 0.022), HAND)
	_ball(Vector3(-side * 0.03, 0.095, 0.004), Vector3(0.0135, 0.015, 0.032), HAND)

# ------------------------------------------------------------------ shapes
func _pack(c: Color) -> float:
	return float(int(roundf(c.r * 255.0)) + 256 * int(roundf(c.g * 255.0)) + 65536 * int(roundf(c.b * 255.0)))

func _vert(p: Vector3, n: Vector3, cls: int, col: Color, tone: float) -> void:
	_v.append(p)
	_n.append(n.normalized())
	_uv.append(Vector2(_pack(col), tone))
	_uv2.append(Vector2(cls, 4 if p.y < -EYE + HIP and cls != HAND else 0))

func _sides(r: float) -> int:
	return maxi(5, int((14.0 if r > 0.06 else (9.0 if r > 0.02 else 6.0)) * (_detail if r > 0.02 else 1.0)))

## An egg shape; flat: nothing under its middle (a shoe's sole).
func _ball(at: Vector3, r: Vector3, cls: int, col := WHITE, tone := 1.0, flat := false) -> void:
	var seg := _sides(maxf(r.x, maxf(r.y, r.z)))
	var rows := maxi(4, seg * 2 / 3)
	var rings := []
	for j in rows + 1:
		var a := PI * j / rows
		rings.append([cos(a), sin(a)])
	var base := _v.size()
	for ring in rings:
		for s in seg + 1:
			var b := TAU * s / seg
			var d := Vector3(sin(b) * float(ring[1]), float(ring[0]), cos(b) * float(ring[1]))
			var p := at + d * r
			if flat and d.y < -0.6:
				p.y = at.y - r.y
			_vert(p, d / r, cls, col, tone)
	_weave(base, rows, seg)

## A tube through [y, half width, half depth] rings, top to bottom; closed: a bottom to it.
func _tube(rings: Array, at: Vector3, cls: int, col := WHITE, tone := 1.0, closed := false) -> void:
	var seg := maxi(6, int(14 * _detail))
	var list := rings.duplicate()
	if closed:
		list.append([float(rings[-1][0]) - 0.012, float(rings[-1][1]) * 0.7, float(rings[-1][2]) * 0.7])
	var base := _v.size()
	for j in list.size():
		var up: Array = list[maxi(j - 1, 0)]
		var down: Array = list[mini(j + 1, list.size() - 1)]
		var fall := float(up[0]) - float(down[0])
		var lean := (float(down[1]) - float(up[1])) / maxf(absf(fall), 0.001)
		for s in seg + 1:
			var b := TAU * s / seg
			var r: Array = list[j]
			_vert(at + Vector3(sin(b) * float(r[1]), float(r[0]), cos(b) * float(r[2])),
				Vector3(sin(b) / float(r[1]) * float(r[2]), clampf(lean, -3.0, 3.0), cos(b)), cls, col, tone)
	_weave(base, list.size() - 1, seg)

## A ring lying flat (a collar, a belt, a hair band), wider than it is deep.
func _ring(at: Vector3, radius: float, thick: float, cls: int, col := WHITE, tone := 1.0) -> void:
	var seg := maxi(8, int(14 * _detail))
	var rows := 5
	var base := _v.size()
	for j in rows + 1:
		var a := -TAU * j / rows
		for s in seg + 1:
			var b := TAU * s / seg
			var out := Vector3(sin(b), 0, cos(b) * (0.82 if at.y < -0.4 else 1.0))
			var n := out * cos(a) + Vector3.UP * sin(a)
			_vert(at + out * radius + n * thick, n, cls, col, tone)
	_weave(base, rows, seg)

func _weave(base: int, rows: int, seg: int) -> void:
	for j in rows:
		for s in seg:
			var a := base + j * (seg + 1) + s
			var b := a + seg + 1
			for tri: Array in [[a, a + 1, b], [a + 1, b + 1, b]]:
				if (_v[tri[1]] - _v[tri[0]]).cross(_v[tri[2]] - _v[tri[0]]).length_squared() < 1e-16:
					continue
				_i.append_array(PackedInt32Array(tri))

func _save(id: String) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.resource_name = id
	ResourceSaver.save(m, OUT + id + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s %d" % [id, _i.size() / 3])
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	_i = PackedInt32Array()
