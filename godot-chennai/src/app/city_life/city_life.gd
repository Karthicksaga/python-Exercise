class_name CityLife
extends Node3D
## The streets' life in the game (G-120…G-128): AI traffic, walkers and crowds round the player,
## wired from the pure `AiPopulation` to the views (`TrafficVehicleView`, `PersonView` through a
## `PeoplePool`, `SignalHeads`). Holds no AI rules of its own.
##
## - **Threads.** The roads round the player become an `AiArea` on a worker thread
##   (`BackgroundTask`) whenever the player moves REBUILD metres from the last centre; the AI's
##   step runs on the `WorkerThreadPool` while the frame is drawn. Each physics frame the main
##   thread waits for the last step (normally already done), adopts a finished area, copies the
##   agents to their views and starts the next step: it never runs the AI itself (G-127).
## - **Gating (brief §7).** Nothing steps while the chunks round the player are not loaded, and
##   no one is put on a chunk that is not shown (a snapshot of the shown chunks is the AI's
##   `ground_ready`, taken on the main thread between steps).
## - **Loading.** `prepare(start)` (awaited during loading) reads the stations, builds the first
##   area, loads the vehicles' and the people's models on threads and makes every view, so
##   nothing is loaded or built in play.
## Add it under the `CityWorld` (it pauses with the world), set `focus_node`, then `prepare`.

## After the last AI step finished and before the views are synced and the next step starts:
## the only time game code may change agents (hold, let go, scare). `dt` is the physics step.
signal between_steps(dt: float)
## Something happened on the street that people react to (G-363): &"person_down" (a walker or a
## crowd person knocked down), &"stagger", &"rider_down" (a traffic rider knocked off), at a
## world point. Emitted by `StreetReactions` through `report_incident`; sound, missions and the
## wanted level listen here.
signal incident(what: StringName, at: Vector2)

const StreetFigures := preload("res://src/app/city_life/street_figures.gd")
const TRAFFIC_POOL := 34
## Walkers at the busiest place and hour on High (G-1061: was 34; the presets cap it lower).
const WALKER_POOL := 44
## How many different people of the cast walk, stand in crowds or are children in families: the
## variety the phone keeps in memory (about 3.5 MB each).
const WALKER_VARIETY := 14
const CROWD_VARIETY := 10
const CHILD_VARIETY := 4
## Drivers are drawn this close to the camera (closed vehicles) and on open seats (bikes, autos).
const DRIVER_REACH := 45.0
const RIDER_REACH := 95.0
## The AI steps every this many physics frames (30 Hz); views move on in between (G-127).
const STEP_EVERY := 2
## Walkers and crowd people further than this from the camera are not drawn (the haze).
const PEOPLE_REACH := 85.0
## At most this many walkers and crowd people are drawn, the nearest (two draw calls each, and
## two more for a near one's shadow: the phone's budget is about 250 in all, G-127). High's cap
## (G-1061: was 36); Low draws 14, Medium 30 (`QualitySettings`).
const FIGURE_CAP := 44
## Radius of the player on foot as an obstacle, metres.
const PLAYER_RADIUS := 0.45
## Vehicles (the player's, parked ones) within this distance are obstacles to the AI.
const VEHICLE_REACH := 80.0
## Drivers sit with the vehicle's ride pose (G-261): hip joints this far above the figure's origin.
const SEAT_HIP := 0.92
## A figure's drawn-ground height is asked again once it has moved this far, metres (G-530).
const GROUND_CACHE_STEP := 0.2
const GROUND_CACHE_MAX := 1200

## Live limits (quality presets, G-252; feature switches, G-254). `figure_cap`, the reaches and
## the caps take effect within a step; `traffic_on` false hides every vehicle, walker, driver and
## crowd person and stops the AI; `crowds_on` false leaves the crowds out.
var figure_cap: int = FIGURE_CAP
var driver_reach: float = DRIVER_REACH
var rider_reach: float = RIDER_REACH
var traffic_cap: int = -1
var walker_cap: int = -1
var traffic_on: bool = true:
	set(value):
		if value == traffic_on:
			return
		traffic_on = value
		if _prepared:
			if value:
				heads.visible = true
			else:
				_hide_all()
