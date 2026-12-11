extends RefCounted
## `home_audit.gd`'s work (see there).


func run(args: PackedStringArray) -> void:
	var source := RegionalWorldSource.new()
	source.open_index()
	source.open_roads()
	var layouts := CityLayouts.create(source)
	var t0 := Time.get_ticks_msec()
	var kit := HomeSiteAudit.tool_kit(source, layouts)
	print("kit in %d ms" % (Time.get_ticks_msec() - t0))
	var data := HomeData.load_all()
	var at := Vector2.INF
	var radius := 200.0
	var kind := "house"
	for a in args:
		if a.begins_with("--at="):
			var p := a.trim_prefix("--at=").split(",")
			at = Vector2(float(p[0]), float(p[1]))
		elif a.begins_with("--radius="):
			radius = float(a.trim_prefix("--radius="))
		elif a.begins_with("--kind="):
			kind = a.trim_prefix("--kind=")
	if at != Vector2.INF:
		_candidates(kit, at, radius, kind)
		return
	if args.has("--time"):
		# What a lookup costs on its worker thread: the raw outline vs the drawn city (G-2480).
		for drawn: bool in [false, true, false, true]:
			var t := Time.get_ticks_usec()
			for l in data.listings.listings:
				HomeSite.resolve(l, source, layouts, kit if drawn else null)
			print("resolve %s: %.0f ms per home" % ["drawn" if drawn else "raw", (Time.get_ticks_usec() - t) / 1000.0 / data.listings.listings.size()])
		return
	var bad := 0
	for l in data.listings.listings:
		var r := HomeSiteAudit.audit(l, kit, not args.has("--before"))
		print(r.row())
		if not r.problems().is_empty():
			bad += 1
	print("homes with problems: %d of %d" % [bad, data.listings.listings.size()])


func _candidates(kit: ChunkBuilder.Kit, at: Vector2, radius: float, kind: String) -> void:
	var rows: Array[HomeSiteAudit] = []
	for cell in kit.source.chunks_near(at, radius):
		for b in kit.source.read_chunk(cell).buildings:
			if str(b.kind) != kind or b.outline.size() > 12:
				continue
			var c := Vector2.ZERO
			for q in b.outline:
				c += q
			c /= float(b.outline.size())
			var area := absf(Clearway.signed_area(b.outline))
			if c.distance_to(at) > radius or area < 70.0 or area > 600.0:
				continue
			var l := HomeListing.new()
			l.id = "cand"
			l.osm = b.id
			l.at = c
			var was := kit.own_footprint.has(b.id)
			kit.own_footprint[b.id] = true
			var r := HomeSiteAudit.audit(l, kit)
			if not was:
				kit.own_footprint.erase(b.id)
			if r.problems().is_empty() and r.road_distance < 14.0 and r.road_distance > 4.0:
				print("id=%d at=(%.1f,%.1f) area=%.0f %s" % [b.id, c.x, c.y, area, r.row()])
				rows.append(r)
	print("clean candidates: %d" % rows.size())
