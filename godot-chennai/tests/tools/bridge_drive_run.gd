extends Node
## (Loaded by `bridge_drive_probe.gd` once the autoloads are up.)
## Drives vehicles over the city's flyovers and bridges and reports where they stop, crash, leave
## the surface or lose their wheels (the owner's "driving on bridges does not work", 29 Nov 2026).
## Headless is enough (physics and streaming run without a picture):
##
##     godot --headless --fixed-fps 60 --audio-driver Dummy --path . \
##       --script res://tests/tools/bridge_drive_probe.gd -- --mode=list
##     ... -- --mode=stream [--kinds=car,bus] [--bridges=0,3,5|all] [--verbose]
##     ... -- --mode=game [--kinds=car,bus] [--bridges=...]   (main.tscn, the player at the wheel)
##
## `list` prints the raised road chains (deck above 5 m) of the regional world with an index;
## `stream` streams chunks round each path and drives a `Vehicle` with the controls set directly;
## `game` loads the real game and drives through `Driving` (gas, brake, steer), as a player does.
## Prints `bridge_probe …` lines: one per run, plus the events (sudden speed drops, the colliders
## the chassis touched there, wheels off the surface, stalls).

const MAIN := "res://src/app/main.tscn"
const DeckPath := preload("res://tests/support/deck_path.gd")
const DT := 1.0 / 60.0

var origin: Node
var verbose := false


func _ready() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
		if a == "--%s" % name:
			return "1"
	return fallback


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
		if cond.call() == true:
			return true
		await get_tree().physics_frame
	return false


## The raised drivable roads of every tile whose middle is a deck above 5 m, one per 80 m.
static func decks(layouts: CityLayouts, regional: RegionalWorldSource) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var keys: Array[Vector2i] = regional.tiles.keys()
	keys.sort()
	for tile in keys:
		var layout := layouts.tile_layout(tile)
		if layout == null:
			continue
		for ri in layout.roads.size():
			var r := layout.roads[ri]
			if not r.is_raised() or r.kind == &"footway" or r.tunnel or r.points.size() < 2:
				continue
			var mid := r.along[r.along.size() - 1] / 2.0
			if r.height_along(mid) < 5.0 or r.length() < 25.0:
				continue
			var at := DeckPath.point_on(r, mid)
			var dup := false
			for d in out:
				if (d["at"] as Vector2).distance_to(at) < 80.0:
					dup = true
					break
			if dup:
				continue
			out.append({"at": at, "id": r.id, "name": r.name, "oneway": r.oneway, "width": r.width, "kind": String(r.kind)})
	return out


