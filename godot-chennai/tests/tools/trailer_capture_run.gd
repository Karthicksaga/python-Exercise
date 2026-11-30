extends Node
## The work of `trailer_capture.gd` (see there), run once the autoloads exist.

const MAIN := "res://src/app/main.tscn"

var _main: Node
var _cam: Camera3D
var _focus: Node3D
var _out := "user://trailer"
var _track_node: Node3D = null


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	_out = _arg("out", _out)
	var shots_path := _arg("shots", "")
	var only := _arg("only", "")
	var text := FileAccess.get_file_as_string(shots_path)
	var shots: Array = JSON.parse_string(text)
	if shots == null:
		push_error("trailer: cannot read shots from %s" % shots_path)
		get_tree().quit(1)
		return
	await get_tree().process_frame
	_main = (load(MAIN) as PackedScene).instantiate()
	_main.set("title_tour", true)
	_main.set("title_spot", StringName(_arg("spot", "central")))
	get_tree().root.add_child(_main)
	var started := Time.get_ticks_msec()
	for i in 60 * 900:
		if _main.get("state") == &"title":
			break
		await get_tree().process_frame
	print("trailer: title after %d s" % ((Time.get_ticks_msec() - started) / 1000))
	var tw: Node = _main.get("title_wiring")
	if tw != null:
		tw.set_process(false)
		tw.set_physics_process(false)
	var world: Node = _main.get("world")
	var life: Node = _main.get("life")
	_focus = Node3D.new()
	_focus.name = "TrailerFocus"
	world.add_child(_focus)
	_focus.add_to_group(WorldOrigin.GROUP)
	_cam = Camera3D.new()
	_cam.name = "TrailerCamera"
	_cam.near = 0.3
	_cam.far = 4000.0
	world.add_child(_cam)
	_cam.make_current()
	var clock: Object = get_tree().root.get_node("GameLoop").get("clock")
	var weather: Node = get_tree().root.get_node("Weather")
	for shot: Dictionary in shots:
		var name: String = shot["name"]
		if only != "" and not (name in only.split(",")):
			continue
		var f: Array = shot["focus"]
		var focus := Vector2(f[0], f[1])
		_focus.global_position = WorldOrigin.to_scene(focus)
		world.set("focus_node", _focus)
		if life != null:
			life.set("focus_node", _focus)
		# The frozen, hidden player goes along too: the places, the beach animals and the railway
		# centre on the player's body.
		var rig: Object = _main.get("rig")
		if rig != null:
			var body: Node3D = rig.get("body")
			body.process_mode = Node.PROCESS_MODE_DISABLED
			body.global_position = WorldOrigin.to_scene(focus, 0.5)
			body.visible = false
		# The places (stalls, terminuses, the zoo) draw only while `active`, which main ties to the
		# play state; the capture may run in another state, so they are switched on here too.
		var places: Object = _main.get("places")
		if places != null:
			places.set("active", true)
		var animals: Object = _main.get("animals")
		if animals != null:
			animals.set("active", true)
		clock.set("hours_per_second", 0.0)
		clock.set("hour", float(shot.get("hour", 17.5)))
		weather.call("set_raining", bool(shot.get("rain", false)), true, false)
		_hide_ui()
		_cam.fov = float(shot.get("fov", 50.0))
		# Clearer air than the phone (its haze also hides the streaming edge) and a per-shot exposure.
		for env in get_tree().root.find_children("*", "Node3D", true, false):
			if env is CityEnvironment:
				(env as CityEnvironment).fog_far = float(shot.get("fog_far", 900.0))
		var attrs := CameraAttributesPractical.new()
		attrs.exposure_multiplier = float(shot.get("exposure", 1.0))
		_cam.attributes = attrs
		var t0 := Time.get_ticks_msec()
		var ok: bool = await world.call("wait_ready_around", focus, -1.0, 60 * 240)
		print("trailer: %s ground %s after %d s" % [name, "ready" if ok else "NOT READY", (Time.get_ticks_msec() - t0) / 1000])
		_track_node = null
		# A train shot: move the railway clock on (trains are a function of it) until a train is
		# near the focus, so the shot does not wait minutes for the next EMU.
		var cam_d: Dictionary = shot["cam"]
		if String(cam_d.get("prefer", "")) == "train":
			var rail: Object = _main.get("railway")
			var tv: Object = rail.get("trains_view")
			# Trains are drawn (and get bodies) only near the camera: bring the camera over the focus.
			_cam.global_position = WorldOrigin.to_scene(focus, 40.0)
			_cam.look_at(WorldOrigin.to_scene(focus + Vector2(1, 1), 0.0))
			for i in 1200:
				if int(tv.get("_bodies_used")) > 0:
					break
				rail.set("clock", float(rail.get("clock")) + 6.0)
				await get_tree().process_frame
			rail.set("clock", float(rail.get("clock")) - float(shot.get("train_lead", 8.0)))
			print("trailer: %s train bodies %d" % [name, int(tv.get("_bodies_used"))])
		var warm := int(float(shot.get("warm", 4.0)) * 30.0)
		for i in warm:
			_place(shot, 0.0)
			_hide_ui()
			await get_tree().process_frame
		var frames := int(float(shot.get("secs", 5.0)) * 30.0)
		var dir := _out.path_join(name)
		DirAccess.make_dir_recursive_absolute(dir)
		var h0 := float(shot.get("hour", 17.5))
		var h1 := float(shot.get("hour_end", h0))
		var t1 := Time.get_ticks_msec()
		for i in frames:
			var u := float(i) / maxf(1.0, float(frames - 1))
			clock.set("hour", lerpf(h0, h1, u))
			# "rain_at": the rain starts (building up, not at once) this far through the shot.
			if shot.has("rain_at") and absf(u - float(shot["rain_at"])) < 0.5 / float(frames):
				weather.call("set_raining", true, false, false)
			_place(shot, u)
			await RenderingServer.frame_post_draw
			var img := get_tree().root.get_texture().get_image()
			img.save_jpg(dir.path_join("f%05d.jpg" % i), 0.93)
		print("trailer: %s %d frames in %d s" % [name, frames, (Time.get_ticks_msec() - t1) / 1000])
	print("trailer: done")
	get_tree().quit(0)


