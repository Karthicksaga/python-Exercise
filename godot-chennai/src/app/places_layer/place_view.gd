class_name PlaceView
extends Node3D
## One place standing in the city (G-550): its model and collision at the site, the words on its
## boards (Tamil above English, G-551), the plates on its tables, and its people (G-554): sellers
## behind their counters, customers standing, sitting on the benches and chairs, eating, sipping
## tea, talking, carrying a bag, walking the park's loop. `PlacesLayer` makes and frees the views
## as the player moves, decides which people are drawn and gives them their figures.

## Height of the hip joints above a figure's origin when seated (the streets' convention).
const SEAT_HIP := CityLife.SEAT_HIP
## The hip joints rest this far above a seat's top, metres.
const HIP_ABOVE_SEAT := 0.09
## Lift of the model over the drawn ground, metres (its floors must not flicker with the earth).
const LIFT := 0.02
## Board colours by names pool: [board, letters].
const BOARD_COLOURS: Dictionary[String, Array] = {
	"tea": [Color(0.1, 0.33, 0.2), Color(0.98, 0.95, 0.82)],
	"mess": [Color(0.47, 0.1, 0.1), Color(1.0, 0.86, 0.3)],
	"market": [Color(0.12, 0.3, 0.6), Color(0.98, 0.98, 0.96)],
	"beach": [Color(0.09, 0.1, 0.1), Color(0.95, 0.95, 0.9)],
	"bus_stand": [Color(0.12, 0.31, 0.63), Color(0.97, 0.97, 0.95)],
	"park": [Color(0.11, 0.31, 0.61), Color(0.97, 0.97, 0.95)],
	"raatinam": [Color(0.72, 0.1, 0.12), Color(1.0, 0.88, 0.25)],
	"carousel": [Color(0.12, 0.25, 0.62), Color(1.0, 0.95, 0.4)],
	"games": [Color(0.95, 0.78, 0.12), Color(0.12, 0.1, 0.1)],
	"corn": [Color(0.1, 0.38, 0.2), Color(1.0, 0.96, 0.82)],
	"fish": [Color(0.08, 0.36, 0.52), Color(0.98, 0.98, 0.95)],
}
## A market stall's board by its number: [board, letters].
const STALL_COLOURS: Array[Array] = [
	[Color(0.75, 0.13, 0.1), Color(1.0, 0.95, 0.75)], [Color(0.1, 0.4, 0.22), Color(1.0, 1.0, 0.92)],
	[Color(0.95, 0.78, 0.15), Color(0.1, 0.1, 0.1)], [Color(0.13, 0.3, 0.62), Color(1.0, 1.0, 1.0)],
]

var site: PlaceCatalog.Site
var catalog: PlaceCatalog
## Scene height of the model's origin.
var ground_y: float = 0.0
## The figure of each of the kind's people (null: not drawn now).
var figures: Array[PersonView] = []
## Who plays each of them (a cast id; "" nobody).
var cast_ids: PackedStringArray = PackedStringArray()
var _seats: Dictionary[int, SeatPose] = {}
var _glasses: Dictionary[int, MeshInstance3D] = {}
var _labels: Array[Label3D] = []
var _clock: float = 0.0
## The ride (G-557): the turning part, the parts kept level or bobbing, their rest poses, the angle.
var ride_angle: float = 0.0
var _spin: Node3D = null
var _spin_rest: Basis = Basis.IDENTITY
var _hang: Array[Node3D] = []
var _hang_rest: Array[Basis] = []
var _bob: Array[Node3D] = []
var _bob_rest: PackedVector3Array = PackedVector3Array()
## Per ride seat: the node where a rider's figure origin goes (child of its moving part).
var seat_anchors: Array[Node3D] = []
## The ride seats taken by riders of the cast (people after the kind's own), and the player's seat.
var riders: PackedInt32Array = PackedInt32Array()
var player_seat: int = -1
## Riders sit on the ride's seats with their feet this far below the seat top.
const RIDER_FLOOR := 0.42
static var _font: Font = null
static var _dish_meshes: Dictionary[String, ArrayMesh] = {}
static var _prop_material: StandardMaterial3D = null


