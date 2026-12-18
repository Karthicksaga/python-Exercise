class_name PoliceWiring
extends Node3D
## The police in play (port of `apps/game/src/Police.ts` with the TD-28 crew rules of
## `PoliceFleet`, G-419): cars sent from out of sight that drive after the player along the road
## graph (`Pursuer`), search round where the player was last seen, pull up and let officers out
## (ordinary `Combat` enemies in "police:" groups: they walk up to arrest below three stars and
## fight from three), a roadblock across the road ahead from four stars, the bust when the player
## keeps still beside an officer, the siren and the flashing light bars. The wanted level is one
## `Wanted`; it fades only after the first car has reached the reported spot (`responding`).
##
## Cars are `TrafficVehicleView`s of the police variant (their box is on the vehicles layer, so
## the player's vehicle hits them; jumps are made with the box off, G-360). They are made during
## loading (`prepare`) and reused. `car_cap` (quality presets: Low 2) caps the cars on the street.
##
## **Reinforcements (G-1012, the owner's playtest of 4 Dec 2026).** Dead officers stay dead (TD-28,
## `PoliceFleet`); the level's count of officers on foot (`PoliceResponse.OFFICERS`, capped by the
## preset's `foot_cap`) is kept up by new cars and, from three stars, by waves on foot from out of
## sight (`PoliceResponse.WAVE_EVERY`). From three stars every officer has a gun (pistols, a shotgun
## at four, carbines at five: `PoliceResponse.weapon_for`), officers already out draw theirs, only
## `PoliceResponse.SHOOTERS` fire at once and the rest flank or take cover (`PoliceTactics`). A
## roadblock car's crew gets out and holds the road. Officers left far behind are recalled.
##
## **The crew inside a car (G-1161, the owner's play test of 6 Dec 2026: "when I hit a police van
## with punches or bullets, the police inside are not injured at all").** A round that hits a car
## (`shoot_car`, from `GunPlay`'s shot ray) wears its body down (`VehicleHealth.shot`: smoke, then
## fire) and may hit an officer inside (`PoliceFleet.shoot_cabin`); a crash that dents it hurts
## everyone inside (`PoliceFleet.hurt_cabin`). After a few rounds, a hard crash, a blow on the car
## (`strike_car`) or when it catches fire, everyone inside gets out at once with the health they
## have left (`PoliceFleet.bail`): to arrest below three stars, guns out from three. An officer
## killed in the seat is struck off the crew (counted as an officer down); an empty car is
## abandoned. A wreck that has faded leaves its officers on foot; it never drives on unseen.

signal busted(fine: int, stars: int, at: Vector2, yaw: float)

## Tuning (the Three.js game's estimates).
const ARRIVED_WITHIN := 30.0
const RESPONSE_MAX := 45.0
const TOP_SPEED: Array[float] = [0.0, 13.0, 15.0, 17.0, 19.0, 20.0]
const SPAWN_NEAR := 80.0
const SPAWN_FAR := 140.0
const SPAWN_CLEAR := 70.0
const SPAWN_EVERY := 5.0
const STOP_SHORT := 9.0
const SEARCH_AFTER := 3.0
const SEARCH_RADIUS := 120.0
const SIREN_HEARD := 250.0
const LOOK_EVERY := 0.2
const SHOT_SLACK := 0.4
const STORY_FIGHT := 60.0
const CHEST := 1.3
## A police car's crash is the player's doing within this far of the player's vehicle, metres.
const CRASH_BLAME := 3.5
## From this many stars a car parks across the road ahead of a driving player (a roadblock).
const ROADBLOCK_FROM := 4
const ROADBLOCK_AHEAD := 70.0
## A roadblock's crew gets out when the player is this near (metres, G-1012).
const ROADBLOCK_CREW_OUT := 45.0
## Officers on foot this far from the player and out of sight are taken away (they could never
## catch a driver; their rules step costs every frame), metres.
const FOOT_RECALL := 140.0
## Drawn ground at least this high (scene metres) is a deck (a bridge, a flyover), never the water
## under it.
const DECK_ABOVE := 0.5
## Waves on foot are Combat groups named this way (still "police:" groups).
const WAVE_GROUP := "police:w"
## Synthetic id base for street police cars offered to Carjacking (<= POLICE_ID_BASE).
const POLICE_ID_BASE := -1000000
## The player's own vehicles: taking these is never theft (content ids).
const OWN_VEHICLES: Array[String] = ["car-start", "bike-start", "auto-park"]

var combat: Combat
var wanted := Wanted.new()
var fleet := PoliceFleet.new()
## The drive graph round the player (read-only; may be null: cars drive straight).
var graph_source: Callable = Callable()
## line_clear(from: Vector2, to: Vector2) -> bool: nothing solid at chest height between.
var line_clear: Callable = Callable()
## ground_y(at: Vector2, near_y: float) -> float: the drawn ground's height under `at` for a car at
## `near_y` (a bridge deck, or the street under it). Invalid: every car is drawn at 0.
var ground_y: Callable = Callable()
## in_water(at: Vector2) -> bool: the sea, a tank or a river at ground level (owner's bug list,
## 18 Dec 2026: "cars drive on it"). A car cutting straight at the player stops at the water's edge,
## and no car is sent from a spot in water. Invalid: no water.
var in_water: Callable = Callable()
## traffic_ahead(pos: Vector2, heading: float, half: Vector2, reach: float) -> float: room to the AI
## traffic in a car's path (`CityLife.traffic_clear_ahead`, G-992); invalid: cars drive through it.
var traffic_ahead: Callable = Callable()
## (at: Vector2) -> bool: a bystander close enough to see a theft at `at` (set by `CombatWiring`).
var bystanders_see: Callable = Callable()
## Police stations (world metres): busted players are let go outside the nearest.
var stations := PackedVector2Array()
## Optional (poi: Vector2) -> {at: Vector2, yaw: float} resolver for a built station gate.
var station_spot: Callable = Callable()
var car_cap: int = Wanted.CARS[Wanted.MAX_STARS]
## Officers on foot at most (quality presets: `police_foot`, Low 6), G-1012.
var foot_cap: int = Wanted.OFFICERS[Wanted.MAX_STARS]
## Waves on foot sent so far (tests) and the seconds to the next one.
var waves_sent := 0
var _wave_in := 0.0
## Make no car views (headless rules tests).
var load_models := true
var last_seen := Vector2.INF
var since_seen := 99.0
var seen_now := false
var last_crime := ""
var last_bust: Dictionary = {}
var _responding := -1.0
var _since_look := 99.0
var _spawn_in := 0.0
var _flash := 0.0
var _flash_on := false
var _officer_health: Dictionary[int, float] = {}
var _taken: Dictionary = {}
var _last_vehicle := ""
var _runs: Dictionary[int, Run] = {}
var _spare: Array[TrafficVehicleView] = []
var _player := {}
var _rng := RandomNumberGenerator.new()
## Witness reports on their way (G-720): [{crime, at: Vector2, left: float}].
var witness_reports: Array[Dictionary] = []
## (at: Vector2) -> bool: police units drawn elsewhere see the player (the helicopter's searchlight,
## the bikes: G-1500, G-1501); invalid: none.
var extra_sight: Callable = Callable()

