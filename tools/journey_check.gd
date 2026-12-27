extends SceneTree
## godot --headless --path . -s tools/journey_check.gd [-- --verbose] [--place=N]
##
## Looks over every scene and hallway of the game's Journey (docs/journey.md), or of the small example while the game
## has none, for the mistakes headset playtests find one at a time. Part of tools/check.sh.
##
##   plan      ids, marks, answers, stations, slots and tracks fit together; every model exists
##   reach     what a student picks up or drops into waits 0.5 to 1.3 m up (flat on the floor is fine for a "patch")
##   paths     movers stay on the gym floor, out of everything solid, glide on the class's clock, turn round smoothly,
##             and touch what they walk on ("on_ground")
##   floor     every place shares one real floor: nothing solid stands where the hallway runs or where people in
##             another scene stand at a station, at a stand or in a doorway
##   crowd     40 students wandering a scene never pile up at one spot
##   words     no two signs or labels cover each other
##   scenery   nothing reaches over a station's top or hangs at head height over the floor
##   play      every activity is played to its finish, wrong tries first: a wrong try shows a hint, a right one counts,
##             every sign ends on its finished words, the way on opens
## Prints "journey_check: N mistakes".

const REACH := Vector2(0.5, 1.3)
const LANE_ROOM := 0.0        # metres kept clear beside the hallway's path
const STAND_ROOM := 0.6       # metres round a station or stand where people stand
const CROWD := 8              # this many within CROWD_R of each other,
const CROWD_R := 2.0
const CROWD_S := 30.0         # for this long, is a pile-up
const HEAD := Vector2(1.0, 1.9)
const OVER := 0.12            # above a station's top, up to 1.9 m, is kept clear
const SCENERY_OK := "ok_overhead"   # meta on a scenery node that is meant to hang there

var mistakes := 0
var verbose := false
var journey: GDScript
var sp: GDScript
var hall: GDScript
var jp: Node3D
var rig: Node3D
var kit: Node3D
var plan: RefCounted
var title := ""

func _initialize() -> void:
	(load("res://scripts/foundation/text_board.gd") as GDScript).set("reveal_by_distance", false)   # every board whole
	_run.call_deferred()

func bad(what: String) -> void:
	mistakes += 1
	print("  %s: %s" % [title, what])

func note(what: String) -> void:
	if verbose:
		print("  . %s: %s" % [title, what])

func _run() -> void:
	verbose = OS.get_cmdline_user_args().has("--verbose")
	journey = load("res://scripts/journey/journey.gd")
	sp = load("res://scripts/journey/scene_plan.gd")
	hall = load("res://scripts/journey/journey_hall.gd")
	var game: GDScript = load("res://scripts/game/game.gd")
	if not game.journey():
		load("res://scripts/game/example/journey_example.gd").setup()
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--place="):
			only = int(a.trim_prefix("--place="))
	var main := Node3D.new()
	root.add_child(main)
	var gym: Node3D = (load("res://scripts/world/gym_world.gd") as GDScript).new()
	main.add_child(gym)
	gym.build()
	await process_frame
	(load("res://scripts/foundation/guides.gd") as GDScript).install(main)
	journey.install_world(main, gym)
	jp = (load("res://scripts/journey/journey_play.gd") as GDScript).new()
	jp.gym = gym
	jp.build_kits()
	main.add_child(jp)
	jp.set_process(false)     # this script runs the kits' clock itself
	_body(main)
	await process_frame
	title = "the list of places"
	_list()
	for w in journey.places.size():
		if (journey.is_scene(w) or journey.is_hall(w)) and (only < 0 or only == w):
			title = journey.title(w)
			await _place(w)
	title = "the shared floor"
	_floor()
	print("journey_check: %d mistakes" % mistakes)
	jp.player.free()
	main.free()
	game.shutdown()
	quit(0 if mistakes == 0 else 1)

