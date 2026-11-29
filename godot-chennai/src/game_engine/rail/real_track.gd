class_name RealTrack
extends Node3D
## The owner-approved real track (G-688, `assets/transport/track_bg_13m*`: broad gauge on
## concrete sleepers, a 13 m piece that tiles) under the ground lines near the player: one
## `MultiMesh` per LOD for every piece in view, so all that track costs at most three draw calls.
## Pieces are grouped into small buckets; a bucket's LOD follows its distance from the streaming
## focus and past the manifest's hide distance it is not drawn. A chunk's buckets are packed once,
## and the batches are refilled (by joining those packed arrays) only when a bucket changes LOD.
## `RailGeometry` says where the pieces go; it keeps the viaduct, the overhead line and the
## rails over level crossings.

const ID := "track_bg_13m"
## The LOD choice is looked at again when the focus has moved this far, metres.
const REFILL_M := 6.0
## Pieces are grouped by squares of this side, metres.
const BUCKET_M := 48.0
## Instance positions are kept relative to an anchor (float precision), moved to the focus when
## it is this far away, metres.
const ANCHOR_M := 2000.0
## Most pieces in one batch.
const CAPACITY := 6000

var model: TransportModels.Model = null
## Pieces drawn per LOD (tests and the measuring tool).
var shown: PackedInt32Array = PackedInt32Array([0, 0, 0])
var triangles: int = 0
## The height of the model's origin: its rail top meets the trains' rail top.
var lift: float = 0.0
var _multi: Array[MultiMeshInstance3D] = []
var _at: Vector2 = Vector2.INF
var _anchor: Vector2 = Vector2.INF
## Chunk cell -> its slabs array (to notice a rebuilt chunk) and its buckets.
var _cells: Dictionary[Vector2i, Array] = {}
var _buckets: Dictionary[Vector2i, Array] = {}
var _choice: PackedInt32Array = PackedInt32Array()
## How many times the batches were refilled (tests).
var refills: int = 0


## The pieces of one chunk that share a square: their packed instance data.
class Bucket:
	extends RefCounted
	var centre: Vector2 = Vector2.ZERO
	var count: int = 0
	## Twelve floats a piece (`MultiMesh.buffer`), relative to the anchor.
	var data: PackedFloat32Array = PackedFloat32Array()
	var box: AABB = AABB()


## The real track from `dir`, or null when a file is missing.
static func load_track(dir: String = TransportModels.DIR) -> RealTrack:
	var m := TransportModels.load_model(ID, dir)
	if m == null:
		return null
	var out := RealTrack.new()
	out.model = m
	out.lift = RailGeometry.RAIL_TOP - m.lods[0].get_aabb().end.y
	for lod in m.lods.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m.lods[lod]
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Lod%d" % lod
		mmi.multimesh = mm
		mmi.visible = false
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		out.add_child(mmi)
		out._multi.append(mmi)
	return out


func _ready() -> void:
	WorldOrigin.shifted.connect(_place)
	_place()


## The batches stand at the anchor, wherever the floating origin has put it.
func _place(_offset: Vector3 = Vector3.ZERO) -> void:
	if _anchor == Vector2.INF:
		return
	for mmi in _multi:
		mmi.position = WorldOrigin.to_scene(_anchor, lift)


## The LOD of a piece `distance` from the focus, or -1 past the hide distance.
func lod_at(distance: float) -> int:
	return model.lod_at(distance)


## `slabs`: per track chunk the pieces' transforms local to the chunk's centre.
func update(slabs: Dictionary[Vector2i, Array], index: RailIndex, focus: Vector2, changed: bool) -> void:
	var moved := _anchor == Vector2.INF or focus.distance_to(_anchor) > ANCHOR_M
	if moved:
		_anchor = focus
		_cells.clear()
		_buckets.clear()
		_place()
		changed = true
	if not changed and focus.distance_to(_at) < REFILL_M:
		return
	_at = focus
	if changed:
		for cell: Vector2i in _cells.keys():
			if not slabs.has(cell) or not is_same(slabs[cell], _cells[cell]):
				_cells.erase(cell)
				_buckets.erase(cell)
		for cell: Vector2i in slabs.keys():
			if not _cells.has(cell):
				_cells[cell] = slabs[cell]
				_buckets[cell] = _pack(slabs[cell], index.cell_centre(cell))
	var choice := PackedInt32Array()
	for cell: Vector2i in _buckets.keys():
		for item: Variant in _buckets[cell]:
			choice.append(lod_at((item as Bucket).centre.distance_to(focus)))
	if not changed and choice == _choice:
		return
	_choice = choice
	_refill()


func _pack(list: Array, centre: Vector2) -> Array:
	var out: Dictionary[Vector2i, Bucket] = {}
	var sums: Dictionary[Vector2i, Vector2] = {}
	var base := Vector3(centre.x - _anchor.x, 0.0, centre.y - _anchor.y)
	for xf: Transform3D in list:
		var at := Vector2(centre.x + xf.origin.x, centre.y + xf.origin.z)
		var key := Vector2i((at / BUCKET_M).floor())
		if not out.has(key):
			out[key] = Bucket.new()
			sums[key] = Vector2.ZERO
		var b := out[key]
		var o := base + xf.origin
		var m := xf.basis
		b.data.append_array(PackedFloat32Array([m.x.x, m.y.x, m.z.x, o.x, m.x.y, m.y.y, m.z.y, o.y, m.x.z, m.y.z, m.z.z, o.z]))
		var around := AABB(o - Vector3(8, 1, 8), Vector3(16, 2, 16))
		b.box = around if b.count == 0 else b.box.merge(around)
		b.count += 1
		sums[key] += at
	var made: Array = []
	for key: Vector2i in out.keys():
		out[key].centre = sums[key] / out[key].count
		made.append(out[key])
	return made


func _refill() -> void:
	refills += 1
	var counts := PackedInt32Array()
	counts.resize(_multi.size())
	var data: Array[PackedFloat32Array] = []
	var boxes: Array[AABB] = []
	boxes.resize(_multi.size())
	for lod in _multi.size():
		data.append(PackedFloat32Array())
	var i := 0
	for cell: Vector2i in _buckets.keys():
		for item: Variant in _buckets[cell]:
			var b := item as Bucket
			var lod := _choice[i]
			i += 1
			if lod < 0 or counts[lod] + b.count > CAPACITY:
				continue
			data[lod].append_array(b.data)
			boxes[lod] = b.box if counts[lod] == 0 else boxes[lod].merge(b.box)
			counts[lod] += b.count
	triangles = 0
	for lod in _multi.size():
		var mmi := _multi[lod]
		var mm := mmi.multimesh
		mm.instance_count = counts[lod]
		if counts[lod] > 0:
			mm.buffer = data[lod]
		mmi.visible = counts[lod] > 0
		mmi.custom_aabb = boxes[lod]
		shown[lod] = counts[lod]
		triangles += counts[lod] * model.triangles[lod]
