class_name BreakableBody
extends StaticBody3D
## Street furniture that gives way when a vehicle hits it hard (decision G-991, the owner's
## playtest of 4 Dec 2026: "when I hit street lights I cannot cross them"). One static body per
## chunk with one box per item (lamp poles, power poles, bollards, chevron posts, the handcarts,
## crates, barrels and pots in front of shops); the boxes left the chunk's merged trimesh so each
## can be switched off alone. Nothing simulates while standing: a body is only made for the one
## item that falls (`StreetKnocks`, in the app).
##
## A vehicle reads the item hit from the contact's shape (`item_of_shape`), asks whether the hit
## gives way (`gives_way`: its approach speed, km/h, from the item's `break_kmh`) and, if it does,
## shares the hit with the item's `mass` (`CrashRules.severity`). `Driving` then calls `knock`:
## the box goes off at once (the next step must not hit it again) and `knocked` tells the app.

## Emitted once per item knocked: the item, the vehicle's velocity over the ground (m/s, scene) and
## the scene point of the contact.
signal knocked(item: int, velocity: Vector3, at: Vector3)

## Per item: kind (`Knockables` names), mass once it gives way (kg), the approach speed from which
## it gives way (km/h; INF: never), its base in the body's frame and its yaw.
var kinds: Array[StringName] = []
var masses: PackedFloat32Array = PackedFloat32Array()
var break_kmh: PackedFloat32Array = PackedFloat32Array()
var bases: PackedVector3Array = PackedVector3Array()
var yaws: PackedFloat32Array = PackedFloat32Array()
## Per item: its box (a child of this body) and the box's half size.
var boxes: Array[CollisionShape3D] = []
var halves: PackedVector3Array = PackedVector3Array()
## Item -> the low box round its foot, for items that have one.
var feet: Dictionary[int, CollisionShape3D] = {}
## (item: int) -> Mesh: the mesh of an item's falling piece, for bodies whose items are not drawn in
## a chunk's merged objects mesh (the street dressing, G-1450); invalid: `StreetKnocks` finds it.
var look: Callable = Callable()
var _down: PackedByteArray = PackedByteArray()


## Adds an item: a box of half-size `half` centred `half.y` above `base` (body frame), turned by `yaw`;
## with `foot` (half size, not zero) a second, low box round its foot (a lamp pole's concrete block,
## G-1450), part of the same item.
func add_item(kind: StringName, base: Vector3, half: Vector3, yaw: float, mass: float, from_kmh: float, foot: Vector3 = Vector3.ZERO) -> int:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = half * 2.0
	cs.shape = box
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, half.y, 0))
	cs.set_meta(&"item", kinds.size())
	add_child(cs)
	if foot != Vector3.ZERO:
		var fs := CollisionShape3D.new()
		var fbox := BoxShape3D.new()
		fbox.size = foot * 2.0
		fs.shape = fbox
		fs.transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, foot.y, 0))
		fs.set_meta(&"item", kinds.size())
		add_child(fs)
		feet[kinds.size()] = fs
	boxes.append(cs)
	halves.append(half)
	kinds.append(kind)
	masses.append(mass)
	break_kmh.append(from_kmh)
	bases.append(base)
	yaws.append(yaw)
	_down.append(0)
	return kinds.size() - 1


func count() -> int:
	return kinds.size()


## The item of a contact's shape index, -1 for none.
func item_of_shape(shape_index: int) -> int:
	if shape_index < 0:
		return -1
	var owner_id := shape_find_owner(shape_index)
	var node := shape_owner_get_owner(owner_id) as Node
	if node == null or not node.has_meta(&"item"):
		return -1
	return int(node.get_meta(&"item"))


func kind_of(item: int) -> StringName:
	return kinds[item] if item >= 0 and item < kinds.size() else &""


func mass_of(item: int) -> float:
	return masses[item] if item >= 0 and item < masses.size() else INF


## True when a vehicle coming at `approach_kmh` knocks the item over (and it is still standing).
func gives_way(item: int, approach_kmh: float) -> bool:
	if item < 0 or item >= kinds.size() or _down[item] == 1:
		return false
	return approach_kmh >= break_kmh[item]


func is_down(item: int) -> bool:
	return item >= 0 and item < _down.size() and _down[item] == 1


## Knocks the item over: its box goes off at once; `knocked` tells whoever draws it.
func knock(item: int, velocity: Vector3, at: Vector3) -> void:
	if item < 0 or item >= kinds.size() or _down[item] == 1:
		return
	_down[item] = 1
	# Called from `_physics_process` (outside the physics flush): off before the next step.
	boxes[item].disabled = true
	if feet.has(item):
		feet[item].disabled = true
	knocked.emit(item, velocity, at)


## Marks an item down without telling anyone (a chunk shown again with it knocked over before).
func set_down(item: int) -> void:
	if item < 0 or item >= kinds.size():
		return
	_down[item] = 1
	boxes[item].disabled = true
	if feet.has(item):
		feet[item].disabled = true


## Scene position of an item's base.
func item_position(item: int) -> Vector3:
	return global_transform * bases[item]
