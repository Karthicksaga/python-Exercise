class_name PerfProbe
extends Node
## On-device render A/B (G-1260): measures what each part of the picture costs on the phone itself,
## with no touch input. It runs only when asked: the file `user://perf_probe.txt` exists at start
## (pushed with `adb shell run-as <package>`; removed when the probe starts, so a crash never loops)
## or the launch argument `--perf-probe=<variants>` (after `--`).
##
## The file's lines: `variants=base,shadows,scale0.5,layer:Walls,...`, `rounds=3`, `hour=10.5`,
## `settle=1.5`, `measure=3.5`, `shots=base,scale0.5` (pictures saved to `user://probe_<name>.png`
## after the first round's measurement, outside the measured window).
##
## It starts play from the title, waits until the streets round the player are built and quiet,
## freezes the clock, turns vsync and the frame cap off (frame times on a 90 Hz phone are otherwise
## whole vsync intervals: 33.3, 44.4 ms), then cycles every variant in turn, `rounds` times, so drift
## (heat, traffic moving) falls on all of them alike. Each phase: apply, settle, measure the real frame
## time, the renderer's GPU time (Vulkan; garbage on OpenGL, then ignored), and the draw calls and
## primitives of the scene and the shadow pass. Prints `[probe]` lines and a table of the median
## change against `base`, then puts everything back and the preset's frame cap.
##
## Variants: base · scale<x> (3D resolution) · shadows (sun shadow off) · static_shadows (chunk walls,
## roofs, decks, buildings cast no shadow) · fog · sky (flat colour) · adjust (no colour grade and
## contrast) · post (no grade, linear tone map, no glow, no fog) · glow (on) · hud (2D layers hidden) ·
## no3d (only the 2D) · sun (sun light hidden) · lod<x> (mesh LOD threshold) · pixel (per-pixel city lighting instead of Low's per-vertex) · far<m> (camera
## far plane) · switch:<id> (a `FeatureSwitches` id off, not saved) · layer:<Name> (chunk nodes whose
## name starts with Name hidden: Walls, Roofs, Ground, Water, Decks, Kit, Objects, Trees, Palms,
## PackBuildings, Signs, NameBoards, Far) · cpu:<Node> (a system under Main stops processing: its
## main-thread cost by subtraction; `paused=1` measures the picture alone) · steps<n> (physics catch-up cap) · people (every skinned figure hidden) · msaa2 · fxaa.

const FILE := "user://perf_probe.txt"
const ARG := "--perf-probe="

var main: Main
var variants: PackedStringArray = ["base"]
var shots: PackedStringArray = []
var rounds: int = 3
var hour: float = -1.0
var settle: float = 1.5
var measure: float = 3.5
## True: every phase runs with the game paused (scripts and physics stop; only the picture costs).
var paused: bool = false

var _state: StringName = &"wait_play"
var _clock: float = 0.0
var _quiet: float = 0.0
var _round: int = 0
var _index: int = 0
var _last_usec: int = 0
var _frames := PackedFloat32Array()
var _gpu_sum: float = 0.0
var _gpu_n: int = 0
var _cpu_sum: float = 0.0
## variant → per-round [frame ms median, mean, gpu ms, draws, prims, shadow draws, shadow prims].
var results: Dictionary[String, Array] = {}
var _undo: Callable = Callable()
var _rate: float = 0.0
var _hidden: Array[Node] = []
var _shadow_undo: Array[GeometryInstance3D] = []
var _beat: float = 0.0
var _physics_at: int = 0
var _shot_name: String = ""
var _shot_frames: int = 0
var _shot_hidden: Array[CanvasLayer] = []


func _exit_tree() -> void:
	if _state != &"done":
		print("[probe] left the tree while %s" % _state)


## Attaches a probe when one was asked for; otherwise nothing.
static func attach_if_asked(m: Main) -> void:
	var spec := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with(ARG):
			spec = "variants=" + a.trim_prefix(ARG)
	if spec == "" and FileAccess.file_exists(FILE):
		spec = FileAccess.get_file_as_string(FILE)
		DirAccess.remove_absolute(FILE)
	if spec == "":
		return
	var p := PerfProbe.new()
	p.name = "PerfProbe"
	p.main = m
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.parse(spec)
	m.add_child.call_deferred(p)


