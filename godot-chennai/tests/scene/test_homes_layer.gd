extends TestCase
## Buying, entering, furnishing, sleeping in and leaving a real home on the real map (G-233…G-238),
## through the real main scene, headless: the board and the ACTION button, the door, the world
## suspended while inside, the money, the save file, and the way back out.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 120

var main: Main
var layer: HomesLayer
var site: HomeSite


func _start() -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	main = MAIN.instantiate()
	root.add_child(main)
	if not await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES):
		return false
	main.play()
	layer = main.homes
	if not await wait_until(func() -> bool: return layer != null and layer.ready_to_use, 60 * 30):
		return false
	var rig := main.rig
	var hint := layer.data.listings.get_listing("mylapore-1").at
	assert_eq(layer.sites.size(), 0, "nothing is looked up before the player is near")
	rig.place(WorldOrigin.to_scene(hint, 0.05), 0.0)
	main.world.look_at_world(hint, 0.0)
	if not await main.world.wait_ready_around(hint, 60.0):
		return false
	# Coming near starts the lookup by itself (on a worker).
	if not await wait_until(func() -> bool: return layer.sites.has("mylapore-1"), 60 * 20):
		return false
	site = layer.sites["mylapore-1"]
	assert_false(layer.sites.has("anna-nagar-1"), "a home across the city is not looked up")
	rig.place(WorldOrigin.to_scene(site.stand, 0.05), site.yaw_in)
	main.world.look_at_world(site.stand, site.yaw_in)
	return await main.world.wait_ready_around(site.stand, 60.0)


## A finger's tap on a control through the phone's input path (`Input.parse_input_event` with
## `InputEventScreenTouch` in window pixels; the engine emulates the mouse as on Android, as
## `test_pause_tap.gd` does): down and up at its centre.
func _tap(c: Control) -> void:
	var at := c.get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))
	var move := InputEventMouseMotion.new()
	move.position = at
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await wait_frames(1)
	for down: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await wait_frames(2)


func _home_button(name: String) -> Button:
	return layer.hud.find_child(name, true, false) as Button