func _hide_ui() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false


func _v3(a: Array) -> Vector3:
	return WorldOrigin.to_scene(Vector2(a[0], a[2]), a[1])


func _place(shot: Dictionary, u: float) -> void:
	var cam: Dictionary = shot["cam"]
	match String(cam.get("type", "path")):
		"path":
			_place_path(cam["keys"], u)
		"orbit":
			_place_orbit(cam, u)
		"track":
			_place_track(cam, shot)
		"pan":
			# A fixed camera that turns to follow a passing vehicle or train.
			_cam.global_position = _v3(cam["pos"])
			if _track_node == null or not is_instance_valid(_track_node):
				_track_node = _pick_vehicle({"focus": [cam["pos"][0], cam["pos"][2]]}, String(cam.get("prefer", "")))
			if _track_node != null:
				var want := _track_node.global_position + Vector3.UP * 1.5
				var ahead := _cam.global_position + (-_cam.global_transform.basis.z) * 20.0
				_cam.look_at(ahead.lerp(want, 0.15) if u > 0.0 else want)
			else:
				_cam.look_at(_v3(cam.get("look", cam["pos"])))


func _ease(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)


func _place_path(keys: Array, u: float) -> void:
	var e := u if keys.size() > 2 else _ease(u)
	var n := keys.size()
	if n == 1:
		_cam.global_position = _v3(keys[0]["pos"])
		_cam.look_at(_v3(keys[0]["look"]))
		return
	# Keys carry a "t" from 0 to 1; find the segment and interpolate with Catmull-Rom.
	var i := 0
	while i < n - 2 and e > float(keys[i + 1]["t"]):
		i += 1
	var a := float(keys[i]["t"])
	var b := float(keys[i + 1]["t"])
	var s := clampf((e - a) / maxf(0.0001, b - a), 0.0, 1.0)
	if n == 2:
		s = _ease(s)
	var p := _cr(keys, i, s, "pos")
	var l := _cr(keys, i, s, "look")
	_cam.global_position = p
	_cam.look_at(l)


