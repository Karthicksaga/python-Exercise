class_name DressingSolids
extends Node3D
## Colliders for the street dressing near the focus (decision G-1450, the owner's playtest of 7 Dec
## 2026: "if I drive cars and hit ... any object, it should hit, it should react; some places the
## car is just going inside, like all the props"). The benches stand (a car stops at one, a walker
## walks round it); the bins, cones, water drums and crowd rails give way to a vehicle like the
## street's crates and poles (G-991: `BreakableBody` boxes, so `Vehicle` shares the hit by mass and
## `StreetKnocks` throws the loose piece with dust and the crash sound).
##
## Phone cost: only the items within REACH of the focus get a box, at most MAX_ITEMS, in ONE static
## body, rebuilt only when that set changes (the focus moved MOVE metres and an item came into or
## went out of reach); nothing runs per frame when the set is the same. A body that is replaced
## leaves every collision layer and is freed RETIRE seconds later, so a knock already measured
## against it still lands.

const REACH := 34.0
const MOVE := 3.0
const MAX_ITEMS := 64
const RETIRE := 1.0

## (item key: Vector3i(cell x, cell y, index)) -> void: an item knocked over (the layer stops drawing it).
var on_down: Callable = Callable()
## The current body (null when nothing is in reach) and the keys of its items in item order.
var body: BreakableBody = null
var keys: Array[Vector3i] = []
var rebuilds: int = 0
var _last: Vector3 = Vector3(INF, INF, INF)
var _retired: Array[BreakableBody] = []
var _ages: PackedFloat32Array = PackedFloat32Array()


static func make() -> DressingSolids:
	var s := DressingSolids.new()
	s.name = "DressingSolids"
	return s


## True when the focus moved far enough since the last update to look again.
func wants_update(at: Vector3) -> bool:
	return Vector2(at.x - _last.x, at.z - _last.z).length() >= MOVE


## Rebuilds the body for `near`, nearest first: each entry [key: Vector3i, kind: StringName, base
## (local to this node, on the ground), yaw, half: Vector3 (box half size), centre: Vector3 (in the
## item's frame: x and z of the box's middle, y of its bottom), mesh: Mesh (the falling piece)].
func update(at: Vector3, near: Array) -> void:
	_last = at
	var want: Array[Vector3i] = []
	for e: Array in near.slice(0, MAX_ITEMS):
		want.append(e[0] as Vector3i)
	if want == keys:
		return
	if body != null:
		# Off every layer (no new contact), but still in the scene for a knock already measured.
		body.collision_layer = 0
		_retired.append(body)
		_ages.append(0.0)
		body = null
	keys = want
	if near.is_empty():
		return
	var b := BreakableBody.new()
	b.name = "Dressing%d" % rebuilds
	rebuilds += 1
	var meshes: Array[Mesh] = []
	for e: Array in near.slice(0, MAX_ITEMS):
		var kind: StringName = e[1]
		var base: Vector3 = e[2]
		var yaw: float = e[3]
		var half: Vector3 = e[4]
		var centre: Vector3 = e[5]
		var foot := base + Basis(Vector3.UP, yaw) * Vector3(centre.x, 0.0, centre.z) + Vector3(0.0, centre.y, 0.0)
		var k: Dictionary = Knockables.KINDS.get(kind, {})
		var mass := float(k.get("mass", INF))
		var from_kmh := float(k.get("break_kmh", INF))
		b.add_item(kind, foot, half, yaw, mass, from_kmh)
		meshes.append(e[6] as Mesh)
	b.look = func(item: int) -> Mesh: return meshes[item] if item >= 0 and item < meshes.size() else null
	var mine := keys.duplicate()
	b.knocked.connect(func(item: int, _velocity: Vector3, _at: Vector3) -> void:
		if item >= 0 and item < mine.size() and on_down.is_valid():
			on_down.call(mine[item]))
	body = b
	add_child(b)


func _physics_process(dt: float) -> void:
	for i in range(_retired.size() - 1, -1, -1):
		_ages[i] += dt
		if _ages[i] >= RETIRE:
			_retired[i].queue_free()
			_retired.remove_at(i)
			_ages.remove_at(i)


func _exit_tree() -> void:
	_retired.clear()
	_ages.clear()
