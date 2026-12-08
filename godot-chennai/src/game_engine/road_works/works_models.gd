class_name WorksModels
extends RefCounted
## The look of a road works site (G-636), built from a `RoadWorks.Site` on a worker thread as plain
## MeshBuilders: everything solid in one vertex-coloured surface (cones, barriers, the sheet fence,
## the trench and its spoil, heaps, the site hut, the machine, sign posts), the sign faces in a
## second (one shared lettering texture, `sign_image`) and the night lamps in a third (one shared
## blinking shader). Three draw calls a site, whatever is in it. Original shapes from boxes,
## cylinders and cones; no real makes, departments or markings.
##
## The owner approved the Sketchfab RDF1 barrier set on 28 Nov 2026 (decision S5, G-640): when the
## layer has their meshes (`assets/props/road_works/`), `build` is given the kinds it has and records
## where each cone, concrete barrier, sawhorse and crowd rail stands (`Built.props`, site frame) instead
## of drawing its box shape; the layer draws each kind as one MultiMesh a site. A kind whose model is
## missing keeps its scripted shape (the fallback).
##
## Frame: the site node stands on the road's centre line at the site's middle, turned so -Z runs
## along the road's direction (`Site.dir`) and +X to its right. `P(x, u, y)`: `x` metres along,
## `u` metres out on the site's side, `y` up.

## Sign cells in `sign_image` (512 x 128 each, stacked): keys in `assets/i18n` ("works.sign.*").
const SIGNS: Array[StringName] = [&"ahead", &"sorry", &"footpath", &"slow"]
const SIGN_COLOURS: Array[Color] = [Color(0.72, 0.13, 0.09), Color(0.1, 0.24, 0.52), Color(0.72, 0.13, 0.09), Color(0.1, 0.24, 0.52)]
const BARRIER_LENGTH := 1.25
const LAMP_EVERY := 3
## The RDF1 models (G-640), width along their X axis (metres, from the manifests), and the kinds.
const PROP_KINDS: Array[StringName] = [&"cone", &"concrete", &"sawhorse", &"rail"]
const CONCRETE_WIDTH := 2.56
const SAWHORSE_WIDTH := 1.816
const RAIL_WIDTH := 1.846
const RAIL_HEIGHT := 1.1

const ORANGE := 0xe2661a
const WHITE := 0xeeeae0
const RED := 0xc22a22
const BLACK := 0x1b1a1c
const SOIL := 0x7a5236
const SOIL_DARK := 0x3b281c
const SAND := 0xd9bf86
const GRAVEL := 0x8b8a86
const BRICK := 0xa24a33
const CONCRETE := 0xa9a69c
const SHEET := 0x2f6f8f
const SHEET_TOP := 0xe6e3d8
const YELLOW := 0xe0a91f
const STEEL := 0x5d6166
const TAR := 0x232325


## A site's geometry, ready to commit.
class Built:
	extends RefCounted
	var body := MeshBuilder.new()
	var signs := MeshBuilder.new()
	var lamps := MeshBuilder.new()
	## Solid boxes (site frame): [Transform3D, Vector3 size].
	var solids: Array[Array] = []
	## People at work (site frame): [Vector3 position, float yaw, StringName role].
	var workers: Array[Array] = []
	## &"roller", &"excavator" or &"".
	var machine: StringName = &""
	var lamp_count: int = 0
	## RDF1 models placed (site frame): kind (`PROP_KINDS`) -> Array of Transform3D. Empty when
	## every piece is a scripted shape.
	var props: Dictionary[StringName, Array] = {}
	## Heads of the site's work flood lights (site frame, G-644): the layer hands them to the street
	## lights, which glow them at night and give the nearest ones a real light.
	var floods: PackedVector3Array = PackedVector3Array()
	## Site-frame height of the ground under each flood head (the street lights lay its pool there).
	var flood_grounds: PackedFloat32Array = PackedFloat32Array()

	func prop_count() -> int:
		var n := 0
		for k: StringName in props:
			n += props[k].size()
		return n


var site: RoadWorks.Site
var out: Built
var _path_lift: float = 0.06
var _models: Array[StringName] = []


## Builds a site. `path_lift`: how much higher the footpath or verge is than the carriageway (m).
## `models`: the RDF1 kinds the layer can draw (`PROP_KINDS`); the others are scripted shapes.
static func build(s: RoadWorks.Site, path_lift: float = 0.06, models: Array[StringName] = []) -> Built:
	var m := WorksModels.new()
	m.site = s
	m.out = Built.new()
	m._path_lift = clampf(path_lift, 0.0, 0.2)
	m._models = models
	if s.kind == &"lane":
		m._lane_site()
	else:
		m._pavement_site()
	return m.out


func _unit(salt: int) -> float:
	return CityHash.unit(site.seed, salt)


func _has(kind: StringName) -> bool:
	return _models.has(kind)


## An RDF1 model at `at` (site frame) turned `yaw` about +Y (0: its front, +Z, faces +Z).
func _prop(kind: StringName, at: Vector3, yaw: float) -> void:
	if not out.props.has(kind):
		out.props[kind] = []
	out.props[kind].append(Transform3D(Basis(Vector3.UP, yaw), at))


## Site frame point.
func P(x: float, u: float, y: float = 0.0) -> Vector3:
	return Vector3(-site.side * u, y, -x)


# --- the two kinds ----------------------------------------------------------------------------

## Site x of a point `d` metres into the site from its upstream end (where traffic arrives).
func _at(d: float) -> float:
	return site.upstream * (site.length / 2.0 - d)


