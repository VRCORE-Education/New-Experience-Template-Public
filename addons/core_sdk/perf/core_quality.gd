class_name CoreQuality
extends Node
## Adaptive graphics quality: holds the headset's refresh rate (90 Hz on a Pico 4 Ultra) and
## spends whatever is left on the best picture it can.
##
## It knows the headset (Pico 4 Ultra, Pico 4, Quest 2/3, or the laptop in desktop test mode)
## and starts at that headset's level, or at the level this headset settled on last time.
## Then, once a second, it looks at how long the GPU and the CPU took per frame:
##   - frames late, or the busier of the two above 95% of the frame: one level down, now;
##   - well under budget for several seconds, with room for the next level's cost: one level
##     up. A level that fails soon after going up waits longer each time before it's tried
##     again, so the picture doesn't flicker between two levels.
## fps alone can't show headroom (it sits at 90 whether the GPU is 50% or 95% busy), which is
## why it works from frame times.
##
## Only how things are drawn changes, never what is in the scene. The GPU ladder, cheapest
## first (anti-aliasing is the last thing to drop, never below 2x: jagged, crawling edges are
## very visible in VR, and MSAA is cheap on a tiled mobile GPU):
##    0  2x MSAA  foveation 3  render scale 0.85  far detail cut
##    1  2x MSAA  foveation 3  scale 0.92
##    2  2x MSAA  foveation 3  scale 1.0
##    3  2x MSAA  foveation 2
##    4  4x MSAA  foveation 2
##    5  4x MSAA  foveation 1             (the old Democracy in Athens best)
##    6  + sun shadows
##    7  + foveation off, more distant detail
##    8  + render scale 1.15 (sharper than native)
##    9  + render scale 1.3
## Quest 2 has its own ladder (QUEST2_LEVELS): render scale 0.7, 0.8, 0.9 at the bottom, and it
## stops at shadows with no supersampling. It falls back 90 -> 80 -> 72 Hz.
## HTC Vive Focus 3 and Focus Vision have their own too (FOCUS_LEVELS): HTC's runtime has no
## foveation Godot can use, and on a Compatibility headset the 3D render scale stays 1.0, so their
## levels change the size of the picture the runtime is handed (OpenXR's render target size
## multiplier), which the runtime then fits to the screen itself. They fall back 90 -> 75 Hz and
## ask for boost clocks on both the GPU and the CPU.
## When the CPU is the bottleneck, GPU settings wouldn't help, so a separate CPU level (0-2)
## goes down instead: games read Core.graphics.setting("far_anim_hz") to animate far-off
## characters less often, and "foot_lock_m" / "foot_lock_max" for how near, and how many,
## people get planted feet (foot IK, the most CPU-hungry part of drawing a person).
##
## If even level 0 can't hold the refresh rate, it asks for the next lower rate (90 -> 72),
## and switches only when the game calls scene_changed(), so nobody gets a jolt mid-moment.
## At 72 Hz with lots of room to spare it goes back up the same way.
##
## On the laptop (desktop test mode) it runs on the predicted Pico 4 Ultra frame times from
## CorePerf, so the laptop shows the level a headset would pick and draws with it.
##
## Use:
##   Core.graphics.changed.connect(func(s): sun.shadow_enabled = s.shadows)
##   Core.graphics.setting("far_anim_hz", 30)
##   Core.graphics.scene_changed()        # a good moment for a refresh-rate switch
##   Core.graphics.lock(5) / unlock()     # facilitator: whole class on one level
## Lights in the group "core_shadows" get shadows switched for you.

## The level or settings changed. settings: see _settings().
signal changed(settings: Dictionary)
## A refresh-rate change is waiting for scene_changed() (hz is the rate it wants).
signal refresh_change_pending(hz: float)

const SAVE_PATH := "user://core_quality.cfg"

