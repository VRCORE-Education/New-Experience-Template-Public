class_name Bots
extends Node
## Simulated students on the laptop path, for testing with fewer than 36 real headsets and for load tests.
## They behave like students free-roaming the gym: they stay on the 12 x 18 m floor, walk at a person's pace
## (only the head bobs while walking), keep a little personal space from everyone (real players too), stand
## and look round, reach out now and then, and chat (their mouths move in desktop test mode). The server
## sends them to every headset exactly like real players, so a headset draws and warns about the full crowd.
## They stop while the class is paused.
##
## Under Core Launcher there are no bots in the game: a class of simulated students is a class of separate
## headless games (scenes/bot.tscn, BotStudent), run by Core-Launcher's cmd/sim.
##
## Bots are the
## laptop's alone, so they may use randf(); nothing in the Sim may.

## The game's say in where bots walk (set by the game, cleared in Game.shutdown; main.gd says why statics are).
## pick_target.call(id, b) -> Vector3: where a bot that has stood long enough walks next; it may also set b.wait
## (how long to stand there) and b.face. walkable.call(p) -> bool: whether a floor point is open to walk on; a
## bot never steps from open floor onto a point that isn't (one that starts off it may walk back on).
static var pick_target: Callable
static var walkable: Callable

var sim: Sim
var _bots := {}   # negative id -> Dictionary (see _new_bot)
var _next_id := -1

const EDGE := 0.7           # stay this far inside the gym's walls
const SPACE := 0.75         # personal space between students, metres

func set_count(n: int) -> void:
	n = clampi(n, 0, 40)
	while _bots.size() < n:
		var id := _next_id
		_next_id -= 1
		_bots[id] = _new_bot()
		Net.add_bot(id)
	while _bots.size() > n:
		var id: int = _bots.keys()[-1]
		_bots.erase(id)
		Net.remove_bot(id)

func count() -> int:
	return _bots.size()

func _new_bot() -> Dictionary:
	var height := randf_range(1.15, 1.75)   # eye height, grade 1 to grade 12
	var start := _free_spot(_random_spot())
	return {
		"pos": start, "vel": Vector3.ZERO, "target": start, "face": randf() * TAU,
		"yaw": randf() * TAU, "glance": 0.0, "glance_to": 0.0, "pitch": -0.15, "pitch_to": -0.15,
		"glance_t": randf() * 2.0, "wait": randf_range(0.5, 4.0), "walking": false,
		"speed": randf_range(0.8, 1.25) * (0.85 + (height - 1.15) * 0.4),   # smaller children walk a bit slower
		"height": height, "phase": randf() * TAU, "sway": randf() * TAU, "reach": 0.0, "reach_t": randf_range(2.0, 8.0),
		"reach_side": 1 if randf() < 0.8 else 0,
	}

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	var paused := sim != null and sim.paused
	var others := _positions()
	for id in _bots:
		var b: Dictionary = _bots[id]
		if not paused:
			_think(id, b, delta)
			_move(b, id, delta, others)
		_look(b, delta)
		_publish(id, b, delta)

# Decide where to go next once standing time runs out: somewhere else on the floor, often not far.
func _think(id: int, b: Dictionary, delta: float) -> void:
	if b.walking:
		return
	b.wait -= delta
	if b.wait > 0.0:
		return
	if pick_target.is_valid():
		b.face = randf() * TAU
		b.wait = randf_range(2.0, 8.0)
		b.walking = true
		b.target = pick_target.call(id, b)
		return
	if randf() < 0.6:
		var pos: Vector3 = b.pos
		b.target = _clamp(pos + Vector3(randf_range(-3.0, 3.0), 0, randf_range(-3.0, 3.0)))
	else:
		b.target = _random_spot()
	b.face = randf() * TAU
	b.wait = randf_range(2.0, 8.0)
	b.walking = true

func _move(b: Dictionary, id: int, delta: float, others: Array) -> void:
	var to: Vector3 = b.target - b.pos
	to.y = 0.0
	var want := Vector3.ZERO
	if b.walking:
		if to.length() < 0.12:
			b.walking = false
		else:
			# Ease in and slow down on arrival, like a person.
			want = to.normalized() * minf(b.speed, to.length() * 1.6)
	# Personal space: step aside from anyone too close (real players too).
	var push := Vector3.ZERO
	for o in others:
		if o.id == id:
			continue
		var d: Vector3 = b.pos - o.pos
		d.y = 0.0
		var dist := d.length()
		if dist < SPACE and dist > 0.001:
			push += d / dist * (SPACE - dist) * 2.5
	want += push.limit_length(0.6)
	b.vel = b.vel.lerp(want, 1.0 - exp(-5.0 * delta))
	b.pos = _step_to(b, _clamp(b.pos + b.vel * delta))
	var speed: float = b.vel.length()
	if speed > 0.15:
		b.yaw = lerp_angle(b.yaw, atan2(-b.vel.x, -b.vel.z), 1.0 - exp(-6.0 * delta))   # body turns toward where they walk
	elif not b.walking:
		b.yaw = lerp_angle(b.yaw, b.face, 1.0 - exp(-2.0 * delta))
	b.phase += delta * speed * 5.8   # about two steps a second at walking pace