## A closed kerb lane: cones angle in, a line of barriers along the lane's inner edge and across
## both ends, then from the upstream end: a fresh tar patch with the roller (or a heap), the hut,
## a heap (or the excavator), the trench with its spoil, concrete pipes.
func _lane_site() -> void:
	var h := site.length / 2.0
	var inner := site.band.x + 0.25
	var outer := site.half_width - 0.25
	var up := site.upstream
	var room := outer - inner
	# Lead-in cones: from the kerb at the far end of the taper to the barrier line at the site.
	var cones := 7
	for i in cones:
		var t := float(i) / (cones - 1)
		var x := up * (h + RoadWorks.TAPER * (1.0 - t))
		var u := lerpf(outer, inner, t)
		_cone(P(x, u))
		if i == 0 or i == cones - 1 or i == 3:
			_lamp(P(x, u, 0.82), i)
	_barrier_run(-h, h, inner, true)
	_barrier_cross(up * h, inner, outer)
	_barrier_cross(-up * h, inner, outer)
	var mid_u := (inner + outer) * 0.5
	var excavator := _unit(2) >= 0.55
	# Slot A (1 to 6 m in): the patch, with the roller on it or a heap beside it.
	_patch(_at(3.5), mid_u, 4.6, minf(2.4, room - 0.5))
	# Slot B (7 to 9.6 m): the hut on the kerb side, bricks by the barriers where there is room.
	_hut(P(_at(8.3), outer - 0.85), room)
	if room >= 2.9:
		_bricks(P(_at(8.3), inner + 0.62))
	# The work light on its pole just past the hut, by the kerb (G-644); its arm reaches out over
	# the closed lane so the head hangs in front of the hut's door side, aimed back at the works.
	var hut_front := outer - 0.85 - clampf(room - 1.25, 1.4, 1.7) / 2.0
	_flood_light(P(_at(9.95), outer - 0.3), P(_at(8.8), maxf(inner + 0.3, hut_front - 1.6)), 0.0)
	# Slot C (10.6 to 12.6 m) and the trench from 13.5 m to 3.8 m before the far end.
	var t0 := 13.5
	var t1 := maxf(t0 + 5.0, site.length - 3.8)
	var trench_len := t1 - t0
	var trench_x := _at((t0 + t1) * 0.5)
	_trench(trench_x, mid_u - 0.35, trench_len, 0.9)
	if excavator:
		out.machine = &"excavator"
		_excavator(P(_at(11.4), mid_u - 0.25), PI if up > 0.0 else 0.0)
		_heap(P(_at(3.5), mid_u), SAND, 0.75, 0.6)
	else:
		out.machine = &"roller"
		_roller(P(_at(3.6), mid_u), PI if up > 0.0 else 0.0)
		_heap(P(_at(11.6), mid_u), SAND if _unit(1) < 0.6 else GRAVEL, 0.9, 0.75)
	_pipes(P(_at(site.length - 1.7), mid_u))
	# Signs: on a tall post behind the kerb before the lead-in, on the upstream barriers, and on the
	# barrier line facing the open lane.
	_sign(P(up * (h + RoadWorks.TAPER + 4.0), site.half_width + 1.0), &"ahead", up, &"post")
	# Over the sawhorses' boards when the RDF1 ones stand there (the board would hide them).
	_sign(P(up * (h + 0.3), mid_u), &"slow", up, &"mounted", 1.12 if _has(&"sawhorse") else 0.9)
	_sign(P(0.0, inner - 0.28), &"sorry", 0.0, &"mounted", 0.9)
	# People: two digging beside the trench, one carrying, one with the flag at the lead-in, one
	# watching by the hut.
	var dig_u := mid_u - 0.35 + 0.95
	var mouth := mid_u - 0.35
	for k in 2:
		var dx := _at(t0 + trench_len * (0.3 + 0.4 * k))
		out.workers.append([P(dx, dig_u), _yaw_to(Vector2(dx, dig_u), Vector2(dx, mouth)), &"dig"])
	var cx := _at(10.0)
	out.workers.append([P(cx, mid_u + 0.5), _yaw_to(Vector2(cx, mid_u + 0.5), Vector2(trench_x, mid_u)), &"carry"])
	var fx := up * (h + 2.0)
	out.workers.append([P(fx, inner + 1.0), _yaw_face(up), &"flag"])
	var wx := _at(6.3)
	out.workers.append([P(wx, inner + 0.6), _yaw_to(Vector2(wx, inner + 0.6), Vector2(trench_x, mid_u)), &"watch"])


