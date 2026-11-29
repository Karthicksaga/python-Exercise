extends TestCase
## The owner-approved transport models in the game (G-685…G-689): they load, they ship in every
## export preset while `assets/real/` stays out, they are the ones drawn, they hold their
## triangle and draw-call budgets, a missing file falls back to the scripted model, and nothing
## about the trains' doors, seats or lengths changed.

const ExportFilters := preload("res://tests/support/export_filters.gd")
const Footprints := preload("res://tests/support/transport_footprints.gd")
const IDS: PackedStringArray = ["coach_express", "loco_wap7", "track_bg_13m", "bus_suburban", "airliner_narrowbody", "helicopter_utility", "boat_fishing"]
## Triangle limits of the two train shells with the scripted running gear under them (LOD 0..2).
## Higher than the shells' own manifest budgets on purpose: the shells' broken underframes are
## replaced by the scripted ones (check round, D3), whose triangles come on top.
const TRAIN_BUDGET: Dictionary[String, Array] = {"coach_express": [6000, 900, 200], "loco_wap7": [10000, 1500, 220]}
## Most surfaces (draw calls per batch) of each merged LOD0. The two train shells also carry the
## scripted running gear's atlas material.
const MAX_SURFACES: Dictionary[String, int] = {"coach_express": 5, "loco_wap7": 12, "track_bg_13m": 1, "bus_suburban": 1, "airliner_narrowbody": 12, "helicopter_utility": 2, "boat_fishing": 1}


func test_every_approved_model_loads_ships_and_holds_its_budget() -> bool:
	for id in IDS:
		var m := TransportModels.load_model(id)
		if not check(m != null and m.real, "%s loads as the real model" % id):
			continue
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [TransportModels.DIR, id]))
		var budget: Dictionary = manifest["budget"]
		assert_eq(m.lods.size(), 3, "%s has three LODs" % id)
		for l in m.lods.size():
			var tris := _triangles(m.lods[l])
			var limit: int = TRAIN_BUDGET[id][l] if TransportModels.TRAIN_CARS.has(id) else int(budget["lod%d" % l])
			check(tris > 0 and tris <= limit, "%s LOD%d holds its budget (%d of %d)" % [id, l, tris, limit])
		check(m.lods[0].get_surface_count() <= MAX_SURFACES[id], "%s draws in at most %d calls (%d)" % [id, MAX_SURFACES[id], m.lods[0].get_surface_count()])
		check(m.hide_distance() == float((manifest["lod_distances_m"] as Array)[2]), "%s hides at the manifest's distance" % id)
		for lod: Dictionary in manifest["lods"]:
			var rel := "assets/transport/%s" % str(lod["file"])
			check(ExportFilters.ships_everywhere(rel), "%s ships in every preset" % rel)
			check(not FileAccess.file_exists("res://assets/real/transport/%s" % str(lod["file"])), "%s has moved out of assets/real" % str(lod["file"]))
		check(ExportFilters.ships_everywhere("assets/transport/%s.json" % id), "%s.json ships" % id)
		check(str(manifest["credit_line"]).contains("CC Attribution"), "%s carries its credit" % id)
	check(ExportFilters.ships_nowhere("assets/real/transport/index.json"), "assets/real stays out of every export")
	return true


func test_missing_files_fall_back_to_the_scripted_models() -> bool:
	for id: String in TransportModels.FALLBACKS:
		var m := TransportModels.load_model(id, "res://assets/no_such_folder")
		check(m != null and not m.real and m.lods.size() >= 2, "%s falls back to %s" % [id, TransportModels.FALLBACKS[id]])
	check(TransportModels.load_model("boat_fishing", "res://assets/no_such_folder") == null, "no boat without its files")
	check(RealTrack.load_track("res://assets/no_such_folder") == null, "no real track without its files")
	return true