var crowds_on: bool = true
## How dense the crowds are (`CrowdField.density`, the preset's "crowd", G-1061).
var crowd_density: float = 1.0
## The evening peak's traffic at any hour (TRAFFICHIGH, G-1060).
var traffic_rush: bool = false
## Game seconds between re-reading the bus shelters round the focus for the people waiting there.
const STOPS_EVERY := 4.0
## Shelters further than this from the focus are not handed to the crowds, metres.
const STOPS_REACH := 320.0
var _stops_left: float = 0.0
## Physics frames the main thread lets a running AI step lag before it waits for it (G-256).
## 2 is a step every second frame, waited for when late (as before); more lets a slow phone
## core finish the step while the frame goes on, the views moving on by extrapolation.
var ai_patience: int = 2
## Pool sizes (the most out at the busiest place and hour); set before `prepare`.
var traffic_pool: int = TRAFFIC_POOL
var walker_pool: int = WALKER_POOL
var world: CityWorld
## The player's body (on foot) or whatever the streets centre on.
var focus_node: Node3D
var population: AiPopulation
var cast: CastPicker
var pool: PeoplePool
## One driver's seat pose per vehicle type (palms on its grips, feet on its footrests).
var _driver_seats: Dictionary[int, SeatPose] = {}
var heads: SignalHeads
## One view per traffic agent (by id).
var views: Array[TrafficVehicleView] = []
## Agents the game took over (being carjacked): their views are not moved by the AI.
var taken: Dictionary[int, bool] = {}
## Walkers (agent id) and crowd people (spot key) knocked down: drawn by `StreetReactions`, not here.
var downed: Dictionary[int, bool] = {}
var downed_crowd: Dictionary[int, bool] = {}
## Walkers staggering (agent id → seconds left); drawn by `figures.stumble`.
var stagger: Dictionary[int, float] = {}
## Crowd people within `StreetHits.BYSTANDER_REACH` of this world point turn to look at it.
var _watch_at := Vector2.ZERO
var _watch_left := 0.0
## Where a fight is on now (world metres, `FightSafety.fight_points`), set by the combat wiring:
## no child of a crowd is drawn within `FightSafety.CHILD_CLEAR` of any (G-415).
var fight_points := PackedVector2Array()
## Children kept out of a fight's ring in the last sync (tests).
var children_kept_out: int = 0
## The hour of the day for the density curves (the game clock unless a test sets it).
var hour_override: float = -1.0
## Other systems' extra stop points for traffic (the railway's closed level crossings):
## () -> PackedVector3Array of (x, z, radius), world metres.
var extra_obstacles: Callable = Callable()
## More systems' obstacles (G-1162): each () -> PackedVector3Array, and the same vehicles as boxes
## () -> PackedFloat32Array ([x, z, heading, half length, half width] per vehicle) that walkers and
## the crowd are parted from after each step. Added with `add_obstacles`, never replaced (a later
## system setting `extra_obstacles` cannot drop them).
var _obstacle_sources: Array[Callable] = []
var _box_sources: Array[Callable] = []
## Walkers parted from non-traffic vehicles (driven, parked, police) in all (tests, the audit).
var parted_from_boxes: int = 0
## Spots walkers and crowds keep clear of for a moment, world metres (x, z, radius): the car door
## the player is using (`Driving.keep_clear_spots`). Not given to traffic. Invalid: none.
var clear_spots: Callable = Callable()
## Other systems' people drawn with this pool (the railway's platform passengers, adults only):
## (camera: Vector3) -> Array of [key: int, scene position: Vector3, yaw: float, walking speed: float, look: int].
var extra_people: Callable = Callable()
## Main-thread cost of the last physics frame and the worker's step (µs), for the HUD and the
## frame-time measurement: {"sync", "wait", "step"} and running maxima.
var stats: Dictionary = {"sync": 0, "wait": 0, "step": 0, "frames": 0, "sync_total": 0, "wait_total": 0, "step_total": 0, "sync_max": 0, "steps": 0, "traffic_total": 0, "walkers_total": 0, "crowd_total": 0}
## The AI's own thread (G-127): not the WorkerThreadPool, whose threads the physics engine's
## jobs and the chunk builds need at once (a pool slot held by the AI made Jolt's step wait).
var _thread: Thread = null
var _go := Semaphore.new()
var _done := Semaphore.new()
var _work: Callable = Callable()
var _quit := false
## A step was handed to the thread and is not collected yet.
var _busy := false
var _area_task: BackgroundTask = null
## A new area waiting to be adopted, and the one the AI thread is adopting in the running step:
## `AiPopulation.adopt` moves every agent onto the new graphs (70-340 ms on the desktop's main
## thread, measured, G-344), so it runs on the AI thread before that step, never on the frame.
var _next_area: AiArea = null
var _adopting: AiArea = null
## A step that adopts an area may lag this many physics frames before the frame waits for it.
const ADOPT_PATIENCE := 240
var _stations := PackedVector2Array()
var _ready_cells: Dictionary[Vector2i, bool] = {}
var _ready_next: Dictionary[Vector2i, bool] = {}
var _cells_changed := true
var _cells_added := false
var _sync_drawn_frame: int = -1
var _sync_pending_dt: float = 0.0
var _source: WorldSource
var _prepared := false
var _frame: int = 0
var _step_frame: int = 0
## Game seconds since the last finished step (views move on by this much) and the step's dt.
var _since: float = 0.0
## Game seconds since the step that is drawn was collected: everyone moves on from it by this much.
## (`_since` was used, which starts again at the next step's start: each second frame the figures
## went back a frame and the next went three on.)
var _age: float = 0.0
## How the people are drawn moving (`street_figures.gd`), and the pool key of a walker's figure.
var figures := StreetFigures.new()
const WALKER_KEY := -100000
var _step_dt: float = 0.0
var _vehicle_state: Array = [PackedVector4Array(), PackedFloat32Array()]
var _walker_state: Array = [PackedVector4Array(), PackedFloat32Array(), PackedFloat32Array()]
var _people: Array[CrowdField.Person] = []
## Walkers and crowd people further than this are not drawn this step (FIGURE_CAP).
var _people_reach: float = PEOPLE_REACH
## With more people than `figure_cap`: the pool keys of those drawn (`_all_drawn`: everyone).
var _drawn_keys: Dictionary[int, bool] = {}
var _all_drawn: bool = true
var _heights: RoadHeights = null
## Per figure key: (x, z, drawn ground height) of the last `GroundSurface` answer (G-530).
var _ground_cache: Dictionary[int, Vector3] = {}
## Per traffic vehicle: Vector3(x, z, lift) where its lift was last measured (`_vehicle_lift`).
var _lift_cache: Dictionary[int, Vector3] = {}
## A traffic vehicle's lift is measured again once it has moved this far, metres.
const VEHICLE_LIFT_STEP := 2.0
## Highest lift: a carriageway is drawn 6 to 8.2 cm up; a footpath (12 cm) or a kerb is not driven on.
const VEHICLE_LIFT_MAX := 0.1
## Buildings of the shown chunks by cell, [buildings, boxes], a snapshot taken between steps for
## the AI thread's `solid` (crowd spots and walkers' verges keep out of buildings).
var _solid_cells: Dictionary[Vector2i, Array] = {}
## The landmarks' solid parts (G-1914: halls, shrines, walls, piers), which the chunks' buildings
## leave out; made between steps when the landmark models are in, read by `_solid` on the AI thread.
var _landmark_solids: LandmarkSolids = null
var _landmark_models_seen: int = -1
## The realistic NPCs of the start (`ChennaiNpc`), for tests and the ground audit.
var npcs: Array[ChennaiNpc] = []
var _sync_start: int = 0
## Main-thread sync totals (µs): vehicles and drivers, walkers, crowd, the rest (signals, sound).
var _parts: Vector4i = Vector4i.ZERO


static func make(city: CityWorld, focus: Node3D) -> CityLife:
	var life := CityLife.new()
	life.name = "CityLife"
	life.world = city
	life.focus_node = focus
	return life


func _ready() -> void:
	world.streamer.chunk_shown.connect(func(cell: Vector2i) -> void:
		_ready_next[cell] = true
		_cells_added = true
		_cells_changed = true)
	world.streamer.chunk_hidden.connect(func(cell: Vector2i) -> void:
		_ready_next.erase(cell)
		_cells_changed = true)
	for cell in world.streamer.shown_cells():
		_ready_next[cell] = true
	WorldOrigin.shifted.connect(func(_o: Vector3) -> void:
		if heads != null:
			heads.use(heads.signals))


func hour() -> float:
	return hour_override if hour_override >= 0.0 else GameLoop.clock.hour


func focus_world() -> Vector2:
	if focus_node != null and focus_node.is_inside_tree():
		return WorldOrigin.to_world(focus_node.global_position)
	return world.focus


## Loading work: the first area round `start`, the models and every view. "" or the error.
## Called with a short line at each stage of `prepare` (main sets the boot log's mark).
var progress: Callable = Callable()


func _progress(what: String) -> void:
	if progress.is_valid():
		progress.call(what)


