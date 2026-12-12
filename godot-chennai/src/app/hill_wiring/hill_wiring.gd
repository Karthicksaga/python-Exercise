class_name HillWiring
extends Node
## Kurinji Hill in the game (G-890…G-892): shows the hill (`HillView`) when the player comes within
## `SHOW` metres of it and frees it beyond `HIDE`, runs its ghat-road traffic (`HillTraffic`) with
## the usual traffic views while it is shown, and greets the player at the foot of the ghat road.
## Composition only: the rules are in `HillTraffic`, the drawing in `HillView`.

## Show the hill within this distance of its area's edge (it stands 340 m over the plain), metres.
const SHOW := 2500.0
const HIDE := 3200.0
## Vehicles on the ghat road at once.
const TRAFFIC := 12
## The waterfall's sound (G-897).
const FALLS_SOUND := "bed.falls"
## The falls heard from afar (G-1918): a low rumble that carries down the valley.
const FALLS_FAR_SOUND := "bed.falls_far"
## The greeting at the foot: within this distance of the centre line, between these distances along.
const GREET_OFF := 12.0
const GREET_FROM := 120.0
const GREET_TO := 300.0

var data: HillData
var view: HillView = null
var traffic: HillTraffic = null
var views: Array[TrafficVehicleView] = []
var active: bool = true
## The player's body (on foot or in a vehicle the body rides along).
var player: Node3D = null
## `func(title: String, detail: String, seconds: float)`: the mission HUD's toast.
var toast: Callable = Callable()
## Where the player is on the ghat road: distance along, metres off the centre line (INF when far).
var player_s: float = -1.0
## The player's driving (null: always on foot), for resting at the falls.
var driving: Driving = null
## The month the falls' flow follows (1..12); the device's calendar by default (the game has no
## calendar of its own yet).
var month: int = 0
var falls_rules: FallsRules = FallsRules.new()
var _falls_sound: AudioStreamPlayer3D = null
var _falls_far_sound: AudioStreamPlayer3D = null
var _environment: CityEnvironment = null
## The city's animals on the hill (G-895).
var animals: HillAnimals = null
var _last_body: Vector3 = Vector3.INF
var player_off: float = INF
var _parent: Node = null
var _greeted: bool = false
var _search_clock: float = 0.0
## `register_on_maps` was asked for before the data had loaded: done once it has.
var _maps_wanted: bool = false


static func make(parent: Node, body: Node3D, hill: HillData = null) -> HillWiring:
	var w := HillWiring.new()
	w.name = "HillWiring"
	# The 340 KB layout is parsed on a worker thread once the wiring is in the tree (`_ready`),
	# not while the game loads (phone gate, 7 Dec 2026); tests may hand one in.
	w.data = hill
	w.player = body
	w._parent = parent
	return w


func _ready() -> void:
	if data == null:
		data = await BackgroundTask.start(HillData.load_file).finish(get_tree())
		if _maps_wanted and is_inside_tree():
			register_on_maps()


func _physics_process(dt: float) -> void:
	if data == null or player == null or not active:
		return
	var here := WorldOrigin.to_world(player.global_position)
	var local := data.to_local(here)
	var outside := maxf(absf(local.x) - data.half.x, absf(local.y) - data.half.y)
	if view == null and outside < SHOW:
		_show()
	elif view != null and outside > HIDE:
		_hide()
	if view == null:
		return
	_open_view(outside)
	_locate(local, dt)
	var dir := 0
	if player_off < 7.0:
		dir = _player_dir()
	traffic.step(dt, player_s, dir, local)
	_draw(dt)
	_greet()
	_rest_at_falls(dt)


func _show() -> void:
	# The city's own tree kit and ground material: the hill's trees and road are the streets' (G-893).
	var city := _parent as CityWorld
	var kit: TreeKit = city.tree_kit if city != null else null
	var ground: ShaderMaterial = city.materials.ground if city != null and city.materials != null else null
	var water: ShaderMaterial = city.materials.water if city != null and city.materials != null else null
	view = HillView.make(data, kit, ground, water)
	view.flow = FallsRules.flow_for_month(falls_month())
	(_parent if _parent != null else get_parent()).add_child(view)
	traffic = HillTraffic.new(data, TRAFFIC)
	for a in traffic.agents:
		var v := TrafficVehicleView.make(a.profile.variant, a.variation)
		v.set_shown(false)
		view.add_child(v)
		views.append(v)
	if data.has_falls:
		_add_falls_sound()
	animals = HillAnimals.make(data, player)
	view.add_child(animals)


func _hide() -> void:
	if _environment != null and is_instance_valid(_environment):
		_environment.view_reach = 1.0
	_falls_sound = null
	_falls_far_sound = null
	animals = null
	view.queue_free()
	view = null
	views.clear()
	traffic = null
	_greeted = false


## Finds the player's place on the road: a short search round the last place, a full one now and then.
func _locate(local: Vector2, dt: float) -> void:
	_search_clock -= dt
	if _search_clock <= 0.0 or player_s < 0.0:
		_search_clock = 1.5
		var n := data.nearest(local)
		player_s = n.x
		player_off = n.y
		return
	var best := INF
	var best_s := player_s
	var s := player_s - 40.0
	while s <= player_s + 40.0:
		var p := data.point_at(s)
		var d := Vector2(p.x, p.z).distance_to(local)
		if d < best:
			best = d
			best_s = s
		s += 1.0
	player_s = clampf(best_s, 0.0, data.length())
	player_off = best


## Up (+1) or down (-1) the road, from the way the player's body faces.
func _player_dir() -> int:
	var f := -player.global_transform.basis.z
	var h := data.heading_at(player_s)
	return 1 if Vector2(f.x, f.z).dot(h) >= 0.0 else -1