## The view of a site, its model instanced from `models` (already loaded for the kind).
static func make(place: PlaceCatalog.Site, places: PlaceCatalog, models: PlaceModels, ground: float) -> PlaceView:
	var v := PlaceView.new()
	v.name = "Place_%d_%s" % [place.id, place.kind.id]
	v.site = place
	v.catalog = places
	v.ground_y = ground
	v.add_child(models.instance(place.kind))
	v._find_ride_parts()
	v.figures.resize(v.people_count())
	v.cast_ids.resize(v.people_count())
	v._add_boards()
	v._add_dishes()
	PlaceGreenery.dress(v, place)
	PlaceAnimals.dress(v, place)
	PlaceProps.dress(v, place)
	return v


func _enter_tree() -> void:
	position = WorldOrigin.to_scene(site.origin, ground_y + LIFT)
	rotation.y = site.yaw
	add_to_group(WorldOrigin.GROUP)


# --- words ------------------------------------------------------------------------------------

static func sign_font() -> Font:
	# The default Latin font with the whole Tamil block behind it (any name of the pools draws).
	if _font == null:
		_font = RailFonts.with_tamil()
	return _font


## The lines a board shows: Tamil above English; on a long thin board, both on one line.
static func board_lines(en: String, ta: String, size: Vector2) -> String:
	var english := en.to_upper()
	if ta == "" or ta == en:
		return english
	if english == "":
		return ta
	if size.x / maxf(0.05, size.y) > 7.0:
		return "%s  ·  %s" % [ta, english]
	return "%s\n%s" % [ta, english]


func _add_boards() -> void:
	var font := sign_font()
	for b in site.kind.boards:
		var words := catalog.board_text(site, b)
		var text := board_lines(words[0], words[1], b.size)
		if text == "":
			continue
		var colours: Array = STALL_COLOURS[b.index % STALL_COLOURS.size()] if b.text == &"stall" else BOARD_COLOURS.get(site.kind.name_pool, [Color(0.15, 0.15, 0.17), Color.WHITE])
		var near := b.near if b.near > 0.0 else site.kind.near
		for side: float in ([0.0, PI] if b.both else [0.0]):
			_add_board_face(b, b.yaw + side, text, colours, near, font)


func _add_board_face(b: PlaceCatalog.Board, yaw: float, text: String, colours: Array, near: float, font: Font) -> void:
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var turn := Basis(Vector3.UP, yaw + PI) * Basis(Vector3.RIGHT, -b.tilt)
	var plate := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = b.size
	plate.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_color = colours[0]
	m.roughness = 0.85
	plate.material_override = m
	plate.transform = Transform3D(turn, b.at + forward * 0.012)
	plate.visibility_range_end = near * 2.0
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate)
	var label := Label3D.new()
	label.text = text
	label.font = font
	label.font_size = 64
	label.outline_size = 0
	label.modulate = colours[1]
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.line_spacing = -8.0
	label.pixel_size = fit_pixel_size(font, text, 64, b.size)
	label.transform = Transform3D(turn, b.at + forward * 0.024)
	label.visibility_range_end = near
	add_child(label)
	_labels.append(label)


## The pixel size at which `text` fills a board of `size` metres with a margin.
static func fit_pixel_size(font: Font, text: String, font_size: int, size: Vector2) -> float:
	if font == null:
		return 0.004
	var px := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size)
	if px.x <= 0.0 or px.y <= 0.0:
		return 0.004
	return minf(size.x * 0.9 / px.x, size.y * 0.8 / px.y)


## The boards' texts as drawn (tests).
func board_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for l in _labels:
		out.append(l.text)
	return out


# --- plates on the tables -----------------------------------------------------------------------

static func prop_material() -> StandardMaterial3D:
	if _prop_material == null:
		_prop_material = StandardMaterial3D.new()
		_prop_material.vertex_color_use_as_albedo = true
		_prop_material.roughness = 0.8
	return _prop_material


