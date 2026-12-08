extends SceneTree
## Finds where the places of `data/places/kinds.json` stand on the map and writes
## `data/places/sites.json` (decision G-552). Run after the world data changes:
##
##   godot --headless --audio-driver Dummy --path . --script res://tools/places/bake_sites.gd
##
## Where each kind is looked for (the first free plot wins; `PlacePlots` says what free means):
## - shore shrine: the southernmost mapped beach wide enough for it (one in the world);
## - market shed: by mapped greengrocers and marketplaces and at the wholesale market's corner of
##   Koyambedu, at least 1,500 m apart;
## - bus stand: by mapped bus stations, at least 600 m apart;
## - park: inside mapped parks big enough to hold it, at least 500 m apart;
## - beach stalls: on mapped sand within 90 m of a road or walk, at least 110 m apart;
## - coffee mess: by mapped restaurants and fast-food places, at least 450 m apart;
## - tea kadai: by mapped tea shops, cafes and bus stops, at least 280 m apart.
## The same map gives the same file. Prints what was placed and why plots were refused.
##
## `-- --only=bus_terminus,zoo` adds just those kinds to the file as it stands (the existing sites keep
## their places and count as taken): the big named places below stand at their real spots, found by the
## same free-plot search, and carry the map's names.

const OUT := "res://data/places/sites.json"
## Latitude and longitude of the wholesale market's district (Koyambedu), a fixed anchor.
const KOYAMBEDU := Vector2(13.0694, 80.1948)
## Named places at their real spots (world metres, the centres of the mapped areas in
## `data/landmarks/candidates.json`, with the map's names, 30 Nov 2026): [name, Tamil name, centre].
## Chennai Mofussil Bus Terminus is CMBT at Koyambedu; Kilambakkam is the new southern terminus.
const TERMINI: Array = [
	["Chennai Mofussil Bus Terminus", "சென்னை புறநகர் பேருந்து நிலையம்", Vector2(-489.6, 2035.8)],
	["Broadway Bus Terminus", "பிராட்வே பேருந்து முனையம்", Vector2(7984.0, -241.3)],
	["Kilambakkam Bus Terminus", "கிளாம்பாக்கம் பேருந்து முனையம்", Vector2(-13957.5, 23652.3)],
]

var source: RegionalWorldSource
var catalog: PlaceCatalog
var plots: PlacePlots
var districts: Array[Place] = []
var rows: Array[Array] = []
var by_kind: Dictionary[String, Array] = {}


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	source = RegionalWorldSource.new()
	var error := source.open()
	if error != "":
		printerr("bake_sites: %s" % error)
		quit(1)
		return
	catalog = PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	if catalog.error != "" or catalog.kinds.is_empty():
		printerr("bake_sites: kinds: %s" % catalog.error)
		quit(1)
		return
	var layouts := CityLayouts.create(source)
	plots = PlacePlots.create(source, layouts, RailNetwork.load_file())
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	var pois: Dictionary[StringName, Array] = {}
	var stops: Array[Vector2] = []
	var tile_keys: Array = source.tiles.keys()
	tile_keys.sort()
	for key: Vector2i in tile_keys:
		var index := source.tiles[key]
		for p in index.pois:
			if not pois.has(p.kind):
				pois[p.kind] = []
			pois[p.kind].append(p.position)
		for s in index.bus_stops:
			stops.append(s.position)
		for d in index.districts:
			if d.name != "":
				districts.append(d)
	print("bake_sites: %d tiles, %d bus stops, %d districts" % [tile_keys.size(), stops.size(), districts.size()])
	if not only.is_empty():
		_load_existing()
		if only.has("bus_terminus"):
			_named(["bus_terminus"], TERMINI, 150.0, 8.0)
		if only.has("zoo"):
			_zoo()
	else:
		var beaches: Array[Vector2] = []
		var parks: Array[Vector2] = []
		_area_points(beaches, parks)
		print("bake_sites: %d beach points, %d park points (%d s)" % [beaches.size(), parks.size(), (Time.get_ticks_msec() - started) / 1000])

		# Rare and big first, so the small ones do not take their plots.
		_shrine(beaches)
		_marina(beaches)
		var market: Array[Vector2] = [_world(KOYAMBEDU)]
		market.append_array(_points(pois, [&"marketplace", &"greengrocer"]))
		_beside("market_shed", market, 1500.0, 260.0, 8.0)
		_beside("bus_stand", _points(pois, [&"bus_station"]), 600.0, 160.0, 6.0)
		_inside("park", parks, 500.0, 400.0)
		_inside("beach_stalls", beaches, 110.0, 90.0)
		_beside("coffee_mess", _points(pois, [&"restaurant", &"fast_food"]), 450.0, 60.0, 4.0)
		var tea: Array[Vector2] = _points(pois, [&"tea", &"cafe"])
		tea.append_array(stops)
		_beside("tea_kadai", tea, 280.0, 40.0, 4.0)

	rows.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return str(a[0]) < str(b[0])
		if a[1] != b[1]:
			return float(a[1]) < float(b[1])
		return float(a[2]) < float(b[2]))
	var doc := {"version": 1, "dataDate": source.get_data_date(), "note": "Written by tools/places/bake_sites.gd: [kind, x, z, yaw degrees, neighbourhood, mapped name, mapped Tamil name]. World metres (TD-2).", "sites": rows}
	_write_pads()
	var text := JSON.stringify(doc, "", false).replace("],[", "],\n[").replace("\"sites\":[", "\"sites\":[\n") + "\n"
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var counts := {}
	for k: String in by_kind:
		counts[k] = by_kind[k].size()
	print("bake_sites: %d sites %s in %d s" % [rows.size(), counts, (Time.get_ticks_msec() - started) / 1000])
	print("bake_sites: refused %s" % [plots.refused])
	quit(0)


