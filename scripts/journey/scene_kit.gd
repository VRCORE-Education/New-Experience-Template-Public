class_name SceneKit
extends Node3D
## One scene's own copies on one student's headset: its movers on their paths, the pieces to carry, the take-apart
## sets, its stations' signs and its door, all built from the scene's plan (ScenePlan). JourneyPlay runs it, keeps
## where the student is and passes it their hands. Each student has their own copy of everything;
## the shared rules (JourneySystem) only hear what the student did: marks earned, tries at answers, what they hold.
##
##   catch      close a hand on a mover: it is found, and grows to its study size with an "N times bigger than real" tag
##   pull apart hold it in one hand, close the other on it and move the hands apart; together again closes it
##   jobs       with it pulled apart, close the free hand on a part and carry it to the job it does
##   carry      a piece to its station: right clicks in, wrong shows a hint and floats back
##   let go     it floats back to where it was picked up (a mover then carries on its loop); thrown, it flies first
##
## A plain scene needs no kit of its own. A scene with something special extends this and fills in the hooks at the
## bottom; a special activity also says in play_through() how it is finished, so tools/journey_check.gd can play it.

const PULL_REACH := 0.3     # metres from the held thing's middle where the other hand closing starts a pull
const PULL_FULL := 0.22     # metres further apart the hands move to pull it all the way apart
const FLOAT_S := 1.1        # seconds to float home
const PART_REACH := 0.1
const JOB_R := 0.2
const MIN_BOX := 0.14
const GOLDEN := 0.6180339887

var play: JourneyPlay
var plan: ScenePlan
var world: JourneyWorld          # the scene's scenery (every machine with a screen), or null
var place := -1            # its row in Journey.places
var key_name := ""         # its marks' key in the shared state, "" for a hallway (nothing there reaches the rules)
var shared := true
var things := {}           # id -> {g, kind: mover | piece | apart | ..., spec, ta, ...}
var marks: Array = []      # this student's marks here (the class's, plus any sent and not back yet)
var door := false          # the way out is open (core jobs done)
var _sent := {}
var _floats := {}          # id -> {from, to, t, trail, node, dur}
var _flights := {}         # id -> {node, vel, spin, to, rest, bounced}: thrown, flying before it floats home
var _pull := {}            # {id, hand, d0, s0}
var _carry := {}           # {hand, node, id, part, label, from}
var _job_done := {}        # job index -> its placed part
var _loops: Array = []     # this place's steady sounds, playing only while the student is here
## A held piece shows a faint dotted line on the ground from where it was picked up to the station it belongs to
## (River's Edge). Pointing at the station's middle, never at one answer spot, so it shows where
## to go without giving the answer away. On in every scene and hallway; way_to() says where a kit's own pieces go.
var way_lines := true
var _way: MultiMeshInstance3D
var _hint := {}            # station id -> seconds left showing a hint on its sign
var _signs_due := true     # something changed: the stations' signs are written again next frame
var _thrown := Vector3.ZERO  # how fast the hand moved when it let go, while a drop is worked out (_go_home)

## The words on a caught animal's tag, the same in every scene ("10 times bigger than real").
static func size_words(times: int) -> String:
	if times <= 1:
		return "Real size"
	return "%d times bigger than real" % times

func setup(p: JourneyPlay, w: JourneyWorld, place_no: int) -> SceneKit:
	play = p
	world = w
	place = place_no
	plan = Journey.plan_of(place)
	key_name = Journey.key_of(place)
	shared = key_name != ""
	return self

func _ready() -> void:
	build()

func build() -> void:
	if plan:
		_build_movers()
		_build_pieces()
		_build_take_aparts()
	_build_extra()
	_build_labels()

## Whether the student is here.
func here() -> bool:
	return play != null and play.place == place

func class_t() -> float:
	return play.class_t if play else 0.0

# ------------------------------------------------------------------ building this student's own copies
func _grabbable(id: String, box: AABB, s: float) -> Grabbable:
	var size := Vector3(maxf(box.size.x * s, MIN_BOX), maxf(box.size.y * s, MIN_BOX), maxf(box.size.z * s, MIN_BOX))
	var g := Grabbable.make(id, size, false)
	g.throwable = false
	add_child(g)
	return g

func _build_movers() -> void:
	var seat := maxi(Net.my_seat, 0)
	for i in plan.movers().size():
		var a: Dictionary = plan.movers()[i]
		var ta := TakeApart.make(a.model)
		if ta == null:
			push_warning("[journey] missing mover " + str(a.model))
			continue
		var box := ModelKit.stand_on_base(ta.model)
		var life := float(a.get("life", 1.0))
		ta.scale = Vector3.ONE * life
		var g := _grabbable("m_" + str(a.id), box, life)
		g.add_child(ta)
		var path := MoverPath.make(a)
		# each student's copy may start at its own point on the same path, so a class spreads round it
		var off := 0.0
		if bool(a.get("per_seat", false)):
			off = fposmod(float(seat) * GOLDEN, 1.0) * path.total_t
		g.global_transform = path.pose_at(-off)
		var tag: TextBoard = null
		if int(a.get("times", 1)) > 1 or a.has("tag"):
			# a plan may give its own words, as for an animal shown smaller than real
			tag = TextBoard.tag(str(a.get("tag", SceneKit.size_words(int(a.get("times", 1))))), 1.0)
			tag.top_level = true
			tag.turn_to_reader()
			tag.visible = false
			add_child(tag)
		things[g.id] = {"g": g, "kind": "mover", "i": i, "spec": a, "ta": ta, "path": path, "off": off, "held": false,
			"motion": PartMotion.make(str(a.model), ta),
			"caught_t": 0.0, "catch_xf": Transform3D.IDENTITY, "scale": life, "want_scale": life, "apart": false,
			"want_spread": 0.0, "tag": tag, "box_h": box.size.y}

