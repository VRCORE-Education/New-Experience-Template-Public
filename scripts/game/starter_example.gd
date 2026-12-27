class_name StarterExample
extends RefCounted
## The starter example: four tables spread over the floor, a few blocks on each, and a basket by the front wall.
## Every student can pick up any block (shared: the class sees who holds it) and walk it to the basket; the
## "starter" system (StarterBaskets) counts the blocks the class has brought. It makes students cross the whole floor,
## the way these games are played: free roam, walking, never teleported.
##
## It uses each of the game's hooks once (game.gd), and shows how a game fits its spots to the floor the class plays on
## (PlayArea): one row of LAYOUTS for each size, read by the shared rules and by the scenery alike.
##
## A new game sets Game.STARTER to false and leaves this file, starter_baskets.gd and what is below alone: the
## foundation's own tests play the example (for_tests), so they go on working whatever the game becomes.

## The tables' centres and the basket's (x, z on the gym, metres) for each play area. Every one is reached from inside
## that size's edge line, with room to walk between.
const LAYOUTS := {
	"large": {"tables": [Vector2(-3.5, 4.0), Vector2(3.5, 4.0), Vector2(-3.5, -2.0), Vector2(3.5, -2.0)], "basket": Vector2(0.0, -6.5)},
	"medium": {"tables": [Vector2(-2.6, 2.6), Vector2(2.6, 2.6), Vector2(-2.6, -1.0), Vector2(2.6, -1.0)], "basket": Vector2(0.0, -3.0)},
	"small": {"tables": [Vector2(-1.7, 1.7), Vector2(1.7, 1.7), Vector2(-1.7, -0.5), Vector2(1.7, -0.5)], "basket": Vector2(0.0, -1.9)},
}
## 0.7 m tall: within a grade 3 student's reach, easy for a grade 8 one.
const TABLE_SIZE := Vector3(1.2, 0.7, 0.6)
const BLOCKS_PER_TABLE := 3
const BLOCK := Vector3(0.09, 0.09, 0.09)
const BASKET_R := 0.35

## The Play tab the example is made for (game.json's as the template has it): the tests use it in a game with other scenes.
const TEST_CONTROLS := {
	"scenes": [{"id": "lobby", "title": "Lobby"}, {"id": "play", "title": "Free roam"}, {"id": "wrap", "title": "Wrap-up"}],
	"actions": [{"id": "save_screenshots", "title": "Save pictures"},
		{"id": "send_blocks_home", "title": "Send the blocks home", "scenes": ["play"]}]}

static var _tables: Array[Node3D] = []
static var _blocks: Array[Grabbable] = []
static var _basket: Node3D
static var _sign: TextBoard

## The foundation's own tests: play the example, with its scenes and buttons, on the whole gym.
static func for_tests() -> void:
	Game.starter_only = true
	Sim._controls_cache = TEST_CONTROLS

static func tables() -> Array:
	return LAYOUTS[PlayArea.current].tables

static func basket() -> Vector2:
	return LAYOUTS[PlayArea.current].basket

static func install_world(main: Node3D) -> void:
	var root := Node3D.new()
	root.name = "StarterExample"
	main.add_child(root)
	var wood := _mat(Color(0.55, 0.4, 0.26))
	for t in tables().size():
		var table := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = TABLE_SIZE
		table.mesh = bm
		table.material_override = wood
		root.add_child(table)
		_tables.append(table)
		for k in BLOCKS_PER_TABLE:
			var g := Grabbable.make("block_%d_%d" % [t, k], BLOCK)
			var cube := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = BLOCK
			cube.mesh = cm
			cube.position.y = BLOCK.y * 0.5
			cube.material_override = _mat(Config.color_for(t * BLOCKS_PER_TABLE + k))
			g.add_child(cube)
			_blocks.append(g)
	_basket = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = BASKET_R; cyl.bottom_radius = BASKET_R * 0.85; cyl.height = 0.45; cyl.radial_segments = 16; cyl.rings = 1
	(_basket as MeshInstance3D).mesh = cyl
	(_basket as MeshInstance3D).material_override = _mat(Color(0.75, 0.6, 0.32))
	root.add_child(_basket)
	# a How-to sign in the experience's text style (docs/text-guidelines.md, kind 5): what to do, then a live count
	_sign = TextBoard.how_to("Bring a block here", "", 4.0)
	_sign.name = "BasketSign"
	_sign.turn_to_reader()   # upright, turned to the reader; never follows the head
	root.add_child(_sign)
	for g in _blocks:
		g.position = _block_at(_blocks.find(g))
		root.add_child(g)     # where it enters the world is its home
	_lay_out()
	PlayArea.listeners.append(_lay_out)

static func _block_at(i: int) -> Vector3:
	var c: Vector2 = tables()[i / BLOCKS_PER_TABLE]
	return Vector3(c.x - 0.35 + 0.35 * (i % BLOCKS_PER_TABLE), TABLE_SIZE.y, c.y)