func test_a_home_can_be_bought_entered_furnished_slept_in_and_left() -> bool:
	assert_true(await _start(), "the game started and the homes are ready")
	assert_true(layer.sites.has("mylapore-1"), "the home by the player was found on the map")
	var rig := main.rig
	var session := (main.find_child("MissionsLayer", false, false) as MissionsLayer).session
	var ctx := rig.controls.action_context
	await wait_physics_frames(30)
	# At the door ENTER (a free visit) is the button; BUY with the price stays on offer, dimmed while poor.
	assert_eq(ctx.label(), "ENTER", "ENTER is offered on a home for sale too")
	var buy_c: ActionCandidate = null
	for c in ctx.candidates():
		if c.label.begins_with("BUY"):
			buy_c = c
	assert_true(buy_c != null and buy_c.label == "BUY · ₹9,000", "BUY with the old house's price")
	assert_false(buy_c.enabled, "dimmed: ₹0 in the pocket")
	buy_c.activate.call()
	assert_false(layer.state.owns(site.id()), "buying too poor buys nothing")
	session.runner.earn(15000)
	buy_c = null
	for c in ctx.candidates():
		if c.label.begins_with("BUY"):
			buy_c = c
	assert_true(buy_c.enabled, "enabled with enough money")
	buy_c.activate.call()
	assert_true(layer.state.owns(site.id()), "bought")
	assert_eq(session.runner.balance(), 6000, "9,000 paid")
	assert_eq(ctx.label(), "ENTER", "ENTER is offered now")
	# The board turns into MY HOME (made once the street is in and the player is near).
	assert_true(await wait_until(func() -> bool: return layer.views.has(site.id()), 120), "the site's board is up")
	# Saved at once, in its own section.
	var saved := SaveStore.new().read().section(HomeState.SAVE_KEY) as Dictionary
	assert_true(saved != null and (saved["owned"] as Dictionary).has(site.id()), "the purchase is in the save file")
	# Too far away: nothing is offered.
	rig.place(WorldOrigin.to_scene(site.stand + site.normal * 30.0, 0.05), site.yaw_in)
	await wait_physics_frames(10)
	assert_eq(ctx.label(), "", "away from the door the button has nothing for this home")
	rig.place(WorldOrigin.to_scene(site.stand, 0.05), site.yaw_in)
	await wait_physics_frames(10)
	# ENTER: the door opens, the player walks to it, the world is put away, the room is made.
	GameLoop.clock.hour = 10.0
	# The site stands on the footprint the city draws (G-2480): the door on that wall.
	var drawn := false
	for cell in main.world.source.chunks_near(site.centre, 40.0):
		for b in ChunkBuilder.drawn_buildings(main.world.streamer.kit, cell):
			if b.id == site.listing.osm and HomeSiteAudit.ring_distance(site.door, b.outline) < 0.25:
				drawn = true
	assert_true(drawn, "the door is on the drawn building's wall")
	ctx.trigger()
	assert_eq(layer.phase, &"entering", "walking to the door")
	var darkest := [0.0]
	assert_true(await wait_until(func() -> bool:
		darkest[0] = maxf(float(darkest[0]), layer._fade.modulate.a)
		return layer.interior != null and not layer._busy, 60 * 20), "inside")
	assert_true(float(darkest[0]) > 0.99, "the screen faded to black on the way in (%.2f)" % float(darkest[0]))
	assert_near(layer._fade.modulate.a, 0.0, 0.01, "and back up inside")
	assert_eq(main.state, &"home", "the game is in the home state")
	assert_false(main.world.visible, "the street is not drawn")
	var strays := _street_drawn()
	assert_eq(strays.size(), 0, "no street mesh drawn around the room: %s" % str(strays.slice(0, 5)))
	assert_eq(main.world.process_mode, Node.PROCESS_MODE_DISABLED, "and not simulated: no traffic, no AI, no streaming")
	assert_true(layer.interior.camera.current, "the interior's camera is the view")
	assert_true(layer.interior.figure != null and layer.interior.figure.get_parent() == layer.interior.actor, "the player's own cast model is in the room")
	assert_false(main.hud.visible, "the street's HUD is hidden")
	assert_false(get_tree_paused(), "the tree itself is not paused: the clock and sound go on")
	var before := GameLoop.clock.hour
	await wait_physics_frames(60)
	assert_true(GameLoop.clock.hour != before, "game time runs inside")
	assert_true(await wait_until(func() -> bool: return layer.interior.walker.arrived(), 60 * 10), "the person walked in")
	var labels: PackedStringArray = []
	for c in layer.hud.context.candidates():
		labels.append(c.label)
	assert_true(labels.has("FURNISH") and labels.has("SLEEP"), "FURNISH and SLEEP are offered inside (%s)" % ", ".join(labels))
	assert_true(HomeRules.PEACE_ZONE, "a peace zone")
	# Furnish: FURNISH on the screen opens the editor; buy a sofa by the editor's own buttons.
	await wait_frames(4)
	assert_true(_home_button("Action_FURNISH") != null, "a FURNISH button on the screen")
	await _tap(_home_button("Action_FURNISH"))
	assert_true(layer.hud.editing, "editor open")
	layer.hud.show_category("Living")
	(layer.hud.find_child("Item_sofa", true, false) as Button).pressed.emit()
	var money := session.runner.balance()
	layer._on_floor_tapped(Vector2(2.5, 2.5))
	assert_eq(session.runner.balance(), money - 225, "the sofa cost 225")
	# Since G-2501 a bought home comes with the move-in pieces (light, clock, calendar) on its walls.
	var kit := layer.data.homes.furnishing("move_in").size()
	assert_eq(layer.state.get_home(site.id()).items.size(), kit + 1, "and stands in the home beside the move-in pieces")
	assert_true(layer.selected != null and layer.selected.k == "sofa", "it is selected")
	layer.rotate_selected()
	assert_eq(layer.selected.r, 1, "turned")
	layer.remove_selected()
	assert_eq(session.runner.balance(), money - 225 + 112, "half comes back")
	layer.hud.disarm()
	layer.extend_room()
	assert_eq(layer.state.get_home(site.id()).extensions, 1, "a room was built")
	assert_eq(session.runner.balance(), money - 225 + 112 - 1000, "for 1,000")
	await _tap(_home_button("Done"))
	assert_false(layer.editing, "DONE closed the editor")
	# SLEEP on the screen: until morning; it saves.
	GameLoop.clock.hour = 22.0
	await wait_frames(4)
	assert_true(_home_button("Action_SLEEP") != null, "a SLEEP button on the screen")
	await _tap(_home_button("Action_SLEEP"))
	assert_true(await wait_until(func() -> bool: return not layer._busy, 60 * 15), "slept")
	assert_near(GameLoop.clock.hour, 7.0, 0.5, "it is morning")
	# Out again by the LEAVE button: the street, the player at the door's spot, the world back.
	await _tap(_home_button("Leave"))
	assert_true(await wait_until(func() -> bool: return layer.phase == &"street" and not layer._busy, 60 * 30), "back outside")
	assert_eq(main.state, &"play", "play again")
	assert_true(main.world.visible and main.world.process_mode != Node.PROCESS_MODE_DISABLED, "the street is back")
	assert_true(_street_drawn().size() > 0, "and its chunks are drawn again")
	assert_true(WorldOrigin.to_world(rig.body.global_position).distance_to(site.stand) < 1.0, "the player stands at the door's spot")
	assert_true(rig.body.figure.get_parent() == rig.body, "the model is the player's again")
	assert_true(rig.camera.camera.current, "the street camera is the view")
	await wait_physics_frames(30)
	var cam_out := WorldOrigin.to_world(rig.camera.camera.global_position)
	assert_true((cam_out - site.door).dot(site.normal) > 0.5, "the camera is out on the street, not in the house (%.2f m)" % (cam_out - site.door).dot(site.normal))
	assert_true(rig.reads_devices, "the controls work")
	# Reading the save file again gives the same home.
	var back := HomeState.from_save(SaveStore.new().read().section(HomeState.SAVE_KEY), layer.data)
	assert_eq(back.get_home(site.id()).extensions, 1, "the extension survived the save")
	assert_eq(back.current, site.id(), "and it is the current home")
	main.queue_free()
	return true


