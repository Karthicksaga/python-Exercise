extends Node
## The work of `world_sweep.gd`. Every chunk of one 10 km tile is built as the game builds it
## (`ChunkBuilder.build`), its colliders go into the physics world, and:
##
## - every tree, pole, prop, shelter, post and stone is compared with the buildings, the placed
##   things (`WorldAudit`), the carriageways, the railway, the raised roads and one another (`thing_*`);
## - the cars parked at `ParkingSpots` likewise (`parked_*`);
## - a car's box is put down every few metres along both halves of every road (`car_in`: what it meets);
## - a ray looks for the surface of every raised road where a wheel would run (`deck_hole`,
##   `deck_height`: the collider is not where the road's height says);
## - the player's cylinder walks at every wall of every building (`walk_through`);
## - the footpath beside each main road (`footpath_closed`: no way past on its whole width);
## - building parts drawn in the air with nothing under them (`part_floating`).
##
## Not a test: results go to JSON, one file a tile. What another layer draws (stations, landmarks,
## places) is in the things, not in the physics world; the packed models are not loaded headless.

const WorldAudit := preload("res://tests/support/world_audit.gd")
const CITY_PATH := "res://src/game_world/city/city_world.tscn"
## A hatchback's body above its wheels: 1.6 m wide, 1.1 m tall from 0.35 m up, 3.2 m long.
const CAR := Vector3(1.6, 1.1, 3.2)
const CAR_FLOOR := 0.35
## The player's body (`PlayerController`): 1.75 m tall, 0.32 m round; it climbs a step of
## STEP_HEIGHT, so the cylinder starts above that.
const WALKER_TOP := PlayerController.HEIGHT
const CAR_STEP := 4.0
const FOOT := PlayerController.STEP_HEIGHT + 0.01
## Across the footpath the walker may take any line from the kerb out to the crowd's outer edge,
## tried this far apart (a walker steps round a tree cage or a post; 12 Dec 2026: on the crowd's
## three lines alone two "closed" footpaths by trees were walked 22 m in the game).
const ACROSS_STEP := 0.15
const MARGIN := 0.3

var audit: WorldAudit
var city: CityWorld
var counts: Dictionary[String, int] = {}
var totals: Dictionary[String, int] = {}
var faults: Array[Dictionary] = []
var _seen: Dictionary[String, bool] = {}
var _cyl := CylinderShape3D.new()
var _car := BoxShape3D.new()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _n(key: String, by: int = 1) -> void:
	totals[key] = totals.get(key, 0) + by


## One fault per kind, pair and `square` metres.
func _fault(type: String, a: String, b: String, at: Vector2, bad: float, square: float = 8.0) -> void:
	var key := "%s|%s|%d|%d" % [type, a, floori(at.x / square), floori(at.y / square)]
	if _seen.has(key):
		return
	_seen[key] = true
	var label := type + ":" + a.get_slice(" ", 0) + (":" + b.get_slice(" ", 0) if b != "" else "")
	counts[label] = counts.get(label, 0) + 1
	if counts[label] <= 400:
		faults.append({"type": type, "a": a, "b": b, "x": snappedf(at.x, 0.1), "z": snappedf(at.y, 0.1), "m": snappedf(bad, 0.01)})