func _build_pieces() -> void:
	for p: Dictionary in plan.pieces():
		var s := float(p.get("scale", 1.0))
		var holder := Node3D.new()
		var ta: TakeApart = null
		var model: Node3D
		if p.has("apart"):
			ta = TakeApart.make(p.model)
			model = ta.model if ta else null
		else:
			model = ModelKit.load_any(p.model)
		if model == null:
			push_warning("[journey] missing piece " + str(p.model))
			continue
		if ta:
			holder = ta
		else:
			holder.add_child(model)
		var box := ModelKit.stand_on_base(model)
		holder.scale = Vector3.ONE * s
		var g := _grabbable(str(p.id), box, s)
		g.add_child(holder)
		var at: Vector3 = plan.spot(p.at)
		g.global_transform = Transform3D(Basis(Vector3.UP, float(p.get("yaw", 0.0))), at)
		g.set_home(g.global_transform)
		things[g.id] = {"g": g, "kind": "apart" if ta else "piece", "spec": p, "ta": ta, "placed": false, "held": false,
			"apart": false, "want_spread": 0.0, "scale": s, "want_scale": s}

func _build_take_aparts() -> void:
	for t: Dictionary in plan.take_aparts():
		var ta := TakeApart.make(t.model)
		if ta == null:
			continue
		var box := ModelKit.stand_on_base(ta.model)
		var s := float(t.get("scale", 1.0))
		ta.scale = Vector3.ONE * s
		var g := _grabbable(str(t.id), box, s)
		g.add_child(ta)
		g.global_transform = Transform3D(Basis(Vector3.UP, float(t.get("yaw", 0.0))), take_apart_spot(t))
		g.set_home(g.global_transform)
		things[g.id] = {"g": g, "kind": "apart", "spec": t, "ta": ta, "held": false, "apart": false, "want_spread": 0.0,
			"scale": s, "want_scale": s}

# ------------------------------------------------------------------ the class's state
## This student's marks here, from the class's Journey state plus any sent and not back yet.
func on_state(js: Dictionary) -> void:
	if key_name == "":
		return
	var theirs := JourneySystem.marks_of(js, Net.my_seat, key_name)
	for m in theirs:
		_sent.erase(m)
	marks = theirs.duplicate()
	for m in _sent:
		if not m in marks:
			marks.append(m)

## Usable things, placed pieces, the door and the achievement, from this student's marks and the track switches.
func refresh(live: bool) -> void:
	var on_here := here()
	for id in things:
		var t: Dictionary = things[id]
		var g: Grabbable = t.g
		var tr := str(t.spec.get("track", "always"))
		var on := on_here and play.track_on(tr)
		if t.kind == "piece":
			var m: int = plan.mark(ScenePlan.piece_mark(t.spec)) if plan and shared else -1
			if m >= 0 and m in marks and not t.placed and not t.held:
				_place_piece(t, _slot_for(t.spec), false)
			on = on and not t.placed
		on = on and _usable(id, t)
		g.usable = on
	_refresh_extra(live)
	_signs_due = true
	if plan == null or not shared:
		return
	var open: bool = plan.core_done(marks)
	if open != door:
		door = open
		_set_door(open, live and on_here)
	if on_here and not plan.mark("achievement") in marks and plan.all_done(marks, play.tracks_on()):
		_mark("achievement")
		if live and play.player and play.player.rig:
			GameSounds.play(self, "achievement", play.player.rig.head_pos())
			burst(play.player.rig.head_pos() + Vector3(0, -0.2, 0))

# ------------------------------------------------------------------ marks and tries (to the shared rules)
func _mark(name: String) -> void:
	_signs_due = true
	if not shared or plan == null:
		return
	var m: int = plan.mark(name)
	if m < 0 or m in marks:
		return
	marks.append(m)
	_sent[m] = true
	Net.send_event("mark", {"s": place, "m": m})

func has_mark(name: String) -> bool:
	return plan != null and plan.mark(name) in marks

func _try(answer: String, ok: bool, wrong := -1) -> void:
	if not shared or plan == null:
		return
	var k: int = plan.answer(answer)
	if k < 0:
		return
	Net.send_event("try", {"s": place, "k": k, "ok": 1 if ok else 0, "w": wrong})

func _hold(hand: int, id: String, apart := false) -> void:
	if shared:
		Net.send_event("hold", {"h": hand, "o": id, "a": 1 if apart else 0})