func test_any_home_can_be_visited_for_free_and_nothing_is_kept() -> bool:
	assert_true(await _start(), "started")
	var session := (main.find_child("MissionsLayer", false, false) as MissionsLayer).session
	var ctx := main.rig.controls.action_context
	await wait_physics_frames(30)
	assert_eq(ctx.label(), "ENTER", "ENTER on an unowned home")
	var money := session.runner.balance()
	assert_true(ctx.trigger(), "ENTER")
	assert_true(layer.visiting, "a visit")
	assert_true(await wait_until(func() -> bool: return layer.interior != null and not layer._busy, 60 * 20), "inside")
	assert_false(layer.state.owns(site.id()), "not owned")
	assert_eq(layer.state.current, "", "not the current home")
	assert_eq(session.runner.balance(), money, "free")
	layer.set_editing(true)
	assert_false(layer.editing, "no furnish editor in a home that is not yours")
	var labels: PackedStringArray = []
	for c in layer.hud.context.candidates():
		labels.append(c.label)
	assert_false(labels.has("FURNISH") or labels.has("SLEEP"), "no FURNISH or SLEEP on a visit")
	assert_true(labels.has("BUY · ₹9,000"), "BUY is offered inside")
	layer.leave()
	assert_true(await wait_until(func() -> bool: return layer.phase == &"street" and not layer._busy, 60 * 30), "back outside")
	assert_false(layer.visiting, "visit over")
	assert_false(layer.state.owns(site.id()), "still not owned")
	assert_false((layer.state.to_save()["owned"] as Dictionary).has(site.id()), "nothing saved as owned")
	main.queue_free()
	return true


## The street's meshes still drawn: `CityWorld.visible = false` does not reach the streamed chunks
## (they hang under a plain Node), so every one must be hidden itself (G-2503).
func _street_drawn() -> Array[String]:
	var out: Array[String] = []
	for node in main.world.find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).is_visible_in_tree():
			out.append(str(main.world.get_path_to(node)))
	return out


func get_tree_paused() -> bool:
	return tree.paused


func test_the_police_keep_you_out_and_back_leaves() -> bool:
	assert_true(await _start(), "started")
	var session := (main.find_child("MissionsLayer", false, false) as MissionsLayer).session
	session.runner.earn(20000)
	layer.state.buy(site.listing, 20000, layer.data)
	layer.wanted_stars = func() -> float: return 2.0
	layer.enter(site)
	assert_eq(layer.phase, &"street", "with the police about, the door stays shut")
	layer.wanted_stars = func() -> float: return 0.0
	layer.enter(site)
	assert_eq(layer.phase, &"entering", "without them it opens")
	assert_true(await wait_until(func() -> bool: return layer.interior != null and not layer._busy, 60 * 20), "inside")
	layer.set_editing(true)
	main.go_back()
	assert_false(layer.editing, "Back closes the editor first")
	assert_eq(main.state, &"home", "and stays inside")
	main.go_back()
	assert_true(await wait_until(func() -> bool: return layer.phase == &"street" and not layer._busy, 60 * 30), "the second Back leaves")
	assert_eq(main.state, &"play", "play")
	main.queue_free()
	return true