## CC BY needs the credit wherever the game lists credits: the ABOUT page names every model's
## title and artist from its shipped manifest.
func test_every_model_is_credited_in_the_game() -> bool:
	var lines := ModelCredits.lines()
	assert_eq(lines.size(), IDS.size(), "one credit line per model")
	for id in IDS:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [TransportModels.DIR, id]))
		var credit: Dictionary = manifest["credit"]
		var want := "\"%s\" (%s)" % [str(credit["name"]), str(credit["artist"])]
		var found := false
		for line in lines:
			found = found or (line.begins_with(want) and line.contains("CC BY 4.0"))
		check(found, "%s is credited as %s" % [id, want])
	check(ModelCredits.text().begins_with(Tr.t("about.models")), "under the models heading")
	check(FileAccess.get_file_as_string("res://src/ui/title_menu/title_menu.gd").contains("ModelCredits.text()"), "the ABOUT page shows them")
	return true


func test_the_express_coach_wears_the_real_shell_and_keeps_its_data() -> bool:
	var trains := TrainModels.load_all()
	assert_eq(trains.error, "", "the trains load")
	var coach: TrainModels.CarType = trains.types["lhb_coach"]
	assert_eq(coach.real_id, "coach_express", "the express coach is drawn with the real model")
	assert_near(coach.length, 24.69, 0.01, "length is the scripted car's")
	assert_eq(coach.doors.size(), 4, "the four doorways stay (boarding walks through them)")
	check(coach.has_cab == false and coach.floor_height > 1.0, "floor and cab unchanged")
	# The painted doors are cut out of the shell onto the car's doorways and slide as leaves.
	if check(coach.door_left != null and coach.door_right != null, "both sides have a leaf"):
		for side: int in [-1, 1]:
			var leaf := coach.door_left if side < 0 else coach.door_right
			var lb := leaf.get_aabb()
			check(leaf != (coach.scripted_door_left if side < 0 else coach.scripted_door_right), "the leaf is the shell's own paint")
			assert_near(lb.position.z, 0.0, 0.03, "the leaf starts at its door node")
			assert_near(lb.size.z, 0.8, 0.03, "and fills the doorway")
			check(lb.position.y > 1.1 and lb.end.y < 2.97 and lb.size.y > 1.6, "from the sill to the top of the door %s" % lb)
		for door in coach.doors:
			var hole := _wall_area(coach.lods[0], door.side, door.rest.origin.z + 0.05, door.rest.origin.z + 0.75, 1.25, 2.85)
			check(hole < 0.02, "the wall is open at the doorway z %.2f side %d (%.2f m2 left)" % [door.rest.origin.z, door.side, hole])
		check(_wall_area(coach.lods[0], 1, -4.0, 0.0, 1.15, 2.9) > 0.3, "and closed elsewhere")
	var box := coach.lods[0].get_aabb()
	check(box.size.x > 3.0 and box.size.x < 3.55 and absf(box.position.y) < 0.1, "width and rail contact %s" % box)
	for l in coach.lods.size():
		check(_triangles(coach.lods[l]) <= int(TRAIN_BUDGET["coach_express"][l]), "coach LOD%d budget (%d)" % [l, _triangles(coach.lods[l])])
	check(coach.lods[0].get_surface_count() <= coach.scripted_lods[0].get_surface_count() + 3, "at most three draw calls more than the scripted coach (%d, %d)" % [coach.lods[0].get_surface_count(), coach.scripted_lods[0].get_surface_count()])
	# Below the shell stands the scripted running gear: no loose shard of the source reaches past
	# the scripted car, and its wheels are what touches the rail.
	var scripted_box := coach.scripted_lods[0].get_aabb()
	check(box.position.z >= scripted_box.position.z - 0.01 and box.end.z <= scripted_box.end.z + 0.01, "nothing past the ends of the car")
	assert_near(box.position.y, scripted_box.position.y, 0.005, "the scripted wheels reach the rail")
	# Without the files the scripted coach stays as it was.
	var plain := TrainModels.CarType.new()
	plain.length = 24.69
	plain.lods.append(BoxMesh.new())
	check(not TrainModels.fit_real(plain, "coach_express", "res://assets/no_such_folder"), "no files, no change")
	assert_eq(plain.real_id, "", "still scripted")
	return true


