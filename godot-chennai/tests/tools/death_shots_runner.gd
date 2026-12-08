extends Node
## The work of `death_shots.gd`, loaded once the autoloads exist. Not a test.

const SAVE := "user://death-shots.json"
const WEAPONS := "user://death-shots-weapons.json"

var g: CombatGround


func _shot(path: String) -> void:
	for i in 3:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call() == true:
			return
		await get_tree().process_frame


func _stage() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	g = CombatGround.make_fight(SAVE, WEAPONS, true)
	add_child(g)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.68, 0.82)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.72, 0.68)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	await get_tree().physics_frame
	var err := await g.ready_fight()
	if err != "":
		push_error(err)
	# The hero, so the fall and the get-up are seen.
	var ferr := await g.rig.load_figure()
	if ferr != "":
		push_error(ferr)


## A patch of ground and a few blocks round a point (world metres on the flat test ground).
func _set_dressing(at: Vector2) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160.0, 160.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.52, 0.47, 0.4)
	ground.material_override = mat
	ground.position = WorldOrigin.to_scene_xz(at.x, at.y, 0.01)
	ground.add_to_group(WorldOrigin.GROUP)
	add_child(ground)
	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color(0.86, 0.82, 0.72)
	for i in 6:
		var b := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(10.0, 6.0 + i * 2.0, 8.0)
		b.mesh = box
		b.material_override = wall
		var a := TAU * i / 6.0
		b.position = WorldOrigin.to_scene_xz(at.x + cos(a) * 22.0, at.y + sin(a) * 22.0, box.size.y * 0.5)
		b.add_to_group(WorldOrigin.GROUP)
		add_child(b)


## The player at a world point (the flow recentres the floating origin when it moves them).
func _put(x: float, z: float, yaw: float) -> void:
	g.rig.place(WorldOrigin.to_scene_xz(x, z, 0.05), yaw)


func run(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	await _stage()
	var cw := g.combat
	var flow := cw._respawn_flow()
	flow.reduced_motion = false
	var hospital := g.layer.session.content.place("hospital")
	var hx := float(hospital["x"])
	var hz := float(hospital["z"])
	_set_dressing(Vector2(3000.0, 120.0))
	_set_dressing(Vector2(hx, hz))
	_set_dressing(Vector2(820.0, 530.0))
	g.rig.controls.visible = true
	_put(3000.0, 120.0, 0.6)
	await _frames(30)
	cw._handle(cw.combat.hurt(500.0), Vector2(3000.0, 120.0))
	# Late in the slow motion: the title has dropped in, the vignette has closed most of the way.
	await _until(func() -> bool: return flow._t >= 0.95, 2000)
	await _shot(out + "_ko_fall.png")
	await _until(func() -> bool: return flow.state == &"ko_panel", 2000)
	await _until(func() -> bool: return flow.ko_screen.wake_button.scale.is_equal_approx(Vector2.ONE) and flow.ko_screen.wake_button.modulate.a >= 0.999 and flow.ko_screen._panel_t > 0.6, 2000)
	await _shot(out + "_ko_panel.png")
	Tr.set_mode(Tr.Mode.TAMIL)
	flow.ko_screen.show_panel(Tr.t("ko.hospital_at", ["Sugam Hospital"]), Tr.t("ko.bill_amount", ["100"]), Tr.t("ko.keep_list"), false)
	await _until(func() -> bool: return flow.ko_screen.wake_button.scale.is_equal_approx(Vector2.ONE) and flow.ko_screen.wake_button.modulate.a >= 0.999 and flow.ko_screen._panel_t > 0.6, 2000)
	await _shot(out + "_ko_panel_ta.png")
	Tr.set_mode(Tr.Mode.ENGLISH)
	flow.ko_screen.wake_button.pressed.emit()
	await _until(func() -> bool: return flow.state == &"ko_wake" and flow.wake.progress() >= 0.55, 3000)
	await _shot(out + "_ko_wake.png")
	await _until(func() -> bool: return flow.state == &"", 3000)
	await _frames(20)
	await _shot(out + "_after_wake.png")
	cw.combat.arsenal.give("pistol", 12)
	_put(820.0, 520.0, 2.4)
	await _frames(20)
	cw.police.busted.emit(1500, 3, Vector2(820.0, 530.0), 0.0)
	await _until(func() -> bool: return flow.busted_screen._t > 0.8, 2000)
	var wb := flow.busted_screen.walk_button
	print("walk out: t %.2f visible %s rect %s scale %s alpha %.2f" % [flow.busted_screen._t, wb.is_visible_in_tree(), wb.get_global_rect(), wb.scale, wb.modulate.a])
	await _shot(out + "_busted.png")
	Tr.set_mode(Tr.Mode.TAMIL)
	flow.busted_screen.show_busted(3, Tr.t("ko.bill_amount", ["1,500"]), Tr.t("busted.station_at", ["Anna Nagar"]))
	await _until(func() -> bool: return flow.busted_screen._t > 0.8, 2000)
	await _shot(out + "_busted_ta.png")
	Tr.set_mode(Tr.Mode.ENGLISH)
	flow.busted_screen.walk_button.pressed.emit()
	await _until(func() -> bool: return flow.state == &"", 3000)
	await _frames(10)
	cw.new_game()
	flow._on_main_state(&"play")
	await _until(func() -> bool: return flow.wake.progress() >= 0.5, 3000)
	await _shot(out + "_opening.png")
	await _until(func() -> bool: return flow.state == &"", 3000)
	print("death shots done")
	get_tree().quit()