const GPU_LEVELS := [
	{"msaa": 2, "foveation": 3, "scale": 0.85, "shadows": false, "lod": 2.0},
	{"msaa": 2, "foveation": 3, "scale": 0.92, "shadows": false, "lod": 1.5},
	{"msaa": 2, "foveation": 3, "scale": 1.0, "shadows": false, "lod": 1.25},
	{"msaa": 2, "foveation": 2, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 2, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 1, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 1, "scale": 1.0, "shadows": true, "lod": 1.0},
	{"msaa": 4, "foveation": 0, "scale": 1.0, "shadows": true, "lod": 0.75},
	{"msaa": 4, "foveation": 0, "scale": 1.15, "shadows": true, "lod": 0.6},
	{"msaa": 4, "foveation": 0, "scale": 1.3, "shadows": true, "lod": 0.5},
]
## Quest 2 (XR2 gen 1, roughly half a Pico 4 Ultra's GPU): its own ladder, cheaper at the
## bottom (render scale down to 0.7) and stopping at shadows, no supersampling.
const QUEST2_LEVELS := [
	{"msaa": 2, "foveation": 3, "scale": 0.7, "shadows": false, "lod": 2.0},
	{"msaa": 2, "foveation": 3, "scale": 0.8, "shadows": false, "lod": 1.75},
	{"msaa": 2, "foveation": 3, "scale": 0.9, "shadows": false, "lod": 1.5},
	{"msaa": 2, "foveation": 3, "scale": 1.0, "shadows": false, "lod": 1.25},
	{"msaa": 2, "foveation": 2, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 2, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 1, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 1, "scale": 1.0, "shadows": true, "lod": 1.0},
]
## HTC Vive Focus 3 / Focus Vision (XR2 gen 1, 2448 x 2448 a eye): "scale" here is the OpenXR render
## target size multiplier (FOCUS_XR_SCALE), the one way to draw fewer pixels there. Foveation is 0:
## HTC's runtime offers none that Godot drives. One game ran 39-47 fps in play on
## a Focus 3 at full size with 2x MSAA, so it starts well down the ladder.
const FOCUS_LEVELS := [
	{"msaa": 2, "foveation": 0, "scale": 0.6, "shadows": false, "lod": 2.0},
	{"msaa": 2, "foveation": 0, "scale": 0.68, "shadows": false, "lod": 1.5},
	{"msaa": 2, "foveation": 0, "scale": 0.76, "shadows": false, "lod": 1.25},
	{"msaa": 2, "foveation": 0, "scale": 0.84, "shadows": false, "lod": 1.0},
	{"msaa": 2, "foveation": 0, "scale": 0.92, "shadows": false, "lod": 1.0},
	{"msaa": 2, "foveation": 0, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 0, "scale": 1.0, "shadows": false, "lod": 1.0},
	{"msaa": 4, "foveation": 0, "scale": 1.0, "shadows": true, "lod": 1.0},
]
const CPU_LEVELS := [
	{"far_anim_hz": 6.0, "foot_lock_m": 6.0, "foot_lock_max": 6},
	{"far_anim_hz": 15.0, "foot_lock_m": 10.0, "foot_lock_max": 12},
	{"far_anim_hz": 0.0, "foot_lock_m": 16.0, "foot_lock_max": 24},   # 0 = every frame
]