## Everything where this size of floor wants it. A block nobody holds goes to its new home with the next state.
static func _lay_out(_size := "") -> void:
	for i in _tables.size():
		_tables[i].position = Vector3(tables()[i].x, TABLE_SIZE.y * 0.5, tables()[i].y)
	for i in _blocks.size():
		_blocks[i].set_home(Transform3D(Basis(), _block_at(i)))
	_basket.position = Vector3(basket().x, 0.225, basket().y)
	_sign.position = Vector3(basket().x, 1.4, basket().y)

static func install_sim(sim: Sim) -> void:
	var baskets := StarterBaskets.new()
	sim.add_system("starter", baskets)
	var grab := sim.system("grab") as GrabSystem
	if grab:
		grab.on_drop = baskets.on_drop   # the shared rules hear every drop, in log order, on every machine
		# a thrown thing's flight meets the tables (the same on every machine); its drop comes when it lands. How a
		# kind of thing lands (rest, bounce, break, splat) is GrabSystem.set_landing (docs/throwing.md).
		grab.surface_at = surface_at
	StarterBaskets.install_hooks()   # its task list, analytics and report words
	Bots.walkable = func(p: Vector3) -> bool: return not on_table(Vector2(p.x, p.z), 0.4)

static func install_player(player: Player, main: Node3D) -> void:
	var hands: GrabHands = main.get("grab")
	if hands:
		hands.surface_at = surface_at
	# the guide trio says what to do, once each (no recordings yet: the subtitles show the words)
	Guides.say("leader", "starter_welcome", "Welcome, explorers. Every block on those tables belongs in the basket.", true)
	Guides.say("builder", "starter_how", "Grab a block, walk it over and drop it in!", true)
	player.state_changed.connect(_show_state)
	# a "go here" marker over the basket while this student carries a block (Waypoints: this headset's own)
	player.state_changed.connect(func(st: Dictionary):
		var held: Dictionary = ((st.get("systems", {}) as Dictionary).get("grab", {}) as Dictionary).get("held", {})
		var carrying := false
		for id in held:
			carrying = carrying or (str(id).begins_with("block_") and int(held[id][0]) == player.seat)
		if carrying and player.scene == "play":
			Waypoints.go_here("basket", Vector3(basket().x, 0, basket().y))
		else:
			Waypoints.remove("basket"))

## The second screen: the class's state on the basket's sign, a line under its top bar, and a moment for its feed,
## its director and the highlights reel each time a student brings a block.
static func install_spectator() -> void:
	Net.state_received.connect(_show_state)
	SpectatorView.status_for = func(st: Dictionary) -> String:
		var n := _brought(st)
		return "The class has brought %d %s to the basket" % [n, "block" if n == 1 else "blocks"] if n > 0 else ""
	SpectatorView.events_for = func(before: Dictionary, now: Dictionary) -> Array:
		if _brought(now) <= _brought(before):
			return []
		var by := int(((now.get("systems", {}) as Dictionary).get("starter", {}) as Dictionary).get("by", 0))
		return [{"kind": "brought", "a": by, "text": "%s brought a block to the basket!", "score": 6.0}]

static func on_action(id: String, main: Node3D) -> void:
	if id == "send_blocks_home" and main.get("player") != null:
		Tones.play(main, "chime", -14.0)

static func _brought(st: Dictionary) -> int:
	return int(((st.get("systems", {}) as Dictionary).get("starter", {}) as Dictionary).get("brought", 0))

static func _show_state(st: Dictionary) -> void:
	if _sign and is_instance_valid(_sign):
		_sign.set_body("The class has brought %d" % _brought(st))

## Whether a put-down spot ([x, y, z, yaw]) is over the basket.
static func in_basket(p: Array) -> bool:
	return p.size() == 4 and Vector2(float(p[0]) - basket().x, float(p[2]) - basket().y).length() <= BASKET_R

## What a thing let go at p from height from_y lands on: a table top, or the floor.
static func surface_at(p: Vector2, from_y: float) -> float:
	return TABLE_SIZE.y if on_table(p, 0.0) and from_y >= TABLE_SIZE.y - 0.05 else 0.0

static func on_table(p: Vector2, margin: float) -> bool:
	for c: Vector2 in tables():
		if absf(p.x - c.x) <= TABLE_SIZE.x * 0.5 + margin and absf(p.y - c.y) <= TABLE_SIZE.z * 0.5 + margin:
			return true
	return false

static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m

static func clear() -> void:
	PlayArea.listeners.erase(_lay_out)
	_tables.clear()
	_blocks.clear()
	_basket = null
	_sign = null
	if Net.state_received.is_connected(_show_state):
		Net.state_received.disconnect(_show_state)
