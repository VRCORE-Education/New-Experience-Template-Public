class_name PicoModel
extends RefCounted
## Predicts a Pico 4 Ultra's frame time from what the headset would have to draw.
##
## Two linear models with uncertainty (Bayesian linear regression, fitted by the console or
## cmd/picofit from real headset samples; see docs/desktop-test-mode.md):
##   GPU ms   = g . [1, draws, kprims, mpix]   mpix = shaded megapixels per frame, both eyes
##   render CPU ms = c . [1, draws, objects/100]
## plus the game's own CPU time (scripts, physics, animation), measured on the laptop and
## multiplied by how much slower the headset's CPU is (from the same benchmark run on both).
## A frame takes max(CPU, GPU): the two run in parallel on different frames.
##
## Without headset samples it uses priors: rough guesses from one Democracy in Athens
## reading (72 fps, GPU 64-69% busy, ~138k triangles, 4x MSAA). Those predictions are labelled
## "uncalibrated" and carry wide error bars.

const GPU_FEATURES := ["one", "draws", "kprims", "mpix"]
const CPU_FEATURES := ["one", "draws", "hobjects"]

var gpu_mean := PackedFloat64Array()
var gpu_cov: Array = []          # rows of PackedFloat64Array
var gpu_sigma := 1.0
var cpu_mean := PackedFloat64Array()
var cpu_cov: Array = []
var cpu_sigma := 0.6
var cpu_ratio := 2.5             # headset bench ms / laptop bench ms
var cpu_ratio_sd := 0.8
var headset_bench_ms := 0.0      # median from samples (0 = unknown, use cpu_ratio prior)
var draw_factor := 1.0           # headset draws / probe draws (multiview, culling differences)
var prim_factor := 1.0
var samples := 0
var headsets := 0
var calibrated := false
var source := "built-in priors"
# Typical headset settings seen in the samples (used when the game doesn't say).
var eye_w := 1920
var eye_h := 1920
var refresh := 90.0
var msaa := 4
var foveation := 1
var scale := 1.0


static func load_best(extra_paths: Array = []) -> PicoModel:
	var m := PicoModel.new()
	for p in extra_paths + ["user://core_pico_model.json", "res://core_pico_model.json", "res://addons/core_sdk/perf/pico_model.default.json"]:
		if p != "" and FileAccess.file_exists(p):
			if m.from_json(FileAccess.get_file_as_string(p)):
				m.source = p
				return m
	return m


func from_json(text: String) -> bool:
	var d = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY or not d.has("gpu") or not d.has("cpu"):
		return false
	gpu_mean = PackedFloat64Array(d.gpu.mean)
	gpu_cov = _rows(d.gpu.cov)
	gpu_sigma = float(d.gpu.sigma)
	cpu_mean = PackedFloat64Array(d.cpu.mean)
	cpu_cov = _rows(d.cpu.cov)
	cpu_sigma = float(d.cpu.sigma)
	cpu_ratio = float(d.get("cpu_ratio", cpu_ratio))
	cpu_ratio_sd = float(d.get("cpu_ratio_sd", cpu_ratio_sd))
	headset_bench_ms = float(d.get("headset_bench_ms", 0.0))
	draw_factor = float(d.get("draw_factor", 1.0))
	prim_factor = float(d.get("prim_factor", 1.0))
	samples = int(d.get("samples", 0))
	headsets = int(d.get("headsets", 0))
	calibrated = samples > 0
	var s: Dictionary = d.get("settings", {})
	eye_w = int(s.get("eye_w", eye_w))
	eye_h = int(s.get("eye_h", eye_h))
	refresh = float(s.get("refresh", refresh))
	msaa = int(s.get("msaa", msaa))
	foveation = int(s.get("foveation", foveation))
	scale = float(s.get("scale", scale))
	return gpu_mean.size() == GPU_FEATURES.size() and cpu_mean.size() == CPU_FEATURES.size()


static func _rows(a: Array) -> Array:
	var out := []
	for r in a:
		out.append(PackedFloat64Array(r))
	return out