## Everything stood down (`clear`): the helicopter and the bikes go with the cars (G-1500).
signal stood_down

## A bystander saw a theft and shouts (G-720): the star follows after `seconds` unless the player
## gets away. `CombatWiring` shows it.
signal witness_shouted(crime: String, at: Vector2, seconds: float)


## A car's moving parts (the fleet's `Unit` keeps its crew).
class Run:
	extends RefCounted
	var unit: PoliceFleet.Unit
	var pursuer := Pursuer.new()
	var view: TrafficVehicleView = null
	var search_goal := Vector2.INF
	var search_for := 0.0
	var standing_down := 0.0
	var roadblock := false
	## The body health seen at the last step (G-1161: a drop that rounds did not cause was a crash).
	var body_seen := VehicleHealth.MAX
	## The wreck faded with officers still out: nothing left to drive.
	var wrecked := false
	## The drawn ground's height under the car (a bridge deck, or the street under it), scene metres.
	var y := 0.0


static func make(rules: Combat) -> PoliceWiring:
	var p := PoliceWiring.new()
	p.name = "Police"
	p.combat = rules
	p._rng.seed = 2811
	return p


## Loading work: the car views, made once (no models built mid-chase).
func prepare() -> void:
	if not load_models:
		return
	for i in Wanted.CARS[Wanted.MAX_STARS]:
		_spare.append(_new_view())


func _new_view() -> TrafficVehicleView:
	var v := TrafficVehicleView.make(&"police", 0.0, false, true)
	# This fleet drives its own light bars frame by frame below (chase, parked, and off once a
	# car is abandoned): the view must not also flash on its own (`auto_flash_beacons`, item 4).
	v.auto_flash_beacons = false
	v.set_shown(false)
	add_child(v)
	return v


## No new jobs at two stars and more: the refusal's text, or "".
func job_refusal(on_a_job: bool) -> String:
	if on_a_job or Wanted.jobs_allowed(wanted.stars):
		return ""
	return "No new jobs while the police are after you. Lose them first."


## Count a crime; the police know where it happened. `seen`: someone saw this one (police in sight
## or a bystander), besides the police already watching a wanted player.
func report(crime: String, seen: bool = false) -> Dictionary:
	last_crime = crime
	var ev := wanted.report(crime, Wanted.witnessed(crime, seen_now or seen))
	if not ev.is_empty() and fleet.counted() == 0:
		_spawn_in = 0.0
	if not _player.is_empty() and wanted.stars > 0:
		last_seen = Vector2(float(_player["x"]), float(_player["z"]))
		since_seen = 0.0
		_responding = 0.0
	return ev


## A vehicle taken from its driver at `at` (G-720, `Wanted.THEFT`): counted at once when a police
## unit sees it (or the player is already wanted), reported by a witness later, or not at all.
## `passengers`: how many ran from a bus. Returns the outcome.
func report_theft(crime: String, at: Vector2, passengers: int = 0) -> StringName:
	var police_sees := _look(at)
	var bystanders := bystanders_see.is_valid() and bool(bystanders_see.call(at))
	var outcome := Wanted.theft_outcome(crime, wanted.stars, police_sees, bystanders, passengers)
	if outcome == &"now":
		report(crime, police_sees)
	elif outcome == &"later":
		witness_reports.append({"crime": crime, "at": at, "left": Wanted.WITNESS_REPORT_AFTER})
		witness_shouted.emit(crime, at, Wanted.WITNESS_REPORT_AFTER)
	return outcome


## Witness reports count down; the player far enough from the scene by then is not reported.
func _witness_step(dt: float, player: Vector2) -> void:
	for i in range(witness_reports.size() - 1, -1, -1):
		var w := witness_reports[i]
		w["left"] = float(w["left"]) - dt
		if float(w["left"]) > 0.0:
			continue
		witness_reports.remove_at(i)
		if player.distance_to(w["at"] as Vector2) <= Wanted.WITNESS_ESCAPE:
			report(str(w["crime"]), true)


## A shot from `from` ending at `to`. Shots in a story fight (its enemies close by) are part of
## that fight: the police don't come for them.
func gunfire(from: Vector2, to: Vector2) -> void:
	for id: int in _runs:
		var r := _runs[id]
		if not r.unit.active:
			continue
		var h := r.pursuer.heading
		var d := to - r.pursuer.position()
		var along := d.x * -sin(h) + d.y * -cos(h)
		var side := d.x * cos(h) - d.y * sin(h)
		if absf(along) < 2.1 + SHOT_SLACK and absf(side) < 0.9 + SHOT_SLACK:
			report("policeCarShot")
	for e in combat.enemies:
		if not Wanted.is_police_group(e.group) and e.health > 0.0 and Vector2(e.x, e.z).distance_to(from) < STORY_FIGHT:
			return
	report("gunfire")


## The officers' groups now (the combat step keeps them).
func groups() -> Array[String]:
	var out: Array[String] = []
	for e in combat.enemies:
		if Wanted.is_police_group(e.group) and not out.has(e.group):
			out.append(e.group)
	return out


## Everything stands down: not wanted, no cars, no officers (arrest, knock-out, new game).
func clear() -> void:
	wanted.clear()
	for id: int in _runs:
		_put_away(_runs[id])
	_remove_police()
	_officer_health.clear()
	witness_reports.clear()
	last_seen = Vector2.INF
	since_seen = 99.0
	seen_now = false
	_responding = -1.0
	stood_down.emit()