func prepare(start: Vector2) -> String:
	_source = world.source
	_stations = await BackgroundTask.start(AiArea.read_stations.bind(AiArea.RAIL)).finish(get_tree())
	var source := _source
	var stations := _stations
	var area: AiArea = await BackgroundTask.start(func() -> AiArea: return AiArea.build(source, start, stations)).finish(get_tree())
	if area == null:
		return Tr.t("err.traffic")
	_progress("people: road graph and places of the start")
	var people := PeopleManifest.open(PeoplePool.MANIFEST)
	var entries: Array[Dictionary] = []
	entries.assign(people.entries)
	cast = CastPicker.create(entries)
	cast.limit(WALKER_VARIETY, CROWD_VARIETY, CHILD_VARIETY)
	pool = PeoplePool.new()
	add_child(pool)
	var error := await pool.prepare(cast.used_ids())
	if error != "":
		return error
	_progress("people: %d cast models" % cast.used_ids().size())
	# The pool and, after it, the night's extra taxi and goods carriers (G-1144: out when the hour's mix
	# wants them; the presets' caps still limit the peak).
	population = AiPopulation.new(_source.get_bounds(), traffic_pool + AgentPresets.NIGHT_TAIL.size(), walker_pool, AgentPresets.chennai_mix(), 17)
	population.traffic_settings.tail = AgentPresets.NIGHT_TAIL.duplicate()
	population.ground_ready = _ground_ready
	population.solid = _solid
	if world.layouts != null:
		_heights = RoadHeights.create(world.layouts)
	# Closer spawn rings than the Three.js defaults: the phone's haze hides little beyond 170 m,
	# and a pool spread thinner than that leaves the street in front of the player empty.
	var ts := population.traffic_settings
	ts.spawn_min = 50.0
	ts.spawn_max = 170.0
	ts.despawn = 220.0
	ts.retire_beyond = 60.0
	var ws := population.walker_settings
	ws.spawn_min = 18.0
	ws.spawn_max = 85.0
	ws.despawn = 110.0
	ws.retire_beyond = 70.0
	# Each walker at their own figure's pace, so the walk clip keeps its feet planted (G-633).
	ws.paces = cast.walker_paces()
	error = await _load_vehicle_models()
	if error != "":
		return error
	_progress("people: vehicle models")
	# Footprints from the models (the AI keeps gaps by them).
	for k in population.traffic_settings.kinds:
		var t := VehicleCatalog.variant(k.name).type
		k.half_width = t.spec.half_extents.x
		k.half_length = t.spec.half_extents.z
	_ready_cells = _ready_next.duplicate()
	_solid_cells = _snapshot_solid()
	_read_landmark_solids()
	population.crowd_density = crowd_density
	population.traffic_rush = traffic_rush
	population.set_stops(_shelters_near(start))
	population.adopt(area, start, _obstacles(start), hour())
	population.traffic.on_change = _changing_agents
	population.walkers.on_change = _changing_agents
	for a in population.traffic.agents:
		var kind := population.traffic.kinds[a.kind]
		# Buses keep their door nodes: on a route they open them at stops (G-214).
		var v := TrafficVehicleView.make(kind.name, a.variation, kind.group == &"bus")
		v.agent_id = a.id
		add_child(v)
		v.set_shown(false)
		views.append(v)
		# A frame between views keeps the loading screen alive (each is a model instance).
		if a.id % 6 == 5:
			await get_tree().process_frame
	_progress("people: %d traffic views made" % views.size())
	pool.warm(cast.walkers, 2)
	_progress("people: walkers warmed")
	heads = SignalHeads.new()
	# A signal pole never stands in a carriageway (a crossing road, a junction) or on the railway (G-701).
	heads.blocked = _pole_blocked
	add_child(heads)
	heads.use(area.signals)
	_thread = Thread.new()
	_thread.start(_run_steps, Thread.PRIORITY_LOW)
	# Removed _spawn_chennai_npcs: the prototype ChennaiNpc stood frozen/hovering without a navmesh;
	# streets use the animated PeoplePool cast instead.
	_prepared = true
	return ""


## Spawns realistic ChennaiNpc instances on valid street nodes near `start` (Milestone 4).
func _spawn_chennai_npcs(area: AiArea, start: Vector2) -> void:
	var scene_path := "res://src/player/chennai_npc/chennai_npc.tscn"
	if not ResourceLoader.exists(scene_path):
		return
	var packed := ResourceLoader.load(scene_path) as PackedScene
	if packed == null:
		return
	# On the verge of real walking streets near the start, as the AI's pedestrians walk
	# (`AgentPresets` lane: half the width plus 1.4 m), never at fixed offsets: there is no
	# navigation mesh, so the agent walks straight between its two points and a point inside a
	# building left the figure stuck in a wall or pushed up onto a ledge.
	var walk := area.walk
	var candidates: Array[Vector2] = []  # (distance to start, edge)
	for e in walk.edge_count():
		if walk.edge_back[e] == 1 or walk.edge_length[e] < 14.0 or walk.road(e).is_raised():
			continue
		var d := walk.middle(e).distance_to(start)
		if d < 90.0:
			candidates.append(Vector2(d, e))
	candidates.sort()
	var made := 0
	for c in candidates:
		if made >= 3:
			break
		var e := int(c.y)
		var lateral := population.walker_settings.lane(walk, e, 0.0, 1.0 if made % 2 == 0 else -1.0)
		var w0 := walk.point_on(e, 2.0, lateral)
		var w1 := walk.point_on(e, minf(walk.edge_length[e] - 2.0, 20.0), lateral)
		if not _ground_ready(w0) or not _ground_ready(w1):
			continue
		made += 1
		var npc := packed.instantiate() as ChennaiNpc
		if npc == null:
			continue
		npc.add_to_group(WorldOrigin.GROUP)
		var y0 := _heights.height_at(w0) if _heights != null else 0.0
		var y1 := _heights.height_at(w1) if _heights != null else 0.0
		var p0 := WorldOrigin.to_scene(w0, y0 + 0.05)
		var p1 := WorldOrigin.to_scene(w1, y1 + 0.05)
		npc.position = p0
		npc.ground_height = world.drawn_ground_y
		add_child(npc)
		npcs.append(npc)
		var pts: Array[Vector3] = [p1, p0]
		npc.set_patrol_waypoints(pts, 2.0)


## On the AI thread: take the new area, then step as usual.
func _adopt_and_step(next: AiArea, dt: float, focus: Vector2, h: float, obstacles: PackedVector3Array, siren: Variant, walker_obs: PackedVector3Array = PackedVector3Array()) -> void:
	population.adopt(next, focus)
	population.step(dt, focus, h, obstacles, siren, walker_obs)


## Back on the main thread after a step that adopted an area: the signal heads follow it.
func _adopted() -> void:
	if _adopting != null:
		heads.use(_adopting.signals)
		_adopting = null


