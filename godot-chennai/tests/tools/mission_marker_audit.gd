class_name MissionMarkerAudit
extends RefCounted
## Every mission, story and city-job marker measured against the regional world's roads and
## buildings (the city the game plays), the part of "can a player get there" that the flat
## `MissionsGround` of `MissionBot` cannot see: a vehicle marker must reach a drivable carriageway, no
## marker or waiting spot may sit inside a building, a waiting spot must be a short walk from its
## stop, a chase or tail route must run on roads. Extends `test_content_on_map.gd` (stages and jobs)
## to the extras, the campaign and the stories. Not a test file.

const VEHICLES: Array[String] = ["car", "auto", "bike", "ambulance", "bus"]
## A waiting spot further than this beyond the stop's radius is not a short walk (as the map test).
const KERB_WALK := 22.0
## A chase or tail route point further than this beyond a road's half width is off the roads.
const PATH_SLACK := 8.0

static var _src: RegionalWorldSource = null
static var _layouts: CityLayouts = null
static var _chunks: Dictionary = {}


static func _layout(p: Vector2) -> CityLayout:
	if _src == null:
		_src = RegionalWorldSource.new()
		_src.open_index()
		_layouts = CityLayouts.create(_src)
	return _layouts.layout_for(_src.cell_at(p))


static func _inside_building(p: Vector2) -> bool:
	_layout(p)
	var cell := _src.cell_at(p)
	if not _chunks.has(cell):
		_chunks[cell] = _src.read_chunk(cell)
	var chunk := _chunks[cell] as ChunkData
	if chunk == null:
		return false
	for b in chunk.buildings:
		if StreetFurniture.point_in_polygon(p, b.outline):
			return true
	return false


## {distance to the nearest drivable road's centre line, the road} or {} with no road near.
static func _road(p: Vector2) -> Dictionary:
	var lay := _layout(p)
	var hit := lay.nearest_road_point(p)
	if hit.is_empty():
		return {}
	return {"distance": float(hit["distance"]), "road": lay.roads[int(hit["road_index"])]}


## Every marker: [{where, p, radius, need ("vehicle" | "foot" | "any"), kerb (Vector2.INF: none), path}].
static func markers(c: GameContent) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all: Array[MissionData.Mission] = []
	all.append_array(c.missions)
	all.append_array(c.all_extras())
	for m in all:
		for i in m.objectives.size():
			_add_objective(out, "%s #%d" % [m.id, i + 1], m.objectives[i])
	for st in c.stories:
		for i in st.steps.size():
			_add_objective(out, "%s #%d" % [st.id, i + 1], st.steps[i])
	for j in c.jobs:
		for i in j.stops.size():
			var s := j.stops[i]
			var kerb := Vector2.INF
			if s.fare != null:
				kerb = Vector2(s.fare.kerb_x, s.fare.kerb_z)
			elif s.goods != null:
				kerb = Vector2(s.goods.kerb_x, s.goods.kerb_z)
			out.append({"where": "%s stop %d (%s)" % [j.id, i + 1, s.label], "p": Vector2(s.x, s.z), "radius": s.radius, "need": "vehicle", "kerb": kerb, "path": []})
		if j.share != null:
			out.append({"where": "%s route" % j.id, "p": Vector2.INF, "radius": 0.0, "need": "path", "kerb": Vector2.INF, "path": j.share.points})
	return out


static func _add_objective(out: Array[Dictionary], where: String, o: MissionData.Objective) -> void:
	var label := "%s (%s: %s)" % [where, o.type, o.label.left(40)]
	match o.type:
		"reach", "fragile", "hazard_zone", "defeat", "activity":
			var need := "any"
			if o.mode == "foot" or o.type == "activity":
				need = "foot"
			elif VEHICLES.has(o.mode):
				need = "vehicle"
			var kerb := Vector2.INF
			if o.fare != null:
				kerb = Vector2(o.fare.kerb_x, o.fare.kerb_z)
				if o.fare.has_pickup:
					out.append({"where": label + " pick-up", "p": Vector2(o.fare.pickup_x, o.fare.pickup_z), "radius": maxf(o.radius, 14.0), "need": need, "kerb": Vector2.INF, "path": []})
			elif o.goods != null:
				kerb = Vector2(o.goods.kerb_x, o.goods.kerb_z)
			out.append({"where": label, "p": Vector2(o.x, o.z), "radius": o.radius, "need": need, "kerb": kerb, "path": []})
		"chase", "tail":
			out.append({"where": label, "p": Vector2.INF, "radius": o.radius, "need": "path", "kerb": Vector2.INF, "path": o.path})


## Problems found: [{where, problem}].
static func problems(c: GameContent) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for mk in markers(c):
		var where := str(mk["where"])
		var need := str(mk["need"])
		if need == "path":
			var pts: Array = mk["path"]
			var worst := 0.0
			var worst_at := Vector2.ZERO
			var k := 0
			while k < pts.size():
				var p := Vector2(float(pts[k]["x"]), float(pts[k]["z"]))
				var r := _road(p)
				var off := INF if r.is_empty() else float(r["distance"]) - (r["road"] as Road).width / 2.0
				if off > worst:
					worst = off
					worst_at = p
				k += maxi(1, pts.size() / 12)
			if worst > PATH_SLACK:
				out.append({"where": where, "problem": "route point (%.0f, %.0f) is %.0f m off the nearest carriageway" % [worst_at.x, worst_at.y, worst]})
			continue
		var p: Vector2 = mk["p"]
		var radius := float(mk["radius"])
		var r := _road(p)
		if need == "vehicle":
			if r.is_empty():
				out.append({"where": where, "problem": "no drivable road within 640 m"})
			else:
				var road: Road = r["road"]
				var gap := float(r["distance"]) - road.width / 2.0 - radius
				if gap > 0.0:
					out.append({"where": where, "problem": "vehicle marker (r %.0f m) is %.1f m beyond the carriageway of %s" % [radius, gap, road.name if road.name != "" else "an unnamed road"]})
		if _inside_building(p) and (need != "vehicle" or r.is_empty() or float(r["distance"]) > (r["road"] as Road).width / 2.0):
			out.append({"where": where, "problem": "marker centre (%.0f, %.0f) is inside a building" % [p.x, p.y]})
		var kerb: Vector2 = mk["kerb"]
		if kerb != Vector2.INF:
			if _inside_building(kerb):
				out.append({"where": where, "problem": "waiting spot (%.0f, %.0f) is inside a building" % [kerb.x, kerb.y]})
			if kerb.distance_to(p) > radius + KERB_WALK:
				out.append({"where": where, "problem": "waiting spot is %.0f m from the stop (radius %.0f)" % [kerb.distance_to(p), radius]})
	return out


## The report section (markdown lines).
static func report(c: GameContent) -> PackedStringArray:
	var lines := PackedStringArray()
	var list := markers(c)
	var found := problems(c)
	lines.append("## Marker audit against the regional world (%d markers, %d problems)" % [list.size(), found.size()])
	lines.append("")
	if found.is_empty():
		lines.append("No problems: every vehicle marker reaches a carriageway, no marker or waiting spot is inside a building.")
		return lines
	lines.append("| marker | problem |")
	lines.append("|---|---|")
	for f in found:
		lines.append("| %s | %s |" % [str(f["where"]).replace("|", "/"), f["problem"]])
	return lines
