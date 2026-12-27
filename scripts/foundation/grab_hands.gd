class_name GrabHands
extends Node
## Picking things up with either hand, on one headset (Grabbable, GrabSystem). Close a hand (grip) on a thing and
## it goes with the hand, held where it was touched; open the hand and it falls straight down onto the surface
## under it (surface_at), turned the way it was let go but standing upright again. Open the hand while it moves
## (faster than GrabSystem.THROW_MIN) and it is thrown: it flies the arc every headset works out the same way
## (GrabSystem.fly), softly capped in speed and kept off classmates' heads. A soft glow shows what a hand would pick
## up, and a small buzz says it's in hand.
##
## What headset tests taught it:
##   - a generous reach (REACH): children's hands are small and their grabs quick;
##   - hysteresis on the grip (close past GRAB, open below LET_GO), so a wobbly squeeze never drops a thing;
##   - a shared thing is taken at once on this headset, so it feels instant, and given up if the class's rules say
##     another student got there first;
##   - something let go outside the play area (PlayArea) goes back where it was found.
##
## Each headset has one, made by main.gd for every player. A game listens to picked and dropped, and may set
## surface_at for its own tables and shelves.

const REACH := 0.12          # metres from the hand to a thing's box that still counts as touching it
const GRAB := 0.6            # grip above this closes the hand
const LET_GO := 0.35         # and below this opens it
const GRAVITY := 9.8
const THROW_WINDOW := 0.08   # seconds of hand movement a throw's speed is measured over
const HEAD_R := 0.35         # metres round a head (across) that a throw must keep out of
const HEAD_BELOW := 0.45     # from the chin
const HEAD_ABOVE := 0.3      # to above the hair
const UNCONFIRMED := 2.5      # seconds a hand keeps a shared thing the class's rules don't say it holds (its grab may be on its way)
const OWN_HEAD_AFTER := 0.35 # seconds before a throw counts against the thrower's own head (a toss straight up)

signal picked(thing: Grabbable, hand: int)
signal dropped(thing: Grabbable, hand: int)
## A thing came down on this headset's view (a drop, or a throw at the end of its flight), anybody's. mine: this
## student let it go. speed: m/s when it hit (a sound's loudness).
signal landed(thing: Grabbable, speed: float, mine: bool)
## A shared thing broke or splatted where it landed (GrabSystem.set_landing), once on every headset: draw the
## pieces and play the sound at `at`. It stays hidden until it's whole again at home. number: which break this is.
signal broke(thing: Grabbable, how: String, at: Vector3, number: int)

var player: Player
## The height a thing let go at (x, z) from height y lands on: Callable(p: Vector2, from_y: float) -> float.
## Unset, things land on the floor (y = 0). A game with tables sets it.
var surface_at := Callable()
## How fast each hand was moving the last time it let go (m/s), for a game that flies its own copies itself (a hook).
var let_go_speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Where a thing sits in the hand when picked up: Callable(thing: Grabbable, hand: int, hand_xf: Transform3D) ->
## Variant. Return a Transform3D (the thing's transform relative to hand_xf) to snap it into a set grip, the way a
## sword or a bow is held; return null to keep it where it was touched (the default).
var hold_at := Callable()
## A thing that stays in the hand when the hand opens: Callable(thing: Grabbable, hand: int) -> bool. Return true when
## the game used the opening itself (a throw of one star from a pouch of them), so the thing isn't let go. Unset,
## opening the hand always lets go.
var keep_on_open := Callable()

var _held: Array = [null, null]           # the Grabbable in each hand
var _grip_xf: Array = [Transform3D.IDENTITY, Transform3D.IDENTITY]   # thing relative to the hand when picked up
var _closed := [false, false]
var _both := -1                           # the hand that has a thing the two of them carry (Grabbable.two_hands), or -1
var _since := [0, 0]                      # when each hand picked up what it holds (ms)
var _near: Array = [null, null]           # what each hand would pick up if it closed now (glowing)
var _falling := {}                        # thing -> [speed, landing height]
var _shared := {}                         # the class's GrabSystem state: {"held": {...}, "placed": {...}}
var _hands_by_seat := {}                  # seat -> [left hand, right hand] positions, from the snapshot
var _heads_by_seat := {}                  # seat -> head position, from the snapshot
var _aims_by_seat := {}                   # seat -> the way they point what they hold (Grabbable.aims), from the snapshot
var _track: Array = [[], []]              # each hand's held thing: [[usec, position], ...] over THROW_WINDOW
var _flights := {}                        # thing -> {fl: GrabSystem.fly(), tau: s, t0: class time or -1, mine}
var _landed_here := {}                    # thing -> t0 of a flight that ended here before the class's rules caught up
var _hidden := {}                         # thing -> true: hidden here because it's broken (GrabSystem gone)
var _gone_seen := {}                      # id -> the break number already drawn for it
var _first_state := true                  # joining: things already in pieces aren't broken again