## A latitude and longitude in world metres (TD-2: +X east, -Z north), the world's equirectangular
## projection about its origin.
func _world(lat_lng: Vector2) -> Vector2:
	var o := source.get_origin_lat_lng()
	var x := deg_to_rad(lat_lng.y - o.y) * 6378137.0 * cos(deg_to_rad(o.x))
	var z := -deg_to_rad(lat_lng.x - o.x) * 6378137.0
	return Vector2(x, z)


static func _points(pois: Dictionary[StringName, Array], kinds: Array[StringName]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in kinds:
		for p: Vector2 in pois.get(k, []):
			out.append(p)
	return out


## Points inside the mapped beaches and parks, on a grid of the squares that hold them.
func _area_points(beaches: Array[Vector2], parks: Array[Vector2]) -> void:
	var cells: Array = source.cells.keys()
	cells.sort()
	for cell: Vector2i in cells:
		var rec: Vector3i = source.cells[cell]
		if rec.z <= 0 and rec.x == 0 and rec.y == 0:
			continue
		var c := plots.chunk(cell)
		if c == null:
			continue
		for a in c.areas:
			if a.kind != &"beach" and a.kind != &"park":
				continue
			var box := Rect2(a.outline[0], Vector2.ZERO)
			for q in a.outline:
				box = box.expand(q)
			var pitch := 30.0 if a.kind == &"beach" else 40.0
			var x := snappedf(box.position.x, pitch) + pitch / 2.0
			while x < box.end.x:
				var z := snappedf(box.position.y, pitch) + pitch / 2.0
				while z < box.end.y:
					var q := Vector2(x, z)
					if StreetFurniture.point_in_polygon(q, a.outline):
						if a.kind == &"beach":
							beaches.append(q)
						else:
							parks.append(q)
					z += pitch
				x += pitch


## The neighbourhood a public place is named after: the nearest suburb, town, village or quarter
## within 2.5 km, else the nearest named place of any kind within 3 km.
func _area_name(p: Vector2) -> String:
	var best := ""
	var d2 := 2500.0 * 2500.0
	for d in districts:
		if d.kind == &"suburb" or d.kind == &"town" or d.kind == &"village" or d.kind == &"quarter":
			var q := d.position.distance_squared_to(p)
			if q < d2:
				d2 = q
				best = d.name
	if best != "":
		return best
	d2 = 3000.0 * 3000.0
	for d in districts:
		var q := d.position.distance_squared_to(p)
		if q < d2:
			d2 = q
			best = d.name
	return best


func _n(kind: String) -> int:
	var list: Array = by_kind.get(kind, [])
	return list.size()


func _apart(kind: String, p: Vector2, spacing: float) -> bool:
	for s: PlaceCatalog.Site in by_kind.get(kind, []):
		if s.centre().distance_to(p) < spacing:
			return false
	return true


func _keep(kind: String, site: PlaceCatalog.Site, mapped_en: String = "", mapped_ta: String = "") -> void:
	var s := catalog.add_site(site.kind, site.origin, site.yaw, _area_name(site.origin), mapped_en, mapped_ta)
	plots.taken.append(s)
	if not by_kind.has(kind):
		by_kind[kind] = []
	by_kind[kind].append(s)
	rows.append([kind, snappedf(s.origin.x, 0.1), snappedf(s.origin.y, 0.1), snappedf(rad_to_deg(s.yaw), 0.1), s.area, mapped_en, mapped_ta])


## `--only`: the sites already in the file stay exactly as they are and count as taken.
func _load_existing() -> void:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	if not doc is Dictionary:
		return
	for r: Variant in (doc as Dictionary).get("sites", []):
		var row := r as Array
		var kind := str(row[0])
		if not catalog.kinds.has(kind):
			continue
		var s := catalog.add_site(catalog.kinds[kind], Vector2(float(row[1]), float(row[2])), deg_to_rad(float(row[3])), str(row[4]), str(row[5]), str(row[6]))
		plots.taken.append(s)
		if not by_kind.has(kind):
			by_kind[kind] = []
		by_kind[kind].append(s)
		rows.append(row)
	print("bake_sites: kept %d existing sites" % rows.size())


## A named place at each [name, Tamil name, centre]: the nearest free plot fronting a road within `slide`
## metres of the place's mapped outline (its vertices and its centre, nearest the centre first). A generic
## bus stand within `REPLACE` of the centre is the same terminus in the first bake and gives way to it.
const REPLACE := 300.0


## `kinds` are tried in order (the full-size terminus first, the compact one where the full footprint
## does not fit between roads and buildings).
func _named(kinds: Array[String], named: Array, slide: float, step: float) -> void:
	var outlines := _outlines()
	for n: Array in named:
		var centre: Vector2 = n[2]
		var anchors: Array[Vector2] = [centre]
		for p: Vector2 in outlines.get(str(n[0]), []):
			anchors.append(p)
		anchors.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(centre) < b.distance_to(centre))
		if kinds[0] == "bus_terminus":
			_give_way("bus_stand", centre, REPLACE)
		for kk in kinds:
			_give_way(kk, centre, 400.0)
		var site: PlaceCatalog.Site = null
		var kind := kinds[0]
		plots.clear_buildings = true
		for kk in kinds:
			for a in anchors:
				site = plots.beside_road(catalog.kinds[kk], a, slide, step)
				if site != null:
					break
			if site != null:
				kind = kk
				break
		if site == null:
			plots.clear_buildings = false
			print("bake_sites: %s: no free plot within %d m of %d anchors (refused %s)" % [n[0], int(slide), anchors.size(), plots.refused])
			continue
		plots.clear_buildings = false
		_keep(kind, site, str(n[0]), str(n[1]))
		print("bake_sites: %s %s at (%.0f, %.0f), %d m from its centre" % [kind, n[0], site.centre().x, site.centre().y, int(site.centre().distance_to(centre))])


