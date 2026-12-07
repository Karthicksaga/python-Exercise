class_name StationView
extends Node3D
## The stations near the player (G-329, look G-560): for each drawn platform (`StationLayout`) the
## deck along the curve of the track in the owner's approved suburban-station look (`StationKit`:
## the prototype's photo atlas, red-and-white edge, tactile line, gable sheet shelter, benches,
## picket fence), the foot-over-bridge and booking office the layout places, yellow name boards
## (Tamil above English, the Indian Railways colour scheme: plain yellow with black letters, no
## emblem), "PF n" signs by each edge, the live departure board (G-563), the stop board for drivers
## and a starter signal. The MRTS's platforms stand on the viaduct with a stair down to the street.
## Built on a worker thread when within `load_distance`, solid (deck, ramps, stairs, FOB, office,
## benches), freed beyond `unload_distance`. Words are `Label3D`s drawn only near.
##
## Tamil station names are as mapped in OSM, or transliterations marked in `world/rail/RAIL.md`:
## **needs native review**.

const BOARD_TEXT := Color(0.06, 0.06, 0.06)
## Starter signal lamps, top to bottom: red, yellow, green.
const LAMPS: Array[Color] = [Color(1, 0.15, 0.1), Color(1, 0.75, 0.15), Color(0.2, 1, 0.45)]
## The departure board's colours (an LED board: red-orange header, amber rows) and how often it
## changes language when both are shown (seconds).
const DEP_HEADER := Color(1.0, 0.36, 0.22)
const DEP_ROWS := Color(1.0, 0.68, 0.18)
const LANGUAGE_EVERY := 4.0
## Words smaller than a name board are drawn only this near (they cannot be read further away).
const SMALL_TEXT_RANGE := 55.0

@export var load_distance: float = 380.0
@export var unload_distance: float = 460.0
@export var board_range: float = 140.0

var platforms: Array[StationLayout.Platform] = []
var materials: RailMaterials
var focus: Vector2 = Vector2.ZERO
var active: bool = false
## Half the length of a drawn train per line (for the drivers' stop boards).
var half_train: Dictionary[String, float] = {}
var stats := {"shown": 0, "built": 0, "triangles": 0}

var _nodes: Dictionary[int, Node3D] = {}
var _tasks: Dictionary[int, BackgroundTask] = {}
## Per shown platform: its departure boards' labels, [header, pf, to, due, arrives] per face.
var _departure_boards: Dictionary[int, Array] = {}
var _signals: Dictionary[int, Array] = {}
var _font: Font = null


class Built:
	extends RefCounted
	var index: int = 0
	var centre: Vector2
	var base: float = 0.0
	var mesh: ArrayMesh = null
	var faces: PackedVector3Array = PackedVector3Array()
	var signs: Array[StationKit.Sign] = []
	var triangles: int = 0


func setup(list: Array[StationLayout.Platform], mats: RailMaterials, font: Font) -> void:
	platforms = list
	materials = mats
	_font = font
	# The platforms' centres, once: the regional network has 250 platforms (G-461) and `step`
	# runs every frame.
	_centres.clear()
	for p in platforms:
		_centres.append(p.line.path.at(p.stop.s).point())
	active = true


var _centres := PackedVector2Array()


func _process(_delta: float) -> void:
	if active:
		step()


func step() -> void:
	for i in platforms.size():
		var d := _centres[i].distance_to(focus)
		var p := platforms[i]
		if d < load_distance and not _nodes.has(i) and not _tasks.has(i) and _tasks.size() < 2:
			var opaque := materials.station
			var cut := materials.station_cut
			var halves: Array[float] = []
			for sv in p.services:
				halves.append(float(half_train.get(sv.line.id, 45.0)))
			_tasks[i] = BackgroundTask.start(func() -> Built: return build(p, i, opaque, cut, halves))
		elif d > unload_distance and _nodes.has(i):
			_nodes[i].queue_free()
			_nodes.erase(i)
			_departure_boards.erase(i)
			_signals.erase(i)
	var added := false
	for i: int in _tasks.keys():
		if added:
			break
		if _tasks[i].is_done():
			var built := _tasks[i].result() as Built
			_tasks.erase(i)
			if built != null:
				_show(built)
				added = true
	stats["shown"] = _nodes.size()


