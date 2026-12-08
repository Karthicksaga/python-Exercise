extends SceneTree
## Every point object (poles and lamps, shelters, props, posts, plants) and every building of the
## chunks around every platform, as the game builds them, against the railway and the platform decks.
## One line per fault, then totals. Headless:
##     godot --headless --path . --script res://tests/tools/rail_objects_audit.gd [-- --limit=N]

const INSIDE := 0.3


func _initialize() -> void:
	var limit := 100000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limit="):
			limit = int(a.trim_prefix("--limit="))
	var base := CityTestKit.regional_kit()
	var k := ChunkBuilder.Kit.new()
	k.source = base.source
	k.layouts = base.layouts
	k.models = base.models
	k.materials = base.materials
	k.trees = base.trees
	k.signs = base.signs
	k.palettes = base.palettes
	var src := base.source as RegionalWorldSource
	k.clearway = Clearway.load_default(src.get_grid_origin(), src.get_chunk_size())
	var net := RailNetwork.load_file()
	var cells: Dictionary[Vector2i, bool] = {}
	for p in StationLayout.platforms(net):
		cells[src.cell_at(p.world(0.0, (p.near + p.far) / 2.0))] = true
	var counted := 0
	var faults := {}
	var n := 0
	for cell in cells:
		if n >= limit:
			break
		n += 1
		var b := ChunkBuilder.build(k, cell)
		if b.error != "":
			print("rail_objects_audit: chunk %s: %s" % [cell, b.error])
			continue
		var layout := k.layouts.layout_for(cell)
		var points: Dictionary[String, PackedVector2Array] = {"pole": PackedVector2Array(), "shelter": PackedVector2Array(), "prop": PackedVector2Array(), "post": PackedVector2Array(), "plant": PackedVector2Array()}
		for pole in b.furniture.poles:
			points["pole"].append(pole.position)
		for s in b.furniture.shelters:
			points["shelter"].append_array(StreetFurniture.shelter_corners(s))
		for p in b.props:
			points["prop"].append_array(StreetProps.corners(p))
		if b.roads != null:
			for pole in b.roads.poles:
				points["pole"].append(pole.position)
			for post in b.roads.chevrons:
				points["post"].append(post.position)
			for post in b.roads.stones:
				points["post"].append(post.position)
		if b.tree_batch != null:
			for g in b.tree_batch.groups:
				for i in g.count:
					points["plant"].append(Vector2(g.local[i].x + b.centre.x, g.local[i].z + b.centre.y))
		for kind: String in points:
			for p in points[kind]:
				counted += 1
				if _in_carriageway(layout, p):
					_fault(faults, "%s in a carriageway" % kind, p)
				elif k.clearway.on_rail(p, Clearway.RAIL_HARD):
					_fault(faults, "%s on the railway" % kind, p)
				else:
					var box := Rect2(p, Vector2.ZERO).grow(0.2)
					for pad in k.clearway.pads_in(box):
						if Geometry2D.is_point_in_polygon(p, pad):
							_fault(faults, "%s on a platform deck (margin)" % kind, p)
							break
		for bld in b.chunk.buildings:
			if bld.outline.size() >= 3 and bld.min_height < Clearway.HEADROOM:
				var box := Clearway.box_of(bld.outline)
				if float(Clearway.worst(bld, k.clearway.rail_in(box))[0]) > 0.0:
					_fault(faults, "building on the railway", box.get_center())
				for pad in k.clearway.pads_in(box):
					if Clearway.overlap_area(bld.outline, pad) > Clearway.PAD_TOLERANCE:
						_fault(faults, "building on a platform deck", box.get_center())
						break
		CityTestKit.free_build(b)
	print("rail_objects_audit: %d chunks, %d objects looked at, faults %s" % [n, counted, faults])
	quit(0)


func _fault(faults: Dictionary, what: String, at: Vector2) -> void:
	faults[what] = int(faults.get(what, 0)) + 1
	print("  FAULT %s at (%.1f, %.1f)" % [what, at.x, at.y])


## Whether a point is more than INSIDE within a street-level carriageway, a raised median's strip
## (and a deck above the ground) apart.
func _in_carriageway(layout: CityLayout, p: Vector2) -> bool:
	for code in layout.segments_in(Rect2(p, Vector2.ZERO).grow(20.0)):
		var road := layout.roads[code >> 16]
		if road.kind == &"footway" or road.tunnel:
			continue
		var i := code & 0xffff
		var a := road.points[i]
		var ab := road.points[i + 1] - a
		if ab.length_squared() < 1e-9:
			continue
		var u := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := (a + ab * u).distance_to(p)
		if d >= road.width / 2.0 - INSIDE:
			continue
		if road.is_raised() and road.height_at(i, u) >= Clearway.RAISED:
			continue
		if StreetFurniture.has_median(road) and d < StreetFurniture.MEDIAN_HALF + 0.45:
			continue
		return true
	return false
