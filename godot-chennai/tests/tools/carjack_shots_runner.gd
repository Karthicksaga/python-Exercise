extends Node
## The work of `carjack_shots.gd` (review evidence for G-1460), loaded once the autoloads exist.
## Not a test: prints the beats and numbers and writes frames.

const MAIN := "res://src/app/main.tscn"
const TAKES: Array[String] = ["car_run", "suv_run", "auto_run", "door_less_car", "car_plead", "car_fight", "car_chase", "bike_run", "parked_car"]
## Looks each take looks for in traffic (empty: any of the group). `door_less_car` is a closed car
## drawn without a door leaf, which the carjack takes as a look with one (G-1461).
const LOOKS: Dictionary = {
	"car_run": [&"hatchback", &"sedan", &"taxi"], "suv_run": [&"suv", &"electric_suv", &"goods_carrier"],
	"auto_run": [&"auto", &"auto_chennai", &"share_auto"], "door_less_car": [&"hatch_a", &"hatch_b", &"sedan_b"],
	"car_plead": [&"hatchback", &"sedan", &"taxi", &"hatch_a", &"hatch_b", &"sedan_b"],
}
const FRAME_W := 640
const FRAME_H := 288
const SHEET_W := 457
const SHEET_H := 206
## Physics frames between samples (two grabs take four more).
const SAMPLE := 6

var main: Main
var out := "D:/tmp-build/carjack-shots"
var only := PackedStringArray()
var cam: Camera3D
var label: Label
var frames := 0
## Game seconds (the physics steps' own delta: the quality governor may lower the tick rate).
var game_t := 0.0
var _t0_s := 0.0
var _beats: Array[String] = []
var _last_log := 0
var _t0 := 0


func _physics_process(dt: float) -> void:
	frames += 1
	game_t += dt


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(condition: Callable, n: int) -> bool:
	for i in n:
		if bool(condition.call()):
			return true
		await get_tree().physics_frame
	return bool(condition.call())


func _secs() -> float:
	return game_t - _t0_s


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	GameLoop.clock.hour = 10.5
	Weather.set_raining(false, true, false)
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await _until(func() -> bool: return main.state == &"title" or main.state == &"failed", 60 * 300)
	print("[shots] state %s at frame %d" % [main.state, frames])
	if main.state != &"title":
		return
	main.play()
	await _wait(180)
	cam = Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	var layer := CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	label = Label.new()
	label.position = Vector2(10, 380)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1, 0.85, 0.2))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	layer.add_child(label)
	main.play_wiring.driving.boarding_event.connect(func(_v: Vehicle, e: StringName) -> void: _beats.append("%.2f boarding:%s" % [_secs(), e]))
	for take in TAKES:
		if only.is_empty() or only.has(take):
			await _take(take)
	print("[shots] done at frame %d" % frames)


func _grab(c: Camera3D) -> Image:
	c.make_current()
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_tree().root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img