func _cr(keys: Array, i: int, s: float, field: String) -> Vector3:
	var p1 := _v3(keys[i][field])
	var p2 := _v3(keys[i + 1][field])
	var p0 := _v3(keys[maxi(0, i - 1)][field]) if i > 0 else p1 - (p2 - p1)
	var p3 := _v3(keys[i + 2][field]) if i + 2 < keys.size() else p2 + (p2 - p1)
	return p1.cubic_interpolate(p2, p0, p3, s)


func _place_orbit(cam: Dictionary, u: float) -> void:
	var c: Array = cam["centre"]
	var e := _ease(u) if bool(cam.get("ease", true)) else u
	var yaw := deg_to_rad(lerpf(float(cam["yaw0"]), float(cam["yaw1"]), e))
	var r := lerpf(float(cam["radius"]), float(cam.get("radius_end", cam["radius"])), e)
	var h := lerpf(float(cam["height"]), float(cam.get("height_end", cam["height"])), e)
	var centre := Vector2(c[0], c[1])
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var ground := centre - forward * r
	_cam.global_position = WorldOrigin.to_scene(ground, h)
	_cam.look_at(WorldOrigin.to_scene(centre, float(cam.get("look_h", 10.0))))


func _place_track(cam: Dictionary, shot: Dictionary) -> void:
	if _track_node == null or not is_instance_valid(_track_node) or not _track_node.is_visible_in_tree():
		_track_node = _pick_vehicle(shot, String(cam.get("prefer", "")))
		if _track_node == null:
			return
	var basis := _track_node.global_transform.basis
	var fwd := -basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return
	fwd = fwd.normalized()
	# The vehicle models face -Z; flip if the speed says the other way (we only need a stable frame).
	var right := fwd.cross(Vector3.UP).normalized()
	var at := _track_node.global_position
	var want := at - fwd * float(cam.get("back", 9.0)) + Vector3.UP * float(cam.get("up", 3.0)) + right * float(cam.get("side", 0.0))
	_cam.global_position = _cam.global_position.lerp(want, 0.12) if _cam.global_position.distance_to(want) < 30.0 else want
	_cam.look_at(at + fwd * float(cam.get("ahead", 6.0)) + Vector3.UP * 1.2)


func _pick_vehicle(shot: Dictionary, prefer: String) -> Node3D:
	var life: Node = _main.get("life")
	if life == null:
		return null
	var f: Array = shot["focus"]
	var focus := WorldOrigin.to_scene(Vector2(f[0], f[1]))
	var best: Node3D = null
	var best_d := INF
	var candidates: Array = life.get("views")
	if prefer == "train":
		# The rail cars' bodies (the drawn cars are a MultiMesh; each car near the camera has one).
		var rail: Object = _main.get("railway")
		var tv: Object = rail.get("trains_view")
		var bodies: Array = tv.get("_bodies")
		candidates = bodies.slice(0, int(tv.get("_bodies_used")))
		prefer = ""
	for v: Node3D in candidates:
		if not is_instance_valid(v) or not v.is_visible_in_tree():
			continue
		var d := v.global_position.distance_to(focus)
		if prefer != "" and not (prefer in String(v.name).to_lower() or prefer in str(v.get("model_id")).to_lower()):
			d += 500.0
		if d < best_d:
			best_d = d
			best = v
	print("trailer: tracking %s at %.0f m" % [best.name if best else "nothing", best_d])
	return best
