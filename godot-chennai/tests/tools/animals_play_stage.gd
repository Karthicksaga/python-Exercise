extends Node
## The stage of `animals_play_shot.gd` (G-675).

var _main: Node
var _out: String = ""
var _frames: int = 150
var _camera: Camera3D


func shoot(main: Node, out_dir: String, kinds: Array, frames: int) -> void:
	_main = main
	_out = out_dir
	_frames = frames
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = 2000.0
	add_child(_camera)
	var places := main.get("places") as PlacesLayer
	var start := WorldOrigin.to_world((main.get("rig") as PlayerRig).body.global_position)
	for kind: String in kinds:
		var site := _nearest(places.catalog, kind, start)
		if site == null:
			print("[animals] no %s site" % kind)
			continue
		await _place(places, site)
	await _beach(places, start)


## The nearest site of a kind that shows the most of its animals (Marina first for the beach ones).
func _nearest(catalog: PlaceCatalog, kind: String, from: Vector2) -> PlaceCatalog.Site:
	var best: PlaceCatalog.Site = null
	var score := INF
	var rows: Array = PlaceAnimals.SPOTS.get(kind, [])
	for s in catalog.sites:
		if s.kind.id != kind:
			continue
		var missing := rows.size() - PlaceAnimals.spots(s.id, kind).size()
		var d := s.centre().distance_to(from) + float(missing) * 5000.0
		if d < score:
			score = d
			best = s
	return best


func _teleport(at: Vector2) -> void:
	var rig := _main.get("rig") as PlayerRig
	var world := _main.get("world") as CityWorld
	WorldOrigin.recentre(at.x, at.y)
	rig.place(WorldOrigin.to_scene(at, 0.5), 0.0)
	await world.wait_ready_around(at, -1.0, 60 * 90)
	rig.place(WorldOrigin.to_scene(at, 0.5), 0.0)
	for i in 30:
		await get_tree().physics_frame


func _point(site: PlaceCatalog.Site, x: float, deep: float, height: float) -> Vector3:
	var w := site.to_world(PlaceCatalog.local([x, deep, 0.0]))
	return WorldOrigin.to_scene(w, height)


func _place(places: PlacesLayer, site: PlaceCatalog.Site) -> void:
	var kind := site.kind.id
	await _teleport(site.to_world(PlaceCatalog.local([-4.0, -5.0, 0.0])))
	for i in 60 * 40:
		if places.views.has(site.id):
			break
		await get_tree().physics_frame
	if not places.views.has(site.id):
		print("[animals] %s #%d was not made" % [kind, site.id])
		return
	for i in 120:
		await get_tree().physics_frame
	var view := places.views[site.id]
	var holder := view.get_node_or_null("Animals") as Node3D
	if holder == null:
		print("[animals] %s #%d has no animals" % [kind, site.id])
		return
	var rows: Array = PlaceAnimals.spots(site.id, kind)
	if kind == "marina_fish_stalls":
		rows = PlaceAnimals.TRAYS[kind]
	var mid := Vector2.ZERO
	for r: Array in rows:
		mid += Vector2(float(r[1]), float(r[2]))
	mid /= float(maxi(rows.size(), 1))
	var floor_y := view.global_position.y
	var eye := _point(site, mid.x - 4.0, -6.5, floor_y + 3.2)
	var look := _point(site, mid.x, mid.y, floor_y + 0.4)
	print("[animals] %s #%d %s at %s" % [kind, site.id, site.area, site.centre()])
	await _view(kind, eye, look)
	await _compare(kind, [holder])
	if not rows.is_empty():
		var first: Array = rows[0]
		var x: float = first[1]
		var deep: float = first[2]
		var up: float = first[3]
		await _view(kind + "_close", _point(site, x - 1.8, deep - 2.2, floor_y + up + 1.4), _point(site, x, deep, floor_y + up + 0.3))
	var catch_spots: Array = PlaceAnimals.CATCH.get(kind, [])
	if not catch_spots.is_empty():
		var c: Array = catch_spots[0]
		var cx: float = c[0]
		var cd: float = c[1]
		await _view(kind + "_catch", _point(site, cx - 1.4, cd - 1.6, floor_y + 1.0), _point(site, cx + 0.15, cd + 0.3, floor_y + 0.1))
		await _view(kind + "_catch_low", _point(site, cx + 1.8, cd + 0.3, floor_y + 0.35), _point(site, cx + 0.15, cd + 0.3, floor_y + 0.1))


