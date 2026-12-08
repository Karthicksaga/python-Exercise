extends Node
## The work of `fight_probe.gd`, loaded once the autoloads exist. Not a test.

const MAIN := "res://src/app/main.tscn"

var main: Main
var frames := 0
var events: Array[Dictionary] = []
var reacted: Array[String] = []
var killed: Array[int] = []


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(condition: Callable, n: int) -> bool:
	for i in n:
		if bool(condition.call()):
			return true
		await get_tree().physics_frame
	return bool(condition.call())


func _physics_process(_dt: float) -> void:
	frames += 1


func _t() -> String:
	return "%.2fs" % (float(frames) / 60.0)


func _only() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			return a.substr(7)
	return ""


func run() -> void:
	GameLoop.clock.hour = 10.5
	Weather.set_raining(false, true, false)
	await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(main)
	await _until(func() -> bool: return main.state == &"title" or main.state == &"failed", 60 * 300)
	print("[fight] state %s at %s" % [main.state, _t()])
	main.play()
	await _wait(120)
	var cw := main.combat
	cw.combat.combat_event.connect(func(ev: Dictionary) -> void: events.append(ev))
	main.street_reactions.reacted.connect(func(band: StringName, who: StringName, at: Vector2) -> void: reacted.append("%s %s %s" % [band, who, at]))
	main.street_reactions.killed.connect(func(_who: StringName, id: int, _at: Vector2) -> void: killed.append(id))
	var only := _only()
	if only == "" or only == "civilians":
		await _civilians(cw)
	if only == "" or only == "gun":
		await _gun(cw)
	if only == "" or only == "carjack":
		await _carjack(cw)
	print("[fight] done at %s" % _t())


func _civ_ids(cw: CombatWiring) -> String:
	var parts: Array[String] = []
	for c in cw._civilians:
		parts.append("%s:%d" % [str(c.get("source", "")), int(c["id"])])
	return ",".join(parts)


## Punches the nearest adult walker again and again, standing 1.2 m behind them facing them before
## each press (as a player chasing them would), and prints what each blow did.
func _civilians(cw: CombatWiring) -> void:
	var life := main.life
	var walkers := life.population.walkers
	await _wait(60)
	var at := cw._player_at()
	var near_w := 0
	var near_c := 0
	for a in walkers.agents:
		if a.active and a.pos.distance_to(at) < 30.0:
			near_w += 1
	for p in life.population.people:
		if p.pos.distance_to(at) < 30.0:
			near_c += 1
	print("[fight] civilians offered: %d (%s); walkers within 30 m %d, crowd %d; minors known %d" % [cw._civilians.size(), _civ_ids(cw), near_w, near_c, cw._minors.size()])
	for round_i in 2:
		var target: AgentSystem.Agent = null
		var best := 60.0
		for a in walkers.agents:
			if not a.active or life.downed.has(a.id) or walkers.is_held(a):
				continue
			var who := life.cast.walker(a.id)
			if who == "" or cw._minors.has(who):
				continue
			var d := a.pos.distance_to(cw._player_at())
			if d < best:
				best = d
				target = a
		if target == null:
			print("[fight] no adult walker within 60 m")
			return
		var who := life.cast.walker(target.id)
		print("[fight] walker %d (%s, health %.0f) at %.1f m" % [target.id, who, NpcRules.health_of(who, life.cast.entry(who)), best])
		for press in 14:
			if not target.active:
				print("[fight]   press %d: walker inactive" % press)
				break
			if life.downed.has(target.id):
				var up := await _until(func() -> bool: return not life.downed.has(target.id) or not target.active, 60 * 12)
				print("[fight]   press %d: walker down; up again=%s killed=%s" % [press, up, killed.has(target.id)])
				if killed.has(target.id) or not up:
					break
			var f := Vector2(-sin(target.heading), -cos(target.heading))
			var stand := target.pos - f * 1.2
			main.rig.place(WorldOrigin.to_scene(stand, target.y + 0.05), target.heading)
			await _wait(4)
			var listed := false
			for c in cw._civilians:
				if int(c["id"]) == target.id and str(c.get("source", "")) == CombatWiring.STREET_SOURCE:
					listed = true
			var ev0 := events.size()
			var re0 := reacted.size()
			var me := cw._player_at()
			var off := RulesMath.angle_between(atan2(-(target.pos.x - me.x), -(target.pos.y - me.y)), main.rig.body.yaw)
			main.rig.controls.press_hit()
			await _wait(30)
			var got: Array[String] = []
			for i in range(ev0, events.size()):
				var ev := events[i]
				if str(ev["type"]) == "civilianHit":
					got.append("civilianHit id %d dmg %.0f move %s" % [int(ev["id"]), float(ev["damage"]), str(ev.get("move", ""))])
			var bands := reacted.slice(re0)
			print("[fight]   press %d: listed=%s offered=%d dist %.2f off %.2f rad swing=%s rules_health=%s -> %s | %s | downed=%s killed=%s lent=%s" % [press, listed, cw._civilians.size(), target.pos.distance_to(me), off, cw.swing.kind(), str(main.street_reactions.rules._health.get(target.id, "-")), got, bands, life.downed.has(target.id), killed.has(target.id), main.street_reactions.is_lent(target.id)])
			if killed.has(target.id):
				break
			await _wait(10)
	# The crowd: the nearest adult standing in a crowd.
	var cp: CrowdField.Person = null
	var cbest := 80.0
	for p in life.population.people:
		if p.child or p.play or life.downed_crowd.has(p.key):
			continue
		var d := p.pos.distance_to(cw._player_at())
		if d < cbest:
			cbest = d
			cp = p
	if cp == null:
		print("[fight] no crowd adult within 80 m")
		return
	var cwho := life.cast.crowd_person(cp.look, cp.child, cp.play)
	print("[fight] crowd %d (%s, minor %s) at %.1f m" % [cp.key, cwho, cw._minors.has(cwho), cbest])
	for press in 8:
		if life.downed_crowd.has(cp.key):
			print("[fight]   crowd press %d: down (dead %s)" % [press, killed.has(-1 - cp.key)])
			await _until(func() -> bool: return not life.downed_crowd.has(cp.key), 60 * 12)
			if life.downed_crowd.has(cp.key):
				break
		var fwd := Vector2(-sin(cp.yaw), -cos(cp.yaw))
		main.rig.place(WorldOrigin.to_scene(cp.pos + fwd * 1.2, main.rig.body.global_position.y), cp.yaw + PI)
		await _wait(4)
		var ev0 := events.size()
		var re0 := reacted.size()
		main.rig.controls.press_hit()
		await _wait(30)
		var got: Array[String] = []
		for i in range(ev0, events.size()):
			if str(events[i]["type"]) == "civilianHit":
				got.append("civilianHit id %d" % int(events[i]["id"]))
		print("[fight]   crowd press %d: offered %d (%s) -> %s | %s" % [press, cw._civilians.size(), _civ_ids(cw), got, reacted.slice(re0)])
		await _wait(10)


