extends Node
## The work of `punch_shots.gd`, loaded once the autoloads exist (a SceneTree script is compiled
## before them). Not a test: pictures for the eye, plus printed numbers.

const SAVE := "user://punch-shots.json"
const WEAPONS := "user://punch-shots-weapons.json"
const CHAIN: Array[String] = ["jab", "cross", "hook", "uppercut", "front_kick"]

var g: CombatGround
var thug: Combat.Enemy = null
## Where the thug is held before the combo (INF: free, so the knock-back shows).
var hold_at := Vector2.INF
var landed := 0
var last_hit: Dictionary = {}


func _init() -> void:
	# Before the combat wiring's step: the thug's own blows are held back every step.
	process_physics_priority = -100


func _physics_process(_dt: float) -> void:
	if thug == null:
		return
	thug.cooldown = 10.0
	thug.windup = -1.0
	if hold_at != Vector2.INF:
		thug.x = hold_at.x
		thug.z = hold_at.y
		thug.knock_x = 0.0
		thug.knock_z = 0.0


func _on_event(ev: Dictionary) -> void:
	if str(ev["type"]) == "enemyHit":
		landed += 1
		last_hit = ev


## The picture as it is now: the game is paused for the two frames the renderer needs.
func _shot(path: String) -> void:
	get_tree().paused = true
	for i in 2:
		await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("screenshot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(image.save_png(path))])
	get_tree().paused = false


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


## A sunny street corner for the fight: asphalt, a footpath kerb, a pastel shop wall behind, the sun
## low in the west (the game's golden hour) and a hazy sky.
func _dress(at: Vector2) -> void:
	var road := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 80.0)
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.36, 0.35, 0.34)
	asphalt.roughness = 0.95
	plane.material = asphalt
	road.mesh = plane
	g.add_child(road)
	road.global_position = Vector3(at.x, 0.0, at.y)
	var path := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(30.0, 0.15, 3.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.72, 0.66, 0.58)
	slab.material = stone
	path.mesh = slab
	g.add_child(path)
	path.global_position = Vector3(at.x, 0.075, at.y - 7.5)
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(30.0, 5.0, 0.4)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.66, 0.82, 0.74)
	box.material = paint
	wall.mesh = box
	g.add_child(wall)
	wall.global_position = Vector3(at.x, 2.5, at.y - 9.2)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	g.add_child(sun)
	sun.global_rotation_degrees = Vector3(-32.0, 115.0, 0.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.74, 0.82, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.84)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	g.add_child(we)


func run(out: String) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	await get_tree().process_frame
	g = CombatGround.make_fight(SAVE, WEAPONS, true)
	get_tree().root.add_child(g)
	await _wait(2)
	print("player figure: '%s'" % await g.rig.load_figure())
	print("fight: '%s'" % await g.ready_fight())
	var cw := g.combat
	g.to_stage("park-trouble", 2800)
	await _wait(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	for i in 600:
		if cw.combat.enemies.size() > 0:
			break
		await get_tree().physics_frame
	if cw.combat.enemies.is_empty():
		print("no thugs: stopping")
		get_tree().quit(1)
		return
	thug = cw.combat.enemies[0]
	cw.combat.enemies.assign([thug])
	thug.health = 5000.0
	thug.max_health = 5000.0
	cw.combat.invulnerable = true
	var at := Vector2(o.x, o.z)
	g.put(at.x, at.y, 0.0)
	hold_at = Vector2(at.x, at.y - 1.25)
	_dress(at)
	var cam := g.rig.camera
	cam.yaw = 1.2
	cam.pitch = -0.12
	cam.zoom = 0.7
	cam.snap()
	cw.combat.combat_event.connect(_on_event)
	# Figures load and settle.
	await _wait(150)
	print("thug shown: %s" % (cw.fighters.view_of(thug) != null))
	await _shot("%s/punch_0_ready.png" % out)
	hold_at = Vector2.INF
	for i in CHAIN.size():
		var before := landed
		g.rig.controls.press_hit()
		for k in 90:
			if cw.swing.kind() != "":
				break
			await get_tree().physics_frame
		await _wait(3)
		await _shot("%s/punch_%d_%s_windup.png" % [out, i + 1, CHAIN[i]])
		for k in 600:
			if landed > before:
				break
			await get_tree().process_frame
		var stopped := cw.hit_stop.active()
		var scale := Engine.time_scale
		var trauma := cam.trauma
		await _shot("%s/punch_%d_%s_contact.png" % [out, i + 1, CHAIN[i]])
		if landed > before:
			print("blow %d: move %s damage %.1f heavy %s band %s finisher %s; hit-stop on %s, time scale %.3f, trauma %.2f" % [i + 1, last_hit.get("move", ""), float(last_hit.get("damage", 0.0)), last_hit.get("heavy", false), last_hit.get("band", ""), last_hit.get("finisher", false), stopped, scale, trauma])
		else:
			print("blow %d (%s): did not land" % [i + 1, CHAIN[i]])
		var from := Vector2(thug.x, thug.z)
		await _wait(8)
		print("  hit-stop held %d frames; time scale now %.3f; thug pushed %.2f m" % [cw.hit_stop.last_frames, Engine.time_scale, Vector2(thug.x, thug.z).distance_to(from)])
		await _shot("%s/punch_%d_%s_reaction.png" % [out, i + 1, CHAIN[i]])
		await _wait(4)
	await _wait(40)
	await _shot("%s/punch_6_down.png" % out)
	print("floored %.2f s left" % thug.floored)
	await _wait(roundi(float(Melee.COMBAT_FEEL["floored_for"]) * 60.0) + 40)
	await _shot("%s/punch_7_up.png" % out)
	print("floored %.2f s left (0: up)" % thug.floored)
	get_tree().quit(0)