func set_stars(stars: int) -> void:
	wanted.set_level(stars)
	if not _player.is_empty():
		last_seen = Vector2(float(_player["x"]), float(_player["z"]))
	since_seen = 0.0
	_spawn_in = 0.0
	if stars > 0:
		_responding = 0.0


func _remove_police() -> void:
	for i in range(combat.enemies.size() - 1, -1, -1):
		if Wanted.is_police_group(combat.enemies[i].group):
			combat.enemies.remove_at(i)


func _put_away(r: Run) -> void:
	if r.unit.group != "":
		PoliceFleet.remove_living(combat, r.unit.group)
	fleet.put_away(r.unit)
	r.roadblock = false
	if r.view != null:
		r.view.set_shown(false)
		r.view.repair()
		_spare.append(r.view)
		r.view = null


func _officers() -> Array[Combat.Enemy]:
	var out: Array[Combat.Enemy] = []
	for e in combat.enemies:
		if Wanted.is_police_group(e.group):
			out.append(e)
	return out


func _clear(a: Vector2, b: Vector2) -> bool:
	return not line_clear.is_valid() or bool(line_clear.call(a, b))


## Whether any unit sees the player now.
func _look(at: Vector2) -> bool:
	for id: int in _runs:
		var r := _runs[id]
		if not PoliceFleet.can_look(r.unit):
			continue
		if r.pursuer.position().distance_to(at) < Wanted.SIGHT_CAR and _clear(r.pursuer.position(), at):
			return true
	for o in _officers():
		if o.health > 0.0 and Vector2(o.x, o.z).distance_to(at) < Wanted.SIGHT_OFFICER and _clear(Vector2(o.x, o.z), at):
			return true
	return extra_sight.is_valid() and bool(extra_sight.call(at))


## The player as the police see them this step: {x, z, speed, vx, vz, vehicle_id, vehicle_kind,
## half_length, impact, allowed_kinds: Array, on_foot}.
func step(dt: float, p: Dictionary) -> void:
	_player = p
	var at := Vector2(float(p["x"]), float(p["z"]))
	var speed := float(p["speed"])
	var on_foot := bool(p["on_foot"])
	_witness_step(dt, at)
	var vehicle := str(p.get("vehicle_id", ""))
	# Getting into someone else's vehicle (traffic taken over is the carjacking's own crime).
	if vehicle != "" and vehicle != _last_vehicle:
		if Wanted.is_vehicle_theft({"id": vehicle, "kind": str(p.get("vehicle_kind", ""))}, OWN_VEHICLES, p.get("allowed_kinds", []), _taken):
			var saw := _look(at) or (bystanders_see.is_valid() and bool(bystanders_see.call(at)))
			report("vehicleTheft", saw)
		_taken[vehicle] = true
	_last_vehicle = vehicle
	# Officers the player hurt since the last step.
	for o in _officers():
		var before: float = _officer_health.get(o.id, o.health)
		if o.health < before:
			report("officerDown" if o.health <= 0.0 else "officerAssaulted")
		_officer_health[o.id] = o.health
	if float(p.get("impact", 0.0)) > 0.0 and not on_foot:
		for id: int in _runs:
			var r := _runs[id]
			if r.unit.active and r.pursuer.position().distance_to(at) < float(p.get("half_length", 2.0)) + 2.9 and speed > r.pursuer.speed + 1.5:
				report("policeCarRammed")
	_since_look += dt
	if _since_look >= LOOK_EVERY:
		_since_look = 0.0
		seen_now = wanted.stars > 0 and _look(at)
	since_seen += dt
	if seen_now:
		last_seen = at
		since_seen = 0.0
	var fighting := bool(p.get("fighting", false))
	var held := false
	if on_foot and not fighting and speed < Wanted.STILL_BELOW:
		for o in _officers():
			if o.health > 0.0 and Vector2(o.x, o.z).distance_to(at) < Wanted.BUST_RANGE:
				held = true
	var ev := wanted.update(dt, seen_now, held, _still_responding(dt))
	if str(ev.get("type", "")) == "busted":
		_arrest(int(ev["fine"]), int(ev["stars"]), at)
		return
	var stars := wanted.stars
	var units := Wanted.police_units(stars)
	combat.police_shooters = PoliceResponse.shooters(stars)
	# Every officer fights like a real combatant (jabs, kicks, blocks, flanks); from three stars they draw guns.
	for o in _officers():
		if o.style == "" or o.style == "brawler":
			o.style = Melee.style_of(o.id)
		o.guard = maxf(o.guard, 0.18)
		o.surround = true
	if bool(units["armed"]):
		# From three stars every officer out draws a gun (G-1012).
		for o in _officers():
			if o.health > 0.0 and not o.armed:
				o.armed = true
				o.weapon = PoliceResponse.weapon_for(stars, o.id)
				o.alerted = true
				o.windup = -1.0
	fleet.tick(dt)
	_spawn_in -= dt
	var graph: RoadGraph = graph_source.call() if graph_source.is_valid() else null
	if stars > 0:
		_dispatch(graph, at)
		_roadblock(graph, at, speed, on_foot, p)
	_waves(dt, graph, at, stars)
	for id: int in _runs.keys():
		var r := _runs[id]
		if r.unit.active:
			_drive(r, dt, graph, at, speed, on_foot, p)


func _still_responding(dt: float) -> bool:
	if _responding < 0.0:
		return false
	_responding += dt
	var arrived := false
	if last_seen != Vector2.INF:
		for id: int in _runs:
			var r := _runs[id]
			if r.unit.active and r.pursuer.position().distance_to(last_seen) < ARRIVED_WITHIN:
				arrived = true
	if arrived or seen_now or wanted.stars == 0 or _responding > RESPONSE_MAX:
		_responding = -1.0
	return _responding >= 0.0