func run() -> void:
	var started := Time.get_ticks_msec()
	_cyl.radius = PlayerController.RADIUS
	_cyl.height = WALKER_TOP - FOOT
	_car.size = CAR
	var parts := _arg("tile", "2_6").split("_")
	var tile := Vector2i(int(parts[0]), int(parts[1]))
	audit = WorldAudit.new()
	for p in PoliceStations.points(audit.source):
		if audit.source.tile_at(p) == tile:
			audit.add_police(p)
	audit.forget()
	city = (load(CITY_PATH) as PackedScene).instantiate()
	add_child(city)
	await city.setup(audit.source)
	var streamer := city.streamer
	streamer.set_process(false)
	streamer.set_physics_process(false)
	var kit := streamer.kit
	kit.clearway = audit.kit.clearway
	# One set of road layouts in memory.
	audit.kit.layouts = kit.layouts
	kit.rail_index = RailIndex.build(audit.network, audit.source.get_grid_origin(), audit.source.get_chunk_size())
	var n := audit.source.tile_chunks
	var every := int(_arg("every", "1"))
	var most := int(_arg("max", "100000"))
	print("[sweep] %s ready in %d ms" % [tile, Time.get_ticks_msec() - started])
	var built := 0
	var usec := 0
	for cx in range(tile.x * n, (tile.x + 1) * n):
		for cz in range(tile.y * n, (tile.y + 1) * n):
			var cell := Vector2i(cx, cz)
			if not audit.source.cells.has(cell) or posmod(cx * 7 + cz * 13, every) != 0 or built >= most:
				continue
			var out := ChunkBuilder.build(kit, cell)
			if out.error != "" or out.view == null:
				continue
			built += 1
			usec += out.usec
			var layout := kit.layouts.layout_for(cell)
			var size := layout.chunk_size
			var square := Rect2(audit.source.get_grid_origin() + Vector2(cell) * size, Vector2(size, size))
			_things(out, layout)
			_parts(out)
			await _physics(out, layout, square)
			for body in out.bodies:
				body.free()
			if out.tree_batch != null and out.tree_batch.get_parent() == null:
				out.tree_batch.free()
			out.view.free()
			if built % 100 == 0:
				print("[sweep] %s %d chunks, %d s, %s" % [tile, built, (Time.get_ticks_msec() - started) / 1000, JSON.stringify(counts)])
	_parked(tile)
	var f := FileAccess.open(_arg("out", "user://sweep.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"tile": "%d_%d" % [tile.x, tile.y], "chunks": built, "build_ms": usec / 1000.0 / maxi(1, built),
		"seconds": (Time.get_ticks_msec() - started) / 1000.0, "totals": totals, "counts": counts, "faults": faults}, " "))
	f.close()
	print("[sweep] %s done: %d chunks, %d s, %s %s" % [tile, built, (Time.get_ticks_msec() - started) / 1000, JSON.stringify(totals), JSON.stringify(counts)])


# --- what stands in what --------------------------------------------------------------------------

static func _square_at(p: Vector2, half: float) -> PackedVector2Array:
	return PackedVector2Array([p + Vector2(-half, -half), p + Vector2(half, -half), p + Vector2(half, half), p + Vector2(-half, half)])


## (name, outline, top) of every solid plant and street object of the chunk.
func _objects(out: ChunkBuilder.Build) -> Array[Array]:
	var all: Array[Array] = []
	for t in out.spots:
		if TreeSpecies.solid(t.species):
			all.append(["tree_" + String(t.origin), _square_at(t.position, maxf(0.22, TreeSpecies.number(t.species, "trunk") * t.scale * 0.9)), 5.0, t.position])
	var poles: Array[StreetFurniture.Pole] = out.furniture.poles.duplicate()
	if out.roads != null:
		poles.append_array(out.roads.poles)
	for p in poles:
		all.append(["pole_" + String(p.kind), _square_at(p.position, 0.12), 7.0, p.position])
	for s in out.furniture.shelters:
		var c := StreetFurniture.shelter_corners(s)
		all.append(["shelter", PackedVector2Array([c[0], c[1], c[3], c[2]]), 2.5, s.position])
	for p in out.props:
		var c := StreetProps.corners(p)
		all.append(["prop_" + String(p.kind), PackedVector2Array([c[0], c[1], c[3], c[2]]), 0.9, p.position])
	if out.roads != null:
		for p in out.roads.chevrons:
			all.append(["chevron", _square_at(p.position, 0.1), 1.9, p.position])
		for p in out.roads.stones:
			all.append(["stone", _square_at(p.position, 0.16), 0.7, p.position])
	return all