## The AI thread: one step per `_go`, then `_done`.
func _run_steps() -> void:
	while true:
		_go.wait()
		if _quit:
			return
		_work.call()
		_done.post()


func _load_vehicle_models() -> String:
	var names: Array[StringName] = []
	for k in population.traffic_settings.kinds:
		names.append(k.name)
	var files := vehicle_files(names)
	# A few threaded loads at a time (G-1153).
	for f in files:
		if ThreadedLoads.request(f) != OK:
			return Tr.t("err.start_loading", [f])
	for f in files:
		while ThreadedLoads.status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ThreadedLoads.take(f) == null:
			return Tr.t("err.load", [f])
	return ""


## The model files (every LOD) of these traffic variants, each once.
static func vehicle_files(names: Array[StringName]) -> PackedStringArray:
	var files: PackedStringArray = []
	for n in names:
		var m := VehicleCatalog.manifest_for(VehicleCatalog.variant(n).type)
		if m == null:
			continue
		for lod: Dictionary in m.lods():
			var f := String(lod["file"])
			if not files.has(f) and ResourceLoader.exists(f):
				files.append(f)
	return files


## The models `prepare` loads, known before it runs (the cast pick is fixed; the traffic is the
## Chennai mix and its night tail), so loading can request them early (phones, G-1482).
static func start_model_files() -> PackedStringArray:
	var names: Array[StringName] = []
	for k in AgentPresets.chennai_mix():
		names.append(k.name)
	names.append_array(AgentPresets.NIGHT_TAIL)
	var files := vehicle_files(names)
	var people := PeopleManifest.open(PeoplePool.MANIFEST)
	var entries: Array[Dictionary] = []
	entries.assign(people.entries)
	var picker := CastPicker.create(entries)
	picker.limit(WALKER_VARIETY, CROWD_VARIETY, CHILD_VARIETY)
	for id in picker.used_ids():
		var p := people.model_path(id)
		if p != "" and not files.has(p):
			files.append(p)
	return files


## Every change to the agents from game code (hold, let go, scare…) must come between the AI's
## steps (`between_steps`): the step runs on the AI thread and iterates the same agents and
## dictionaries, and a change in the middle of it crashed that thread (signal 11; Carjacking's
## scare from a boarding event, G-364). Counted and reported if it happens anyway.
func _changing_agents(what: StringName) -> void:
	if _busy:
		stats["off_step_changes"] = int(stats.get("off_step_changes", 0)) + 1
		push_error("CityLife: AgentSystem.%s called while the AI step may be running; call it from between_steps" % what)


## Worker-thread side of the gate: only the snapshot taken between steps is read.
func _ground_ready(p: Vector2) -> bool:
	return _ready_cells.has(_source.cell_at(p))


## Whether a pole at `p` (world metres) would stand in a carriageway or on the railway. Never
## waits: where the road layout of that tile is not built yet it answers no.
func _pole_blocked(p: Vector2) -> bool:
	if world == null or world.layouts == null:
		return false
	var regional := _source as RegionalWorldSource
	if regional != null and not world.layouts.has_tile(regional.tile_of(regional.cell_at(p))):
		return false
	if world.layouts.layout_for(_source.cell_at(p)).on_carriageway(p, 0.2):
		return true
	var kit := world.streamer.kit if world.streamer != null else null
	return kit != null and kit.clearway != null and kit.clearway.on_rail(p)


## Worker-thread side of `AiPopulation.solid`: inside a building of a shown chunk (the snapshot
## of `_snapshot_solid`, replaced only between steps).
func _solid(p: Vector2) -> bool:
	if _landmark_solids != null and _landmark_solids.has_point(p):
		return true
	var entry: Array = _solid_cells.get(_source.cell_at(p), [])
	if entry.is_empty():
		return false
	var buildings: Array[Building] = entry[0]
	var boxes: Array[Rect2] = entry[1]
	return StreetFurniture.in_building(buildings, boxes, p, 0.0)


## The landmarks' solid parts (`LandmarkSolids`), made again only when the number of landmark models
## in the city changed (main thread, between steps: the AI thread reads the old one until then).
func _read_landmark_solids() -> void:
	if world == null:
		return
	var holder := world.get_node_or_null("Landmarks")
	var models := holder.get_child_count() if holder != null else 0
	if models == _landmark_models_seen:
		return
	_landmark_models_seen = models
	_landmark_solids = LandmarkSolids.from_city(world.landmarks, holder)


## The shown chunks' buildings and their boxes by cell (main thread, between steps).
func _snapshot_solid() -> Dictionary[Vector2i, Array]:
	var out: Dictionary[Vector2i, Array] = {}
	if world == null or world.streamer == null:
		return out
	for b in world.streamer.shown_builds():
		if b.chunk == null or b.chunk.buildings.is_empty():
			continue
		var cell := _source.cell_at(b.centre)
		var old: Array = _solid_cells.get(cell, [])
		# The chunk's data does not change while shown: keep the boxes already made.
		if not old.is_empty() and (old[0] as Array[Building]) == b.chunk.buildings:
			out[cell] = old
		else:
			# A copy: when the chunk is hidden a streamer worker clears its list, which could
			# race a crowd step still reading this snapshot (an out-of-bounds read, G-1919).
			var own: Array[Building] = b.chunk.buildings.duplicate()
			out[cell] = [own, StreetFurniture.building_boxes(own)]
	return out


## How far a traffic vehicle stands above the height the AI gives it (the physics plane, or a deck):
## onto the carriageway as drawn, 6 to 8.2 cm up by class and surface (`GroundMeshes.road_y`), as the
## people stand on it (G-530); its tyres sank that far into the road before (G-913). The lift is the
## same all along a road, on a ramp too (the AI's height follows the deck), so it is measured again
## only after VEHICLE_LIFT_STEP metres.
func _vehicle_lift(i: int, pos: Vector2, near_y: float) -> float:
	var g: GroundSurface = world.drawn_ground if world != null else null
	if g == null:
		return 0.0
	var c: Vector3 = _lift_cache.get(i, Vector3(INF, INF, 0.0))
	if absf(c.x - pos.x) < VEHICLE_LIFT_STEP and absf(c.y - pos.y) < VEHICLE_LIFT_STEP:
		return c.z
	var lift := clampf(g.height_at(pos, near_y) - near_y, 0.0, VEHICLE_LIFT_MAX)
	_lift_cache[i] = Vector3(pos.x, pos.y, lift)
	return lift