## The mapped outlines of the named places (`data/landmarks/candidates.json`): name -> world points.
func _outlines() -> Dictionary:
	var out := {}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks/candidates.json"))
	var list: Array = doc if doc is Array else (doc as Dictionary).get("candidates", (doc as Dictionary).get("landmarks", []))
	for e: Variant in list:
		if not e is Dictionary or not (e as Dictionary).get("footprint") is Array:
			continue
		var pts: Array[Vector2] = []
		for q: Variant in (e as Dictionary)["footprint"]:
			pts.append(Vector2(float(q[0]), float(q[1])))
		out[str((e as Dictionary).get("name", ""))] = pts
	return out


## Takes the existing sites of `kind` within `radius` of `centre` out of the bake (they are replaced).
func _give_way(kind: String, centre: Vector2, radius: float) -> void:
	var keep_rows: Array[Array] = []
	for r: Array in rows:
		if str(r[0]) == kind and Vector2(float(r[1]), float(r[2])).distance_to(centre) < radius:
			var same: Array = by_kind.get(kind, [])
			for s: PlaceCatalog.Site in same.duplicate():
				if s.origin.distance_to(Vector2(float(r[1]), float(r[2]))) < 0.3:
					same.erase(s)
					plots.taken.erase(s)
			print("bake_sites: the %s at (%.0f, %.0f) gives way" % [kind, float(r[1]), float(r[2])])
			continue
		keep_rows.append(r)
	rows = keep_rows