## A closed footpath or verge: a sheet fence along the kerb and across the ends; inside, from the
## -x end: pipes, the trench, a heap, a small hut; cones and lamps at both ends on the road's edge.
func _pavement_site() -> void:
	var h := site.length / 2.0
	var kerb := site.band.x + 0.12
	var back := site.band.y - 0.2
	var y := _path_lift
	_fence_run(-h, h, kerb, 0.0)
	_fence_cross(-h, kerb, back, y)
	_fence_cross(h, kerb, back, y)
	for sx: float in [-1.0, 1.0]:
		_cone(P(sx * (h + 1.2), kerb - 0.35))
		_lamp(P(sx * (h + 1.2), kerb - 0.35, 0.82), 0 if sx < 0.0 else 1)
	var mid_u := (kerb + back) * 0.5 + 0.1
	_pipes(P(-h + 1.6, mid_u, y))
	var t0 := 3.6
	var t1 := site.length - 5.5
	var trench_x := -h + (t0 + t1) * 0.5
	_trench(trench_x, mid_u - 0.25, t1 - t0, 0.8, y)
	_heap(P(-h + site.length - 4.0, mid_u, y), SAND if _unit(3) < 0.5 else SOIL, 0.7, 0.55)
	_hut(P(h - 1.5, back - 0.85, y), back - kerb, true)
	# The work light between the hut and the end rail, at the back (G-644); its arm reaches over the
	# footpath in front of the hut's door side (the small hut is 1.6 m across).
	_flood_light(P(h - 0.3, back - 0.15, y), P(h - 1.4, maxf(site.band.x + 0.25, back - 0.85 - 0.8 - 0.75)), y)
	var lamps := maxi(2, floori(site.length / 4.0))
	var lamp_y := RAIL_HEIGHT + 0.1 if _has(&"rail") else 1.95
	for i in lamps:
		var x := lerpf(-h + 1.0, h - 1.0, float(i) / maxi(1, lamps - 1))
		_lamp(P(x, kerb - 0.04, lamp_y), i + 2)
	_sign(P(0.0, kerb - 0.07), &"footpath", 0.0, &"mounted", 1.05)
	_sign(P(-site.upstream * (h - 0.8), mid_u, y), &"sorry", -site.upstream, &"high")
	var dig_u := mid_u - 0.25 + 0.85
	for k in 2:
		var dx := -h + t0 + (t1 - t0) * (0.3 + 0.4 * k)
		out.workers.append([P(dx, dig_u, y), _yaw_to(Vector2(dx, dig_u), Vector2(dx, mid_u - 0.25)), &"dig"])
	var cx := -h + site.length - 5.4
	out.workers.append([P(cx, mid_u + 0.3, y), _yaw_to(Vector2(cx, mid_u), Vector2(trench_x, mid_u)), &"carry"])
	out.workers.append([P(h - 3.3, back - 0.6, y), _yaw_to(Vector2(h - 3.3, back - 0.6), Vector2(trench_x, mid_u)), &"watch"])


## Yaw (site frame, about +Y, 0 = facing -Z) of someone at site point `from` (x, u) looking at `to`.
func _yaw_to(from: Vector2, to: Vector2) -> float:
	var a := P(from.x, from.y)
	var b := P(to.x, to.y)
	var d := b - a
	return atan2(-d.x, -d.z)


## Yaw facing along the road towards its `towards` end (+1: the +x end).
func _yaw_face(towards: float) -> float:
	return 0.0 if towards > 0.0 else PI


# --- pieces ---------------------------------------------------------------------------------

func _solid(centre: Vector3, size: Vector3) -> void:
	out.solids.append([Transform3D(Basis.IDENTITY, centre), size])


## A traffic cone: black foot, orange body with a white band, about 0.75 m.
func _cone(at: Vector3) -> void:
	if _has(&"cone"):
		_prop(&"cone", at, 0.0)
		return
	CityModels.box(out.body, at + Vector3(-0.2, 0, -0.2), at + Vector3(0.2, 0.04, 0.2), BLACK)
	CityModels.box(out.body, at + Vector3(-0.15, 0.04, -0.15), at + Vector3(0.15, 0.32, 0.15), ORANGE, 0.035)
	CityModels.box(out.body, at + Vector3(-0.115, 0.32, -0.115), at + Vector3(0.115, 0.48, 0.115), WHITE, 0.035)
	CityModels.box(out.body, at + Vector3(-0.08, 0.48, -0.08), at + Vector3(0.08, 0.74, 0.08), ORANGE, 0.05)


## One plastic barrier block (water-filled kind): wide foot, tapering body, red or white, along x.
func _block(at: Vector3, along_x: bool, red: bool) -> void:
	var hl := BARRIER_LENGTH * 0.47
	var col := RED if red else WHITE
	var lx := Vector3(hl, 0, 0.24) if not along_x else Vector3(0.24, 0, hl)
	CityModels.box(out.body, at - Vector3(lx.x, 0, lx.z), at + Vector3(lx.x, 0.28, lx.z), col)
	var ux := Vector3(hl * 0.96, 0, 0.13) if not along_x else Vector3(0.13, 0, hl * 0.96)
	CityModels.box(out.body, at + Vector3(-ux.x, 0.28, -ux.z), at + Vector3(ux.x, 0.82, ux.z), col, 0.03)


## Barriers from x0 to x1 at `u` (along the road), solid, a lamp on every LAMP_EVERY-th: the RDF1
## concrete blocks end to end when the layer has them, else the plastic water-filled blocks.
func _barrier_run(x0: float, x1: float, u: float, lamps: bool) -> void:
	if _has(&"concrete"):
		var m := maxi(1, floori((x1 - x0) / CONCRETE_WIDTH + 0.3))
		for i in m:
			var x := x0 + (i + 0.5) * (x1 - x0) / m
			# The block's width (its X) runs along the road (site -Z): turned a quarter.
			_prop(&"concrete", P(x, u), PI / 2.0)
			if lamps and i % 2 == 1:
				_lamp(P(x, u, 0.98), i + 10)
		var cc := (P(x0, u) + P(x1, u)) * 0.5
		_solid(cc + Vector3(0, 0.45, 0), Vector3(0.64, 0.9, absf(x1 - x0)))
		return
	var n := maxi(1, floori((x1 - x0) / BARRIER_LENGTH))
	for i in n:
		var x := x0 + (i + 0.5) * (x1 - x0) / n
		_block(P(x, u), true, i % 2 == 0)
		if lamps and i % LAMP_EVERY == 1:
			_lamp(P(x, u, 0.92), i + 10)
	var c := (P(x0, u) + P(x1, u)) * 0.5
	_solid(c + Vector3(0, 0.45, 0), Vector3(0.5, 0.9, absf(x1 - x0)))