## Height of the drawn ground under a figure (`GroundSurface`, G-530), cached per figure until it
## has moved GROUND_CACHE_STEP; `near_y` is the deck height the AI gives it (0 on the ground).
func _ground_y(key: int, pos: Vector2, near_y: float) -> float:
	var g: GroundSurface = world.drawn_ground if world != null else null
	if g == null:
		return maxf(near_y, 0.0)
	var c: Vector3 = _ground_cache.get(key, Vector3(INF, INF, 0.0))
	if absf(c.x - pos.x) < GROUND_CACHE_STEP and absf(c.y - pos.y) < GROUND_CACHE_STEP:
		return c.z
	if _ground_cache.size() >= GROUND_CACHE_MAX:
		_ground_cache.clear()
	var y := g.height_at(pos, near_y)
	_ground_cache[key] = Vector3(pos.x, pos.y, y)
	return y


## Between steps: the people the player has been pushing at step aside (`figures.asides`).
func _let_past() -> void:
	for key: int in figures.asides:
		if key >= 0 and population.crowd != null:
			population.crowd.step_aside(key, figures.asides[key])
		elif key <= WALKER_KEY and WALKER_KEY - key < population.walkers.agents.size():
			population.walkers.shove(population.walkers.agents[WALKER_KEY - key], figures.asides[key])
	figures.asides.clear()


func _physics_process(delta: float) -> void:
	if not _prepared:
		return
	if not traffic_on:
		return
	var t0 := Time.get_ticks_usec()
	_frame += 1
	_since += delta
	_age += delta
	var stepping := not _busy or _frame % STEP_EVERY == 0
	var focus := focus_world()
	if stepping and _busy:
		if _done.try_wait():
			_busy = false
			_adopted()
		elif _frame - _step_frame < (ADOPT_PATIENCE if _adopting != null else ai_patience):
			stepping = false
			stats["late"] = int(stats.get("late", 0)) + 1
		else:
			_done.wait()
			_busy = false
			_adopted()
	var t1 := Time.get_ticks_usec()
	if stepping:
		if _area_task != null and _area_task.is_done():
			_next_area = _area_task.result()
			_area_task = null
		_let_past()
		between_steps.emit(_since)
		_snapshot()
		_age = 0.0
	_sync(delta, focus)
	figures.hold_bodies(self, focus_node as PlayerController, delta)
	if stepping:
		if _cells_changed:
			_ready_cells = _ready_next.duplicate()
			_solid_cells = _snapshot_solid()
			_read_landmark_solids()
			if _cells_added:
				_ground_cache.clear()
				_lift_cache.clear()
				_cells_added = false
			_cells_changed = false
		if world.world_ready_around(focus):
			var veh := _collect_vehicle_inputs(focus)
			var obstacles: PackedVector3Array = veh["obstacles"]
			var walker_obs := _street_obstacles(focus)
			if clear_spots.is_valid():
				walker_obs.append_array(clear_spots.call() as PackedVector3Array)
			var siren: Variant = veh["siren"]
			var h := hour()
			_step_dt = _since if _since > 0.0 else delta
			population.traffic_cap = traffic_cap
			population.walker_cap = walker_cap
			population.crowds_on = crowds_on
			population.crowd_density = crowd_density
			population.traffic_rush = traffic_rush
			population.solid_boxes = veh["boxes"]
			parted_from_boxes += population.parted_boxes
			_hand_view()
			_stops_left -= _step_dt
			if _stops_left <= 0.0:
				_stops_left = STOPS_EVERY
				population.set_stops(_shelters_near(focus))
			if _next_area != null:
				_adopting = _next_area
				_next_area = null
				_work = _adopt_and_step.bind(_adopting, _step_dt, focus, h, obstacles, siren, walker_obs)
			else:
				_work = population.step.bind(_step_dt, focus, h, obstacles, siren, walker_obs)
			_step_frame = _frame
			_busy = true
			_go.post()
		_since = 0.0
		if _area_task == null and _next_area == null and _adopting == null and population.needs_area(focus):
			var source := _source
			var stations := _stations
			_area_task = BackgroundTask.start(func() -> AiArea: return AiArea.build(source, focus, stations))
	var t2 := Time.get_ticks_usec()
	stats["wait"] = t1 - t0
	stats["sync"] = t2 - t1
	stats["frames"] = int(stats["frames"]) + 1
	stats["wait_total"] = int(stats["wait_total"]) + t1 - t0
	stats["sync_total"] = int(stats["sync_total"]) + t2 - t1
	stats["sync_max"] = maxi(int(stats["sync_max"]), t2 - t1)
	if stepping:
		stats["step"] = population.cost_usec.x + population.cost_usec.y + population.cost_usec.z
		stats["steps"] = int(stats["steps"]) + 1
		stats["step_total"] = int(stats["step_total"]) + int(stats["step"])
		stats["traffic_total"] = int(stats["traffic_total"]) + population.cost_usec.x
		stats["walkers_total"] = int(stats["walkers_total"]) + population.cost_usec.y
		stats["crowd_total"] = int(stats["crowd_total"]) + population.cost_usec.z


## Copy what the views need of the finished step (the worker writes the agents during the next).
func _snapshot() -> void:
	_vehicle_state = _state_of(population.traffic)
	_walker_state = _state_of(population.walkers)
	_people = population.people
	_people_reach = PEOPLE_REACH
	_all_drawn = true
	var ws: PackedVector4Array = _walker_state[0]
	if figure_cap <= 0:
		_people_reach = -1.0
		return
	if ws.size() + _people.size() <= figure_cap:
		return
	var cam := WorldOrigin.to_world(_camera_point())
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var look := Vector2.ZERO
	if camera != null:
		look = Vector2(-camera.global_basis.z.x, -camera.global_basis.z.z).normalized()
	var keys := PackedInt64Array()
	var ranks := PackedFloat32Array()
	for i in ws.size():
		if ws[i].w >= 0.0:
			keys.append(WALKER_KEY - i)
			ranks.append(_rank(WALKER_KEY - i, Vector2(ws[i].x, ws[i].y) - cam, look))
	for p in _people:
		keys.append(p.key)
		ranks.append(_rank(p.key, p.pos - cam, look))
	if ranks.size() > figure_cap:
		var order := ranks.duplicate()
		order.sort()
		_all_drawn = false
		_drawn_keys.clear()
		for i in keys.size():
			if ranks[i] <= order[figure_cap - 1]:
				_drawn_keys[keys[i]] = true


## Who is drawn first when there are more people than `figure_cap` (low first): the nearest, those
## drawn already before the rest, and those behind the camera last. By distance alone, two people as
## far as each other took turns at the last figure: one went and one came, in plain sight.
func _rank(key: int, off: Vector2, look: Vector2) -> float:
	var r := off.length()
	if off.dot(look) < -1.0 and r > 4.0:
		return r * 2.0
	return r * 0.65 if figures.shown(key) != null else r