## The thing in hand i (0 left, 1 right), or null.
func held(i: int) -> Grabbable:
	return _held[i]

## Hand i holds something, or helps carry what the other hand has.
func busy(i: int) -> bool:
	return _held[i] != null or _both == 1 - i

func _ready() -> void:
	HandModel.grip_for = _grip_pose
	HandModel.turn_for = _hand_turn
	Net.state_received.connect(_on_state)
	Net.snapshot_received.connect(_on_snapshot)

func _exit_tree() -> void:
	HandModel.grip_for = Callable()
	HandModel.turn_for = Callable()

func _grip_pose(i: int) -> String:
	var t: Grabbable = _held[_both if _both >= 0 else i]
	return t.pose if t and is_instance_valid(t) else ""

func _hand_turn(i: int) -> float:
	var t: Grabbable = _held[i]
	return t.hand_turn if t and is_instance_valid(t) else 0.0

func _process(delta: float) -> void:
	if player == null or player.rig == null:
		# a spectator screen (no hands of its own): things still fall and follow classmates' hands
		_fall(delta)
		_fly(delta)
		_follow_others(delta)
		return
	var bits := 0
	var aim := Vector3.ZERO
	for i in 2:
		var g := player.rig.grip(i)
		var hand: Transform3D = player.rig.hold(i)
		if not _closed[i] and g > GRAB:
			_closed[i] = true
			if not busy(i) or _held[i] and not is_instance_valid(_held[i]):
				_pick(i, hand)
		elif _closed[i] and g < LET_GO:
			_closed[i] = false
			if _both == 1 - i:     # it is too heavy for the other hand alone
				_drop(1 - i, false, false)
				continue
			var kept: Grabbable = _held[i]
			if not (kept and is_instance_valid(kept) and keep_on_open.is_valid() and bool(keep_on_open.call(kept, i))):
				_drop(i)
		var t: Grabbable = _held[i]
		if t:
			if not is_instance_valid(t):
				_held[i] = null
				_both = -1
				continue
			if _both == i:
				var l := player.rig.hold(0).origin
				var r := player.rig.hold(1).origin
				if l.distance_to(r) > t.size.length() + REACH * 4.0:     # a hand has slipped off it
					_drop(i, false, false)
					continue
				t.global_transform = _between(t, l, r)
			else:
				t.global_transform = hand * _grip_xf[i]
			_track_hand(i, t.global_position)
			bits |= 1 << i
			if t.aims:
				aim = -t.global_basis.z.normalized()
		_glow(i, null if _closed[i] else _nearest(hand.origin))
	player.hold_bits = 3 if _both >= 0 else bits
	player.aim = aim
	_fall(delta)
	_fly(delta)
	_follow_others(delta)

func _nearest(p: Vector3) -> Grabbable:
	var best: Grabbable = null
	var best_d := REACH
	for t in Grabbable.all:
		if t in _held or not t.is_visible_in_tree() or not t.usable or _taken_by_other(t):
			continue
		var d := t.distance_to(p)
		if d <= best_d:
			best = t
			best_d = d
	return best

func _glow(i: int, t: Grabbable) -> void:
	if _near[i] == t:
		return
	if _near[i] and is_instance_valid(_near[i]) and _near[i] != _near[1 - i]:
		(_near[i] as Grabbable).highlight(false)
	_near[i] = t
	if t:
		t.highlight(true)
		player.rig.haptic(i, 0.08, 0.02)   # a faint tick: this one is in reach

## Where a thing carried in both hands is: halfway between them, its long side from one to the other, always upright.
static func _between(t: Grabbable, l: Vector3, r: Vector3) -> Transform3D:
	var d := Vector3(r.x - l.x, 0, r.z - l.z)
	var yaw := atan2(d.x, d.z) if d.length() > 0.05 else t.rotation.y
	if t.size.x > t.size.z:
		yaw += PI * 0.5
	return Transform3D(Basis(Vector3.UP, yaw), (l + r) * 0.5 - Vector3(0, t.size.y * 0.5, 0))