## Barriers across the lane at `x`, from `u0` to `u1`: RDF1 sawhorses (yellow and black, S5) facing
## out of the site when the layer has them, else plastic blocks.
func _barrier_cross(x: float, u0: float, u1: float) -> void:
	if _has(&"sawhorse"):
		var m := maxi(1, floori(absf(u1 - u0) / (SAWHORSE_WIDTH + 0.05)))
		# Front (+Z) out of the site: the +x end is towards -Z.
		var face := PI if x > 0.0 else 0.0
		for i in m:
			var u := u0 + (i + 0.5) * (u1 - u0) / m
			_prop(&"sawhorse", P(x, u), face)
		_lamp(P(x, (u0 + u1) * 0.5, 1.08), 30)
		var cs := (P(x, u0) + P(x, u1)) * 0.5
		_solid(cs + Vector3(0, 0.5, 0), Vector3(absf(u1 - u0), 1.0, 0.8))
		return
	var n := maxi(1, floori(absf(u1 - u0) / BARRIER_LENGTH))
	for i in n:
		var u := u0 + (i + 0.5) * (u1 - u0) / n
		_block(P(x, u), false, i % 2 == 1)
	_lamp(P(x, (u0 + u1) * 0.5, 0.92), 30)
	var c := (P(x, u0) + P(x, u1)) * 0.5
	_solid(c + Vector3(0, 0.45, 0), Vector3(absf(u1 - u0), 0.9, 0.5))


## Corrugated sheet fence 1.8 m tall along the road from x0 to x1 at `u`, on posts, solid; RDF1 steel
## crowd rails end to end instead when the layer has them.
func _fence_run(x0: float, x1: float, u: float, y: float) -> void:
	if _has(&"rail"):
		_rail_line(P(x0, u, y), P(x1, u, y), y)
		return
	var a := P(x0, u, y)
	var b := P(x1, u, y)
	var lo := a.min(b)
	var hi := a.max(b)
	CityModels.box(out.body, Vector3(lo.x - 0.025, y + 0.05, lo.z), Vector3(lo.x + 0.025, y + 1.75, hi.z), SHEET)
	CityModels.box(out.body, Vector3(lo.x - 0.03, y + 1.75, lo.z), Vector3(lo.x + 0.03, y + 1.85, hi.z), SHEET_TOP)
	# Ribs every 0.6 m on the road face, posts every 2.5 m.
	var side := site.side
	var ribs := floori((hi.z - lo.z) / 0.6)
	for i in ribs:
		var z := lo.z + 0.3 + i * 0.6
		CityModels.box(out.body, Vector3(lo.x + side * 0.025, y + 0.1, z - 0.04), Vector3(lo.x + side * 0.05, y + 1.72, z + 0.04), 0x2a6582)
	var posts := maxi(2, floori((hi.z - lo.z) / 2.5) + 1)
	for i in posts:
		var z := lerpf(lo.z, hi.z, float(i) / (posts - 1))
		CityModels.box(out.body, Vector3(lo.x - 0.05, y, z - 0.05), Vector3(lo.x + 0.05, y + 1.9, z + 0.05), STEEL)
	_solid(Vector3(lo.x, y + 0.95, (lo.z + hi.z) * 0.5), Vector3(0.12, 1.9, hi.z - lo.z))


func _fence_cross(x: float, u0: float, u1: float, y: float) -> void:
	if _has(&"rail"):
		_rail_line(P(x, u0, y), P(x, u1, y), y)
		return
	var a := P(x, u0, y)
	var b := P(x, u1, y)
	var lo := a.min(b)
	var hi := a.max(b)
	CityModels.box(out.body, Vector3(lo.x, y + 0.05, lo.z - 0.025), Vector3(hi.x, y + 1.75, lo.z + 0.025), SHEET)
	CityModels.box(out.body, Vector3(lo.x, y + 1.75, lo.z - 0.03), Vector3(hi.x, y + 1.85, lo.z + 0.03), SHEET_TOP)
	_solid(Vector3((lo.x + hi.x) * 0.5, y + 0.95, lo.z), Vector3(hi.x - lo.x, 1.9, 0.12))


## Crowd rails from `a` to `b` (site frame, a straight line along or across the road), solid.
func _rail_line(a: Vector3, b: Vector3, y: float) -> void:
	var d := b - a
	var length := Vector2(d.x, d.z).length()
	var m := maxi(1, floori(length / RAIL_WIDTH + 0.3))
	# The rail's X along the line.
	var yaw := atan2(-d.z, d.x)
	for i in m:
		var p := a.lerp(b, (i + 0.5) / m)
		p.y = y
		_prop(&"rail", p, yaw)
	var c := (a + b) * 0.5
	var size := Vector3(maxf(absf(d.x), 0.2), RAIL_HEIGHT, maxf(absf(d.z), 0.2))
	out.solids.append([Transform3D(Basis.IDENTITY, Vector3(c.x, y + RAIL_HEIGHT / 2.0, c.z)), size])