func _run() -> void:
	await get_tree().process_frame
	origin = get_tree().root.get_node("/root/WorldOrigin")
	verbose = _arg("verbose", "") != ""
	var mode := _arg("mode", "list")
	if _arg("baseline", "") != "":
		# The code as before the bridge fixes (G-740, G-741), for before/after numbers.
		RaycastVehicle.follow_ground = false
		DeckMeshes.meet_others = false
		ForkHeights.enabled = false
	if _arg("forks-off", "") != "":
		ForkHeights.enabled = false
	ForkHeights.record = mode == "forks"
	var regional := CityTestKit.regional()
	if _arg("no-clearway", "") == "":
		# As the game's kit (CityWorld): buildings cut back from the carriageways (G-700). The
		# test kit has none, so a stream run without it meets walls the game does not have.
		var kit := CityTestKit.regional_kit()
		if kit.clearway == null:
			kit.clearway = Clearway.load_default(regional.get_grid_origin(), regional.get_chunk_size())
	if mode == "forks":
		ForkHeights.record = true
		_forks(regional)
		get_tree().quit(0)
		return
	var listed := decks(CityTestKit.regional_kit().layouts, regional)
	if mode == "list":
		for i in listed.size():
			var d := listed[i]
			print("bridge_probe deck %d: %s id %d at (%.0f, %.0f) %s width %.1f oneway %s" % [i, d["name"], d["id"], (d["at"] as Vector2).x, (d["at"] as Vector2).y, d["kind"], d["width"], d["oneway"]])
		get_tree().quit(0)
		return
	if mode == "build":
		# Chunk build time and triangles round the picked decks, with and without G-741 (the deck
		# and ground of every chunk within 250 m), each chunk built twice per setting.
		var kit := CityTestKit.regional_kit()
		var cells: Array[Vector2i] = []
		var spots: Array[Vector2] = []
		for s in _arg("bridges", "165").split(","):
			spots.append(listed[int(s)]["at"] as Vector2)
		if _arg("deck-ids", "") != "":
			# By OSM id: the index shifts when heights change (G-760).
			spots.clear()
			for s in _arg("deck-ids", "").split(","):
				for d in listed:
					if int(d["id"]) == int(s):
						spots.append(d["at"] as Vector2)
						break
		for spot in spots:
			var c := regional.cell_at(spot)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					if not cells.has(c + Vector2i(dx, dz)):
						cells.append(c + Vector2i(dx, dz))
		for on: bool in [false, true, false, true]:
			DeckMeshes.meet_others = on
			var usec := 0
			var worst := 0
			var tris := {"collider": 0, "ground": 0, "decks": 0}
			for c in cells:
				var b := ChunkBuilder.build(kit, c)
				usec += b.usec
				worst = maxi(worst, b.usec)
				for k: String in tris:
					tris[k] = int(tris[k]) + int(b.triangles.get(k, 0))
				CityTestKit.free_build(b)
			print("bridge_probe build meet_others=%s: %d chunks, %.1f ms total, worst chunk %.1f ms, triangles %s" % [on, cells.size(), usec / 1000.0, worst / 1000.0, tris])
		DeckMeshes.meet_others = true
		get_tree().quit(0)
		return
	if mode == "road":
		# --ids=a,b --at=x,z: every piece of those roads in the layout at that point.
		var at := Vector2(float(_arg("at", "0,0").split(",")[0]), float(_arg("at", "0,0").split(",")[1]))
		var lay := CityTestKit.regional_kit().layouts.layout_for(regional.cell_at(at))
		var ids := _arg("ids", "").split(",", false)
		if ids.is_empty():
			var seen: Dictionary = {}
			lay.segments_near(at, 15.0, func(ri: int, i: int) -> bool:
				var r := lay.roads[ri]
				if Geometry2D.get_closest_point_to_segment(at, r.points[i], r.points[i + 1]).distance_to(at) < 15.0:
					seen[str(r.id)] = true
				return false)
			ids = PackedStringArray(seen.keys())
		for rid in ids:
			for ri in lay.roads.size():
				var r := lay.roads[ri]
				if r.id != int(rid):
					continue
				var near := INF
				var near_i := 0
				for k in r.points.size():
					if r.points[k].distance_to(at) < near:
						near = r.points[k].distance_to(at)
						near_i = k
				print("bridge_probe road %d piece %d (index %d) %s %s w %.1f oneway %s bridge %s layer %d: %d points, offset %.1f, total %.1f, from %s to %s, nearest point %d at %.1f m, points %s, heights %s" % [r.id, r.piece, ri, r.name, r.kind, r.width, r.oneway, r.bridge, r.layer, r.points.size(), r.offset_along, r.total_length, r.points[0], r.points[r.points.size() - 1], near_i, near, r.points, r.heights.slice(maxi(0, r.heights.size() - 6))])
		get_tree().quit(0)
		return
	if mode == "fork-drive" and _arg("game", "") == "":
		await _fork_drive(regional, null, null, null)
		get_tree().quit(0)
		return
	var which := _arg("bridges", "all")
	var picks: Array[int] = []
	if which == "all":
		for i in listed.size():
			picks.append(i)
	else:
		for s in which.split(","):
			picks.append(int(s))
	if _arg("deck-ids", "") != "":
		# The same decks by OSM id (the index shifts when heights change, G-760).
		picks.clear()
		for s in _arg("deck-ids", "").split(","):
			for i in listed.size():
				if int(listed[i]["id"]) == int(s):
					picks.append(i)
	var kinds := _arg("kinds", "car,bus").split(",")
	var main: Main = null
	var holder: Node3D = null
	var streamer: ChunkStreamer = null
	var layouts: CityLayouts = CityTestKit.regional_kit().layouts
	if mode == "game" or mode == "fork-drive":
		Engine.max_physics_steps_per_frame = 30
		# The game waits for its streets a number of frames (main.gd): run at a real frame rate.
		Engine.max_fps = 60
		main = (load(MAIN) as PackedScene).instantiate() as Main
		get_tree().root.add_child(main)
		for i in 60 * 60 * 20:
			if main.state == &"play":
				break
			if main.state == &"title":
				main.play()
			if main.state == &"failed":
				print("bridge_probe: loading failed")
				get_tree().quit(1)
				return
			await get_tree().physics_frame
		print("bridge_probe: play")
		layouts = main.world.layouts
	else:
		holder = Node3D.new()
		get_tree().root.add_child(holder)
		HandlingRig.ground(holder, 6000.0)
		streamer = ChunkStreamer.new()
		streamer.name = "Chunks"
		holder.add_child(streamer)
		origin.call("recentre", 0.0, 0.0)
		streamer.start(CityTestKit.regional_kit())
	var bad := 0
	if main != null and _arg("traffic", "") != "":
		await _traffic(main, listed, picks)
	if _arg("qa-at", "") != "":
		# The QA batch's own pick (qa_batch2_run.gd _test_bridge): the longest raised road above 5 m
		# in the layout of the cell at that point, its path in its own direction.
		var xz := _arg("qa-at", "").split(",")
		var qa_at := Vector2(float(xz[0]), float(xz[1]))
		var qa_layout := CityTestKit.regional_kit().layouts.layout_for(regional.cell_at(qa_at))
		var deck: Road = null
		for r in qa_layout.roads:
			if r.is_raised() and r.kind != &"footway" and not r.tunnel and r.points.size() >= 2:
				if r.height_along(r.along[r.along.size() - 1] / 2.0) > 5.0 and r.length() > 30.0:
					if deck == null or r.length() > deck.length():
						deck = r
		if deck != null:
			listed = [{"at": DeckPath.point_on(deck, deck.length() * 0.5), "id": deck.id, "name": "QA pick %s" % deck.name, "oneway": true, "width": deck.width, "kind": String(deck.kind)}]
			picks = [0]
	if main != null:
		# The drives measure the decks, not the probe's driver, which does not avoid traffic:
		# the city's traffic and people stop and leave the roads (G-741 check only).
		main.life.process_mode = Node.PROCESS_MODE_DISABLED
		for view in main.life.views:
			if view != null and is_instance_valid(view):
				view.set_shown(false)
	if mode == "fork-drive":
		# --game: the same fork lines in the real game, the player at the wheel.
		await _fork_drive(regional, main, null, null)
		get_tree().quit(0)
		return
	for i in picks:
		if i < 0 or i >= listed.size():
			continue
		var d := listed[i]
		var road_id: int = d["id"]
		var at: Vector2 = d["at"]
		var layout := layouts.layout_for(regional.cell_at(at))
		var dirs: Array[int] = [1]
		if not bool(d["oneway"]):
			dirs.append(-1)
		for dir in dirs:
			var path := DeckPath.build(layout, road_id, at, dir)
			if path.is_empty():
				print("bridge_probe deck %d (%s): no path" % [i, d["name"]])
				continue
			for kind in kinds:
				if kind == "none":
					continue
				var res := await _drive(i, String(d["name"]), path, StringName(kind), dir, main, streamer, holder)
				if not bool(res["ok"]):
					bad += 1
	print("bridge_probe: done, %d bad runs" % bad)
	get_tree().quit(0)


