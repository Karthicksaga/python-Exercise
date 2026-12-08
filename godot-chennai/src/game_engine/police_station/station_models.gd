class_name StationModels
extends RefCounted
## The look of a police station (decision G-916), built from a `PoliceStations.Site` on a worker
## thread as one vertex-coloured MeshBuilder (one draw call a station, plus the RDF1 cones and
## sawhorse the layer draws as MultiMeshes). Original shapes from boxes and cylinders: a walled
## compound with an open grille gate, a two-storey block with a porch, sunshades over the windows
## and a black water tank on the roof (as on most Chennai public buildings), bollards and the
## weapon rack. No insignia, emblem, lettering or real colour scheme: the only words are the
## place's own name board, drawn by `PlacePlates` from the map data. Colours are estimates.
## The two larger compounds stand a real building model instead of the block, and the place
## models (building, guard booth, check post: CC BY Sketchfab models with their lettering and
## emblems painted out, G-919) are listed in `Built.models` for the layer to draw.
##
## Frame: the site's (`PoliceStations.Site`): +Z towards the road, +X along it; y up from the ground.

const PLASTER := 0xe6dcc6
const PLASTER_SHADE := 0xd2c7ae
const TRIM := 0x7d3b2c
const PLINTH := 0x4f463d
const CONCRETE := 0xb4aea0
const OPENING := 0x23272c
const GRILLE := 0x3d4247
const GATE_PAINT := 0x2f3a33
const TANK := 0x1f2123
const STEEL := 0x56605a
const RACK_BACK := 0x3e4a3d
const BOLLARD_WHITE := 0xeeeeea
const BOLLARD_BAND := 0x1b1b1b
const STOREY := 3.4
const PARAPET := 0.9


class Built:
	extends RefCounted
	var body := MeshBuilder.new()
	## Solid boxes (site frame): [Transform3D, Vector3 size].
	var solids: Array[Array] = []
	## RDF1 models (site frame): kind -> Array of Transform3D (`RoadWorksLayer.add_props`).
	var props: Dictionary[StringName, Array] = {}
	## Place models (site frame, G-919): id -> Array of Transform3D (`PoliceStationLayer` draws them).
	var models: Dictionary[StringName, Array] = {}


static func build(s: PoliceStations.Site) -> Built:
	var out := Built.new()
	if s.kind == PoliceStations.COMPOUND:
		_compound(out, s)
	for kind: StringName in s.props:
		var list: Array = s.props[kind]
		var yaws: PackedFloat32Array = s.prop_yaws[kind]
		for i in list.size():
			var at: Vector3 = list[i]
			if kind == &"bollard":
				_bollard(out.body, at)
				continue
			if not out.props.has(kind):
				out.props[kind] = []
			out.props[kind].append(Transform3D(Basis(Vector3.UP, yaws[i]), at))
	for m: Array in s.models:
		var id: StringName = m[0]
		var at: Vector3 = m[1]
		var basis := Basis(Vector3.UP, float(m[2]))
		if not out.models.has(id):
			out.models[id] = []
		out.models[id].append(Transform3D(basis, at))
		# One solid box a model: the main block (a porch in front stays open), the booth, the post.
		var size: Vector3 = PoliceStations.MODEL_SIZE[id]
		var main := float(PoliceStations.MAIN_DEPTH.get(id, size.z))
		var centre := at + basis * Vector3(0.0, size.y / 2.0, -(size.z - main) / 2.0)
		var extent := (basis * Vector3(size.x, size.y, main)).abs()
		out.solids.append([Transform3D(Basis.IDENTITY, centre), extent])
	if s.has_rack:
		_rack(out.body, s.rack)
	return out


static func _box(out: Built, lo: Vector3, hi: Vector3, hex: int, solid: bool = false) -> void:
	CityModels.box(out.body, lo, hi, hex)
	if solid:
		out.solids.append([Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), hi - lo])


