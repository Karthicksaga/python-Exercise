class_name AirportRegistry
extends RefCounted
## The one shared `AirportData` of the running game (read once, read-only after) and the questions
## the world asks of it: which airfield is near a point, which runway is under it.

static var _data: AirportData = null
static var _mutex := Mutex.new()


## The airfields of the world, loaded on first use.
static func data() -> AirportData:
	_mutex.lock()
	if _data == null:
		_data = AirportData.load_default()
		if _data.error != "":
			push_warning(_data.error)
	_mutex.unlock()
	return _data


## Forgets the loaded data (tests that swap the file).
static func reset() -> void:
	_mutex.lock()
	_data = null
	_mutex.unlock()


## The airport nearest to `p` (world metres) whose bounds are within `max_distance` of it, or {}.
static func nearest(p: Vector2, max_distance: float = INF) -> Dictionary:
	return data().nearest_airport(p, max_distance)


## The runway under `p` (grown by `margin` metres), or {} (see `AirportData.runway_at`).
static func runway_at(p: Vector2, margin: float = 0.0) -> Dictionary:
	return data().runway_at(p, margin)