func parse(spec: String) -> void:
	for raw in spec.split("\n", false):
		var line := raw.strip_edges()
		var eq := line.find("=")
		if eq < 0:
			continue
		var key := line.substr(0, eq).strip_edges()
		var value := line.substr(eq + 1).strip_edges()
		match key:
			"variants":
				variants = value.split(",", false)
				if not variants.has("base"):
					variants.insert(0, "base")
			"shots":
				shots = value.split(",", false)
			"rounds":
				rounds = maxi(1, int(value))
			"hour":
				hour = float(value)
			"settle":
				settle = maxf(0.2, float(value))
			"measure":
				measure = maxf(0.5, float(value))
			"paused":
				paused = value == "1" or value == "true"


func _ready() -> void:
	print("[probe] armed: %d variants x %d rounds: %s" % [variants.size(), rounds, ",".join(variants)])
	main.state_changed.connect(_on_state)
	_on_state(main.state)


func _on_state(s: StringName) -> void:
	if s == &"title" and _state == &"wait_play":
		main.play.call_deferred()
	elif s == &"paused" and _state != &"done" and not paused:
		main.resume.call_deferred()
	elif s == &"play" and paused and _state != &"done" and _state != &"wait_play" and _state != &"wait_quiet":
		main.pause.call_deferred()


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0 if _last_usec > 0 else 0.0
	_last_usec = now
	_beat += dt
	if _beat >= 10.0 and (_state == &"wait_play" or _state == &"wait_quiet"):
		_beat = 0.0
		var q := main.world.streamer.queue_counts() if main.world != null and main.world.streamer != null else Vector3i(-1, -1, -1)
		print("[probe] waiting: %s, game %s, clock %.0f s, quiet %.0f s, queue %s" % [_state, main.state, _clock, _quiet, q])
	match _state:
		&"wait_play":
			if main.state == &"play":
				_state = &"wait_quiet"
				_clock = 0.0
		&"wait_quiet":
			_clock += dt
			var q := main.world.streamer.queue_counts() if main.world != null and main.world.streamer != null else Vector3i.ZERO
			_quiet = _quiet + dt if q == Vector3i.ZERO else 0.0
			if (_quiet > 6.0 and _clock > 20.0) or _clock > 120.0:
				_begin()
		&"settle":
			_clock += dt
			if _clock >= settle:
				_state = &"measure"
				_clock = 0.0
				_frames.clear()
				_physics_at = Engine.get_physics_frames()
				_gpu_sum = 0.0
				_gpu_n = 0
				_cpu_sum = 0.0
		&"shot":
			_shot_frames += 1
			if _shot_frames >= 3:
				_shot(_shot_name)
				for layer in _shot_hidden:
					if is_instance_valid(layer):
						layer.visible = true
				_shot_hidden.clear()
				_advance()
		&"measure":
			_clock += dt
			if ms > 0.0:
				_frames.append(ms)
				var rid := get_viewport().get_viewport_rid()
				var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if g > 0.0 and g < 1000.0:
					_gpu_sum += g
					_gpu_n += 1
				_cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if _clock >= measure:
				_finish_phase()


func _begin() -> void:
	_rate = GameLoop.clock.hours_per_second
	GameLoop.clock.hours_per_second = 0.0
	if hour >= 0.0:
		GameLoop.clock.hour = hour
	_expand_cpu()
	print("[probe] " + dump())
	if paused:
		# The paused backdrop's economy (G-1265) would change what is measured: the play picture.
		PerfWiring.pause_economy = false
		main.pause()
	_round = 0
	_index = 0
	_start_phase()