func shown() -> int:
	return _nodes.size()


## True once a platform of the station `station_id` is built and in the scene.
func shown_station(station_id: String) -> bool:
	for i: int in _nodes.keys():
		if platforms[i].station.id == station_id:
			return true
	return false


## The platform's geometry (worker thread): `StationKit` in the atlas materials, the solid faces and
## where the words go. `half_trains`: each service's train half length (the stop boards).
static func build(p: StationLayout.Platform, index: int, opaque: Material, cut: Material, half_trains: Array[float]) -> Built:
	var kit := StationKit.new(p)
	kit.build_platform(half_trains)
	var out := Built.new()
	out.index = index
	out.centre = kit.centre
	out.base = kit.base
	out.mesh = kit.commit(opaque, cut)
	out.faces = kit.faces
	out.signs = kit.signs
	out.triangles = kit.triangle_count()
	return out


func _show(built: Built) -> void:
	var p := platforms[built.index]
	var holder := Node3D.new()
	holder.name = "Platform_%s" % p.key.replace(":", "_")
	holder.position = WorldOrigin.to_scene(built.centre)
	holder.add_to_group(WorldOrigin.GROUP)
	if built.mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "Station"
		mi.mesh = built.mesh
		mi.visibility_range_end = load_distance + 40.0
		holder.add_child(mi)
	if not built.faces.is_empty():
		const MAX_VERTS := 1200 * 3
		for off in range(0, built.faces.size(), MAX_VERTS):
			var body := StaticBody3D.new()
			body.name = "Solid" if off == 0 else "Solid_%d" % (off / MAX_VERTS)
			body.collision_layer = 1  # LAYER_WORLD (G-64)
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(built.faces.slice(off, mini(off + MAX_VERTS, built.faces.size())))
			var cs := CollisionShape3D.new()
			cs.shape = shape
			body.add_child(cs)
			holder.add_child(body)
	var name_text := "%s\n%s" % [p.station.name_ta, p.station.name.to_upper()] if p.station.name_ta != "" else p.station.name.to_upper()
	var boards: Array = [[], []]
	for s in built.signs:
		match s.kind:
			&"name":
				var l := _label(s.xf, name_text, 30, BOARD_TEXT, board_range)
				holder.add_child(l)
			&"pf":
				var l := _label(s.xf, Tr.lang("rail.board.pf", "en", [s.number]), 26, Color(0.97, 0.97, 0.97), SMALL_TEXT_RANGE)
				l.name = "PF_%d" % s.number
				holder.add_child(l)
			&"office":
				var words := "%s\n%s" % [Tr.lang("rail.board.booking_office", "ta"), Tr.lang("rail.board.booking_office", "en")]
				var l := _label(s.xf, words, 30, BOARD_TEXT, board_range)
				l.name = "BookingOffice"
				holder.add_child(l)
			&"departure":
				boards[s.side] = _departure_face(holder, s.xf)
	_departure_boards[built.index] = boards
	# Starter signal lamps (unlit spheres, one on per aspect).
	var lamps: Array = []
	for sv in p.services:
		var dir := 1.0 if sv.line == p.line else -1.0
		var half_len: float = half_train.get(sv.line.id, 45.0)
		var sig := dir * half_len + dir * CabDrive.SIGNAL_AHEAD
		var sw := sv.track - float(sv.inward) * 2.4
		var lamp_set: Array[Node3D] = []
		for k in 3:
			var lamp := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.11
			sphere.height = 0.22
			sphere.radial_segments = 8
			sphere.rings = 4
			lamp.mesh = sphere
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = LAMPS[k]
			lamp.material_override = m
			var at := p.world(sig, sw)
			var yaw := p.line.path.at(p.stop.s + sig).yaw + (0.0 if dir > 0 else PI)
			var facing := Vector3(-sin(yaw), 0, -cos(yaw))
			lamp.position = Vector3(at.x - built.centre.x, built.base + 4.95 - k * 0.27, at.y - built.centre.y) - facing * 0.07
			lamp.visibility_range_end = 400.0
			lamp.visible = k == 2
			holder.add_child(lamp)
			lamp_set.append(lamp)
		lamps.append([sv, lamp_set])
	_signals[built.index] = lamps
	add_child(holder)
	_nodes[built.index] = holder
	stats["built"] = int(stats["built"]) + 1
	stats["triangles"] = built.triangles