func _pick(i: int, hand: Transform3D) -> void:
	var best := _nearest(hand.origin)
	if best == null:
		return
	if best.two_hands:     # both hands have to be on it, closed and empty
		var o := 1 - i
		if _held[o] != null or player.rig.grip(o) < GRAB or best.distance_to(player.rig.hold(o).origin) > REACH * 1.5:
			player.rig.haptic(i, 0.5, 0.08)
			return
		_both = i
	_falling.erase(best)
	_flights.erase(best)   # caught in the air
	_landed_here.erase(best)
	_track[i] = []
	best.highlight(false)
	_held[i] = best
	_since[i] = Time.get_ticks_msec()
	_grip_xf[i] = hand.affine_inverse() * best.global_transform
	if hold_at.is_valid():
		var snap: Variant = hold_at.call(best, i, hand)
		if snap is Transform3D:
			_grip_xf[i] = snap
	if best.shared:
		Net.send_event("grab", {"id": best.id, "hand": i})
	player.rig.haptic(i, 0.35, 0.05)
	picked.emit(best, i)

func _drop(i: int, quiet := false, can_throw := true) -> void:
	var t: Grabbable = _held[i]
	if t == null:
		return
	_held[i] = null
	if _both == i:
		_both = -1
	var v := _hand_speed(i)
	let_go_speed[i] = v
	_track[i] = []
	if not is_instance_valid(t) or quiet:
		return   # quiet: another student has it now, and it follows their hand from here
	# upright again, facing the way it was let go
	var fwd := t.global_transform.basis.z
	var yaw := atan2(fwd.x, fwd.z) if Vector2(fwd.x, fwd.z).length() > 0.2 else t.rotation.y
	var p := t.global_position
	var land := float(surface_at.call(Vector2(p.x, p.z), p.y)) if surface_at.is_valid() else 0.0
	var off_floor := not PlayArea.inside(p, -GrabSystem.OVER)
	if off_floor:
		_go_home(t)
		if t.shared:
			Net.send_event("home", {"id": t.id})
	elif can_throw and t.throwable and v.length() >= GrabSystem.THROW_MIN and _throw(t, p, yaw, v):
		pass
	else:
		t.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
		_falling[t] = [0.0, land, true]
		if t.shared:
			Net.send_event("drop", {"id": t.id, "p": [snappedf(p.x, 0.001), snappedf(land, 0.001), snappedf(p.z, 0.001), snappedf(yaw, 0.001)],
				"h": snappedf(p.y, 0.001)})
	dropped.emit(t, i)

# ------------------------------------------------------------------ throwing
func _track_hand(i: int, p: Vector3) -> void:
	var now := Time.get_ticks_usec()
	var tr: Array = _track[i]
	tr.append([now, p])
	while tr.size() > 2 and now - int(tr[1][0]) > int(THROW_WINDOW * 1e6):
		tr.pop_front()

## How fast the thing in hand i was moving when it was let go (m/s), over the last THROW_WINDOW.
func _hand_speed(i: int) -> Vector3:
	var tr: Array = _track[i]
	if tr.size() < 2:
		return Vector3.ZERO
	var a: Array = tr[0]
	var b: Array = tr[tr.size() - 1]
	var dt := float(int(b[0]) - int(a[0])) / 1e6
	return ((b[1] as Vector3) - (a[1] as Vector3)) / dt if dt > 0.005 else Vector3.ZERO

## Throw t from p at hand speed v: softly capped, made to fall short of any head, then flown here at once and sent
## so every headset flies it the same way. false: no safe throw (it just drops).
func _throw(t: Grabbable, p: Vector3, yaw: float, v: Vector3) -> bool:
	var how := str(GrabSystem.landing_of(t.id)[0])
	var vel := _safe_speed(p, GrabSystem.soft_speed(v), how)
	if vel.length() < GrabSystem.THROW_MIN:
		return false
	vel = vel.snappedf(0.001)
	var f := p.snappedf(0.001)
	var fl := GrabSystem.fly(f, vel, how, surface_at)
	t.global_transform = Transform3D(Basis(Vector3.UP, yaw), f)
	_flights[t] = {"fl": fl, "tau": 0.0, "t0": -1.0, "mine": true}
	if t.shared:
		Net.send_event("drop", {"id": t.id, "f": [f.x, f.y, f.z, snappedf(yaw, 0.001)], "v": [vel.x, vel.y, vel.z]})
	return true

