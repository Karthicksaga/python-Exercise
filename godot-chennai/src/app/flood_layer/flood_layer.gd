class_name FloodLayer
extends Node
## The monsoon flood in the streamed city (decision G-1430): composition glue that runs the
## `FloodCycle` on the game clock with the rain (`Weather`), feeds the named areas of the loaded
## world into a `FloodGround`, and draws the water with `FloodWater` round the focus. Each new
## stage raises a flood alert through `toast`. The pause menu's "Flood" row switches between
## Off, With the rain (saved) and holding one stage (`setting_label`, `next_setting`).
## Feature 2 (G-1431): `attach` gives the driving its water (`depth_at_scene`; `VehicleWading` slows,
## stalls and floods the vehicle) and slows the player wading (`FloodGround.walk_scale`), with a
## line when the water reaches the knee, the waist and the chest.
## Feature 3 (G-1432): rescue (`FloodRescue`): when the rivers overflow, people in the flooded low
## areas near the player call for help; a marker (`MissionBeacon`) leads to the nearest call and,
## with people aboard a high vehicle, to the nearest relief camp on high ground (`earn` pays). The
## flood's phone messages (`phone_rows`, `phone_unread`, `mark_phone_read`) go to the phone's
## MESSAGES tab: one for each rising stage and each call for help.
## Feature 4 (G-1433): after the water has gone the roads where it stood are damaged (`RoadDamage`,
## mended over game days, longer in the November-December monsoon of `MonsoonCalendar`): potholes
## and mud drawn by `RoadDamageView`, and a rougher, slower road feel for the driving.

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
var driving: Driving = null
var rescue := FloodRescue.new()
var beacon: MissionBeacon = null
## (rupees: float): rescue pay (`MissionRunner.earn`).
var earn: Callable = Callable()
## The flood's phone messages, newest first: {id, title, detail, meta, unread, colour}.
var inbox: Array[Dictionary] = []
## G-1450: each new message also slides the Kaipesi phone in, (title, detail) -> void. Unset: no pop-up.
var notify: Callable = Callable()
## Areas this low call for help when the rivers overflow; areas this high hold relief camps.
const SOS_LIFT_MAX := 0.6
const CAMP_LIFT_MIN := 2.0
const SOS_REACH := 3000.0
const SOS_MAX := 4
const CAMP_REACH := 8000.0
const PHONE_COLOUR := Color(0.25, 0.55, 0.95)
const INBOX_MAX := 20
## A low-vehicle hint is given once per call, within this distance.
const HINT_REACH := 40.0
var _hinted: Dictionary[String, bool] = {}
var _message_count: int = 0
## Traffic in the water (19 Dec 2026, the owner: "all car, bikes are driven even [in] ample water"):
## the street's traffic within TRAFFIC_REACH of the focus wades by `VehicleWading`'s rules, slower the
## deeper the water and stopped once it is over the engine, until the water goes (`follow_traffic`).
const TRAFFIC_REACH := 450.0
const TRAFFIC_EVERY := 0.5
## Top speed in water barely over the road (m/s, 30 km/h); deeper, `VehicleWading.top_speed`'s share of it.
const TRAFFIC_WADE_TOP := 8.5
var _life: CityLife = null
var _traffic_clock: float = 0.0
var calendar := MonsoonCalendar.new()
var damage := RoadDamage.new()
var damage_view: RoadDamageView = null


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
	damage_view = RoadDamageView.new()
	if world != null:
		if world.source != null:
			damage_view.roads_near = world.source.roads_near
		damage_view.ground_y = world.drawn_ground_y
		world.add_child(damage_view)
	else:
		add_child(damage_view)
	beacon = MissionBeacon.new()
	beacon.name = "FloodBeacon"
	if world != null:
		world.add_child(beacon)
	else:
		add_child(beacon)


## One game step (GameLoop's fixed step).
func advance(step: float) -> void:
	cycle.advance(step, Weather.raining)
	calendar.follow(GameLoop.clock.hour)
	if damage.follow(cycle.level, cycle.wet(), now_days(), calendar.in_season()):
		_on_damage_started()
	# A held stage needs its rain.
	if cycle.mode == FloodCycle.Mode.PINNED and cycle.pinned >= FloodCycle.Stage.HEAVY_RAIN and not Weather.raining:
		Weather.set_raining(true, false, false)


func _process(_dt: float) -> void:
	water.set_level(cycle.level, cycle.subway_depth(), Weather.rain_level())
	if body != null:
		wade(depth_at_scene(body.global_position) if body.is_on_foot() and not body.swimming else 0.0)
	_rescue_step()
	if world != null and world.streamer != null:
		damage_view.follow(world.streamer.focus, damage_at, damage.strength(now_days()))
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