static func _compound(out: Built, s: PoliceStations.Site) -> void:
	var h := s.front / 2.0
	var d := s.depth
	var t := PoliceStations.WALL_THICK
	var wh := PoliceStations.WALL_HEIGHT
	var g0 := s.gate_x - PoliceStations.GATE_WIDTH / 2.0
	var g1 := s.gate_x + PoliceStations.GATE_WIDTH / 2.0
	# Boundary wall: front (with the gate), sides and back, a darker coping on top.
	var runs: Array[Array] = [
		[Vector3(-h, 0, -t), Vector3(g0, wh, 0)],
		[Vector3(g1, 0, -t), Vector3(h, wh, 0)],
		[Vector3(-h, 0, -d), Vector3(-h + t, wh, -t)],
		[Vector3(h - t, 0, -d), Vector3(h, wh, -t)],
		[Vector3(-h + t, 0, -d), Vector3(h - t, wh, -d + t)],
	]
	for r: Array in runs:
		var lo: Vector3 = r[0]
		var hi: Vector3 = r[1]
		_box(out, lo, Vector3(hi.x, 0.35, hi.z), PLINTH)
		_box(out, Vector3(lo.x, 0.35, lo.z), hi, PLASTER, false)
		_box(out, Vector3(lo.x - 0.03, wh, lo.z - 0.03), Vector3(hi.x + 0.03, wh + 0.08, hi.z + 0.03), TRIM)
		out.solids.append([Transform3D(Basis.IDENTITY, (lo + Vector3(hi.x, wh, hi.z)) * 0.5), Vector3(hi.x - lo.x, wh, hi.z - lo.z)])
	# Gate posts and the two grille leaves swung open into the yard.
	for x: float in [g0 - 0.25, g1 + 0.25]:
		_box(out, Vector3(x - 0.25, 0, -0.45), Vector3(x + 0.25, 2.1, 0.05), PLASTER_SHADE, true)
		_box(out, Vector3(x - 0.3, 2.1, -0.5), Vector3(x + 0.3, 2.25, 0.1), TRIM)
	for side: float in [-1.0, 1.0]:
		var hinge_x := g0 if side < 0.0 else g1
		_leaf(out.body, Vector3(hinge_x, 0.0, -0.25), side)
	if s.model == &"":
		_block(out, s)


## The scripted block at the back of the smallest compound: two storeys, a plinth, sunshades, a
## parapet, the porch, a water tank on the roof.
static func _block(out: Built, s: PoliceStations.Site) -> void:
	var h := s.front / 2.0
	var d := s.depth
	var bx := minf(7.5, h - 1.2)
	var bz0 := -d + 0.6
	var bz1 := bz0 + PoliceStations.BLOCK_DEPTH
	var top := STOREY * 2.0
	_box(out, Vector3(-bx, 0, bz0), Vector3(bx, 0.45, bz1), PLINTH)
	_box(out, Vector3(-bx, 0.45, bz0), Vector3(bx, top, bz1), PLASTER)
	out.solids.append([Transform3D(Basis.IDENTITY, Vector3(0, top / 2.0, (bz0 + bz1) / 2.0)), Vector3(bx * 2.0, top, bz1 - bz0)])
	# Floor band and parapet with its coping.
	_box(out, Vector3(-bx - 0.05, STOREY - 0.12, bz0 - 0.05), Vector3(bx + 0.05, STOREY + 0.12, bz1 + 0.05), TRIM)
	_box(out, Vector3(-bx, top, bz0), Vector3(bx, top + PARAPET, bz0 + 0.18), PLASTER_SHADE)
	_box(out, Vector3(-bx, top, bz1 - 0.18), Vector3(bx, top + PARAPET, bz1), PLASTER_SHADE)
	_box(out, Vector3(-bx, top, bz0 + 0.18), Vector3(-bx + 0.18, top + PARAPET, bz1 - 0.18), PLASTER_SHADE)
	_box(out, Vector3(bx - 0.18, top, bz0 + 0.18), Vector3(bx, top + PARAPET, bz1 - 0.18), PLASTER_SHADE)
	_box(out, Vector3(-bx - 0.04, top + PARAPET, bz1 - 0.22), Vector3(bx + 0.04, top + PARAPET + 0.07, bz1 + 0.04), TRIM)
	# Windows on the road face: dark openings with a grille bar and a concrete sunshade.
	var cols := maxi(3, floori(bx * 2.0 / 2.6))
	for floor_i in 2:
		var y0 := 0.95 + floor_i * STOREY
		for c in cols:
			var x := -bx + (c + 0.5) * (bx * 2.0 / cols)
			if floor_i == 0 and absf(x) < 1.6:
				continue  # the door under the porch
			_box(out, Vector3(x - 0.55, y0, bz1), Vector3(x + 0.55, y0 + 1.3, bz1 + 0.02), OPENING)
			_box(out, Vector3(x - 0.55, y0 + 0.62, bz1 + 0.02), Vector3(x + 0.55, y0 + 0.68, bz1 + 0.05), GRILLE)
			_box(out, Vector3(x - 0.7, y0 + 1.42, bz1), Vector3(x + 0.7, y0 + 1.5, bz1 + 0.5), CONCRETE)
	# Side windows (two a floor each side).
	for floor_i in 2:
		var y0 := 0.95 + floor_i * STOREY
		for sx: float in [-1.0, 1.0]:
			for z: float in [bz0 + 2.2, bz1 - 2.2]:
				var xf := sx * (bx + 0.01)
				_box(out, Vector3(minf(xf, xf + sx * 0.02), y0, z - 0.5), Vector3(maxf(xf, xf + sx * 0.02), y0 + 1.2, z + 0.5), OPENING)
	# The door and the porch: four columns and a flat roof.
	_box(out, Vector3(-0.8, 0.45, bz1), Vector3(0.8, 2.6, bz1 + 0.03), OPENING)
	var pz := bz1 + 2.6
	for x: float in [-2.2, -0.9, 0.9, 2.2]:
		_box(out, Vector3(x - 0.15, 0, pz - 0.3), Vector3(x + 0.15, 3.05, pz), PLASTER_SHADE, absf(x) > 1.0)
	_box(out, Vector3(-2.6, 3.05, bz1), Vector3(2.6, 3.3, pz + 0.2), CONCRETE)
	_box(out, Vector3(-2.6, 3.3, pz), Vector3(2.6, 3.55, pz + 0.2), TRIM)
	# A water tank on a low stand on the roof.
	_box(out, Vector3(bx - 3.0, top, bz0 + 1.2), Vector3(bx - 1.2, top + 0.4, bz0 + 3.0), CONCRETE)
	WorksModels._cylinder(out.body, Vector3(bx - 2.1, top + 1.1, bz0 + 2.1), Vector3.UP, 0.75, 0.7, 10, TANK)