## A throw that would pass through a head (a classmate's, or the thrower's own once it has had time to come back
## down) is made slower until it falls short; if it still would, it isn't thrown at all.
func _safe_speed(p: Vector3, v: Vector3, how: String) -> Vector3:
	var heads: Array = []   # [position, from time]
	for seat in _heads_by_seat:
		if int(seat) != player.seat:
			heads.append([_heads_by_seat[seat], 0.0])
	if player and player.rig and player.rig.head:
		heads.append([player.rig.head_pos(), OWN_HEAD_AFTER])
	var vel := v
	for k in 6:
		if not hits_head(GrabSystem.fly(p, vel, how, surface_at), heads):
			return vel
		vel *= 0.7
	return Vector3.ZERO

## Does a flight (GrabSystem.fly) pass through any of heads ([[position, from time]])? Static, for the tests.
static func hits_head(fl: Dictionary, heads: Array) -> bool:
	if heads.is_empty():
		return false
	var tau := 0.0
	while tau <= float(fl.dur):
		var q := GrabSystem.at(fl, tau)
		for h: Array in heads:
			var c: Vector3 = h[0]
			if tau >= float(h[1]) and Vector2(q.x - c.x, q.z - c.z).length() < HEAD_R \
					and q.y > c.y - HEAD_BELOW and q.y < c.y + HEAD_ABOVE:
				return true
		tau += 0.02
	return false

## Things in the air: along their flight, then resting where it ends.
func _fly(delta: float) -> void:
	for t: Grabbable in _flights.keys():
		if not is_instance_valid(t):
			_flights.erase(t)
			continue
		var f: Dictionary = _flights[t]
		f.tau = float(f.tau) + delta
		var fl: Dictionary = f.fl
		(t as Node3D).global_position = GrabSystem.at(fl, float(f.tau))
		if float(f.tau) >= float(fl.dur):
			_flights.erase(t)
			if t.shared:
				_landed_here[t] = float(f.t0)
			landed.emit(t, float(fl.speed), bool(f.mine))

## Make hand i let go of what it holds, as if the grip opened (a game uses it when a thing snaps into place). The
## hand stays closed until the grip really opens, so it doesn't grab again.
func let_go(i: int) -> void:
	_drop(i, false, false)

## Take what hand i holds out of it without letting it go: the player puts it on (GrabSystem.wear), and the game places it.
func give_up(i: int) -> void:
	_held[i] = null
	if _both == i:
		_both = -1
	_track[i] = []

## Put a thing into an empty hand just as it is now (taken off again). The game tells the class's rules itself.
func take(t: Grabbable, i: int) -> void:
	_falling.erase(t)
	_flights.erase(t)
	_track[i] = []
	_closed[i] = true
	_held[i] = t
	_since[i] = Time.get_ticks_msec()
	_grip_xf[i] = player.rig.hold(i).affine_inverse() * t.global_transform
	player.rig.haptic(i, 0.35, 0.05)

## Stop a thing falling (a listener put it somewhere itself).
func settle(t: Grabbable) -> void:
	_falling.erase(t)
	_flights.erase(t)

func _go_home(t: Grabbable) -> void:
	_falling.erase(t)
	_flights.erase(t)
	t.global_transform = t.home

func _fall(delta: float) -> void:
	for t in _falling.keys():
		if not is_instance_valid(t):
			_falling.erase(t)
			continue
		var f: Array = _falling[t]
		f[0] = float(f[0]) + GRAVITY * delta
		var y := (t as Node3D).global_position.y - float(f[0]) * delta
		var done := y <= float(f[1])
		if done:
			y = float(f[1])
			_falling.erase(t)
		(t as Node3D).global_position.y = y
		if done:
			landed.emit(t, float(f[0]), f.size() > 2)