# ------------------------------------------------------------------ every frame
## Animals on their paths, things growing, opening and closing, things floating home.
func animate(delta: float) -> void:
	var k := 1.0 - exp(-delta * 8.0)
	var ct := class_t()
	for id in things:
		var t: Dictionary = things[id]
		var g: Grabbable = t.g
		if t.kind == "mover" and not t.held and not _floats.has(id) and not _flights.has(id):
			g.global_transform = (t.path as MoverPath).pose_at(ct - float(t.off))
		var ta: TakeApart = t.get("ta")
		if ta == null:
			continue
		if t.has("want_scale") and absf(float(t.scale) - float(t.want_scale)) > 0.0005:
			t.scale = lerpf(float(t.scale), float(t.want_scale), k)
			ta.scale = Vector3.ONE * float(t.scale)
		if (_pull.is_empty() or _pull.id != id) and absf(ta.spread - float(t.want_spread)) > 0.001:
			ta.spread = lerpf(ta.spread, float(t.want_spread), k)
		if not _move_parts(id, t, ta, ct, delta):
			if bool(t.get("spec", {}).get("follow", false)) and t.kind == "mover" and not t.held and not _floats.has(id) and not _flights.has(id):
				# a snake's body follows its head along the path (its loop turns it round properly)
				var path: MoverPath = t.path
				var head := path.distance_at(ct - float(t.off))
				# eased onto the path for half a second after a hand or a float lets it go, then exactly on it
				t.follow_in = minf(1.0, float(t.get("follow_in", 1.0)) + delta * 2.0)
				ta.follow(path.at_distance, head, float(t.scale), k if float(t.follow_in) < 1.0 else 1.0)
			else:
				t.follow_in = 0.0
				ta.wave(ct)
		var tag: TextBoard = t.get("tag")
		if tag and tag.visible:
			tag.global_position = g.global_position + Vector3(0, float(t.box_h) * float(t.scale) + 0.12, 0)
	_fly(delta)
	for id in _floats.keys():
		var f: Dictionary = _floats[id]
		f.t = float(f.t) + delta / float(f.get("dur", FLOAT_S))
		var u := smoothstep(0.0, 1.0, minf(float(f.t), 1.0))
		var from: Transform3D = f.from
		var to: Transform3D = f.to
		var p := from.origin.lerp(to.origin, u) + Vector3(0, sin(PI * u) * 0.25, 0)
		var node: Node3D = (things[id].g if things.has(id) else f.node) as Node3D
		if is_instance_valid(node):
			# the turn and the size apart: a part of a bigger model (life 2.0) floats home at its size
			var turn := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), u)
			node.global_transform = Transform3D(Basis(turn).scaled_local(from.basis.get_scale().lerp(to.basis.get_scale(), u)), p)
		if float(f.t) >= 1.0:
			_floats.erase(id)
			if is_instance_valid(f.trail):
				(f.trail as Node).queue_free()
			if things.has(id):
				var t: Dictionary = things[id]
				if t.kind == "mover":
					t.off = float(t.off) + (ct - float(t.caught_t))   # carries on its loop from the catch spot
				_floated_home(id, t)
			elif is_instance_valid(node):
				node.queue_free()
	for id in _hint.keys():
		_hint[id] = float(_hint[id]) - delta
		if float(_hint[id]) <= 0.0:
			_hint.erase(id)
			_signs_due = true
	_frame_extra(delta)
	_show_labels()
	if _signs_due:
		_signs_due = false
		_update_signs()

# ------------------------------------------------------------------ what each waiting piece is
## Words over a piece while it waits, saying what it is or what it is for ("it wasn't clear which
## one"): a plan gives them as the piece's "label". Gone while it is held, flying home or placed.
func _build_labels() -> void:
	for id in things:
		var t: Dictionary = things[id]
		if t.has("label_tag") or not t.has("spec") or str(t.spec.get("label", "")) == "":
			continue
		var g: Grabbable = t.g
		var b := TextBoard.tag(str(t.spec.label), 1.0)
		b.top_level = true
		b.turn_to_reader()
		b.visible = false
		add_child(b)
		t.label_tag = b
		t.label_up = float(t.spec.get("label_lift", g.size.y + 0.1))

func _show_labels() -> void:
	var on := here()
	for id in things:
		var t: Dictionary = things[id]
		var b: TextBoard = t.get("label_tag")
		if b == null:
			continue
		var g: Grabbable = t.g
		var show: bool = on and g.usable and g.visible and not t.held and not _floats.has(id) and not _flights.has(id)
		if show and t.has("label_up"):
			b.global_position = g.global_position + Vector3(0, float(t.label_up), 0)
		if b.visible != show:
			b.visible = show

# ------------------------------------------------------------------ what to do next at each station
## Each station's sign says what to do next there, then that it is done, from what this student has done.
## A wrong try shows a hint on the sign for a few seconds. The
## words are the plan's (STATIONS "first", "more", "done", "hint"); a kit with something special overrides station_words().
const HINT_S := 6.0

func _signs() -> Dictionary:
	return world.station_signs if is_instance_valid(world) else {}

func _count(names: Array) -> int:
	var n := 0
	for m in names:
		if has_mark(str(m)):
			n += 1
	return n

## The marks a station's activities earn, with the tracks that are on.
func station_marks(id: String) -> Array:
	var out: Array = []
	for j: Dictionary in plan.jobs():
		if str(j.station) == id and play.track_on(str(j.get("track", "always"))):
			out.append(str(j.id))
	for p: Dictionary in plan.pieces():
		if plan.station_of(p) == id and ScenePlan.piece_mark(p) != "" and play.track_on(str(p.get("track", "always"))):
			out.append(ScenePlan.piece_mark(p))
	return out