## A trench `length` along the road and `width` across: dark cut, asphalt or slab lips, spoil
## ridges along both sides.
func _trench(x: float, u: float, length: float, width: float, y: float = 0.0) -> void:
	var a := P(x - length / 2.0, u - width / 2.0, y)
	var b := P(x + length / 2.0, u + width / 2.0, y)
	var lo := a.min(b)
	var hi := a.max(b)
	CityModels.box(out.body, Vector3(lo.x, y + 0.005, lo.z), Vector3(hi.x, y + 0.02, hi.z), SOIL_DARK)
	# Inner walls a little lighter, so the cut reads as depth from above.
	var wall := 0.12
	CityModels.box(out.body, Vector3(lo.x, y + 0.005, lo.z), Vector3(lo.x + wall, y + 0.03, hi.z), 0x5a3e2a)
	CityModels.box(out.body, Vector3(hi.x - wall, y + 0.005, lo.z), Vector3(hi.x, y + 0.03, hi.z), 0x5a3e2a)
	# The spoil in a ridge along the long edge towards the road's middle (lower u: +X when the site
	# is on the left, -X on the right); the diggers stand on the other side.
	var s := site.side
	var edge := hi.x + 0.05 if s > 0.0 else lo.x - 0.05
	var x0 := minf(edge, edge + s * 0.55)
	var x1 := maxf(edge, edge + s * 0.55)
	CityModels.box(out.body, Vector3(x0, y, lo.z + 0.3), Vector3(x1, y + 0.22, hi.z - 0.3), SOIL, 0.12)
	_solid(Vector3((minf(lo.x, x0) + maxf(hi.x, x1)) * 0.5, y + 0.1, (lo.z + hi.z) * 0.5), Vector3(maxf(hi.x, x1) - minf(lo.x, x0), 0.2, hi.z - lo.z))


## A fresh tar patch, `length` x `width`.
func _patch(x: float, u: float, length: float, width: float) -> void:
	var a := P(x - length / 2.0, u - width / 2.0)
	var b := P(x + length / 2.0, u + width / 2.0)
	CityModels.box(out.body, a.min(b) + Vector3(0, 0.003, 0), a.max(b) + Vector3(0, 0.025, 0), TAR)


## A heap of sand, gravel or soil: three stacked tapering layers.
func _heap(at: Vector3, hex: int, radius: float, height: float) -> void:
	var r := radius
	var y := at.y
	for k in 3:
		var layer_h := height / 3.0
		CityModels.box(out.body, Vector3(at.x - r, y, at.z - r * 1.2), Vector3(at.x + r, y + layer_h, at.z + r * 1.2), hex, r * 0.28)
		y += layer_h
		r *= 0.62
	_solid(at + Vector3(0, height * 0.4, 0), Vector3(radius * 1.6, height * 0.8, radius * 2.0))


## A stack of bricks on a pallet.
func _bricks(at: Vector3) -> void:
	CityModels.box(out.body, at + Vector3(-0.55, 0, -0.45), at + Vector3(0.55, 0.1, 0.45), 0x6b5a45)
	for row in 4:
		var y := 0.1 + row * 0.12
		for k in 3:
			var z := -0.36 + k * 0.36
			CityModels.box(out.body, at + Vector3(-0.5, y, z - 0.16), at + Vector3(0.5, y + 0.11, z + 0.16), BRICK if (row + k) % 3 != 0 else 0x8e3f2b)
	_solid(at + Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.9))


## Three concrete pipe rings lying side by side.
func _pipes(at: Vector3) -> void:
	for k in 3:
		var c := at + Vector3(0, 0.42, (k - 1) * 0.95)
		_cylinder(out.body, c, Vector3(1, 0, 0), 0.42, 0.5, 10, CONCRETE)
		_cylinder(out.body, c, Vector3(1, 0, 0), 0.3, 0.51, 10, 0x4b4945)
	_solid(at + Vector3(0, 0.42, 0), Vector3(1.0, 0.84, 2.8))


## Height of the site hut's walls, metres.
const HUT_HEIGHT := 2.1


## The site hut: sheet walls, a sloping roof, a door facing the road's middle.
func _hut(at: Vector3, room: float, small: bool = false) -> void:
	var w := 1.6 if small else clampf(room - 1.25, 1.4, 1.7)
	var l := 2.0 if small else 2.6
	var hgt := HUT_HEIGHT
	var hx := w / 2.0
	var hz := l / 2.0
	CityModels.box(out.body, at + Vector3(-hx, 0, -hz), at + Vector3(hx, hgt, hz), 0x356e8c)
	CityModels.box(out.body, at + Vector3(-hx - 0.12, hgt, -hz - 0.12), at + Vector3(hx + 0.12, hgt + 0.12, hz + 0.12), 0x8d8f91)
	# Door and window on the side facing the road's middle.
	# Towards the road's middle is lower u: +X for a site on the left, -X on the right.
	var toward := site.side
	var face_x := at.x + toward * (hx + 0.01)
	var x0 := minf(face_x, face_x + toward * 0.02)
	var x1 := maxf(face_x, face_x + toward * 0.02)
	CityModels.box(out.body, Vector3(x0, at.y + 0.02, at.z - 0.4), Vector3(x1, at.y + 1.85, at.z + 0.35), 0x2a2522)
	CityModels.box(out.body, Vector3(x0, at.y + 1.1, at.z + 0.55), Vector3(x1, at.y + 1.6, at.z + 0.95), 0xcfd6d8)
	_solid(at + Vector3(0, hgt / 2.0, 0), Vector3(w, hgt, l))


## Height of a work flood light's head above its foot, metres (G-644). 4.2 -> 3.4 (fix round): from
## 4.2 m the light fell almost straight down past the hut's face and left it dark.
const FLOOD_HEIGHT := 3.4