func _add_dishes() -> void:
	for d in site.kind.dishes:
		if PlaceProps.replaces_dish(str(d[0])):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = dish_mesh(str(d[0]))
		mi.material_override = prop_material()
		mi.position = d[1] as Vector3
		mi.visibility_range_end = 30.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## A served plate of `item` (a few flat shapes in vertex colours; origin on the table top).
static func dish_mesh(item: String) -> ArrayMesh:
	if _dish_meshes.has(item):
		return _dish_meshes[item]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.78, 0.8, 0.82)
	match item:
		"meals":
			# A banana leaf with rice, three small heaps and a tumbler.
			_disc(st, Vector3.ZERO, 0.2, 0.004, Color(0.2, 0.5, 0.18), 6, Vector3(1.5, 1, 1))
			_disc(st, Vector3(-0.05, 0.004, 0.0), 0.085, 0.045, Color(0.96, 0.95, 0.9), 8)
			_disc(st, Vector3(0.12, 0.004, -0.05), 0.035, 0.02, Color(0.8, 0.45, 0.12), 6)
			_disc(st, Vector3(0.13, 0.004, 0.05), 0.035, 0.02, Color(0.45, 0.6, 0.2), 6)
			_disc(st, Vector3(0.22, 0.0, -0.14), 0.035, 0.09, steel, 8)
		"dosa":
			_disc(st, Vector3.ZERO, 0.15, 0.012, steel, 10)
			_disc(st, Vector3(0.0, 0.012, 0.0), 0.085, 0.03, Color(0.82, 0.6, 0.3), 6, Vector3(1.6, 1, 0.55))
			_disc(st, Vector3(0.09, 0.012, 0.08), 0.03, 0.015, Color(0.95, 0.95, 0.9), 6)
			_disc(st, Vector3(0.02, 0.012, 0.1), 0.03, 0.015, Color(0.75, 0.3, 0.1), 6)
		"idli":
			_disc(st, Vector3.ZERO, 0.15, 0.012, steel, 10)
			for q: Vector3 in [Vector3(-0.05, 0.012, -0.03), Vector3(0.05, 0.012, -0.03), Vector3(0.0, 0.012, 0.06)]:
				_disc(st, q, 0.045, 0.025, Color(0.97, 0.97, 0.94), 8)
		"pongal":
			_disc(st, Vector3.ZERO, 0.15, 0.012, steel, 10)
			_disc(st, Vector3(0.0, 0.012, 0.0), 0.08, 0.04, Color(0.93, 0.82, 0.42), 8)
		_:
			_disc(st, Vector3.ZERO, 0.035, 0.09, steel, 8)
	st.generate_normals()
	var mesh := st.commit()
	_dish_meshes[item] = mesh
	return mesh


## A short cylinder standing on `base`: `n` sides, radius `r`, height `h`, stretched by `scale`.
static func _disc(st: SurfaceTool, base: Vector3, r: float, h: float, colour: Color, n: int, scale: Vector3 = Vector3.ONE) -> void:
	st.set_color(colour)
	var top := base + Vector3(0, h, 0)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var p0 := Vector3(cos(a0) * r * scale.x, 0, sin(a0) * r * scale.z)
		var p1 := Vector3(cos(a1) * r * scale.x, 0, sin(a1) * r * scale.z)
		st.add_vertex(top)
		st.add_vertex(top + p1)
		st.add_vertex(top + p0)
		st.add_vertex(base + p0)
		st.add_vertex(top + p0)
		st.add_vertex(top + p1)
		st.add_vertex(base + p0)
		st.add_vertex(top + p1)
		st.add_vertex(base + p1)


# --- people -------------------------------------------------------------------------------------

## Where person `i` stands (or sits) now, model space, and their heading in the model's space.
func person_place(i: int, clock: float) -> Array:
	var p := site.kind.people[i]
	if p.pose == &"walk" and site.kind.paths.has(p.path):
		return path_point(site.kind.paths[p.path], p.phase, p.speed, clock)
	return [p.at, p.yaw]