## Shaded megapixels per frame, both eyes. MSAA and foveation factors are assumptions
## (documented), the same on the headset and the laptop, so the fit absorbs their error.
static func mpix(w: int, h: int, sc: float, msaa_samples: int, fov_level: int) -> float:
	var msaa_cost: float = {0: 1.0, 1: 1.0, 2: 1.15, 4: 1.3, 8: 1.6}.get(msaa_samples, 1.3)
	var fov_cost: float = [1.0, 0.88, 0.78, 0.68][clampi(fov_level, 0, 3)]
	return 2.0 * w * h * sc * sc / 1.0e6 * msaa_cost * fov_cost


func gpu_x(draws: float, prims: float, mp: float) -> PackedFloat64Array:
	return PackedFloat64Array([1.0, draws, prims / 1000.0, mp])


func cpu_x(draws: float, objects: float) -> PackedFloat64Array:
	return PackedFloat64Array([1.0, draws, objects / 100.0])


static func _dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	var s := 0.0
	for i in a.size():
		s += a[i] * b[i]
	return s


static func _quad(x: PackedFloat64Array, cov: Array) -> float:
	var s := 0.0
	for i in x.size():
		for j in x.size():
			s += x[i] * cov[i][j] * x[j]
	return s


## Predicts the headset frame from the headset-view counts (taken on the laptop) and the
## laptop's own script/physics time. laptop_bench_ms is this machine's benchmark result.
## Returns {fps, fps_lo, fps_hi, frame_ms, gpu_ms, cpu_ms, script_ms, render_cpu_ms,
## bound, refresh, calibrated, samples}.
func predict(probe_draws: float, probe_prims: float, probe_objects: float, laptop_script_ms: float,
		laptop_bench_ms: float, settings := {}) -> Dictionary:
	var draws := probe_draws * draw_factor
	var prims := probe_prims * prim_factor
	var hz: float = settings.get("refresh", refresh)
	var mp := mpix(settings.get("eye_w", eye_w), settings.get("eye_h", eye_h), settings.get("scale", scale),
		settings.get("msaa", msaa), settings.get("foveation", foveation))
	var gx := gpu_x(draws, prims, mp)
	var cx := cpu_x(draws, probe_objects)
	var g_mu := maxf(0.5, _dot(gx, gpu_mean))
	var g_sd := sqrt(maxf(0.0, _quad(gx, gpu_cov)) + gpu_sigma * gpu_sigma)
	var r_mu := cpu_ratio
	var r_sd := cpu_ratio_sd
	if headset_bench_ms > 0.0 and laptop_bench_ms > 0.0:
		r_mu = headset_bench_ms / laptop_bench_ms
		r_sd = r_mu * 0.15   # bench-to-bench noise and GDScript-vs-engine-code differences
	var rc_mu := maxf(0.2, _dot(cx, cpu_mean))
	var rc_sd := sqrt(maxf(0.0, _quad(cx, cpu_cov)) + cpu_sigma * cpu_sigma)
	var s_mu := laptop_script_ms * r_mu
	var s_sd := laptop_script_ms * r_sd
	var c_mu := rc_mu + s_mu
	var c_sd := sqrt(rc_sd * rc_sd + s_sd * s_sd)
	# Frame = max(CPU, GPU): sample it, since the max of two uncertain numbers isn't simple.
	var budget := 1000.0 / hz
	var fpss := PackedFloat64Array()
	var frames := PackedFloat64Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		var f := maxf(maxf(0.5, rng.randfn(g_mu, g_sd)), maxf(0.5, rng.randfn(c_mu, c_sd)))
		frames.append(f)
		fpss.append(minf(hz, 1000.0 / f))
	fpss.sort()
	frames.sort()
	return {
		"fps": fpss[200], "fps_lo": fpss[40], "fps_hi": fpss[360],
		"frame_ms": frames[200], "frame_lo": frames[40], "frame_hi": frames[360],
		"gpu_ms": g_mu, "gpu_sd": g_sd, "cpu_ms": c_mu, "cpu_sd": c_sd,
		"script_ms": s_mu, "render_cpu_ms": rc_mu, "cpu_ratio": r_mu,
		"bound": "GPU" if g_mu >= c_mu else "CPU", "budget_ms": budget, "refresh": hz,
		"draws": draws, "prims": prims, "objects": probe_objects, "mpix": mp,
		"calibrated": calibrated, "samples": samples, "headsets": headsets,
		"p_miss": _frac_over(frames, budget),
	}


static func _frac_over(sorted: PackedFloat64Array, v: float) -> float:
	var n := 0
	for f in sorted:
		if f > v:
			n += 1
	return float(n) / sorted.size()