## A work flood light (G-644): a steel pole at `at` (site frame, its foot), a slanting arm from its
## top to the halogen head hung over `over` (site frame; its y is ignored), the head's pale lens on
## its underside and its kerb side, aimed back at the works and away from the traffic; solid pole.
## The head goes into `Built.floods` and `ground` (site frame y of the ground under the head) into
## `Built.flood_grounds` (the layer lights it at night).
func _flood_light(at: Vector3, over: Vector3, ground: float) -> void:
	CityModels.box(out.body, at + Vector3(-0.045, 0, -0.045), at + Vector3(0.045, FLOOD_HEIGHT + 0.1, 0.045), STEEL)
	CityModels.box(out.body, at + Vector3(-0.16, 0, -0.16), at + Vector3(0.16, 0.12, 0.16), CONCRETE)
	# Towards the road's middle is lower u: site +X when the site is on the left, -X on the right.
	var toward := Vector3(site.side, 0, 0)
	var top := at + Vector3(0, FLOOD_HEIGHT, 0)
	var head := Vector3(over.x, top.y, over.z)
	var arm := head - top
	if arm.length() > 0.05:
		_cylinder(out.body, (top + head) * 0.5, arm, 0.035, arm.length() / 2.0 + 0.04, 6, STEEL)
	CityModels.box(out.body, head + Vector3(-0.1, -0.2, -0.24), head + Vector3(0.1, 0.06, 0.24), 0x2c2d30)
	# The lens: across the underside and up the side facing the works (away from the road's middle).
	CityModels.box(out.body, head + Vector3(-0.085, -0.212, -0.2), head + Vector3(0.085, -0.198, 0.2), 0xfff1c9)
	var lens := head - toward * 0.105
	CityModels.box(out.body, lens + Vector3(-0.012, -0.17, -0.2), lens + Vector3(0.012, 0.03, 0.2), 0xfff1c9)
	_solid(at + Vector3(0, FLOOD_HEIGHT / 2.0, 0), Vector3(0.14, FLOOD_HEIGHT, 0.14))
	out.floods.append(head + Vector3(0, -0.1, 0))
	out.flood_grounds.append(ground)
	# Its steady glow at night, in the lamps surface (no draw call of its own).
	_glow_card(head + Vector3(0, -0.2, 0), 2.0, 0.42)


## A small road roller: front steel drum, yellow body, rear tyres, a canopy over the seat. `yaw`
## turns it about its middle (0: drum towards -Z).
func _roller(at: Vector3, yaw: float) -> void:
	var b := MeshBuilder.new()
	_cylinder(b, Vector3(0, 0.55, -1.15), Vector3(1, 0, 0), 0.55, 0.75, 14, 0x6e7276)
	CityModels.box(b, Vector3(-0.8, 0.5, -1.55), Vector3(0.8, 0.62, -0.75), YELLOW)
	CityModels.box(b, Vector3(-0.62, 0.35, -0.7), Vector3(0.62, 1.15, 1.25), YELLOW)
	CityModels.box(b, Vector3(-0.5, 1.15, 0.2), Vector3(0.5, 1.45, 1.2), 0x3a3b3d)
	for sx: float in [-1.0, 1.0]:
		_cylinder(b, Vector3(sx * 0.7, 0.42, 0.85), Vector3(1, 0, 0), 0.42, 0.13, 12, BLACK)
		CityModels.box(b, Vector3(sx * 0.55 - 0.03, 1.15, 0.15), Vector3(sx * 0.55 + 0.03, 2.35, 0.21), BLACK)
		CityModels.box(b, Vector3(sx * 0.55 - 0.03, 1.15, 1.15), Vector3(sx * 0.55 + 0.03, 2.35, 1.21), BLACK)
	CityModels.box(b, Vector3(-0.7, 2.35, 0.05), Vector3(0.7, 2.43, 1.3), YELLOW)
	CityModels.box(b, Vector3(-0.22, 1.45, 0.75), Vector3(0.22, 1.85, 0.9), 0x2b2b2b)
	CityModels.box(b, Vector3(-0.05, 1.45, 0.1), Vector3(0.05, 1.7, 0.2), BLACK)
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	out.body.append(b, xf)
	out.solids.append([xf.translated_local(Vector3(0, 0.75, -0.1)), Vector3(1.7, 1.5, 3.0)])


## A mini excavator on tracks: turntable body and cab, a two-part arm reaching into the trench.
func _excavator(at: Vector3, yaw: float) -> void:
	var b := MeshBuilder.new()
	for sx: float in [-1.0, 1.0]:
		CityModels.box(b, Vector3(sx * 0.62 - 0.18, 0.0, -0.95), Vector3(sx * 0.62 + 0.18, 0.4, 0.95), 0x262628)
		CityModels.box(b, Vector3(sx * 0.62 - 0.2, 0.12, -1.0), Vector3(sx * 0.62 + 0.2, 0.3, 1.0), 0x3a3a3c)
	CityModels.box(b, Vector3(-0.4, 0.4, -0.4), Vector3(0.4, 0.55, 0.4), 0x303032)
	CityModels.box(b, Vector3(-0.78, 0.55, -0.6), Vector3(0.78, 1.15, 1.05), YELLOW)
	CityModels.box(b, Vector3(-0.78, 0.55, 0.75), Vector3(0.78, 1.25, 1.15), 0x3b3c3e)
	CityModels.box(b, Vector3(-0.72, 1.15, -0.55), Vector3(0.05, 2.25, 0.5), YELLOW)
	CityModels.box(b, Vector3(-0.735, 1.35, -0.5), Vector3(0.065, 2.1, 0.3), 0x26323a)
	# Boom from the front of the body up and forwards, the stick down into the trench, the bucket.
	var pivot := Vector3(0.3, 1.0, -0.65)
	var elbow := Vector3(0.3, 2.35, -2.0)
	var wrist := Vector3(0.3, 0.45, -2.75)
	_beam(b, pivot, elbow, 0.16, 0.12, YELLOW)
	_beam(b, elbow, wrist, 0.11, 0.09, YELLOW)
	CityModels.box(b, wrist + Vector3(-0.3, -0.35, -0.25), wrist + Vector3(0.3, 0.05, 0.2), 0x2b2b2d)
	var xf := Transform3D(Basis(Vector3.UP, yaw), at)
	out.body.append(b, xf)
	out.solids.append([xf.translated_local(Vector3(0, 0.8, 0.1)), Vector3(1.6, 1.6, 2.2)])