## An empty body: a head and two hands to move.
func _body(main: Node3D) -> void:
	rig = (load("res://scripts/foundation/xr_rig.gd") as GDScript).new()
	main.add_child(rig)
	rig.head = Node3D.new()
	rig.add_child(rig.head)
	rig.head.position.y = 1.5
	for i in 2:
		var c := XRController3D.new()
		rig.add_child(c)
		rig.controllers.append(c)
		rig.hands.append(c)
	rig.set_physics_process(false)
	rig.set_process(false)
	var player: Node3D = (load("res://scripts/foundation/player.gd") as GDScript).new()
	player.rig = rig
	jp.player = player

func game_const(what: String) -> Variant:
	return (load("res://scripts/game/game.gd") as GDScript).get_script_constant_map().get(what)

func _list() -> void:
	var ids := {}
	for i in journey.places.size():
		var r: Dictionary = journey.places[i]
		if ids.has(r.id):
			bad("two places are called %s" % r.id)
		ids[r.id] = true
		if not str(r.get("kind", "")) in ["lobby", "scene", "hall"]:
			bad("%s has no kind" % r.id)
		if r.get("kind") == "hall" and (not journey.is_scene(i - 1) or not journey.is_scene(i + 1)):
			bad("the hallway %s needs a scene on each side" % r.id)
		if r.get("kind") == "scene" and journey.plan_of(i) == null:
			bad("the scene %s has no plan" % r.id)
		for l: Array in r.get("light", []):
			if not (load("res://scripts/world/scene_light.gd") as GDScript).moods.has(l[1]):
				bad("%s: no light called %s" % [r.id, l[1]])
	if str(game_const("PLAY_AREA")) != "large" and (load("res://scripts/game/game.gd") as GDScript).journey():
		bad("the Journey kit needs the whole gym: set PLAY_AREA to large in game.gd, or don't use the kit (docs/journey.md)")
	# every scene button in the Play tab goes somewhere (a button left on its template name once did nothing)
	if (load("res://scripts/game/game.gd") as GDScript).journey():
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://game.json"))
		var buttons: Array = info.controls.scenes.map(func(s: Dictionary) -> String: return str(s.id))
		for b in buttons:
			if journey.place_of_scene(b) < 0:
				bad("the Play tab's scene button %s leads to no place" % b)
		for r in journey.places:
			if r.kind != "hall" and not str(r.get("scene", "")) in buttons:
				bad("%s has no scene button in game.json" % r.id)
		var settings: Array = info.controls.settings.map(func(s: Dictionary) -> String: return str(s.id))
		if "play_area" in settings:
			bad("take the play_area setting out of game.json: every place of a Journey uses the whole gym")
		for tr in journey.tracks:
			if not tr in settings:
				bad("the track %s has no On/Off setting in game.json" % tr)

func _place(w: int) -> void:
	jp.place = w
	jp.class_t = 30.0
	jp._show_place()
	for i in 3:
		await process_frame
	kit = jp.kit
	plan = kit.plan
	kit.refresh(false)
	kit.animate(0.02)
	await process_frame
	if plan:
		var before := mistakes
		_plan()
		if mistakes > before:
			return   # fix the plan first: the rest reads it
		_reach()
		_paths()
		_crowd(w)
		_scenery()
	_words()
	if plan:
		await _play(w)