## Census of forks and landings (G-760) in every tile: pairs of roads leaving one node within
## ForkHeights.ANGLE, how many still have surfaces more than SNAP apart where their carriageways
## overlap (a wall or an edge in someone's lanes), and the time the rule takes per tile.
func _forks(regional: RegionalWorldSource) -> void:
	var keys: Array[Vector2i] = regional.tiles.keys()
	keys.sort()
	var pairs := 0
	var bad := 0
	var longs := 0
	var lines: Array[String] = []
	for tile in keys:
		var t0 := Time.get_ticks_usec()
		var net := regional.tile_roads(tile)
		var t1 := Time.get_ticks_usec()
		if net == null:
			continue
		var found := ForkHeights.pairs(net.roads)
		var t2 := Time.get_ticks_usec()
		var tile_bad := 0
		for p in found:
			pairs += 1
			if p.long:
				longs += 1
			if p.gap >= ForkHeights.SNAP and not p.long:
				bad += 1
				tile_bad += 1
				lines.append("bridge_probe fork at (%.0f, %.0f): %s %d (%s) over %s %d (%s): overlap %.0f m, gap %.2f m, height where clear %.2f m; climber raised %s, bridge %s, could not bind %s, piece %d of %.0f m" % [p.node.x, p.node.y, p.climber.name, p.climber.id, p.climber.kind, p.other.name, p.other.id, p.other.kind, p.overlap, p.gap, p.clear_height, p.climber.is_raised(), p.climber.bridge, ForkHeights.skipped.has(p.climber.id), p.climber.piece, p.climber.total_length])
		print("bridge_probe forks tile %s: %d roads, read+rule %.0f ms, census %.0f ms, %d pairs, %d over %.1f m" % [tile, net.roads.size(), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, found.size(), tile_bad, ForkHeights.SNAP])
	for l in lines:
		print(l)
	print("bridge_probe forks: rule %s, %d pairs, %d with surfaces more than %.1f m apart in the overlap, %d decks over the other road (left alone)" % ["on" if ForkHeights.enabled else "off", pairs, bad, ForkHeights.SNAP, longs])