## Per agent: (x, z, heading, speed), with w = -1 for an agent put away; y in a second array, the way
## they are turned (NAN: their heading) in a third.
static func _state_of(s: AgentSystem) -> Array:
	var xz := PackedVector4Array()
	var ys := PackedFloat32Array()
	xz.resize(s.agents.size())
	ys.resize(s.agents.size())
	var faces := PackedFloat32Array()
	faces.resize(s.agents.size())
	for a in s.agents:
		# A vehicle reversing out from behind an obstacle has a negative speed; -1 means put away.
		xz[a.id] = Vector4(a.pos.x, a.pos.y, a.heading, maxf(a.speed, 0.0) if a.active else -1.0)
		ys[a.id] = a.y
		faces[a.id] = a.face
	return [xz, ys, faces]


func reset_stats() -> void:
	for k: String in stats:
		stats[k] = 0
	_parts = Vector4i.ZERO


## Main-thread sync per frame by part (µs): vehicles and drivers, walkers, crowd, the rest.
func sync_parts() -> Vector4i:
	return _parts / maxi(1, int(stats["frames"]))


## The player (and the vehicle they drive, and any vehicle near) as obstacles, world metres.
## Adds a system's obstacles (`source`: () -> PackedVector3Array) and, optionally, the same vehicles
## as boxes (`boxes`: () -> PackedFloat32Array) the walkers and the crowd are parted from (G-1162).
func add_obstacles(source: Callable, boxes: Callable = Callable()) -> void:
	if source.is_valid():
		_obstacle_sources.append(source)
	if boxes.is_valid():
		_box_sources.append(boxes)


## The vehicles that are not traffic agents (driven, parked, the added sources') as boxes
## [x, z, heading, half length, half width], world metres (G-1162).
## Single pass over active vehicles in `Vehicle.GROUP` collecting obstacle circles, solid boxes, and siren.
func _collect_vehicle_inputs(focus: Vector2) -> Dictionary:
	var obstacles := PackedVector3Array()
	if focus_node != null and focus_node.is_visible_in_tree():
		obstacles.append(Vector3(focus.x, focus.y, PLAYER_RADIUS))
	if extra_obstacles.is_valid():
		obstacles.append_array(extra_obstacles.call() as PackedVector3Array)
	for source in _obstacle_sources:
		obstacles.append_array(source.call() as PackedVector3Array)
	var boxes := PackedFloat32Array()
	for source in _box_sources:
		boxes.append_array(source.call() as PackedFloat32Array)
	var siren: Variant = null
	var reach_sq := VEHICLE_REACH * VEHICLE_REACH
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v == null or not v.is_inside_tree():
			continue
		var at := WorldOrigin.to_world(v.global_position)
		if siren == null and v.is_driven() and v.siren():
			var sf := -v.global_basis.z
			siren = Vector3(at.x, at.y, atan2(-sf.x, -sf.z))
		if at.distance_squared_to(focus) > reach_sq:
			continue
		var h := v.type.spec.half_extents
		var fwd3 := -v.global_basis.z
		var heading := atan2(-fwd3.x, -fwd3.z)
		boxes.append(at.x)
		boxes.append(at.y)
		boxes.append(heading)
		boxes.append(h.z)
		boxes.append(h.x)
		var fwd := Vector2(fwd3.x, fwd3.z).normalized()
		var r := maxf(h.x, 0.4) + 0.15
		var pieces := maxi(1, ceili(h.z / r))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var p := at + fwd * (h.z - r) * t
			obstacles.append(Vector3(p.x, p.y, r))
	return {"obstacles": obstacles, "boxes": boxes, "siren": siren}


