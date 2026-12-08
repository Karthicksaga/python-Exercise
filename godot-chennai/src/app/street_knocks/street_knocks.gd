class_name StreetKnocks
extends Node3D
## What a knocked-over pole, bollard or crate looks and sounds like (decision G-991, the owner's
## playtest of 4 Dec 2026: "when I hit street lights I cannot cross them, it is not hit"). The
## rule is the vehicle's (`Vehicle._measure_hit` asks the chunk's `BreakableBody`, `Driving` knocks
## the item and carries on with the shared momentum); this node, on `Driving.knocked`:
## - hides that one item in the chunk's merged objects mesh (its vertices collapsed in place with
##   `RenderingServer.mesh_surface_update_vertex_region`: no rebuild, no extra draw call);
## - drops a loose copy of it as a dynamic body that topples from its base (poles, bollards,
##   chevron posts) or tumbles aside (crates, barrels, pots, a handcart): the only physics body made,
##   on no layer of its own (it lands on the ground; vehicles and people pass through it, so a
##   fallen pole never traps a car or trips a walker), at most `PIECES` at once, gone after
##   `PIECE_LIFE` s;
## - turns the lamp out (`EnvironmentWiring.lamp_out`), throws sparks (metal) and plays the light
##   crash recording ("a car hitting a metal sign");
## - remembers what is down per chunk and knocks it down again silently when the chunk is shown
##   again (until it is rebuilt from scratch: a new game puts the street back).

const PIECES := 8
const PIECE_LIFE := 25.0
## A falling pole's turn rate at the start (rad/s) and the share of the vehicle's speed it takes.
const TOPPLE_SPIN := 1.6
const POLE_CARRY := 0.25
const ASIDE_CARRY := 0.8

var driving: Driving
var world: CityWorld
var effects: CrashEffects = null
## (cell: Vector2i, first: int, count: int) -> void: lamp heads of a chunk that go out.
var lamp_out: Callable = Callable()
## (strength: float) -> void: the impact sound (`Sound.crash`); invalid: the `Sound` autoload.
var play_sound: Callable = Callable()
## (cell: Vector2i) -> ChunkBuilder.Build: a shown chunk's build; invalid: the world's streamer.
var builds: Callable = Callable()
## Models of the falling pieces when an item has none of its own; null: the streamer's kit.
var models: CityModels = null
## The falling pieces' material; null: the city's objects material.
var material: Material = null
## Items down by chunk: cell -> PackedInt32Array of item indices.
var down: Dictionary[Vector2i, PackedInt32Array] = {}
var stats: Dictionary = {"knocked": 0, "hidden": 0, "pieces": 0, "lamps_out": 0}
var _pieces: Array[RigidBody3D] = []
var _ages: PackedFloat32Array = PackedFloat32Array()
static var _meshes: Dictionary = {}


static func make(d: Driving, city: CityWorld, fx: CrashEffects) -> StreetKnocks:
	var k := StreetKnocks.new()
	k.name = "StreetKnocks"
	k.driving = d
	k.world = city
	k.effects = fx
	k.add_to_group(WorldOrigin.GROUP)
	return k


func _ready() -> void:
	driving.knocked.connect(_on_knocked)
	if world != null and world.streamer != null:
		world.streamer.chunk_shown.connect(_on_chunk_shown)


func _on_knocked(_v: Vehicle, street: BreakableBody, item: int, velocity: Vector3, at: Vector3) -> void:
	var kind := street.kind_of(item)
	var dir := Vector3(velocity.x, 0.0, velocity.z)
	var speed := dir.length()
	dir = dir / speed if speed > 0.01 else Vector3.FORWARD
	if street.has_meta(&"cell"):
		var cell: Vector2i = street.get_meta(&"cell")
		var b := _build_of(cell)
		var list: PackedInt32Array = down.get(cell, PackedInt32Array())
		list.append(item)
		down[cell] = list
		if b != null and item < b.knocks.size():
			var it := b.knocks[item]
			_hide(b, it)
			_drop(street, item, it, dir, speed)
			if it.lamp_count > 0:
				if lamp_out.is_valid():
					lamp_out.call(cell, it.first_lamp, it.lamp_count)
				stats["lamps_out"] = int(stats["lamps_out"]) + it.lamp_count
	elif street.look.is_valid():
		# Items drawn by their own layer (the street dressing, G-1450): the layer stops drawing the
		# item on the body's `knocked`; the loose piece is thrown here like any other.
		var mesh := street.look.call(item) as Mesh
		var half := street.halves[item] if item < street.halves.size() else Vector3(0.3, 0.4, 0.3)
		_drop_piece(mesh, kind, half, street.mass_of(item), street.item_position(item), street.yaws[item] + street.global_rotation.y, dir, speed)
	else:
		return
	stats["knocked"] = int(stats["knocked"]) + 1
	if effects != null:
		var metal := Knockables.metal(kind)
		effects.burst(at, -dir, clampf(speed / 15.0, 0.3, 1.0), 16 if metal else 2, 0 if metal else 14)
	var strength := clampf(speed * 0.5, 2.0, 6.0) if Knockables.falls(kind) else 1.5
	if play_sound.is_valid():
		play_sound.call(strength)
	else:
		var system := get_node_or_null(^"/root/Sound") as SoundSystem
		if system != null and system.active:
			system.crash(strength)