## Drives both lines through the forks and landings near each `--at=x,z;x,z` (within
## `--radius`, at most `--max` per spot, nearest first): the ground road's lane nearest the ramp and
## the ramp's lane nearest the ground road, car and bus (stream mode). Picked by geometry only (a
## ramp over 1 m within 150 m whose carriageway overlaps the other for 8 m or more), so the rule
## on and off (--baseline) drive the same lines.
func _fork_drive(regional: RegionalWorldSource, main: Main, streamer: ChunkStreamer, holder: Node3D) -> void:
	if main == null and streamer == null:
		holder = Node3D.new()
		get_tree().root.add_child(holder)
		HandlingRig.ground(holder, 6000.0)
		streamer = ChunkStreamer.new()
		streamer.name = "Chunks"
		holder.add_child(streamer)
		origin.call("recentre", 0.0, 0.0)
		streamer.start(CityTestKit.regional_kit())
	var radius := float(_arg("radius", "350"))
	var most := int(_arg("max", "4"))
	var kinds := _arg("kinds", "car,bus").split(",")
	var bad := 0
	var runs := 0
	var n := 0
	# The forks whose surfaces were more than SNAP apart before the rule (a second reader with the
	# rule off), so the rule on and off drive the same lines.
	var was := ForkHeights.enabled
	ForkHeights.enabled = false
	var plain := RegionalWorldSource.new()
	plain.open()
	var conflicts: Array[ForkHeights.Pair] = []
	for spot in _arg("at", "4369,3721").split(";"):
		var xz0 := spot.split(",")
		var at0 := Vector2(float(xz0[0]), float(xz0[1]))
		for p in ForkHeights.pairs(plain.tile_roads(plain.tile_at(at0)).roads):
			if p.node.distance_to(at0) <= radius and p.gap >= ForkHeights.SNAP and not p.long:
				conflicts.append(p)
	ForkHeights.enabled = was
	print("bridge_probe fork-drive: %d forks with surfaces over %.1f m apart (rule off) near the spots" % [conflicts.size(), ForkHeights.SNAP])
	for spot in _arg("at", "4369,3721").split(";"):
		var xz := spot.split(",")
		var at := Vector2(float(xz[0]), float(xz[1]))
		var net := regional.tile_roads(regional.tile_at(at))
		var found := ForkHeights.pairs(net.roads)
		var near: Array[ForkHeights.Pair] = []
		for p in found:
			if p.node.distance_to(at) > radius or p.overlap < 8.0 or p.long or not p.climber.is_raised():
				continue
			var listed_before := false
			for c in conflicts:
				if c.node.distance_to(p.node) < 1.0 and ((c.climber.id == p.climber.id and c.other.id == p.other.id) or (c.climber.id == p.other.id and c.other.id == p.climber.id)):
					listed_before = true
			if _arg("conflicts", "") != "" and not listed_before:
				continue
			# Forks on the ground (a ramp leaving a street, or landing on one).
			var k_node := 0
			for k in p.climber.points.size():
				if p.climber.points[k].distance_to(p.node) < p.climber.points[k_node].distance_to(p.node):
					k_node = k
			if p.climber.height_along(p.climber.along[k_node]) > 0.5:
				continue
			var dup := false
			for q in near:
				if q.node.distance_to(p.node) < 1.0 and q.climber.id == p.climber.id:
					dup = true
			if not dup:
				near.append(p)
		near.sort_custom(func(a: ForkHeights.Pair, b: ForkHeights.Pair) -> bool: return a.node.distance_to(at) < b.node.distance_to(at))
		for p: ForkHeights.Pair in near.slice(0, most):
			n += 1
			print("bridge_probe fork %d at (%.0f, %.0f): %s %d over %s %d, overlap %.0f m, gap now %.2f m" % [n, p.node.x, p.node.y, p.climber.name, p.climber.id, p.other.name, p.other.id, p.overlap, p.gap])
			for path in DeckPath.fork_paths(net.roads, p):
				var fp: PackedVector2Array = path["pts"]
				var a := fp[mini(35, fp.size() - 1)]
				var b := fp[mini(45, fp.size() - 1)]
				print("bridge_probe   line %s from (%.1f, %.1f), heading %.3f at (%.1f, %.1f)" % [path["label"], fp[0].x, fp[0].y, atan2(-(b - a).x, -(b - a).y), a.x, a.y])
				for kind in kinds:
					runs += 1
					var res := await _drive(n, "%s: %s" % [path["label"], path["chain"]], path, StringName(kind), 1, main, streamer, holder)
					if not bool(res["ok"]):
						bad += 1
	print("bridge_probe fork-drive: %d runs, %d bad" % [runs, bad])