func _things(out: ChunkBuilder.Build, layout: CityLayout) -> void:
	var all := _objects(out)
	var boxes: Array[Rect2] = []
	for b in out.chunk.buildings:
		boxes.append(Clearway.box_of(b.outline) if b.outline.size() >= 3 else Rect2())
	for k in all.size():
		var what: String = all[k][0]
		var poly: PackedVector2Array = all[k][1]
		var at: Vector2 = all[k][3]
		var box := Clearway.box_of(poly)
		_n("thing_" + what)
		var small := box.get_area() * 0.4
		for bi in boxes.size():
			var b := out.chunk.buildings[bi]
			if not boxes[bi].intersects(box) or b.min_height > float(all[k][2]):
				continue
			var s := Clearway.overlap_area(poly, b.outline)
			if s > small:
				_fault("thing_building", what, WorldAudit.name_of(b), at, s, 1.0)
		for t in audit.things_near(box):
			if t.low > float(all[k][2]) or t.kind == "fob" or (t.flat and t.kind != "platform"):
				continue
			var s := Clearway.overlap_area(poly, t.poly)
			if s > small:
				_fault("thing_site", what, "%s %s" % [t.kind, t.id], at, s, 1.0)
		_on_road(what, layout, poly, at, float(all[k][2]))
		if audit.kit.clearway.on_rail(at, Clearway.RAIL_HARD, 1.0):
			_fault("thing_rail", what, "", at, 1.0, 1.0)
		for j in range(k + 1, all.size()):
			var other: Vector2 = all[j][3]
			if at.distance_squared_to(other) > 16.0:
				continue
			var opoly: PackedVector2Array = all[j][1]
			var s := Clearway.overlap_area(poly, opoly)
			if s > minf(small, Clearway.box_of(opoly).get_area() * 0.4):
				_fault("thing_thing", what, String(all[j][0]), at, s, 1.0)


func _on_road(what: String, layout: CityLayout, poly: PackedVector2Array, at: Vector2, top: float) -> void:
	for code in layout.segments_in(Rect2(at, Vector2.ZERO).grow(24.0)):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var a := road.points[i]
		var b := road.points[i + 1]
		var run := a.distance_to(b)
		if run < 0.05:
			continue
		for p in poly:
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := q.distance_to(p)
			if d >= road.width / 2.0 - MARGIN:
				continue
			var lift := road.height_at(i, a.distance_to(q) / run) if road.is_raised() else 0.0
			if StreetFurniture.has_median(road) and d < StreetFurniture.MEDIAN_HALF + 0.45:
				continue
			if lift > 0.6:
				if top > lift - 0.8:
					_fault("thing_deck", what, "%s %d" % [road.name.replace(" ", "_"), road.id], at, top - lift, 1.0)
			else:
				_fault("thing_road", what, "", at, road.width / 2.0 - d, 1.0)
			break


## Parts of buildings with nothing under them.
func _parts(out: ChunkBuilder.Build) -> void:
	for b in out.chunk.buildings:
		if b.min_height < 0.8 or b.outline.size() < 3:
			continue
		_n("part_raised")
		var held := false
		var box := Clearway.box_of(b.outline)
		for o in out.chunk.buildings:
			if o == b or o.outline.size() < 3 or o.min_height >= b.min_height or o.height < b.min_height - 0.6:
				continue
			if Clearway.box_of(o.outline).grow(0.5).intersects(box) and Clearway.overlap_area(o.outline, b.outline) > 0.5:
				held = true
				break
		if not held:
			_fault("part_floating", "part", "%s from %.1f to %.1f m" % [WorldAudit.name_of(b), b.min_height, b.height], box.get_center(), b.min_height, 1.0)


func _parked(tile: Vector2i) -> void:
	var content := GameContent.load_file()
	var spots := ParkingSpots.load_all(content)
	spots.append_array(PoliceStationLayer.parking_spots(PoliceStations.points(audit.source)))
	var placed: Array[PackedVector2Array] = []
	for s in spots:
		if audit.source.tile_at(s.near) != tile:
			continue
		ParkingSpots.apply(s, ParkingSpots.resolve(s.near, city))
		if s.state == &"off_map":
			_fault("parked_off_map", "spot " + String(s.id), "", s.near, 1.0, 1.0)
			continue
		_n("parked")
		var half := VehicleCatalog.variant(s.variant).type.spec.half_extents
		var poly := WorldAudit._box(s.point, s.yaw, Vector2(half.x, half.z))
		var box := Clearway.box_of(poly)
		var cell := audit.source.cell_at(s.point)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for b: Building in audit.plan(cell + Vector2i(dx, dz)):
					if b.outline.size() >= 3 and b.min_height < 2.0 and Clearway.box_of(b.outline).intersects(box):
						var over := Clearway.overlap_area(poly, b.outline)
						if over > 0.2:
							_fault("parked_building", "spot " + String(s.id), WorldAudit.name_of(b), s.point, over, 1.0)
		for t in audit.things_near(box):
			if t.low > 2.0 or (t.flat and t.kind != "platform") or (t.kind == "stand"):
				continue
			var over := Clearway.overlap_area(poly, t.poly)
			if over > 0.2:
				_fault("parked_site", "spot " + String(s.id), "%s %s" % [t.kind, t.id], s.point, over, 1.0)
		if audit.kit.clearway.on_rail(s.point, Clearway.RAIL_HARD, 1.0):
			_fault("parked_rail", "spot " + String(s.id), "", s.point, 1.0, 1.0)
		var layout := city.layouts.layout_for(cell)
		var hit := layout.nearest_road_point(s.point)
		if not hit.is_empty() and layout.roads[int(hit["road_index"])].is_raised():
			_fault("parked_deck", "spot " + String(s.id), layout.roads[int(hit["road_index"])].name, s.point, 1.0, 1.0)
		for o in placed:
			var over := Clearway.overlap_area(poly, o)
			if over > 0.3:
				_fault("parked_parked", "spot " + String(s.id), "", s.point, over, 1.0)
		placed.append(poly)