## A traffic car or auto taken over with the driver forced to fight back; first no button for 4 s,
## then HIT every third of a second.
## A moving traffic car with a straight stretch ahead (as `test_city_life._car_ahead`), or null.
func _car_ahead(life: CityLife) -> AgentSystem.Agent:
	var traffic := life.population.traffic
	var g := traffic.graph
	var focus := life.focus_world()
	for pass_i in 2:
		var best: AgentSystem.Agent = null
		var best_d := INF
		for a in traffic.agents:
			var k := traffic.kinds[a.kind]
			if not a.active or k.group != &"car" or a.speed < 2.0 or life.taken.has(a.id):
				continue
			var along := (a.pos - g.node_pos[g.edge_from[a.edge]]).dot(g.edge_dir[a.edge])
			if pass_i == 0 and g.edge_length[a.edge] - along < 20.0:
				continue
			var d := a.pos.distance_to(focus)
			if d < best_d:
				best_d = d
				best = a
		if best != null:
			return best
	return null


## Stops a traffic car by stepping into its lane, takes it (the driver forced to fight back), as
## `test_city_life.test_a_driver_who_fights_back_is_beaten_in_a_real_duel`; true once the duel is on.
func _start_duel(main: Main) -> bool:
	var life := main.life
	var jack := main.carjacking
	var d := main.play_wiring.driving
	var body := main.rig.body
	jack.set_forced_reaction(Carjack.REACTION_FIGHT)
	main.combat.police.clear()
	for attempt in 6:
		var pick: Array[AgentSystem.Agent] = []
		var found := await _until(func() -> bool:
			pick.clear()
			var a := _car_ahead(life)
			if a != null:
				pick.append(a)
			return a != null, 60 * 20)
		if not found:
			return false
		var car := pick[0]
		var f := Vector2(-sin(car.heading), -cos(car.heading))
		body.global_position = WorldOrigin.to_scene(car.pos + f * 14.0, car.y + 0.1)
		if not await _until(func() -> bool: return car.speed < 0.3, 60 * 12):
			continue
		body.global_position = WorldOrigin.to_scene(car.pos + f * (life.population.traffic.kinds[car.kind].half_length + 1.0), car.y + 0.1)
		if not await _until(func() -> bool: return jack.vehicle != null, 60 * 3):
			continue
		d.enter(d.nearest_vehicle())
		if await _until(func() -> bool: return jack.in_fight(), 60 * 10):
			return true
		body.global_position += Vector3(f.y, 0, -f.x) * 25.0
		await _until(func() -> bool: return jack.vehicle == null, 60 * 3)
	return false


