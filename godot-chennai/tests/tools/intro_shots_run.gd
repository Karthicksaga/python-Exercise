extends Node
## The work of `intro_shots.gd` (see there), run once the autoloads exist.

const MAIN := "res://src/app/main.tscn"

var _out := "user://intro_shots"
var _main: Main
var _frame_ms: Array[float] = []


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.trim_prefix("--%s=" % key)
	return fallback


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	_out = _arg("out", _out)
	DirAccess.make_dir_recursive_absolute(_out)
	var preset := _arg("preset", "")
	if preset != "":
		QualitySettings.shared().set_preset(["low", "medium", "high"].find(preset))
	if OS.get_cmdline_user_args().has("--short"):
		IntroSettings.use_shared(IntroSettings.new("user://intro_shots_settings.cfg"))
		IntroSettings.shared().set_full(false)
	IntroWiring.forced = 1
	_main = (load(MAIN) as PackedScene).instantiate() as Main
	get_tree().root.add_child(_main)
	var intro := _main.intro
	var started := Time.get_ticks_msec()
	await _until(func() -> bool: return intro.logo_time >= 3.2, 60 * 60)
	await _shot("dark_logo")
	await _until(func() -> bool: return intro.picture_time >= 0.6 or _main.state == &"failed", 60 * 900)
	print("[shots] picture up after %d s (state %s)" % [(Time.get_ticks_msec() - started) / 1000, _main.state])
	await _shot("picture_up")
	await _until(func() -> bool: return intro.picture_time >= 5.0, 60 * 60)
	await _shot("glide_stamp")
	await _until(func() -> bool: return intro.picture_time >= 10.0, 60 * 60)
	await _shot("glide_late")
	await _until(func() -> bool: return _main.state == &"title" or _main.state == &"failed", 60 * 900)
	print("[shots] title after %d s" % ((Time.get_ticks_msec() - started) / 1000))
	_frame_ms.clear()
	var t0 := Time.get_ticks_msec()
	await _until(func() -> bool: return Time.get_ticks_msec() - t0 > 2500, 60 * 30)
	await _shot("title_hold")
	_report("hold")
	_main.play()
	_frame_ms.clear()
	await _until(func() -> bool: return intro.director.phase_time >= intro.timeline.settle * 0.5 or intro.director.is_done(), 60 * 30)
	await _shot("settle_mid")
	await _until(func() -> bool: return _main.state == &"play", 60 * 30)
	_report("settle")
	await _shot("play_first")
	print("[shots] done")
	get_tree().quit(0)


func _process(dt: float) -> void:
	_frame_ms.append(dt * 1000.0)


func _report(label: String) -> void:
	if _frame_ms.is_empty():
		return
	var s: Array[float] = _frame_ms.duplicate()
	s.sort()
	var avg := 0.0
	for v: float in s:
		avg += v
	avg /= float(s.size())
	print("[shots] %s frames %d avg %.1f ms p95 %.1f ms worst %.1f ms; director avg %.0f us" % [label, s.size(), avg, s[int(s.size() * 0.95)], s[s.size() - 1],
		float(_main.intro.director.stats["total_usec"]) / maxf(1.0, float(_main.intro.director.stats["steps"]))])


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if bool(cond.call()):
			return
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out.path_join("%s.png" % shot_name)
	img.save_png(path)
	print("[shots] %s → %s (%s, %s)" % [shot_name, path, _main.intro.director.phase_name(), _main.state])