func test_the_real_track_replaces_the_ground_ballast() -> bool:
	var network := RailNetwork.load_file()
	var index := RailIndex.build(network, Vector2.ZERO, 250.0)
	var material := StandardMaterial3D.new()
	# The yard where the scenery train stands: plain ground track.
	var cell := index.cell_at(Vector2(-393, -1455))
	var built := RailGeometry.build(index, cell, material, false, false)
	var real := RailGeometry.build(index, cell, material, false, true)
	assert_eq(built.slabs.size(), 0, "no pieces unless asked")
	check(real.slabs.size() > 20, "pieces laid (%d)" % real.slabs.size())
	check(real.triangles < built.triangles, "the built ground track is left out (%d < %d)" % [real.triangles, built.triangles])
	var track := RealTrack.load_track()
	if not check(track != null, "the real track loads"):
		return true
	root.add_child(track)
	var slabs: Dictionary[Vector2i, Array] = {cell: real.slabs}
	track.update(slabs, index, Vector2(-393, -1455), true)
	assert_eq(track.shown[0] + track.shown[1] + track.shown[2], real.slabs.size(), "every piece is drawn at one LOD")
	check(track.shown[0] > 0 and track.shown[0] < real.slabs.size() and track.shown[1] > 0, "near pieces detailed, the rest simpler %s" % track.shown)
	check(track.get_child_count() == 3, "three batches, so at most three draw calls")
	check(track.triangles < 60000, "the yard's track stays light (%d triangles)" % track.triangles)
	var before := track.refills
	track.update(slabs, index, Vector2(-393, -1455), false)
	track.update(slabs, index, Vector2(-393, -1454.9), true)
	assert_eq(track.refills, before + 1, "refilled when told the chunks changed, not for standing still")
	track.update(slabs, index, Vector2(-393 + 1500, -1455), false)
	assert_eq(track.shown[0] + track.shown[1] + track.shown[2], 0, "past the hide distance nothing is drawn")
	track.update(slabs, index, Vector2(-393, -1455), false)
	assert_near(track.lift + track.model.lods[0].get_aabb().end.y, RailGeometry.RAIL_TOP, 0.001, "rail top meets the wheels")
	return true


## At a level crossing the real pieces stop where the built rails take over: no stretch of the
## line is bare and no piece reaches into the stretch the built rails draw.
func test_pieces_and_built_rails_share_a_level_crossing() -> bool:
	var network := RailNetwork.load_file()
	var index := RailIndex.build(network, Vector2.ZERO, 250.0)
	var checked := 0
	var inside := 0
	var bare := 0
	var samples := 0
	var cache: Dictionary[Vector2i, RailGeometry.Built] = {}
	for c in network.crossings:
		if checked >= 25:
			break
		var x := Vector2(c.x, c.z)
		var cell := index.cell_at(x)
		var track := _ground_track_through(index, x)
		if track < 0:
			continue
		checked += 1
		var near := RailGeometry.crossings_around(index, cell)
		var lines: Array[PackedVector2Array] = []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var at := cell + Vector2i(dx, dz)
				if not cache.has(at):
					cache[at] = RailGeometry.build(index, at, null, false, true)
				for xf in cache[at].slabs:
					var mid := cache[at].centre + Vector2(xf.origin.x, xf.origin.z)
					var half := Vector2(xf.basis.z.x, xf.basis.z.z) * (RailGeometry.SLAB_LENGTH / 2.0)
					lines.append(PackedVector2Array([mid - half, mid + half]))
		for line in lines:
			if line[0].distance_to(x) > 40.0:
				continue
			if Geometry2D.get_closest_point_to_segment(x, line[0], line[1]).distance_to(x) < RailGeometry.CROSSING_CLEAR - 0.25:
				inside += 1
		var pts: PackedVector2Array = index.track_points[track]
		for i in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(x, pts[i], pts[i + 1]).distance_to(x) > 20.0:
				continue
			var n := maxi(1, ceili(pts[i].distance_to(pts[i + 1]) / 0.5))
			for k in n:
				var p := pts[i].lerp(pts[i + 1], (k + 0.5) / n)
				if p.distance_to(x) > 20.0:
					continue
				samples += 1
				var covered := false
				for other in near:
					covered = covered or p.distance_to(other) <= RailGeometry.CROSSING_CLEAR + 0.05
				for line in lines:
					if covered:
						break
					covered = Geometry2D.get_closest_point_to_segment(p, line[0], line[1]).distance_to(p) < 0.7
				if not covered:
					bare += 1
		var own := RailGeometry.build(index, cell, StandardMaterial3D.new(), false, true)
		check(own.triangles > 0, "built rails cross the road at %s" % x)
	print("crossings: %d checked, %d pieces reach in, %d of %d samples bare" % [checked, inside, bare, samples])
	check(checked >= 20, "crossings checked (%d)" % checked)
	assert_eq(inside, 0, "no piece reaches into a crossing")
	check(bare <= samples / 500, "the line is not bare by the crossings (%d of %d)" % [bare, samples])
	# The built stretch is the chord of the circle round the crossing, joined when two overlap.
	var spans := RailGeometry.covered_spans(Vector2(-20, 0), Vector2(20, 0), PackedVector2Array([Vector2(0, 0), Vector2(6, 0)]))
	assert_eq(spans.size(), 1, "two near crossings clear one stretch")
	assert_near(spans[0].x * 40.0 - 20.0, -5.0, 0.01, "from")
	assert_near(spans[0].y * 40.0 - 20.0, 11.0, 0.01, "to")
	return true