## One grille leaf of the gate, hinged at `hinge` and swung open 80 degrees into the yard.
static func _leaf(b: MeshBuilder, hinge: Vector3, side: float) -> void:
	var w := PoliceStations.GATE_WIDTH / 2.0 - 0.1
	var a := deg_to_rad(80.0)
	# Along the leaf: from the hinge towards the gate's middle, turned into the yard (-Z).
	var dir := Vector3(-side * cos(a), 0.0, -sin(a))
	var leaf := MeshBuilder.new()
	CityModels.box(leaf, Vector3(0, 0.12, -0.03), Vector3(w, 0.2, 0.03), GATE_PAINT)
	CityModels.box(leaf, Vector3(0, 1.62, -0.03), Vector3(w, 1.7, 0.03), GATE_PAINT)
	CityModels.box(leaf, Vector3(0, 0.12, -0.03), Vector3(0.08, 1.7, 0.03), GATE_PAINT)
	CityModels.box(leaf, Vector3(w - 0.08, 0.12, -0.03), Vector3(w, 1.7, 0.03), GATE_PAINT)
	var bars := 7
	for k in bars:
		var x := (k + 1) * w / (bars + 1)
		CityModels.box(leaf, Vector3(x - 0.015, 0.2, -0.015), Vector3(x + 0.015, 1.62, 0.015), GATE_PAINT)
	var x_axis := dir
	var z_axis := x_axis.cross(Vector3.UP).normalized()
	b.append(leaf, Transform3D(Basis(x_axis, Vector3.UP, z_axis), hinge))


static func _bollard(b: MeshBuilder, at: Vector3) -> void:
	CityModels.box(b, at + Vector3(-0.09, 0.0, -0.09), at + Vector3(0.09, 0.8, 0.09), BOLLARD_WHITE, 0.01)
	CityModels.box(b, at + Vector3(-0.092, 0.5, -0.092), at + Vector3(0.092, 0.6, 0.092), BOLLARD_BAND)


## The weapon rack: a steel stand with a dark backboard and three pegs, facing +Z; the pickup's
## ring and turning weapon (`ArmsWiring`) stand in front of it.
static func _rack(b: MeshBuilder, at: Vector3) -> void:
	CityModels.box(b, at + Vector3(-0.6, 0.0, -0.22), at + Vector3(0.6, 0.08, 0.22), STEEL)
	for x: float in [-0.55, 0.55]:
		CityModels.box(b, at + Vector3(x - 0.04, 0.08, -0.18), at + Vector3(x + 0.04, 1.55, -0.1), STEEL)
	CityModels.box(b, at + Vector3(-0.52, 0.3, -0.18), at + Vector3(0.52, 1.5, -0.14), RACK_BACK)
	CityModels.box(b, at + Vector3(-0.6, 1.55, -0.22), at + Vector3(0.6, 1.6, 0.1), STEEL)
	for x: float in [-0.3, 0.0, 0.3]:
		CityModels.box(b, at + Vector3(x - 0.02, 1.1, -0.14), at + Vector3(x + 0.02, 1.14, 0.05), STEEL)
		CityModels.box(b, at + Vector3(x - 0.05, 0.08, -0.14), at + Vector3(x + 0.05, 0.16, 0.06), STEEL)
