class_name RailwayWiring
extends RefCounted
## Connects the railway to the rest of the game (composition root glue, G-333): its HUD on its own
## canvas layer, the player's money for tickets (the mission session's balance, saved), the hour,
## the ACTION button's BOARD THE TRAIN, the platform people drawn by `CityLife`'s figures and the
## crossings that stop its traffic, and the walking controls hidden while riding or driving.

## The HUD's canvas layer, above the city's HUD and under the pause menu.
const LAYER := 6


static func wire(main: Main, railway: Railway) -> void:
	var layer := CanvasLayer.new()
	layer.name = "RailLayer"
	layer.layer = LAYER
	var hud := RailHud.new()
	layer.add_child(hud)
	main.add_child(layer)
	railway.set_hud(hud)
	railway.set_meta(&"layer", layer)
	railway.hour_of = func() -> float: return GameLoop.clock.hour
	var missions := main.find_child("MissionsLayer", false, false) as MissionsLayer
	if missions != null:
		missions.rail_map = railway.map_rail
		missions.on_train = func() -> bool: return railway.state == &"ride" or railway.state == &"cab"
		missions.cab_status = railway.fill_cab_status
		# In the cab the score and signal lines stand where the corner map is (G-623).
		railway.state_changed.connect(func(s: StringName) -> void:
			if missions.hud != null:
				missions.hud.set_map_hidden(s == &"cab"))
		railway.money_of = func() -> int: return missions.session.runner.balance() if missions.session != null else 0
		railway.charge = func(rupees: int) -> void:
			if missions.session != null:
				missions.session.runner.charge(rupees)
				missions.session.save()
	var rig := main.rig
	if rig != null:
		rig.controls.action_context.add_source(railway.offer)
	if main.life != null:
		main.life.extra_obstacles = railway.crossing_obstacles
		main.life.extra_people = railway.crowd_people
		fit_sitters(railway, main.life)
	# The graphics level (G-334): trains drawn, the overhead line, crowd figures.
	var quality := QualitySettings.shared()
	railway.apply_quality(quality.preset)
	# A method of the railway, not a lambda capturing `quality`: that lambda sat on the shared settings'
	# own signal and kept both alive to the end of the run (a leak at exit, G-456).
	quality.changed.connect(railway.apply_shared_quality)
	railway.state_changed.connect(func(_s: StringName) -> void: set_active(railway, rig, main.state == &"play"))
	set_active(railway, rig, main.state == &"play")


## Fits a bench seat to each person the platform crowds can show (G-564; once, while loading):
## the eight crowd looks `StationCrowd` hands out, as `CityLife`'s cast picks them.
static func fit_sitters(railway: Railway, life: CityLife) -> void:
	if life.cast == null or life.pool == null:
		return
	var cast := life.cast
	railway.crowd_person_of = func(look: int) -> String: return cast.crowd_person(look, false, false)
	# Struck passengers (G-884): their voice's pitch from the cast, their drawn figure from the pool.
	railway.person_entry = cast.entry
	var pool := life.pool
	railway.figure_of = func(key: int) -> PersonView: return pool.view_for(key)
	var ids := PackedStringArray()
	for look in 8:
		var id := cast.crowd_person(look, false, false)
		if id != "" and not ids.has(id):
			ids.append(id)
	var t0 := Time.get_ticks_usec()
	railway.sitters.fit_all(life.pool, ids, railway)
	railway.sitters_usec = Time.get_ticks_usec() - t0


## Shows the railway HUD in play; the walking controls only while on foot.
static func set_active(railway: Railway, rig: PlayerRig, on: bool) -> void:
	var layer := railway.get_meta(&"layer", null) as CanvasLayer
	if layer != null:
		layer.visible = on
	if rig != null and railway.state != &"foot":
		rig.controls.visible = false
		rig.reads_devices = false
	elif rig != null and on:
		rig.reads_devices = true
		# Also in the carjack duel ("boarding"), G-1957.
		rig.controls.visible = rig.body.is_on_foot() or rig.controls.in_duel()