## The words a station's sign shows now, and whether the station is done: [words, done]. "" leaves the sign as it is.
func station_words(id: String) -> Array:
	var st: Dictionary = plan.stations().get(id, {}) if plan else {}
	var want := station_marks(id) if plan else []
	var n := _count(want)
	if want.is_empty():
		return ["", false]
	if n >= want.size():
		return [str(st.get("done", "All done here. Well done")), true]
	if n > 0:
		var more := str(st.get("more", "%d of %d done"))
		return [more % [n, want.size()] if more.count("%d") == 2 else more, false]
	return [str(st.get("first", "")), false]

func _update_signs() -> void:
	var sg := _signs()
	for id in sg:
		if float(_hint.get(id, 0.0)) > 0.0:
			continue
		var w := station_words(str(id))
		if str(w[0]) == "":
			continue
		var b: TextBoard = sg[id]
		b.set_title(str(w[0]))
		b.set_done(bool(w[1]))

## Shows a hint on a station's sign for a few seconds, then its usual words again.
func hint(id: String, words: String, secs := HINT_S) -> void:
	var sg := _signs()
	if not sg.has(id):
		return
	_hint[id] = secs
	(sg[id] as TextBoard).set_title(words)
	(sg[id] as TextBoard).set_done(false)

## The animal's own animation (PartMotion: Mesh2Motion clips): walking, flying or swimming while it goes along its
## path, resting clips while it waits, a calm one while held. Pulled apart (or being pulled), every part goes back to
## the built pose so the take-apart moves it from there. False when no clip plays (the anaconda's path bends it).
func _move_parts(id: String, t: Dictionary, ta: TakeApart, ct: float, delta: float) -> bool:
	var mo: PartMotion = t.get("motion")
	if mo == null or not ta.is_visible_in_tree():
		return false
	if bool(t.spec.get("follow", false)) and ta.spread <= 0.005 and not bool(t.get("apart", false)):
		if mo.active:
			mo.release()
		return false   # a snake that follows its path: its body is laid along the path instead (TakeApart.follow)
	if ta.spread > 0.005 or bool(t.get("apart", false)) or (not _pull.is_empty() and _pull.id == id):
		if mo.active:
			mo.release()
			ta.spread = ta.spread   # puts every part back at its pulled-apart place
		return true
	var path: MoverPath = t.path
	var pt := ct - float(t.off)
	var held := bool(t.held)
	var moving := not held and not _floats.has(id) and not _flights.has(id) and path.moving(pt)
	return mo.update(delta, pt, moving, path.speed, float(t.get("scale", 1.0)), path.hop_phase(pt) if moving else -1.0, held)

func float_home(id: String, node: Node3D, to: Transform3D, dur := FLOAT_S) -> void:
	_flights.erase(id)
	var tr := JourneyFx.float_home_trail()
	node.add_child(tr)
	_floats[id] = {"from": node.global_transform, "to": to, "t": 0.0, "trail": tr, "node": node, "dur": dur}
	GameSounds.play(self, "float_home", node.global_position, -12.0)

## While the hands move: a pull in progress spreads the held thing; a carried part follows its hand.
func hands_update(rig: Rig) -> void:
	if not _pull.is_empty():
		var t: Dictionary = things.get(_pull.id, {})
		if t.is_empty() or not t.held:
			_pull = {}
		else:
			var d := rig.hand_pos(0).distance_to(rig.hand_pos(1))
			(t.ta as TakeApart).spread = clampf(float(_pull.s0) + (d - float(_pull.d0)) / PULL_FULL, 0.0, 1.0)
	if not _carry.is_empty():
		var nd: Node3D = _carry.node
		if is_instance_valid(nd):
			# the part turns with the hand as well as following it ("I can't rotate it")
			var hx := rig.hold(int(_carry.hand))
			var grip: Transform3D = _carry.get("grip", Transform3D.IDENTITY)
			nd.global_transform = Transform3D(hx.basis.orthonormalized(), hx.origin) * grip
	_hands_extra(rig)

func _held_apartable(not_hand: int) -> Dictionary:
	var other := 1 - not_hand
	var g: Grabbable = play.hands.held(other) if play.hands else null
	if g == null or not things.has(g.id):
		return {}
	var t: Dictionary = things[g.id]
	return t if t.get("ta") != null else {}

func hand_closed(i: int, hp: Vector3) -> void:
	if play.hands and play.hands.held(i) != null:
		return
	var t := _held_apartable(i)
	if t.is_empty():
		return
	var ta: TakeApart = t.ta
	var sc := maxf(1.0, float(t.scale))
	if t.apart and _parts_carryable(t):
		var part := ta.part_near(hp, PART_REACH * sc)
		if part >= 0:
			_start_carry(i, t, part)
			return
	var mid := ta._middle(ta.model)
	if mid.distance_to(hp) <= PULL_REACH * sc:
		var rig := play.player.rig
		_pull = {"id": (t.g as Grabbable).id, "hand": i, "d0": rig.hand_pos(0).distance_to(rig.hand_pos(1)), "s0": ta.spread}
		rig.haptic(i, 0.25, 0.05)