# ------------------------------------------------------------------ what the rest of the class is doing
func _on_state(st: Dictionary) -> void:
	var g: Variant = st.get("systems", {}).get("grab", {})
	_shared = g if g is Dictionary else {}
	var held_now: Dictionary = _shared.get("held", {})
	var placed_now: Dictionary = _shared.get("placed", {})
	var flying_now: Dictionary = _shared.get("flying", {})
	var gone_now: Dictionary = _shared.get("gone", {})
	var class_t := float(st.get("t", 0.0))
	var first := _first_state
	_first_state = false
	for t in Grabbable.all:
		if not t.shared:
			continue
		var mine := t in _held
		if gone_now.has(t.id):
			var gn: Array = gone_now[t.id]
			var n := int(gn[4])
			var at := Vector3(float(gn[0]), float(gn[1]), float(gn[2]))
			if int(_gone_seen.get(t.id, -1)) != n:
				_gone_seen[t.id] = n
				if not first:
					broke.emit(t, str(gn[5]), at, n)
			if not mine:
				_flights.erase(t)
				_falling.erase(t)
				t.global_position = at
				if t.visible:
					t.visible = false
					_hidden[t] = true
			continue
		elif _hidden.has(t):
			_hidden.erase(t)
			t.visible = true
		if not flying_now.has(t.id):
			_landed_here.erase(t)
		if flying_now.has(t.id) and not mine:
			var e: Array = flying_now[t.id]
			if _landed_here.has(t):
				var l0 := float(_landed_here[t])
				if l0 < 0.0 or is_equal_approx(l0, float(e[1])):
					t.holder = -1
					continue   # down already here: it rests until the class's rules land it too
				_landed_here.erase(t)
			var f: Dictionary = _flights.get(t, {})
			if f.is_empty() or (float(f.t0) >= 0.0 and not is_equal_approx(float(f.t0), float(e[1]))):
				# someone else's throw (or one this headset missed the start of): fly it from where it is by now
				var fl := GrabSystem.flight_of(e, surface_at)
				_falling.erase(t)
				_flights[t] = {"fl": fl, "tau": clampf(class_t - float(e[1]), 0.0, float(fl.dur)), "t0": float(e[1]),
					"mine": false}
			elif float(f.t0) < 0.0:
				f.t0 = float(e[1])   # this student's own throw: already flying here since it left the hand
			t.holder = -1
			continue
		if held_now.has(t.id):
			var h: Array = held_now[t.id]
			var seat := int(h[0])
			t.holder = seat * 2 + int(h[1])
			t.worn = h.size() > 2
			if not mine:
				_flights.erase(t)   # caught
			if mine and player and seat != player.seat:
				# another student's grab reached the class first: give it up without telling anyone
				_drop(_held.find(t), true)
		else:
			t.holder = -1
			t.worn = false
			if mine and Time.get_ticks_msec() - int(_since[_held.find(t)]) > UNCONFIRMED * 1000.0:
				# the rules took it back (this headset dropped off for a moment, or everything was put away): let go of it
				_drop(_held.find(t), true)
				mine = false
			if mine or _falling.has(t) or _flights.has(t):
				continue
			if placed_now.has(t.id):
				var p: Array = placed_now[t.id]
				var xf := Transform3D(Basis(Vector3.UP, float(p[3])), Vector3(float(p[0]), float(p[1]), float(p[2])))
				if not xf.is_equal_approx(t.global_transform):
					t.global_transform = xf
			elif not t.home.is_equal_approx(t.global_transform):
				t.global_transform = t.home

func _taken_by_other(t: Grabbable) -> bool:
	return t.shared and t.holder >= 0 and (t.holder >> 1) != (player.seat if player else 0)

func _on_snapshot(players: Array) -> void:
	_hands_by_seat.clear()
	_heads_by_seat.clear()
	_aims_by_seat.clear()
	for p in players:
		_hands_by_seat[int(p.seat)] = [p.lh, p.rh]
		_heads_by_seat[int(p.seat)] = p.head
		_aims_by_seat[int(p.seat)] = p.get("aim", Vector3.ZERO)

## Things classmates hold follow their hands. The snapshot says where a hand is, and how it is turned only for a thing that points.
func _follow_others(delta: float) -> void:
	for t in Grabbable.all:
		if t.aims and (t.holder < 0 or t in _held):
			t.aimed = false
		if t.holder < 0 or t in _held or not _taken_by_other(t):
			continue
		var hands: Array = _hands_by_seat.get((t.holder >> 1), [])
		if hands.size() == 2:
			var hp: Vector3 = hands[t.holder % 2]
			if t.two_hands:
				t.global_transform = _between(t, hands[0], hands[1])
				continue
			if t.worn:
				hp = _heads_by_seat.get((t.holder >> 1), hp)
			var aim: Vector3 = _aims_by_seat.get((t.holder >> 1), Vector3.ZERO) if t.aims and not t.worn else Vector3.ZERO
			if aim != Vector3.ZERO:
				var b := Basis.looking_at(aim, Vector3.UP if absf(aim.y) < 0.999 else Vector3.BACK)
				var to := Transform3D(b, hp + b * t.from_hand)
				# twenty snapshots a second, drawn as one smooth move
				t.global_transform = t.global_transform.orthonormalized().interpolate_with(to, 1.0 - exp(-delta * 25.0)) if t.aimed else to
				t.aimed = true
				continue
			t.aimed = false
			t.global_position = hp - Vector3(0, t.size.y * 0.5, 0)