## Every listing found in the running game (its own kit, building pack included) has its door on
## a wall the city draws and the spot to stand on open ground (G-2480).
func test_every_listing_resolves_in_the_running_city() -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	main = MAIN.instantiate()
	root.add_child(main)
	assert_true(await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES), "title")
	main.play()
	layer = main.homes
	assert_true(await wait_until(func() -> bool: return layer != null and layer.ready_to_use and main.world.streamer.kit != null, 60 * 30), "ready")
	var kit := main.world.streamer.kit
	for l in layer.data.listings.listings:
		var s: HomeSite = await layer.resolve_now(l.id)
		assert_true(s != null, "%s is found" % l.id)
		if s == null:
			continue
		var a := HomeSiteAudit.audit(l, kit)
		assert_true(a.problems().is_empty(), "%s: %s" % [l.id, "; ".join(a.problems())])
		assert_true(s.door.distance_to(a.door) < 0.01, "%s: the game's door is the audited one" % l.id)
	main.queue_free()
	return true


## The family home the game starts in (G-2500; owner, 12 Dec 2026: "make the starting home a
## walk-in room"), through the real main scene: GO INSIDE at the content's Home is tapped like a
## finger would, the door opens, the player walks in through the fade, the room is the furnished
## starting home with its clocks showing the game's time and its calendar the game's date, FURNISH
## lists the new pieces and moves one, and LEAVE comes back out at the door.
func test_the_starting_home_is_a_room_you_walk_into() -> bool:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	main = MAIN.instantiate()
	root.add_child(main)
	assert_true(await wait_until(func() -> bool: return main.state == &"title", LOAD_FRAMES), "title")
	main.play()
	layer = main.homes
	var missions := main.find_child("MissionsLayer", false, false) as MissionsLayer
	var place := missions.session.content.place("home")
	var spot := Vector2(float(place["x"]), float(place["z"]))
	main.rig.place(WorldOrigin.to_scene(spot, 0.3), 0.0)
	main.world.look_at_world(spot, 0.0)
	assert_true(await main.world.wait_ready_around(spot, 60.0), "the streets round the Home are in")
	main.rig.place(WorldOrigin.to_scene(spot, 0.3), 0.0)
	assert_true(await wait_until(func() -> bool: return layer.ready_to_use and layer.sites.has("home"), 60 * 30), "the starting home's building is found")
	assert_true(layer.state.owns("home"), "owned from the start")
	var s := layer.sites["home"]
	assert_true(await wait_until(func() -> bool: return missions.hud.inside_button.is_visible_in_tree() and layer.views.has("home"), 60 * 10), "GO INSIDE shows and the door is drawn")
	var view := layer.views["home"]
	assert_false((view.get_node("Board") as Node3D).visible, "no sale board on the family home")
	assert_eq(main.rig.controls.action_context.label(), "", "no ENTER button beside GO INSIDE")
	GameLoop.clock.hour = 15.0 + 20.0 / 60.0
	var darkest := [0.0]
	var door_open := [0.0]
	await _tap(missions.hud.inside_button)
	assert_false(missions.hud.dialog.visible, "no dialog")
	assert_true(layer.phase == &"entering" or layer.phase == &"inside", "walking in (%s)" % layer.phase)
	assert_true(await wait_until(func() -> bool:
		darkest[0] = maxf(float(darkest[0]), layer._fade.modulate.a)
		door_open[0] = maxf(float(door_open[0]), view.door_open_amount())
		return layer.interior != null and not layer._busy and layer.interior.walker.arrived(), 60 * 30), "inside")
	assert_true(float(door_open[0]) > 0.3, "the street door swung open (%.2f)" % float(door_open[0]))
	assert_true(float(darkest[0]) > 0.99, "the screen faded on the way in")
	assert_eq(main.state, &"home", "the home state")
	assert_false(main.world.visible, "the street is put away")
	assert_eq(_street_drawn().size(), 0, "no chunk of the street drawn around the room")
	var inside := layer.interior
	assert_eq(inside.room.width, 9, "the old house's room")
	assert_eq(inside.home.items.size(), layer.data.homes.furnishing("starter").size(), "furnished")
	assert_true((inside.get_node("Kolam") as MeshInstance3D).visible, "the kolam at the door")
	# The clocks: the wall clock and the alarm clock, hands drawn for the game's time.
	assert_eq(inside.clock_count(), 2, "two clocks")
	var hands := inside.get_node("ClockHands") as MeshInstance3D
	assert_true(hands.mesh != null, "their hands are drawn")
	assert_eq(inside.hands_minute, ClockHands.minute_of(GameLoop.clock.hour), "showing the game's minute (%s)" % GameLoop.clock.text())
	var mesh_before := hands.mesh
	GameLoop.clock.hour = 9.5
	await wait_frames(40)
	assert_eq(inside.hands_minute, 9 * 60 + 30, "set to 09:30, the hands follow")
	assert_true(hands.mesh != mesh_before, "redrawn")
	var a := ClockHands.angles(GameLoop.clock.hour)
	assert_near(a.y, PI, 0.03, "the minute hand at six")
	# The calendar shows the game's date.
	var date := layer.date_now()
	var label := inside.get_node("Calendars").get_child(0) as Label3D
	assert_true(label.text.begins_with("%d\n" % date.x), "the calendar's pad shows the day (%s)" % label.text.replace("\n", " / "))
	# The TV switches on.
	assert_true(inside.has_tv(), "a TV")
	await wait_frames(4)
	var tv := layer.hud.find_child("Action_TV_ON", true, false) as Button
	assert_true(tv != null, "a TV ON button")
	await _tap(tv)
	assert_true(inside.tv_on, "the TV is on")
	# FURNISH lists the new pieces in their tabs; a tap moves a piece for free.
	await _tap(_home_button("Action_FURNISH"))
	assert_true(layer.editing, "the editor")
	for spec: Array in [["Bedroom", "alarm"], ["Bedroom", "almirah"], ["Bedroom", "petti"], ["Living", "curtain"], ["Living", "radio"], ["Living", "easychair"], ["Pooja and decor", "poojaframes"], ["Utility and outdoor", "doormat"]]:
		await _tap(layer.hud.find_child("Tab_%s" % spec[0], true, false) as Button)
		assert_true(layer.hud.find_child("Item_%s" % spec[1], true, false) != null, "%s lists %s" % [spec[0], spec[1]])
	var money := missions.session.runner.balance()
	var mat: PlacedProp = null
	for it in inside.home.items:
		if it.k == "easychair":
			mat = it
	layer._on_floor_tapped(Vector2(float(mat.x) + 0.5, float(mat.z) + 0.5))
	assert_true(layer.selected == mat, "a tap selects the easy chair")
	layer._on_floor_tapped(Vector2(4.5, 4.5))
	assert_eq([mat.x, mat.z], [4, 4], "a tap on an empty spot moves it there")
	assert_eq(missions.session.runner.balance(), money, "for free")
	layer.remove_selected()
	assert_eq(missions.session.runner.balance(), money, "removing a piece the home came with pays nothing")
	await _tap(_home_button("Done"))
	# Out through the door.
	await _tap(_home_button("Leave"))
	assert_true(await wait_until(func() -> bool: return layer.phase == &"street" and not layer._busy, 60 * 30), "back outside")
	assert_eq(main.state, &"play", "play")
	assert_true(WorldOrigin.to_world(main.rig.body.global_position).distance_to(s.stand) < 1.0, "at the Home's door")
	# The view is on the street, not in the building behind the player (G-2503).
	await wait_physics_frames(30)
	var cam_at := WorldOrigin.to_world(main.rig.camera.camera.global_position)
	assert_true((cam_at - s.door).dot(s.normal) > 0.5, "the camera is on the street side of the door (%.2f m out)" % (cam_at - s.door).dot(s.normal))
	var saved := HomeState.from_save(SaveStore.new().read().section(HomeState.SAVE_KEY), layer.data)
	assert_eq(saved.get_home("home").items.size(), layer.data.homes.furnishing("starter").size() - 1, "the change is saved")
	main.queue_free()
	return true