## AI traffic on the decks of the picked flyovers: for 20 game seconds near each, every traffic
## view above 1 m: how far its chassis is from the drawn surface under it, whether it moves, and
## its pitch against the road's slope.
func _traffic(main: Main, listed: Array[Dictionary], picks: Array[int]) -> void:
	for i in picks:
		var at: Vector2 = listed[i]["at"]
		origin.call("recentre", at.x, at.y)
		main.rig.call("place", origin.call("to_scene", at, 7.0), 0.0)
		await _until(func() -> bool: return main.world.world_ready_around(at, 200.0), 60 * 240)
		await _until(func() -> bool: return false, 60 * 10)
		var start: Dictionary = {}
		var ground: Dictionary = {}
		var seen_deck_m := 0.0
		var last_at: Dictionary = {}
		var views: Array[TrafficVehicleView] = main.life.views
		var gaps: Array[float] = []
		var pitched := 0
		var sloped := 0
		for k in 60 * int(_arg("traffic-secs", "20")):
			await get_tree().physics_frame
			if k % 30 != 0:
				continue
			for view in views:
				if view == null or not is_instance_valid(view) or not view.visible:
					continue
				var w: Vector2 = origin.call("to_world", view.global_position)
				if w.distance_to(at) > 300.0:
					continue
				var road_y := view.global_position.y - view.ride_height()
				if road_y < 1.0:
					ground[view.get_instance_id()] = true
					continue
				var id := view.get_instance_id()
				if last_at.has(id):
					seen_deck_m += minf(20.0, (last_at[id] as Vector2).distance_to(w))
				last_at[id] = w
				var drawn := main.world.drawn_ground.height_at(w, road_y + 0.5)
				gaps.append(absf(road_y - drawn))
				var key := view.get_instance_id()
				if not start.has(key):
					start[key] = [w, k]
				var f := -view.global_basis.z
				if absf(f.y) > 0.02:
					pitched += 1
				var ahead := main.world.drawn_ground.height_at(w + Vector2(f.x, f.z).normalized() * 3.0, road_y + 0.5)
				if absf(ahead - drawn) / 3.0 > 0.02:
					sloped += 1
		var moved := 0
		var still := 0
		for key: int in start:
			var obj := instance_from_id(key) as Node3D
			if obj == null:
				continue
			var w: Vector2 = origin.call("to_world", obj.global_position)
			if w.distance_to((start[key] as Array)[0] as Vector2) > 10.0:
				moved += 1
			else:
				still += 1
		gaps.sort()
		var worst := gaps[gaps.size() - 1] if not gaps.is_empty() else 0.0
		var median := gaps[gaps.size() / 2] if not gaps.is_empty() else 0.0
		print("bridge_probe traffic usage deck %d (%s): within 300 m over %s s: %d vehicles on decks or ramps above 1 m (%.0f m driven there), %d only on the ground" % [i, listed[i]["name"], _arg("traffic-secs", "20"), start.size(), seen_deck_m, ground.keys().filter(func(x: int) -> bool: return not start.has(x)).size()])
		print("bridge_probe traffic deck %d (%s): %d vehicles seen on decks, %d moved >10 m, %d did not (stopped at lights or queued count here too); %d samples, surface gap median %.2f m worst %.2f m; pitched samples %d (on slopes %d)" % [i, listed[i]["name"], start.size(), moved, still, gaps.size(), median, worst, pitched, sloped])


