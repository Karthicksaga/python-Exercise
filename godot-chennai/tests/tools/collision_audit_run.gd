extends Node
## The work of `collision_audit.gd`, loaded once the autoloads exist. Not a test.

const CITY_PATH := "res://src/game_world/city/city_world.tscn"
## World metres: the start (as `test_npc_keep_out`), George Town's lanes (houses at the kerb),
## Mambalam (the station streets), T. Nagar's shopping street, Anna Salai (an arterial with medians).
const PLACES: Dictionary[String, Vector2] = {
	"start": Vector2(40, 60),
	"george_town": Vector2(8444.9, -2080.4),
	"mambalam": Vector2(1914.4, 5218.8),
	"t_nagar": Vector2(2543.0, 5160.0),
	"anna_salai": Vector2(4940.0, 2915.0),
}
var radius: float = 40.0
var places: PackedStringArray = PackedStringArray(["start", "george_town", "mambalam", "t_nagar", "anna_salai"])
var city: CityWorld
var dressing: StreetDressingLayer


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run() -> void:
	radius = float(_arg("radius", "40"))
	places = _arg("places", ",".join(places)).split(",")
	var mode := _arg("mode", "city")
	if mode == "body":
		await _body_mode()
	elif mode == "kits":
		await _kits_mode()
	else:
		await _city_mode()


# --- kits -------------------------------------------------------------------------------------

