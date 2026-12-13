extends SceneTree
## Pictures of the guns held, drawn, put away and switched (13 Dec 2026, GTA-style guns) for the
## review in `chennai-game-design` §7. Writes to a scratch folder, never the repository:
##
##     godot --path . --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/gun_shots.gd -- --out=<scratch>/show_guns [--only=hold,police,wheel,switch]
##
## hold: every gun aimed, from the hip, running and put away, from the side and the front.
## police: a constable with the service rifle, lowered and aimed.
## wheel: the weapon wheel at 915x412 with every gun, and the HUD badge.
## switch: frames of the hero switching through the guns (switch/frame_####.png) for a short video.

const DT := 1.0 / 60.0
var out := "user://gun_shots"
var only := PackedStringArray()
var cam: Camera3D
var fig: HumanFigure
var stage: Node3D
var cop: PersonView = null


func _initialize() -> void:
	_run.call_deferred()


func _want(what: String) -> bool:
	return only.is_empty() or only.has(what)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	_stage()
	fig = HumanFigure.new()
	stage.add_child(fig)
	print("player: ", await fig.load_model(PeopleManifest.DEFAULT_PLAYER, PlayerController.HEIGHT))
	await _tick(30)
	if _want("hold"):
		await _hold()
	if _want("switch"):
		await _switch()
	if _want("police"):
		await _police()
	if _want("wheel"):
		await _wheel()
	print("gun_shots done")
	quit(0)


func _stage() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.66, 0.74, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.76, 0.72)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -40, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.46, 0.4)
	plane.material = gm
	ground.mesh = plane
	stage.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 34
	stage.add_child(cam)
	cam.current = true


func _tick(n: int, speed: float = 0.0, aim: Vector3 = Vector3.ZERO) -> void:
	for i in n:
		if aim != Vector3.ZERO:
			fig.aim_gun(aim, 0.2)
		fig.advance(DT, speed, true)
		if cop != null:
			cop.advance(DT, 3.0)
		await physics_frame


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var path := out.path_join(name + ".png")
	root.get_viewport().get_texture().get_image().save_png(path)
	print("wrote ", path)


## Side (from the figure's right) and front views of the body at chest height.
func _views(name: String, target: Node3D) -> void:
	var at := target.global_position + Vector3(0, 1.15, 0)
	var fwd := -target.global_basis.z
	var right := target.global_basis.x
	cam.look_at_from_position(at + right * 2.6 + Vector3(0, 0.15, 0), at)
	await _shot(name + "_side")
	cam.look_at_from_position(at + fwd * 2.8 + right * 0.6 + Vector3(0, 0.25, 0), at)
	await _shot(name + "_front")


func _hold() -> void:
	for id: StringName in WeaponModels.GUNS:
		fig.position = Vector3.ZERO
		WeaponModels.set_holstered(fig, &"hip", &"")
		WeaponModels.set_holstered(fig, &"back", &"")
		WeaponModels.attach(fig, id)
		await _tick(40)
		await _views("%s_hip" % id, fig)
		await _tick(30, 0.0, -fig.global_basis.z)
		await _views("%s_aim" % id, fig)
		await _tick(40, 4.5)
		fig.position = Vector3.ZERO
		await _views("%s_run" % id, fig)
		await _tick(20)
		WeaponModels.set_holstered(fig, &"hip" if Weapons.stats(str(id)).holster == &"hip" else &"back", id)
		WeaponModels.stow(fig)
		await _tick(30)
		await _views("%s_holster" % id, fig)
		WeaponModels.set_holstered(fig, &"hip", &"")
		WeaponModels.set_holstered(fig, &"back", &"")


func _switch() -> void:
	var dir := out.path_join("switch")
	DirAccess.make_dir_recursive_absolute(dir)
	fig.position = Vector3.ZERO
	WeaponModels.set_holstered(fig, &"hip", &"pistol")
	WeaponModels.set_holstered(fig, &"back", &"service_rifle")
	var frame := 0
	var at := fig.global_position + Vector3(0, 1.1, 0)
	cam.look_at_from_position(at + Vector3(2.2, 0.3, -1.6), at)
	for id: StringName in WeaponModels.GUNS:
		WeaponModels.attach(fig, id)
		for i in 50:
			if i >= 22:
				fig.aim_gun(-fig.global_basis.z, 0.2)
			fig.advance(DT, 0.0, true)
			await physics_frame
			if i % 2 == 0:
				await process_frame
				root.get_viewport().get_texture().get_image().save_png(dir.path_join("frame_%04d.png" % frame))
				frame += 1
		WeaponModels.stow(fig)
		for i in 24:
			fig.advance(DT, 0.0, true)
			await physics_frame
			if i % 2 == 0:
				await process_frame
				root.get_viewport().get_texture().get_image().save_png(dir.path_join("frame_%04d.png" % frame))
				frame += 1
	print("wrote %d switch frames" % frame)


func _police() -> void:
	fig.visible = false
	var pool := PeoplePool.new()
	stage.add_child(pool)
	print("police model: ", await pool.prepare(PackedStringArray(["police-constable"])))
	cop = pool.make_view("police-constable")
	stage.add_child(cop)
	cop.position = Vector3.ZERO
	cop.play(&"idle")
	WeaponModels.attach(cop, &"service_rifle")
	await _tick(40)
	await _views("police_rifle_lowered", cop)
	for i in 40:
		cop.aim_gun(-cop.global_basis.z, 0.2)
		cop.advance(DT, 3.0)
		await physics_frame
	await _views("police_rifle_aim", cop)
	cop.queue_free()
	cop = null
	fig.visible = true


func _wheel() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var view := WeaponWheelView.new()
	layer.add_child(view)
	var list: Array[String] = ["", "bat"]
	list.append_array(Weapons.guns())
	fig.position = Vector3.ZERO
	WeaponModels.attach(fig, &"pistol")
	await _tick(20)
	var at := fig.global_position + Vector3(0, 1.2, 0)
	cam.look_at_from_position(at + Vector3(0.9, 0.4, 3.2), at)
	view.open(list, 4)
	view.set_lit(4, Tr.t("weapon.%s" % list[4]), Tr.t("toast.drawn_rounds", [6]))
	var badge := WeaponBadge.new()
	layer.add_child(badge)
	badge.position = Vector2(16, 16)
	badge.size = WeaponBadge.SIZE
	badge.show_weapon("pistol", Tr.t("weapon_short.pistol"), true, 9, 24, 1.0)
	await _shot("wheel_all_guns")
	view.open(["", "pistol", "shotgun"] as Array[String], 2)
	view.set_lit(2, Tr.t("weapon.shotgun"), Tr.t("toast.drawn_rounds", [6]))
	badge.show_weapon("pistol", Tr.t("weapon_short.pistol"), true, 0, 24, 0.45)
	await _shot("wheel_three")
	layer.queue_free()