## A point of a closed line: starting `phase` (0..1) round it, moving `speed` m/s (negative the
## other way). [position, heading].
static func path_point(line: PackedVector3Array, phase: float, speed: float, clock: float) -> Array:
	var n := line.size()
	if n < 2:
		return [Vector3.ZERO, 0.0]
	var total := 0.0
	for i in n:
		total += line[i].distance_to(line[(i + 1) % n])
	var s := fposmod(phase * total + speed * clock, total)
	for i in n:
		var a := line[i]
		var b := line[(i + 1) % n]
		var d := a.distance_to(b)
		if s <= d or i == n - 1:
			var dir := (b - a).normalized() * (1.0 if speed >= 0.0 else -1.0)
			return [a.lerp(b, clampf(s / maxf(d, 0.001), 0.0, 1.0)), atan2(-dir.x, -dir.z)]
		s -= d
	return [line[0], 0.0]


# --- the ride ---------------------------------------------------------------------------------

func _find_ride_parts() -> void:
	var ride := site.kind.ride
	if ride == null:
		return
	# The model instance is the view's first child (`PlaceModels.instance`).
	var root: Node = get_child(0)
	_spin = root.find_child(ride.spin, true, false) as Node3D
	if _spin != null:
		_spin_rest = _spin.basis
	for n in root.find_children("HANG_*", "Node3D", true, false):
		_hang.append(n as Node3D)
		_hang_rest.append((n as Node3D).basis)
	for n in root.find_children("BOB_*", "Node3D", true, false):
		_bob.append(n as Node3D)
		_bob_rest.append((n as Node3D).position)
	for k in ride.seats.size():
		var seat := ride.seats[k]
		var part := root.find_child(seat.part, true, false) as Node3D
		var anchor := Node3D.new()
		anchor.name = "Seat_%d" % k
		anchor.transform = Transform3D(Basis(Vector3.UP, seat.yaw), seat.seat + Vector3(0, HIP_ABOVE_SEAT - SEAT_HIP, 0))
		(part if part != null else self).add_child(anchor)
		seat_anchors.append(anchor)
		# About half the seats carry riders of the cast; the rest are free for the player.
		if PlaceCatalog.pick(site.id, 1300 + k, 100) < 50:
			riders.append(k)


func has_motion() -> bool:
	return _spin != null


## Turns the ride on by `dt` seconds: the spin part about its axis, hanging parts level, horses bobbing.
func turn(dt: float) -> void:
	var ride := site.kind.ride
	if ride == null or _spin == null:
		return
	ride_angle = fposmod(ride_angle + ride.rpm * TAU / 60.0 * dt, TAU)
	var axis := Vector3.RIGHT if ride.axis == &"x" else Vector3.UP
	_spin.basis = Basis(axis, ride_angle) * _spin_rest
	for k in _hang.size():
		_hang[k].basis = Basis(axis, -ride_angle) * _hang_rest[k]
	for k in _bob.size():
		_bob[k].position = _bob_rest[k] + Vector3.UP * ride.bob * 0.5 * (1.0 + sin(ride_angle * 3.0 + float(k) * PI / 2.0))


## The free seat nearest the ground now (for the player to board), or -1.
func free_seat() -> int:
	var best := -1
	var low := INF
	for k in seat_anchors.size():
		if riders.has(k) or k == player_seat:
			continue
		var y := seat_anchors[k].global_position.y
		if y < low:
			low = y
			best = k
	return best


func people_count() -> int:
	return site.kind.people.size() + riders.size()


func is_rider(i: int) -> bool:
	return i >= site.kind.people.size()


## Person `i`'s feet (or seat) in the scene.
func person_scene(i: int) -> Vector3:
	if is_rider(i):
		return seat_anchors[riders[i - site.kind.people.size()]].global_position
	var at: Vector3 = person_place(i, _clock)[0]
	return to_global(at)


func has_figure(i: int) -> bool:
	return figures[i] != null