## Pieces lie on the line: both ends of every piece are on a drawn track, never above the wheels.
func test_pieces_follow_the_line() -> bool:
	var network := RailNetwork.load_file()
	var index := RailIndex.build(network, Vector2.ZERO, 250.0)
	var ends := 0
	var off := 0
	var high := 0
	var worst := 0.0
	for place: Vector2 in [Vector2(-393, -1455), Vector2(5540.7, 806.2), Vector2(8444.9, -2080.4), Vector2(271.5, 8487.7)]:
		for cell in index.cells_near(place, 600.0):
			var built := RailGeometry.build(index, cell, null, false, true)
			for xf in built.slabs:
				var mid := built.centre + Vector2(xf.origin.x, xf.origin.z)
				var half := Vector2(xf.basis.z.x, xf.basis.z.z) * (RailGeometry.SLAB_LENGTH / 2.0)
				if xf.origin.y > 0.0 or xf.origin.y < -0.02:
					high += 1
				for end: Vector2 in [mid - half, mid + half]:
					var d := index.track_distance(end)
					worst = maxf(worst, d)
					ends += 1
					if d > 0.05:
						off += 1
	print("pieces: %d ends, %d off the line, worst %.3f m" % [ends, off, worst])
	check(ends > 2000, "pieces checked (%d)" % ends)
	assert_eq(high, 0, "no piece above the wheels or sunk")
	check(off <= ends / 500 and worst < 0.3, "ends on the line (%d off, worst %.2f m)" % [off, worst])
	return true


## No spot's model stands in a building as the game builds the city (G-686): the stabled train
## once stood wholly inside one, which the timetable check below could not see.
func test_no_spot_stands_in_a_building() -> bool:
	var base := CityTestKit.regional_kit()
	var kit := ChunkBuilder.Kit.new()
	for field: String in ["source", "layouts", "models", "materials", "trees", "signs", "palettes"]:
		kit.set(field, base.get(field))
	kit.clearway = Clearway.load_default(base.source.get_grid_origin(), base.source.get_chunk_size())
	var prints: Footprints = Footprints.new(kit)
	var models: Dictionary[String, TransportModels.Model] = {}
	var train := 0
	var bad: PackedStringArray = []
	for s in TransportScenery.load_spots():
		if not models.has(s.model):
			models[s.model] = TransportModels.load_model(s.model)
		var m := models[s.model]
		for solid in m.solids:
			var poly := Footprints.rect(s.at, s.yaw, Vector2(solid.centre.x, solid.centre.z), Vector2(solid.size.x, solid.size.z))
			var hit: Array = prints.covered(poly)
			if float(hit[0]) >= 1.0:
				bad.append("%s at %s: %.1f m2 under building %d" % [s.model, s.at, float(hit[0]), int(hit[1])])
		if s.model == "loco_wap7" or s.model == "coach_express":
			train += 1
			# It can be seen: one side is open ground for 12 m.
			var left: float = prints.covered(Footprints.rect(s.at, s.yaw, Vector2(-9, 0), Vector2(12, 24)), 30.0)[0]
			var right: float = prints.covered(Footprints.rect(s.at, s.yaw, Vector2(9, 0), Vector2(12, 24)), 30.0)[0]
			check(minf(left, right) < 30.0, "%s at %s can be seen from one side (%.0f and %.0f m2 built)" % [s.model, s.at, left, right])
	assert_eq(", ".join(bad), "", "every spot is clear of buildings")
	assert_eq(train, 3, "the three stabled cars")
	return true