## The big places' grounds (the termini and the zoo), for `Clearway` (buildings on them are cut away): each footprint grown by 4 m.
func _write_pads() -> void:
	var pads: Array = []
	for kind: String in ["bus_terminus", "zoo"]:
		for s: PlaceCatalog.Site in by_kind.get(kind, []):
			var flat: Array = []
			var c := s.centre()
			for q in s.corners():
				var q2 := q + (q - c).normalized() * 4.0
				flat.append(snappedf(q2.x, 0.1))
				flat.append(snappedf(q2.y, 0.1))
			pads.append(flat)
	var f := FileAccess.open("res://data/places/terminus_pads.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(pads) + "\n")
	f.close()


## The Arignar Anna Zoological Park, Vandalur (12.8798 N, 80.0815 E, its entrance side): the compound's
## front goes on the nearest free road frontage within `ZOO_SLIDE` of that point, over any mapped
## buildings (cleared via `terminus_pads.json`).
const ZOO: Array = ["Arignar Anna Zoological Park", "அறிஞர் அண்ணா விலங்கியல் பூங்கா"]
const ZOO_LAT_LNG := Vector2(12.8798, 80.0815)
const ZOO_SLIDE := 400.0


func _zoo() -> void:
	_named(["zoo"], [[ZOO[0], ZOO[1], _world(ZOO_LAT_LNG)]], ZOO_SLIDE, 8.0)


## Places fronting a road near each anchor.
func _beside(kind: String, anchors: Array[Vector2], spacing: float, slide: float, step: float) -> void:
	var k: PlaceCatalog.Kind = catalog.kinds[kind]
	var tried := 0
	for a in anchors:
		if not source.get_bounds().has_point(a) or not _apart(kind, a, spacing):
			continue
		tried += 1
		var site := plots.beside_road(k, a, slide, step)
		if site != null and _apart(kind, site.centre(), spacing):
			_keep(kind, site)
	print("bake_sites: %s: %d of %d anchors tried (%d given)" % [kind, _n(kind), tried, anchors.size()])


## Places lying inside an area (park, beach), facing the nearest road or walk.
func _inside(kind: String, points: Array[Vector2], spacing: float, max_road: float) -> void:
	var k: PlaceCatalog.Kind = catalog.kinds[kind]
	var tried := 0
	for p in points:
		if not _apart(kind, p, spacing):
			continue
		tried += 1
		var site := plots.facing_road(k, p, max_road)
		if site != null:
			_keep(kind, site)
	print("bake_sites: %s: %d of %d points tried (%d given)" % [kind, _n(kind), tried, points.size()])


## The shore shrine: on the southernmost sand that holds it, its front to the land.
func _shrine(beaches: Array[Vector2]) -> void:
	var k: PlaceCatalog.Kind = catalog.kinds["shore_shrine"]
	var order := beaches.duplicate()
	order.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y)
	for p: Vector2 in order:
		var site := plots.facing_road(k, p, 600.0)
		if site != null:
			_keep("shore_shrine", site)
			break
	print("bake_sites: shore_shrine: %d" % _n("shore_shrine"))


# --- the Marina (G-558) -----------------------------------------------------------------------

## The Marina's sand from the Cooum mouth to the lighthouse, and the Loop Road's from the lighthouse
## to Foreshore Estate (world metres, read off the map: Chepauk 7908, 2278; the lighthouse
## 7508, 5037; Foreshore Estate 7320, 6680).
const MARINA_Z := Vector2(1800.0, 5000.0)
const LOOP_Z := Vector2(5100.0, 6700.0)
const MARINA_X := Vector2(7300.0, 8600.0)


func _coast_distance(p: Vector2) -> float:
	var sea := source.get_sea()
	if sea == null or sea.coast.size() < 2:
		return INF
	var best := INF
	for i in range(sea.coast.size() - 1):
		var a := sea.coast[i]
		var b := sea.coast[i + 1]
		if absf(a.y - p.y) > 2000.0 and absf(b.y - p.y) > 2000.0:
			continue
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return best


## Sand points of a stretch whose distance to the waterline lies in `band` metres.
func _band(beaches: Array[Vector2], z_range: Vector2, band: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in beaches:
		if p.x < MARINA_X.x or p.x > MARINA_X.y or p.y < z_range.x or p.y > z_range.y:
			continue
		var d := _coast_distance(p)
		if d >= band.x and d <= band.y:
			out.append(p)
	return out


## Places of `kind` on the given sand points, `spacing` apart, facing the promenade or road.
func _on_sand(kind: String, points: Array[Vector2], spacing: float, max_road: float) -> void:
	if not catalog.kinds.has(kind):
		print("bake_sites: no kind %s (not built yet)" % kind)
		return
	var k: PlaceCatalog.Kind = catalog.kinds[kind]
	for p in points:
		if not _apart(kind, p, spacing):
			continue
		var site := plots.facing_road(k, p, max_road)
		if site != null:
			_keep(kind, site)
	print("bake_sites: %s: %d" % [kind, _n(kind)])


## The Marina's rides, games and food on the dry sand, boats near the water, fish on the Loop Road.
func _marina(beaches: Array[Vector2]) -> void:
	var dry := _band(beaches, MARINA_Z, Vector2(70.0, 260.0))
	_on_sand("marina_wheel", dry, 500.0, 400.0)
	_on_sand("marina_carousel", dry, 350.0, 400.0)
	_on_sand("marina_games", dry, 250.0, 400.0)
	_on_sand("marina_corn", dry, 180.0, 400.0)
	var wet := _band(beaches, Vector2(MARINA_Z.x, LOOP_Z.y), Vector2(18.0, 45.0))
	_on_sand("marina_boats", wet, 160.0, 400.0)
	var loop := _band(beaches, LOOP_Z, Vector2(50.0, 400.0))
	# The landward edge first: the stalls stand by the road.
	loop.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	_on_sand("marina_fish_stalls", loop, 70.0, 40.0)
