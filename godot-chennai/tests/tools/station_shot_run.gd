extends Node
## The body of `station_shot.gd`, loaded once the autoloads (WorldOrigin) exist.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _stats() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	var source: WorldSource = RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		get_tree().quit(1)
		return
	var city: CityWorld = (load(CITY_PATH) as PackedScene).instantiate()
	get_tree().root.add_child(city)
	await city.setup(source)
	var spawn_point: Vector2 = city.spawn["point"]
	var pts := PoliceStations.points(source)
	var list: Array[Vector2] = []
	for p in pts:
		list.append(p)
	var ref := spawn_point
	var at_arg := _arg("at", "")
	if at_arg != "":
		var parts := at_arg.split(",")
		ref = Vector2(float(parts[0]), float(parts[1]))
	list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(ref) < b.distance_to(ref))
	var station := list[int(_arg("station", "0")) if at_arg == "" else 0]
	var vp := _arg("view", "18,5").split(",")
	var street := _arg("street", "")
	var look := station
	var heading := 0.0
	if street != "":
		var sp := street.split(",")
		look = Vector2(float(sp[0]), float(sp[1]))
		heading = float(sp[2]) if sp.size() > 2 else float(city.nearest_road_point(look).get("heading", 0.0))
	city.look_at_world(look, heading, float(vp[0]), float(vp[1]))
	city.streamer.fill_now()
	await city.wait_ready_around(look)
	var content := GameContent.load_file()
	var stations := PoliceStationLayer.make(city, pts, content.police_rack)
	city.add_child(stations)
	await stations.prepare()
	var dressing := StreetDressingLayer.make(city)
	city.add_child(dressing)
	await dressing.prepare()
	if street == "":
		var site: PoliceStations.Site = null
		for id: int in stations.sites:
			if stations.sites[id].point == station:
				site = stations.sites[id]
		if site != null:
			var target := site.to_world(Vector3(0.0, 0.0, -site.depth * 0.5)) if site.kind == PoliceStations.COMPOUND else site.centre
			city.look_at_world(target, site.yaw + float(_arg("turn", "0")), float(vp[0]), float(vp[1]))
			print("station_shot site kind=%s point=%s centre=%s props=%d triangles=%d" % [site.kind, site.point, site.centre, site.prop_count(), stations.builts[site.id].body.triangle_count() if stations.builts.has(site.id) else -1])
	for i in 30:
		await get_tree().process_frame
	var with := _stats()
	var out := _arg("out", "")
	if out != "":
		get_tree().root.get_texture().get_image().save_png(out)
	for v: Node3D in stations.views.values():
		v.visible = false
	dressing.visible = false
	for i in 5:
		await get_tree().process_frame
	var without := _stats()
	print("station_shot station=%s draw_calls=%d primitives=%d | without layers draw_calls=%d primitives=%d | stations %s | dressing %s | %s" % [station, with.x, with.y, without.x, without.y, stations.stats, dressing.stats, out])
	get_tree().quit(0)