## The game wires both in: the rail view draws the real track, and the world gets the scenery.
## The whole scenery at its densest spot stays a few draw calls.
func test_the_game_uses_the_models_and_they_stay_cheap() -> bool:
	var view := RailTracksView.new()
	root.add_child(view)
	var network := RailNetwork.load_file()
	view.setup(RailIndex.build(network, Vector2.ZERO, 250.0), RailMaterials.new())
	check(view.real != null and view.real.get_parent() == view, "RailTracksView.setup draws the real track")
	view.free()
	check(FileAccess.get_file_as_string("res://src/app/main.gd").contains("world.add_child(TransportScenery.make(world))"), "main adds the standing scenery")
	var scenery := TransportScenery.new()
	var spots := TransportScenery.load_spots()
	scenery.spots = spots
	root.add_child(scenery)
	scenery.setup(spots)
	var worst := 0
	var tris := 0
	for s in spots:
		scenery.focus = s.at
		scenery.refresh()
		worst = maxi(worst, scenery.draw_calls())
		tris = maxi(tris, scenery.drawn_triangles)
	print("scenery: at most %d draw calls and %d triangles from any spot" % [worst, tris])
	check(worst <= 40, "at most 40 draw calls anywhere (%d)" % worst)
	check(tris <= 90000, "at most 90k triangles anywhere (%d)" % tris)
	scenery.free()
	return true


func test_the_spots_stand_where_nothing_runs() -> bool:
	var spots := TransportScenery.load_spots()
	var count: Dictionary[String, int] = {}
	for s in spots:
		count[s.model] = int(count.get(s.model, 0)) + 1
	assert_eq(int(count.get("loco_wap7", 0)), 1, "one scenery locomotive")
	assert_eq(int(count.get("coach_express", 0)), 2, "two stabled coaches")
	assert_eq(int(count.get("airliner_narrowbody", 0)), 2, "two airliners")
	assert_eq(int(count.get("helicopter_utility", 0)), 1, "one helicopter")
	check(int(count.get("bus_suburban", 0)) >= 5, "a bus at each bus stand (%d)" % int(count.get("bus_suburban", 0)))
	check(int(count.get("boat_fishing", 0)) >= 20, "boats at the landings (%d)" % int(count.get("boat_fishing", 0)))
	# The stabled train keeps clear of every timetable line, whose trains are solid.
	var network := RailNetwork.load_file()
	for s in spots:
		if s.model != "loco_wap7" and s.model != "coach_express":
			continue
		var ahead := Vector2(-sin(s.yaw), -cos(s.yaw))
		var nearest := INF
		for line in network.lines:
			var pts := line.path.points
			for i in pts.size() - 1:
				for k: float in [-12.3, -5.0, 0.0, 5.0, 12.3]:
					var p := s.at + ahead * k
					nearest = minf(nearest, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])))
		check(nearest > 4.0, "%s at %s is %.1f m from the nearest timetable line" % [s.model, s.at, nearest])
	return true


func test_scenery_instances_hides_and_is_solid_only_near() -> bool:
	var scenery := TransportScenery.new()
	var spots: Array[TransportScenery.Spot] = []
	for x: float in [10.0, 60.0, 500.0, 5000.0]:
		var s := TransportScenery.Spot.new()
		s.model = "boat_fishing"
		s.at = Vector2(x, 0)
		spots.append(s)
	scenery.spots = spots
	root.add_child(scenery)
	scenery.setup(spots)
	scenery.focus = Vector2.ZERO
	scenery.refresh()
	assert_eq(scenery.shown("boat_fishing", 0), 1, "the near boat in detail")
	assert_eq(scenery.shown("boat_fishing", 1), 1, "the next simpler")
	assert_eq(scenery.shown("boat_fishing", 2), 1, "the far one simplest")
	assert_eq(scenery.drawn, 3, "beyond the hide distance nothing is drawn")
	assert_eq(scenery.solid_spots, 2, "solid only close by")
	assert_eq(scenery.draw_calls(), 3, "one call a batch")
	check(spots[0].body != null and spots[2].body == null, "bodies follow")
	# Many copies cost no more calls.
	for s in spots:
		s.at = Vector2(10, 0)
	scenery.refresh()
	assert_eq(scenery.shown("boat_fishing", 0), 4, "four copies")
	assert_eq(scenery.draw_calls(), 1, "still one draw call")
	scenery.focus = Vector2(9000, 9000)
	scenery.refresh()
	assert_eq(scenery.drawn, 0, "all hidden far away")
	assert_eq(scenery.draw_calls(), 0, "and free")
	check(spots[0].body == null, "no bodies left")
	return true