## Per headset: where to start the first time, the best level worth trying, the refresh rates
## to fall back through (best first). Matched against the device and OpenXR system names.
const PROFILES := {
	# gpu_power 3 (boost): at "sustained high" a Pico 4 Ultra held its GPU at its lowest clock, 492 MHz, even at 99% busy;
	# asked for boost it ran 599 MHz, 22% more, and sat at 56 C over eight minutes (headset 32, 16 Nov 2026).
	"pico4ultra": {"name": "Pico 4 Ultra", "start": 5, "max": 9, "rates": [90.0, 72.0], "gpu_power": 3},
	"pico4": {"name": "Pico 4", "start": 4, "max": 8, "rates": [90.0, 72.0]},
	"quest3": {"name": "Quest 3", "start": 5, "max": 9, "rates": [90.0, 72.0]},
	"quest2": {"name": "Quest 2", "start": 3, "max": 7, "rates": [90.0, 80.0, 72.0], "levels": QUEST2_LEVELS},
	# HTC: 75 Hz is the only lower rate (getSupportFPS 75, 90). On 9 Dec 2026 a Focus 3 held its GPU at
	# 490 MHz of 587 all session, so ask for boost on both. "xr_scale": levels set the render target size.
	"focus3": {"name": "Vive Focus 3", "start": 2, "max": 7, "rates": [90.0, 75.0], "levels": FOCUS_LEVELS,
		"gpu_power": 3, "cpu_power": 3, "xr_scale": true},
	"focusvision": {"name": "Vive Focus Vision", "start": 2, "max": 7, "rates": [90.0, 75.0], "levels": FOCUS_LEVELS,
		"gpu_power": 3, "cpu_power": 3, "xr_scale": true},
	"desktop": {"name": "Laptop, as a Pico 4 Ultra", "start": 5, "max": 9, "rates": [90.0, 72.0]},
	"unknown": {"name": "Unknown headset", "start": 3, "max": 9, "rates": [90.0, 72.0]},
}

const DOWN_LOAD := 0.95      # busier side above this share of the frame: go down
const UP_LOAD := 0.82        # the next level must be predicted under this to go up
const LATE_DOWN := 0.03      # share of late frames that forces a step down
const UP_WINDOWS := 5        # good seconds in a row before going up
const FAIL_WAIT := 30.0      # seconds before retrying a level that failed; doubles each time
const SLOW_FPS := 0.96      # no GPU timer: a steady rate under this share of the refresh is too slow
const UP_FPS := 0.985       # no GPU timer: only go up from (nearly) the full refresh rate

## false: measure and decide, but don't touch the viewport or XR settings (the game applies
## settings itself from changed).
var apply_settings := true
var device := "unknown"
## Set before adding the node to skip detection (tests; --core-quality-device=quest2 does the same).
var device_override := ""
var profile: Dictionary = PROFILES.unknown
## The GPU ladder for this headset (GPU_LEVELS, or the profile's own).
var levels: Array = GPU_LEVELS
var level := 5
var cpu_level := 2
var max_level := 9
var locked := -1
var refresh := 0.0           # the rate running now
var wanted_refresh := 0.0    # the rate the game asked for (the best one)
var pending_refresh := 0.0   # a switch waiting for scene_changed(); 0 = none
## The last second's measurements (for HUDs and the facilitator).
var fps := 0.0
var gpu_ms := 0.0
var cpu_ms := 0.0
var budget_ms := 11.1
var late := 0.0
var bound := "-"
var reason := "start"
var gpu_source := "none"     # "timer", "kgsl", "predicted", "none" (fps only)
## The runtime's own word that the game's frames are late (XR_EXT_performance_settings rendering
## or compositing warnings), counted since the start. HTC's runtime sends these while its
## compositor is filling in frames the game didn't deliver.
var runtime_warnings := 0