## The street water's depth at a world point, metres (no subways: their floor is below the
## ground). Swimming asks it (`SwimWater.flood`, G-2457).
func street_depth_at(at: Vector2) -> float:
	if ground == null or not cycle.wet():
		return 0.0
	return ground.depth_at(at, cycle.level)


## The same at a scene position (for the driving's `water_source`).
func depth_at_scene(at: Vector3) -> float:
	return depth_at(WorldOrigin.to_world(at))


## The street's traffic wades from now on (between the AI's steps, where its agents may be changed).
func follow_traffic(life: CityLife) -> void:
	if life == null or _life == life:
		return
	_life = life
	life.between_steps.connect(_wade_traffic)


func _wade_traffic(dt: float) -> void:
	_traffic_clock += dt
	if _traffic_clock < TRAFFIC_EVERY:
		return
	_traffic_clock = 0.0
	if not cycle.wet() or _life.population == null or _life.population.traffic == null:
		return
	var traffic := _life.population.traffic
	var focus := _life.focus_world()
	for a in traffic.agents:
		if not a.active or a.pos.distance_to(focus) > TRAFFIC_REACH:
			continue
		var share := traffic_share(traffic.kinds[a.kind].group, depth_at(a.pos))
		if share < 1.0:
			# Held to it until the next look (and a little past it, so it never lapses between looks).
			traffic.slow(a, TRAFFIC_WADE_TOP * share, TRAFFIC_EVERY * 2.0)


## Share of TRAFFIC_WADE_TOP a street vehicle of `group` keeps in water `depth` deep: 1 when it is not
## held (dry, or a walker), 0 once the water is over its engine.
static func traffic_share(group: StringName, depth: float) -> float:
	if group == &"" or group == &"person" or depth < VehicleWading.WET_FROM:
		return 1.0
	var kind := group
	if depth >= VehicleWading.engine_depth(kind):
		return 0.0
	return lerpf(1.0, VehicleWading.SLOW_AT_LIMIT, clampf(depth / VehicleWading.engine_depth(kind), 0.0, 1.0))


## Gives the driving its water and lets the water slow the player on foot; the road feel gets the
## flood's damage on top.
func attach(drive: Driving, player: PlayerController) -> void:
	body = player
	driving = drive
	if driving != null:
		driving.water_source = depth_at_scene
		var base := driving.ground_source
		driving.ground_source = func(at: Vector3) -> Dictionary:
			var f: Dictionary = {}
			if base.is_valid():
				var got: Variant = base.call(at)
				if got is Dictionary:
					f = got
			return RoadDamage.feel(f, damage_at(WorldOrigin.to_world(at)))


# --- Roads after the flood (G-1433) ---------------------------------------------------------------

## Game days since the start, with the time of day.
func now_days() -> float:
	return float(calendar.days) + GameLoop.clock.hour / 24.0


## Damage to the road at a world point now, 0…1 (thread-safe while the ground is not changed).
func damage_at(at: Vector2) -> float:
	return damage.damage_at(at, ground, now_days())


func _on_damage_started() -> void:
	var days := roundi(damage.repair_days)
	add_message(Tr.t("flood.roads.title"), Tr.t("flood.roads.detail", [days]))
	if active and toast.is_valid():
		toast.call(Tr.t("flood.roads.title"), Tr.t("flood.roads.detail", [days]), ALERT_SECONDS)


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
	# Calls for help near where the player now is (new areas, or far from the last ones).
	if cycle.stage >= FloodCycle.Stage.RIVERS:
		open_calls(_player_world())


func _on_stage(stage: int, rising: bool) -> void:
	if stage < FloodCycle.Stage.RIVERS:
		rescue.close_sites()
	elif rising:
		open_calls(_player_world())
	if stage == FloodCycle.Stage.NONE and rising:
		return
	if rising:
		add_message(Tr.t("flood.alert", [Tr.ref(FloodCycle.NAME_KEYS[stage])]), Tr.t(FloodCycle.DETAIL_KEYS[stage]))
	if not active or not toast.is_valid():
		return
	var title := Tr.t("flood.alert", [Tr.ref(FloodCycle.NAME_KEYS[stage])])
	toast.call(title, Tr.t(FloodCycle.DETAIL_KEYS[stage]), ALERT_SECONDS)


# --- Rescue (G-1432) ---------------------------------------------------------------------------

## The player's world position: the driven vehicle's, else on foot.
func _player_world() -> Vector2:
	if driving != null and driving.vehicle != null:
		return WorldOrigin.to_world(driving.vehicle.global_position)
	if body != null:
		return WorldOrigin.to_world(body.global_position)
	return world.streamer.focus if world != null and world.streamer != null else Vector2.ZERO