# ------------------------------------------------------------------ the plan itself
func _plan() -> void:
	var names := {}
	for m: Array in plan.marks():
		if names.has(m[0]):
			bad("two things earn the mark %s" % m[0])
		names[m[0]] = true
		if not str(m[1]) in ["", "always"] and not m[1] in journey.tracks:
			bad("%s is on the track %s, which isn't in Journey.setup" % [m[0], m[1]])
	if plan.marks().size() > journey.MAX_MARKS:
		bad("more than %d marks" % journey.MAX_MARKS)
	var kit_s: GDScript = load("res://scripts/journey/model_kit.gd")
	for d: Dictionary in plan.movers() + plan.pieces() + plan.take_aparts():
		if not kit_s.has(str(d.model)):
			bad("%s: no model %s" % [d.id, d.model])
	for d: Dictionary in plan.pieces():
		var goes: Array = d.get("goes", [])
		for g in goes:
			if not plan.slots().has(g):
				bad("%s goes in %s, which is no station's slot" % [d.id, g])
		if d.at is String and not plan.spots().has(d.at):
			bad("%s waits at %s, which is not in SPOTS" % [d.id, d.at])
		if d.has("station") and not plan.stations().has(d.station):
			bad("%s: no station %s" % [d.id, d.station])
	var labels := {}
	for id in kit.things:
		var ta: Variant = kit.things[id].get("ta")
		if ta:
			for p in ta.parts:
				labels[p.label] = true
			if ta.parts.is_empty():
				bad("%s has no parts to pull apart" % id)
	for j: Dictionary in plan.jobs():
		if not plan.stations().has(j.station):
			bad("job %s: no station %s" % [j.id, j.station])
		if not (j.parts as Array).any(func(p: String) -> bool: return labels.has(p)):
			bad("job %s: nothing here has a part called %s" % [j.id, j.parts])
	for sid in plan.stations():
		var st: Dictionary = plan.stations()[sid]
		if not kit.station_marks(sid).is_empty():
			for k in ["first", "done", "hint"]:
				if str(st.get(k, "")) == "":
					bad("station %s has no \"%s\" words" % [sid, k])

func _reach() -> void:
	for d: Dictionary in plan.movers():
		for c in d.path:
			if float(c[2]) < REACH.x or float(c[2]) > REACH.y:
				bad("%s goes %.2f m up, out of a student's reach (%.1f to %.1f)" % [d.id, c[2], REACH.x, REACH.y])
	for d: Dictionary in plan.pieces() + plan.take_aparts():
		var h: float = plan.spot(d.at).y
		if h < REACH.x or h > REACH.y:
			bad("%s waits %.2f m up, out of reach" % [d.id, h])
	for sid in plan.slots():
		var s: Array = plan.slots()[sid]
		var h: float = (s[0] as Vector3).y
		if (h < REACH.x or h > REACH.y) and not (s.size() > 2 and s[2] == "patch"):
			bad("slot %s is %.2f m up, out of reach" % [sid, h])
	for g in plan.guides():
		var at: Array = plan.guides()[g]
		if sp.in_rect(Vector2(at[0], at[1]), [0, 12, 0, 18], 0.3):
			bad("%s stands inside the gym, where a student could walk into them" % g)

# ------------------------------------------------------------------ things on a path
func _paths() -> void:
	for id in kit.things:
		var t: Dictionary = kit.things[id]
		if t.kind != "mover":
			continue
		var d: Dictionary = t.spec
		var path: RefCounted = t.path
		var ground := bool(d.get("on_ground", false))
		var out := false
		var inside := 0
		for p: Vector3 in path.samples(0.05):
			var q: Vector2 = sp.floor_xy(p)
			out = out or not sp.in_rect(q, [0.3, 11.7, 0.3, 17.7])
			if plan.in_solid(q.x, q.y, p.y - 0.02 if not ground else p.y + 0.02):
				inside += 1
		if out:
			bad("%s leaves the gym floor" % d.id)
		if inside > 0:
			bad("%s goes through something solid (%d points)" % [d.id, inside])
		var last: Transform3D = path.pose_at(0.0)
		var spin := 0.0
		var far := 0.0
		var gap := 0.0
		for i in range(1, int((path.total_t + 1.0) * 30.0)):
			var pose: Transform3D = path.pose_at(i / 30.0)
			spin = maxf(spin, last.basis.z.angle_to(pose.basis.z))
			far = maxf(far, pose.origin.distance_to(last.origin))
			if ground:
				gap = maxf(gap, absf(pose.origin.y - kit.ground_at(pose.origin + Vector3(0, 0.03, 0))))
			last = pose
		if rad_to_deg(spin) > 24.0 and not bool(d.get("follow", false)):
			bad("%s spins round (%.0f degrees in a thirtieth of a second)" % [d.id, rad_to_deg(spin)])
		if far > 0.15:
			bad("%s jumps (%.0f cm in a thirtieth of a second)" % [d.id, far * 100.0])
		if gap > 0.02 and float(d.get("hop", 0.0)) == 0.0:
			bad("%s floats or sinks %.1f cm off what it walks on" % [d.id, gap * 100.0])