## Each place kit (tea kadais, temples, pens...) and each vehicle standing parked, alone, far apart:
## their drawings against their own colliders.
func _kits_mode() -> void:
	var holder := Node3D.new()
	get_tree().root.add_child(holder)
	var floor_body := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(plane)
	holder.add_child(floor_body)
	var catalog := PlaceCatalog.load_files()
	var models := PlaceModels.new()
	var i := 0
	var spots: Dictionary[String, Vector3] = {}
	var kind_ids: Array = catalog.kinds.keys()
	kind_ids.sort()
	for id: String in kind_ids:
		var kind := catalog.kinds[id]
		var l := models.load_now(kind)
		if l.mesh == null:
			print("[collide] kit %s: %s" % [id, l.error])
			continue
		var node := models.instance(kind)
		holder.add_child(node)
		node.global_position = Vector3(float(i % 10) * 90.0, 0.0, 3000.0 + floorf(float(i) / 10.0) * 90.0)
		spots["place:" + id] = node.global_position
		i += 1
	var vehicles: Array[Vehicle] = []
	for vid in VehicleCatalog.variant_ids():
		var v := Vehicle.create(vid, StringName("audit_%s" % vid))
		v.place(Vector3(float(i % 10) * 90.0, 0.0, 3000.0 + floorf(float(i) / 10.0) * 90.0), 0.0)
		holder.add_child(v)
		v.park()
		vehicles.append(v)
		spots["vehicle:" + String(vid)] = v.global_position
		i += 1
	await _wait(90)
	var cov := CollisionCoverage.new(holder.get_world_3d().direct_space_state, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	for label: String in spots:
		var at: Vector3 = spots[label]
		cov.centre = at
		cov.radius = 40.0
		for node in holder.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var c := mi.global_position
			if Vector2(c.x - at.x, c.z - at.z).length() > 30.0:
				continue
			cov.add_mesh(label, mi.mesh, mi.global_transform)
	for line in cov.report("[collide] kits"):
		print(line)
	holder.queue_free()


# --- city -------------------------------------------------------------------------------------

func _city_mode() -> void:
	var source := RegionalWorldSource.new()
	var err := source.open()
	if err != "":
		printerr(err)
		return
	var before := OS.get_cmdline_user_args().has("--before")
	# As before G-1450: the city's kit is made without the new colliders.
	ChunkBuilder.prop_colliders_default = not before
	city = (load(CITY_PATH) as PackedScene).instantiate() as CityWorld
	city.focus = PLACES[places[0]]
	get_tree().root.add_child(city)
	err = await city.setup(source)
	if err != "":
		printerr(err)
		return
	print("[collide] prop colliders %s" % city.streamer.kit.prop_colliders)
	dressing = StreetDressingLayer.make(city)
	dressing.collide = not before
	city.add_child(dressing)
	var totals := CollisionCoverage.new(city.get_world_3d().direct_space_state)
	for place in places:
		var at: Vector2 = PLACES[place]
		city.look_at_world(at, 0.0)
		var ok := await city.wait_ready_around(at, radius + 30.0, 60 * 600)
		await dressing.prepare()
		dressing._refresh(WorldOrigin.to_scene(at, 1.5))
		await _wait(10)
		print("[collide] place %s at %s ready=%s chunks=%d" % [place, at, ok, city.streamer.shown_cells().size()])
		var cov := CollisionCoverage.new(city.get_world_3d().direct_space_state)
		cov.centre = WorldOrigin.to_scene(at)
		cov.radius = radius
		var started := Time.get_ticks_msec()
		_sample_city(cov)
		_sample_dressing(cov)
		print("[collide] %s: %d samples in %d ms" % [place, cov.samples, Time.get_ticks_msec() - started])
		for line in cov.report("[collide] %s" % place):
			print(line)
		for label: String in cov.areas:
			var row := cov.areas[label]
			if row[2] + row[3] < 0.05:
				continue
			var list := cov.clusters(label, 1.5, 3)
			var where := PackedStringArray()
			for c: Array in list:
				var w := WorldOrigin.to_world(c[0] as Vector3)
				where.append("(%.1f, %.1f) x%d" % [w.x, w.y, int(c[1])])
			print("[collide] %s   %s at %s" % [place, label, ", ".join(where)])
			_merge(totals, cov, label)
		_pack_fit(place, at)
		_collider_stats(place, at)
		await _physics_cost(place, at)
	print("[collide] ===== all places")
	for line in totals.report("[collide] all"):
		print(line)
	city.queue_free()


func _merge(into: CollisionCoverage, cov: CollisionCoverage, label: String) -> void:
	var row := cov.areas[label]
	var have: PackedFloat64Array = into.areas.get(label, PackedFloat64Array([0.0, 0.0, 0.0, 0.0]))
	for i in 4:
		have[i] += row[i]
	into.areas[label] = have
	var d: PackedFloat32Array = into.depths.get(label, PackedFloat32Array())
	d.append_array(cov.depths[label])
	into.depths[label] = d


## Every drawn piece of the shown chunks near the place (and the fixed landmark and hospital nodes).
func _sample_city(cov: CollisionCoverage) -> void:
	for cell in city.streamer.shown_cells():
		var b := city.streamer.build_of(cell)
		if b == null or b.view == null or not b.view.is_inside_tree():
			continue
		var labeler := _labeler(b)
		for node in b.view.find_children("*", "GeometryInstance3D", true, false):
			var gi := node as GeometryInstance3D
			if not gi.is_visible_in_tree() or _far_from(gi, cov):
				continue
			var label := String(gi.name)
			if gi.get_parent() is TreeBatch or gi.get_parent() is BuildingPack.Batch:
				continue
			var mi := gi as MeshInstance3D
			if mi != null:
				if label in ["Ground", "Water", "Decks"]:
					continue
				cov.add_mesh(label, mi.mesh, mi.global_transform, labeler if label == "Objects" else Callable())
			var mmi := gi as MultiMeshInstance3D
			if mmi != null:
				cov.add_multimesh("pack:" + label if not label.begins_with("pack") else label, mmi)
		if b.tree_batch != null:
			_sample_trees(cov, b)
		for node in b.view.find_children("*", "Node3D", true, false):
			if node is BuildingPack.Batch:
				_sample_pack(cov, node as BuildingPack.Batch)
	for node in city.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		if _in_chunk(gi) or gi.is_ancestor_of(dressing) or dressing.is_ancestor_of(gi) or not gi.is_visible_in_tree() or _far_from(gi, cov):
			continue
		var label := "fixed:" + String(gi.get_parent().name)
		var mi := gi as MeshInstance3D
		if mi != null:
			cov.add_mesh(label, mi.mesh, mi.global_transform)
		var mmi := gi as MultiMeshInstance3D
		if mmi != null:
			cov.add_multimesh(label, mmi)


func _in_chunk(n: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != city:
		if String(p.name).begins_with("Chunk_"):
			return true
		p = p.get_parent()
	return false


func _far_from(gi: GeometryInstance3D, cov: CollisionCoverage) -> bool:
	var box := gi.global_transform * gi.get_aabb()
	var c := box.get_center()
	var half := Vector2(box.size.x, box.size.z).length() / 2.0
	return Vector2(c.x - cov.centre.x, c.z - cov.centre.z).length() > cov.radius + half


## The Blender pack's buildings from the batch's own transforms (a headless MultiMesh keeps none:
## the dummy renderer returns the identity for every instance), each at the look it has now.
func _sample_pack(cov: CollisionCoverage, batch: BuildingPack.Batch) -> void:
	for g in batch.groups:
		for i in g.xforms.size():
			var xf := batch.global_transform * g.xforms[i]
			if Vector2(xf.origin.x - cov.centre.x, xf.origin.z - cov.centre.z).length() > cov.radius + 25.0:
				continue
			var mmi := g.mmi0 if g.lod[i] == 0 else g.mmi1
			cov.add_mesh("pack:" + String(mmi.name), mmi.multimesh.mesh, xf)


## How the Blender pack's buildings sit on their outline's wall collider: for each band face (its
## middle), outward from the building's middle, the distance to the first collider inward (the
## drawn wall stands that far outside the collider: a body walks into the drawing) and outward (the
## collider stands that far in front of the drawn wall: an invisible wall). Per asset, area-weighted.
func _pack_fit(place: String, at: Vector2) -> void:
	var space := city.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = PhysicsLayers.WORLD
	ray.hit_from_inside = true
	ray.hit_back_faces = true
	var centre := WorldOrigin.to_scene(at)
	# asset -> [area, area fitting (both under 0.1 m), area drawn outside by > 0.3, area with an
	# invisible wall > 0.3 in front, area with no collider within 3 m either way, sum of inward gaps]
	var rows: Dictionary[String, PackedFloat64Array] = {}
	for cell in city.streamer.shown_cells():
		var b := city.streamer.build_of(cell)
		if b == null or b.view == null:
			continue
		for node in b.view.find_children("*", "Node3D", true, false):
			var batch := node as BuildingPack.Batch
			if batch == null:
				continue
			for g in batch.groups:
				for i in g.xforms.size():
					var xf := batch.global_transform * g.xforms[i]
					if Vector2(xf.origin.x - centre.x, xf.origin.z - centre.z).length() > radius + 25.0:
						continue
					var mmi := g.mmi0 if g.lod[i] == 0 else g.mmi1
					var asset := String(g.mmi0.name)
					if not rows.has(asset):
						rows[asset] = PackedFloat64Array([0, 0, 0, 0, 0, 0])
					var row := rows[asset]
					var faces := mmi.multimesh.mesh.get_faces()
					for t in range(0, faces.size() - 2, 3):
						var a := xf * faces[t]
						var bb := xf * faces[t + 1]
						var c := xf * faces[t + 2]
						var mid := (a + bb + c) / 3.0
						if mid.y - xf.origin.y < CollisionCoverage.BAND_LO or mid.y - xf.origin.y > CollisionCoverage.BAND_HI:
							continue
						var cr := (bb - a).cross(c - a)
						var area := cr.length() * 0.5
						if area < 1e-4 or absf(cr.normalized().y) > CollisionCoverage.STEEP:
							continue
						var out := Vector3(cr.x, 0.0, cr.z).normalized()
						if out.dot(Vector3(mid.x - xf.origin.x, 0.0, mid.z - xf.origin.z)) < 0.0:
							out = -out
						var gaps: Array[float] = []
						for dir: Vector3 in [-out, out]:
							ray.from = mid + dir * 0.02
							ray.to = mid + dir * 3.0
							var hit := space.intersect_ray(ray)
							gaps.append(INF if hit.is_empty() else mid.distance_to(hit["position"] as Vector3))
						var inward: float = gaps[0]
						var outward: float = gaps[1]
						row[0] += area
						if inward < 0.1 or outward < 0.1:
							row[1] += area
						elif inward < outward:
							if inward > 0.3:
								row[2] += area
							row[5] += area * minf(inward, 3.0)
						elif outward > 0.3 and outward < INF:
							row[3] += area
						if inward == INF and outward == INF:
							row[4] += area
					rows[asset] = row
	for asset: String in rows:
		var r := rows[asset]
		print("[collide] %s pack fit %-30s band %7.1f m2: on the collider %4.1f%%, drawn > 0.3 m outside it %4.1f%%, invisible wall > 0.3 m in front %4.1f%%, no collider within 3 m %4.1f%%" % [place, asset, r[0], 100.0 * r[1] / r[0], 100.0 * r[2] / r[0], 100.0 * r[3] / r[0], 100.0 * r[4] / r[0]])


## The street dressing is not sampled here (its MultiMesh transforms read back as the identity
## headless); `test_prop_hits.gd` drives into each kind instead.
func _sample_dressing(_cov: CollisionCoverage) -> void:
	pass


## The plants of a chunk at their nearest look: solid species (with a trunk collider) and soft ones.
func _sample_trees(cov: CollisionCoverage, b: ChunkBuilder.Build) -> void:
	var batch := b.tree_batch
	for g in batch.groups:
		if g.nodes.is_empty() or g.nodes[0].multimesh == null or g.nodes[0].multimesh.mesh == null:
			continue
		var solid := TreeSpecies.solid(g.species)
		var label := ("tree:" if solid else "plant_soft:") + String(g.species if g.real == null else StringName(g.real.id))
		var faces := g.nodes[0].multimesh.mesh.get_faces()
		for i in g.count:
			var r := g.rows.slice(i * 16, i * 16 + 12)
			var xf := Transform3D(Basis(Vector3(r[0], r[4], r[8]), Vector3(r[1], r[5], r[9]), Vector3(r[2], r[6], r[10])), Vector3(r[3], r[7], r[11]))
			var world_xf := batch.global_transform * xf
			if Vector2(world_xf.origin.x - cov.centre.x, world_xf.origin.z - cov.centre.z).length() > cov.radius + 6.0:
				continue
			cov.add_faces(label, faces, world_xf)


func _labeler(b: ChunkBuilder.Build) -> Callable:
	return CollisionCoverage.street_labeler(b, city.streamer.kit.source)


## What the chunks round the place hold in colliders, and what adding one chunk's bodies costs.
func _collider_stats(place: String, at: Vector2) -> void:
	var bodies := 0
	var shapes := 0
	var tris := 0
	var items := 0
	var chunks := 0
	for b in city.streamer.shown_builds():
		chunks += 1
		bodies += b.bodies.size()
		for body in b.bodies:
			shapes += body.get_shape_owners().size()
		tris += int(b.triangles.get("collider", 0))
		items += b.street.count() if b.street != null else 0
	print("[collide] %s colliders: %d chunks, %d bodies, %d shapes, %d trimesh triangles, %d knockable items" % [place, chunks, bodies, shapes, tris, items])
	var src := city.streamer.kit.source as RegionalWorldSource
	if src == null:
		return
	# The place's chunk's collider bodies out of the tree and back in: what adding them costs (a
	# build on this thread would race the streamer's workers over the shared kit).
	var cell := src.cell_at(at)
	var b := city.streamer.build_of(cell)
	if b == null:
		return
	var parents: Array[Node] = []
	for body in b.bodies:
		parents.append(body.get_parent())
		body.get_parent().remove_child(body)
	var t0 := Time.get_ticks_usec()
	for i in b.bodies.size():
		parents[i].add_child(b.bodies[i])
	var add_us := Time.get_ticks_usec() - t0
	var shapes_here := 0
	for body in b.bodies:
		shapes_here += body.get_shape_owners().size()
	print("[collide] %s chunk %s: build %.1f ms, adding its %d collider bodies (%d shapes) %.2f ms" % [place, cell, b.usec / 1000.0, b.bodies.size(), shapes_here, add_us / 1000.0])


## The physics step with the place's colliders in and 24 car-sized boxes driving into things.
func _physics_cost(place: String, at: Vector2) -> void:
	var movers: Array[RigidBody3D] = []
	var c := WorldOrigin.to_scene(at, 0.8)
	for i in 24:
		var body := RigidBody3D.new()
		body.mass = 1100.0
		body.collision_layer = PhysicsLayers.VEHICLES
		body.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.7, 1.4, 4.0)
		cs.shape = box
		body.add_child(cs)
		add_child(body)
		var angle := TAU * float(i) / 24.0
		body.global_position = c + Vector3(cos(angle), 0.0, sin(angle)) * (4.0 + float(i % 3) * 6.0)
		body.linear_velocity = Vector3(cos(angle), 0.0, sin(angle)) * 12.0
		movers.append(body)
	await _wait(10)
	var times := PackedFloat64Array()
	for i in 240:
		await get_tree().physics_frame
		times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	times.sort()
	var total := 0.0
	for t in times:
		total += t
	print("[collide] %s physics frame with 24 movers: avg %.3f ms, p95 %.3f ms, max %.3f ms" % [place, total / times.size(), times[int(times.size() * 0.95)], times[times.size() - 1]])
	for body in movers:
		body.queue_free()
	await _wait(2)


# --- body -------------------------------------------------------------------------------------

func _body_mode() -> void:
	PlayerController.keep_clear = not OS.get_cmdline_user_args().has("--before")
	print("[collide] body: keep_clear %s" % PlayerController.keep_clear)
	var ground := PlayerTestGround.new()
	get_tree().root.add_child(ground)
	var rig := ground.rig
	var body := rig.body
	var err := await rig.load_figure()
	if err != "":
		printerr(err)
		return
	rig.reads_devices = false
	await _wait(10)
	var skin := SkinPoints.of(body.figure.skeleton)
	print("[collide] body: cylinder radius %.2f m, %d skin vertices measured" % [PlayerController.RADIUS, skin.vertex_count()])
	# Reach in the open (south of the walls and blocks), heading north.
	for gait: Array in [["stand", 0.0, false], ["walk", 0.8, false], ["run", 1.0, true]]:
		rig.place(Vector3(0, 0.05, 24), 0.0)
		await _wait(20)
		var reach := 0.0
		var ahead := 0.0
		var side := 0.0
		var centre := 0.0
		var hips := 0.0
		var frames := 0
		var hip_bone := body.figure.skeleton.find_bone("mixamorig_Hips")
		if hip_bone < 0:
			hip_bone = 0
		for f in 150:
			body.input = PlayerInput.make(Vector2(0, float(gait[1])), 0.0, false, bool(gait[2]))
			await get_tree().physics_frame
			if f < 40:
				continue
			var axis := Vector2(body.global_position.x, body.global_position.z)
			var fwd := Vector2(body.facing().x, body.facing().z)
			var sum := 0.0
			var n := 0
			for p: Vector3 in skin.points():
				if p.y - body.global_position.y < 0.03:
					continue
				var d := Vector2(p.x, p.z) - axis
				reach = maxf(reach, d.length())
				ahead = maxf(ahead, d.dot(fwd))
				side = maxf(side, absf(d.dot(Vector2(-fwd.y, fwd.x))))
				sum += d.dot(fwd)
				n += 1
			centre += sum / maxf(1.0, float(n))
			var hp := body.figure.skeleton.global_transform * body.figure.skeleton.get_bone_global_pose(hip_bone).origin
			hips += (Vector2(hp.x, hp.z) - axis).dot(fwd)
			frames += 1
		print("[collide] body %-5s reach from the axis %.2f m (ahead %.2f, to the side %.2f): %.2f m past the cylinder; skin centre %.2f m and hips %.2f m ahead of the axis on average" % [gait[0], reach, ahead, side, maxf(0.0, reach - PlayerController.RADIUS), centre / maxf(1.0, float(frames)), hips / maxf(1.0, float(frames))])
	body.input = PlayerInput.new()
	# Into the east wall (face at x = 6.0, z -10..10) at angles, walking and running.
	for gait: Array in [["walk", 0.8, false, 3.0], ["run", 1.0, true, 1.6]]:
		for deg: float in [90.0, 60.0, 30.0]:
			var a := deg_to_rad(deg)
			var d := Vector3(sin(a), 0.0, -cos(a))
			var cam_yaw := atan2(-d.x, -d.z)
			rig.place(Vector3(4.6, 0.05, 7.0 if deg < 80.0 else 0.0), cam_yaw)
			await _wait(20)
			var deepest := 0.0
			var closest := INF
			var frames_in := 0
			for f in roundi(float(gait[3]) * 60.0):
				body.input = PlayerInput.make(Vector2(0, float(gait[1])), cam_yaw, false, bool(gait[2]))
				await get_tree().physics_frame
				closest = minf(closest, 6.0 - body.global_position.x)
				var worst := -INF
				for p in skin.points():
					var h := p.y - body.global_position.y
					if h < 0.03 or h > 2.0 or p.z > 10.0 or p.z < -10.0:
						continue
					worst = maxf(worst, p.x - 6.0)
				if worst > 0.01:
					frames_in += 1
				deepest = maxf(deepest, worst)
			print("[collide] wall %-4s at %2.0f deg: deepest skin %.3f m into the wall, %d of %d frames more than 1 cm in, body axis came to %.3f m of the wall" % [gait[0], deg, maxf(deepest, 0.0), frames_in, roundi(float(gait[3]) * 60.0), closest])
	body.input = PlayerInput.new()
	ground.queue_free()