var _xr: XRInterface
var _on_headset := false
var _late_frames := 0
var _frames := 0
var _t := 0.0
var _good := 0
var _hot := 0
var _hold := 3.0
var _since_up := 999.0
var _fail_until := {}        # level -> time it may be tried again
var _fail_count := {}
var _now := 0.0
var _stable := 0.0
var _saved_level := -1
var _thermal_cap := -1
var _thermal_until := 0.0
var _floor_bad := 0.0
var _top_good := 0.0
var _runtime_late_until := -1.0   # until then the runtime says frames are late
var _last_print := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_xr = XRServer.primary_interface
	_on_headset = _xr != null and _xr.is_initialized() and get_viewport().use_xr
	device = device_override if device_override != "" else _detect_device()
	if Core._args().has("core-quality-device"):
		device = str(Core._args()["core-quality-device"])
	profile = PROFILES.get(device, PROFILES.unknown)
	levels = profile.get("levels", GPU_LEVELS)
	max_level = mini(profile.max, levels.size() - 1)
	refresh = _current_refresh()
	wanted_refresh = refresh if refresh > 0.0 else float(profile.rates[0])
	if refresh <= 0.0:
		refresh = wanted_refresh
	level = profile.start
	_load()
	if Core._args().has("core-quality"):
		lock(int(Core._args()["core-quality"]))
	if _xr is OpenXRInterface:
		var oxr := _xr as OpenXRInterface
		# Ask the runtime for steady high clocks (XR_EXT_performance_settings), and listen for
		# its thermal warnings.
		_ask_clocks()
		# A runtime may forget the request when the headset sleeps or another app takes over: ask again.
		if oxr.has_signal("session_focussed"):
			oxr.connect("session_focussed", _ask_clocks)
		for sig in ["gpu_level_changed", "cpu_level_changed"]:
			if oxr.has_signal(sig):
				oxr.connect(sig, _on_perf_note.bind(sig.left(3)))
		# A refresh-rate request (the game asks for 90 Hz in its _ready) takes effect a few frames
		# later, so the rate read above can still be the runtime's default 72. Follow the runtime.
		if oxr.has_signal("refresh_rate_changed"):
			oxr.connect("refresh_rate_changed", _on_runtime_refresh)
	if Core.perf:
		if _on_headset:
			Core.perf.sample_recorded.connect(_on_sample)
		else:
			Core.perf.predicted.connect(_on_prediction)
	budget_ms = 1000.0 / refresh
	_apply()
	tree_exiting.connect(_save)


## Asks the runtime for steady high clocks, or boost where the profile says (XR_EXT_performance_settings).
func _ask_clocks() -> void:
	if _xr is OpenXRInterface and _xr.has_method("set_gpu_level"):
		_xr.call("set_gpu_level", int(profile.get("gpu_power", 2)))   # 2: PERF_SETTINGS_LEVEL_SUSTAINED_HIGH, 3: BOOST
		_xr.call("set_cpu_level", int(profile.get("cpu_power", 2)))


## The current value of one setting (see levels and CPU_LEVELS), or fallback.
func setting(key: String, fallback: Variant = null) -> Variant:
	return _settings().get(key, fallback)


## Everything the current levels ask for, plus status.
func _settings() -> Dictionary:
	var s: Dictionary = levels[level].duplicate()
	s.merge(CPU_LEVELS[cpu_level])
	s.merge({"level": level, "cpu_level": cpu_level, "max_level": max_level, "refresh": refresh,
		"locked": locked >= 0, "reason": reason, "device": device})
	return s


## Keep every headset on one GPU level (the facilitator's choice). -1 or unlock() frees it.
func lock(l: int) -> void:
	if l < 0:
		unlock()
		return
	locked = clampi(l, 0, max_level)   # a Pico level past the Quest 2's top means its top
	_set_level(locked, "locked")


func unlock() -> void:
	if locked < 0:
		return
	locked = -1
	reason = "unlocked"
	_hold = 2.0
	changed.emit(_settings())


## Call at a scene change, a fade or a teleport: if a refresh-rate switch is waiting, it
## happens now.
func scene_changed() -> void:
	if pending_refresh <= 0.0:
		return
	var hz := pending_refresh
	pending_refresh = 0.0
	_set_refresh(hz)


## One line for HUDs: "L5/9 4xMSAA f1 1.00  GPU 7.4 CPU 5.1 of 11.1 ms  90 Hz".
func summary() -> String:
	var g: Dictionary = levels[level]
	return "quality %d/%d%s  %dx MSAA  fov %d  scale %.2f%s  |  GPU %s  CPU %.1f of %.1f ms  %.0f Hz%s" % [
		level, max_level, " LOCKED" if locked >= 0 else "", g.msaa, g.foveation, g.scale,
		"  shadows" if g.shadows else "", "%.1f" % gpu_ms if gpu_source != "none" else "?",
		cpu_ms, budget_ms, refresh, "  (wants %.0f Hz)" % pending_refresh if pending_refresh > 0.0 else ""]


# ---------------------------------------------------------------- measuring

