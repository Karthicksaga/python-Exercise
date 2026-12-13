extends TestCase
## Nobody walks inside what is drawn solid (owner, 11 Dec 2026: "still in some places I'm able to walk
## inside the building, inside the platform"): the player's own body, with the stick held, against
## the stations' platforms from outside, the street places' walls and the packed buildings' walls.
## The whole map's placement is `tests/tools/world_collision_audit.gd`.

const DT := 1.0 / 60.0
const STATIONS: Array[String] = ["Park", "Chetpet", "Mambalam", "Guindy", "Tambaram"]
const ExtraSolids := preload("res://src/places/extra_solids.gd")
const PackWalls := preload("res://src/game_engine/city/pack_walls.gd")

var holder: Node3D
var body: PlayerController


func before_each() -> void:
	holder = Node3D.new()
	root.add_child(holder)
	HandlingRig.ground(holder, 600.0)
	body = PlayerController.new()
	body.figure = HumanFigure.new()
	body.add_child(body.figure)
	body.set_physics_process(false)
	holder.add_child(body)



func _walk_to(goal: Vector3, frames: int, sprint: bool) -> void:
	for i in frames:
		var d := Vector2(goal.x - body.global_position.x, goal.z - body.global_position.z)
		if d.length() < 0.2:
			return
		d = d.normalized()
		body.step(PlayerInput.make(Vector2(d.x, -d.y), 0.0, false, sprint), DT)


func _solid(faces: PackedVector3Array, at: Vector3) -> void:
	var solid := StaticBody3D.new()
	solid.collision_layer = PlayerController.LAYER_WORLD
	solid.position = at
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	solid.add_child(cs)
	holder.add_child(solid)


## Round each platform, both sides of its deck and both sides of its ramps: the walker ends up
## outside it or on top of it, never in it.
func test_nobody_walks_into_a_platform() -> bool:
	var mats := RailMaterials.create()
	var half := RailRules.PLATFORM_LENGTH / 2.0
	var tried := 0
	for p in StationLayout.platforms(RailNetwork.load_file()):
		if p.elevated() or not STATIONS.has(p.station.name):
			continue
		var halves: Array[float] = []
		for sv in p.services:
			halves.append(90.0)
		for child in holder.get_children():
			if child is StaticBody3D and child.name.begins_with("P_"):
				child.free()
		var built := StationView.build(p, 0, mats.station, mats.station_cut, halves)
		var c := p.line.path.at(p.stop.s).point()
		_solid(built.faces, Vector3.ZERO)
		holder.get_child(holder.get_child_count() - 1).name = "P_%d" % tried
		await wait_physics_frames(1)
		await wait_physics_frames(1)
		var lo := minf(p.near, p.far)
		var hi := maxf(p.near, p.far)
		for u: float in [-half - 4.0, -half - 1.5, -30.0, 0.0, 41.0, half + 1.5, half + 4.0]:
			for from: float in [lo - 1.6, hi + 1.6]:
				for sprint: bool in [false, true]:
					var a := p.world(u, from) - c
					var b := p.world(u, p.middle()) - c
					body.respawn(Vector3(a.x, 0.0, a.y), 0.0)
					_walk_to(Vector3(b.x, 0.0, b.y), 70, sprint)
					tried += 1
					var at := p.line.path.project_near(Vector2(body.global_position.x, body.global_position.z) + c, 60.0)
					var along := at.s - p.stop.s
					var in_deck := at.lateral > lo + 0.1 and at.lateral < hi - 0.1 and absf(along) < half + 5.0
					var floor_y := RailRules.PLATFORM_HEIGHT * clampf((half + 6.0 - absf(along)) / 6.0, 0.0, 1.0)
					assert_false(in_deck and body.global_position.y < floor_y - 0.3, "%s %s: inside the platform at u %.1f (from %.1f), y %.2f" % [p.station.name, p.key, along, from, body.global_position.y])
	assert_true(tried > 100, "walked at the platforms from %d places" % tried)
	return true


## The walls the place models draw and their own boxes left out stop the player.
func test_the_places_walls_stop_the_player() -> bool:
	var catalog := PlaceCatalog.load_files()
	var models := PlaceModels.new()
	var tried := 0
	for id: String in ["bus_stand", "bus_terminus", "market_shed", "park"]:
		var kind: PlaceCatalog.Kind = catalog.kinds[id]
		var loaded := models.load_now(kind)
		assert_eq(loaded.error, "", id)
		var extra := ExtraSolids.for_place(kind.model)
		assert_true(extra.size() > 5, "%s: %d extra boxes" % [id, extra.size()])
		assert_true(loaded.boxes.size() >= extra.size(), "%s: they are in its body" % id)
		var node := models.instance(kind)
		holder.add_child(node)
		await wait_physics_frames(1)
		await wait_physics_frames(1)
		for k in mini(extra.size(), 12):
			var box := extra[k]
			var thin_x := box.size.x < box.size.z
			var dir := Vector3.RIGHT if thin_x else Vector3.BACK
			var centre := Vector3(box.get_center().x, 0.0, box.get_center().z)
			body.respawn(centre - dir * 2.2 + Vector3(0, 0.2, 0), 0.0)
			_walk_to(centre + dir * 1.0, 60, true)
			tried += 1
			var pos := body.global_position
			assert_false(box.grow(-0.02).has_point(Vector3(pos.x, box.get_center().y, pos.z)), "%s: inside box %d" % [id, k])
		node.free()
	assert_true(tried > 20, "%d walls tried" % tried)
	return true


## A packed building's wall collider stands where the model's walls are drawn: no low face of its
## near look is outside it (the player would sink into the wall).
func test_packed_buildings_are_solid_where_they_are_drawn() -> bool:
	var pack := BuildingPack.load_pack(false)
	var record: Dictionary = (load("res://src/game_world/boot_pack.gd") as GDScript).call(&"read_record", BuildingPack.BAKED_PATH)
	assert_false(record.is_empty(), "baked meshes")
	var lods: Array = record["lod0"]
	for i in pack.asset_ids.size():
		var outline := PackWalls.outline(pack.asset_ids[i])
		assert_true(outline.size() >= 3, "%s has an outline" % pack.asset_ids[i])
		var arrays: Array = lods[i]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var worst := 0.0
		for v in verts:
			if v.y < 0.25 or v.y > 1.8:
				continue
			var q := Vector2(v.x, v.z)
			if Geometry2D.is_point_in_polygon(q, outline):
				continue
			for k in outline.size():
				var d := Geometry2D.get_closest_point_to_segment(q, outline[k], outline[(k + 1) % outline.size()]).distance_to(q)
				if k == 0 or d < worst:
					worst = maxf(0.0, d) if k == 0 else minf(worst, d)
			if worst > 0.1:
				break
		assert_true(worst <= 0.1, "%s: a wall %.2f m outside its collider" % [pack.asset_ids[i], worst])
	return true