# --- the physics world ----------------------------------------------------------------------------

func _physics(out: ChunkBuilder.Build, layout: CityLayout, square: Rect2) -> void:
	for body in out.bodies:
		add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := city.get_world_3d().direct_space_state
	_roads(space, out, layout, square)
	_walls(space, out)
	# Out of the world before they are freed.
	for body in out.bodies:
		remove_child(body)


static func _label(hit: Dictionary) -> String:
	var node := hit["collider"] as Node
	return String(node.name).rstrip("0123456789") if node != null else "?"


func _roads(space: PhysicsDirectSpaceState3D, out: ChunkBuilder.Build, layout: CityLayout, square: Rect2) -> void:
	var inner := square.grow(-0.6)
	var car := PhysicsShapeQueryParameters3D.new()
	car.shape = _car
	car.collision_mask = PhysicsLayers.WORLD
	var foot := PhysicsShapeQueryParameters3D.new()
	foot.shape = _cyl
	foot.collision_mask = PhysicsLayers.WORLD
	# The chunk's own stretches (a long segment's deck and kerbs are all in one chunk's build).
	var runs: Array[Vector2i] = []
	for sp: CityLayout.RoadSpan in layout.spans_in(out.cell):
		for k in range(sp.start, sp.end):
			runs.append(Vector2i(sp.index, k))
	for code in runs:
		var ri := code.x
		var i := code.y
		var road := layout.roads[ri]
		if road.kind == &"footway" or road.tunnel:
			continue
		var a := road.points[i]
		var b := road.points[i + 1]
		var run := a.distance_to(b)
		if run < 0.5:
			continue
		var dir := (b - a) / run
		var side := Vector2(-dir.y, dir.x)
		var raised := road.is_raised()
		var lanes := lane_lines(road)
		var dead_a := i == 0 and road.offset_along <= 0.0 and not Clearway._meets_another(layout, road, a)
		var dead_b := i + 2 == road.points.size() and (road.total_length < 0.0 or road.offset_along + road.length() >= road.total_length - 0.5) and not Clearway._meets_another(layout, road, b)
		var yaw := atan2(dir.x, dir.y)
		var steps := maxi(1, ceili(run / CAR_STEP))
		for k in steps:
			var t := (k + 0.5) / steps
			var mid := a.lerp(b, t)
			# A dead end: the car stops at the road's end, its nose short of what stands past it.
			if (dead_a and mid.distance_to(a) < CAR.z / 2.0 + 0.5) or (dead_b and mid.distance_to(b) < CAR.z / 2.0 + 0.5):
				continue
			var h := road.height_at(i, t) if raised else 0.0
			for off in lanes:
				var p := mid + side * off
				_n("car_points")
				var at := Vector3(p.x - out.centre.x, h, p.y - out.centre.y)
				if raised and h > 0.5:
					_n("deck_points")
					var ray := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.4, 0), at + Vector3(0, -1.6, 0), PhysicsLayers.WORLD)
					var hit := space.intersect_ray(ray)
					var y := (hit["position"] as Vector3).y if not hit.is_empty() else -99.0
					if hit.is_empty() or (h > 1.6 and y < 0.05):
						_fault("deck_hole", "deck", "%s %d at %.1f m" % [road.name.replace(" ", "_"), road.id, h], p, h)
					elif absf(y - h) > 0.3:
						_fault("deck_height", "deck", "%s %d %.1f for %.1f m" % [road.name.replace(" ", "_"), road.id, y, h], p, absf(y - h))
				var pitch := 0.0
				if raised:
					pitch = atan2(road.height_at(i, minf(1.0, t + 1.0 / run)) - road.height_at(i, maxf(0.0, t - 1.0 / run)), minf(2.0, run))
				# The car rides on the surface under it (a ramp's own collider may differ from the
				# road's height by a few centimetres), its floor 0.4 m up.
				var down := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.6, 0), at + Vector3(0, -1.2, 0), PhysicsLayers.WORLD)
				var under := space.intersect_ray(down)
				var floor_y := (under["position"] as Vector3).y if not under.is_empty() else h
				car.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch), Vector3(at.x, floor_y + CAR_FLOOR + CAR.y / 2.0, at.z))
				var rest := space.get_rest_info(car)
				if rest.is_empty():
					continue
				var hit_node := instance_from_id(int(rest["collider_id"])) as Node
				var what := String(hit_node.name).rstrip("0123456789") if hit_node != null else "?"
				if out.roads != null and what == "DetailSolids" and _near_barricade(out, p):
					continue
				var ny := (rest["normal"] as Vector3).y
				# Something over the car (a deck too low to pass under), in front of it, or the
				# surface climbing faster than a wheel can.
				var how := "ceiling" if ny < -0.6 else ("step" if ny > 0.6 else "wall")
				# Under the low end of a ramp that rises from this road (or lands on it) the car drives
				# onto the ramp: counted, not a fault (12 Dec 2026, all three tried in the game).
				if how == "ceiling" and _ramp_foot_over(layout, road, p):
					_n("car_under_ramp_foot")
					continue
				if what == "Walls":
					# How far inside the drawn carriageway the wall the car met stands (negative: the car's
					# lane took it past the kerb). Clearway lets a footprint reach ROAD_TOLERANCE in.
					var touch := rest["point"] as Vector3
					var tp := Vector2(touch.x + out.centre.x, touch.z + out.centre.y)
					var inside := road.width / 2.0 - Geometry2D.get_closest_point_to_segment(tp, a, b).distance_to(tp)
					_n("car_wall_in_%s" % ("over_tolerance" if inside > Clearway.ROAD_TOLERANCE + 0.05 else ("tolerance" if inside > 0.0 else "past_kerb")))
					_fault("car_wall_building", "Walls", "%.2f m in, road %d w %.1f lane %.2f" % [inside, road.id, road.width, off], p, inside)
					continue
				_fault("car_" + how, what, "raised" if h > 0.5 else "ground", p, 1.0)
		# The footpath where the crowd walks (`CrowdField`: 1.0 to 2.3 m beyond the kerb).
		if not Road.MAIN_KINDS.has(road.kind) or raised:
			continue
		for k in steps:
			var mid := a.lerp(b, (k + 0.5) / steps)
			for s: float in [-1.0, 1.0]:
				var free := false
				var first := ""
				var edge := mid + side * s * (road.width / 2.0)
				if not inner.has_point(edge):
					continue
				_n("footpath_points")
				# From the kerb (its 0.2 m stone) to the crowd's outer line, 2.3 m out.
				for k_out in ceili((2.3 - 0.2) / ACROSS_STEP) + 1:
					var out_by := 0.2 + PlayerController.RADIUS + k_out * ACROSS_STEP
					var p := edge + side * s * out_by
					foot.transform = Transform3D(Basis.IDENTITY, Vector3(p.x - out.centre.x, (FOOT + WALKER_TOP) / 2.0, p.y - out.centre.y))
					var rest := space.get_rest_info(foot)
					if rest.is_empty():
						free = true
						break
					var node := instance_from_id(int(rest["collider_id"])) as Node
					first = (String(node.name).rstrip("0123456789") if node != null else "?") + (":ceiling" if (rest["normal"] as Vector3).y < -0.6 else "")
				if not free and first.ends_with(":ceiling") and _ramp_foot_over(layout, road, edge + side * s * 1.65):
					# A ramp's low end over the footpath, in plain sight: one walks round it.
					_n("footpath_under_ramp_foot")
				elif not free and first == "Walls":
					# Buildings at the kerb: the map has no footpath there (the crowd keeps off solids).
					_n("footpath_none_buildings")
				elif not free:
					_fault("footpath_closed", first, "", edge, 1.0)


