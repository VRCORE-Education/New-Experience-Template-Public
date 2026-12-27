class_name CorePerf
extends Node
## Frame-rate measurement on both sides.
##
## On a headset it records calibration samples once a second: the real frame time, GPU busy
## time, CPU time, and what was drawn (draw calls, primitives, objects, eye size, MSAA,
## foveation). They go to user://core_perf/<date>.jsonl and, when Core Launcher started the
## game, to the console, which fits the Pico model from them (docs/desktop-test-mode.md).
##
## On the laptop (desktop test mode) it renders a tiny hidden view from the student's head
## with the headset's field of view, counts what a headset would draw from there, and asks
## the Pico model what frame time that would take on a Pico 4 Ultra. The panel (F1) shows
## the laptop's own fps next to the predicted headset fps, with its error bar and whether the
## model is calibrated.

signal sample_recorded(sample: Dictionary)
signal predicted(p: Dictionary)

const PROBE_SIZE := Vector2i(160, 144)
const PROBE_FOV := 96.0           # vertical degrees, wide enough to cover both eyes
const PROBE_EVERY_HEADSET := 2.0  # seconds between probe frames on the headset (at least)
## The probe frame draws the scene twice, so it can run late. On a headset it waits until the head
## has turned slower than PROBE_STILL_DEG_S for PROBE_STILL_S: a late frame while the head turns is
## the one the compositor has to reproject, and that is what users feel.
const PROBE_STILL_DEG_S := 15.0
const PROBE_STILL_S := 0.5

var on_headset := false
var model: PicoModel
var show_panel := true
## Settings the headset will run with (eye size, msaa, foveation, scale, refresh). Unset keys
## come from the model (what calibration headsets ran with). Games with auto-tuning can say
## which level they expect, e.g. Core.perf.headset_settings = {"msaa": 4, "foveation": 1}.
var headset_settings := {}
var last_prediction := {}
var bench_ms := 0.0

var _xr: XRInterface
var _probe: SubViewport
var _probe_cam: Camera3D
var _probe_counts := Vector3.ZERO   # draws, prims, objects (latest)
var _probe_frame := false
var _probe_timer := 0.0
var _still := 0.0                 # seconds the head has been (nearly) still, headset only
var _probe_head := Quaternion.IDENTITY
var _acc := {}
var _frames := 0
var _t := 0.0
var _file: FileAccess
var _panel: Label
var _panel_bg: PanelContainer
var _layer: CanvasLayer
var _measure_on := false
var _skip := 0


var _mark: Node
var _last_head := Quaternion.IDENTITY
## A frame is "late" when it took over 1.5 refresh intervals (the compositor had to reuse an old
## frame, which is what smears or warps the picture when the head turns). A head turn is faster
## than TURN_DEG_S. Each headset sample counts both, so a sick-making turn shows up in the log.
const LATE_FACTOR := 1.5
const TURN_DEG_S := 60.0


func _ready() -> void:
	process_priority = 1000000          # after every other node: the frame's game work is done
	process_physics_priority = 1000000
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mark = preload("core_frame_mark.gd").new()
	add_child(_mark)
	_xr = XRServer.primary_interface
	on_headset = _xr != null and _xr.is_initialized() and get_viewport().use_xr
	model = PicoModel.load_best([str(Core._args().get("core-pico-model", ""))])
	if Core.online and not on_headset:
		_fetch_model()
	_reset()
	_make_probe()
	if not on_headset and DisplayServer.get_name() != "headless":
		_make_panel()
	# A short CPU benchmark, the same on both machines, sets how much slower the headset is.
	get_tree().create_timer(1.5).timeout.connect(func():
		bench_ms = run_bench()
		_skip = 2)   # leave the benchmark's frames out of the measurements


## A fixed GDScript workload (vectors, dictionaries, arrays, calls). Best of three, in ms.
static func run_bench() -> float:
	var best := INF
	for r in 3:
		var t0 := Time.get_ticks_usec()
		var acc := 0.0
		var d := {}
		var v := Vector3(1, 2, 3)
		var arr: Array[float] = []
		for i in 20000:
			v = (v * 1.0001 + Vector3(0.1, -0.2, 0.3)).normalized() * 2.0
			acc += v.dot(Vector3.UP) + sin(float(i) * 0.01)
			d[i % 97] = acc
			if i % 7 == 0:
				arr.append(acc)
		arr.sort()
		acc += arr[0] + float(d.size())
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0)
	return best


func _reset() -> void:
	_acc = {"frame": 0.0, "gpu": 0.0, "rcpu": 0.0, "proc": 0.0, "phys": 0.0, "draws": 0.0, "prims": 0.0, "objs": 0.0, "n": 0,
		"max_frame": 0.0, "late": 0, "turn_max": 0.0, "turn_frames": 0, "turn_late": 0}
	_frames = 0
	_t = 0.0


