class_name PoliceExtras
extends Node
## The police units beyond the cars and officers (decisions G-1500, G-1501): the helicopter at five
## stars (`PoliceAirWiring`) and the motorbikes from three (`PoliceBikesWiring`), wired to the
## combat wiring with as few lines as possible there (it is shared with other work): it made them,
## `prepare` hooks them to the world and the police, `step` runs them after the police each fixed
## step. Both see for the police (`PoliceWiring.extra_sight`) and both go when the police stand down
## (`PoliceWiring.stood_down`: title, pause to the title, knock-out, arrest, NEW GAME).

var air: PoliceAirWiring
var bikes: PoliceBikesWiring
var police: PoliceWiring
## (damage: float) -> void: a helicopter round hit the player (the combat wiring's hurt).
var hurt_player: Callable = Callable()
## (title: String, detail: String, seconds: float) -> void: the HUD's toast.
var toast: Callable = Callable()
var _space: PhysicsDirectSpaceState3D = null
var _world: CityWorld = null
## Main-thread cost of `step`, µs (the last and the most).
var usec := 0
var usec_max := 0
## The most each part took in one step, µs.
var usec_bikes_max := 0
var usec_air_max := 0


static func make(rules: Combat, p: PoliceWiring) -> PoliceExtras:
	var x := PoliceExtras.new()
	x.name = "PoliceExtras"
	x.police = p
	x.air = PoliceAirWiring.make()
	x.bikes = PoliceBikesWiring.make(rules, p)
	return x


## Loading work. `holder`: where the world nodes go; `fx`, `puffs`: the shots' effects; `pool`: the
## people (the bike riders). "" or the error.
func prepare(holder: Node, world: CityWorld, load_models: bool, fx: GunFx, puffs: HitPuffs, pool: PeoplePool) -> String:
	_world = world
	air.load_models = load_models
	bikes.load_models = load_models
	holder.add_child(air)
	holder.add_child(bikes)
	air.fx = fx
	air.puffs = puffs
	air.sight = _sight
	air.impact = _impact
	air.hurt_player = func(d: float) -> void:
		if hurt_player.is_valid():
			hurt_player.call(d)
	air.warned.connect(func() -> void:
		if toast.is_valid():
			toast.call(Tr.t("police_heli.warn_title"), Tr.t("police_heli.warn_detail"), 2.5))
	air.arrived.connect(func() -> void:
		if toast.is_valid():
			toast.call(Tr.t("police_heli.arrived_title"), Tr.t("police_heli.arrived_detail"), 3.0))
	air.crashed.connect(func(_at: Vector3) -> void:
		if toast.is_valid():
			toast.call(Tr.t("police_heli.down_title"), Tr.t("police_heli.down_detail"), 3.5))
	if world != null:
		air.ground_y = func(x: float, z: float) -> float: return world.drawn_ground_y(WorldOrigin.to_scene_xz(x, z, 0.0))
		bikes.ground_y = air.ground_y
	bikes.pool = pool
	bikes.preset = QualitySettings.shared().preset
	bikes.graph_source = police.graph_source
	bikes.line_clear = police.line_clear
	bikes.prepare()
	var err := await air.prepare()
	police.extra_sight = func(at: Vector2) -> bool: return air.sees_player() or bikes.sees(at)
	police.stood_down.connect(clear)
	return err


func clear() -> void:
	air.clear()
	bikes.clear()


## After the police's step: `p` the player as the police saw them, `feet` the player's feet (scene).
func step(dt: float, p: Dictionary, feet: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var t0 := Time.get_ticks_usec()
	_space = space
	var stars := police.wanted.stars
	bikes.preset = QualitySettings.shared().preset
	if not bikes.graph_source.is_valid():
		bikes.graph_source = police.graph_source
	bikes.step(dt, stars, p, police.foot_cap)
	var t1 := Time.get_ticks_usec()
	usec_bikes_max = maxi(usec_bikes_max, t1 - t0)
	var at := Vector2(float(p["x"]), float(p["z"]))
	air.step(dt, stars, Vector3(at.x, feet.y, at.y), float(p["speed"]), not bool(p["on_foot"]), police.last_seen)
	usec = Time.get_ticks_usec() - t0
	usec_air_max = maxi(usec_air_max, Time.get_ticks_usec() - t1)
	usec_max = maxi(usec_max, usec)


## Nothing solid (buildings, ground, trees, decks: the world layer) between two world points.
func _sight(a: Vector3, b: Vector3) -> bool:
	if _space == null:
		return true
	# One query reused (the helicopter asks every step, its look-ahead and its crash check too).
	if _sight_q == null:
		_sight_q = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.UP, PhysicsLayers.WORLD)
	_sight_q.from = WorldOrigin.to_scene(Vector2(a.x, a.z), a.y)
	_sight_q.to = WorldOrigin.to_scene(Vector2(b.x, b.z), b.y)
	return _space.intersect_ray(_sight_q).is_empty()


var _sight_q: PhysicsRayQueryParameters3D = null


## Where a round from `a` towards `b` (scene points) stops: the first thing it meets, or `b`.
func _impact(a: Vector3, b: Vector3) -> Vector3:
	if _space == null:
		return b
	var q := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	var hit := _space.intersect_ray(q)
	return b if hit.is_empty() else hit["position"] as Vector3