## `cpu:*` becomes one `cpu:<name>` phase per system node: the direct children of Main and of the
## city world that process (the probe's own nodes and the 2D layers aside).
func _expand_cpu() -> void:
	# `cpu:<Node>/*`: one phase per child of that node (a finer split of one system).
	for v in variants.duplicate():
		if v.begins_with("cpu:") and v.ends_with("/*"):
			var parent := main.find_child(v.trim_prefix("cpu:").trim_suffix("/*"), true, false)
			var at_child := variants.find(v)
			variants.remove_at(at_child)
			if parent == null:
				continue
			for c in parent.get_children():
				if c.process_mode != Node.PROCESS_MODE_DISABLED:
					variants.insert(at_child, "cpu:%s/%s" % [parent.name, c.name])
					at_child += 1
	var at := variants.find("cpu:*")
	if at < 0:
		return
	variants.remove_at(at)
	var names := PackedStringArray()
	var holders: Array[Node] = [main]
	if main.world != null:
		holders.append(main.world)
	for h in holders:
		for c in h.get_children():
			if c == self or c is CanvasLayer or c == main.perf or c.name.begins_with("PerfProbe") or names.has(String(c.name)):
				continue
			if c.process_mode == Node.PROCESS_MODE_DISABLED:
				continue
			names.append(String(c.name))
	for n in names:
		variants.insert(at, "cpu:" + n)
		at += 1
	print("[probe] systems: %s" % ", ".join(names))


func _uncap() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _start_phase() -> void:
	_uncap()
	_undo = apply_variant(variants[_index])
	_state = &"settle"
	_clock = 0.0


func _finish_phase() -> void:
	var name := variants[_index]
	var vp := get_viewport().get_viewport_rid()
	var sorted := _frames.duplicate()
	sorted.sort()
	var median := sorted[sorted.size() / 2] if not sorted.is_empty() else 0.0
	var mean := 0.0
	for f in _frames:
		mean += f / maxf(1.0, float(_frames.size()))
	var gpu := _gpu_sum / _gpu_n if _gpu_n > 0 else -1.0
	var row: Array = [median, mean, gpu,
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		_cpu_sum / maxf(1.0, float(_frames.size())),
		# Game seconds per real second (G-1264): under 1, the frame needs more physics steps than allowed.
		(Engine.get_physics_frames() - _physics_at) / float(Engine.physics_ticks_per_second) / maxf(0.001, _sum(_frames) / 1000.0),
		# The main thread's script time a frame (process and every physics step; `PerfWiring`'s average).
		main.perf.scripts_ms if main.perf != null else 0.0]
	if not results.has(name):
		results[name] = []
	results[name].append(row)
	print("[probe] r%d %-18s median %.1f ms mean %.1f gpu %s rcpu %.1f speed x%.2f scripts %.1f | draws %d prims %dk | shadow draws %d prims %dk" % [
		_round, name, median, mean, ("%.1f" % gpu) if gpu > 0.0 else "n/a", float(row[7]), float(row[8]), float(row[9]), int(row[3]), int(row[4]) / 1000, int(row[5]), int(row[6]) / 1000])
	if _round == 0 and shots.has(name):
		# The picture is taken a few frames later with the 2D layers hidden (the variant still on);
		# those frames are outside every measured window.
		for n in main.find_children("*", "CanvasLayer", true, false):
			var layer := n as CanvasLayer
			if layer.visible:
				layer.visible = false
				_shot_hidden.append(layer)
		_shot_name = name
		_shot_frames = 0
		_state = &"shot"
		return
	_advance()


func _advance() -> void:
	if _undo.is_valid():
		_undo.call()
	_undo = Callable()
	_index += 1
	if _index >= variants.size():
		_index = 0
		_round += 1
	if _round >= rounds:
		_end()
	else:
		_start_phase()


static func _sum(a: PackedFloat32Array) -> float:
	var t := 0.0
	for f in a:
		t += f
	return t


func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var path := "user://probe_%s.png" % name.replace(":", "_").replace(".", "_")
		img.save_png(path)
		print("[probe] picture %s" % ProjectSettings.globalize_path(path))


func _end() -> void:
	_state = &"done"
	GameLoop.clock.hours_per_second = _rate
	PerfWiring.pause_economy = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	if main.perf != null:
		main.perf.apply()
	for l in table().split("\n"):
		print("[probe] " + l)
	print("[probe] done")