func _process(delta: float) -> void:
	_now += delta
	_hold -= delta
	_since_up += delta
	_frames += 1
	_t += delta
	if delta * 1000.0 > budget_ms * 1.5:
		_late_frames += 1
	# Without CorePerf there are no frame times: decide from fps and late frames alone.
	if Core.perf == null and _t >= 1.0:
		var lt := float(_late_frames) / _frames
		fps = _frames / _t
		_reset_window()
		_decide(-1.0, -1.0, lt)


func _reset_window() -> void:
	_frames = 0
	_late_frames = 0
	_t = 0.0


# Headset: a CorePerf sample, once a second.
func _on_sample(s: Dictionary) -> void:
	var lt := float(_late_frames) / maxf(1.0, _frames)
	fps = s.fps
	_reset_window()
	var g := -1.0
	if float(s.get("gpu_ms", 0.0)) > 0.05:
		g = s.gpu_ms
		gpu_source = "timer"
	elif s.has("gpu_busy_ms"):
		g = s.gpu_busy_ms
		# The GPU's clock moves with load. Busy time at a low clock overstates what the work
		# would take at full clock, so scale it (the governor raises the clock as load grows).
		if s.has("gpu_mhz") and s.has("gpu_max_mhz") and s.gpu_max_mhz > 0:
			g *= clampf(s.gpu_mhz / s.gpu_max_mhz, 0.5, 1.0)
		gpu_source = "kgsl"
	else:
		gpu_source = "none"
	var c := float(s.get("process_ms", 0.0)) + float(s.get("physics_ms", 0.0)) + float(s.get("render_cpu_ms", 0.0))
	_decide(g, c, lt)


# Laptop: the predicted Pico 4 Ultra frame, once a second. It follows our level through
# CorePerf.headset_settings.
func _on_prediction(p: Dictionary) -> void:
	fps = p.fps
	_reset_window()   # the laptop's own late frames say nothing about the headset
	gpu_source = "predicted"
	# No late-frame share: the uncalibrated model's error bar would make every frame look
	# risky. The predicted GPU and CPU times against the budget decide instead.
	_decide(p.gpu_ms, p.cpu_ms, 0.0)


# ---------------------------------------------------------------- deciding

func _decide(g: float, c: float, lt: float) -> void:
	# The runtime says frames are late (HTC: its compositor is filling in for the game): believe it
	# even when the game's own frame times look fine, as they can while the GPU runs a frame behind.
	if _runtime_late():
		lt = maxf(lt, LATE_DOWN + 0.01)
	gpu_ms = maxf(g, 0.0)
	cpu_ms = maxf(c, 0.0)
	late = lt
	budget_ms = 1000.0 / refresh
	var gl := g / budget_ms if g >= 0.0 else -1.0
	var cl := c / budget_ms if c >= 0.0 else -1.0
	# No GPU timer (a Pico gives none): a GPU-bound game then runs at a steady rate under the refresh,
	# say 79 of 90, with no single frame late enough to count, and nothing here saw it (Groundbreakers
	# climbed to level 7 and stayed at 79 fps, 16 Nov 2026). So the frame rate itself is read: well
	# under the refresh, the frame's own length stands in for the GPU's.
	# (Not when the CPU is what is over: its own time says so, and a cheaper picture wouldn't help.)
	if g < 0.0 and cl < DOWN_LOAD and fps > 0.0 and fps < refresh * SLOW_FPS:
		gl = (1000.0 / fps) / budget_ms
	bound = "-" if gl < 0.0 and cl < 0.0 else ("GPU" if gl >= cl else "CPU")
	_check_refresh(gl, cl, lt)
	if locked >= 0 or _hold > 0.0:
		return
	var cap := _cap()

	# Too slow: step down now.
	var hot := lt > LATE_DOWN or maxf(gl, cl) > DOWN_LOAD
	_hot = _hot + 1 if hot else 0
	if lt > LATE_DOWN or _hot >= 2 or level > cap:
		_good = 0
		_hot = 0
		# CPU-bound: a cheaper picture wouldn't save any time, so only the CPU level drops.
		var cpu_only := bound == "CPU" and gl >= 0.0 and gl < 0.85 and level <= cap
		if cpu_only and cpu_level > 0:
			_set_cpu_level(cpu_level - 1, "CPU over budget")
		elif cpu_only:
			pass   # nothing left that helps at this rate; _check_refresh asks for a lower one
		elif level > 0:
			if _since_up < 15.0:
				_failed(level)   # the step up didn't hold
			var steps := 2 if lt > 0.25 and level > 1 else 1
			_set_level(mini(level - steps, cap), "late frames %.0f%%" % (lt * 100.0) if lt > LATE_DOWN else "%s %.0f%% busy" % [bound, maxf(gl, cl) * 100.0])
		elif cpu_level > 0:
			_set_cpu_level(cpu_level - 1, "lowest GPU level")
		_hold = 2.0
		return

	# Room to spare: step up after a few good seconds in a row.
	if lt > 0.005:
		_good = 0
		return
	_good += 1
	if _good < UP_WINDOWS:
		return
	if cl >= 0.0 and cl < 0.7 and cpu_level < CPU_LEVELS.size() - 1:
		_good = 0
		_set_cpu_level(cpu_level + 1, "CPU room")
		_hold = 3.0
		return
	var next := level + 1
	if next > cap or _now < float(_fail_until.get(next, 0.0)):
		return
	var predicted := gl * _cost(next) / _cost(level) if gl >= 0.0 else -1.0
	if gl < 0.0:
		# No GPU time on this device: try it from the full rate, and let the frame rate or late frames
		# bring it back down.
		if fps > 0.0 and fps < refresh * UP_FPS:
			_good = 0
			return
		if _good < UP_WINDOWS * 3:
			return
	elif predicted > UP_LOAD:
		return
	_good = 0
	_since_up = 0.0
	_set_level(next, "room: GPU %.0f%% -> %.0f%%" % [gl * 100.0, predicted * 100.0] if gl >= 0.0 else "no late frames")
	_hold = 3.0