## Drives one vehicle along a path; returns {"ok": bool}.
func _drive(index: int, label: String, path: Dictionary, kind: StringName, dir: int, main: Main, streamer: ChunkStreamer, holder: Node3D) -> Dictionary:
	var pts: PackedVector2Array = path["pts"]
	var hs: PackedFloat32Array = path["hs"]
	var total := 0.0
	var top := 0.0
	for k in pts.size() - 1:
		total += pts[k].distance_to(pts[k + 1])
	for h in hs:
		top = maxf(top, h)
	var start := pts[0]
	origin.call("recentre", start.x, start.y)
	var variant := &"hatchback" if kind == &"car" else (&"motorbike" if kind == &"bike" else kind)
	var v := Vehicle.create(variant, StringName("probe_%s" % kind))
	var start_dir := (pts[1] - pts[0]).normalized()
	var heading := atan2(-start_dir.x, -start_dir.y)
	var d: Driving = null
	if main != null:
		main.rig.call("place", origin.call("to_scene", start + Vector2(-start_dir.y, start_dir.x) * 4.0, 0.3), heading)
		await _until(func() -> bool: return main.world.world_ready_around(start, 120.0), 60 * 240)
		main.world.add_child(v)
		v.place(origin.call("to_scene", start, hs[0]) as Vector3, heading)
		await get_tree().physics_frame
		d = main.play_wiring.driving
		if d.mode() != &"foot":
			d.cancel_boarding()
			print("bridge_probe: not on foot (%s), skipped" % d.mode())
			v.queue_free()
			return {"ok": false}
		d.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.6, 0.0)), v.yaw())
		await get_tree().physics_frame
		if not d.enter(v):
			print("bridge_probe: could not get in (%s)" % d.mode())
		await _until(func() -> bool: return d.mode() == &"driving", 60 * 12)
	else:
		streamer.focus = start
		await _until(func() -> bool: return streamer.world_ready_around(start, 120.0), 60 * 240)
		holder.add_child(v)
		v.place(origin.call("to_scene", start, hs[0]) as Vector3, heading)
		v.take_controls()
		await _until(func() -> bool: return true, 30)
	var cruise_open := minf(19.5, v.type.spec.max_speed * 0.85)
	var widths: PackedFloat32Array = path["widths"]
	var look := 14.0 if kind != &"bus" else 20.0
	var travelled := 0.0
	var worst_gap := 0.0
	var worst_off := 0.0
	var peak_rel := -INF
	var events: Array[String] = []
	var last_speed := 0.0
	var stalled := 0
	var holds := 0
	var min_contact_on_ramp := 99
	var min_deck_speed := INF
	var crashes := 0
	var frames := 0
	var on_ramp_frames := 0
	var wheels_off_frames := 0
	var last_drop_at := -100.0
	var where := {"d": 0.0, "crashes": 0}
	var crash_cb := func(_veh: Vehicle, outcome: CrashRules.Outcome) -> void:
		where["crashes"] = int(where["crashes"]) + 1
		events.append("crash %s at d=%.1f" % [outcome.type, float(where["d"])])
	if d != null:
		d.crashed.connect(crash_cb)
	for frame in 60 * 240:
		frames = frame
		var here: Vector2 = origin.call("to_world", v.global_position)
		var at := DeckPath.closest(pts, here)
		travelled = at.x
		where["d"] = travelled
		if travelled > total - 15.0:
			break
		# A careful driver on a narrow ramp: slower, looking less far ahead (no corner cutting).
		var lane := minf(DeckPath.width_at(pts, widths, travelled + 6.0), DeckPath.width_at(pts, widths, travelled + 20.0))
		var narrow := lane < 6.0
		var target := DeckPath.point_at(pts, travelled + (minf(look, 7.0) if narrow else look))
		var want := atan2(-(target.x - here.x), -(target.y - here.y))
		var err := wrapf(want - v.yaw(), -PI, PI)
		var speed := v.forward_speed()
		var steer := clampf(-err * 2.5, -1.0, 1.0)
		var cruise := minf(cruise_open, 8.0) if narrow else cruise_open
		if d != null:
			if d.mode() != &"driving":
				events.append("left the seat (%s) at d=%.1f" % [d.mode(), travelled])
				break
			d.gas = speed < cruise
			d.brake = speed > cruise + 1.5
			d.steer = steer
		else:
			v.set_controls(1.0 if speed < cruise else 0.0, steer, 1.0 if speed > cruise + 1.5 else 0.0)
		if streamer != null:
			streamer.focus = here
		# Headless frames run faster than the chunk builder threads: hold the vehicle (frozen,
		# its velocity kept) until the ground 60 m ahead has its colliders, so a run measures the
		# deck and not the loading (`world_ready_around`, as the game's own start does).
		var ahead := DeckPath.point_at(pts, travelled + 60.0)
		var loaded := func() -> bool: return streamer.world_ready_around(ahead, 40.0) if streamer != null else main.world.world_ready_around(ahead, 40.0)
		if not loaded.call():
			var keep := v.linear_velocity
			v.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			v.freeze = true
			holds += 1
			await _until(loaded, 60 * 120)
			v.freeze = false
			v.linear_velocity = keep
			await get_tree().physics_frame
			v.linear_velocity = keep
			last_speed = 0.0
		var before := v.global_transform
		await get_tree().physics_frame
		if not is_instance_valid(v):
			break
		var surface := DeckPath.height_at(pts, hs, travelled)
		var y := v.global_position.y
		var rel := y - v.type.ride_height - surface
		peak_rel = maxf(peak_rel, y)
		worst_off = maxf(worst_off, at.y)
		var contacts := 0
		for w in v.type.spec.wheels.size():
			if v.wheel_in_contact(w):
				contacts += 1
		var slope := absf(DeckPath.height_at(pts, hs, travelled + 2.0) - DeckPath.height_at(pts, hs, travelled - 2.0)) / 4.0
		if slope > 0.02:
			on_ramp_frames += 1
			min_contact_on_ramp = mini(min_contact_on_ramp, contacts)
			if contacts < v.type.spec.wheels.size():
				wheels_off_frames += 1
		if surface > 1.5:
			worst_gap = maxf(worst_gap, absf(rel))
		if surface > top - 0.5:
			min_deck_speed = minf(min_deck_speed, speed)
		var new_speed := v.forward_speed()
		if last_speed > 0.0 and last_speed - new_speed > 2.0 and travelled - last_drop_at > 3.0:
			last_drop_at = travelled
			events.append("speed %.1f -> %.1f m/s at %s d=%.1f surf=%.2f rel=%.2f wheels=%d touching=%s contacts=%s solver=%s rays=%s yaw %.2f->%.2f under=%s" % [last_speed, new_speed, here, travelled, surface, rel, contacts, _touching(v), _contacts(v, before), _solver(v), _rays(v, before), _yaw_of(before), v.yaw(), _under(v)])
		last_speed = new_speed
		if verbose and frame % 20 == 0:
			print("  f%d d=%.1f off=%.1f y=%.2f surf=%.2f rel=%.2f v=%.1f wheels=%d" % [frame, travelled, at.y, y, surface, rel, speed, contacts])
		stalled = stalled + 1 if absf(new_speed) < 1.0 else 0
		if stalled > 240:
			_dump_faces(v, "%s_%d_%d_%s" % [label.replace(" ", "_"), index, dir, kind])
			events.append("stalled at d=%.1f surf=%.2f rel=%.2f wheels=%d touching=%s under=%s" % [travelled, surface, rel, contacts, _touching(v), _under(v)])
			break
	if d != null:
		d.crashed.disconnect(crash_cb)
		d.gas = false
		d.steer = 0.0
		d.brake = true
		await _until(func() -> bool: return absf(v.forward_speed()) < 0.5, 60 * 10)
		d.brake = false
		d.exit()
		await _until(func() -> bool: return d.mode() == &"foot" and d.boarding == null, 60 * 10)
	crashes = int(where["crashes"])
	var crossed := travelled > total - 20.0
	var ok := crossed and worst_gap < 0.9 and crashes == 0
	print("bridge_probe %s deck %d (%s) dir %d %s: %s, %.0f of %.0f m in %.1f s, deck %.1f m, worst gap %.2f m, worst off %.1f m, slowest on deck %.1f m/s, wheels off on ramps %d/%d frames (min %d), crashes %d, loading holds %d" % [
		"OK " if ok else "BAD", index, label, dir, kind, "crossed" if crossed else "DID NOT CROSS", travelled, total, frames * DT, top, worst_gap, worst_off, min_deck_speed, wheels_off_frames, on_ramp_frames, min_contact_on_ramp, crashes, holds])
	if verbose:
		print("bridge_probe   chain %s" % path["chain"])
	for e: String in events.slice(0, 12):
		print("bridge_probe   %s" % e)
	if d == null or (d.mode() == &"foot" and d.boarding == null):
		v.queue_free()
	else:
		print("bridge_probe   (still %s: the vehicle is left where it is)" % d.mode())
	await get_tree().physics_frame
	return {"ok": ok}