## A spawn point out of the player's sight near where the police look: {at, heading} or {}.
func _spawn_point(graph: RoadGraph, player: Vector2, centre: Vector2) -> Dictionary:
	var candidates: Array[Vector2] = []
	var headings: Array[float] = []
	if graph != null and graph.node_count() > 1:
		for i in graph.node_count():
			if graph.node_out[i].is_empty():
				continue
			var n := graph.node_pos[i]
			var from_centre := n.distance_to(centre)
			if from_centre < SPAWN_NEAR or from_centre > SPAWN_FAR or n.distance_to(player) < SPAWN_CLEAR:
				continue
			if _wet(n, graph.node_y[i] if i < graph.node_y.size() else 0.0):
				continue
			candidates.append(n)
			var e := graph.node_out[i][0]
			headings.append(graph.heading(e))
	else:
		for k in 16:
			var a := TAU * k / 16.0
			var n := centre + Vector2(cos(a), sin(a)) * (SPAWN_NEAR + SPAWN_FAR) * 0.5
			if n.distance_to(player) >= SPAWN_CLEAR and not _wet(n, 0.0):
				candidates.append(n)
				headings.append(atan2(-(centre.x - n.x), -(centre.y - n.y)))
	if candidates.is_empty():
		return {}
	var fallback := -1
	for attempt in mini(12, candidates.size()):
		var pick := _rng.randi_range(0, candidates.size() - 1)
		if not _clear_of_police(candidates[pick]):
			if fallback < 0:
				fallback = pick
			continue
		if not _clear(player, candidates[pick]):
			return {"at": candidates[pick], "heading": headings[pick]}
		fallback = pick
	# Nothing hides any of them (open ground): the farthest tried, still beyond SPAWN_CLEAR.
	return {"at": candidates[fallback], "heading": headings[fallback]}


func _dispatch(graph: RoadGraph, at: Vector2) -> void:
	if _spawn_in > 0.0 or fleet.counted() >= mini(car_cap, int(Wanted.police_units(wanted.stars)["cars"])):
		return
	var spot := _spawn_point(graph, at, last_seen if last_seen != Vector2.INF else at)
	if spot.is_empty():
		_spawn_in = 1.0
		return
	var u := fleet.dispatch(wanted.stars, func(_u: PoliceFleet.Unit) -> bool: return false)
	if u == null:
		return
	var r: Run = _runs.get(u.id)
	if r == null:
		r = Run.new()
		r.unit = u
		_runs[u.id] = r
	var p: Vector2 = spot["at"]
	r.pursuer = Pursuer.new(p.x, p.y, float(spot["heading"]))
	r.pursuer.speed = 8.0
	r.search_goal = Vector2.INF
	r.standing_down = 0.0
	r.roadblock = false
	r.body_seen = VehicleHealth.MAX
	r.wrecked = false
	r.y = _ground(p, _node_height(graph, p))
	if load_models:
		r.view = _spare.pop_back() if not _spare.is_empty() else _new_view()
		r.view.set_shown(true)
		r.view.set_pose(WorldOrigin.to_scene_xz(p.x, p.y, r.y), r.pursuer.heading, 0.0, 0.0, 999.0)
	_spawn_in = SPAWN_EVERY


## From four stars, while the player drives fast and is seen: a car is put across the road
## `ROADBLOCK_AHEAD` m ahead of them (on the nearest road node there), standing, until the player is
## past and away or lost. One at a time; it counts as one of the level's cars.
func _roadblock(graph: RoadGraph, at: Vector2, speed: float, on_foot: bool, p: Dictionary) -> void:
	if wanted.stars < ROADBLOCK_FROM or on_foot or speed < 6.0 or not seen_now:
		return
	for id: int in _runs:
		if _runs[id].unit.active and _runs[id].roadblock:
			return
	if fleet.counted() >= mini(car_cap, int(Wanted.police_units(wanted.stars)["cars"])):
		return
	var dir := Vector2(float(p.get("vx", 0.0)), float(p.get("vz", 0.0))).normalized()
	var spot := at + dir * ROADBLOCK_AHEAD
	var road_dir := dir
	if graph != null and graph.node_count() > 1:
		var n := Pursuer.nearest_node(graph, spot)
		if n >= 0 and graph.node_pos[n].distance_to(spot) < 40.0:
			spot = graph.node_pos[n]
			if not graph.node_out[n].is_empty():
				road_dir = graph.edge_dir[graph.node_out[n][0]]
	if (spot - at).dot(dir) < 30.0 or not _clear_of_police(spot):
		return
	var spot_y := _ground(spot, _node_height(graph, spot))
	if _wet(spot, spot_y):
		return
	var u := fleet.dispatch(wanted.stars, func(_u: PoliceFleet.Unit) -> bool: return false)
	if u == null:
		return
	var r: Run = _runs.get(u.id)
	if r == null:
		r = Run.new()
		r.unit = u
		_runs[u.id] = r
	# Across the road: turned a quarter from the way the road runs.
	r.pursuer = Pursuer.new(spot.x, spot.y, atan2(-road_dir.x, -road_dir.y) + PI / 2.0)
	r.roadblock = true
	r.standing_down = 0.0
	r.body_seen = VehicleHealth.MAX
	r.wrecked = false
	r.y = spot_y
	if load_models:
		r.view = _spare.pop_back() if not _spare.is_empty() else _new_view()
		r.view.set_shown(true)
		r.view.set_pose(WorldOrigin.to_scene_xz(spot.x, spot.y, r.y), r.pursuer.heading, 0.0, 0.0, 999.0)