func _carjack(cw: CombatWiring) -> void:
	var jack := main.carjacking
	var d := main.play_wiring.driving
	if not await _start_duel(main):
		print("[fight] carjack: no duel started (stats %s)" % [jack.stats])
		return
	if true:
		var fight := jack._fight
		var started: Array[String] = []
		fight.move_started.connect(func(who: String, move: StringName) -> void: started.append("%s %s %s" % [_t(), who, move]))
		var hits: Array[String] = []
		fight.event.connect(func(kind: StringName, data: Dictionary) -> void: hits.append("%s %s %s" % [_t(), kind, data]))
		var t0 := frames
		var ctl := main.rig.controls
		var pl := (d.rider as PlayerRiderLink).player
		var drv := jack._driver
		print("[fight] duel started at %s: mode %s, controls visible %s, HIT shown %s, player-driver gap %.2f m" % [_t(), d.mode(), ctl.visible, ctl.fight_button(&"hit").is_visible_in_tree(), pl.global_position.distance_to(drv.global_position) if drv != null else -1.0])
		for i in 8:
			await _wait(30)
			if jack._fight == null:
				break
			var fig := pl.figure
			print("[fight]   no input %.1f s: player hp %.0f move %s block %s | driver hp %.0f move %s | figure action %s upper %s weights %s striking %s" % [float(frames - t0) / 60.0, fight.player.health, fight.player.move, fight.player.blocking, fight.driver.health, fight.driver.move, fig.action, fig.upper, fig.weights, fig.is_striking()])
		var presses := 0
		while jack._fight != null and frames - t0 < 60 * 20:
			ctl.press_hit()
			presses += 1
			await _wait(20)
		print("[fight] duel over after %.1f s (presses %d), winner %s; moves %s" % [float(frames - t0) / 60.0, presses, fight.winner, started])
		print("[fight] events: %s" % [hits])
		return


## The gun: hands free by default, DRAW takes it out (the Mixamo pistol idle on the upper body), and
## aiming near an adult walker locks on and the shot lands on them.
func _gun(cw: CombatWiring) -> void:
	cw.combat.arsenal.give("pistol", 30)
	await _wait(10)
	var fig := main.rig.body.figure
	print("[fight] gun: owned pistol %d rounds; drawn '%s' shown '%s' held '%s' upper %s FIRE shown %s pill '%s'" % [cw.combat.arsenal.ammo_of("pistol"), cw.arms.drawn, cw.arms.shown(false), fig.held_id, fig.upper, main.rig.controls.fight_button(&"fire").visible, main.rig.controls.fight_button(&"weapon").text])
	main.rig.controls.press_weapon()
	await _wait(60)
	print("[fight] gun: after DRAW: drawn '%s' held '%s' upper %s has pistol_idle %s FIRE shown %s pill '%s'" % [cw.arms.drawn, fig.held_id, fig.upper, fig.has_action(&"pistol_idle"), main.rig.controls.fight_button(&"fire").visible, main.rig.controls.fight_button(&"weapon").text])
	var life := main.life
	var walkers := life.population.walkers
	var target: AgentSystem.Agent = null
	var best := 60.0
	for a in walkers.agents:
		if not a.active or life.downed.has(a.id) or walkers.is_held(a) or cw._minors.has(life.cast.walker(a.id)):
			continue
		var d := a.pos.distance_to(cw._player_at())
		if d < best:
			best = d
			target = a
	if target == null:
		print("[fight] gun: no walker")
		return
	# Stand 7 m away, the camera turned about 5 degrees off the walker.
	var f := Vector2(-sin(target.heading), -cos(target.heading))
	var stand := target.pos - f * 7.0
	main.rig.place(WorldOrigin.to_scene(stand, target.y + 0.05), target.heading)
	await _wait(2)
	var me := cw._player_at()
	main.rig.camera.yaw = GunAim.yaw_to(me.x, me.y, target.pos.x, target.pos.y) + 0.09
	print("[fight] gun: walker %d at %.1f m, in the shot list %s, in the melee list %s" % [target.id, me.distance_to(target.pos), cw._shot_civilians.any(func(c: Dictionary) -> bool: return int(c["id"]) == target.id), cw._civilians.any(func(c: Dictionary) -> bool: return int(c["id"]) == target.id)])
	await _wait(6)
	# Fighting enemies come first for the aim; calm them so the walker is the only aim.
	for e in cw.combat.enemies:
		print("[fight] gun: enemy %d (%s) at %.1f m (calmed for this check)" % [e.id, e.group, Vector2(e.x, e.z).distance_to(cw._player_at())])
		e.calm = true
	cw._lock = -1
	var ev0 := events.size()
	main.rig.controls.fire_held = true
	var locked := false
	for i in 40:
		await _wait(1)
		if not cw.gunplay.target_civilian.is_empty():
			locked = true
	main.rig.controls.fire_held = false
	var hits := 0
	for i in range(ev0, events.size()):
		if str(events[i]["type"]) == "civilianHit":
			hits += 1
	var cross := cw.gunplay.crosshair(412.0)
	print("[fight] gun: walker killed %s, downed %s" % [killed.has(target.id), life.downed.has(target.id)])
	print("[fight] gun: locked on civilian %s, civilianHit %d, cam yaw off %.3f rad, last shot %s" % [locked, hits, wrapf(main.rig.camera.yaw - target.heading, -PI, PI), cw.gunplay.last_shot.get("target", "-")])
	main.rig.controls.press_weapon()
	await _wait(20)
	print("[fight] gun: after HOLSTER: drawn '%s' held '%s' upper %s" % [cw.arms.drawn, fig.held_id, fig.upper])