## The contacts the solver reported for the chassis in the last step: point (vehicle frame),
## normal, impulse and body.
func _solver(v: Vehicle) -> String:
	var st := PhysicsServer3D.body_get_direct_state(v.get_rid())
	var out: PackedStringArray = []
	var inv := v.global_transform.affine_inverse()
	for c in st.get_contact_count():
		var g := st.get_contact_local_position(c)
		if c == 0:
			out.append("faces " + _faces_at(g))
		var at := inv * g
		var n := st.get_contact_local_normal(c)
		var body := st.get_contact_collider_object(c) as Node
		out.append("(%.2f,%.2f,%.2f) n(%.2f,%.2f,%.2f) imp %.0f %s" % [at.x, at.y, at.z, n.x, n.y, n.z, st.get_contact_impulse(c).length(), body.name if body != null else "?"])
	return "[" + "; ".join(out) + "]"


## Where the chassis box, a step before a hit and pushed 0.4 m on, meets the world: the contact
## points in the vehicle's own frame (x right, y up, z back) and the body.
func _contacts(v: Vehicle, before: Transform3D) -> String:
	var shape := BoxShape3D.new()
	shape.size = v.type.spec.half_extents * 2.0
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = PhysicsLayers.WORLD
	q.exclude = [v.get_rid()]
	q.transform = Transform3D(before.basis, before.origin - before.basis.z * 0.4)
	var out: PackedStringArray = []
	var space := v.get_world_3d().direct_space_state
	var pts := space.collide_shape(q, 6)
	for k in range(0, pts.size(), 2):
		var local := before.affine_inverse() * pts[k + 1]
		out.append("(%.2f,%.2f,%.2f)" % [local.x, local.y, local.z])
	if pts.size() >= 2:
		out.append("tris:" + _faces_at(pts[1]))
	var info := space.get_rest_info(q)
	var body := instance_from_id(int(info.get("collider_id", 0))) as Node if not info.is_empty() else null
	return "%s%s" % [" ".join(out), (" on " + String(body.name)) if body != null else ""]


## Every world collider triangle within 9 m of the vehicle (world x, height, world z), and the
## chassis box corners, to `--dump=folder/<name>.json` (top views for the notes).
func _dump_faces(v: Vehicle, name: String) -> void:
	var folder := _arg("dump", "")
	if folder == "":
		return
	var centre := v.global_position
	var tris: Array = []
	var bodies: Array = []
	_collect_bodies(get_tree().root, bodies)
	for b: StaticBody3D in bodies:
		for c in b.get_children():
			var cs := c as CollisionShape3D
			if cs == null or not (cs.shape is ConcavePolygonShape3D):
				continue
			var f := (cs.shape as ConcavePolygonShape3D).get_faces()
			var xf := cs.global_transform
			for k in range(0, f.size(), 3):
				var a := xf * f[k]
				var bb := xf * f[k + 1]
				var cc := xf * f[k + 2]
				var mid := (a + bb + cc) / 3.0
				if Vector2(mid.x - centre.x, mid.z - centre.z).length() > 9.0 and Vector2(a.x - centre.x, a.z - centre.z).length() > 9.0:
					continue
				var tri: Array = [String(b.name)]
				for q: Vector3 in [a, bb, cc]:
					var w: Vector2 = origin.call("to_world", q)
					tri.append([w.x, q.y, w.y])
				tris.append(tri)
	var corners: Array = []
	var h := v.type.spec.half_extents
	for q: Vector3 in [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]:
		var g := v.global_transform * q
		var w: Vector2 = origin.call("to_world", g)
		corners.append([w.x, g.y, w.y])
	var file := FileAccess.open("%s/%s.json" % [folder, name], FileAccess.WRITE)
	file.store_string(JSON.stringify({"tris": tris, "car": corners}))
	file.close()


