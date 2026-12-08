class_name Knockables
extends RefCounted
## Street furniture a vehicle can knock over (decision G-991): what each kind weighs once it gives
## way, from which approach speed it does, how it goes down, and the box it stands in. Estimates
## tuned in play tests, not measured. Trees, walls, shelters, crash barriers and high masts stay
## solid (they are not here). `ChunkBuilder` adds each item to the chunk's `BreakableBody` and notes
## where its triangles sit in the chunk's objects mesh, so `StreetKnocks` can hide that one item.
##
## Per kind: mass (kg, shares the hit once it gives way), break_kmh (the vehicle's approach speed
## from which it gives way), fall (true: it topples from its base like a pole; false: it is
## knocked aside, tumbling), lamp (it carries lamp heads that go out).

const KINDS: Dictionary[StringName, Dictionary] = {
	&"pole": {"mass": 900.0, "break_kmh": 22.0, "fall": true, "lamp": true},
	&"twin": {"mass": 1000.0, "break_kmh": 24.0, "fall": true, "lamp": true},
	&"arm": {"mass": 900.0, "break_kmh": 22.0, "fall": true, "lamp": true},
	&"rural": {"mass": 700.0, "break_kmh": 20.0, "fall": true, "lamp": true},
	&"power_pole": {"mass": 1300.0, "break_kmh": 30.0, "fall": true, "lamp": false},
	&"chevron": {"mass": 35.0, "break_kmh": 6.0, "fall": true, "lamp": false},
	&"bollard": {"mass": 250.0, "break_kmh": 18.0, "fall": true, "lamp": false},
	&"handcart": {"mass": 140.0, "break_kmh": 6.0, "fall": false, "lamp": false},
	&"crates": {"mass": 25.0, "break_kmh": 4.0, "fall": false, "lamp": false, "metal": false},
	&"barrel": {"mass": 40.0, "break_kmh": 4.0, "fall": false, "lamp": false},
	&"clay_pots": {"mass": 20.0, "break_kmh": 3.0, "fall": false, "lamp": false, "metal": false},
	# G-1450 (owner, 7 Dec 2026: "any object, it should hit, it should react"): the bus stop's sign
	# pole, the mapped waste baskets, and the street dressing's bins, cones, water drums and crowd rails.
	&"stop_pole": {"mass": 60.0, "break_kmh": 8.0, "fall": true, "lamp": false},
	&"waste_basket": {"mass": 15.0, "break_kmh": 3.0, "fall": false, "lamp": false, "metal": false},
	&"bin": {"mass": 15.0, "break_kmh": 3.0, "fall": false, "lamp": false, "metal": false},
	&"cone": {"mass": 4.0, "break_kmh": 2.0, "fall": false, "lamp": false, "metal": false},
	&"drum": {"mass": 60.0, "break_kmh": 6.0, "fall": false, "lamp": false, "metal": false},
	&"rail": {"mass": 25.0, "break_kmh": 4.0, "fall": false, "lamp": false},
}


## The concrete block at a lamp pole's foot (`RoadModels`), half sizes: wider than the pole's box,
## so without its own box a car's bumper went into it (G-1450). Kinds without one are absent.
const FEET: Dictionary[StringName, Vector3] = {
	&"pole": Vector3(0.31, 0.225, 0.31),
	&"arm": Vector3(0.31, 0.225, 0.31),
	&"twin": Vector3(0.29, 0.2, 0.29),
	&"rural": Vector3(0.21, 0.15, 0.21),
	&"mast": Vector3(0.52, 0.4, 0.52),
}


## One item's drawing: where its vertices are in the chunk's objects mesh, its model (for the piece
## that falls), and its lamp heads in the chunk's `lamp_points` (`lamp_count` 0: none).
class Item:
	extends RefCounted
	var kind: StringName
	var model: MeshBuilder
	var first_vertex: int = 0
	var vertex_count: int = 0
	var first_lamp: int = 0
	var lamp_count: int = 0
	## Half size of its box (for the falling piece's shape).
	var half: Vector3 = Vector3.ONE


## The model an item of `kind` is drawn with (its falling piece), or null.
static func model_for(models: CityModels, kind: StringName) -> MeshBuilder:
	if models == null:
		return null
	match kind:
		&"pole", &"twin", &"arm", &"rural":
			return models.pole_of(kind)
		&"chevron":
			return models.chevron
		&"bollard", &"power_pole":
			return models.detail.models.get(kind) as MeshBuilder if models.detail != null else null
	return models.props.get(kind) as MeshBuilder


static func knockable(kind: StringName) -> bool:
	return KINDS.has(kind)


static func falls(kind: StringName) -> bool:
	return bool((KINDS.get(kind, {}) as Dictionary).get("fall", false))


## Whether a knock throws sparks (metal) or dust (wood, clay, plastic).
static func metal(kind: StringName) -> bool:
	return bool((KINDS.get(kind, {}) as Dictionary).get("metal", true))


## Adds an item to `body` (made on first use) and its drawing to `items`. `base` and `yaw` in the
## chunk's local frame; `v0`..`v1` its vertices in the objects mesh. Returns the body.
static func add(body: BreakableBody, items: Array[Item], kind: StringName, model: MeshBuilder, base: Vector3, half: Vector3, yaw: float, v0: int, v1: int, first_lamp: int = 0, lamps: int = 0, foot: Vector3 = Vector3.ZERO) -> BreakableBody:
	var k: Dictionary = KINDS[kind]
	var b := body
	if b == null:
		b = BreakableBody.new()
		b.name = "Street"
	b.add_item(kind, base, half, yaw, float(k["mass"]), float(k["break_kmh"]), foot)
	var it := Item.new()
	it.kind = kind
	it.model = model
	it.first_vertex = v0
	it.vertex_count = v1 - v0
	it.first_lamp = first_lamp
	it.lamp_count = lamps if bool(k["lamp"]) else 0
	it.half = half
	items.append(it)
	return b
