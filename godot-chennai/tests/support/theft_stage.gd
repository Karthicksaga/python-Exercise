class_name TheftStage
extends Node3D
## Carjacking without the city, for `VehicleChecks` (tests and `tests/tools/vehicle_matrix.gd`): a
## `CityLife` that holds one stopped traffic vehicle of any variant with its driver, and a real
## `Carjacking` on a yard's `Driving`. No map, no AI steps: the stage itself emits `between_steps`.

var life: CityLife
var jack: Carjacking
var driving: Driving
var police_id: int = -1
var _police: Dictionary = {}
var _people := PackedStringArray()


## Builds it under `yard` (awaitable: the drivers' models load). "" or the error.
func prepare(yard: VehicleYard) -> String:
	driving = yard.driving
	var world := CityWorld.new()
	var eye := Camera3D.new()
	eye.name = "Camera"
	world.add_child(eye)
	add_child(world)
	life = CityLife.make(world, yard.rig.body)
	life.hour_override = 12.0
	var manifest := PeopleManifest.open(PeoplePool.MANIFEST)
	var entries: Array[Dictionary] = []
	entries.assign(manifest.entries)
	life.cast = CastPicker.create(entries)
	life.cast.limit(CityLife.WALKER_VARIETY, CityLife.CROWD_VARIETY, CityLife.CHILD_VARIETY)
	life.pool = PeoplePool.new()
	life.add_child(life.pool)
	add_child(life)
	life.population = AiPopulation.new(Rect2(-1000, -1000, 2000, 2000), 0, 0, AgentPresets.chennai_mix(), 3)
	var empty := RoadGraph.new()
	life.population.traffic = AgentSystem.new(empty, life.population.bounds, life.population.traffic_settings)
	life.population.walkers = AgentSystem.new(empty, life.population.bounds, life.population.walker_settings)
	for group: StringName in [&"car", &"auto", &"bike", &"bus"]:
		for i in 2:
			var who := life.cast.driver(group, i)
			if who != "" and not _people.has(who):
				_people.append(who)
	if not _people.has("police-constable"):
		_people.append("police-constable")
	var error := await life.pool.prepare(_people)
	if error != "":
		return error
	jack = Carjacking.make(life, driving)
	jack.police_source = func() -> Array: return [] if _police.is_empty() else [_police]
	jack.police_take = _take_police
	add_child(jack)
	jack.set_forced_reaction(Carjack.REACTION_RUN)
	jack.forced_pleads = 0
	return ""


func _physics_process(dt: float) -> void:
	if jack != null:
		life.between_steps.emit(dt)


## The traffic group of a type (`AgentPresets.Kind.group`).
static func group_of(t: VehicleType) -> StringName:
	if t.kind == &"bus" or t.kind == &"auto" or t.kind == &"bike" or t.kind == &"ambulance":
		return t.kind
	return &"car"


## Puts a stopped, driven `id` at `at` (scene) and returns the request id for `Carjacking.request`.
func put(id: StringName, at: Vector3, heading: float) -> int:
	var t := VehicleCatalog.variant(id).type
	var p := WorldOrigin.to_world(at)
	if id == &"police":
		police_id = 1
		_police = {"id": PoliceWiring.POLICE_ID_BASE - police_id, "police_id": police_id, "kind": "car", "x": p.x, "z": p.y, "heading": heading, "speed": 0.0, "half_width": t.spec.half_extents.x, "half_length": t.spec.half_extents.z, "y": at.y - VehicleModel.settled_ground(t.spec)}
		return PoliceWiring.POLICE_ID_BASE - police_id
	var traffic := life.population.traffic
	var k := AgentPresets.Kind.make(id, 1.0, 1.0, 16.0, 1.0, t.spec.half_extents.x, t.spec.half_extents.z, 1.8)
	k.group = group_of(t)
	traffic.kinds = traffic.kinds.duplicate()
	traffic.kinds.append(k)
	var a := AgentSystem.Agent.new()
	# Two drivers' models are loaded: the ids take turns on them.
	a.id = traffic.agents.size()
	a.variation = 0.37
	a.kind = traffic.kinds.size() - 1
	a.pos = p
	a.y = at.y
	a.heading = heading
	traffic.agents.append(a)
	var v := TrafficVehicleView.make(id, a.variation, k.group == &"bus")
	v.agent_id = a.id
	life.add_child(v)
	v.set_pose(Vector3(at.x, at.y, at.z), heading, 0.0, 1.0 / 60.0, 5.0)
	v.set_shown(true)
	life.views.append(v)
	return a.id


func _take_police(_run: int) -> Dictionary:
	if _police.is_empty():
		return {}
	var out := {"at": Vector2(float(_police["x"]), float(_police["z"])), "y": float(_police["y"]), "heading": float(_police["heading"]), "variant": VehicleCatalog.variant(&"police"), "body_health": VehicleHealth.MAX, "had_crew": true}
	_police = {}
	return out


## The driver being pulled out (in the vehicle's frame the one seated, later the one on the road).
func driver() -> PersonView:
	return jack._driver


## Clears the last theft: the vehicle (already left by the player) and the traffic view.
func clear() -> void:
	for v in life.views:
		v.set_shown(false)
	for a in life.population.traffic.agents:
		a.active = false
	jack.stolen.clear()
	jack.vehicle = null
	for c in life.world.get_children():
		if c is Vehicle:
			c.queue_free()
	_police = {}
