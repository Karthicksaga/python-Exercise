class_name HospitalSites
extends RefCounted
## The built hospitals of the world (decision G-1350): where each stands
## (`assets/buildings/hospital/sites.json`, planned from the world data by
## `tools/places/plan_hospitals.gd`), what of it is solid (`hospital.json`, written by the Blender
## script with the model) and what the streamed city leaves out under it: mapped buildings, trees,
## street objects, boards. The player wakes at `Site.wake()` after a knock-out (`RespawnPlaces`).
## Plain data: read once, then safe on worker threads.
##
## Frame (as `PoliceStations.Site`): `centre` is the middle of the front wall's road face, local
## +Z points out to the road, +X along it; the compound runs from z = 0 to z = -DEPTH.

const DIR := "res://assets/buildings/hospital/"
const SITES := DIR + "sites.json"
const MANIFEST := DIR + "hospital.json"
const FRONT := 36.0
const DEPTH := 34.0
## The front gate's width, and where the player wakes: the open forecourt before the porch.
const GATE_WIDTH := 9.0
const WAKE := Vector3(0.0, 0.0, -9.5)
## What the city keeps out round the compound wall (metres).
const MARGIN := 1.0
## Before the gate the footpath is kept clear too (no tree or pole in the way): how far out from
## the front wall, and half its width.
const APRON := 5.0
const APRON_HALF := GATE_WIDTH / 2.0 + 1.5


class Site:
	extends RefCounted
	var id: String = ""
	var centre: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	## The content place this hospital is (&"": none): its name is shown on the knock-out panel.
	var place: String = ""
	## The names painted on the boards (invented or generic).
	var name_en: String = ""
	var name_ta: String = ""

	func axis_x() -> Vector2:
		return Vector2(cos(yaw), -sin(yaw))

	func axis_z() -> Vector2:
		return Vector2(sin(yaw), cos(yaw))

	## World point (metres) of a local point.
	func to_world(local: Vector3) -> Vector2:
		return centre + axis_x() * local.x + axis_z() * local.z

	## The compound's outline as world points, `grow` metres out on every side.
	func outline(grow: float = 0.0) -> PackedVector2Array:
		var h := HospitalSites.FRONT / 2.0 + grow
		var back := -HospitalSites.DEPTH - grow
		return PackedVector2Array([to_world(Vector3(-h, 0, grow)), to_world(Vector3(h, 0, grow)), to_world(Vector3(h, 0, back)), to_world(Vector3(-h, 0, back))])

	## The axis-aligned box round `outline(grow)`.
	func box(grow: float = 0.0) -> Rect2:
		var ring := outline(grow)
		var r := Rect2(ring[0], Vector2.ZERO)
		for p in ring:
			r = r.expand(p)
		return r

	## Whether `p` is in the compound (grown by `grow`) or on the clear apron before the gate.
	func covers(p: Vector2, grow: float = HospitalSites.MARGIN) -> bool:
		var d := p - centre
		var ahead := d.dot(axis_z())
		if ahead >= 0.0 and ahead <= HospitalSites.APRON and absf(d.dot(axis_x())) <= HospitalSites.APRON_HALF:
			return true
		return box(grow).has_point(p) and Geometry2D.is_point_in_polygon(p, outline(grow))

	## Where a knocked-out player wakes (world metres).
	func wake() -> Vector2:
		return to_world(HospitalSites.WAKE)

	## The player's yaw there: facing out of the gate to the street.
	func wake_yaw() -> float:
		return wrapf(yaw + PI, -PI, PI)


static var _all: Array[Site] = []
static var _loaded := false
static var _lock := Mutex.new()


static func from_dict(d: Dictionary) -> Site:
	var s := Site.new()
	s.id = str(d.get("id", ""))
	s.centre = Vector2(float(d.get("x", 0.0)), float(d.get("z", 0.0)))
	s.yaw = float(d.get("yaw", 0.0))
	s.place = str(d.get("place", ""))
	s.name_en = str(d.get("name_en", ""))
	s.name_ta = str(d.get("name_ta", ""))
	return s


## Every site of `sites.json` (read once).
static func all() -> Array[Site]:
	_lock.lock()
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SITES))
		if parsed is Dictionary:
			for d: Variant in (parsed as Dictionary).get("sites", []) as Array:
				_all.append(from_dict(d as Dictionary))
	_lock.unlock()
	return _all


## The sites that touch a square of the world (metres).
static func in_square(sites: Array[Site], square: Rect2) -> Array[Site]:
	var out: Array[Site] = []
	for s in sites:
		if s.box(MARGIN).intersects(square):
			out.append(s)
	return out


## Whether a footprint reaches into a compound outline (`box`: the outline's box, a quick reject).
static func touches(outline: PackedVector2Array, box: Rect2, ring: PackedVector2Array) -> bool:
	if ring.size() < 3:
		return false
	var r := Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		r = r.expand(p)
	return r.intersects(box) and not Geometry2D.intersect_polygons(outline, ring).is_empty()


## `buildings` without those any of `sites` stands on.
static func without_buildings(buildings: Array[Building], sites: Array[Site]) -> Array[Building]:
	if sites.is_empty():
		return buildings
	var kept: Array[Building] = []
	for b in buildings:
		var under := false
		for s in sites:
			if touches(s.outline(MARGIN), s.box(MARGIN), b.outline):
				under = true
				break
		if not under:
			kept.append(b)
	return kept


## Whether a point stands inside any of `sites` (`grow` metres round the wall).
static func covered(sites: Array[Site], p: Vector2, grow: float = MARGIN) -> bool:
	for s in sites:
		if s.covers(p, grow):
			return true
	return false


## The respawn entries of the sites ({x, z, yaw, place, name}), for `RespawnPlaces`.
static func respawn_entries(sites: Array[Site] = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in (sites if not sites.is_empty() else all()):
		var at := s.wake()
		out.append({"x": at.x, "z": at.y, "yaw": s.wake_yaw(), "place": s.place, "id": s.id})
	return out


## The solid boxes of the model, site frame: [[centre Vector3, size Vector3]] (from the manifest).
static func solids() -> Array[Array]:
	var out: Array[Array] = []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not parsed is Dictionary:
		return out
	for e: Variant in (parsed as Dictionary).get("solids", []) as Array:
		var v: Array = e
		out.append([Vector3(float(v[0]), float(v[1]), float(v[2])), Vector3(float(v[3]), float(v[4]), float(v[5]))])
	return out