# Heads glance round on their own: at the floor, at other students, up.
func _look(b: Dictionary, delta: float) -> void:
	b.glance_t -= delta
	if b.glance_t <= 0.0:
		var walking: bool = b.vel.length() > 0.3
		b.glance_t = randf_range(0.6, 2.0) if walking else randf_range(1.0, 4.0)
		b.glance_to = randf_range(-0.35, 0.35) if walking else randf_range(-1.1, 1.1)
		b.pitch_to = randf_range(-0.2, 0.15)
		if randf() < 0.08 and not walking:
			b.pitch_to = 0.35   # look up
	b.glance = lerpf(b.glance, b.glance_to, 1.0 - exp(-4.0 * delta))
	b.pitch = lerpf(b.pitch, b.pitch_to, 1.0 - exp(-4.0 * delta))
	b.reach_t -= delta
	if b.reach_t <= 0.0:
		b.reach_t = randf_range(6.0, 16.0)
		b.reach = 1.6
	b.reach = maxf(0.0, b.reach - delta)
	b.sway += delta * 0.7

func _publish(id: int, b: Dictionary, delta: float) -> void:
	var p: Dictionary = Net.players.get(id, {})
	if p.is_empty():
		return
	# now and then a bot chats for a few seconds, so talking mouths show in desktop test mode
	b.chat = maxf(float(b.get("chat", 0.0)) - delta, 0.0)
	b.chat_wait = float(b.get("chat_wait", randf_range(3.0, 25.0))) - delta
	if b.chat_wait <= 0.0:
		b.chat = randf_range(1.5, 5.0)
		b.loud = randf_range(0.35, 0.8)
		b.chat_wait = b.chat + randf_range(8.0, 40.0)
	p.talk = float(b.get("loud", 0.5)) if b.chat > 0.0 and sin(b.chat * 3.0) > -0.6 else 0.0
	var speed: float = b.vel.length()
	var walk := clampf(speed / 1.0, 0.0, 1.0)
	# Only walking bobs the head; standing has a slow weight shift.
	var bob := absf(sin(b.phase)) * 0.035 * walk
	var sway := sin(b.sway) * 0.012 * (1.0 - walk)
	var body := Basis(Vector3.UP, b.yaw)
	var head: Vector3 = b.pos + body * Vector3(sway, 0, 0) + Vector3(0, b.height - 0.02 + bob, 0)
	var look := Basis.from_euler(Vector3(b.pitch, b.yaw + b.glance, 0))
	p.head = head
	p.hq = look.get_rotation_quaternion()
	# Hands at the sides, swinging opposite the steps; one reaches forward now and then.
	var swing := sin(b.phase) * 0.16 * walk
	var shoulder_drop: float = 0.62 * (b.height / 1.6)
	var hands := []
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var h: Vector3 = head + body * Vector3(side * 0.2, -shoulder_drop, -0.04 + swing * side)
		if b.reach > 0.0 and i == b.reach_side:
			var k := sin(clampf(b.reach / 1.6, 0.0, 1.0) * PI)   # out and back
			h = h.lerp(head + look * Vector3(side * 0.12, -0.35, -0.5), k)
		hands.append(h)
	p.lh = hands[0]
	p.rh = hands[1]

func _positions() -> Array:
	var out := []
	for id in Net.players:
		var p: Dictionary = Net.players[id]
		var pos: Vector3 = _bots[id].pos if _bots.has(id) else p.get("head", Vector3.ZERO)
		out.append({"id": id, "pos": Vector3(pos.x, 0, pos.z)})
	return out

## Where a step goes, with the game's walls (walkable): onto open floor, or along one axis of it, or nowhere.
func _step_to(b: Dictionary, next: Vector3) -> Vector3:
	var pos: Vector3 = b.pos
	if not walkable.is_valid() or walkable.call(next) or not walkable.call(pos):
		return next
	for p in [Vector3(next.x, 0, pos.z), Vector3(pos.x, 0, next.z)]:
		if walkable.call(p):
			return p
	b.vel = Vector3.ZERO
	return pos

func _random_spot() -> Vector3:
	var p := Vector3.ZERO
	for i in 20:
		p = _clamp(Vector3(randf_range(-PlayArea.half().x, PlayArea.half().x), 0, randf_range(-PlayArea.half().y, PlayArea.half().y)))
		if not walkable.is_valid() or walkable.call(p):
			break
	return p

func _clamp(p: Vector3) -> Vector3:
	var hw := PlayArea.half(EDGE).x   # inside the class's play area
	var hl := PlayArea.half(EDGE).y
	return Vector3(clampf(p.x, -hw, hw), 0, clampf(p.z, -hl, hl))

# A spot not right on top of another bot.
func _free_spot(p: Vector3) -> Vector3:
	for i in 8:
		var ok: bool = not walkable.is_valid() or walkable.call(_clamp(p))
		for id in _bots:
			if _bots[id].target.distance_to(p) < SPACE:
				ok = false
				break
		if ok:
			return _clamp(p)
		p += Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	return _clamp(p)
