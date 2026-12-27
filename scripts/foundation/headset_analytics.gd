class_name HeadsetAnalytics
extends Node
## Student Analytics that only this headset can know, written into this student's own file. Made by main.gd for every
## player, so every game has it. The Student Analytics kit (addons/student_analytics, the StudentData autoload) watches the
## headset by itself: talking time, the area the student is in, the headset coming off, a low frame rate, a lost link, and
## what the experience teaches. This tells the kit where the class is (follow), and adds what only this foundation knows:
##
##   checkpoint     where this student is, on every scene change and every CHECKPOINT_S seconds: the scene, the
##                  class time, and the game's own part for this student (save_for). The console keeps the latest.
##   resume         when the facilitator taps Resume, the game's part comes back (resume_with), once the headset
##                  has read the class's log up to now. Where the class has got to is never in a checkpoint: that
##                  comes from the log, so a student who comes back lands where everyone is now.
##   link_trouble   "behind": catching up with the class after a pause or a Wi-Fi gap, with how long in ms
##   guide_talk     a guide said a line (Voice), and where they stood
##   grab           a thing of the student's own (Grabbable.shared = false) picked up, which the class never hears
##                  about; also counted for the teacher report (ClassReport.my_own)
##
## The class's own lines (activities, shared grabs and places) are StudentAnalytics', in the shared rules.
## Nothing here is a rule: it measures this headset with its own clock, which is fine for a line in a file.

## A game's part of a checkpoint: Callable() -> Dictionary (small, plain: what only this student has, such as a
## tool they carry). Set in Game.install_player.
static var save_for := Callable()
## Callable(saved: Dictionary): the game's part of the last checkpoint, after a Resume.
static var resume_with := Callable()
const CHECKPOINT_S := 30.0

static var inst: HeadsetAnalytics

var main: Node
var grab: GrabHands
var _scene := ""
var _since_checkpoint := 0.0
var _behind_ms := -1
var _resumed := false

func _ready() -> void:
	inst = self
	if Voice.inst:
		Voice.inst.line_started.connect(func(_id: String, who: String, at: Variant):
			if at is Vector3:
				StudentData.guide_spoke(who, at, Voice.inst._left))
	Net.state_received.connect(_on_state)
	Net.caught_up.connect(_on_caught_up)
	if grab:
		grab.picked.connect(_on_picked)

func _process(delta: float) -> void:
	follow()
	if not Net.core:
		return
	_since_checkpoint += delta
	if _since_checkpoint >= CHECKPOINT_S and not Net.replaying:
		checkpoint()
	# behind the class: the log is being caught up after a gap
	if Net.catching_up and _behind_ms < 0:
		_behind_ms = Time.get_ticks_msec()
	elif not Net.catching_up and _behind_ms >= 0:
		StudentData.line("link_trouble", {"issue": "behind", "ms": Time.get_ticks_msec() - _behind_ms})
		_behind_ms = -1

## Tells the kit which run, scene and level this student is in. A teacher's headset writes nothing.
func follow() -> void:
	var sim := Net.sim
	if sim == null or Net.replaying:
		return
	StudentData.paused = sim.is_teacher(Net.my_seat)
	StudentData.scene = sim.scene
	StudentData.level = StudentAnalytics.level_now(sim)
	var an := sim.system("analytics") as StudentAnalytics
	var run := str(an.joined.get(str(Net.my_seat), "")) if an else ""
	if StudentData.run != run:
		StudentData.run = run

func _on_state(st: Dictionary) -> void:
	var sc := str(st.get("scene", ""))
	if sc != _scene:
		_scene = sc
		if Net.core and not Net.replaying:
			checkpoint()

## Saves where this student is now (also called on every scene change).
func checkpoint() -> void:
	_since_checkpoint = 0.0
	var s := {"scene": _scene, "t": int(Net.sim.t) if Net.sim else 0}
	if save_for.is_valid():
		var mine: Variant = save_for.call()
		if mine is Dictionary and not (mine as Dictionary).is_empty():
			s["game"] = mine
	if Net.core and not Net.replaying:
		Core.checkpoint(s)   # a teacher's headset too: this is for Resume, not for the report

func _on_caught_up() -> void:
	if _resumed or Net.resume.is_empty():
		return
	_resumed = true
	var g: Variant = Net.resume.get("game", {})
	if resume_with.is_valid() and g is Dictionary and not (g as Dictionary).is_empty():
		resume_with.call(g)
	print("[analytics] resumed from the last checkpoint (scene %s)" % str(Net.resume.get("scene", "?")))

## A thing of the student's own picked up: only this headset knows, so it goes straight into this student's file
## (and their report line). On the laptop path it goes to the laptop, which writes everyone's report.
func _on_picked(thing: Grabbable, _hand: int) -> void:
	if not thing.shared:
		own_held(thing.id)

func own_held(id: String) -> void:
	var sc := str(Net.sim.scene) if Net.sim else _scene
	var list: Array = ClassReport.my_own.get(sc, [])
	if not id in list:
		list.append(id)
		ClassReport.my_own[sc] = list
	var analytics := Net.sim.system("analytics") as StudentAnalytics if Net.sim else null
	if analytics and analytics.run != "" and not Net.replaying:
		StudentData.line("grab", {"run": analytics.run, "obj": StudentAnalytics.object_code(id), "thing": Analytics.code(id)})
	if Net.core:
		Analytics.log_event("own_held", {"seat": Net.my_seat, "id": id.left(40)})
	else:
		Net.send_event("own_held", {"id": id.left(40)})

func _exit_tree() -> void:
	if inst == self:
		inst = null
	save_for = Callable()
	resume_with = Callable()
