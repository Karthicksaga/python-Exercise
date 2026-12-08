extends SceneTree
## Railway screenshots and measurements (G-320…G-334). Needs a display for pictures: run under xvfb
## with the Compatibility renderer (the headless renderer draws nothing; headless still measures
## the main thread):
##
##     xvfb-run -a -s "-screen 0 1830x824x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/rail_shots.gd -- --start=play --shot=platform --out=/tmp/shots
##
## Shots: platform (a train standing at Chennai Egmore), cab (driving away from Egmore), ride
## (inside a coach), crossing (the level crossing near Park with a train coming), mrts (an MRTS
## platform on the viaduct), measure (draw calls and main-thread ms at Egmore with the railway on
## and off; `--at=guindy` measures at Guindy instead, where the Metro, the suburban line and the
## MRTS meet). Rail extras (G-460…G-468): metro (a Metro train at Guindy on the viaduct),
## metro_ground (the Blue Line's viaduct from the street at Meenambakkam), far (a train at Ponneri,
## beyond the old map), map (the full map with the rail lines round Guindy), map_low (the same on
## Low), minimap (the HUD at Guindy with the rail lines on the corner map).
## Stations in the prototype's look (G-560…G-565): station (Egmore at the morning rush: along the
## island towards the foot-over-bridge, the departure board up close, the benches with seated and
## talking people, the FOB's deck; Kodambakkam's booking office and FOB from the street; the riding
## panel's next stop and arrival), with each picture's draw calls and primitives in the log.
## Walkable stations (G-880…G-882): walkable (Tambaram's one shared FOB with both platforms' stairs,
## Guindy's second stair through its shelter, an island stair's closed base, the MRTS stairs at Light
## House and Indira Nagar with their railings, and people on Egmore's stair at the rush).
## Pictures go to `--out` (a scratch folder, never the repository).

const MAIN := "res://src/app/main.tscn"

var main: Node
var out_dir := "user://rail_shots"
var measure_at := "egmore"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shot := "platform"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--at="):
			measure_at = arg.trim_prefix("--at=")
		elif arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 240:
		if main.get("state") == &"play":
			break
		# The title menu waits for a press: start playing, as the scene tests do.
		if main.get("state") == &"title":
			main.call("play")
		if main.get("state") == &"failed":
			print("[rail_shots] loading failed")
			quit(1)
			return
		await physics_frame
	print("[rail_shots] play after loading")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hour="):
			# Stop the clock at an hour (night shots: 21).
			var clock: Object = root.get_node("/root/GameLoop").get("clock")
			clock.set("hours_per_second", 0.0)
			clock.set("hour", float(arg.trim_prefix("--hour=")))
	match shot:
		"ohe":
			await _ohe()
		"ohe_cost":
			await _ohe_cost()
		"platform":
			await _platform()
		"cab":
			await _cab()
		"ride":
			await _ride()
		"crossing":
			await _crossing()
		"mrts":
			await _mrts()
		"measure":
			await _measure()
		"metro":
			await _metro()
		"metro_ground":
			await _metro_ground()
		"far":
			await _far()
		"map":
			await _map(false)
		"map_low":
			await _map(true)
		"minimap":
			await _minimap()
		"station":
			await _station()
		"walkable":
			await _walkable()
	quit(0)


func _railway() -> Object:
	return main.get("railway")


func _network() -> Object:
	return _railway().get("network")


func _line(id: String) -> Object:
	return _network().call("line", id)


func _stop_index(line: Object, name: String) -> int:
	var stops: Array = line.get("stops")
	for i in stops.size():
		if (stops[i] as Object).get("name") == name:
			return i
	return -1


## Puts the player at a world point (feet height y) facing yaw; waits in game time for the ground.
func _teleport(p: Vector2, y: float, yaw: float) -> void:
	var rig: Object = main.get("rig")
	var origin: Object = root.get_node("/root/WorldOrigin")
	origin.call("recentre", p.x, p.y)
	var feet: Vector3 = origin.call("to_scene", p, y)
	rig.call("place", feet, yaw)
	var world: Object = main.get("world")
	await world.call("wait_ready_around", p, -1.0, 60 * 60)
	# The platforms build on worker threads too: wait for them, then stand on the deck again.
	var stations: Object = _railway().get("stations_view")
	for i in 60 * 30:
		if int(stations.call("shown")) > 0:
			break
		await physics_frame
	for i in 10:
		await physics_frame
	rig.call("place", origin.call("to_scene", p, y), yaw)
	for i in 30:
		await physics_frame