func _make_probe() -> void:
	_probe = SubViewport.new()
	_probe.name = "CoreHeadsetProbe"
	_probe.size = PROBE_SIZE
	_probe.msaa_3d = Viewport.MSAA_DISABLED
	_probe.render_target_update_mode = SubViewport.UPDATE_DISABLED if on_headset else SubViewport.UPDATE_ALWAYS
	_probe.positional_shadow_atlas_size = 0
	_probe.audio_listener_enable_3d = false
	add_child(_probe)
	_probe_cam = Camera3D.new()
	_probe_cam.fov = PROBE_FOV
	_probe_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_probe.add_child(_probe_cam)
	_probe_cam.current = true


## The headset eye's width in pixels: what the game says it will run with, else the model's calibration headsets.
func _eye_w() -> int:
	var w := int(headset_settings.get("eye_w", model.eye_w if model else 1832))
	return maxi(w, PROBE_SIZE.x)


func _head() -> Transform3D:
	return Core._head()


func _physics_process(_d: float) -> void:
	_mark.physics_us += Time.get_ticks_usec() - _mark.physics_start


func _process(delta: float) -> void:
	var root_rid := get_viewport().get_viewport_rid()
	if not _measure_on:
		RenderingServer.viewport_set_measure_render_time(root_rid, true)
		_measure_on = true

	# Point the probe where the headset would look from.
	var xr_cam := _xr_camera()
	if xr_cam:
		_probe_cam.cull_mask = xr_cam.cull_mask
		_probe_cam.near = xr_cam.near
		_probe_cam.far = xr_cam.far
		_probe_cam.environment = xr_cam.environment
	_probe_cam.global_transform = _head()
	# Mesh levels are picked by on-screen size in pixels, so a 160 px probe would pick levels as if everything were
	# about 11x further away than on a headset eye. Scale the game's threshold by the probe's width against the eye's.
	_probe.mesh_lod_threshold = get_viewport().mesh_lod_threshold * PROBE_SIZE.x / float(_eye_w())
	var prid := _probe.get_viewport_rid()
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var pc := Vector3(
		RenderingServer.viewport_get_render_info(prid, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(prid, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(prid, vis, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))
	if pc.x > 0:
		_probe_counts = pc

	var was_probe := _probe_frame or _skip > 0
	_skip = maxi(0, _skip - 1)
	_probe_frame = false
	if on_headset:
		_probe_timer += delta
		var q := XRServer.get_hmd_transform().basis.get_rotation_quaternion()
		var turn := rad_to_deg(_probe_head.angle_to(q)) / maxf(delta, 0.001)
		_probe_head = q
		_still = _still + delta if turn < PROBE_STILL_DEG_S else 0.0
		if _probe_timer >= PROBE_EVERY_HEADSET and _still >= PROBE_STILL_S:
			_probe_timer = 0.0
			_probe.render_target_update_mode = SubViewport.UPDATE_ONCE
			_probe_frame = true

	# Accumulate this frame (frames that also drew the probe on a headset are left out).
	_t += delta
	_frames += 1
	if not was_probe:
		_acc.frame += delta * 1000.0
		_acc.gpu += RenderingServer.viewport_get_measured_render_time_gpu(root_rid)
		_acc.rcpu += RenderingServer.viewport_get_measured_render_time_cpu(root_rid)
		_acc.proc += (Time.get_ticks_usec() - _mark.process_start) / 1000.0
		_acc.phys += _mark.physics_us / 1000.0
		_acc.draws += RenderingServer.viewport_get_render_info(root_rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		_acc.prims += RenderingServer.viewport_get_render_info(root_rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		_acc.objs += RenderingServer.viewport_get_render_info(root_rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
		_acc.n += 1
		if on_headset:
			_frame_timing(delta)
	_mark.physics_us = 0
	if _t < 1.0 or _acc.n == 0:
		return
	var n := float(_acc.n)
	var s := {
		"fps": _frames / _t,
		"frame_ms": _acc.frame / n,
		"gpu_ms": _acc.gpu / n,
		"render_cpu_ms": _acc.rcpu / n,
		"process_ms": _acc.proc / n,
		"physics_ms": _acc.phys / n,
		"draws": _acc.draws / n,
		"prims": _acc.prims / n,
		"objects": _acc.objs / n,
		"probe_draws": _probe_counts.x,
		"probe_prims": _probe_counts.y,
		"probe_objects": _probe_counts.z,
	}
	if on_headset:
		s.merge({"max_frame_ms": _acc.max_frame, "late_frames": _acc.late, "late_pct": 100.0 * _acc.late / n,
			"turn_deg_s_max": _acc.turn_max, "turn_frames": _acc.turn_frames, "turn_late_frames": _acc.turn_late})
	_reset()
	if OS.has_environment("CORE_PERF_DEBUG"):
		print("[core perf raw] ", s)
	if on_headset:
		_record_headset(s)
	else:
		_predict(s)


# Per frame on a headset: the slowest frame, frames over budget, and how fast the head turned.
func _frame_timing(delta: float) -> void:
	var ms := delta * 1000.0
	_acc.max_frame = maxf(_acc.max_frame, ms)
	var hz := _refresh()
	var late := ms > LATE_FACTOR * 1000.0 / (hz if hz > 0.0 else 72.0)
	if late:
		_acc.late += 1
	var q := XRServer.get_hmd_transform().basis.get_rotation_quaternion()
	var turn := rad_to_deg(_last_head.angle_to(q)) / maxf(delta, 0.001)
	_last_head = q
	if turn > 720.0:   # first frame, or tracking jumped
		return
	_acc.turn_max = maxf(_acc.turn_max, turn)
	if turn > TURN_DEG_S:
		_acc.turn_frames += 1
		if late:
			_acc.turn_late += 1


func _xr_camera() -> XRCamera3D:
	if Core.desktop and Core.desktop.xr_camera:
		return Core.desktop.xr_camera
	var c := get_viewport().get_camera_3d()
	return c as XRCamera3D


# ---------------------------------------------------------------- headset side

func _record_headset(s: Dictionary) -> void:
	var size := _xr.get_render_target_size()
	var vp := get_viewport()
	s.merge({
		"kind": "perf", "t": Time.get_unix_time_from_system(),
		"device": OS.get_model_name(), "headset": Core._device if Core._device != "" else OS.get_unique_id().left(12),
		"game": ProjectSettings.get_setting("application/config/name", ""), "godot": Engine.get_version_info().string,
		"refresh": _refresh(), "eye_w": int(size.x), "eye_h": int(size.y), "scale": vp.scaling_3d_scale,
		"msaa": [0, 2, 4, 8][clampi(vp.msaa_3d, 0, 3)], "foveation": _foveation(), "views": _xr.get_view_count(),
		"bench_ms": bench_ms,
	})
	var busy := _gpu_busy()
	if busy >= 0.0:
		s.gpu_busy = busy
		s.gpu_busy_ms = busy * s.frame_ms
	var mhz := _read_int("/sys/class/kgsl/kgsl-3d0/gpuclk") / 1000000.0
	if mhz > 0:
		s.gpu_mhz = mhz
	var max_mhz := _read_int("/sys/class/kgsl/kgsl-3d0/max_gpuclk") / 1000000.0
	if max_mhz > 0:
		s.gpu_max_mhz = max_mhz
	if _xr is OpenXRInterface:
		s.xr_scale = (_xr as OpenXRInterface).render_target_size_multiplier
	_log_every_10s(s)
	if _file == null:
		DirAccess.make_dir_recursive_absolute("user://core_perf")
		var path := "user://core_perf/%s.jsonl" % Time.get_date_string_from_system()
		_file = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		if _file:
			_file.seek_end()
	if _file:
		_file.store_line(JSON.stringify(s))
		_file.flush()
	Core._send_perf(s)
	sample_recorded.emit(s)


var _logged := 0


# Every tenth sample, one line in the headset's log (logcat), so a recording over adb shows the frame
# rate, where the time goes and what was drawn without copying the samples file off the headset.
func _log_every_10s(s: Dictionary) -> void:
	_logged += 1
	if _logged % 10 != 1:
		return
	var gpu := "%.1f ms" % float(s.gpu_ms) if float(s.gpu_ms) > 0.05 else "busy %.0f%% at %d of %d MHz" % [
		float(s.get("gpu_busy", -0.01)) * 100.0, int(s.get("gpu_mhz", 0)), int(s.get("gpu_max_mhz", 0))]
	print("[core perf] %.0f fps, %d%% late, frame %.1f ms | GPU %s | CPU %.1f ms (scripts %.1f, physics %.1f, drawing %.1f) | %d draws, %dk tris | eye %dx%d x%.2f, %dx MSAA, %.0f Hz" % [
		float(s.fps), roundi(float(s.get("late_pct", 0.0))), float(s.frame_ms), gpu,
		float(s.process_ms) + float(s.physics_ms) + float(s.render_cpu_ms), float(s.process_ms), float(s.physics_ms), float(s.render_cpu_ms),
		roundi(float(s.draws)), roundi(float(s.prims) / 1000.0), int(s.eye_w), int(s.eye_h), float(s.get("xr_scale", 1.0)), int(s.msaa), float(s.refresh)])


func _refresh() -> float:
	if _xr is OpenXRInterface:
		return (_xr as OpenXRInterface).display_refresh_rate
	return 0.0


func _foveation() -> int:
	if _xr is OpenXRInterface:
		return (_xr as OpenXRInterface).foveation_level
	return 0


# Adreno's busy counter: "busy total" for the last window. Not readable on every firmware.
func _gpu_busy() -> float:
	var f := FileAccess.open("/sys/class/kgsl/kgsl-3d0/gpubusy", FileAccess.READ)
	if f == null:
		return -1.0
	var parts := f.get_as_text().strip_edges().split(" ", false)
	if parts.size() < 2 or float(parts[1]) <= 0.0:
		return -1.0
	return clampf(float(parts[0]) / float(parts[1]), 0.0, 1.0)


static func _read_int(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return int(f.get_as_text().strip_edges()) if f else 0


# ---------------------------------------------------------------- laptop side

func _predict(s: Dictionary) -> void:
	var p := model.predict(s.probe_draws, s.probe_prims, s.probe_objects, s.process_ms + s.physics_ms,
		bench_ms, headset_settings)
	p.laptop_fps = s.fps
	p.laptop_ms = s.frame_ms
	p.laptop_gpu_ms = s.gpu_ms
	p.laptop_draws = s.draws
	last_prediction = p
	predicted.emit(p)
	if _panel:
		_panel.text = _panel_text(p)
	if "--core-perf-log" in OS.get_cmdline_user_args() + OS.get_cmdline_args() or DisplayServer.get_name() == "headless":
		print("[core perf] laptop %.0f fps | Pico 4 Ultra predicted %.0f fps (%.0f-%.0f), %.1f ms of %.1f, %s-bound, draws %d, prims %dk, peers %d, %s" % [
			p.laptop_fps, p.fps, p.fps_lo, p.fps_hi, p.frame_ms, p.budget_ms, p.bound, p.draws, p.prims / 1000.0,
			Core.peers_count(), "calibrated" if p.calibrated else "UNCALIBRATED"])


func _panel_text(p: Dictionary) -> String:
	var cal := "calibrated from %d samples on %d headset%s" % [p.samples, p.headsets, "" if p.headsets == 1 else "s"] if p.calibrated \
		else "UNCALIBRATED: rough priors, could be off by 30% or more"
	var peers := ""
	if Core.graphics:
		peers += "\n" + Core.graphics.summary().replace("  |  ", "\n  ") + "\n  " + Core.graphics.reason
	if Core.peers_count() > 0:
		peers = "\nOther players drawn: %d" % Core.peers_count()
	for kind in Core.CONTROL_KINDS:
		if Core.controls.get(kind, "") != "":
			peers += "\nFacilitator's %s: %s" % [kind, Core.controls[kind]]
	return "LAPTOP  %3.0f fps   %5.1f ms\nPICO 4 ULTRA (predicted)\n  %3.0f fps   likely %0.0f-%0.0f   (target %0.0f)\n  frame %4.1f ms of %4.1f   %s-bound\n  GPU %4.1f ms   CPU %4.1f ms (scripts %.1f, drawing %.1f)\n  headset view: %d draws, %dk prims, %d objects\n  late frames: %d%%%s\n%s\nF1 hide" % [
		p.laptop_fps, p.laptop_ms, p.fps, p.fps_lo, p.fps_hi, p.refresh, p.frame_ms, p.budget_ms, p.bound,
		p.gpu_ms, p.cpu_ms, p.script_ms, p.render_cpu_ms, p.draws, p.prims / 1000.0, p.objects,
		roundi(p.p_miss * 100.0), peers, cal]


func _make_panel() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_panel_bg = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.72)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_panel_bg.add_theme_stylebox_override("panel", sb)
	_panel_bg.position = Vector2(12, 12)
	_layer.add_child(_panel_bg)
	_panel = Label.new()
	_panel.add_theme_font_size_override("font_size", 14)
	_panel.text = "Measuring..."
	_panel_bg.add_child(_panel)
	_panel_bg.visible = show_panel


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F1 and _panel_bg:
		show_panel = not show_panel
		_panel_bg.visible = show_panel


func _fetch_model() -> void:
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h, body: PackedByteArray):
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var m := PicoModel.new()
			# A console with no samples yet has nothing to teach a model that's been fitted.
			if m.from_json(body.get_string_from_utf8()) and (m.calibrated or not model.calibrated):
				m.source = "console"
				model = m
		http.queue_free())
	http.request("http://%s/api/core/perf/model" % Core._host, Core._token_headers())