func _cap() -> int:
	var cap := max_level
	if _thermal_cap >= 0 and _now < _thermal_until:
		cap = mini(cap, _thermal_cap)
	return cap


# Relative GPU cost of a level: pixels shaded (render scale squared, less what foveation
# skips), MSAA's extra samples, and shadows. Pessimistic: assumes the GPU is all pixel work.
func _cost(l: int) -> float:
	var g: Dictionary = levels[clampi(l, 0, levels.size() - 1)]
	var px: float = g.scale * g.scale * [1.0, 0.9, 0.8, 0.7][g.foveation]
	px *= 1.25 if g.msaa == 4 else 1.0
	px *= 1.15 if g.shadows else 1.0
	px *= 1.0 + 0.04 * (1.0 - g.lod)   # more distant detail: a little more geometry
	return px


func _failed(l: int) -> void:
	var n: int = _fail_count.get(l, 0) + 1
	_fail_count[l] = n
	_fail_until[l] = _now + FAIL_WAIT * pow(2.0, mini(n - 1, 4))


const RUNTIME_NOTE_S := 10.0   # a rendering warning counts this long after the runtime last said so
var _runtime_notes := {}       # "gpu"/"cpu" -> [notification level, time it came]


# XR_EXT_performance_settings notifications (Godot's sub_domain: 0 compositing, 1 rendering, 2 thermal;
# to: 0 normal, 1 warning, 2 impaired), from the GPU or the CPU side.
func _on_perf_note(sub_domain: int, _from: int, to: int, side: String) -> void:
	if sub_domain == 2:
		_on_thermal(to)
		return
	if sub_domain != 1:
		return   # compositing: the runtime's own work, not the game's
	# Rendering: the runtime has seen the game's frames come late. HTC sends these every few
	# seconds while a game runs under the refresh rate (9 Dec 2026: GPU warning and impaired all
	# through a game at 39-47 fps). They count as late frames until it says normal again.
	_runtime_notes[side] = [to, _now]
	if to >= 1:
		runtime_warnings += 1


func _runtime_late() -> bool:
	for side: String in _runtime_notes:
		var n: Array = _runtime_notes[side]
		if int(n[0]) >= 1 and _now - float(n[1]) < RUNTIME_NOTE_S:
			return true
	return false


