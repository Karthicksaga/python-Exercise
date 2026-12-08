class_name ShopInstances
extends Node3D
## The drawn counters, shutters, awnings and goods of the open shops near the player (G-1700): one
## `MultiMeshInstance3D` per mesh, so the shops cost one draw call per kind of mesh shown (the kit's
## four, plus a near and a far goods set per shop kind in view), not one per shop. `set_instances`
## takes this frame's transforms (scene space) per mesh key and rewrites only the meshes whose list
## changed. No shadows: the goods sit in the shade of the room and the awning.

var material: Material = null
var _nodes: Dictionary[String, MultiMeshInstance3D] = {}
var _last: Dictionary[String, int] = {}


## `lists`: mesh key → [Mesh, Array[Transform3D]]. Keys not given are emptied.
func set_instances(lists: Dictionary[String, Array]) -> void:
	for key: String in _nodes:
		if not lists.has(key):
			_fill(key, null, [])
	for key: String in lists:
		var entry: Array = lists[key]
		var xforms: Array[Transform3D] = []
		xforms.assign(entry[1] as Array)
		_fill(key, entry[0] as Mesh, xforms)


func _fill(key: String, mesh: Mesh, xforms: Array[Transform3D]) -> void:
	var sig := xforms.size()
	for t in xforms:
		sig = hash([sig, t.origin.snappedf(0.01), t.basis.x.snappedf(0.001)])
	if _last.get(key, -1) == sig and _nodes.has(key):
		return
	_last[key] = sig
	var node: MultiMeshInstance3D = _nodes.get(key)
	if node == null:
		if xforms.is_empty() or mesh == null:
			return
		node = MultiMeshInstance3D.new()
		node.name = key.validate_node_name()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.material_override = material
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		node.multimesh = mm
		add_child(node)
		_nodes[key] = node
	var m := node.multimesh
	m.instance_count = xforms.size()
	for i in xforms.size():
		m.set_instance_transform(i, xforms[i])
	node.visible = not xforms.is_empty()


## Instances drawn now per mesh key (tests and the perf overlay).
func counts() -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for key: String in _nodes:
		if _nodes[key].visible:
			out[key] = _nodes[key].multimesh.instance_count
	return out


## Draw calls these meshes cost now (one per visible multimesh).
func draw_calls() -> int:
	var n := 0
	for key: String in _nodes:
		if _nodes[key].visible and _nodes[key].multimesh.instance_count > 0:
			n += 1
	return n