func _vehicle_boxes(focus: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v == null or not v.is_inside_tree():
			continue
		var at := WorldOrigin.to_world(v.global_position)
		if at.distance_to(focus) > VEHICLE_REACH:
			continue
		var h := v.type.spec.half_extents
		var fwd3 := -v.global_basis.z
		out.append_array(PackedFloat32Array([at.x, at.y, atan2(-fwd3.x, -fwd3.z), h.z, h.x]))
	for source in _box_sources:
		out.append_array(source.call() as PackedFloat32Array)
	return out


func _obstacles(focus: Vector2) -> PackedVector3Array:
	var out := PackedVector3Array()
	if focus_node != null and focus_node.is_visible_in_tree():
		out.append(Vector3(focus.x, focus.y, PLAYER_RADIUS))
	if extra_obstacles.is_valid():
		out.append_array(extra_obstacles.call() as PackedVector3Array)
	for source in _obstacle_sources:
		out.append_array(source.call() as PackedVector3Array)
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v == null or not v.is_inside_tree():
			continue
		var at := WorldOrigin.to_world(v.global_position)
		if at.distance_to(focus) > VEHICLE_REACH:
			continue
		var h := v.type.spec.half_extents
		var fwd3 := -v.global_basis.z
		var fwd := Vector2(fwd3.x, fwd3.z).normalized()
		var r := maxf(h.x, 0.4) + 0.15
		var pieces := maxi(1, ceili(h.z / r))
		for i in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
			var p := at + fwd * (h.z - r) * t
			out.append(Vector3(p.x, p.y, r))
	return out


## Room ahead of a vehicle that is not AI traffic (a police car, G-992) among the AI's vehicles as
## last drawn, world metres: the distance from its nose to the nearest traffic box in its path
## within `reach`, INF for none, or a negative number when its box already overlaps one (by about
## that much). Main thread; reads the snapshot taken between steps.
func traffic_clear_ahead(pos: Vector2, heading: float, half: Vector2, reach: float) -> float:
	if population == null or _vehicle_state.is_empty():
		return INF
	var vs: PackedVector4Array = _vehicle_state[0]
	var traffic := population.traffic
	var f := Vector2(-sin(heading), -cos(heading))
	var clear := INF
	for i in mini(vs.size(), traffic.agents.size()):
		var st := vs[i]
		if st.w < 0.0:
			continue
		var p := Vector2(st.x, st.y)
		var k := traffic.kinds[traffic.agents[i].kind]
		var r := p - pos
		var far := reach + half.y + k.half_length
		if r.length_squared() > far * far:
			continue
		if AgentSystem.boxes_overlap(pos, heading, half.y, half.x, p, st.z, k.half_length, k.half_width):
			return -minf(1.0, half.y + k.half_length - absf(r.dot(f)))
		var c := absf(cos(st.z - heading))
		var sn := absf(sin(st.z - heading))
		var depth := c * k.half_length + sn * k.half_width
		var side := sn * k.half_length + c * k.half_width
		var ahead := r.dot(f)
		if ahead <= 0.0 or absf(r.x * f.y - r.y * f.x) >= half.x + side:
			continue
		clear = minf(clear, ahead - depth - half.y)
	return clear


## Static poles and solid tree trunks near `focus` so pedestrians steer clear of them.
func _street_obstacles(focus: Vector2) -> PackedVector3Array:
	var out := PackedVector3Array()
	if world == null or world.streamer == null:
		return out
	var max_r := PEOPLE_REACH + 15.0
	var max_r2 := max_r * max_r
	var chunk_r := max_r + 185.0
	var chunk_r2 := chunk_r * chunk_r
	for b in world.streamer.shown_builds():
		if b.street_obstacles.is_empty() or b.centre.distance_squared_to(focus) > chunk_r2:
			continue
		for o in b.street_obstacles:
			var dx := o.x - focus.x
			var dz := o.y - focus.y
			if dx * dx + dz * dz <= max_r2:
				out.append(o)
	return out


## The siren of a driven emergency vehicle, as (x, z, heading), or null.
func _siren() -> Variant:
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v != null and v.is_driven() and v.siren():
			var at := WorldOrigin.to_world(v.global_position)
			var f := -v.global_basis.z
			return Vector3(at.x, at.y, atan2(-f.x, -f.z))
	return null


## The camera's place and look on the ground to the AI, between steps: walkers are put on the map
## out of its sight (G-1142).
func _hand_view() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		population.set_view(Vector2.ZERO, Vector2.ZERO)
		return
	var forward := -camera.global_basis.z
	population.set_view(WorldOrigin.to_world(camera.global_position), Vector2(forward.x, forward.z))


func _camera_point() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam != null else Vector3.ZERO


## Copy the last step's agents to their views (main thread). Between steps (the AI steps every
## STEP_EVERY physics frames) everyone moves on along their heading at their speed for the time
## since the step, so motion stays smooth at 60 Hz.
func _sync(dt: float, focus: Vector2) -> void:
	_sync_start = Time.get_ticks_usec()
	var pframe := Engine.get_process_frames()
	var animate_now := pframe != _sync_drawn_frame
	if animate_now:
		_sync_drawn_frame = pframe
	var anim_dt := _sync_pending_dt + dt
	if animate_now:
		_sync_pending_dt = 0.0
	else:
		_sync_pending_dt = anim_dt
	var cam := _camera_point()
	var cam_world := WorldOrigin.to_world(cam)
	var reach_sq := _people_reach * _people_reach
	var camera := get_viewport().get_camera_3d()
	var ahead := _age
	if animate_now:
		pool.begin_frame()
		figures.begin_frame()
	var traffic := population.traffic
	var want_sounds := Sound.active and animate_now
	var sounds: Array[Dictionary] = []
	var vs: PackedVector4Array = _vehicle_state[0]
	var vy: PackedFloat32Array = _vehicle_state[1]
	for i in mini(vs.size(), views.size()):
		var v := views[i]
		if taken.has(i):
			continue
		var st := vs[i]
		if st.w < 0.0:
			_show_vehicle(v, false)
			continue
		var pos := Vector2(st.x, st.y) + Vector2(-sin(st.z), -cos(st.z)) * st.w * ahead
		var at := WorldOrigin.to_scene(pos, vy[i])
		_show_vehicle(v, true)
		var d := at.distance_to(cam)
		# Drawn on the carriageway (G-913), felt on the physics plane with the driven vehicles.
		v.set_pose(at, st.z, st.w, dt, d, _vehicle_lift(i, pos, vy[i]))
		if animate_now:
			var k := traffic.kinds[traffic.agents[i].kind]
			if d < (rider_reach if v.open_seat else driver_reach):
				var who := cast.driver(k.group, i)
				var fig := pool.take(-1 - i, who) if who != "" else null
				if fig != null:
					var seat := v.driver_transform()
					fig.global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * SEAT_HIP)
					fig.play(&"sit", 0.0, traffic.agents[i].variation * 4.0)
					fig.set_seat(driver_seat(v.variant.type, v.stopped_foot()))
					fig.advance(anim_dt, d, camera == null or camera.is_position_in_frustum(seat.origin))
			if want_sounds:
				sounds.append({"id": i, "position": at, "speed": st.w, "kind": sound_kind(k)})
	var tv := Time.get_ticks_usec()
	if not stagger.is_empty():
		for id: int in stagger.keys():
			stagger[id] -= dt
			if stagger[id] <= 0.0:
				stagger.erase(id)
	var watching := _watch_left > 0.0
	if watching:
		_watch_left -= dt
	if not animate_now:
		_parts += Vector4i(tv - _sync_start, 0, 0, 0)
		return
	var ws: PackedVector4Array = _walker_state[0]
	var wy: PackedFloat32Array = _walker_state[1]
	var wf: PackedFloat32Array = _walker_state[2]
	for i in ws.size():
		var st := ws[i]
		if st.w < 0.0 or downed.has(i) or not (_all_drawn or _drawn_keys.has(WALKER_KEY - i)):
			continue
		var pos := Vector2(st.x, st.y) + Vector2(-sin(st.z), -cos(st.z)) * st.w * ahead
		# Cull in world XZ before sampling terrain; vertical distance can only make a figure
		# farther from the camera, so the exact 3D test below still decides visibility.
		if _people_reach < 0.0 or pos.distance_squared_to(cam_world) > reach_sq:
			continue
		var s := figures.move(WALKER_KEY - i, pos, wf[i] if not is_nan(wf[i]) else st.z, st.w, anim_dt)
		var at := WorldOrigin.to_scene(s.pos, _ground_y(WALKER_KEY - i, s.pos, wy[i]))
		var d := at.distance_to(cam)
		if d > _people_reach:
			continue
		var fig := pool.take(WALKER_KEY - i, cast.walker(i))
		if fig == null:
			continue
		figures.draw(fig, s, at, &"idle", population.walkers.agents[i].variation * 3.0)
		if animate_now:
			fig.advance(anim_dt, d, camera == null or camera.is_position_in_frustum(at + Vector3(0, 1.0, 0)))
		else:
			fig.defer_advance(dt)
	var tw := Time.get_ticks_usec()
	children_kept_out = 0
	for p in _people:
		if downed_crowd.has(p.key) or not (_all_drawn or _drawn_keys.has(p.key)):
			continue
		if (p.child or p.play) and not fight_points.is_empty() and not FightSafety.child_allowed(p.pos, fight_points):
			children_kept_out += 1
			continue
		var pos := p.pos
		if p.pose == CrowdField.WALK:
			pos += Vector2(-sin(p.yaw), -cos(p.yaw)) * p.speed * ahead
		# Most crowd entries are outside the figure budget. Avoid cast lookups, ground queries and
		# scene transforms for them on every physics frame.
		if _people_reach < 0.0 or pos.distance_squared_to(cam_world) > reach_sq:
			continue
		var who := cast.crowd_person(p.look, p.child, p.play)
		if who == "":
			continue
		var yaw := p.yaw
		if watching and not p.alarmed and pos.distance_squared_to(_watch_at) > 0.5 and pos.distance_squared_to(_watch_at) < StreetHits.BYSTANDER_REACH * StreetHits.BYSTANDER_REACH:
			var to := _watch_at - pos
			yaw = atan2(-to.x, -to.y)
		var s := figures.move(p.key, pos, yaw, p.speed if p.pose == CrowdField.WALK else 0.0, anim_dt)
		var at := WorldOrigin.to_scene(s.pos, _ground_y(p.key, s.pos, 0.0))
		var d := at.distance_to(cam)
		if d > _people_reach:
			continue
		var fig := pool.take(p.key, who)
		if fig == null:
			continue
		# Sitting on the sand has no clip (the cast's `sit` is on a seat): they stand.
		figures.draw(fig, s, at, &"talk" if p.pose == CrowdField.TALK and not p.alarmed else &"idle", float(p.look) * 0.01)
		if animate_now:
			fig.advance(anim_dt, d, camera == null or camera.is_position_in_frustum(at + Vector3(0, 1.0, 0)))
		else:
			fig.defer_advance(dt)
	if extra_people.is_valid():
		for e: Array in extra_people.call(cam) as Array:
			var who := cast.crowd_person(int(e[4]), false, false)
			if who == "":
				continue
			var fig := pool.take(-200000 - absi(int(e[0])) % 100000, who)
			if fig == null:
				continue
			var at := e[1] as Vector3
			fig.global_transform = Transform3D(Basis(Vector3.UP, float(e[2])), at)
			var pace := float(e[3])
			# Optional 6th element (G-564): a SeatPose to sit with, or &"talk"; else as before.
			var pose: Variant = e[5] if e.size() > 5 else null
			if pose is SeatPose:
				fig.set_seat(pose as SeatPose)
			elif pose is StringName and pose == &"talk" and pace <= 0.05:
				fig.play(&"talk", 0.0, float(int(e[4])) * 0.01)
			else:
				fig.play(&"walk" if pace > 0.05 else &"idle", pace, float(int(e[4])) * 0.01)
			if animate_now:
				fig.advance(anim_dt, at.distance_to(cam), camera == null or camera.is_position_in_frustum(at + Vector3(0, 1.0, 0)))
			else:
				fig.defer_advance(dt)
	var tc := Time.get_ticks_usec()
	pool.end_frame()
	figures.end_frame()
	if animate_now:
		heads.refresh(focus)
		if Sound.active:
			Sound.set_traffic(sounds, anim_dt, hour())
			Sound.set_street(population.levels.get("place", &"") as StringName)
	_parts += Vector4i(tv - _sync_start, tw - tv, tc - tw, Time.get_ticks_usec() - tc)