# ------------------------------------------------------------------ one floor for every place
func _floor() -> void:
	# where people stand in each place: the hallway's path, round every station and stand, and in the doorways
	for w in journey.places.size():
		var a: RefCounted = journey.plan_of(w)
		if a == null:
			continue
		var in_lane := 0
		var in_room := {}
		for ix in 60:
			for iy in 90:
				var q := Vector2(0.1 + ix * 0.2, 0.1 + iy * 0.2)
				if not a.in_solid(q.x, q.y, 0.3):
					continue
				var has_hall: bool = range(journey.places.size()).any(func(i: int) -> bool: return journey.is_hall(i))
				if has_hall and hall.on_path(q, LANE_ROOM):
					in_lane += 1
				for v in journey.places.size():
					var b: RefCounted = journey.plan_of(v)
					if v == w or b == null or b.in_solid(q.x, q.y, 0.3):
						continue
					if _standing_room(b, q):
						in_room[v] = int(in_room.get(v, 0)) + 1
		if in_lane > 0:
			bad("something solid in %s stands in the hallways' path (%.1f square metres)" % [journey.title(w), in_lane * 0.04])
		for v in in_room:
			if int(in_room[v]) > 6:   # a corner brushed is fine
				bad("something solid in %s stands where people in %s stand (%.1f square metres)" % [journey.title(w), journey.title(v), int(in_room[v]) * 0.04])

func _standing_room(b: RefCounted, q: Vector2) -> bool:
	if sp.in_rect(q, b.door()) or sp.in_rect(q, b.way_back()):
		return true
	for sid in b.stations():
		var st: Dictionary = b.stations()[sid]
		if st.has("rect") and sp.in_rect(q, st.rect, STAND_ROOM):
			return true
	for k in b.spots():
		if q.distance_to(Vector2(b.spots()[k][0], b.spots()[k][1])) < STAND_ROOM:
			return true
	return false

## 40 students, each going from one thing to the next, for 12 minutes: nobody is in a crowd for long.
func _crowd(w: int) -> void:
	var visits: Array = plan.visits()
	if visits.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + w
	var who := []
	for i in 40:
		who.append({"at": Vector2(rng.randf_range(4, 8), rng.randf_range(0.5, 3)), "to": Vector2.INF, "wait": rng.randf_range(0.0, 60.0), "stay": 0.0, "then": Vector2.INF})
	var since := 0.0
	var worst := 0
	var longest := 0.0
	var where := Vector2.ZERO
	for step in 720:
		for s: Dictionary in who:
			if s.wait > 0.0:
				s.wait -= 1.0
				continue
			if s.to == Vector2.INF:
				if s.then != Vector2.INF:
					s.to = s.then
					s.then = Vector2.INF
				else:
					var v: Dictionary = visits[rng.randi() % visits.size()]
					s.to = v.at
					s.stay = v.stay
					s.then = v.get("then", Vector2.INF)
				s.to += Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
			s.at = (s.at as Vector2).move_toward(s.to, 1.0)
			if s.at == s.to:
				s.wait = float(s.stay) * rng.randf_range(0.7, 1.3)
				s.to = Vector2.INF
		if step < 120:
			continue   # they all come in by one door: give them two minutes to spread out
		var most := 0
		for a: Dictionary in who:
			var n := who.filter(func(b: Dictionary) -> bool: return (a.at as Vector2).distance_to(b.at) < CROWD_R).size()
			if n > most:
				most = n
				if n > worst:
					where = a.at
		worst = maxi(worst, most)
		since = since + 1.0 if most > CROWD * 2 else 0.0   # a full class of 40 in one scene: twice the usual crowd
		longest = maxf(longest, since)
	note("most students within %.0f m of each other: %d, by %.1f, %.1f" % [CROWD_R, worst, where.x, where.y])
	if longest >= CROWD_S:
		bad("40 students pile up by %.1f, %.1f (%d of them within %.0f m for %.0f s): spread the stations out" % [where.x, where.y, worst, CROWD_R, longest])