# The runtime warns before throttling: step down and stay down for two minutes.
func _on_thermal(to: int) -> void:
	if to >= 1 and level > 0:
		_thermal_cap = level - 1
		_thermal_until = _now + 120.0
		_set_level(level - 1, "headset getting hot")
		_hold = 3.0


# ---------------------------------------------------------------- refresh rate

func _check_refresh(gl: float, cl: float, lt: float) -> void:
	var rates: Array = _rates()
	var i := rates.find(refresh)
	if i < 0:
		return
	# Still over with nothing left that helps (lowest levels, or CPU-bound at the lowest CPU
	# level): the next lower rate.
	var stuck := cpu_level == 0 and (level == 0 or (cl > gl and gl >= 0.0 and gl < 0.85))
	if stuck and (lt > LATE_DOWN or maxf(gl, cl) > DOWN_LOAD) and i + 1 < rates.size():
		_floor_bad += 1.0
		if _floor_bad >= 8.0 and pending_refresh == 0.0:
			_ask_refresh(rates[i + 1])
	else:
		_floor_bad = 0.0
	# At a lower rate with the top level and lots of room: the next higher one.
	if i > 0 and level >= _cap() and gl >= 0.0 and lt < 0.005 \
			and maxf(gl, cl) * refresh / float(rates[i - 1]) < 0.75:
		_top_good += 1.0
		if _top_good >= 30.0 and pending_refresh == 0.0:
			_ask_refresh(rates[i - 1])
	else:
		_top_good = 0.0


## The runtime changed the display rate (our request landing, or the system's own choice). Budget
## for what the display really runs at; a rate above the one we started with becomes the goal.
func _on_runtime_refresh(hz: float) -> void:
	if hz <= 0.0 or is_equal_approx(hz, refresh):
		return
	if hz > wanted_refresh:
		wanted_refresh = hz
	refresh = hz
	budget_ms = 1000.0 / hz
	Engine.physics_ticks_per_second = int(maxf(hz, 72.0))
	reason = "runtime %.0f Hz" % hz
	_apply()


func _ask_refresh(hz: float) -> void:
	pending_refresh = hz
	refresh_change_pending.emit(hz)
	if not _on_headset:
		scene_changed()   # the laptop has nobody to jolt


func _rates() -> Array:
	var out := []
	var avail := []
	if _xr is OpenXRInterface:
		avail = (_xr as OpenXRInterface).get_available_display_refresh_rates()
	# A headset that lists no rates can't be asked for another one (no refresh-rate extension):
	# stay on the rate it runs, rather than budget for one the screen never switched to.
	if _on_headset and avail.is_empty():
		return [refresh]
	for r in profile.rates:
		if r <= wanted_refresh + 0.5 and (avail.is_empty() or avail.has(r) or avail.has(float(r))):
			out.append(float(r))
	if out.is_empty():
		out.append(refresh)
	return out


func _set_refresh(hz: float) -> void:
	refresh = hz
	budget_ms = 1000.0 / hz
	if _on_headset and _xr is OpenXRInterface:
		(_xr as OpenXRInterface).display_refresh_rate = hz
		Engine.physics_ticks_per_second = int(maxf(hz, 72.0))
	_floor_bad = 0.0
	_top_good = 0.0
	_hold = 3.0
	reason = "refresh %.0f Hz" % hz
	_apply()


func _current_refresh() -> float:
	if _xr is OpenXRInterface and _on_headset:
		return (_xr as OpenXRInterface).display_refresh_rate
	return 0.0


# ---------------------------------------------------------------- applying

func _set_level(l: int, why: String) -> void:
	l = clampi(l, 0, levels.size() - 1)
	reason = why
	if l == level:
		changed.emit(_settings())
		return
	level = l
	_stable = 0.0
	_apply()


func _set_cpu_level(l: int, why: String) -> void:
	cpu_level = clampi(l, 0, CPU_LEVELS.size() - 1)
	reason = why
	changed.emit(_settings())


