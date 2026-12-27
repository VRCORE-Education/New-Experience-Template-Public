extends SceneTree
## godot --headless --path . -s tests/test_play_area.gd
## A game works on every size of floor, a 6 x 6 m room as well as the whole gym: the starter example's tables, blocks and
## basket fit inside each size's edge line and move with it, the guides stand just past it, simulated students stay in it,
## and a FloorPlan's size brings the play area along. Scripts are loaded by path, as in test_game.gd.

var fails := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _run() -> void:
	var area: GDScript = load("res://scripts/foundation/play_area.gd")
	var starter: GDScript = load("res://scripts/game/starter_example.gd")
	var guides_script: GDScript = load("res://scripts/foundation/guides.gd")
	var sizes: Dictionary = area.get_script_constant_map().SIZES
	starter.for_tests()
	check(area.first() == "large", "the example starts on the whole gym")
	check(sizes.keys().all(func(id): return area.get_script_constant_map().STUDENTS.has(id)), "every size says how many students it suits")
	var world := Node3D.new()
	root.add_child(world)
	starter.install_world(world)
	var gym: Node3D = load("res://scripts/world/gym_world.gd").new()
	root.add_child(gym)
	gym.build()
	var guides: Node3D = guides_script.new()
	root.add_child(guides)
	await process_frame
	var c: Dictionary = starter.get_script_constant_map()
	for id: String in ["large", "medium", "small", "large"]:
		area.set_current(id)
		var t: Vector3 = c.TABLE_SIZE
		var fits := true
		for m: Vector2 in starter.tables():
			fits = fits and area.inside(Vector3(absf(m.x) + t.x * 0.5, 0, absf(m.y) + t.z * 0.5), 0.3)
		check(fits, "%s: every table is inside the edge line" % id)
		check(area.inside(Vector3(starter.basket().x, 0, starter.basket().y), 0.6), "%s: so is the basket" % id)
		var on_tables := true
		for g: Node3D in starter._blocks:
			on_tables = on_tables and starter.on_table(Vector2(g.home.origin.x, g.home.origin.z), 0.0)
		check(on_tables and starter._blocks.size() == 12, "%s: every block's home is on a table" % id)
		var out := true
		var near := true
		for who: String in guides_script.get_script_constant_map().WHO:
			var p: Vector3 = guides.node(who).position
			out = out and not area.inside(p)
			near = near and absf(p.z) - area.half().y < 3.0
		check(out and near, "%s: the guides stand outside it, and close by" % id)
		var slab := gym.get_node("GymFloor") as MeshInstance3D
		check((slab.mesh as PlaneMesh).size == area.size(), "%s: the floor ends where the play area does" % id)
	_floor_plan(area)
	area.clear()
	print("play area: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)

## A game whose rooms change size (FloorPlan) moves the play area with them.
func _floor_plan(area: GDScript) -> void:
	var plan: GDScript = load("res://scripts/world/floor_plan.gd")
	plan.first = "12x18"
	plan.add("6x6", {"x": [[-6, -3], [6, 3]], "z": [[-9, -3], [9, 3]]})
	check(plan.area_of("6x6") == "small" and plan.area_of("12x18") == "large" and plan.area_of("east_wing") == "large", "a plan's name says its play area")
	var net: Node = root.get_node("Net")
	net.core = true
	var sim: Node = load("res://scripts/foundation/sim.gd").new()
	root.add_child(sim)
	var floors: Node = load("res://scripts/world/floor_system.gd").new()
	sim.add_system("floor", floors)
	check(sim.play_area == "large", "the plan's first size is the play area")
	sim.core_control({"kind": "setting_floor", "id": "6x6", "players": []})
	check(sim.play_area == "small" and area.current == "small", "changing the plan to 6 x 6 m makes the play area 6 x 6 m")
	plan.clear()
	net.core = false