# ------------------------------------------------------------------ what is drawn
## Words that cover each other: every board's box (they turn to face the reader, so its width counts every way).
func _words() -> void:
	var tags := []
	for from: Node3D in [kit.world, kit]:
		for n in from.find_children("*", "Node3D", true, false):
			if n is TextBoard and n.is_visible_in_tree() and not n.rotation.x < -1.0:
				var box := AABB()
				var first := true
				for v: VisualInstance3D in n.find_children("*", "VisualInstance3D", true, false):
					var b: AABB = v.global_transform * v.get_aabb()
					box = b if first else box.merge(b)
					first = false
				if not first:
					tags.append([n, box])
	for i in tags.size():
		for j in range(i + 1, tags.size()):
			var a: AABB = tags[i][1]
			var b: AABB = tags[j][1]
			var ca := a.get_center()
			var cb := b.get_center()
			var side := Vector2(ca.x - cb.x, ca.z - cb.z).length()
			if side < (maxf(a.size.x, a.size.z) + maxf(b.size.x, b.size.z)) * 0.5 - 0.02 and absf(ca.y - cb.y) < (a.size.y + b.size.y) * 0.5 + 0.01:
				bad("words cover each other: \"%s\" and \"%s\"" % [tags[i][0].title_text, tags[j][0].title_text])
	note("%d signs and labels" % tags.size())

func _scenery() -> void:
	for mi: MeshInstance3D in kit.world.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or _overhead_ok(mi):
			continue
		var over := ""
		var head := 0
		for p in mi.mesh.get_faces():
			var g: Vector3 = mi.global_transform * p
			var q: Vector2 = sp.floor_xy(g)
			for sid in plan.stations():
				var st: Dictionary = plan.stations()[sid]
				if st.has("rect") and sp.in_rect(q, st.rect) and g.y > float(st.get("top", 0.0)) + OVER and g.y < HEAD.y:
					over = str(sid)
			if sp.in_rect(q, [0, 12, 0, 18]) and g.y > HEAD.x and g.y < HEAD.y and not plan.in_solid(q.x, q.y, g.y, 0.1):
				head += 1
		if over != "":
			bad("%s reaches over the station %s" % [_where(mi), over])
		elif head > 0:
			bad("%s is at head height over the floor, and the plan's SOLIDS don't have it" % _where(mi))

func _overhead_ok(n: Node) -> bool:
	while n and n != kit.world:
		if n is TextBoard or n is Grabbable or n.has_meta(SCENERY_OK):
			return true
		n = n.get_parent()
	return false

func _where(n: Node) -> String:
	return str(kit.world.get_path_to(n)).left(60)

# ------------------------------------------------------------------ playing every activity
func _play(w: int) -> void:
	var tracks_on := {}
	for tr in journey.tracks:
		tracks_on[tr] = 1
	jp.js = {"tracks": tracks_on}
	settle()
	if not plan.movers().is_empty() and kit.door:
		bad("the way on is open before anything is done")
	# movers: catch it, pull it apart, put each part that has a job on a wrong job and then the right one
	for d: Dictionary in plan.movers():
		var id := "m_" + str(d.id)
		if not kit.things.has(id):
			continue
		kit.picked(kit.things[id].g, 0)
		if d.get("parts", true):
			apart(id)
			for j in plan.jobs().size():
				_job(id, j)
		kit.dropped(kit.things[id].g, 0)
		if not kit.has_mark("find_" + str(d.id)):
			bad("catching %s didn't count" % d.id)
	for t: Dictionary in plan.take_aparts():
		_ready_for(str(t.id), t)
		kit.picked(kit.things[str(t.id)].g, 0)
		apart(str(t.id))
		kit.dropped(kit.things[str(t.id)].g, 0)
		if not kit.has_mark(sp.apart_mark(t)):
			bad("pulling %s apart didn't count" % t.id)
	settle()
	for d: Dictionary in plan.pieces():
		_piece(d)
	kit.play_through(self)
	for i in 40:
		kit.animate(0.25)
	settle()
	await process_frame
	for id in kit._signs():
		var b: Node3D = kit._signs()[id]
		if not kit.station_marks(id).is_empty() and not b.done:
			bad("the sign at %s never says it is finished: \"%s\"" % [id, b.title_text])
	if not kit.door:
		bad("the way on never opened")
	if not kit.has_mark("achievement"):
		var left: Array = plan.marks().filter(func(m: Array) -> bool: return not kit.has_mark(m[0])).map(func(m: Array) -> String: return m[0])
		bad("everything was played and these never counted: %s" % ", ".join(left))
	note("played through")