func _drive(r: Run, dt: float, graph: RoadGraph, at: Vector2, speed: float, on_foot: bool, p: Dictionary) -> void:
	var stars := wanted.stars
	var car := r.pursuer
	var to_player := car.position().distance_to(at)
	if r.wrecked:
		# Its wreck has faded with officers still out (G-1161): they fight on foot; the car is gone
		# and never drives on unseen. The run goes once they are down or the level has dropped.
		if r.unit.group == "" or PoliceFleet.living(combat, r.unit.group) == 0 or stars == 0:
			r.unit.group = ""
			_put_away(r)
		return
	_cabin_from_crash(r)
	if r.view != null and r.view.disabled():
		# Set on fire by the player (G-990): it stops where it is and everyone inside gets out
		# (G-1161); once the wreck has faded it is put away (its crew, if any are out, stay on foot).
		car.speed = 0.0
		_bail(r)
		if r.view.body.fade() >= 1.0:
			if r.unit.group == "" or PoliceFleet.living(combat, r.unit.group) == 0:
				_put_away(r)
			else:
				r.view.set_shown(false)
				r.view.repair()
				_spare.append(r.view)
				r.view = null
				r.wrecked = true
		return
	if stars == 0:
		if r.unit.group != "":
			PoliceFleet.remove_living(combat, r.unit.group)
			fleet.recall(r.unit)
		r.standing_down += dt
		var seen := to_player < PoliceFleet.LEAVE_BEYOND and _clear(at, car.position())
		if not seen or r.standing_down > 8.0:
			_put_away(r)
			return
	elif to_player > PoliceFleet.RECYCLE_BEYOND and (last_seen == Vector2.INF or car.position().distance_to(last_seen) > PoliceFleet.RECYCLE_BEYOND):
		_put_away(r)
		return
	if r.unit.state == "parked":
		var group := r.unit.group
		var living := PoliceFleet.living(combat, group)
		var result := fleet.step_parked(r.unit, living, PoliceFleet.escaped(to_player, not on_foot, speed), PoliceFleet.living_health(combat, group))
		if result == "recall":
			PoliceFleet.remove_living(combat, group)
		car.speed = 0.0
	elif r.unit.state == "abandoned":
		car.speed = 0.0
		if PoliceFleet.abandoned_should_go(to_player, _clear(at, car.position())):
			_put_away(r)
			return
	elif r.roadblock:
		car.speed = 0.0
		var past := (car.position() - at).dot(Vector2(float(p.get("vx", 0.0)), float(p.get("vz", 0.0)))) < 0.0
		if since_seen > 10.0 or (past and to_player > 120.0):
			r.roadblock = false
		elif r.unit.state == "chase" and seen_now and to_player < ROADBLOCK_CREW_OUT and r.unit.since_recall > PoliceFleet.REDEPLOY_AFTER:
			# The roadblock's crew gets out and holds the road with their guns (G-1012).
			var crew_out := fleet.deploy(r.unit, stars, PoliceFleet.living_on_foot(combat), foot_cap)
			if not crew_out.is_empty():
				_deploy(r, crew_out)
	else:
		var units := Wanted.police_units(stars)
		var ram := bool(units["ram"]) and not on_foot and speed > 3.0 and since_seen < 1.0
		var goal := at
		var stop_short := STOP_SHORT
		if since_seen < SEARCH_AFTER or last_seen == Vector2.INF:
			goal = at if since_seen < 1.0 else (last_seen if last_seen != Vector2.INF else at)
			r.search_goal = Vector2.INF
			if ram:
				stop_short = -1.0
				goal = at + Vector2(float(p.get("vx", 0.0)), float(p.get("vz", 0.0))) * (1.2 if r.unit.id % 2 == 1 else 0.3)
		else:
			r.search_for -= dt
			var there := r.search_goal != Vector2.INF and car.position().distance_to(r.search_goal) < 10.0
			if r.search_goal == Vector2.INF or there or r.search_for <= 0.0:
				var a := _rng.randf() * TAU
				var rad := _rng.randf() * SEARCH_RADIUS
				var aim := last_seen + Vector2(cos(a), sin(a)) * rad
				var n := Pursuer.nearest_node(graph, aim) if graph != null else -1
				r.search_goal = graph.node_pos[n] if n >= 0 else aim
				r.search_for = 20.0
			goal = r.search_goal
			stop_short = 2.0
		# Close to the player and not ramming: pull up short of them whatever the goal was (a search
		# goal near them must not run them over, nor shove the vehicle they sit in).
		if not ram and to_player < 25.0:
			goal = at
			stop_short = STOP_SHORT
		var before := car.position()
		car.update(dt, graph, goal, TOP_SPEED[stars], stop_short, func(a: Vector2, b: Vector2) -> bool: return _clear(a, b))
		_keep_off_traffic(car)
		_keep_off_police(r)
		_keep_out_of_water(r, before)
		var stopped := on_foot or speed < 2.0
		var living_on_foot := PoliceFleet.living_on_foot(combat)
		if PoliceFleet.should_deploy(r.unit, stars, seen_now, ram, stopped, to_player, car.speed):
			var out := fleet.deploy(r.unit, stars, living_on_foot, foot_cap)
			if not out.is_empty():
				_deploy(r, out)
	r.y = _ground(car.position(), r.y)
	if r.view != null:
		r.view.set_pose(WorldOrigin.to_scene_xz(car.x, car.z, r.y), car.heading, car.speed, dt, 50.0)


## A car cutting straight across open ground (`Pursuer` "direct") stops at the water's edge rather
## than driving onto a river, a tank or the sea (owner's bug list, 18 Dec 2026). A car on its road
## route keeps to the road, bridges and causeways included; one already in water is let out.
func _keep_out_of_water(r: Run, before: Vector2) -> void:
	var car := r.pursuer
	if car.mode != &"direct" or not in_water.is_valid():
		return
	var now := car.position()
	if now == before or not _wet(now, _ground(now, r.y)) or _wet(before, r.y):
		return
	car.x = before.x
	car.z = before.y
	car.speed = 0.0


## The drawn ground's height under `at` for a car at `near_y`; 0 without a world.
func _ground(at: Vector2, near_y: float) -> float:
	return float(ground_y.call(at, near_y)) if ground_y.is_valid() else 0.0


## True when `at` is open water and a car there at `y` is not on a deck above it.
func _wet(at: Vector2, y: float) -> bool:
	return y < DECK_ABOVE and in_water.is_valid() and bool(in_water.call(at))


## The road's own height at its node nearest `at` (a raised road's deck), 0 off the graph.
static func _node_height(graph: RoadGraph, at: Vector2) -> float:
	if graph == null or graph.node_count() == 0 or graph.node_y.size() != graph.node_count():
		return 0.0
	var n := Pursuer.nearest_node(graph, at)
	return graph.node_y[n] if n >= 0 and graph.node_pos[n].distance_to(at) < 1.0 else 0.0


## A chasing car brakes for AI traffic in its path and is never left inside a traffic vehicle
## (G-992, the owner's playtest: "the auto crossed inside the police car"): the traffic itself
## stops for and is pushed out of the police car's `obstacles`.
func _keep_off_traffic(car: Pursuer) -> void:
	if not traffic_ahead.is_valid():
		return
	var half := car_half()
	var clear := float(traffic_ahead.call(car.position(), car.heading, half, car.speed * 1.2 + 6.0))
	if clear == INF:
		return
	if clear < 0.0:
		var f := Vector2(-sin(car.heading), -cos(car.heading))
		car.x -= f.x * minf(-clear + 0.1, 0.35)
		car.z -= f.y * minf(-clear + 0.1, 0.35)
		car.speed = 0.0
		return
	car.speed = minf(car.speed, maxf(0.0, (clear - 1.0) * 1.5))