## One face of the departure board: the header across the top and four columns under it.
func _departure_face(holder: Node3D, xf: Transform3D) -> Array:
	var out: Array = []
	var header := _label(xf.translated_local(Vector3(0, 0.5, 0)), "", 19, DEP_HEADER, SMALL_TEXT_RANGE)
	out.append(header)
	# Columns (x across the board from its middle): PF, TO, DUE, ARRIVES.
	for x: float in [-1.6, -1.22, 0.12, 0.78]:
		var l := _label(xf.translated_local(Vector3(x, 0.33, 0)), "", 16, DEP_ROWS, SMALL_TEXT_RANGE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.line_spacing = 2.0
		out.append(l)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for l: Label3D in out:
		l.name = "Departure_%d" % holder.get_child_count()
		holder.add_child(l)
	return out


func _label(xf: Transform3D, text: String, size: int, color: Color, reach: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = _font
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.visibility_range_end = reach
	l.line_spacing = -6.0
	l.transform = xf
	return l


## The language a board shows now: the display mode's, alternating English and Tamil every
## LANGUAGE_EVERY seconds when both are shown (as Chennai's LED boards do).
static func board_locale(clock: float) -> String:
	if Tr.mode == Tr.Mode.ENGLISH:
		return "en"
	if Tr.mode == Tr.Mode.TAMIL:
		return "ta"
	return "en" if fmod(clock, LANGUAGE_EVERY * 2.0) < LANGUAGE_EVERY else "ta"


## Live boards near the player: the departure boards' text and the signals' aspects. `counts`:
## platforms per station id (the boards say how many the station has).
func refresh(clock: float, hour: float, standing: Dictionary[String, bool], counts: Dictionary[String, int] = {}) -> void:
	var locale := board_locale(clock)
	for i: int in _departure_boards.keys():
		var p := platforms[i]
		if _centres[i].distance_to(focus) > board_range:
			continue
		var board := StationLayout.board(p, clock, hour, int(counts.get(p.station.id, p.services.size())), locale)
		for face: Array in _departure_boards[i]:
			if face.size() < 5:
				continue
			(face[0] as Label3D).text = board.header
			(face[1] as Label3D).text = "\n".join(board.pf)
			(face[2] as Label3D).text = "\n".join(board.to)
			(face[3] as Label3D).text = "\n".join(board.due)
			(face[4] as Label3D).text = "\n".join(board.arrives)
	for i: int in _signals.keys():
		for pair: Array in _signals[i]:
			var sv := pair[0] as StationLayout.Service
			var lamps: Array = pair[1]
			var red := standing.has("%s:%d" % [sv.line.id, sv.stop])
			(lamps[0] as Node3D).visible = red
			(lamps[1] as Node3D).visible = false
			(lamps[2] as Node3D).visible = not red


## The departure board's text as drawn on platform `i`'s first face (tests), one line per row.
func departure_text(i: int) -> String:
	if not _departure_boards.has(i):
		return ""
	var face: Array = (_departure_boards[i] as Array)[0]
	if face.size() < 5:
		return ""
	var lines := PackedStringArray([(face[0] as Label3D).text])
	var cols: Array[PackedStringArray] = []
	for k in range(1, 5):
		cols.append((face[k] as Label3D).text.split("\n"))
	for r in cols[0].size():
		var row := PackedStringArray()
		for c in cols:
			row.append(c[r] if r < c.size() else "")
		lines.append("  ".join(row))
	return "\n".join(lines)


## The index of the shown platform nearest `at` (tests), or -1.
func nearest_shown(at: Vector2) -> int:
	var best := -1
	for i: int in _nodes.keys():
		if best < 0 or _centres[i].distance_to(at) < _centres[best].distance_to(at):
			best = i
	return best


## The node of a shown platform (tests), or null.
func node_of(i: int) -> Node3D:
	return _nodes.get(i, null)