func _save_frames(frames_in: Array[Image], tag: String) -> void:
	for i in frames_in.size():
		var f := frames_in[i].duplicate() as Image
		f.resize(FRAME_W, FRAME_H, Image.INTERPOLATE_BILINEAR)
		f.save_jpg(out.path_join("%s_%03d.jpg" % [tag, i]), 0.82)
	var cols := 4
	var rows := int(ceil(frames_in.size() / float(cols)))
	var sheet := Image.create(cols * SHEET_W, rows * SHEET_H, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.1, 0.1, 0.1))
	for i in frames_in.size():
		var f := frames_in[i].duplicate() as Image
		f.resize(SHEET_W, SHEET_H, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(f, Rect2i(0, 0, SHEET_W, SHEET_H), Vector2i((i % cols) * SHEET_W, (i / cols) * SHEET_H))
	sheet.save_png(out.path_join("sheet_%s.png" % tag))
	print("[shots] wrote %d frames and sheet_%s.png" % [frames_in.size(), tag])


## On foot, nobody after the player, the last take's car left behind.
func _reset() -> void:
	var d := main.play_wiring.driving
	if d.mode() == &"driving":
		d.gas = false
		d.brake = true
		await _until(func() -> bool: return d.vehicle == null or absf(d.vehicle.forward_speed()) < 0.5, 60 * 6)
		d.brake = false
		for attempt in 3:
			d.exit()
			if await _until(func() -> bool: return d.mode() == &"foot" and d.boarding == null, 60 * 6):
				break
	main.combat.police.clear()
	main.carjacking.set_forced_reaction(&"")
	main.carjacking.forced_pleads = -1
	await _wait(30)


## The nearest active traffic agent of `group`, not taken, slower than 9 m/s.
func _agent(group: StringName, looks: Array = []) -> AgentSystem.Agent:
	var life := main.life
	var traffic := life.population.traffic
	var focus := life.focus_world()
	var best: AgentSystem.Agent = null
	var best_d := INF
	for a in traffic.agents:
		if not a.active or life.taken.has(a.id) or traffic.kinds[a.kind].group != group or a.speed > 9.0:
			continue
		if not looks.is_empty() and not looks.has(traffic.kinds[a.kind].name):
			continue
		var d := a.pos.distance_to(focus)
		if d < best_d:
			best_d = d
			best = a
	return best


## Walks beside the agent's driver side and asks for it until it is swapped in (TAKE OVER).
func _take_over(group: StringName, looks: Array = [], force_look: StringName = &"") -> bool:
	var life := main.life
	var traffic := life.population.traffic
	var jack := main.carjacking
	var body := main.rig.body
	for attempt in 40:
		var a := _agent(group, looks)
		if a == null and force_look != &"" and attempt >= 4:
			# None of these looks out on the streets now: the nearest of the group is dressed as
			# `force_look` for the take (tool only: the swap builds what its view says).
			a = _agent(group)
			if a != null:
				_dress(a.id, force_look)
		if a == null:
			await _wait(60)
			continue
		var id := a.id
		var ok := await _until(func() -> bool:
			var ag := traffic.agents[id]
			if not ag.active:
				return true
			var k := traffic.kinds[ag.kind]
			var right := Vector2(cos(ag.heading), -sin(ag.heading))
			var f := Vector2(-sin(ag.heading), -cos(ag.heading))
			var p := ag.pos + right * (k.half_width + 1.3) - f * 0.6
			body.global_position = WorldOrigin.to_scene(p, ag.y + 0.1)
			body.velocity = Vector3.ZERO
			if jack.vehicle == null:
				jack.request(id)
			return jack.vehicle != null, 60 * 4)
		if ok and jack.vehicle != null:
			return true
		await _wait(30)
	return false


## The traffic view of agent `id` says it is a `look` (its variant and driver's seat), so the carjack
## swaps in that model. The drawn traffic model is hidden by the swap.
func _dress(id: int, look: StringName) -> void:
	var view := main.life.views[id]
	var base := VehicleCatalog.variant(look)
	var own := VehicleCatalog.VariantInfo.new()
	own.id = base.id
	own.type = base.type
	own.label = base.label
	own.paint = view.paint
	view.variant = own
	var m := VehicleCatalog.manifest_for(base.type)
	var seat := base.type.driver
	if m != null:
		for st: Dictionary in m.data.get("seats", []):
			if String(st.get("role", "")) == "driver":
				var hip: Array = st.get("hip", [0, 0.6, 0])
				seat = Vector3(float(hip[0]), float(hip[1]), float(hip[2]))
	view.driver_seat = seat + Vector3(0.0, VehicleModel.settled_ground(base.type.spec), 0.0)
	print("[shots] dressed traffic agent %d as %s (none of the look was out)" % [id, look])


func _take(take: String) -> void:
	await _reset()
	var jack := main.carjacking
	var d := main.play_wiring.driving
	var group: StringName = &"car"
	var reaction := Carjack.REACTION_RUN
	match take:
		"car_plead":
			jack.forced_pleads = 1
		"car_run":
			jack.forced_pleads = 0
		"car_fight":
			reaction = Carjack.REACTION_FIGHT
		"car_chase":
			reaction = Carjack.REACTION_CHASE
		"auto_run":
			group = &"auto"
			jack.forced_pleads = 0
		"suv_run", "door_less_car":
			jack.forced_pleads = 0
		"bike_run":
			group = &"bike"
			jack.forced_pleads = 0
	jack.set_forced_reaction(reaction)
	jack.pull_log.clear()
	_last_log = 0
	var v: Vehicle = null
	if take == "parked_car":
		v = _park_a_car()
		if v == null:
			print("[shots] %s: no place to park" % take)
			return
		var e := Boarding.with_room(v.type.entry, v.type.spec.half_extents.x)
		main.rig.body.global_position = v.global_transform * Vector3(e.point.x + 1.6, 0.1, e.point.y - 2.2)
		await _wait(20)
		_aim_outside(v, 1)
		_beats.clear()
		_t0 = frames
		_t0_s = game_t
		if not d.enter(v):
			print("[shots] %s: enter refused" % take)
			return
	else:
		var looks: Array = LOOKS.get(take, [])
		if not await _take_over(group, looks, &"suv" if take == "suv_run" else &""):
			print("[shots] %s: no %s could be taken (stats %s)" % [take, group, jack.stats])
			return
		v = jack.vehicle
		_beats.clear()
		_t0 = frames
		_t0_s = game_t
		_last_log = 0
		var side := 1 if v.global_basis.x.dot(main.rig.body.global_position - v.global_position) >= 0.0 else -1
		_aim_outside(v, side)
	var fc := main.rig.camera
	var game: Array[Image] = []
	var outside: Array[Image] = []
	var seated_at := -1
	var nearest := INF
	var land := Vector3.INF
	var lie_h := INF
	var ground := v.global_position.y + v.model.position.y
	var fight_taps := 0
	var door := _driver_door(v)
	var rest := door.basis if door != null else Basis.IDENTITY
	var widest := 0.0
	var door_at_grab := -1.0
	var traffic_look := ""
	if take != "parked_car" and main.carjacking.agent_id >= 0 and main.carjacking.agent_id < main.life.views.size():
		traffic_look = String(main.life.views[main.carjacking.agent_id].variant.id)
	print("[shots] %s: %s (%s, traffic look %s, driver's door node %s) at %s" % [take, v.variant.id, v.type.kind, traffic_look, String(door.name) if door != null else "none", WorldOrigin.to_world(v.global_position)])
	while _secs() < 24.0:
		_log_beats(jack)
		var b := d.boarding
		var drv := jack._driver
		if drv != null and drv.poser != null:
			var hips := drv.global_transform * drv.poser.at(PoseRig.HIPS)
			var me := main.rig.body.global_position
			if jack.reaction() != &"" or jack.pull_log.has(&"clip"):
				nearest = minf(nearest, Vector2(hips.x - me.x, hips.z - me.z).length())
			if drv.knockdown_state() == &"down":
				lie_h = minf(lie_h, hips.y - ground)
				if land == Vector3.INF:
					land = v.global_transform.affine_inverse() * hips
		var deg := rad_to_deg(door.basis.get_rotation_quaternion().angle_to(rest.get_rotation_quaternion())) if door != null else 0.0
		widest = maxf(widest, deg)
		if door_at_grab < 0.0 and jack.pull_log.has(&"grab"):
			door_at_grab = deg
		label.text = "%s  t=%.2f s  %s  door %.0f deg  %s" % [take, _secs(), b.phase() if b != null else d.mode(), deg, _beat(jack)]
		game.append(await _grab(fc.camera))
		outside.append(await _grab(cam))
		if take == "car_fight" and jack.in_fight():
			fight_taps += 1
			if fight_taps % 3 == 0:
				main.rig.controls.press_hit()
		await _wait(SAMPLE)
		if seated_at < 0 and d.mode() == &"driving":
			seated_at = frames
			print("[shots] %s: seated at %.2f s" % [take, _secs()])
		if seated_at >= 0:
			# Drives off once the driver is up and away (or at once for a runner).
			var gone := jack.reaction() == &"" or jack.reaction() == Carjack.REACTION_CHASE or (jack.reaction() == Carjack.REACTION_RUN and jack.fleeing_count() > 0)
			d.gas = gone and frames - seated_at > 30
			if frames - seated_at > 60 * 4 and jack.reaction() == &"":
				break
	d.gas = false
	_log_beats(jack)
	print("[shots] %s: beats %s" % [take, _beats])
	print("[shots] %s: pull log %s" % [take, jack.pull_log])
	print("[shots] %s: door widest %.0f deg, at the grab %.0f deg" % [take, widest, door_at_grab])
	if land != Vector3.INF:
		print("[shots] %s: landed at %.2f m to the side, %.2f m back of the car's centre; hips %.3f m over the ground lying; closest to the player while pulled %.2f m" % [take, land.x, land.z, lie_h, nearest])
	_save_frames(game, "%s_game" % take)
	_save_frames(outside, "%s_side" % take)


func _beat(jack: Carjacking) -> String:
	if jack.pull_log.is_empty():
		return ""
	return "%s %s" % [jack.reaction(), jack.pull_log[jack.pull_log.size() - 1]]


func _log_beats(jack: Carjacking) -> void:
	if jack.pull_log.size() < _last_log:
		_last_log = 0
	while _last_log < jack.pull_log.size():
		_beats.append("%.2f jack:%s" % [_secs(), jack.pull_log[_last_log]])
		_last_log += 1


func _driver_door(v: Vehicle) -> Node3D:
	var m := VehicleCatalog.manifest_for(v.type)
	if m == null or v.model == null:
		return null
	for dd: Dictionary in m.doors():
		if int(dd["leaf"]) == 0:
			return v.model.find_child(String(dd["node"]), true, false) as Node3D
	return null


## A camera beside the car on `side`, a little behind the door, looking at the door and the ground
## where a pulled driver lands.
func _aim_outside(v: Vehicle, side: int) -> void:
	var h := v.type.spec.half_extents
	var s := float(side)
	cam.look_at_from_position(v.global_transform * Vector3(s * (h.x + 4.2), 1.9, 3.4), v.global_transform * Vector3(s * (h.x + 0.4), 0.7, 0.4))


## A hatchback parked at the kerb beside the player (nobody's: taking it is the theft rules' business).
func _park_a_car() -> Vehicle:
	var body := main.rig.body
	var life := main.life
	var at := WorldOrigin.to_world(body.global_position)
	var road := life.world.nearest_road_point(at)
	var p := at
	var heading := 0.0
	if not road.is_empty():
		var pt: Vector2 = road.get("point", at)
		heading = float(road.get("heading", 0.0))
		# The left of the way it faces: the kerb side (India drives on the left).
		var right := Vector2(cos(heading), -sin(heading))
		p = pt - right * 2.6
	var v := Vehicle.create(&"hatchback", &"parked_review")
	v.place(WorldOrigin.to_scene(p, body.global_position.y), heading)
	life.world.add_child(v)
	return v
