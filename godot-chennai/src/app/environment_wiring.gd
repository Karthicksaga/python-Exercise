class_name EnvironmentWiring
extends Node
## Composition glue that puts the day, night and weather (`CityEnvironment`, game_engine) into the
## streamed city (`CityWorld`, game_world) without either knowing the other (decision G-114):
## - replaces the city scene's stand-in `Environment` and `Sun` with one `CityEnvironment`;
## - follows its look into the city's materials: `set_night` (windows and shops glow) and
##   `set_wet` (the road and walls darken and shine in the rain);
## - gives `StreetLights` the lamp heads of the city's own poles in the shown chunks round the
##   focus (`ChunkBuilder.Build.furniture.poles`), refreshed when chunks come and go and after a
##   floating-origin shift (lamp points are scene positions);
## - gives them the open shop fronts near the focus too (`Build.shop_lights`, G-763).
## The clock is `GameLoop.clock` (it starts at golden hour, 17:45) and the rain is `Weather`.

## Lamps further than this from the focus are left out (the real lights only go to the nearest six).
const LAMP_REACH := 160.0
## Shop fronts further than this are left out: their pools are small and the haze hides them.
const SHOP_REACH := 90.0
## Default head height (lamps carry their own, `RoadLamps`).
const LAMP_HEIGHT := 8.9
## Real seconds between lamp refreshes while the focus moves.
const LAMP_EVERY := 1.0

var world: CityWorld
var environment: CityEnvironment
var _night: float = -1.0
var _wet: float = -1.0
## Shown chunk → its lamp points (world metres).
var _lamps: Dictionary[Vector2i, PackedVector3Array] = {}
## The same chunks' lamp tints (G-316).
var _tints: Dictionary[Vector2i, PackedColorArray] = {}
## And their open shop fronts (world x, z, yaw, width; G-763).
var _shops: Dictionary[Vector2i, PackedVector4Array] = {}
var _lamps_dirty: bool = true
## Lamp heads knocked out (G-991), by chunk cell: indices into that chunk's `lamp_points`. Kept
## for the game (a chunk shown again keeps its dark lamps).
var _out: Dictionary[Vector2i, PackedInt32Array] = {}
## Lamps that are not the chunks' own poles, by owner (road works flood lights, G-644): world x and
## z, y the head's scene height; and their tints.
var _extra_lamps: Dictionary[StringName, PackedVector3Array] = {}
var _extra_tints: Dictionary[StringName, PackedColorArray] = {}
## Their ground's scene height under each head (empty: 0).
var _extra_grounds: Dictionary[StringName, PackedFloat32Array] = {}
## Their real lights' strength (times the street lamps').
var _extra_gains: Dictionary[StringName, float] = {}
## And their falloff (`StreetLights.falloffs`).
var _extra_falloffs: Dictionary[StringName, float] = {}
var _lamp_clock: float = 0.0
var _lamp_focus: Vector2 = Vector2(INF, INF)


static func wire(city: CityWorld) -> EnvironmentWiring:
	var w := EnvironmentWiring.new()
	w.name = "EnvironmentWiring"
	w.world = city
	for stand_in: String in ["Environment", "Sun"]:
		var n := city.get_node_or_null(stand_in)
		if n != null:
			city.remove_child(n)
			n.queue_free()
	w.environment = CityEnvironment.new(false)
	w.environment.street_lights.head_height = LAMP_HEIGHT
	city.add_child(w.environment)
	# Headlights, tail and brake lamps at night and in heavy rain (G-1801).
	city.add_child(VehicleLights.new())
	city.streamer.chunk_shown.connect(w._on_chunk_shown)
	city.streamer.chunk_hidden.connect(w._on_chunk_hidden)
	WorldOrigin.shifted.connect(w._on_shifted)
	for cell in city.streamer.shown_cells():
		w._on_chunk_shown(cell)
	return w


func _process(dt: float) -> void:
	var look := environment.look
	if absf(look.night - _night) > 0.005:
		_night = look.night
		world.materials.set_night(_night)
		_wet = -1.0  # the wet shade depends on the night too (G-764)
	var wet := Weather.rain_level()
	if absf(wet - _wet) > 0.005:
		_wet = wet
		world.materials.set_wet(_wet, maxf(_night, 0.0))
	_lamp_clock -= dt
	var focus := world.streamer.focus
	if _lamps_dirty or (_lamp_clock <= 0.0 and focus.distance_to(_lamp_focus) > 20.0):
		_refresh_lamps(focus)


func _on_chunk_shown(cell: Vector2i) -> void:
	var b := world.streamer.build_of(cell)
	if b == null or b.furniture == null:
		return
	_lamps[cell] = b.lamp_points
	_tints[cell] = b.lamp_tints
	_shops[cell] = b.shop_lights
	_lamps_dirty = true


func _on_chunk_hidden(cell: Vector2i) -> void:
	_tints.erase(cell)
	_shops.erase(cell)
	if _lamps.erase(cell):
		_lamps_dirty = true