func hand_opened(i: int, _hp: Vector3) -> void:
	if not _pull.is_empty() and int(_pull.hand) == i:
		var t: Dictionary = things.get(_pull.id, {})
		_pull = {}
		if not t.is_empty():
			_set_apart(t, (t.ta as TakeApart).spread >= 0.55, 1 - i)
	if not _carry.is_empty() and int(_carry.hand) == i:
		_drop_part()

func _set_apart(t: Dictionary, on: bool, hold_hand: int) -> void:
	var ta: TakeApart = t.ta
	var was: bool = t.apart
	t.apart = on
	t.want_spread = 1.0 if on else 0.0
	ta.show_labels(on)
	if on == was:
		return
	var g: Grabbable = t.g
	_hold(hold_hand, g.id, on)
	if not on:
		return
	GameSounds.play(self, "pull_apart", g.global_position)
	play.player.rig.haptic(hold_hand, 0.4, 0.08)
	if t.kind == "mover":
		_mark("apart_" + str(t.spec.id))
	elif t.spec.has("apart"):
		_mark(str(t.spec.apart))
	else:
		_mark(ScenePlan.apart_mark(t.spec))
	_pulled_apart(t)

## Leaving the scene: let go of everything this kit has in hand.
func leave() -> void:
	_hide_way()
	_end_carry()
	_pull = {}

# ------------------------------------------------------------------ picking up and letting go
func picked(g: Grabbable, hand: int) -> void:
	if not things.has(g.id):
		return
	var t: Dictionary = things[g.id]
	t.held = true
	_floats.erase(g.id)
	_flights.erase(g.id)
	if t.kind == "mover":
		var ct := class_t()
		t.caught_t = ct
		t.catch_xf = (t.path as MoverPath).pose_at(ct - float(t.off))
		t.want_scale = float(t.spec.get("study", t.spec.get("life", 1.0)))
		if t.tag:
			(t.tag as TextBoard).visible = true
		GameSounds.play(self, "catch", g.global_position)
		if str(t.spec.get("sound", "")) != "":
			GameSounds.play(self, str(t.spec.sound), g.global_position, -8.0)
		_mark("find_" + str(t.spec.id))
		_first_catch()
	if way_lines and t.kind != "mover":
		_show_way(g.home.origin, way_to(g.id, t))
	_picked_extra(t, hand)
	_hold(hand, g.id, false)

func dropped(g: Grabbable, hand: int) -> void:
	if not things.has(g.id):
		return
	var t: Dictionary = things[g.id]
	t.held = false
	_hide_way()
	if play.hands:
		play.hands.settle(g)   # own copies never fall: they click in or float home
	if not _pull.is_empty() and _pull.id == g.id:
		_pull = {}
	_hold(hand, "")
	_thrown = play.hands.let_go_speed[hand] if play.hands and hand >= 0 and hand < 2 else Vector3.ZERO
	_let_go(t)
	_thrown = Vector3.ZERO

## Back to where a piece waits: thrown, if the hand was moving as it let go, then floating home.
func _go_home(g: Grabbable) -> void:
	_send_home(g, g.home, _thrown)

func _let_go(t: Dictionary) -> void:
	if _drop_extra(t):
		return
	var g: Grabbable = t.g
	if t.kind == "piece":
		if not _try_place(t):
			_go_home(g)
		return
	if t.get("ta"):
		t.apart = false
		t.want_spread = 0.0
		(t.ta as TakeApart).show_labels(false)
	if t.has("spec") and t.spec.has("study"):
		t.want_scale = float(t.spec.get("life", 1.0))
	if t.get("tag"):
		(t.tag as TextBoard).visible = false
	if t.kind == "mover":
		_send_home(g, t.catch_xf, _thrown)
	else:
		_go_home(g)

# ------------------------------------------------------------------ throwing your own copy
## Let go while the hand moves and it is thrown: it flies with gravity, bounces and tumbles to a stop on the ground
## or a table, rests a moment, then slowly floats back to where it belongs ("real physics so that
## they throw and then they slowly float back"). Only this student's own copy: nothing reaches the shared rules.
const GRAVITY := 9.8
const FLOAT_BACK_S := 2.4  # a thrown thing floats home slowly
const REST_S := 0.8        # lying still this long before it floats home
const BOUNCE := 0.35       # how much of its fall speed comes back up on a bounce
const ROLL := 0.55         # how much of its speed along the ground it keeps on a bounce

func _send_home(g: Grabbable, to: Transform3D, v: Vector3) -> void:
	if v.length() < GrabSystem.THROW_MIN:
		float_home(g.id, g, to)
		return
	var vel := GrabSystem.soft_speed(v)
	var axis := Vector3(vel.z, 0.4, -vel.x).normalized() if Vector2(vel.x, vel.z).length() > 0.01 else Vector3.RIGHT
	_flights[g.id] = {"node": g, "vel": vel, "spin": axis * minf(vel.length() * 2.5, 9.0), "to": to, "rest": 0.0, "bounced": false}