## Gives person `i` a figure (owned by this view from now on).
func set_figure(i: int, fig: PersonView, cast_id: String) -> void:
	figures[i] = fig
	cast_ids[i] = cast_id
	fig.name = "Person_%d" % i
	if is_rider(i):
		seat_anchors[riders[i - site.kind.people.size()]].add_child(fig)
		fig.transform = Transform3D.IDENTITY
		_seats[i] = SeatPose.passenger(SEAT_HIP, RIDER_FLOOR + HIP_ABOVE_SEAT)
		fig.play(&"sit", 0.0, 0.0)
		fig.set_seat(_seats[i])
		fig.advance(0.0, 0.0, true)
		return
	add_child(fig)
	var p := site.kind.people[i]
	if p.on_seat:
		_seats[i] = SeatPose.passenger(SEAT_HIP, clampf(p.at.y + HIP_ABOVE_SEAT - p.floor, 0.3, 0.62))
	if p.pose == &"bag":
		fig.carry(true, &"bag")
	if p.pose == &"drink":
		var glass := MeshInstance3D.new()
		var chai := RealHomeProps.find(RealHomeProps.CHAI)
		if chai != null:
			# The approved chai glass (G-681): its far mesh is plenty in a hand.
			glass.mesh = chai.meshes[chai.meshes.size() - 1]
		else:
			glass.mesh = dish_mesh("glass")
			glass.material_override = prop_material()
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glass.visibility_range_end = 25.0
		fig.add_child(glass)
		_glasses[i] = glass
	_pose(i, 0.0, 0.0, true)


## Takes person `i`'s figure away (freed).
func drop_figure(i: int) -> void:
	var fig := figures[i]
	if fig != null:
		fig.queue_free()
	figures[i] = null
	_seats.erase(i)
	_glasses.erase(i)


## Advances the people's clips and poses: `camera_at` in the scene; `camera` null in tests.
func step(dt: float, camera_at: Vector3, camera: Camera3D) -> void:
	_clock += dt
	turn(dt)
	for i in figures.size():
		var fig := figures[i]
		if fig == null:
			continue
		var d := fig.global_position.distance_to(camera_at)
		var seen := camera == null or camera.is_position_in_frustum(fig.global_position + Vector3(0, 1.0, 0))
		_pose(i, dt, d, seen)


func _pose(i: int, dt: float, distance: float, seen: bool) -> void:
	var fig := figures[i]
	if is_rider(i):
		fig.play(&"sit", 0.0, 0.0)
		fig.set_seat(_seats.get(i))
		fig.advance(dt, distance, seen)
		return
	var p := site.kind.people[i]
	var place := person_place(i, _clock)
	var at: Vector3 = place[0]
	var yaw := float(place[1])
	var phase := float(PlaceCatalog.pick(site.id, 900 + i, 700)) * 0.01
	if p.on_seat:
		# The figure's origin lies SEAT_HIP under the hip joints, which rest just above the seat.
		fig.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, at.y + HIP_ABOVE_SEAT - SEAT_HIP, at.z))
		fig.play(&"sit", 0.0, phase)
		fig.set_seat(_seats.get(i))
	else:
		fig.transform = Transform3D(Basis(Vector3.UP, yaw), at)
		match p.pose:
			&"walk":
				fig.play(&"walk", absf(p.speed), phase)
			&"talk":
				fig.play(&"talk", 0.0, phase)
			_:
				fig.play(&"idle", 0.0, phase)
	fig.advance(dt, distance, seen)
	if fig.poser == null or not seen or distance > 28.0:
		return
	var t := _clock + phase
	match p.pose:
		&"drink":
			PlacePoses.drink(fig.poser, t)
			var glass: MeshInstance3D = _glasses.get(i)
			if glass != null:
				glass.position = fig.poser.palm(1) + Vector3(0.0, -0.045, -0.02)
		&"eat":
			PlacePoses.eat(fig.poser, t)
		&"eat_stand":
			PlacePoses.eat_standing(fig.poser, t)
		&"talk_sit":
			PlacePoses.gesture(fig.poser, t)


## How many of the people have a figure now.
func figure_count() -> int:
	var n := 0
	for f in figures:
		if f != null:
			n += 1
	return n