## Everyone out of sight at once (traffic switched off); the AI's step is collected first.
func _hide_all() -> void:
	if _busy:
		_done.wait()
		_busy = false
	for v in views:
		if not taken.has(v.agent_id):
			_show_vehicle(v, false)
	pool.begin_frame()
	pool.end_frame()
	heads.visible = false
	if Sound.active:
		Sound.set_traffic([] as Array[Dictionary], 0.0, hour())


## A street incident at a world point (G-363): the crowd near it turns to look for a while, and
## `incident` is emitted. Walkers are scared by the caller (between steps).
func report_incident(what: StringName, at: Vector2, look_seconds: float = StreetHits.SCARE_SECONDS) -> void:
	_watch_at = at
	_watch_left = look_seconds
	incident.emit(what, at)


## Settings changed: re-read the place so new caps apply at the next step.
func refresh_caps() -> void:
	if population != null:
		population.traffic_cap = traffic_cap
		population.walker_cap = walker_cap
		population.crowds_on = crowds_on
		population.crowd_density = crowd_density
		population.traffic_rush = traffic_rush
		population.refresh_levels()


## The bus shelters (`StreetFurniture.Shelter`, G-930) round a world point as (x, z, yaw), for the
## people waiting at them (G-1061). Only tiles whose layout is built are read (never blocks).
func _shelters_near(at: Vector2, reach: float = STOPS_REACH) -> PackedVector3Array:
	var out := PackedVector3Array()
	if world == null or world.layouts == null or _source == null:
		return out
	var regional := _source as RegionalWorldSource
	var lo := _source.cell_at(at - Vector2(reach, reach))
	var hi := _source.cell_at(at + Vector2(reach, reach))
	var reach_sq := reach * reach
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var cell := Vector2i(cx, cz)
			if regional != null and not world.layouts.has_tile(regional.tile_of(cell)):
				continue
			var layout := world.layouts.layout_for(cell)
			if layout == null:
				continue
			for s: StreetFurniture.Shelter in layout.shelters.get(cell, []):
				if s.position.distance_squared_to(at) <= reach_sq:
					out.append(Vector3(s.position.x, s.position.y, s.yaw))
	return out


func _show_vehicle(v: TrafficVehicleView, on: bool) -> void:
	if v.visible == on:
		return
	v.set_shown(on)


## The engine sound of a look (`SoundProfiles.sound_kind` names).
static func sound_kind(k: AgentPresets.Kind) -> String:
	match k.group:
		&"bike":
			return "motorbike"
		&"auto":
			return "auto_rickshaw"
		&"bus":
			return "bus"
	if k.name in [&"saloon", &"suv", &"coupe"]:
		return String(k.name)
	return "hatchback"


## Counts for the HUD, tests and the frame-time log.
func counts() -> Dictionary:
	if population == null or population.traffic == null:
		return {}
	return {"vehicles": population.traffic.active_count(), "walkers": population.walkers.active_count(), "crowd": population.people.size(), "figures": pool.shown(), "made": pool.made, "place": population.levels.get("place", &"")}


func _exit_tree() -> void:
	if _thread != null:
		if _busy:
			_done.wait()
			_busy = false
		_quit = true
		_go.post()
		_thread.wait_to_finish()
		_thread = null


## The seat pose of a vehicle type's driver (cached per type; the solve is cached per figure).
## `foot_down`: a stopped two-wheeler's rider with the left foot on the road (G-1102), its own
## cached pose.
func driver_seat(t: VehicleType, foot_down: bool = false) -> SeatPose:
	var id := t.get_instance_id() * 2 + (1 if foot_down and t.leans else 0)
	if not _driver_seats.has(id):
		var seat := RidePoses.driver(t, SEAT_HIP)
		if foot_down and t.leans:
			seat.ground_foot = RidePoses.ground_foot(t, 0.0)
			seat.set_foot_down(1.0)
		_driver_seats[id] = seat
	return _driver_seats[id]