func _build_of(cell: Vector2i) -> ChunkBuilder.Build:
	if builds.is_valid():
		return builds.call(cell) as ChunkBuilder.Build
	if world != null and world.streamer != null:
		return world.streamer.build_of(cell)
	return null


## Hides an item in its chunk's objects mesh: its vertices collapse to one point (no triangle
## left to draw). Returns false when there is nothing to hide.
func _hide(b: ChunkBuilder.Build, it: Knockables.Item) -> bool:
	if b.objects_mesh == null or it.vertex_count <= 0:
		return false
	var mesh := b.objects_mesh.mesh as ArrayMesh
	if mesh == null:
		return false
	stats["hidden"] = int(stats["hidden"]) + 1
	collapse(mesh, it.first_vertex, it.vertex_count)
	return true


## Collapses `count` vertices from `first` of surface 0 of `mesh` to one point (zeroed bytes in
## the vertex stream: the triangles they make have no area and are not drawn).
static func collapse(mesh: ArrayMesh, first: int, count: int) -> void:
	if DisplayServer.get_name() == "headless":
		return  # nothing is drawn headless; the dummy renderer keeps no vertex buffers
	var fmt := mesh.surface_get_format(0)
	var n := mesh.surface_get_array_len(0)
	if first < 0 or first + count > n:
		return
	var stride := RenderingServer.mesh_surface_get_format_vertex_stride(fmt, n)
	var data := PackedByteArray()
	data.resize(count * stride)
	data.fill(0)
	RenderingServer.mesh_surface_update_vertex_region(mesh.get_rid(), 0, first * stride, data)


## A loose copy of the item: toppling from its base, or knocked aside.
func _drop(street: BreakableBody, item: int, it: Knockables.Item, dir: Vector3, speed: float) -> void:
	var model := it.model
	if model == null:
		var kit_models := models
		if kit_models == null and world != null and world.streamer != null and world.streamer.kit != null:
			kit_models = world.streamer.kit.models
		model = Knockables.model_for(kit_models, it.kind)
	var mesh: Mesh = _mesh_of(model) if model != null else null
	_drop_piece(mesh, it.kind, it.half, street.mass_of(item), street.item_position(item), street.yaws[item] + street.global_rotation.y, dir, speed)


## The loose piece: `mesh` (may be null) in a box of half size `half` standing at `base` (scene),
## turned by `yaw`, thrown by a vehicle going `dir` at `speed`.
func _drop_piece(mesh: Mesh, kind: StringName, half: Vector3, item_mass: float, base: Vector3, yaw: float, dir: Vector3, speed: float) -> void:
	var body := RigidBody3D.new()
	body.name = "Knocked_%s" % kind
	body.collision_layer = 0
	body.collision_mask = PhysicsLayers.WORLD
	body.mass = clampf(item_mass * 0.2, 5.0, 200.0) if is_finite(item_mass) else 200.0
	body.continuous_cd = true
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = half * 2.0
	cs.shape = box
	cs.position = Vector3(0, half.y, 0)
	body.add_child(cs)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, half.y, 0)
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		body.add_child(mi)
	add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), base + Vector3(0, 0.02, 0))
	if Knockables.falls(kind):
		# Over from the base, away from the vehicle (`axis` turns the top along `dir`).
		var axis := Vector3.UP.cross(dir).normalized()
		body.angular_velocity = axis * TOPPLE_SPIN
		body.linear_velocity = dir * speed * POLE_CARRY
	else:
		body.linear_velocity = dir * speed * ASIDE_CARRY + Vector3(0, 1.5, 0)
		body.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-2, 2), randf_range(-4, 4))
	_pieces.append(body)
	_ages.append(0.0)
	stats["pieces"] = int(stats["pieces"]) + 1
	while _pieces.size() > PIECES:
		_remove_piece(0)


func _remove_piece(i: int) -> void:
	var p := _pieces[i]
	_pieces.remove_at(i)
	_ages.remove_at(i)
	if is_instance_valid(p):
		p.queue_free()


func pieces() -> int:
	return _pieces.size()


func _physics_process(dt: float) -> void:
	for i in range(_pieces.size() - 1, -1, -1):
		_ages[i] += dt
		if _ages[i] >= PIECE_LIFE:
			_remove_piece(i)


## A model's mesh in the city's objects material, made once per model.
func _mesh_of(model: MeshBuilder) -> ArrayMesh:
	var key := model.get_instance_id()
	if not _meshes.has(key):
		var mat: Material = material
		if mat == null and world != null and world.streamer != null and world.streamer.kit != null and world.streamer.kit.materials != null:
			mat = world.streamer.kit.materials.objects
		_meshes[key] = model.commit(mat)
	return _meshes[key]


## A chunk shown again (built anew): what was knocked down stays down.
func _on_chunk_shown(cell: Vector2i) -> void:
	if not down.has(cell):
		return
	var b := _build_of(cell)
	if b == null or b.street == null:
		return
	for item in down[cell]:
		if item < b.knocks.size() and not b.street.is_down(item):
			b.street.set_down(item)
			_hide(b, b.knocks[item])
			var it := b.knocks[item]
			if it.lamp_count > 0 and lamp_out.is_valid():
				lamp_out.call(cell, it.first_lamp, it.lamp_count)