func _apply() -> void:
	var g: Dictionary = levels[level]
	if apply_settings:
		var vp := get_viewport()
		vp.msaa_3d = Viewport.MSAA_4X if g.msaa == 4 else Viewport.MSAA_2X
		vp.scaling_3d_scale = _render_scale(g.scale)
		vp.mesh_lod_threshold = g.lod
		if _on_headset and _xr is OpenXRInterface:
			(_xr as OpenXRInterface).foveation_level = g.foveation
			# HTC: a smaller picture for the runtime to fit to the screen. The swapchain is remade at the
			# new size on the next frame, and the runtime's own scaling is warp-safe.
			if profile.get("xr_scale", false) and not is_equal_approx((_xr as OpenXRInterface).render_target_size_multiplier, g.scale):
				(_xr as OpenXRInterface).render_target_size_multiplier = g.scale
		for n in get_tree().get_nodes_in_group("core_shadows"):
			if n is Light3D:
				(n as Light3D).shadow_enabled = g.shadows
	if Core.perf:
		Core.perf.headset_settings = {"msaa": g.msaa, "foveation": g.foveation, "scale": g.scale, "refresh": refresh}
	changed.emit(_settings())
	# On a headset every change goes to the log too (logcat), so a recording shows what it chose and why.
	var line := "[core quality] %s %s  (%s)" % [profile.get("name", device), summary(), reason]
	if (_on_headset or OS.has_environment("CORE_PERF_DEBUG") or DisplayServer.get_name() == "headless") and line != _last_print:
		_last_print = line
		print(line)


## The 3D render scale to use. On a headset with the Compatibility renderer it stays 1.0:
## there, a scale other than 1 renders both eyes through an extra resize step, a suspect in the
## "curved mirror" warping seen on a Quest 2 when turning the head. The other levers (MSAA,
## foveation, shadows, detail, refresh rate) still tune the headset.
func _render_scale(want: float) -> float:
	if _on_headset and str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", "")) == "gl_compatibility":
		return 1.0
	return want


# ---------------------------------------------------------------- device and memory

func _detect_device() -> String:
	if not _on_headset:
		return "desktop"
	var hay := OS.get_model_name().to_lower()
	if _xr.has_method("get_system_info"):
		hay += " " + str(_xr.call("get_system_info")).to_lower()
	# HTC first: its model names are "VIVE Focus 3" and "VIVE Focus Vision".
	if hay.contains("focus vision"):
		return "focusvision"
	if hay.contains("focus 3") or hay.contains("focus3") or (hay.contains("vive") and hay.contains("focus")):
		return "focus3"
	if hay.contains("ultra") or hay.contains("a9210"):
		return "pico4ultra"
	if hay.contains("pico"):
		return "pico4"
	if hay.contains("quest 3") or hay.contains("eureka"):
		return "quest3"
	if hay.contains("quest 2") or hay.contains("hollywood") or hay.contains("quest"):
		return "quest2"
	return "unknown"


# Remembered per device and game: the level it settled on, and the refresh rate.
func _key() -> String:
	return "%s/%s" % [ProjectSettings.get_setting("application/config/name", "game"), device]


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE_PATH) != OK:
		return
	var k := _key()
	_saved_level = int(c.get_value(k, "level", -1))
	if _saved_level >= 0:
		level = clampi(_saved_level - 1, 0, max_level)   # one below: start safe, climb in seconds
		reason = "remembered %d" % _saved_level
	var hz := float(c.get_value(k, "refresh", 0.0))
	if hz > 0.0 and hz < wanted_refresh and _rates().has(hz):
		_set_refresh(hz)


func _save() -> void:
	if locked >= 0:
		return
	var c := ConfigFile.new()
	c.load(SAVE_PATH)
	c.set_value(_key(), "level", level)
	c.set_value(_key(), "refresh", refresh)
	c.save(SAVE_PATH)


# Save now and then too, since a headset app is often killed rather than closed.
func _physics_process(delta: float) -> void:
	_stable += delta
	if _stable >= 30.0 and _stable - delta < 30.0:
		_save()