## A beam of square section from `a` to `b` (half sizes across).
func _beam(b: MeshBuilder, a: Vector3, c: Vector3, half_w: float, half_h: float, hex: int) -> void:
	var d := c - a
	var ax := d.normalized()
	var side := ax.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	var up := side.cross(ax).normalized()
	var col := BuildingMeshes.lin(hex)
	var corners: Array[Vector3] = []
	for e: Vector3 in [a, c]:
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(e + side * k.x * half_w + up * k.y * half_h)
	var mid := (a + c) * 0.5
	for k in 4:
		var n := (k + 1) % 4
		_quad(b, corners[k], corners[n], corners[n + 4], corners[k + 4], col, mid)
	_quad(b, corners[0], corners[1], corners[2], corners[3], col, mid)
	_quad(b, corners[4], corners[5], corners[6], corners[7], col, mid)


## A closed cylinder (`sides` faces) about `axis` through `centre`.
static func _cylinder(b: MeshBuilder, centre: Vector3, axis: Vector3, radius: float, half_len: float, sides: int, hex: int) -> void:
	var col := BuildingMeshes.lin(hex)
	var ax := axis.normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := ax.cross(u).normalized()
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for k in sides:
		var a := TAU * k / sides
		var off := (u * cos(a) + v * sin(a)) * radius
		ring0.append(centre - ax * half_len + off)
		ring1.append(centre + ax * half_len + off)
	for k in sides:
		var n := (k + 1) % sides
		_quad(b, ring0[k], ring0[n], ring1[n], ring1[k], col, centre)
	var c0 := centre - ax * half_len
	var c1 := centre + ax * half_len
	for k in sides:
		var n := (k + 1) % sides
		_tri_out(b, c0, ring0[k], ring0[n], col, centre)
		_tri_out(b, c1, ring1[n], ring1[k], col, centre)


## A quad with its front facing away from `inside`.
static func _quad(b: MeshBuilder, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, inside: Vector3) -> void:
	_tri_out(b, p0, p1, p2, col, inside)
	_tri_out(b, p0, p2, p3, col, inside)


static func _tri_out(b: MeshBuilder, p0: Vector3, p1: Vector3, p2: Vector3, col: Color, inside: Vector3) -> void:
	var n := (p1 - p0).cross(p2 - p0)
	if n.dot((p0 + p1 + p2) / 3.0 - inside) < 0.0:
		var t := p1
		p1 = p2
		p2 = t
		n = -n
	var shade := 0.85 + 0.15 * maxf(0.0, n.normalized().y)
	var c := Color(col.r * shade, col.g * shade, col.b * shade)
	CityModels._tri(b, p0, p1, p2, c)


## A sign board facing traffic coming from the road's `face` end (+1: the +x end; 0: facing across
## the road, out of the site). `mode`: &"post" a tall post behind the kerb with the board 2.1 m up
## and reaching away from the road (clear of heads and of traffic); &"high" on two posts with the
## board's lower edge 1.95 m up (seen over the fence); &"mounted" fixed on short stubs at height `y`
## (on barriers or the fence).
func _sign(at: Vector3, key: StringName, face: float, mode: StringName, y: float = 0.0) -> void:
	var cell := SIGNS.find(key)
	if cell < 0:
		return
	const W := 1.5
	const H := 0.375
	var n: Vector3
	if face == 0.0:
		n = (P(0, 0) - P(0, 1)).normalized()
	else:
		n = (P(face, 0) - P(0, 0)).normalized()
	# The viewer's right, looking at the face.
	var right := Vector3.UP.cross(n).normalized()
	var base := at
	var c := base
	match mode:
		&"post":
			base.y += _path_lift
			# The board reaches out over the footpath, its road-side end above the post.
			var away := (P(0, 1) - P(0, 0)).normalized()
			c = base + away * (W / 2.0 - 0.15) + Vector3(0, 2.1 + H / 2.0, 0)
			CityModels.box(out.body, base + Vector3(-0.04, 0, -0.04), base + Vector3(0.04, 2.1 + H + 0.05, 0.04), STEEL)
		&"high":
			c = base + Vector3(0, 1.95 + H / 2.0, 0)
			for s: float in [-1.0, 1.0]:
				var p := base + right * s * (W * 0.42)
				CityModels.box(out.body, p + Vector3(-0.03, 0, -0.03), p + Vector3(0.03, 1.95 + H + 0.05, 0.03), STEEL)
		_:
			c = base + Vector3(0, y + H / 2.0, 0)
			for s: float in [-1.0, 1.0]:
				var p := base + right * s * (W * 0.38) - n * 0.03
				CityModels.box(out.body, p + Vector3(-0.025, y - 0.12, -0.025), p + Vector3(0.025, y + H, 0.025), STEEL)
	# Back of the board (plain), then the face 1 cm in front of it.
	var back := BuildingMeshes.lin(0x7d8186)
	var bl := c - right * W / 2.0 - Vector3(0, H / 2.0, 0)
	var br := c + right * W / 2.0 - Vector3(0, H / 2.0, 0)
	var tr := br + Vector3(0, H, 0)
	var tl := bl + Vector3(0, H, 0)
	_quad(out.body, bl - n * 0.02, br - n * 0.02, tr - n * 0.02, tl - n * 0.02, back, c + n)
	var v0 := float(cell) / SIGNS.size()
	var v1 := float(cell + 1) / SIGNS.size()
	var f := n * 0.012
	var i0 := out.signs.vertex(bl + f, n, Vector2(0, v1))
	var i1 := out.signs.vertex(br + f, n, Vector2(1, v1))
	var i2 := out.signs.vertex(tr + f, n, Vector2(1, v0))
	var i3 := out.signs.vertex(tl + f, n, Vector2(0, v0))
	# Front faces towards n: counter-clockwise seen from n (Three.js order).
	if (out.signs.positions[i1] - out.signs.positions[i0]).cross(out.signs.positions[i2] - out.signs.positions[i0]).dot(n) > 0.0:
		out.signs.quad(i0, i1, i2, i3)
	else:
		out.signs.quad(i0, i3, i2, i1)


