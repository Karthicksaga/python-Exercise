class_name CheatEffects
extends RefCounted
## What each cheat does to the game's real systems, through their public API only. Static
## functions on the systems handed in (the module makes no nodes); `CheatsWiring` calls them with
## the live systems and the scene tests call them with real ones. Nothing here touches a person
## who is not the player, and no cheat adds children to the street.

## Pistol rounds, bat and all guns (`Arsenal`, `Weapons`).
## What the weapons cheat gives: the bat and every gun of the catalog (13 Dec 2026: guns are data).
static var ALL_WEAPONS: Array[String] = _all_weapons()


static func _all_weapons() -> Array[String]:
	var out: Array[String] = ["bat"]
	out.append_array(Weapons.guns())
	return out
## How much stronger FASTCAR and NITRO make the engine and the top speed.
const FAST_FORCE := 2.5
const FAST_SPEED := 1.6
const NITRO_FORCE := 4.0
const NITRO_SPEED := 1.9
const NITRO_SECONDS := 6.0
const BASE_SPEC := &"cheat_base_spec"


# --- The player --------------------------------------------------------------------------------

static func heal(combat: Combat) -> void:
	combat.revive()


static func set_godmode(combat: Combat, on: bool) -> void:
	combat.invulnerable = on
	if on:
		combat.health = Combat.PLAYER_MAX_HEALTH


## Takes all the health: the knock-out path.
static func knock_out(combat: Combat) -> void:
	combat.hurt(Combat.PLAYER_MAX_HEALTH * 2.0)


static func add_money(runner: MissionRunner, amount: float) -> void:
	runner.earn(amount)


# --- Weapons -----------------------------------------------------------------------------------

## Every weapon and full ammo for each gun.
static func give_all_weapons(arsenal: Arsenal) -> void:
	for id in ALL_WEAPONS:
		arsenal.give(id)
	refill_ammo(arsenal)


## Full rounds for every gun owned.
static func refill_ammo(arsenal: Arsenal) -> void:
	for id in Weapons.guns():
		if arsenal.has(id):
			arsenal.set_ammo(id, float(Weapons.spec(id)["max_ammo"]))


## Every district the map knows marked as visited.
static func visit_all(visited: VisitedDistricts, names: Array[String]) -> void:
	for n in names:
		visited.visit(n)


# --- The police --------------------------------------------------------------------------------

static func set_wanted(police: PoliceWiring, stars: int) -> void:
	if stars <= 0:
		police.clear()
	else:
		police.set_stars(clampi(stars, 1, Wanted.MAX_STARS))


# --- Time and weather --------------------------------------------------------------------------

static func set_hour(clock: GameClock, hour: float) -> void:
	clock.hour = hour


## `rate` times the normal pace (0 stops the clock).
static func set_clock_rate(clock: GameClock, rate: float) -> void:
	clock.hours_per_second = GameClock.DEFAULT_RATE * maxf(0.0, rate)


# --- Vehicles ----------------------------------------------------------------------------------

## A copy of a vehicle's spec with a stronger engine and a higher top speed (the wheels and the
## chassis are shared; the spec of the kind itself is never changed).
static func scaled_spec(s: VehicleSpec, force: float, top_speed: float) -> VehicleSpec:
	var c := VehicleSpec.new()
	c.half_extents = s.half_extents
	c.boxes = s.boxes
	c.mass = s.mass
	c.wheels = s.wheels
	c.engine_force = s.engine_force * force
	c.max_speed = s.max_speed * top_speed
	c.max_steer = s.max_steer
	c.brake_force = s.brake_force
	c.drift = s.drift
	c.grip = s.grip
	return c


## The vehicle's own spec stronger by the factors (always from the kind's original, so asking
## twice does not stack). `restore_spec` puts the original back.
static func boost(v: Vehicle, force: float, top_speed: float) -> void:
	var base := base_spec(v)
	v.spec = scaled_spec(base, force, top_speed)


static func base_spec(v: Vehicle) -> VehicleSpec:
	if v.has_meta(BASE_SPEC):
		return v.get_meta(BASE_SPEC) as VehicleSpec
	v.set_meta(BASE_SPEC, v.spec)
	return v.spec


static func restore_spec(v: Vehicle) -> void:
	if v.has_meta(BASE_SPEC):
		v.spec = v.get_meta(BASE_SPEC) as VehicleSpec


static func is_boosted(v: Vehicle) -> bool:
	return v.has_meta(BASE_SPEC) and v.spec != v.get_meta(BASE_SPEC)


## Repaired to new: no dents, smoke or fire (the vehicle's own `repair`).
static func repair(v: Vehicle) -> void:
	v.repair()


## Destroyed at once: the body health goes to zero, so the vehicle's own fire and explosion
## play (`DrivingWiring` reacts to the body's events, the blast included).
static func wreck(v: Vehicle) -> void:
	# One hit takes the body to the flames at most; the next takes the rest.
	for i in 3:
		if v.wrecked():
			return
		v.add_damage(100000.0)


## Destroys every vehicle of `vehicles` (nodes) within `reach` metres of `at`, except `spare`
## (the one the player drives). Walkers and traffic views are not touched.
static func explode_near(vehicles: Array[Node], at: Vector3, reach: float, spare: Vehicle) -> int:
	var n := 0
	for node in vehicles:
		var v := node as Vehicle
		if v == null or v == spare or v.global_position.distance_to(at) > reach or v.wrecked():
			continue
		wreck(v)
		n += 1
	return n


## On its wheels again, a metre up, facing the way it faced, and still.
static func flip_upright(v: Vehicle) -> void:
	v.upright()
	v.teleport(v.global_position + Vector3.UP, v.yaw())


# --- The streets -------------------------------------------------------------------------------

## `cap` -1 as many as the streets allow, 0 none. TRAFFICHIGH (-1) also puts the evening peak's
## volume on the streets at any hour (G-1060, `AiPopulation.traffic_rush`); LOW and NONE end it.
static func set_traffic(life: CityLife, cap: int) -> void:
	life.traffic_cap = cap
	life.traffic_rush = cap < 0


## `walkers` -1 as usual, 0 none (walkers and crowds).
static func set_walkers(life: CityLife, walkers: int) -> void:
	life.walker_cap = walkers
	life.crowds_on = walkers != 0
