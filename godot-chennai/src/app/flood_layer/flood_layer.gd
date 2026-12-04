class_name FloodLayer
extends Node
## The monsoon flood in the streamed city (decision G-930): composition glue that runs the
## `FloodCycle` on the game clock with the rain (`Weather`), feeds the named areas of the loaded
## world into a `FloodGround`, and draws the water with `FloodWater` round the focus. Each new
## stage raises a flood alert through `toast`. The pause menu's "Flood" row switches between
## Off, With the rain (saved) and holding one stage (`setting_label`, `next_setting`).
## Feature 2 (G-931): `attach` gives the driving its water (`depth_at_scene`; `VehicleWading` slows,
## stalls and floods the vehicle) and slows the player wading (`FloodGround.walk_scale`), with a
## line when the water reaches the knee, the waist and the chest.

## Save file section.
const SAVE_KEY := "cow-flood-v1"
## Gather the named areas again when the focus has moved this far (metres).
const PLACES_EVERY := 2500.0
## Offsets round the focus whose world index is read for areas (regional tiles are 10 km).
const PLACE_PROBES: Array[Vector2] = [
	Vector2(0, 0), Vector2(6000, 0), Vector2(-6000, 0), Vector2(0, 6000), Vector2(0, -6000),
	Vector2(6000, 6000), Vector2(-6000, 6000), Vector2(6000, -6000), Vector2(-6000, -6000),
]
const ALERT_SECONDS := 5.0

var world: CityWorld
var cycle := FloodCycle.new()
var ground: FloodGround
var water: FloodWater
## (title: String, detail: String, seconds: float): the flood alerts.
var toast: Callable = Callable()
var settings_path: String = SaveStore.DEFAULT_PATH
## Alerts only while playing.
var active: bool = true
var _places_at: Vector2 = Vector2(INF, INF)
## The player on foot (`attach`); null: walking is left alone.
var body: PlayerController = null
## Depth bands for the wading lines: 0 dry, 1 knee, 2 waist, 3 chest.
const WADE_BANDS: Array[float] = [0.35, 0.8, 1.2]
const WADE_KEYS: Array[String] = ["flood.wade.knee", "flood.wade.waist", "flood.wade.chest"]
## Metres of hysteresis before a lower band counts again.
const WADE_SLACK := 0.1
var _wade_band: int = 0


static func make(city: CityWorld) -> FloodLayer:
	var layer := FloodLayer.new()
	layer.name = "FloodLayer"
	layer.world = city
	return layer


func _ready() -> void:
	ground = FloodGround.new(FloodGround.load_zones())
	cycle.set_setting(str(SaveStore.new(settings_path).read().section(SAVE_KEY, "rain")))
	cycle.stage_changed.connect(_on_stage)
	water = FloodWater.new()
	water.ground = ground
	if world != null and world.source != null:
		water.roads_near = world.source.roads_near
	if world != null:
		world.add_child(water)
	else:
		add_child(water)
	var loop: Node = get_node_or_null(^"/root/GameLoop")
	if loop != null:
		loop.connect(&"ticked", advance)


## One game step (GameLoop's fixed step).
func advance(step: float) -> void:
	cycle.advance(step, Weather.raining)
	# A held stage needs its rain.
	if cycle.mode == FloodCycle.Mode.PINNED and cycle.pinned >= FloodCycle.Stage.HEAVY_RAIN and not Weather.raining:
		Weather.set_raining(true, false, false)


func _process(_dt: float) -> void:
	water.set_level(cycle.level, cycle.subway_depth(), Weather.rain_level())
	if body != null:
		wade(depth_at_scene(body.global_position) if body.is_on_foot() and not body.swimming else 0.0)
	if not cycle.wet() or world == null or world.streamer == null:
		return
	var focus: Vector2 = world.streamer.focus
	if water.idle() and focus.distance_to(_places_at) > PLACES_EVERY:
		_gather_places(focus)
	water.follow(focus)


## Water depth at a world point now, metres: the street's, or a full subway's on a covered road.
func depth_at(at: Vector2) -> float:
	if ground == null or not cycle.wet():
		return 0.0
	var d := ground.depth_at(at, cycle.level)
	var sub := cycle.subway_depth()
	if sub > d and water != null and water.in_subway(at):
		return sub
	return d


## The same at a scene position (for the driving's `water_source`).
func depth_at_scene(at: Vector3) -> float:
	return depth_at(WorldOrigin.to_world(at))


## Gives the driving its water and lets the water slow the player on foot.
func attach(driving: Driving, player: PlayerController) -> void:
	body = player
	if driving != null:
		driving.water_source = depth_at_scene


## The player's wading: their speed share and, entering a deeper band, a line (band 0…3).
func wade(depth: float) -> int:
	if body != null:
		body.wade_scale = FloodGround.walk_scale(depth)
	var band := 0
	for i in WADE_BANDS.size():
		if depth >= WADE_BANDS[i]:
			band = i + 1
	if band > _wade_band:
		_wade_band = band
		if active and toast.is_valid():
			toast.call(Tr.t("flood.water"), Tr.t(WADE_KEYS[band - 1]), ALERT_SECONDS)
	elif band < _wade_band and (band == 0 or depth < WADE_BANDS[_wade_band - 1] - WADE_SLACK):
		_wade_band = band
	return _wade_band


func _gather_places(focus: Vector2) -> void:
	_places_at = focus
	var added := 0
	for offset in PLACE_PROBES:
		var index := world.source.index_at(focus + offset)
		if index != null:
			added += ground.add_places(index.districts)
	if added > 0:
		water.invalidate()


func _on_stage(stage: int, rising: bool) -> void:
	if not active or not toast.is_valid():
		return
	if stage == FloodCycle.Stage.NONE and rising:
		return
	var title := Tr.t("flood.alert", [Tr.ref(FloodCycle.NAME_KEYS[stage])])
	toast.call(title, Tr.t(FloodCycle.DETAIL_KEYS[stage]), ALERT_SECONDS)


## "Flood: With the rain" for the pause menu.
func setting_label() -> String:
	match cycle.mode:
		FloodCycle.Mode.OFF:
			return Tr.t("set.flood", [&"flood.mode.off"])
		FloodCycle.Mode.PINNED:
			return Tr.t("set.flood", [Tr.ref("flood.mode.stage", [int(cycle.pinned)])])
	return Tr.t("set.flood", [&"flood.mode.rain"])


## The pause menu's press: Off → With the rain → Stage 2 … 5 → Off; saved.
func next_setting() -> void:
	cycle.next_setting()
	var store := SaveStore.new(settings_path).read()
	store.set_section(SAVE_KEY, cycle.setting())
	store.write()