## The height of what a falling thing would land on at a gym point: the floor, or a table, log or stump under it
## that is lower than where the thing is now (the plan's solids, as a kit's plan lists them).
func ground_at(at: Vector3) -> float:
	var top := 0.0
	if plan:
		var q := ScenePlan.floor_xy(at)
		var x := q.x
		var y := q.y
		for sd: Array in plan.solids():
			var h := float(sd[-1])
			if h > 2.0 or h > at.y + 0.05 or h <= top:
				continue
			if sd[0] == "rect":
				if x >= float(sd[1]) and x <= float(sd[2]) and y >= float(sd[3]) and y <= float(sd[4]):
					top = h
			elif Vector2(x - float(sd[1]), y - float(sd[2])).length() <= float(sd[3]):
				top = h
	return top

func _fly(delta: float) -> void:
	for id in _flights.keys():
		var f: Dictionary = _flights[id]
		var node: Node3D = f.node
		if not is_instance_valid(node):
			_flights.erase(id)
			continue
		var vel: Vector3 = f.vel
		var p := node.global_position
		# off the gym floor: straight back home
		if absf(p.x) > Config.GYM_W * 0.5 + 1.0 or absf(p.z) > Config.GYM_L * 0.5 + 1.0 or p.y < -1.0:
			float_home(id, node, f.to, FLOAT_BACK_S)
			continue
		var still := vel.length() < 0.05 and float(f.rest) > 0.0
		if not still:
			vel.y -= GRAVITY * delta
			p += vel * delta
			var floor_h := ground_at(node.global_position)
			if p.y <= floor_h:
				p.y = floor_h
				if not bool(f.bounced) and vel.y < -1.0:
					f.bounced = true
					GameSounds.play(self, "bounce", p, -16.0)
				vel = Vector3(vel.x * ROLL, -vel.y * BOUNCE, vel.z * ROLL)
				f.spin = (f.spin as Vector3) * 0.5
				if absf(vel.y) < 0.4:
					vel.y = 0.0
				if vel.length() < 0.15:
					vel = Vector3.ZERO
			var sp: Vector3 = f.spin
			var basis := node.global_transform.basis
			if sp.length() > 0.01:
				basis = Basis(sp.normalized(), sp.length() * delta) * basis
			node.global_transform = Transform3D(basis.orthonormalized(), p)
			f.vel = vel
		if vel == Vector3.ZERO and p.y <= ground_at(p) + 0.001:
			f.rest = float(f.rest) + delta
			if float(f.rest) >= REST_S:
				float_home(id, node, f.to, FLOAT_BACK_S)
		else:
			f.rest = 0.0

# ------------------------------------------------------------------ the way to a piece's station
const WAY_STEP := 0.22     # metres between dots
const WAY_H := 0.012       # just above the ground

## The middle of the station a piece's activity is done at (all of its slots together), or INF for none.
func station_middle(spec: Dictionary) -> Vector3:
	var ids: Array = plan.slots_at(plan.station_of(spec)) if plan else []
	if ids.is_empty():
		return Vector3.INF
	var c := Vector3.ZERO
	for sid in ids:
		c += plan.slots()[sid][0] as Vector3
	return c / float(ids.size())

## Where the dotted line from a held piece leads: its station, or INF for a piece that can go anywhere. A kit whose
## piece is judged some other way says where it goes.
func way_to(_id: String, t: Dictionary) -> Vector3:
	return station_middle(t.spec)

func _show_way(from: Vector3, to: Vector3) -> void:
	if to == Vector3.INF:
		return
	var a := Vector3(from.x, WAY_H, from.z)
	var b := Vector3(to.x, WAY_H, to.z)
	var d := a.distance_to(b)
	if d < 0.6:
		return
	if _way == null:
		_way = MultiMeshInstance3D.new()
		_way.name = "WayLine"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var disc := CylinderMesh.new()
		disc.top_radius = 0.045
		disc.bottom_radius = 0.045
		disc.height = 0.004
		disc.radial_segments = 8
		disc.rings = 1
		mm.mesh = disc
		_way.multimesh = mm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.95, 0.78, 0.7)
		_way.material_override = m
		_way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_way.top_level = true
		add_child(_way)
	# start a step out from the stump and stop a step short of the station, dots evenly spread between
	var n := maxi(2, int((d - 0.5) / WAY_STEP))
	var mm2 := _way.multimesh
	mm2.instance_count = n
	for i in n:
		var u := (0.25 + (d - 0.5) * float(i) / float(n - 1)) / d
		mm2.set_instance_transform(i, Transform3D(Basis(), a.lerp(b, u)))
	_way.visible = true

func _hide_way() -> void:
	if _way:
		_way.visible = false

# ------------------------------------------------------------------ carrying a piece to its station
static func _slot_for(spec: Dictionary) -> String:
	var goes: Array = spec.get("goes", [])
	return str(goes[0]) if goes.size() > 0 else ""

## The spot (at the piece's station) a gym point is over, or "". A "patch" spot (lying on the floor) takes a piece
## let go anywhere above it up to head height; any other spot from just above it.
static func slot_at(p: ScenePlan, spec: Dictionary, at: Vector3) -> String:
	var slots: Dictionary = p.slots()
	for sid in p.slots_at(p.station_of(spec)):
		var s: Array = slots[sid]
		var c: Vector3 = s[0]
		var flat := Vector2(at.x - c.x, at.z - c.z).length()
		var patch := s.size() > 2 and str(s[2]) == "patch"
		var high := 1.6 if patch else 0.45
		if flat <= float(s[1]) + 0.05 and at.y - c.y <= high and at.y >= c.y - 0.2:
			return str(sid)
	return ""

