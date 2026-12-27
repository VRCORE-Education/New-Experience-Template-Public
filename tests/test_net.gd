extends SceneTree
## godot --headless --path . -s tests/test_net.gd
## The laptop path's snapshot packing survives a round trip (to a centimetre and a fraction of a degree), and the
## discovery shout is New Experience's own, so a headset never joins another game's laptop.

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var net: Node = root.get_node("Net")
	var q := Quaternion(Vector3.UP, 0.7) * Quaternion(Vector3.RIGHT, -0.3)
	net.players = {
		5: {"seat": 3, "color": 2, "bot": false, "hold": 2, "head": Vector3(1.234, 1.6, -7.5), "hq": q,
			"lh": Vector3(-0.3, 1.1, -7.2), "rh": Vector3(0.3, 1.0, -7.2), "talk": 0.5, "aim": Vector3(0.6, -0.3, 0.74)},
		-1: {"seat": 101, "color": 101, "bot": true, "head": Vector3(-5.9, 1.2, 8.9), "hq": Quaternion.IDENTITY,
			"lh": Vector3.ZERO, "rh": Vector3.ZERO},
	}
	var out: Array = net.unpack_snapshot(net.pack_snapshot())
	check(out.size() == 2, "two players in, two out")
	var p: Dictionary = out[0]
	check(p.seat == 3 and p.color == 2 and not p.bot and p.hold == 2, "seat, colour, bot and hold bits")
	check((p.head as Vector3).distance_to(Vector3(1.234, 1.6, -7.5)) < 0.01, "head to a centimetre: %s" % p.head)
	check((p.hq as Quaternion).angle_to(q) < deg_to_rad(0.1), "head turn to a tenth of a degree")
	check(absf(float(p.talk) - 0.5) < 0.01, "talk level")
	check((p.aim as Vector3).angle_to(Vector3(0.6, -0.3, 0.74)) < deg_to_rad(0.5) and out[1].aim == Vector3.ZERO, "the way they point what they hold, and none for a bot")
	check(out[1].bot and out[1].seat == 101, "a bot stays a bot")
	check(net.MAGIC not in ["HOD1", "FLP1", "CON1", "STS1"] and net.MAGIC.length() == 4, "discovery shout is this game's own (%s)" % net.MAGIC)
	check(net.unpack_snapshot(PackedByteArray()).is_empty(), "an empty packet unpacks to nobody")
	net.players = {}
	print("net: ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