## Median over the rounds of each column; the change against base.
func table() -> String:
	var lines := PackedStringArray()
	lines.append("variant | frame ms (median of rounds) | change vs base | gpu ms | draws | prims k | shadow draws | shadow prims k | game speed | scripts ms | change")
	var base := _medians("base")
	for name: String in variants:
		var m := _medians(name)
		lines.append("%s | %.1f | %+.1f | %s | %d | %d | %d | %d | x%.2f | %.1f | %+.1f" % [name, m[0], m[0] - base[0], ("%.1f" % m[2]) if m[2] > 0.0 else "n/a", int(m[3]), int(m[4]) / 1000, int(m[5]), int(m[6]) / 1000, m[8], m[9], m[9] - base[9]])
	return "\n".join(lines)


func _medians(name: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rows: Array = results.get(name, [])
	for c in 10:
		var col := PackedFloat32Array()
		for r: Array in rows:
			col.append(float(r[c]))
		col.sort()
		out.append(col[col.size() / 2] if not col.is_empty() else 0.0)
	return out


func _env() -> CityEnvironment:
	if main.play_wiring != null and main.play_wiring.environment != null:
		return main.play_wiring.environment.environment
	return null


## Applies one variant; returns how to undo it.
func apply_variant(v: String) -> Callable:
	var vp := get_viewport()
	var env := _env()
	if v == "base":
		return Callable()
	if v.begins_with("scale"):
		var was := vp.scaling_3d_scale
		vp.scaling_3d_scale = clampf(float(v.trim_prefix("scale")), 0.25, 1.0)
		return func() -> void: vp.scaling_3d_scale = was
	if v.begins_with("far") and main.rig != null and main.rig.camera != null:
		var cam := main.rig.camera.camera
		var was_far := cam.far
		cam.far = float(v.trim_prefix("far"))
		return func() -> void: cam.far = was_far
	if v.begins_with("switch:") and main.perf != null:
		var id := v.trim_prefix("switch:")
		main.perf.settings.switches[id] = false
		main.perf.switches.apply(id)
		return func() -> void:
			main.perf.settings.switches.erase(id)
			main.perf.switches.apply(id)
	if v.begins_with("fogfar") and env != null:
		var was_fog := env.fog_far
		env.fog_far = float(v.trim_prefix("fogfar"))
		env.call(&"_apply", true)
		return func() -> void:
			env.fog_far = was_fog
			env.call(&"_apply", true)
	if v.begins_with("tone") and env != null:
		var e5 := env.environment
		var was_tone := e5.tonemap_mode
		e5.tonemap_mode = int(v.trim_prefix("tone")) as Environment.ToneMapper
		return func() -> void: e5.tonemap_mode = was_tone
	if v == "groundfull" and main.world != null and main.world.materials != null:
		var mats2 := main.world.materials
		mats2.set_ground_lite(false)
		return func() -> void: mats2.set_ground_lite(bool(main.perf.settings.current().get("ground_lite", false)) if main.perf != null else false)
	if v == "hazeexp" and env != null:
		var was_haze := env.depth_haze
		env.depth_haze = Vector2.ZERO
		env.call(&"_apply", true)
		return func() -> void:
			env.depth_haze = was_haze
			env.call(&"_apply", true)
	if v.begins_with("hudevery"):
		var was_hud := MissionsLayer.hud_every
		MissionsLayer.hud_every = maxi(1, int(v.trim_prefix("hudevery")))
		return func() -> void: MissionsLayer.hud_every = was_hud
	if v.begins_with("tick"):
		# The physics tick rate (measuring only: vehicle grip is tuned per 60 Hz step, G-1264).
		var was_tick := Engine.physics_ticks_per_second
		Engine.physics_ticks_per_second = clampi(int(v.trim_prefix("tick")), 10, 120)
		return func() -> void: Engine.physics_ticks_per_second = was_tick
	if v.begins_with("steps"):
		var was_steps := Engine.max_physics_steps_per_frame
		Engine.max_physics_steps_per_frame = int(v.trim_prefix("steps"))
		return func() -> void: Engine.max_physics_steps_per_frame = was_steps
	if v.begins_with("lod"):
		var was_lod := vp.mesh_lod_threshold
		vp.mesh_lod_threshold = float(v.trim_prefix("lod"))
		return func() -> void: vp.mesh_lod_threshold = was_lod
	if v == "sun" and env != null:
		env.sun.visible = false
		return func() -> void: env.sun.visible = true
	if v.begins_with("cpu:"):
		# A system's processing off for the phase (its cost on the main thread, by subtraction).
		var path := v.trim_prefix("cpu:")
		var n: Node = null
		if path.contains("/"):
			var parent := main.find_child(path.get_slice("/", 0), true, false)
			n = parent.get_node_or_null(NodePath(path.get_slice("/", 1))) if parent != null else null
		else:
			n = main.find_child(path, true, false)
		if n != null:
			var was_mode := n.process_mode
			n.process_mode = Node.PROCESS_MODE_DISABLED
			return func() -> void: n.process_mode = was_mode
	if v.begins_with("layer:"):
		_hide_layers(v.trim_prefix("layer:"))
		return _show_hidden
	match v:
		"shadows":
			if env != null:
				env.sun.shadow_enabled = false
				return func() -> void: env.sun.shadow_enabled = true
		"static_shadows":
			_static_shadows_off()
			return func() -> void:
				for g in _shadow_undo:
					if is_instance_valid(g):
						g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				_shadow_undo.clear()
		"fog":
			if env != null:
				env.environment.fog_enabled = false
				return func() -> void: env.environment.fog_enabled = true
		"sky":
			if env != null:
				var e := env.environment
				e.background_mode = Environment.BG_COLOR
				e.background_color = env.look.horizon
				return func() -> void: e.background_mode = Environment.BG_SKY
		"adjust":
			if env != null:
				var e2 := env.environment
				e2.adjustment_enabled = false
				return func() -> void: e2.adjustment_enabled = true
		"post":
			if env != null:
				var e3 := env.environment
				var tone := e3.tonemap_mode
				var glow := e3.glow_enabled
				var fog := e3.fog_enabled
				e3.adjustment_enabled = false
				e3.tonemap_mode = Environment.TONE_MAPPER_LINEAR
				e3.glow_enabled = false
				e3.fog_enabled = false
				return func() -> void:
					e3.adjustment_enabled = true
					e3.tonemap_mode = tone
					e3.glow_enabled = glow
					e3.fog_enabled = fog
		"glow":
			if env != null:
				var e4 := env.environment
				e4.glow_enabled = true
				return func() -> void: e4.glow_enabled = false
		"hud":
			for n in main.find_children("*", "CanvasLayer", true, false):
				var layer := n as CanvasLayer
				if layer.visible:
					layer.visible = false
					_hidden.append(layer)
			return _show_hidden
		"no3d":
			vp.disable_3d = true
			return func() -> void: vp.disable_3d = false
		"pixel":
			if main.world != null and main.world.materials != null:
				var mats := main.world.materials
				var was_flat := mats.flat
				mats.set_flat(not was_flat)
				return func() -> void: mats.set_flat(was_flat)
		"people":
			for n in get_tree().root.find_children("*", "Skeleton3D", true, false):
				var sk := n.get_parent() as Node3D
				if sk != null and sk.visible:
					sk.visible = false
					_hidden.append(sk)
			return _show_hidden
		"msaa2":
			var was_msaa := vp.msaa_3d
			vp.msaa_3d = Viewport.MSAA_2X
			return func() -> void: vp.msaa_3d = was_msaa
		"fxaa":
			var was_aa := vp.screen_space_aa
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			return func() -> void: vp.screen_space_aa = was_aa
	print("[probe] unknown variant %s (measured as base)" % v)
	return Callable()


func _chunk_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if main.world == null or main.world.streamer == null:
		return out
	for cell in main.world.streamer.shown_cells():
		var b := main.world.streamer.build_of(cell)
		if b != null and b.view != null:
			out.append(b.view)
	return out


func _hide_layers(prefix: String) -> void:
	for view in _chunk_views():
		for n in view.find_children(prefix + "*", "Node3D", true, false):
			var n3 := n as Node3D
			if n3.visible:
				n3.visible = false
				_hidden.append(n3)


func _show_hidden() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			if n is CanvasLayer:
				(n as CanvasLayer).visible = true
			elif n is Node3D:
				(n as Node3D).visible = true
	_hidden.clear()


func _static_shadows_off() -> void:
	for view in _chunk_views():
		for n in view.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_shadow_undo.append(g)


## What the renderer is really doing now: the 3D size and scale, AA, the environment's features,
## the sun's shadow, lights, sub-viewports, shadow casters in the chunks, skinned figures.
func dump() -> String:
	var vp := get_viewport()
	var win := vp as Window
	var size := Vector2(win.size) if win != null else vp.get_visible_rect().size
	var lines := PackedStringArray()
	lines.append("dump: renderer %s %s · window %dx%d · 3D scale %.2f mode %d (0 bilinear, 1 FSR) → %dx%d · msaa_3d %d · screen_space_aa %d · taa %s · debanding %s · occlusion culling %s · aniso %d · mesh lod %.1f · hdr_2d %s" % [
		RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_driver_name(),
		int(size.x), int(size.y), vp.scaling_3d_scale, vp.scaling_3d_mode, int(size.x * vp.scaling_3d_scale), int(size.y * vp.scaling_3d_scale),
		vp.msaa_3d, vp.screen_space_aa, vp.use_taa, vp.use_debanding, vp.use_occlusion_culling, vp.anisotropic_filtering_level, vp.mesh_lod_threshold, vp.use_hdr_2d])
	lines.append("engine: max_fps %d · vsync mode %d · physics ticks %d · steps %d" % [Engine.max_fps, DisplayServer.window_get_vsync_mode(), Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame])
	var env := _env()
	if env != null:
		var e := env.environment
		lines.append("environment: bg %d · tonemap %d · adjust %s (grade texture %s) · glow %s · fog %s · ssao %s · ssr %s · sdfgi %s · volumetric fog %s · ambient source %d · reflections %d · sky radiance %d" % [
			e.background_mode, e.tonemap_mode, e.adjustment_enabled, e.adjustment_color_correction != null, e.glow_enabled, e.fog_enabled, e.ssao_enabled, e.ssr_enabled, e.sdfgi_enabled, e.volumetric_fog_enabled, e.ambient_light_source, e.reflected_light_source, e.sky.radiance_size if e.sky != null else -1])
		var s := env.sun
		lines.append("sun: shadow %s · mode %d · distance %.0f m · atlas %s · pancake %.0f · lens level %d · clouds %d" % [s.shadow_enabled, s.directional_shadow_mode, s.directional_shadow_max_distance, str(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", "?")), s.directional_shadow_pancake_size, env.lens.level, env.cloud_layers])
	var root := get_tree().root
	var lights := 0
	for n in root.find_children("*", "Light3D", true, false):
		if (n as Light3D).is_visible_in_tree():
			lights += 1
	var subs := PackedStringArray()
	for n in root.find_children("*", "SubViewport", true, false):
		var sv := n as SubViewport
		subs.append("%s %dx%d update %d disable_3d %s" % [sv.name, sv.size.x, sv.size.y, sv.render_target_update_mode, sv.disable_3d])
	var cams := 0
	for n in root.find_children("*", "Camera3D", true, false):
		if (n as Camera3D).current:
			cams += 1
	var skins := 0
	for n in root.find_children("*", "Skeleton3D", true, false):
		if (n as Node3D).is_visible_in_tree():
			skins += 1
	var casters := 0
	var caster_names: Dictionary[String, int] = {}
	for view in _chunk_views():
		for n in view.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if g.is_visible_in_tree() and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casters += 1
				caster_names[String(g.name)] = caster_names.get(String(g.name), 0) + 1
	var canvas := 0
	for n in root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			canvas += 1
	var cam := vp.get_camera_3d()
	var reach := env.sun.directional_shadow_max_distance if env != null and env.sun.shadow_enabled else 0.0
	lines.append(RenderBudget.line(RenderBudget.count(root, cam, reach)))
	lines.append("scene: lights visible %d · current cameras %d · skeletons visible %d · canvas layers visible %d · chunk shadow casters %d %s · sub-viewports [%s]" % [lights, cams, skins, canvas, casters, str(caster_names), "; ".join(subs)])
	return "\n[probe] ".join(lines)