func _try_place(t: Dictionary) -> bool:
	var g: Grabbable = t.g
	var spec: Dictionary = t.spec
	var sid := slot_at(plan, spec, g.global_position)
	if sid == "":
		return false
	var there: Array = plan.slots_at(plan.station_of(spec))
	var ok := sid in (spec.get("goes", []) as Array)
	var answer := ScenePlan.piece_answer(spec)
	if answer != "":
		_try(answer, ok, -1 if ok else there.find(sid))
	if not ok:
		GameSounds.play(self, "not_quite", g.global_position)
		_wrong_place(t, sid)
		return false
	_place_piece(t, sid, true)
	return true

func _place_piece(t: Dictionary, sid: String, live: bool) -> void:
	var g: Grabbable = t.g
	var s: Array = plan.slots().get(sid, [])
	if s.is_empty():
		return
	var c: Vector3 = s[0]
	var at := c
	if s.size() > 2:
		# where it was let go inside the patch or on the table, so several pieces lie side by side
		var p := g.global_position if live else c + _spread_offset(str(t.spec.id), float(s[1]))
		at = Vector3(p.x, c.y, p.z)
		var r := float(s[1])
		var d := Vector2(at.x - c.x, at.z - c.z)
		if d.length() > r:
			d = d.normalized() * r
		at = Vector3(c.x + d.x, c.y, c.z + d.y)
	g.global_transform = Transform3D(g.global_transform.basis.orthonormalized(), at)
	t.placed = true
	g.usable = false
	var m := ScenePlan.piece_mark(t.spec)
	if m != "":
		_mark(m)
	if live:
		GameSounds.play(self, "click_in", at)
		burst(at + Vector3(0, 0.15, 0))
	_placed(t, sid, live)

static func _spread_offset(id: String, r: float) -> Vector3:
	var h := float(hash(id) % 1000) / 1000.0
	return Vector3(cos(h * TAU), 0, sin(h * TAU)) * r * 0.5

# ------------------------------------------------------------------ parts to the jobs they do
func _start_carry(i: int, t: Dictionary, part: int) -> void:
	var ta: TakeApart = t.ta
	var src: Node3D = ta.parts[part].node
	var copy := src.duplicate() as Node3D
	copy.top_level = true
	add_child(copy)
	copy.global_transform = src.global_transform
	ta.set_part_shown(part, false)
	var hx := play.player.rig.hold(i)
	var hand := Transform3D(hx.basis.orthonormalized(), hx.origin)
	# held where the hand closed on it: the part's middle at the hand, its turn kept relative to the hand
	var mid := src.global_transform.affine_inverse() * ta.part_middle(part)
	var grip := hand.affine_inverse() * src.global_transform
	grip.origin = -(grip.basis * mid)
	_carry = {"hand": i, "node": copy, "id": (t.g as Grabbable).id, "part": part, "label": str(ta.parts[part].label),
		"from": src.global_transform, "grip": grip, "mid": mid}
	play.player.rig.haptic(i, 0.35, 0.05)
	var fact := part_fact(str(t.spec.id), str(ta.parts[part].label)) if t.kind == "mover" else {}
	if not fact.is_empty():
		Voice.say_once(fact, src.global_position)   # voice: extra (each kit's lines file writes its words out)

func _drop_part() -> void:
	var c := _carry
	_carry = {}
	var nd: Node3D = c.node
	if not is_instance_valid(nd):
		return
	var p := nd.global_transform * (c.get("mid", Vector3.ZERO) as Vector3)   # the part's middle, in the hand
	_part_back(c)
	if _part_dropped(c, nd, p):
		return
	var job := -1
	for j in plan.jobs().size():
		var s: Vector3 = plan.job_slot(j)
		if Vector2(p.x - s.x, p.z - s.z).length() <= JOB_R and absf(p.y - s.y) <= 0.45:
			job = j
			break
	if job < 0:
		_float_part(nd, c)
		return
	var spec: Dictionary = plan.jobs()[job]
	var ok := str(c.label) in (spec.parts as Array)
	var mover := int(things[c.id].i) if things.has(c.id) else -1
	if not _job_done.has(job):
		_try(str(spec.id), ok, -1 if ok else mover)
	if ok and not _job_done.has(job):
		_job_done[job] = nd
		nd.global_position += plan.job_slot(job) + Vector3(0, 0.04, 0) - p   # its middle on the slot, as turned
		_mark(str(spec.id))
		GameSounds.play(self, "click_in", nd.global_position)
		burst(nd.global_position + Vector3(0, 0.1, 0))
		return
	if not ok:
		GameSounds.play(self, "not_quite", p)
		_wrong_job(c, job)
	_float_part(nd, c)

func _float_part(nd: Node3D, c: Dictionary) -> void:
	float_home("part_%d" % nd.get_instance_id(), nd, c.from)

## The original part shows on the animal again (the carried copy stays on the board or floats away).
func _part_back(c: Dictionary) -> void:
	if things.has(c.id):
		(things[c.id].ta as TakeApart).set_part_shown(int(c.part), true)

func _end_carry() -> void:
	if _carry.is_empty():
		return
	_part_back(_carry)
	if is_instance_valid(_carry.node):
		(_carry.node as Node).queue_free()
	_carry = {}