func _draw(dt: float) -> void:
	if view == null or not view.is_solid():
		for v in views:
			v.set_shown(false)
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in traffic.agents.size():
		var a := traffic.agents[i]
		var v := views[i]
		if not a.shown():
			if v.visible:
				v.set_shown(false)
			continue
		var pose := traffic.pose(a)
		var local: Vector3 = pose[0]
		var at := view.global_transform * local
		if not v.visible:
			v.set_shown(true)
		var dist := cam.global_position.distance_to(at) if cam != null else 0.0
		v.set_pose(at, float(pose[1]), float(pose[2]), dt, dist)


func _greet() -> void:
	if _greeted or player_off > GREET_OFF or player_s < GREET_FROM or player_s > GREET_TO:
		return
	_greeted = true
	if toast.is_valid():
		toast.call(Tr.t(data.name_key), Tr.t("hill.greeting", [data.hairpin_count()]), 4.0)


# --- Thendral Falls (G-894) -----------------------------------------------------------------------

func falls_month() -> int:
	return month if month >= 1 else int(Time.get_date_dict_from_system()["month"])


## The water's roar at the pool, on the Ambience bus, as loud as the flow: the falls' own sound
## (the rain bed if it is missing), and a far rumble that carries down the valley (G-1918).
func _add_falls_sound() -> void:
	var sound := get_node_or_null("/root/Sound") as SoundSystem
	if sound == null or sound.library == null:
		return
	# The falls' own sound (G-897); the rain bed stood in before it.
	var id := FALLS_SOUND if sound.library.has(FALLS_SOUND) else "bed.rain"
	if not sound.library.has(id):
		return
	_falls_sound = AudioStreamPlayer3D.new()
	_falls_sound.name = "FallsSound"
	_falls_sound.stream = sound.library.stream(id)
	_falls_sound.bus = &"Ambience"
	_falls_sound.unit_size = 9.0
	_falls_sound.max_distance = 140.0
	_falls_sound.volume_db = linear_to_db(0.35 + 0.65 * view.flow)
	_falls_sound.position = Vector3(data.falls_lip.x, data.falls_water_y + 2.0, data.falls_lip.z + 2.0)
	_falls_sound.autoplay = true
	view.add_child(_falls_sound)
	# G-1918: a second layer, the rumble heard from far down the road, from the top of the drop. It
	# has no highs to lose, so the distance filter is off; both layers follow the month's flow.
	if sound.library.has(FALLS_FAR_SOUND):
		_falls_far_sound = AudioStreamPlayer3D.new()
		_falls_far_sound.name = "FallsFarSound"
		_falls_far_sound.stream = sound.library.stream(FALLS_FAR_SOUND)
		_falls_far_sound.bus = &"Ambience"
		_falls_far_sound.unit_size = 45.0
		_falls_far_sound.max_distance = 450.0
		_falls_far_sound.attenuation_filter_db = 0.0
		_falls_far_sound.volume_db = linear_to_db(0.25 + 0.75 * view.flow) - 4.0
		_falls_far_sound.position = Vector3(data.falls_lip.x, data.falls_lip.y, data.falls_lip.z)
		_falls_far_sound.autoplay = true
		view.add_child(_falls_far_sound)


## Resting on foot by the pool: a word on arriving, another when calm is full.
func _rest_at_falls(dt: float) -> void:
	if not data.has_falls or view == null:
		return
	var at := player.global_position
	var speed := 0.0 if _last_body == Vector3.INF else Vector2(at.x - _last_body.x, at.z - _last_body.z).length() / maxf(dt, 1e-4)
	_last_body = at
	var on_foot := driving == null or driving.vehicle == null
	var event := falls_rules.step(dt, on_foot, at.distance_to(view.relax_point()), speed)
	if not toast.is_valid():
		return
	match event:
		&"start":
			var detail := Tr.t("hill.falls.trickle") if FallsRules.is_trickle(view.flow) else Tr.t("hill.falls.relax")
			toast.call(Tr.t("hill.falls"), detail, 5.0)
		&"rested":
			toast.call(Tr.t("hill.falls"), Tr.t("hill.falls.rested"), 4.0)


## Up the hill the haze opens with height, so the view point sees the whole hill (G-895).
func _open_view(outside: float) -> void:
	if _environment == null or not is_instance_valid(_environment):
		_environment = null
		var host := _parent if _parent != null else get_parent()
		for n in host.get_children():
			if n is CityEnvironment:
				_environment = n as CityEnvironment
		if _environment == null:
			return
	var height := view.to_local(player.global_position).y
	_environment.view_reach = ViewPointRules.reach(height, outside, data.top)


## Puts the ghat road on the maps and the router, and the view point and the falls in the search
## (G-898): the OSM data the maps read does not have them. Before the data has loaded (`_ready`), it is
## done as soon as it has.
func register_on_maps() -> void:
	if data == null:
		_maps_wanted = true
		return
	_maps_wanted = false
	var road_name := Tr.t("hill.road")
	ExtraRoads.add_road(data.map_road(road_name), true)
	var hill_name := Tr.t("hill.name")
	var top := data.to_world(Vector2(data.summit.x, data.summit.z))
	ExtraRoads.add_place("%s %s" % [hill_name, Tr.t("hill.viewpoint")], Tr.lang("hill.name", "ta"), Tr.t("hill.place.viewpoint"), top)
	if data.has_falls:
		var falls := data.to_world(Vector2(data.falls_board.x, data.falls_board.z))
		ExtraRoads.add_place(Tr.t("hill.falls"), Tr.lang("hill.falls", "ta"), Tr.t("hill.place.falls"), falls)