## Calls for help from the low areas near a point, and the relief camps; returns how many calls.
func open_calls(at: Vector2) -> int:
	if ground == null:
		return 0
	var low: Array[Dictionary] = []
	var camps := PackedVector2Array()
	var highest: Dictionary = {}
	for a: Dictionary in ground.areas:
		var p: Vector2 = a["position"]
		var lift: float = a["lift"]
		if lift <= SOS_LIFT_MAX and p.distance_to(at) <= SOS_REACH:
			low.append(a)
		if lift >= CAMP_LIFT_MIN and p.distance_to(at) <= CAMP_REACH:
			camps.append(_on_road(p))
		if highest.is_empty() or lift > float(highest["lift"]):
			highest = a
	if camps.is_empty() and not highest.is_empty():
		camps.append(_on_road(highest["position"]))
	rescue.set_camps(camps)
	low.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return (x["position"] as Vector2).distance_squared_to(at) < (y["position"] as Vector2).distance_squared_to(at))
	var opened := 0
	for a: Dictionary in low.slice(0, SOS_MAX):
		var name_text: String = a["name"]
		var people := 1 + absi(hash(name_text)) % 3
		if rescue.add_site(name_text, _on_road(a["position"]), people):
			opened += 1
			add_message(Tr.t("flood.sos.title", [name_text]), Tr.t("flood.sos.detail", [people, name_text]))
	return opened


## The nearest road point to an area's centre (where a vehicle can stop), or the centre itself.
func _on_road(p: Vector2) -> Vector2:
	if world == null or world.layouts == null:
		return p
	var hit: Dictionary = world.nearest_road_point(p)
	var q: Variant = hit.get("point")
	return q if q is Vector2 else p


func _rescue_step() -> void:
	if rescue.sites.is_empty() and rescue.onboard == 0:
		if beacon != null and beacon.shown():
			beacon.clear()
		return
	var at := _player_world()
	var capacity := 0
	var speed := 0.0
	if driving != null and driving.vehicle != null:
		capacity = FloodRescue.seats(driving.vehicle.type.kind)
		speed = driving.vehicle.forward_speed()
	var ev := rescue.step(at, speed, capacity)
	match str(ev.get("type", "")):
		"picked":
			_say(Tr.t("flood.rescue.picked", [int(ev["count"]), rescue.onboard]))
		"saved":
			if earn.is_valid():
				earn.call(float(ev["reward"]))
			_say(Tr.t("flood.rescue.saved", [int(ev["count"]), int(ev["reward"])]))
	var t := rescue.target(at, maxi(capacity, 1))
	if t.is_empty() or beacon == null or not active:
		if beacon != null and beacon.shown():
			beacon.clear()
		return
	var p: Vector2 = t["position"]
	var metres := p.distance_to(at)
	if str(t["kind"]) == "sos" and capacity == 0 and metres <= HINT_REACH and not _hinted.has(str(t["id"])):
		_hinted[str(t["id"])] = true
		_say(Tr.t("flood.rescue.need_vehicle"))
	var kind := MarkerKind.PICKUP if str(t["kind"]) == "sos" else MarkerKind.DROPOFF
	var text := Tr.line("flood.rescue.sos_marker") if kind == MarkerKind.PICKUP else Tr.line("flood.rescue.camp_marker")
	var radius := FloodRescue.PICKUP_REACH if kind == MarkerKind.PICKUP else FloodRescue.DROP_REACH
	beacon.place_at(WorldOrigin.to_scene(p, 0.0), radius, kind, MarkerKind.colour_of(kind), text, metres)


func _say(detail: String) -> void:
	if active and toast.is_valid():
		toast.call(Tr.t("flood.rescue.title"), detail, ALERT_SECONDS)


# --- The phone (G-1432) ------------------------------------------------------------------------

func add_message(title: String, detail: String) -> void:
	if notify.is_valid():
		notify.call(title, detail)
	_message_count += 1
	inbox.push_front({"id": "flood:%d" % _message_count, "title": Tr.t("flood.phone.from"), "detail": "%s\n%s" % [title, detail],
		"meta": GameLoop.clock.text() if get_node_or_null(^"/root/GameLoop") != null else "", "unread": true, "colour": PHONE_COLOUR})
	if inbox.size() > INBOX_MAX:
		inbox.resize(INBOX_MAX)


func phone_rows() -> Array[Dictionary]:
	return inbox.duplicate()


func phone_unread() -> int:
	var n := 0
	for m in inbox:
		if bool(m["unread"]):
			n += 1
	return n


func mark_phone_read() -> void:
	for m in inbox:
		m["unread"] = false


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