func settle() -> void:
	kit._hint.clear()
	kit.refresh(true)
	kit._update_signs()

func sign_words(station: String) -> String:
	var b: Variant = kit._signs().get(station)
	return b.title_text if b else ""

func _ready_for(id: String, spec: Dictionary) -> void:
	settle()
	if not kit.things[id].g.usable:
		bad("%s can't be picked up when its turn comes%s" % [id, " (after %s)" % spec.after if spec.has("after") else ""])

## A piece let go on every wrong slot of its station (one is enough), then on the right one.
func _piece(d: Dictionary) -> void:
	var id := str(d.id)
	if not kit.things.has(id):
		return
	_ready_for(id, d)
	var station: String = plan.station_of(d)
	var goes: Array = d.get("goes", [])
	for sid in plan.slots_at(station):
		if not sid in goes:
			wrong(id, sid, station)
			break
	if not goes.is_empty():
		right(id, goes[0], sp.piece_mark(d))

## A step for play_through(): put a piece on a slot (its id) or a gym point where it is wrong; the sign must hint.
func wrong(id: String, at: Variant, station: String) -> void:
	settle()
	var before := sign_words(station)
	_put(id, at)
	kit._update_signs()
	if sign_words(station) == before:
		bad("%s let go in a wrong spot: no hint on the sign at %s" % [id, station])
	if kit.things[id].get("placed", false):
		bad("%s stayed in a wrong spot" % id)

## ... and where it is right; the mark must count.
func right(id: String, at: Variant, mark: String) -> void:
	settle()
	_put(id, at)
	if mark != "" and not kit.has_mark(mark):
		bad("%s in its right spot didn't count" % id)
	settle()

## ... pull a thing apart as two hands do.
func apart(id: String) -> void:
	kit._set_apart(kit.things[id], true, 0)

## ... and let the scene's clock run.
func wait(secs: float) -> void:
	for i in int(ceil(secs / 0.1)):
		kit.animate(0.1)

func hand(h: int, at: Vector3) -> void:
	rig.hands[h].global_position = at
	kit.hands_update(rig)

func _put(id: String, at: Variant) -> void:
	var g: Node3D = kit.things[id].g
	kit.picked(g, 0)
	g.global_position = (plan.slots()[at][0] as Vector3) + Vector3(0, 0.05, 0) if at is String else at
	kit.dropped(g, 0)

## Carries one of a held mover's parts to a job: a part that doesn't do it first, then one that does.
func _job(id: String, j: int) -> void:
	var job: Dictionary = plan.jobs()[j]
	var parts: Array = kit.things[id].ta.parts
	var yes := -1
	var no := -1
	for i in parts.size():
		if parts[i].label in job.parts:
			yes = i
		else:
			no = i
	if yes < 0 or kit.has_mark(str(job.id)):
		return
	for i in [no, yes]:
		if i < 0:
			continue
		settle()
		var before := sign_words(str(job.station))
		kit._start_carry(1, kit.things[id], i)
		kit._carry.mid = Vector3.ZERO
		(kit._carry.node as Node3D).global_position = plan.job_slot(j)
		kit._drop_part()
		kit._update_signs()
		if i == no and sign_words(str(job.station)) == before:
			bad("a wrong part on %s: no hint on the sign" % job.id)
		if i == yes and not kit.has_mark(str(job.id)):
			bad("the right part on %s didn't count" % job.id)
	settle()
