extends Node
## The probe's work (see `gun_probe.gd`): fires the pistol at a stage-8 thief and prints where the
## drawn tracer starts and ends against the gun's muzzle in the player's hand and the thief.

var g: CombatGround


func _ready() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	g = CombatGround.make_fight("user://probe-save.json", "user://probe-weapons.json", true)
	add_child(g)
	await _wait(2)
	var err := await g.ready_fight()
	print("fight: ", err)
	err = await g.rig.load_figure()
	print("figure: ", err)
	g.to_stage("bike-thieves", 3400)
	await _wait(3)
	var o := g.layer.session.objective()
	g.put(o.x, o.z)
	var cw := g.combat
	for i in 240:
		await _wait(1)
		if cw.combat.enemies.size() >= 3:
			break
	var e: Combat.Enemy = cw.combat.enemies[0]
	g.put(e.x + 1.5, e.z + 7.0, 0.2)
	await _wait(30)
	var fig := g.rig.body.figure
	var health := e.health
	g.rig.controls.fire_held = true
	var t_from := Vector3.INF
	var t_to := Vector3.INF
	var muzzle := Vector3.INF
	var barrel := Vector3.ZERO
	for i in 60:
		await _wait(1)
		var got := _tracer(cw)
		if got.size() == 2:
			t_from = got[0]
			t_to = got[1]
			muzzle = WeaponModels.muzzle(fig)
			barrel = WeaponModels.barrel(fig)
			break
	g.rig.controls.fire_held = false
	print("held: ", fig.held_id, " feet: ", g.rig.body.global_position, " yaw ", g.rig.body.yaw)
	print("tracer from ", t_from, " to ", t_to)
	print("muzzle ", muzzle, "  tracer start to muzzle: %.3f m" % t_from.distance_to(muzzle))
	var chest := Vector3(e.x, 1.15, e.z)
	print("enemy chest ", chest, "  tracer end to chest: %.3f m" % t_to.distance_to(chest))
	if barrel != Vector3.ZERO:
		print("angle between the tracer and the barrel: %.1f deg" % rad_to_deg((t_to - t_from).normalized().angle_to(barrel)))
	print("enemy health %.0f -> %.0f" % [health, e.health])
	# Cost: the fight's step (combat wiring, which runs the aim) and the whole physics frame (the
	# figure's pose included), 240 steps holding the pistol lowered, then 240 aiming and firing.
	cw.combat.arsenal.give("pistol", 400)
	for aiming: bool in [false, true, false, true]:
		g.rig.controls.fire_held = aiming
		await _wait(30)
		var u0 := int(cw.stats["usec_total"])
		var s0 := int(cw.stats["steps"])
		var frame := 0.0
		var worst := 0.0
		for i in 240:
			cw.combat.health = 100.0
			for x in cw.combat.enemies:
				x.health = maxf(x.health, 60.0)
			await _wait(1)
			var t := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			frame += t
			worst = maxf(worst, t)
		var steps := maxi(1, int(cw.stats["steps"]) - s0)
		print("cost %s: combat step %.1f us mean; physics frame %.3f ms mean, %.3f ms worst" % ["aiming" if aiming else "holding", float(int(cw.stats["usec_total"]) - u0) / steps, frame / 240.0, worst])
	g.rig.controls.fire_held = false
	get_tree().quit()


## The tracer drawn now: [from, to], or [] (the old tracers in `Fighters`, or `GunFx`).
func _tracer(cw: CombatWiring) -> PackedVector3Array:
	var fx: Variant = cw.get(&"gunplay")
	if fx != null:
		var gp := fx as RefCounted
		var shot: Dictionary = gp.get(&"last_shot")
		if not shot.is_empty():
			var ends: PackedVector3Array = shot["ends"]
			return PackedVector3Array([shot["muzzle"], ends[0]])
		return PackedVector3Array()
	for t: MeshInstance3D in cw.fighters.get(&"_tracers") as Array:
		if t.visible:
			var xf := t.global_transform
			var half := xf.basis.z * 0.5
			return PackedVector3Array([xf.origin - half, xf.origin + half])
	return PackedVector3Array()