## The world collider triangles within 0.12 m of a scene point (world x, height, world z).
func _faces_at(p: Vector3) -> String:
	var bodies: Array = []
	_collect_bodies(get_tree().root, bodies)
	var out: PackedStringArray = []
	for b: StaticBody3D in bodies:
		for c in b.get_children():
			var cs := c as CollisionShape3D
			if cs == null or not (cs.shape is ConcavePolygonShape3D):
				continue
			var f := (cs.shape as ConcavePolygonShape3D).get_faces()
			var xf := cs.global_transform
			for k in range(0, f.size(), 3):
				var a := xf * f[k]
				var bb := xf * f[k + 1]
				var cc := xf * f[k + 2]
				var near := Geometry3D.get_closest_point_to_segment(p, a, bb).distance_to(p)
				var plane := Plane(a, bb, cc)
				var on := plane.project(p)
				var inside := Geometry3D.ray_intersects_triangle(on + plane.normal, -plane.normal, a, bb, cc) != null
				var d := absf(plane.distance_to(p)) if inside else minf(near, minf(Geometry3D.get_closest_point_to_segment(p, bb, cc).distance_to(p), Geometry3D.get_closest_point_to_segment(p, cc, a).distance_to(p)))
				if d > 0.12:
					continue
				var tri: PackedStringArray = []
				for q: Vector3 in [a, bb, cc]:
					var w: Vector2 = origin.call("to_world", q)
					tri.append("(%.1f,%.2f,%.1f)" % [w.x, q.y, w.y])
				out.append("%s[%s]" % [b.name, " ".join(tri)])
	return "{" + "; ".join(out.slice(0, 6)) + "}"


func _collect_bodies(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is StaticBody3D and (c.name.begins_with("Decks") or c.name.begins_with("Platforms") or c.name.begins_with("Walls")):
			out.append(c)
		_collect_bodies(c, out)


static func _yaw_of(xf: Transform3D) -> float:
	var f := -xf.basis.z
	return atan2(-f.x, -f.z)


## Each wheel's ray from the step before: the hit's normal and body, or "-".
func _rays(v: Vehicle, before: Transform3D) -> String:
	var out: PackedStringArray = []
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = PhysicsLayers.WHEEL_RAY
	q.exclude = [v.get_rid()]
	for w in v.type.spec.wheels:
		q.from = before * w.at
		q.to = q.from - before.basis.y * (RaycastVehicle.SUSPENSION_REST + w.radius)
		var hit := v.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			out.append("-")
			continue
		var n: Vector3 = hit["normal"]
		out.append("n(%.2f,%.2f,%.2f)@%.2f %s" % [n.x, n.y, n.z, (hit["position"] as Vector3).y, (hit["collider"] as Node).name])
	return "[%s]" % ", ".join(out)


## Names of the bodies the chassis box (a little larger) overlaps, other than the vehicle.
## The raised carriageways under the chassis front and middle (road id, width, height there).
func _under(v: Vehicle) -> String:
	var out: PackedStringArray = []
	var layouts: CityLayouts = CityTestKit.regional_kit().layouts
	for ahead: float in [v.type.spec.half_extents.z, 0.0]:
		var p: Vector2 = origin.call("to_world", v.global_position - v.global_basis.z * ahead)
		var layout := layouts.layout_for(CityTestKit.regional().cell_at(p))
		var found: PackedStringArray = []
		layout.segments_near(p, 24.0, func(ri: int, i: int) -> bool:
			var r := layout.roads[ri]
			if not r.is_raised():
				return false
			var a := r.points[i]
			var b := r.points[i + 1]
			var t := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 1e-9), 0.0, 1.0)
			if a.lerp(b, t).distance_to(p) <= r.width / 2.0 + 0.3:
				found.append("%d/%.1fm/%.2f" % [r.id, r.width, r.height_at(i, t)])
			return false)
		out.append("%s[%s]" % ["front" if ahead > 0.0 else "mid", ",".join(found)])
	return " ".join(out)


func _touching(v: Vehicle) -> String:
	var shape := BoxShape3D.new()
	shape.size = v.type.spec.half_extents * 2.0 + Vector3(0.1, 0.1, 0.3)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES
	q.exclude = [v.get_rid()]
	q.transform = v.global_transform
	var names: PackedStringArray = []
	for hit: Dictionary in v.get_world_3d().direct_space_state.intersect_shape(q, 12):
		var body := hit["collider"] as Node
		if body != null and not names.has(String(body.name)):
			names.append(String(body.name))
	return ",".join(names)
