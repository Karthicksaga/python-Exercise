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

const OUT := "res://data/places/sites.json"
## Latitude and longitude of the wholesale market's district (Koyambedu), a fixed anchor.
const KOYAMBEDU := Vector2(13.0694, 80.1948)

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


func _keep(kind: String, site: PlaceCatalog.Site) -> void:
	var s := catalog.add_site(site.kind, site.origin, site.yaw, _area_name(site.origin))
	plots.taken.append(s)
	if not by_kind.has(kind):
		by_kind[kind] = []
	by_kind[kind].append(s)
	rows.append([kind, snappedf(s.origin.x, 0.1), snappedf(s.origin.y, 0.1), snappedf(rad_to_deg(s.yaw), 0.1), s.area, "", ""])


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