func _clear_of_police(at: Vector2, skip_id: int = -1, min_dist: float = 18.0) -> bool:
	for id: int in _runs:
		if id == skip_id:
			continue
		var other := _runs[id]
		if not other.unit.active or other.wrecked or other.pursuer == null:
			continue
		if other.pursuer.position().distance_to(at) < min_dist:
			return false
	return true


## Pursuing police cars keep headway behind other police cars and separate via 2D SAT so two
## cruisers never drive through or collapse inside one another.
func _keep_off_police(r: Run) -> void:
	var car := r.pursuer
	var half := car_half()
	var f := Vector2(-sin(car.heading), -cos(car.heading))
	var right := Vector2(f.y, -f.x)
	var look := car.speed * 1.15 + 6.5
	for id: int in _runs:
		var other := _runs[id]
		if other == r or not other.unit.active or other.wrecked or other.pursuer == null:
			continue
		var oc := other.pursuer
		var of := Vector2(-sin(oc.heading), -cos(oc.heading))
		var oright := Vector2(of.y, -of.x)
		var rel := oc.position() - car.position()
		var fwd := rel.dot(f)
		var side := absf(rel.dot(right))
		var lane := absf(right.dot(of)) * half.y + absf(right.dot(oright)) * half.x + half.x + 0.35
		if fwd > 0.0 and side < lane:
			var front := absf(f.dot(of)) * half.y + absf(f.dot(oright)) * half.x + half.y
			var clear := fwd - front
			if clear < 0.0:
				car.speed = 0.0
			elif clear < look:
				car.speed = minf(car.speed, maxf(0.0, (clear - 1.2) * 1.6))
		var axes: Array[Vector2] = [f, right, of, oright]
		var min_overlap := INF
		var push_axis := Vector2.ZERO
		var separated := false
		for ax: Vector2 in axes:
			var ext_a := absf(ax.dot(f)) * half.y + absf(ax.dot(right)) * half.x
			var ext_b := absf(ax.dot(of)) * half.y + absf(ax.dot(oright)) * half.x
			var dist := rel.dot(ax)
			var pen := (ext_a + ext_b) - absf(dist)
			if pen <= 0.0:
				separated = true
				break
			if pen < min_overlap:
				min_overlap = pen
				push_axis = -ax if dist >= 0.0 else ax
		if not separated and min_overlap > 0.0:
			if rel.length_squared() < 1e-4 or push_axis == Vector2.ZERO:
				push_axis = Vector2(1.0, 0.0) if r.unit.id < other.unit.id else Vector2(-1.0, 0.0)
			var push := minf(min_overlap * 0.65 + 0.04, 0.45)
			car.x += push_axis.x * push
			car.z += push_axis.y * push
			if f.dot(push_axis) < -0.2:
				car.speed = 0.0


## Half width and half length of the police car (world metres).
static func car_half() -> Vector2:
	var h := VehicleCatalog.variant(&"police").type.spec.half_extents
	return Vector2(h.x, h.z)


## A round of `damage` points hit `node` (G-1161; `GunPlay` reports what its shot ray met): when it
## is one of the police cars, its body takes the round, it may hit an officer inside and after
## `PoliceFleet.BAIL_AFTER_ROUNDS` the crew gets out. `roll` in [0, 1) for the cabin (negative: this
## wiring's own random). True when it was a police car.
func shoot_car(node: Object, damage: float, roll: float = -1.0) -> bool:
	var r := _run_of(node)
	if r == null:
		return false
	if r.view != null and is_instance_valid(r.view):
		r.view.take_shot(damage)
		if r.view.body != null:
			r.body_seen = r.view.body.health
	var hit := fleet.shoot_cabin(r.unit, damage, roll if roll >= 0.0 else _rng.randf())
	if hit == 1:
		cabin_hits += 1
		report("officerAssaulted")
	elif hit == 2:
		cabin_killed += 1
		report("officerDown")
	if r.unit.rounds >= PoliceFleet.BAIL_AFTER_ROUNDS:
		_bail(r)
	return true


## A blow from the player on foot at world point `at`, facing `heading`, reaching `reach` metres
## (G-1161): when a police car's side is within reach in front, the crew inside gets out at once (a
## fist does not hurt anyone inside a car, but nobody sits still for it) and it counts as damage to
## a police car. True when a car was struck.
func strike_car(at: Vector2, heading: float, reach: float) -> bool:
	var f := Vector2(-sin(heading), -cos(heading))
	var half := car_half()
	for id: int in _runs:
		var r := _runs[id]
		if not r.unit.active or r.wrecked:
			continue
		var c := r.pursuer.position()
		var cf := Vector2(-sin(r.pursuer.heading), -cos(r.pursuer.heading))
		var rel := at - c
		var along := clampf(rel.dot(cf), -half.y, half.y)
		var side := Vector2(cf.y, -cf.x)
		var across := clampf(rel.dot(side), -half.x, half.x)
		var nearest := c + cf * along + side * across
		var gap := nearest - at
		if gap.length() > reach or (gap.length() > 0.05 and gap.normalized().dot(f) < 0.3):
			continue
		report("policeCarRammed")
		_bail(r)
		return true
	return false


## Rounds that hit someone inside a car without killing them, and officers killed in their seat (tests).
var cabin_hits := 0
var cabin_killed := 0


## A vehicle's blast at world point `at` (G-1320): everyone still inside a police car within
## `reach` metres is killed in their seat (officers out on foot are `Combat.blast`'s; the car's
## body is the blast's, `DrivingWiring.blast_vehicles`). Returns the officers killed.
func blast(at: Vector2, reach: float) -> int:
	var killed := 0
	for id: int in _runs:
		var r := _runs[id]
		if not r.unit.active or r.wrecked or r.view == null:
			continue
		if r.pursuer.position().distance_to(at) > reach:
			continue
		var k := fleet.hurt_cabin(r.unit, BlastRules.LETHAL)
		killed += k
		cabin_killed += k
	if killed > 0:
		report("officerDown")
	return killed