## A recentre of the floating origin must not move the trains' batches: their instances are
## already in scene space (they were drawn off by the whole shift, G-689).
func test_a_recentre_leaves_the_train_batches_at_the_scenes_zero() -> bool:
	var origin := Vector2(WorldOrigin.origin_x, WorldOrigin.origin_z)
	var view := TrainsView.new()
	root.add_child(view)
	view.setup(TrainModels.load_all())
	WorldOrigin.recentre(origin.x + 3000.0, origin.y + 500.0)
	assert_eq(view.global_position, Vector3.ZERO, "the node did not move")
	WorldOrigin.recentre(origin.x, origin.y)
	view.free()
	return true


## A pooled car body that is new, or re-used for a car elsewhere, appears there: moved there it
## would sweep through whatever stands between (the player, thrown 360 m up at Egmore, G-689).
func test_a_car_body_does_not_sweep_through_a_bystander() -> bool:
	var view := TrainsView.new()
	root.add_child(view)
	view.setup(TrainModels.load_all())
	var car: TrainModels.CarType = view.models.types["lhb_coach"]
	var bystander := CharacterBody3D.new()
	bystander.collision_mask = 8
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	bystander.add_child(shape)
	root.add_child(bystander)
	var start := Vector3(0, 2.0, 0)
	bystander.global_position = start
	# First a new body far along +Z, then the same body re-used far along -Z, then parked and
	# brought back: the bystander at the zero is on every straight way between.
	var pass_no := 0
	for z: float in [60.0, -60.0, 60.0]:
		pass_no += 1
		if pass_no == 3:
			# An update with no train parks the body.
			var none: Array[TrainsView.Draw] = []
			view.update(none, Vector3.ZERO, Vector3.ZERO)
			check((view._bodies[0] as Node3D).process_mode == Node.PROCESS_MODE_DISABLED, "the body is parked")
			await wait_physics_frames(2)
		view._bodies_used = 0
		view._body(Transform3D(Basis.IDENTITY, Vector3(0, 0, z)), car)
		for i in 6:
			await wait_physics_frames(1)
			bystander.velocity = Vector3.ZERO
			bystander.move_and_slide()
		check(bystander.global_position.distance_to(start) < 0.5, "unmoved with a car at z %.0f (%s)" % [z, bystander.global_position])
		assert_near((view._bodies[0] as Node3D).global_position.z, z, 0.01, "the body is at its car")
	bystander.free()
	view.free()
	return true


static func _ground_track_through(index: RailIndex, x: Vector2) -> int:
	for item: Variant in index.pieces.get(index.cell_at(x), []) as Array:
		var piece := item as RailIndex.Piece
		if piece.kind == "elevated":
			continue
		for i in piece.points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(x, piece.points[i], piece.points[i + 1]).distance_to(x) < 0.5:
				return piece.track_id
	return -1


## Area of the shell's side-wall triangles whose middle lies in the rectangle, m2.
static func _wall_area(mesh: Mesh, side: int, z0: float, z1: float, y0: float, y1: float) -> float:
	var sum := 0.0
	for part in RealShell.read_mesh(mesh, "atlas"):
		for poly in part.polys:
			var a: Vector3 = (poly[0] as PackedVector3Array)[0]
			var b: Vector3 = (poly[1] as PackedVector3Array)[0]
			var c: Vector3 = (poly[2] as PackedVector3Array)[0]
			var m := (a + b + c) / 3.0
			if m.x * side > 1.45 and m.z > z0 and m.z < z1 and m.y > y0 and m.y < y1:
				sum += (b - a).cross(c - a).length() / 2.0
	return sum


static func _triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
			n += (indices as PackedInt32Array).size() / 3
		else:
			n += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n