func _beach(places: PlacesLayer, start: Vector2) -> void:
	var animals := _main.get("animals") as BeachAnimals
	var site: PlaceCatalog.Site = null
	var score := INF
	for s in places.catalog.sites:
		if s.kind.ground == &"sand" and s.centre().distance_to(start) < score:
			score = s.centre().distance_to(start)
			site = s
	if site == null or animals == null:
		print("[animals] no beach")
		return
	await _teleport(site.to_world(PlaceCatalog.local([-4.0, -8.0, 0.0])))
	for i in 60 * 60:
		# A patch made here (earlier visits leave their counts in the stats).
		if int(animals.stats["patches"]) > 0 and animals.get_child_count() > 0:
			break
		await get_tree().physics_frame
	for i in 240:
		await get_tree().physics_frame
	print("[animals] beach stats %s" % animals.stats)
	var dogs: Array[Node3D] = []
	var horses: Array[Node3D] = []
	for child in animals.get_children():
		var body := child as Node3D
		if body == null:
			continue
		if body.get_node_or_null("Dog") != null:
			dogs.append(body)
		elif body.get_node_or_null("Horse") != null:
			horses.append(body)
	var here := (_main.get("rig") as PlayerRig).body.global_position
	var by_near := func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here)
	dogs.sort_custom(by_near)
	horses.sort_custom(by_near)
	var all: Array[Node3D] = []
	all.append_array(dogs)
	all.append_array(horses)
	for pair: Array in [["beach_dog", dogs], ["beach_pony", horses]]:
		var list: Array[Node3D] = pair[1]
		if list.is_empty():
			print("[animals] no %s" % pair[0])
			continue
		var body := list[0]
		var big: float = 2.4 if str(pair[0]) == "beach_pony" else 1.0
		for shot in 2:
			# From its left side, then a few seconds later from ahead (facing and gait).
			var heading := body.global_rotation.y
			var forward := Vector3(-sin(heading), 0.0, -cos(heading))
			var side := Vector3(-forward.z, 0.0, forward.x)
			var from := side * -2.6 * big if shot == 0 else forward * 3.0 * big + side * -0.8
			var mid := body.global_position + Vector3.UP * 0.45 * big
			await _view("%s_%d" % [pair[0], shot], mid + from + Vector3.UP * 0.6 * big, mid)
			print("[animals] %s feet y %.2f yaw %.0f" % [pair[0], body.global_position.y, rad_to_deg(heading)])
	if not all.is_empty():
		var mid := all[0].global_position
		_camera.look_at_from_position(mid + Vector3(9.0, 4.0, 9.0), mid)
		await _compare("beach_walkers", all)


func _view(name: String, eye: Vector3, look: Vector3) -> void:
	_camera.look_at_from_position(eye, look)
	_camera.make_current()
	for i in 20:
		await get_tree().process_frame
	var path := _out.path_join(name + ".png")
	get_viewport().get_texture().get_image().save_png(path)
	print("[animals] saved %s" % path)


## Draw calls, primitives and mean frame time with the nodes shown, then hidden, from the same view.
func _compare(name: String, nodes: Array) -> void:
	for pass_index in 2:
		var shown := pass_index == 1
		for n: Node3D in nodes:
			n.visible = shown
		for i in 20:
			await get_tree().process_frame
		var draws := 0.0
		var prims := 0.0
		var from := Time.get_ticks_usec()
		for i in _frames:
			await get_tree().process_frame
			draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var ms := float(Time.get_ticks_usec() - from) / 1000.0 / float(_frames)
		print("[animals] MEASURE %s animals=%s draws %.0f prims %.0f frame %.2f ms" % [name, "on" if shown else "off", draws / _frames, prims / _frames, ms])