func _run_of(node: Object) -> Run:
	if node == null:
		return null
	for id: int in _runs:
		var r := _runs[id]
		if r.unit.active and r.view != null and r.view == node:
			return r
	return null


## Everyone still inside gets out now (G-1161), if the level has the police out at all.
func _bail(r: Run) -> void:
	if wanted.stars <= 0 or not r.unit.active:
		return
	var out := fleet.bail(r.unit, wanted.stars)
	if not out.is_empty():
		_deploy(r, out)
		r.roadblock = false


## A crash dented the car (its body lost health no round explains, G-1161): everyone inside is
## hurt a share of it, and a hard one makes them get out.
func _cabin_from_crash(r: Run) -> void:
	if r.view == null or r.view.body == null:
		r.body_seen = VehicleHealth.MAX
		return
	var h := r.view.body.health
	var lost := r.body_seen - h
	r.body_seen = h
	if lost <= 0.0 or r.view.disabled():
		return
	# Their own bad driving is not the player's crime (G-1383: every wall a police car met raised
	# the level): only a death with the player's vehicle right there counts.
	var mine := not _player.is_empty() and not bool(_player.get("on_foot", true)) \
			and r.pursuer.position().distance_to(Vector2(float(_player["x"]), float(_player["z"]))) < float(_player.get("half_length", 2.0)) + CRASH_BLAME
	for i in fleet.hurt_cabin(r.unit, lost * PoliceFleet.CRASH_HURT_SHARE):
		cabin_killed += 1
		if mine:
			report("officerDown")
	if lost >= PoliceFleet.BAIL_CRASH_LOSS:
		_bail(r)


## Officers out beside the car's doors, straight after the player.
func _deploy(r: Run, out: Dictionary) -> void:
	var h := r.pursuer.heading
	var side := 1.6
	var rx := cos(h)
	var rz := -sin(h)
	var spots: Array = []
	var weapons: Array = out.get("weapons", [])
	# The health each has left (G-1161: hurt in the car, they get out hurt).
	var health: Array = out.get("health", [])
	var sides: Array[float] = [1.0, -1.0, 1.0]
	for i in int(out["count"]):
		var s: float = sides[i % sides.size()]
		# A third officer gets out of the back, behind the others.
		var back := 2.2 if i >= 2 else 0.0
		var weapon := str(weapons[i]) if i < weapons.size() else ""
		var armed := bool(out["armed"]) and Weapons.is_gun(weapon)
		var hp := float(health[i]) if i < health.size() else PoliceResponse.OFFICER_HEALTH
		spots.append(EnemySpot.make(r.pursuer.x - rx * side * s + sin(h) * back, r.pursuer.z - rz * side * s + cos(h) * back, armed, hp, weapon if armed else ""))
	var group := str(out["group"])
	combat.spawn_group(group, spots)
	for e in combat.enemies:
		if e.group == group:
			e.alerted = true
			e.heading = h
			e.style = Melee.style_of(e.id)
			e.guard = 0.18
			e.surround = true
			# Hurt officers keep their full health as the most they can have (the spot's health is
			# what they have left).
			e.max_health = PoliceResponse.OFFICER_HEALTH
			_officer_health[e.id] = e.health


## Reinforcements on foot (G-1012): from three stars, while fewer officers stand than the level
## wants (within `foot_cap`), a wave comes every `PoliceResponse.wave_every` s from a spot the
## player cannot see, 32-55 m off; they come running, guns out. Officers far behind are recalled.
func _waves(dt: float, graph: RoadGraph, at: Vector2, stars: int) -> void:
	for o in _officers():
		if o.health > 0.0 and Vector2(o.x, o.z).distance_to(at) > FOOT_RECALL and not _clear(Vector2(o.x, o.z), at):
			combat.enemies.erase(o)
	if stars < Wanted.ARMED_FROM:
		_wave_in = 0.0
		if stars == 0:
			for g in groups():
				if g.begins_with(WAVE_GROUP):
					PoliceFleet.remove_living(combat, g)
		return
	_wave_in -= dt
	if _wave_in > 0.0 or since_seen > 20.0:
		return
	var short := PoliceResponse.foot_target(stars, foot_cap) - PoliceFleet.living_on_foot(combat)
	if short <= 0:
		return
	var count := mini(short, PoliceResponse.wave_size(stars))
	var spot := _wave_spot(graph, at)
	_wave_in = PoliceResponse.wave_every(stars)
	if spot == Vector2.INF:
		return
	waves_sent += 1
	var group := "%s%d" % [WAVE_GROUP, waves_sent]
	var spots: Array = []
	for i in count:
		var weapon := PoliceResponse.weapon_for(stars, waves_sent * 3 + i)
		var off := Vector2(float(i % 2) * 1.4 - 0.7, float(i / 2) * 1.4)
		spots.append(EnemySpot.make(spot.x + off.x, spot.y + off.y, true, PoliceResponse.OFFICER_HEALTH, weapon))
	combat.spawn_group(group, spots)
	for e in combat.enemies:
		if e.group == group:
			e.alerted = true
			e.heading = atan2(-(at.x - e.x), -(at.y - e.z))
			e.style = Melee.style_of(e.id)
			e.guard = 0.18
			e.surround = true
			_officer_health[e.id] = e.health


## Where a wave on foot starts: a road node (or a point on a ring) 32-55 m from the player that the
## player cannot see; the last one tried when every one is in view. INF: none.
func _wave_spot(graph: RoadGraph, at: Vector2) -> Vector2:
	var candidates: Array[Vector2] = []
	if graph != null and graph.node_count() > 1:
		for i in graph.node_count():
			var d := graph.node_pos[i].distance_to(at)
			if d >= PoliceResponse.WAVE_NEAR and d <= PoliceResponse.WAVE_FAR:
				candidates.append(graph.node_pos[i])
	if candidates.is_empty():
		for k in 12:
			var a := TAU * k / 12.0
			candidates.append(at + Vector2(cos(a), sin(a)) * (PoliceResponse.WAVE_NEAR + PoliceResponse.WAVE_FAR) * 0.5)
	var fallback := Vector2.INF
	for attempt in mini(10, candidates.size()):
		var pick := candidates[_rng.randi_range(0, candidates.size() - 1)]
		if not _clear(at, pick):
			return pick
		fallback = pick
	return fallback