func _on_shifted(_offset: Vector3) -> void:
	_lamps_dirty = true


func _refresh_lamps(focus: Vector2) -> void:
	_lamps_dirty = false
	_lamp_clock = LAMP_EVERY
	_lamp_focus = focus
	var out := PackedVector3Array()
	var tints := PackedColorArray()
	var grounds := PackedFloat32Array()
	var gains := PackedFloat32Array()
	var falloffs := PackedFloat32Array()
	var reach2 := LAMP_REACH * LAMP_REACH
	for cell: Vector2i in _lamps:
		var points: PackedVector3Array = _lamps[cell]
		var colours: PackedColorArray = _tints[cell]
		var dark: PackedInt32Array = _out.get(cell, PackedInt32Array())
		for i in points.size():
			if not dark.is_empty() and dark.has(i):
				continue
			var flat := Vector2(points[i].x, points[i].z)
			if flat.distance_squared_to(focus) <= reach2:
				# The lamp point is the ground under the head; its y is the head's height.
				out.append(WorldOrigin.to_scene(flat, points[i].y))
				tints.append(colours[i])
				grounds.append(0.0)
				gains.append(1.0)
				falloffs.append(StreetLights.ATTENUATION)
	for key: StringName in _extra_lamps:
		var extra: PackedVector3Array = _extra_lamps[key]
		var extra_tints: PackedColorArray = _extra_tints[key]
		var extra_grounds: PackedFloat32Array = _extra_grounds.get(key, PackedFloat32Array())
		var gain: float = _extra_gains.get(key, 1.0)
		var falloff: float = _extra_falloffs.get(key, StreetLights.ATTENUATION)
		for i in extra.size():
			var flat := Vector2(extra[i].x, extra[i].z)
			if flat.distance_squared_to(focus) <= reach2:
				# The street lights take the head's height above its ground, and the ground's height.
				var g := extra_grounds[i] if i < extra_grounds.size() else 0.0
				out.append(WorldOrigin.to_scene(flat, extra[i].y - g))
				tints.append(extra_tints[i] if i < extra_tints.size() else StreetLights.COOL)
				grounds.append(g)
				gains.append(gain)
				falloffs.append(falloff)
	environment.street_lights.set_lamps(out, tints, grounds, gains, falloffs)
	var fronts := PackedVector4Array()
	var shop2 := SHOP_REACH * SHOP_REACH
	for cell: Vector2i in _shops:
		for f in _shops[cell]:
			var flat := Vector2(f.x, f.y)
			if flat.distance_squared_to(focus) <= shop2:
				var at := WorldOrigin.to_scene(flat, 0.0)
				fronts.append(Vector4(at.x, at.z, f.z, f.w))
	environment.street_lights.set_shops(fronts)


## Turns `count` lamp heads of the chunk at `cell` out, from `first` in its `lamp_points` (a
## knocked-over lamp pole, G-991).
func lamp_out(cell: Vector2i, first: int, count: int) -> void:
	var dark: PackedInt32Array = _out.get(cell, PackedInt32Array())
	for i in range(first, first + count):
		if not dark.has(i):
			dark.append(i)
	_out[cell] = dark
	_lamps_dirty = true


## Lamp heads out in a chunk (tests).
func lamps_out(cell: Vector2i) -> int:
	return (_out.get(cell, PackedInt32Array()) as PackedInt32Array).size()


## Other lamps for the street lights (glow at night, the nearest get a real light), replacing what
## `key` gave before: road works flood lights (G-644). `points`: world x and z, y the head's scene
## height; `lamp_grounds`: the scene height of the ground under each head (empty: 0), where the
## glow's pool of light lies; `gain`: their real lights' strength, times a street lamp's; `falloff`:
## their attenuation (`StreetLights.ATTENUATION` for a street lamp's).
func set_extra_lamps(key: StringName, points: PackedVector3Array, lamp_tints: PackedColorArray, lamp_grounds: PackedFloat32Array = PackedFloat32Array(), gain: float = 1.0, falloff: float = StreetLights.ATTENUATION) -> void:
	if points.is_empty():
		if _extra_lamps.erase(key):
			_extra_tints.erase(key)
			_extra_grounds.erase(key)
			_extra_gains.erase(key)
			_extra_falloffs.erase(key)
			_lamps_dirty = true
		return
	_extra_lamps[key] = points
	_extra_tints[key] = lamp_tints
	_extra_grounds[key] = lamp_grounds
	_extra_gains[key] = gain
	_extra_falloffs[key] = falloff
	_lamps_dirty = true


## Lamps given to the street lights now (tests).
func lamp_count() -> int:
	return environment.street_lights.lamps.size()


func _exit_tree() -> void:
	if WorldOrigin.shifted.is_connected(_on_shifted):
		WorldOrigin.shifted.disconnect(_on_shifted)