## The lanes' middle lines as `AgentPresets.lane` puts traffic (metres left of the centre line,
## both ways on a two-way road).
static func lane_lines(road: Road) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := CityLayout.lane_count(road)
	if road.oneway:
		var lw := minf(3.5, road.width / n)
		for k in n:
			out.append(road.width / 2.0 - lw * (k + 0.5))
		return out
	var each := maxi(1, n / 2)
	var side := road.width / 2.0
	var lw := minf(3.5, side / each)
	for k in each:
		var off := minf(road.width / 4.0, 2.6) if each == 1 else side - lw * (k + 0.5)
		out.append(off)
		out.append(-off)
	return out


## Whether a ramp that is still low (under the car's or a walker's height plus a slab) is over
## `p`: the foot of a flyover's approach rising from the street, which the street's traffic climbs.
static func _ramp_foot_over(layout: CityLayout, road: Road, p: Vector2) -> bool:
	var found := [false]
	layout.segments_near(p, 24.0, func(ri: int, i: int) -> bool:
		var other := layout.roads[ri]
		if other == road or other.tunnel or not other.is_raised():
			return false
		var a := other.points[i]
		var b := other.points[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if q.distance_to(p) > other.width / 2.0 + DeckMeshes.PARAPET_WIDTH:
			return false
		found[0] = other.height_at(i, a.distance_to(q) / maxf(a.distance_to(b), 0.01)) < WALKER_TOP + DeckMeshes.DEPTH + 0.5 and _lands_on(other, road)
		return found[0])
	return found[0]


## Whether `ramp` starts or ends on `road`'s carriageway (the street it rises from or lands on).
static func _lands_on(ramp: Road, road: Road) -> bool:
	for e: Vector2 in [ramp.points[0], ramp.points[ramp.points.size() - 1]]:
		for i in road.points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(e, road.points[i], road.points[i + 1]).distance_to(e) < road.width / 2.0 + 1.0:
				return true
	return false


## A dead-end barricade is meant to stand across the road (G-1901).
static func _near_barricade(out: ChunkBuilder.Build, p: Vector2) -> bool:
	for post in out.roads.barricades:
		if post.position.distance_squared_to(p) < 16.0:
			return true
	return false


func _walls(space: PhysicsDirectSpaceState3D, out: ChunkBuilder.Build) -> void:
	var foot := PhysicsShapeQueryParameters3D.new()
	foot.shape = _cyl
	foot.collision_mask = PhysicsLayers.WORLD
	for b in out.chunk.buildings:
		if b.outline.size() < 3 or b.min_height > 0.5 or b.height < 1.0:
			continue
		for e in b.outline.size():
			var a := b.outline[e]
			var c := b.outline[(e + 1) % b.outline.size()]
			var run := a.distance_to(c)
			if run < 1.5:
				continue
			var mid := (a + c) / 2.0
			var normal := Vector2(-(c - a).y, (c - a).x) / run
			if Geometry2D.is_point_in_polygon(mid + normal * 0.05, b.outline):
				normal = -normal
			_n("wall_points")
			var from := mid + normal * 0.8
			foot.transform = Transform3D(Basis.IDENTITY, Vector3(from.x - out.centre.x, (FOOT + WALKER_TOP) / 2.0, from.y - out.centre.y))
			foot.motion = Vector3(-normal.x, 0.0, -normal.y) * 1.6
			# A packed model's hull stands inside the mapped outline.
			var packed := city.streamer.kit.building_pack != null and b.min_height <= 0.0 and city.streamer.kit.building_pack.asset_index_for(b.source_id if b.source_id > 0 else b.id) >= 0
			if packed:
				foot.motion *= 3.0
			if space.cast_motion(foot)[0] > (0.95 if packed else 0.6):
				foot.motion = Vector3.ZERO
				if space.intersect_shape(foot, 1).is_empty():
					var shop := false
					for spot in out.shop_spots:
						shop = shop or spot.at.distance_to(mid) < spot.width
					if packed:
						# The model's own hull (`PackWalls`, checked by test_packed_buildings) stands
						# well inside the mapped outline: counted, not a fault.
						_n("walk_packed_deep")
						continue
					_fault("walk_through", "shop" if shop else "wall", WorldAudit.name_of(b), mid, 1.0, 1.0)
			foot.motion = Vector3.ZERO