## Advances the railway clock so a train of `line` stands at stop `index` `extra` seconds after arriving.
func _train_standing(line: Object, index: int, extra: float) -> void:
	var rail := _railway()
	var clock: float = rail.get("clock")
	var wait: float = line.call("next_arrival", index, clock)
	if wait > 0.0:
		rail.call("advance", wait + extra)


func _save(name: String) -> void:
	for i in 12:
		await process_frame
	var image := root.get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	image.save_png(path)
	print("[rail_shots] %s (%dx%d) draws %d prims %d" % [path, image.get_width(), image.get_height(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _platform_spot(line: Object, index: int, u: float) -> Array:
	var stops: Array = line.get("stops")
	var stop: Object = stops[index]
	var path: Object = line.get("path")
	var s: float = stop.get("s")
	var side: int = stop.get("side")
	var offset: float = RailRules.PLATFORM_EDGE + float(stop.get("width")) * 0.5
	var p: Vector2 = path.call("beside", s + u, float(side) * offset)
	var pose: Object = path.call("at", s + u)
	var base: float = line.call("height_at", s)
	return [p, base + RailRules.PLATFORM_HEIGHT + 0.05, float(pose.get("yaw"))]


func _platform() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Chennai Egmore")
	var spot := _platform_spot(line, i, 34.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 6.0)
	for k in 90:
		await physics_frame
	var rig: Object = main.get("rig")
	var cam: Object = rig.get("camera")
	cam.set("yaw", float(spot[2]) + PI - 0.35)
	cam.set("pitch", 0.12)
	await _save("platform_egmore")
	print("[rail_shots] snapshot %s" % str(_railway().call("snapshot")))


func _cab() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Chennai Egmore")
	var front: float = 45.0
	var spot := _platform_spot(line, i, front - 4.0)
	await _teleport(spot[0], spot[1], float(spot[2]))
	_train_standing(line, i, 4.0)
	for k in 30:
		await physics_frame
	var ok: bool = _railway().call("take_cab")
	print("[rail_shots] take_cab %s" % ok)
	var cab: Object = _railway().get("cab")
	# A finger on the vigilance handle (G-454) while driving; let go for the warning picture.
	var handle: Object = (_railway().get("hud") as Object).get("handle")
	for k in 60 * 10:
		await physics_frame
	# Pressed once the HUD has settled (a hidden HUD lets go of the handle).
	handle.call("press", true)
	cab.call("set_notch", 7)
	for k in 60 * 12:
		await physics_frame
	await _save("cab_driving")
	print("[rail_shots] cab v %.1f m/s s %.0f score %s" % [float(cab.get("v")), float(cab.get("s")), cab.get("score")])
	handle.call("press", false)
	for k in 60 * 9:
		await physics_frame
	await _save("cab_warning")
	print("[rail_shots] cab warning %s tripped %s" % [cab.get("warning"), cab.get("tripped")])


func _ride() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Chennai Egmore")
	var spot := _platform_spot(line, i, 0.0)
	await _teleport(spot[0], spot[1], float(spot[2]))
	_train_standing(line, i, 4.0)
	for k in 30:
		await physics_frame
	var ok: bool = _railway().call("board")
	print("[rail_shots] board %s %s" % [ok, _railway().get("last_message")])
	for k in 60 * 6:
		await physics_frame
	_railway().call("advance", 24.0)
	for k in 60 * 8:
		await physics_frame
	await _save("ride_inside")
	_railway().call("toggle_view")
	await _save("ride_outside")


func _crossing() -> void:
	var net := _network()
	var crossings: Array = net.get("crossings")
	var c: Object = null
	for x: Object in crossings:
		if not (x.get("lines") as Dictionary).is_empty():
			c = x
	var yaw: float = c.get("yaw")
	var p := Vector2(float(c.get("x")), float(c.get("z")))
	# Stand on the road 14 m from the track, looking at the crossing.
	var road := Vector2(cos(yaw), -sin(yaw))
	await _teleport(p + road * 16.0, 0.05, atan2(road.x, road.y))
	var lines: Dictionary = c.get("lines")
	var id: String = lines.keys()[0]
	var line := _line(id)
	var at: float = lines[id]
	# Advance so the next train's front is ~150 m from the road.
	var rail := _railway()
	for k in 2000:
		var trains: Array = line.call("trains", float(rail.get("clock")))
		var close := false
		for t: Object in trains:
			var s: float = (t.get("state") as Object).get("s")
			if s < at - 120.0 and s > at - 260.0:
				close = true
		if close:
			break
		rail.call("advance", 2.0)
	for k in 60 * 6:
		await physics_frame
	var rig: Object = main.get("rig")
	var cam: Object = rig.get("camera")
	cam.set("yaw", atan2(road.x, road.y) + 0.35)
	cam.set("pitch", 0.15)
	await _save("level_crossing")
	print("[rail_shots] crossing amounts %s" % str(rail.get("crossing_amounts")))


func _mrts() -> void:
	var line := _line("mrts-beach-mount")
	var i := _stop_index(line, "Light House")
	var spot := _platform_spot(line, i, 30.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 6.0)
	for k in 90:
		await physics_frame
	await _save("mrts_platform")


## Draw calls and main-thread time near Egmore with a train standing, railway on and then off.
func _metro() -> void:
	var line := _line("metro-blue-north")
	var i := _stop_index(line, "Guindy Metro")
	var spot := _platform_spot(line, i, 30.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 4.0)
	for k in 90:
		await physics_frame
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", float(spot[2]) + PI - 0.4)
	cam.set("pitch", 0.1)
	await _save("metro_guindy_platform")
	print("[rail_shots] snapshot %s" % str(_railway().call("snapshot")))


func _metro_ground() -> void:
	var line := _line("metro-blue-north")
	var i := _stop_index(line, "Meenambakkam")
	var path: Object = line.get("path")
	var stops: Array = line.get("stops")
	var s: float = float((stops[i] as Object).get("s")) + 160.0
	var pose: Object = path.call("at", s)
	var p: Vector2 = path.call("beside", s, 28.0)
	await _teleport(p, 0.05, float(pose.get("yaw")) - PI / 2.0)
	_train_standing(line, i, 26.0)
	for k in 120:
		await physics_frame
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", float(pose.get("yaw")) - PI / 2.0 - 0.6)
	cam.set("pitch", 0.32)
	await _save("metro_viaduct_street")


func _far() -> void:
	var line := _line("central-sullurpeta")
	var i := _stop_index(line, "Ponneri")
	var spot := _platform_spot(line, i, 34.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 6.0)
	for k in 90:
		await physics_frame
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", float(spot[2]) + PI - 0.35)
	cam.set("pitch", 0.12)
	await _save("far_ponneri_platform")


func _guindy() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Guindy")
	var spot := _platform_spot(line, i, 0.0)
	await _teleport(spot[0], spot[1], float(spot[2]))


func _map(low: bool) -> void:
	if low:
		QualitySettings.shared().set_preset(QualitySettings.LOW)
	await _guindy()
	var layer: Node = main.find_child("MissionsLayer", false, false)
	layer.call("open_map")
	var map: Object = layer.get("full_map")
	var mr: MapRail = map.get("rail")
	print("[rail_shots] map rail: %d segments, %d stations, drawn %s" % [mr.segment_count() if mr != null else -1, mr.station_points.size() if mr != null else -1, map.call("rail_drawn")])
	map.call("set_zoom", 2)
	for k in 30:
		await process_frame
	await _save("full_map_rail_low" if low else "full_map_rail")
	map.call("set_zoom", 1)
	await _save("full_map_rail_zoom1_low" if low else "full_map_rail_zoom1")
	layer.call("close_map")


func _minimap() -> void:
	await _guindy()
	for k in 60:
		await physics_frame
	await _save("minimap_rail_guindy")


## The drawn platform of `station` on `line_id`, or null. (The railway and the camera are reached by
## name, never by class: a class that uses an autoload does not compile in a SceneTree script.)
func _layout(station: String, line_id: String) -> StationLayout.Platform:
	var list: Array[StationLayout.Platform] = []
	list.assign(_railway().get("platforms") as Array)
	for p in list:
		if p.station.name == station and (p.line.id == line_id or line_id == ""):
			return p
	for p in list:
		if p.station.name == station:
			return p
	return null


## Puts the player at platform-frame (u, w) of `p`, `y` above the rail top, looking along world
## direction `look` (platform frame: x along, y across), the camera `reach` behind and `pitch` down.
func _stand(p: StationLayout.Platform, u: float, w: float, y: float, look: Vector2, reach: float, pitch: float) -> void:
	# A window that loses focus on a shared desktop sends the game back to its menu: play again.
	if main.get("state") != &"play":
		main.call("play")
	var at := p.world(u, w)
	var ahead := p.world(u + look.x, w + look.y) - at
	var yaw := atan2(-ahead.x, -ahead.y)
	await _teleport(at, p.base() + y, yaw)
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", yaw)
	cam.set("pitch", pitch)
	cam.set("reach", reach)
	for k in 20:
		await physics_frame


func _station() -> void:
	# The morning rush (autoloads are not known when a SceneTree script compiles: by node).
	((root.get_node("/root/GameLoop") as Object).get("clock") as Object).set("hour", 8.4)
	var rail := _railway()
	var view: Object = rail.get("stations_view")
	var line := _line("beach-tambaram")
	var egmore := _layout("Chennai Egmore", "beach-tambaram")
	if egmore == null:
		print("[rail_shots] no Egmore platform")
		return
	var mid := egmore.middle()
	var top := RailRules.PLATFORM_HEIGHT + 0.05
	rail.set("money_of", func() -> int: return 100)
	# Along the island towards the FOB stair, with a train due (the player's view, with the HUD).
	await _stand(egmore, 12.0, mid - 1.0, top, Vector2(-1, 0), 6.0, 0.12)
	for k in 120:
		await physics_frame
	await _save("station_egmore_along")
	print("[rail_shots] station stats %s, sitters fitted in %d us" % [str(view.get("stats")), int(rail.get("sitters_usec"))])
	var i: int = view.call("nearest_shown", egmore.line.path.at(egmore.stop.s).point())
	print("[rail_shots] board:\n%s" % str(view.call("departure_text", i)))
	print("[rail_shots] HUD: %s" % _hud_text())
	# Details without the HUD, from a free camera: the island from above, the departure board,
	# the benches, a PF sign, the FOB from its deck.
	var side := 1.0 if egmore.services[0].inward > 0 else -1.0
	var lift := egmore.base()
	await _eye(egmore, Vector3(45.0, mid + side * 22.0, lift + 16.0), Vector3(-12.0, mid, lift + 2.0), "station_egmore_overview")
	await _eye(egmore, Vector3(0.0, mid + side * 4.2, lift + 3.1), Vector3(0.0, mid, lift + 3.65), "station_egmore_board")
	await _eye(egmore, Vector3(-3.0, mid - side * 4.2, lift + 3.1), Vector3(0.0, mid, lift + 3.65), "station_egmore_board_back")
	await _eye(egmore, Vector3(30.0, mid + side * 4.0, lift + 3.0), Vector3(14.0, mid, lift + 1.2), "station_egmore_benches")
	var edge0 := egmore.services[0]
	await _eye(egmore, Vector3(-3.0, edge0.edge + edge0.inward * 2.4, lift + 2.6), Vector3(-12.0, edge0.edge + edge0.inward * 1.0, lift + 3.75), "station_egmore_pf")
	await _eye(egmore, Vector3(egmore.fob_u + 22.0, egmore.fob_to + 10.0, lift + 12.0), Vector3(egmore.fob_u, (egmore.fob_from + egmore.fob_to) / 2.0, lift + 5.0), "station_egmore_fob")
	await _eye(egmore, Vector3(egmore.fob_u, egmore.fob_to - 3.0, lift + 9.0), Vector3(egmore.fob_u, egmore.fob_from, lift + 7.6), "station_egmore_fob_deck")
	var poses: Dictionary[String, int] = {"sit": 0, "talk": 0, "stand": 0}
	var crowds: Dictionary = rail.get("crowds")
	for key: Variant in crowds:
		for person: StationCrowd.Passenger in (crowds[key] as StationCrowd).people:
			var k := "sit" if person.pose == StationCrowd.SIT else ("talk" if person.pose == StationCrowd.TALK else "stand")
			poses[k] = poses[k] + 1
	print("[rail_shots] crowd poses %s" % str(poses))
	# The player up on the FOB's deck (it is solid), with the HUD.
	await _stand(egmore, egmore.fob_u, (egmore.fob_from + egmore.fob_to) / 2.0, StationLayout.FOB_HEIGHT + 0.05, Vector2(0, 1), 3.0, 0.05)
	var feet: Vector3 = ((main.get("rig") as Object).get("body") as Node3D).global_position
	print("[rail_shots] on the FOB deck: feet at %.2f m (deck %.2f)" % [feet.y, lift + StationLayout.FOB_HEIGHT])
	await _save("station_egmore_on_fob")
	# Kodambakkam's booking office, FOB and side platforms (fence) from above the street.
	var kod := _layout("Kodambakkam", "beach-tambaram")
	if kod != null:
		var f := float(kod.office_facing)
		await _stand(kod, 10.0, kod.middle(), top, Vector2(-1, 0), 6.0, 0.15)
		await _save("station_kodambakkam_platform")
		var kl := kod.base()
		await _eye(kod, Vector3(kod.office_u + 24.0, kod.office_w + f * 18.0, kl + 13.0), Vector3(kod.office_u, kod.office_w, kl + 2.0), "station_kodambakkam_office")
		await _eye(kod, Vector3(kod.office_u - 14.0, kod.office_w - f * 14.0, kl + 5.0), Vector3(kod.office_u, kod.office_w, kl + 2.5), "station_kodambakkam_office_front")
	# Riding out of Egmore: the panel's next stop and arrival.
	var stop_i := _stop_index(line, "Chennai Egmore")
	await _stand(egmore, 0.0, egmore.services[0].edge + egmore.services[0].inward * 1.5, top, Vector2(1, 0), 5.0, 0.15)
	_train_standing(line, stop_i, 4.0)
	for k in 30:
		await physics_frame
	print("[rail_shots] board %s %s" % [str(rail.call("board")), str(rail.get("last_message"))])
	for k in 60 * 6:
		await physics_frame
	rail.call("advance", 26.0)
	for k in 60 * 10:
		await physics_frame
	rail.call("toggle_view")
	await _save("station_ride_details")
	print("[rail_shots] ride HUD: %s | toast %s" % [_hud_text(), str(rail.get("last_message"))])


func _walkable() -> void:
	((root.get_node("/root/GameLoop") as Object).get("clock") as Object).set("hour", 8.4)
	var top := RailRules.PLATFORM_HEIGHT
	# Tambaram: one FOB for both side platforms; the second platform's stair up to it.
	var tam := _layout("Tambaram", "beach-tambaram")
	if tam != null:
		await _stand(tam, 0.0, tam.middle(), top + 0.05, Vector2(-1, 0), 6.0, 0.15)
		var l := tam.base()
		await _eye(tam, Vector3(tam.fob_u + 30.0, tam.fob_to + 16.0, l + 16.0), Vector3(tam.fob_u, (tam.fob_from + tam.fob_to) / 2.0, l + 4.0), "walk_tambaram_shared_fob")
		await _eye(tam, Vector3(tam.fob_u - 26.0, (tam.fob_from + tam.fob_to) / 2.0, l + 9.0), Vector3(tam.fob_u, (tam.fob_from + tam.fob_to) / 2.0, l + 6.0), "walk_tambaram_fob_side")
	# Guindy: the platform that shares the FOB, its stair through its shelter.
	var list: Array[StationLayout.Platform] = []
	list.assign(_railway().get("platforms") as Array)
	for q in list:
		if q.station.name == "Guindy" and q.shares_fob:
			await _stand(q, q.stair_foot() + q.stair_dir * 8.0, q.middle(), top + 0.05, Vector2(-q.stair_dir, 0), 6.0, 0.15)
			var gl := q.base()
			var sw := q.stair_across()
			await _eye(q, Vector3(q.stair_foot() + q.stair_dir * 10.0, q.middle() + 6.0 * signf(q.middle() - sw.x), gl + 5.0), Vector3(q.stair_foot() - q.stair_dir * 4.0, (sw.x + sw.y) / 2.0, gl + 3.0), "walk_guindy_shared_stair")
			await _save("walk_guindy_platform")
			break
	# Egmore: the island stair's closed base and people on the stair at the rush.
	var egm := _layout("Chennai Egmore", "beach-tambaram")
	if egm != null:
		await _stand(egm, egm.stair_foot() + 10.0, egm.middle() - 1.0, top + 0.05, Vector2(-1, 0), 5.0, 0.12)
		for k in 60 * 40:
			await physics_frame
		var el := egm.base()
		var sw := egm.stair_across()
		await _eye(egm, Vector3(egm.stair_foot() + 6.0, egm.middle() - 4.0, el + 2.2), Vector3(egm.stair_foot() - 4.0, (sw.x + sw.y) / 2.0, el + 2.0), "walk_egmore_stair_base")
		await _eye(egm, Vector3(egm.stair_foot() + 3.0, egm.middle() - 5.0, el + 6.0), Vector3(egm.stair_band().x, (sw.x + sw.y) / 2.0, el + 5.0), "walk_egmore_stair_people")
		await _save("walk_egmore_player")
	# The MRTS: Light House's stair from the street, Indira Nagar's island end stair.
	for name: String in ["Light House", "Indira Nagar"]:
		var m := _layout(name, "mrts-beach-mount")
		if m == null:
			continue
		var s := StationLayout.mrts_stair(m)
		await _stand(m, 0.0, m.middle(), top + 0.05, Vector2(-1, 0), 6.0, 0.15)
		var out := 8.0 * signf(s.w() - m.middle()) if absf(s.w() - m.middle()) > 0.5 else 9.0
		await _eye(m, Vector3((s.top_u + s.foot_u) / 2.0 + s.dir * 6.0, s.w() + out, 3.0), Vector3((s.top_u + s.foot_u) / 2.0, s.w(), m.base() * 0.5), "walk_%s_mrts_stair" % name.to_lower().replace(" ", "_"))
		await _eye(m, Vector3(s.landing_u() - s.dir * 9.0, m.middle() + 1.0, m.base() + top + 1.7), Vector3(s.landing_u() + s.dir * 2.0, s.w(), m.base() + top + 0.5), "walk_%s_mrts_landing" % name.to_lower().replace(" ", "_"))


## A picture from a free camera at platform-frame (u, w, height) `from` looking at `to`, the HUD
## hidden (a review picture of the station itself), then the player's camera back.
func _eye(p: StationLayout.Platform, from: Vector3, to: Vector3, name: String) -> void:
	var origin: Object = root.get_node("/root/WorldOrigin")
	var a: Vector3 = origin.call("to_scene", p.world(from.x, from.y), from.z)
	var b: Vector3 = origin.call("to_scene", p.world(to.x, to.y), to.z)
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.near = 0.05
	main.add_child(cam)
	cam.look_at_from_position(a, b, Vector3.UP)
	var before := root.get_viewport().get_camera_3d()
	cam.current = true
	var hidden: Array[CanvasLayer] = []
	for n in main.find_children("*", "CanvasLayer", true, false):
		var layer := n as CanvasLayer
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	for k in 20:
		await physics_frame
	await _save(name)
	for layer in hidden:
		layer.visible = true
	if before != null:
		before.current = true
	cam.queue_free()


## The railway panel's title, line and details.
func _hud_text() -> String:
	var hud: Object = _railway().get("hud")
	var out := PackedStringArray()
	for part: String in ["info_title", "info_line", "info_more"]:
		out.append(str((hud.get(part) as Label).text))
	return " | ".join(out)


func _measure() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Guindy" if measure_at == "guindy" else "Chennai Egmore")
	var spot := _platform_spot(line, i, 34.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 2.0)
	for k in 120:
		await physics_frame
	var rail := _railway()
	for pass_name: String in ["on", "off"]:
		if pass_name == "off":
			(rail as Node).process_mode = Node.PROCESS_MODE_DISABLED
			(rail as Node3D).visible = false
			for k in 30:
				await process_frame
		rail.call("reset_timing")
		var draws := 0
		var prims := 0
		var frames := 0
		var t0 := Time.get_ticks_usec()
		for k in 240:
			await process_frame
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			frames += 1
		var wall := (Time.get_ticks_usec() - t0) / 1000.0 / frames
		var timing: Dictionary = rail.get("timing")
		var steps := maxi(1, int(timing["steps"]))
		var fr := maxi(1, int(timing["frames"]))
		print("[rail_shots] measure %s: draws %.0f prims %.0f frame %.2f ms | railway physics %.3f ms/step (max %.3f) frame %.3f ms (max %.3f)" % [pass_name, float(draws) / frames, float(prims) / frames, wall, float(timing["physics_total"]) / steps / 1000.0, float(timing["physics_max"]) / 1000.0, float(timing["process_total"]) / fr / 1000.0, float(timing["process_max"]) / 1000.0])
		print("[rail_shots] parts (listen, crowds, crossings) µs per step: %s" % str(Vector3(rail.get("parts")) / steps))
	print("[rail_shots] snapshot %s parts %s" % [str(rail.call("snapshot")), str(rail.get("parts"))])


# --- the overhead line (G-1100..) ---------------------------------------------------------------------

## The player's camera looking `yaw`, `pitch`; one picture.
func _look(yaw: float, pitch: float, name: String) -> void:
	var cam: Object = (main.get("rig") as Object).get("camera")
	cam.set("yaw", yaw)
	cam.set("pitch", pitch)
	for k in 20:
		await physics_frame
	await _save(name)


var _free: Camera3D = null


func _to_scene(p: Vector2, y: float) -> Vector3:
	var origin: Object = root.get_node("/root/WorldOrigin")
	return origin.call("to_scene", p, y)


## A free camera (the player's stays where it is), looking from `eye` at `target` (scene space).
func _free_shot(eye: Vector3, target: Vector3, name: String) -> void:
	if _free == null:
		main.call(&"_set_controls", false)
		_free = Camera3D.new()
		_free.name = "OheShotCamera"
		var cam_obj: Object = (main.get("rig") as Object).get("camera")
		var source: Camera3D = cam_obj.get("camera")
		_free.far = source.far
		_free.near = 0.1
		_free.fov = 62.0
		(main.get("world") as Node).add_child(_free)
		_free.make_current()
	_free.global_position = eye
	_free.look_at(target, Vector3.UP)
	for k in 10:
		await process_frame
	await _save(name)


## A standing train under the wire at `stop_name` of `line_id`: the train seen from 45 m ahead of
## its head, three metres over the rails, and the first motor car's pantograph close up.
func _ohe_train(line_id: String, stop_name: String, tag: String, day: String) -> void:
	var line := _line(line_id)
	var i := _stop_index(line, stop_name)
	var spot := _platform_spot(line, i, 20.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 6.0)
	for k in 120:
		await physics_frame
	var rail := _railway()
	var stops: Array = line.get("stops")
	var stop_s: float = float((stops[i] as Object).get("s"))
	var best: Object = null
	var best_d := INF
	for t: Object in line.call("trains", float(rail.get("clock"))):
		var d := absf(float((t.get("state") as Object).get("s")) - stop_s)
		if d < best_d:
			best_d = d
			best = t
	var s: float = (best.get("state") as Object).get("s")
	var tv: Object = rail.get("trains_view")
	var models: Object = tv.get("models")
	var length: float = models.call("train_length", str(line.get("train_type")))
	var path: Object = line.get("path")
	var s_far := s + length / 2.0 + 45.0
	var base := float(line.call("height_at", s_far)) + RailGeometry.RAIL_TOP
	var eye_xz: Vector2 = path.call("beside", s_far, 2.5)
	var xf: Transform3D = tv.call("car_transform", line, s, 1)
	var pan := xf * Vector3(0.0, 5.0, 4.35)
	var multi: Dictionary = tv.get("_multi")
	for k: String in multi.keys():
		if k.ends_with(":pan"):
			var mm: MultiMesh = (multi[k] as MultiMeshInstance3D).multimesh
			print("[rail_shots] %s visible %d of %d, surfaces %d, car at %s, first at %s" % [k, mm.visible_instance_count, mm.instance_count, mm.mesh.get_surface_count(), str(xf.origin), str(mm.get_instance_transform(0).origin) if mm.visible_instance_count > 0 else "-"])
	await _free_shot(_to_scene(eye_xz, base + 3.0), pan, "ohe_%s_%s_front" % [tag, day])
	xf = tv.call("car_transform", line, s, 1)
	# From the side away from the platform canopy, and from above and ahead (over the wire).
	await _free_shot(xf * Vector3(-7.5, 3.6, -1.5), xf * Vector3(0.0, 5.0, 4.35), "ohe_%s_%s_pantograph" % [tag, day])
	xf = tv.call("car_transform", line, s, 1)
	await _free_shot(xf * Vector3(-3.0, 8.5, -11.0), xf * Vector3(0.0, 4.6, 4.35), "ohe_%s_%s_pantograph_above" % [tag, day])


## Standing trains under the wire (a ground line, the MRTS viaduct, the Metro) and a portal gantry
## over a multi-track stretch: day or night (`--hour=`).
func _ohe() -> void:
	var day := "day"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hour=") and (float(arg.trim_prefix("--hour=")) >= 19.0 or float(arg.trim_prefix("--hour=")) < 5.0):
			day = "night"
	await _ohe_train("beach-tambaram", "Guindy", "ground", day)
	if OS.get_cmdline_user_args().has("--only=ground"):
		return
	await _ohe_train("mrts-beach-mount", "Light House", "mrts", day)
	await _ohe_train("metro-blue-north", "Guindy Metro", "metro", day)
	# A portal gantry: the first mast of a main line with a track close on both sides.
	var index: RailIndex = _railway().get("index")
	var found := false
	for cell: Vector2i in index.pieces.keys():
		for item: Variant in index.pieces[cell] as Array:
			var piece := item as RailIndex.Piece
			if piece.kind == "elevated" or found:
				continue
			var left := RailGeometry._lefts(piece.points)
			for ms in RailGeometry.mast_stations(piece):
				var f := RailGeometry._frame(piece, left, ms)
				var blocked := true
				for cand: float in [3.0, 4.3]:
					for sgn: float in [1.0, -1.0]:
						if index.track_distance(f.at + f.left * cand * sgn) > 2.15:
							blocked = false
				if blocked and not found:
					found = true
					print("[rail_shots] portal at %s yaw %.2f" % [str(f.at), f.yaw])
					var back := Vector2(-sin(f.yaw), -cos(f.yaw))
					await _teleport(f.at - back * 35.0, 0.05, f.yaw)
					await _free_shot(_to_scene(f.at - back * 35.0, f.base + 3.0), _to_scene(f.at, f.base + 6.5), "ohe_portal_%s" % day)
					await _free_shot(_to_scene(f.at - back * 14.0 + f.left * 6.0, f.base + 2.2), _to_scene(f.at, f.base + 7.0), "ohe_portal_%s_near" % day)
	if not found:
		print("[rail_shots] no portal position found")


## Frame time and draw calls at Egmore with the overhead line off, Low (masts + one wire) and full.
func _ohe_cost() -> void:
	var line := _line("beach-tambaram")
	var i := _stop_index(line, "Chennai Egmore")
	var spot := _platform_spot(line, i, 34.0)
	await _teleport(spot[0], spot[1], float(spot[2]) + PI)
	_train_standing(line, i, 2.0)
	var view: Object = _railway().get("tracks_view")
	for mode: Array in [["off", false, false, 0.0], ["low", true, true, 220.0], ["high", true, false, 450.0]]:
		view.call("set_overhead", mode[1], mode[3], mode[2])
		for k in 240:
			await physics_frame
		var draws := 0
		var prims := 0
		var frames := 0
		var t0 := Time.get_ticks_usec()
		for k in 240:
			await process_frame
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			frames += 1
		var wall := (Time.get_ticks_usec() - t0) / 1000.0 / frames
		print("[rail_shots] ohe %s: draws %.1f prims %.0f frame %.2f ms; stats %s" % [mode[0], float(draws) / frames, float(prims) / frames, wall, str((view.get("stats") as Dictionary))])