# ------------------------------------------------------------------ the sparkle and the classmates' gold ghosts
## The nearest thing this hand could pick up within r, or null. Switched-off things never sparkle.
func sparkle_target(hp: Vector3, r: float) -> Grabbable:
	var best: Grabbable = null
	var best_d := r
	for id in things:
		var g: Grabbable = things[id].g
		if not g.usable or not g.is_visible_in_tree() or things[id].held:
			continue
		var d := g.distance_to(hp)
		if d < best_d:
			best = g
			best_d = d
	return best

func burst(at: Vector3) -> void:
	var b := JourneyFx.hand_sparkle(0.15)
	b.one_shot = true
	b.top_level = true
	add_child(b)
	b.global_position = at
	b.emitting = true
	get_tree().create_timer(2.0).timeout.connect(b.queue_free)

## A gold ghost of a classmate's copy of thing id, pulled apart or not, or null.
func ghost_of(id: String, apart: bool) -> Node3D:
	if not things.has(id):
		return null
	var t: Dictionary = things[id]
	var path := str(t.spec.get("model", ""))
	var s := float(t.spec.get("study", t.spec.get("scale", 1.0)))
	var node: Node3D
	if apart:
		var ta := TakeApart.make(path)
		if ta:
			ta.spread = 1.0
			node = ta
	if node == null:
		node = ModelKit.load_any(path)
	if node == null:
		return null
	var holder := Node3D.new()
	holder.top_level = true
	holder.add_child(node)
	node.scale = Vector3.ONE * s
	JourneyFx.make_ghost(holder)
	add_child(holder)
	return holder

## A steady sound of this place (GameSounds.loop), heard only while the student is here.
func loop(sound: String, at := Vector3.ZERO, db := -10.0) -> void:
	var n := GameSounds.loop(self, sound, at, db)
	if n:
		_loops.append(n)
		if not here():
			n.call("stop")

## The student came or went: this place's steady sounds start or stop.
func sounds(on: bool) -> void:
	for n in _loops:
		if not is_instance_valid(n):
			continue
		if on and not bool(n.get("playing")):
			n.call("play")
		elif not on:
			n.call("stop")

# ------------------------------------------------------------------ hooks for each scene's own kit
## The scene's own extra things to build (boards' answers, meters, the flood ring...).
func _build_extra() -> void:
	pass

## Whether a thing may be picked up now (besides its track being on and its scene being here).
func _usable(_id: String, t: Dictionary) -> bool:
	var after := str((t.get("spec", {}) as Dictionary).get("after", ""))   # a step that waits for an earlier one
	return after == "" or has_mark(after)

func _refresh_extra(_live: bool) -> void:
	pass

## Something the kit handles itself when it is let go; true when it did.
func _drop_extra(_t: Dictionary) -> bool:
	return false

func _picked_extra(_t: Dictionary, _hand: int) -> void:
	pass

func _frame_extra(_delta: float) -> void:
	pass

func _hands_extra(_rig: Rig) -> void:
	pass

## A carried body part let go somewhere the kit handles itself (true when it did).
func _part_dropped(_c: Dictionary, _nd: Node3D, _at: Vector3) -> bool:
	return false

## Whether a pulled-apart thing's parts can be taken off and carried (animals' can).
func _parts_carryable(t: Dictionary) -> bool:
	return t.kind == "mover"

func _pulled_apart(_t: Dictionary) -> void:
	pass

func _placed(_t: Dictionary, _sid: String, _live: bool) -> void:
	pass

## A piece let go on a wrong slot, or a carried part on a wrong job: the station's sign shows the plan's hint.
func _wrong_place(t: Dictionary, _sid: String) -> void:
	_plan_hint(plan.station_of(t.spec))

func _wrong_job(_c: Dictionary, job: int) -> void:
	_plan_hint(str(plan.jobs()[job].station))

func _plan_hint(station: String) -> void:
	var words := str((plan.stations().get(station, {}) as Dictionary).get("hint", "Not quite. Try another spot"))
	hint(station, words)

func _floated_home(_id: String, _t: Dictionary) -> void:
	pass

## Where a take-apart set that stays put stands.
func take_apart_spot(spec: Dictionary) -> Vector3:
	return plan.spot(spec.at) if spec.has("at") else Vector3.ZERO

func _set_door(open: bool, live: bool) -> void:
	if world:
		world.set_door(open)
	if open and live:
		GameSounds.play(self, "door_open", world.door_at if world else Vector3.ZERO)

## A student arrives here (by walking, or the teacher's jump).
func arrive() -> void:
	pass

func _first_catch() -> void:
	pass

## The spoken line for a mover's part the first time it is taken off ({} for none).
func part_fact(_mover: String, _label: String) -> Dictionary:
	return {}

## The guide trio's spots for this place (Guides.stand), outside the play area.
func place_guides() -> void:
	var g := plan.guides() if plan else {}
	for who in g:
		var at: Array = g[who]
		Guides.stand(str(who), ScenePlan.fp(float(at[0]), float(at[1])), float(at[2]))

## How tools/journey_check.gd finishes what this kit adds to the plan: do each special activity here, a wrong try
## first, through `walk` (its right(), wrong(), apart(), hand() and wait() steps). The plan's own movers, jobs and
## pieces are played without this.
func play_through(_walk: Object) -> void:
	pass
