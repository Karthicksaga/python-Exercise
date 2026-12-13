class_name ExtraSolids
extends RefCounted
## The drawn walls, counters, columns and trunks of the place and landmark models that the models'
## own `COL_` boxes leave out (G-1975: a bus shelter's back wall, market counters and temple trees
## were walked through). `data/places/extra_solids.json`, measured on the models by
## `tools/places/extra_solids.py`; boxes in the model's own space. Read once, any thread.

const PATH := "res://data/places/extra_solids.json"

static var _doc: Dictionary = {}
static var _lock := Mutex.new()


static func for_place(model: String) -> Array[AABB]:
	return _boxes("places", model)


static func for_landmark(id: String) -> Array[AABB]:
	return _boxes("landmarks", id)


static func _boxes(group: String, id: String) -> Array[AABB]:
	var out: Array[AABB] = []
	_lock.lock()
	if _doc.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_doc = parsed if parsed is Dictionary else {"places": {}, "landmarks": {}}
	var rows: Array = (_doc.get(group, {}) as Dictionary).get(id, [])
	_lock.unlock()
	for b: Array in rows:
		out.append(AABB(Vector3(float(b[0]), float(b[1]), float(b[2])), Vector3(float(b[3]), float(b[4]), float(b[5]))))
	return out