func _arrest(fine: int, stars: int, at: Vector2) -> void:
	var station := at
	var best := INF
	for s in stations:
		var d := s.distance_to(at)
		if d < best:
			best = d
			station = s
	clear()
	var out := station + Vector2(0, 6) if station != at else at
	var release_yaw := 0.0
	if station != at and station_spot.is_valid():
		var spot := station_spot.call(station) as Dictionary
		if not spot.is_empty():
			out = spot["at"] as Vector2
			release_yaw = float(spot.get("yaw", 0.0))
	last_bust = {"fine": fine, "stars": stars, "x": out.x, "z": out.y}
	busted.emit(fine, stars, out, release_yaw)


## Each frame: the light bars flash and the siren follows the nearest chasing car. An abandoned
## car's light bar turns off with its siren (item 2): the whole crew is dead, nobody is driving it
## home, and nothing should keep strobing on an empty wreck.
func _process(dt: float) -> void:
	_flash += dt
	var nearest := INF
	if _flash > 0.18:
		_flash = 0.0
		_flash_on = not _flash_on
	for id: int in _runs:
		var r := _runs[id]
		if not r.unit.active:
			continue
		# Without a model (tests) there is no light bar, but the car still sounds its siren.
		if r.view != null:
			if r.unit.state == "abandoned":
				r.view.model.flash_beacons(-1)
			else:
				r.view.model.flash_beacons(0 if _flash_on else 1)
		if r.unit.state == "chase" and wanted.stars > 0 and not _player.is_empty():
			nearest = minf(nearest, r.pursuer.position().distance_to(Vector2(float(_player["x"]), float(_player["z"]))))
	Sound.set_police_siren(maxf(0.15, 1.0 - (nearest - 20.0) / (SIREN_HEARD - 20.0)) if nearest < SIREN_HEARD else 0.0)


## Each active car's light bar now (tests): [{id, colour: int}], `colour` -1 while off (the
## abandoned fix), else 0 (red) or 1 (blue) as it flashes (`VehicleModel.lit_colour`).
func beacon_states() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in _runs:
		var r := _runs[id]
		if r.unit.active and r.view != null:
			out.append({"id": id, "colour": r.view.model.lit_colour()})
	return out


## Cars on the street now: [{x, z, speed, state, mode}] (tests, minimap).
func cars() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in _runs:
		var r := _runs[id]
		if r.unit.active:
			out.append({"x": r.pursuer.x, "z": r.pursuer.z, "y": r.y, "speed": r.pursuer.speed, "state": r.unit.state, "mode": r.pursuer.mode, "roadblock": r.roadblock})
	return out


## Street police cruisers stopped or abandoned within takeable reach of the player (`Carjacking`).
func takeable_cars() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var half := car_half()
	for id: int in _runs:
		var r := _runs[id]
		if not r.unit.active or r.wrecked or r.pursuer == null:
			continue
		var at := WorldOrigin.to_world(r.view.global_position) if r.view != null else r.pursuer.position()
		out.append({
			"id": POLICE_ID_BASE - id,
			"police_id": id,
			"kind": "car",
			"x": at.x,
			"z": at.y,
			"heading": r.pursuer.heading,
			"speed": r.pursuer.speed,
			"half_width": half.x,
			"half_length": half.y,
		})
	return out


## Hands a street police cruiser over to Carjacking as a drivable Vehicle: deploys any extra passenger
## officers onto foot while the driver (if occupied) is pulled out, then retires the Pursuer run.
func take_car(run_id: int) -> Dictionary:
	var r: Run = _runs.get(run_id)
	if r == null or not r.unit.active or r.wrecked or r.pursuer == null:
		return {}
	var had_crew := r.unit.state != "abandoned" and not r.unit.inside.is_empty()
	var at := WorldOrigin.to_world(r.view.global_position) if r.view != null else r.pursuer.position()
	var y := r.view.global_position.y if r.view != null else 0.0
	var variant: VehicleCatalog.VariantInfo = r.view.variant if r.view != null else VehicleCatalog.variant(&"police")
	var body_state: VehicleHealth = r.view.body if r.view != null else null
	var body_health := body_state.health if body_state != null else VehicleHealth.MAX
	if had_crew:
		r.unit.inside.pop_front()
		r.unit.crew = maxi(0, r.unit.crew - 1)
		var out := fleet.bail(r.unit, wanted.stars)
		if not out.is_empty():
			_deploy(r, out)
		r.unit.group = ""
	r.roadblock = false
	fleet.put_away(r.unit)
	if r.view != null:
		r.view.set_shown(false)
		r.view.repair()
		_spare.append(r.view)
		r.view = null
	return {
		"at": at,
		"y": y,
		"heading": r.pursuer.heading,
		"variant": variant,
		"body_health": body_health,
		"had_crew": had_crew,
	}


func officers() -> Array[Combat.Enemy]:
	return _officers()


## The cars as boxes [x, z, heading, half length, half width] per car, world metres (G-1162): walkers
## and the crowd are parted from them after each AI step. A faded wreck has none.
func boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var half := car_half()
	for id: int in _runs:
		var r := _runs[id]
		if r.unit.active and not r.wrecked:
			out.append_array(PackedFloat32Array([r.pursuer.x, r.pursuer.z, r.pursuer.heading, half.y, half.x]))
	return out


## Traffic gives way to police cars: (x, z, radius) per car, world metres.
func obstacles() -> PackedVector3Array:
	var out := PackedVector3Array()
	for id: int in _runs:
		var r := _runs[id]
		if r.unit.active and not r.wrecked:
			# Circles along the whole car (G-992; two 1.1 m circles left its nose and tail out, and
			# traffic drove into them), one per piece of its length as `CityLife` does for vehicles.
			var f := Vector2(-sin(r.pursuer.heading), -cos(r.pursuer.heading))
			var c := r.pursuer.position()
			var half := car_half()
			var rad := maxf(half.x, 0.4) + 0.15
			var pieces := maxi(1, ceili(half.y / rad))
			for i in pieces:
				var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(i) / (pieces - 1))
				var q := c + f * (half.y - rad) * t
				out.append(Vector3(q.x, q.y, rad))
	return out
