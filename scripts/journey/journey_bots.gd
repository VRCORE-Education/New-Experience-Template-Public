class_name JourneyBots
extends RefCounted
## Simulated students in a Journey, from the plans alone, so a new scene is exercised without teaching the bots.
##
##   act(student, t, rng)   (Core Launcher, BotStudent.act_hook) one thing every few seconds: catches and pulls apart,
##                          carries pieces and parts right or wrong and tries again, stays with a classmate or goes its
##                          own way, turns to a guide, walks on after a while, now and then walks back
##   next_spot(b)           (laptop Bots) where a bot walks next in the first scene
## Bots may use their own random numbers: what they send goes through the class's log like a real student's.

const STEPS_PER_SCENE := 12

static func act(student: Node, t: float, rng: RandomNumberGenerator) -> void:
	if not Journey.on() or t < float(student.get_meta("journey_next", 3.0)):
		return
	student.set_meta("journey_next", t + rng.randf_range(4.0, 9.0))
	var step: int = student.get_meta("journey_step", 0)
	student.set_meta("journey_step", step + 1)
	var w: int = student.get_meta("journey_w", 0)
	var last := w >= Journey.places.size() - 1
	# the teacher moved the class
	var sys := Net.sim.system("journey") as JourneySystem if Net.sim else null
	if sys and sys.where.has(str(Net.my_seat)) and int(sys.where[str(Net.my_seat)]) != w and step > 2:
		student.set_meta("journey_w", int(sys.where[str(Net.my_seat)]))
		student.set_meta("journey_step", 1)
		return
	if Journey.is_scene(w):
		if step == 2:
			_listen(student, w, rng)
		elif step > STEPS_PER_SCENE and not last and rng.randf() < 0.3:
			_go(student, w + 1)
		elif Journey.is_hall(w - 1) and rng.randf() < 0.04:
			_go(student, w - 1)
		else:
			scene_act(rng, w, student)
	elif not last:
		_go(student, w + 1 if w == 0 or rng.randf() < 0.85 else w - 1)

static func _go(student: Node, w: int) -> void:
	student.set_meta("journey_w", w)
	student.set_meta("journey_step", 1)
	Net.send_event("where", {"w": w})

## A guide says something as the student comes in: they turn to it, or not.
static func _listen(student: Node, w: int, rng: RandomNumberGenerator) -> void:
	var bot := student as BotStudent
	var plan := Journey.plan_of(w)
	if bot == null or plan == null or plan.guides().is_empty():
		return
	var who: String = plan.guides().keys()[rng.randi() % plan.guides().size()]
	var at := plan.spot([plan.guides()[who][0], plan.guides()[who][1], 1.6])
	StudentData.guide_spoke(who, at, 5.0)
	if rng.randf() < float(BotStudent.kind_of(Net.my_seat).listens):
		bot.face(at, 5.0)

## One thing done in a scene, from its plan.
static func scene_act(rng: RandomNumberGenerator, w: int, student: Node = null) -> void:
	var plan := Journey.plan_of(w)
	if plan == null:
		return
	var things := plan.movers() + plan.jobs() + plan.pieces()
	if things.is_empty():
		return
	var kind := BotStudent.kind_of(Net.my_seat)
	var i := _pick(rng, w, plan, things, kind, student)
	var d: Dictionary = things[i]
	if i < plan.movers().size():
		_near(student, ScenePlan.fp(float(d.path[0][0]), float(d.path[0][1])), rng)
		_hold("m_" + str(d.id))
		_mark(w, plan, "find_" + str(d.id))
		if rng.randf() < 0.5:
			_mark(w, plan, "apart_" + str(d.id))
		Net.send_event("hold", {"h": 1, "o": ""})
		return
	var job := i < plan.movers().size() + plan.jobs().size()
	var ans := str(d.id) if job else ScenePlan.piece_answer(d)
	var mk := str(d.id) if job else ScenePlan.piece_mark(d)
	var ok := mk != "" and rng.randf() < float(kind.skill)
	if job:
		_near(student, ScenePlan.fp(float(d.at[0]), float(d.at[1])), rng)
	else:
		_near(student, plan.spot(d.get("at")), rng)
		_hold(str(d.id))
	if ans != "":
		Net.send_event("try", {"s": w, "k": plan.answer(ans), "ok": 1 if ok else 0, "w": -1 if ok else rng.randi() % 3})
	if student:
		student.set_meta("journey_again", -1 if ok or mk == "" else i)
	if ok:
		_mark(w, plan, mk)
	if not job:
		Net.send_event("hold", {"h": 1, "o": ""})