## A blinking amber lamp: a small lens in the body and a glow card (two crossed quads) in the lamp
## surface; UV.x carries its blink phase.
func _lamp(at: Vector3, index: int) -> void:
	CityModels.box(out.body, at + Vector3(-0.06, -0.06, -0.06), at + Vector3(0.06, 0.06, 0.06), 0xffb43a)
	_glow_card(at, 0.5 if index % 2 == 1 else 0.0, 0.32)
	out.lamp_count += 1


## A glow card in the lamps surface: two crossed upright quads of half size `s` at `at`; `phase` in
## UV.x (0 or 0.5: a blinking amber lamp's phase; 2: a steady flood light, G-644).
func _glow_card(at: Vector3, phase: float, s: float) -> void:
	for k in 2:
		var d := Vector3(s, 0, 0) if k == 0 else Vector3(0, 0, s)
		var up := Vector3(0, s, 0)
		var n := Vector3(0, 0, 1) if k == 0 else Vector3(1, 0, 0)
		var a := out.lamps.vertex(at - d - up, n, Vector2(phase, 0.0))
		var b := out.lamps.vertex(at + d - up, n, Vector2(phase, 1.0))
		var c := out.lamps.vertex(at + d + up, n, Vector2(phase, 2.0))
		var e := out.lamps.vertex(at - d + up, n, Vector2(phase, 3.0))
		out.lamps.quad(a, b, c, e)


## The sign lettering: SIGNS stacked, Tamil over English (`NameBoardText`, G-573), on each sign's
## colour. `texts`: per sign [Tamil, English] (the layer reads both catalogs: road signs carry both
## languages, whatever the player's). Callable on a worker thread.
static func sign_image(texts: Array[PackedStringArray]) -> Image:
	var img := Image.create(NameBoardText.CELL_W, NameBoardText.CELL_H * SIGNS.size(), false, Image.FORMAT_RGBA8)
	for i in SIGNS.size():
		var cell := Rect2i(0, i * NameBoardText.CELL_H, NameBoardText.CELL_W, NameBoardText.CELL_H)
		var t: PackedStringArray = texts[i] if i < texts.size() else PackedStringArray(["", ""])
		NameBoardText.paint(img, cell, t[0], t[1], SIGN_COLOURS[i])
	img.generate_mipmaps()
	return img


# --- hand tools (drawn by the layer as one MultiMesh each) -------------------------------------

## A shovel: blade from y 0 to 0.3 (the tip at the origin), the handle up +Y to 1.15 m.
static func shovel() -> MeshBuilder:
	var b := MeshBuilder.new()
	CityModels.box(b, Vector3(-0.12, 0.0, -0.012), Vector3(0.12, 0.28, 0.012), 0x55585c, 0.0)
	CityModels.box(b, Vector3(-0.02, 0.26, -0.02), Vector3(0.02, 1.12, 0.02), 0x8a6a45)
	CityModels.box(b, Vector3(-0.07, 1.1, -0.02), Vector3(0.07, 1.15, 0.02), 0x2b2b2b)
	return b


## The iron basin carried on the head (a shallow bowl, 0.5 m across), its foot at the origin.
static func basin() -> MeshBuilder:
	var b := MeshBuilder.new()
	CityModels.box(b, Vector3(-0.16, 0.0, -0.16), Vector3(0.16, 0.04, 0.16), 0x3c3d40)
	CityModels.box(b, Vector3(-0.25, 0.04, -0.25), Vector3(0.25, 0.13, 0.25), 0x4a4b4f, -0.0)
	CityModels.box(b, Vector3(-0.2, 0.1, -0.2), Vector3(0.2, 0.135, 0.2), 0x7d6650)
	return b


## A hand flag: a stick up +Y from the grip at the origin, a red cloth at the top.
static func flag() -> MeshBuilder:
	var b := MeshBuilder.new()
	CityModels.box(b, Vector3(-0.012, -0.1, -0.012), Vector3(0.012, 0.62, 0.012), 0x6a5236)
	CityModels.box(b, Vector3(0.012, 0.36, -0.005), Vector3(0.42, 0.62, 0.005), 0xd0281e)
	return b