## Which thing next: most often the one just missed, then what a classmate beside them has done, then something not
## done yet; a wanderer picks anything.
static func _pick(rng: RandomNumberGenerator, w: int, plan: ScenePlan, things: Array, kind: Dictionary, student: Node) -> int:
	var any := rng.randi() % things.size()
	var sys := Net.sim.system("journey") as JourneySystem if Net.sim else null
	if student == null or sys == null:
		return any
	var again: int = student.get_meta("journey_again", -1)
	if again >= 0 and again < things.size() and rng.randf() < 0.75:
		return again
	var mine := JourneySystem.marks_of({"marks": sys.marks}, Net.my_seat, Journey.key_of(w))
	var left := []
	for i in things.size():
		if not plan.mark(_mark_of(plan, things, i)) in mine:
			left.append(i)
	if rng.randf() < float(kind.social):
		var bot := student as BotStudent
		var pal := _pal(w, sys)
		if pal > 0 and bot:
			var head: Vector3 = Net.players[pal].head
			student.set_meta("journey_pal", head)
			var theirs := JourneySystem.marks_of({"marks": sys.marks}, pal, Journey.key_of(w))
			for i: int in left:
				if plan.mark(_mark_of(plan, things, i)) in theirs:
					return i
	if left.is_empty() or rng.randf() < float(kind.roam) * 0.3:
		return any
	return left[rng.randi() % left.size()]

static func _mark_of(plan: ScenePlan, things: Array, i: int) -> String:
	if i < plan.movers().size():
		return "find_" + str(things[i].id)
	return str(things[i].id) if i < plan.movers().size() + plan.jobs().size() else ScenePlan.piece_mark(things[i])

## The classmate this student sticks with: the one a seat before them, when they are in the same scene.
static func _pal(w: int, sys: JourneySystem) -> int:
	for id in Net.real_players():
		var seat := int(Net.players[id].seat)
		if seat == Net.my_seat - 1 and int(sys.where.get(str(seat), -1)) == w:
			return id
	return 0

## Goes to a spot, or beside the classmate they are with.
static func _near(student: Node, p: Vector3, rng: RandomNumberGenerator) -> void:
	var bot := student as BotStudent
	if bot == null:
		return
	if student.has_meta("journey_pal"):
		var head: Vector3 = student.get_meta("journey_pal")
		student.remove_meta("journey_pal")
		bot.go(head + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 0.9)
		return
	bot.go(p + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8)))

static func _hold(id: String) -> void:
	Net.send_event("hold", {"h": 1, "o": id, "a": 0})
	if HeadsetAnalytics.inst:
		HeadsetAnalytics.inst.own_held(id)

static func _mark(w: int, plan: ScenePlan, name: String) -> void:
	Net.send_event("mark", {"s": w, "m": plan.mark(name)})

static func next_spot(b: Dictionary) -> Vector3:
	var plan := Journey.plan_of(Journey.next_scene(-1))
	var all := plan.visits() if plan else []
	if all.is_empty():
		return Vector3(randf_range(-5, 5), 0, randf_range(-8, 8))
	var v: Dictionary = all[randi() % all.size()]
	b.wait = randf_range(0.6, 1.4) * float(v.stay)
	return ScenePlan.fp(v.at.x + randf_range(-0.8, 0.8), v.at.y + randf_range(-0.8, 0.8))
