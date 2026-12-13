class_name StreetReactions
extends Node
## People react to being hit by the player's vehicle (decisions G-362, G-363; the owner's report on
## afed12f: "why is the NPC standing after hitting the bike?"). The rules are `StreetHits` (pure,
## src/ai/); this node applies them to the life layer and draws the people who are down.
##
## - **Walkers and crowd adults** touched by the driven vehicle's box: below `StreetHits.FALL_FROM`
##   they stagger back and look (the AI's fear: step back if facing it, else hurry off); from it
##   they are knocked off their feet (`PersonView.play_fall`), slide, lie, get up (`play_getup`)
##   and walk on: the walker agent is held meanwhile (traffic stops for the person lying in the
##   road) and handed back where they stood up.
## - **Traffic riders** (bike, auto) whose vehicle takes a hit of at least its kind's `fall_from`
##   (their share of the severity) fall off; the vehicle leans (a bike lies on its side) until the
##   rider has got up and walked back to it.
## - **The light vehicle gives way (G-750, the video review).** AI traffic is kinematic, so the
##   solver stopped the player's car dead against a 190 kg motorbike and held it there with the
##   throttle open (a race car at 69 km/h was left at 0.9 km/h). When a rider falls, the hit is
##   shared by momentum instead: the player's vehicle carries on at the common speed, and the
##   knocked-over vehicle, its boxes off, slides away along the hit and off the player's line,
##   scraping to a stop; it is solid again once nothing overlaps it, and the AI takes it on from
##   where it came to rest.
## - **Bodies keep clear of vehicles (G-750).** A person knocked down is thrown faster than the
##   vehicle goes on and off its line, and while down (flying, sliding, lying, getting up) is pushed
##   out of any vehicle's footprint: a body never rides inside a bonnet or stands up inside a car.
## - Everyone within `StreetHits.BYSTANDER_REACH` turns to look (`CityLife.report_incident`) and
##   walkers stop or run off; a traffic vehicle near by honks (`honk`); the crime goes to `wanted`
##   when the game has one.
## - **Blows from the player on foot (G-884)** follow the game's one rule set, `NpcReactions`: a
##   jab on a fresh adult makes them flinch, a heavy blow makes them stagger back, the blow that
##   empties their health knocks them down (a gun knocks them out: they lie longer). Every person
##   struck is heard (`npc_voice`, pitched for who they are), and a bystander shouts at the attacker.
## - **Death (G-1010, G-1011; the owner's playtest of 4 Dec 2026).** People have their own health
##   (`NpcRules.health_of`); blows, bullets and vehicles wear it down (`NpcReactions`). Someone
##   killed lies still where they fell for as long as the player is near (G-1160); once the player
##   is further than `NpcRules.BODY_GONE_BEYOND` the body fades and is gone: a walker's agent is then
##   put back far off out of sight (a new person); a dead crowd adult's spot stays empty for good.
##   Everyone within `NpcReactions.DEATH_PANIC_REACH` runs, and the killing is reported
##   (`pedestrianKilled`, seen when a bystander was near). Nothing graphic.
## - **Fighting back (G-1015).** A grown person struck on their feet who has the courage
##   (`NpcRules.fights_back`: shopkeepers, guards, labourers more often, never a minor) or a brave
##   bystander near someone knocked down (`NpcRules.intervenes`) is lent to the fight (`lend_to`,
##   set by `CombatWiring`: they become a `Combat` enemy drawn as themselves); the agent is held and
##   hidden here meanwhile, and given back where the fight left them (`give_back`) or kept as gone
##   when they were killed (`lent_died`).
## - **Never a child.** Children and crowd spots at play are skipped before any test
##   (`StreetHits.can_be_hit`); every figure this node knocks down is checked again against the
##   cast's minors. Walkers and drivers are adults by `CastPicker` already.
## Agents are changed only between the AI's steps (`CityLife.between_steps`). Per frame: only the
## people who are down are animated; the touch test runs at the AI's 30 Hz, over the walkers and
## the crowd near the player, and allocates nothing. Figures are kept for the next incident.

## A hit traffic vehicle near by honks this long after the incident (game seconds).
const HONK_AFTER := 0.6
const GRAVITY := 9.81
## A person on the ground scrapes to a stop at this rate, m/s².
const SCRAPE := 7.0
## A rider walks back to the vehicle at this pace, for at most this long.
const WALK_BACK_SPEED := 1.3
const WALK_BACK_MAX := 4.0
## A bike lies over this far (radians); an auto rocks onto two wheels this far.
const BIKE_DOWN := 1.45
const AUTO_LEAN := 0.12
## A knocked-over vehicle shoved by a hit scrapes to a stop at this rate (m/s²), and leaves the
## hitting vehicle's line at least this fast sideways (m/s), or this share of the closing speed.
const SHOVE_SCRAPE := 6.0
const SHOVE_SIDE_MIN := 2.0
const SHOVE_SIDE_SHARE := 0.3
## A person down is kept this far (metres, a body's half width) outside vehicle footprints; only
## vehicles within this distance are looked at.
const BODY_RADIUS := 0.35
const CLEAR_REACH := 9.0
## Frames a shoved vehicle that stopped against another may be nudged out of it.
const MAX_NUDGES := 30
## Speaker ids (`npc_voice`): walkers their agent id, crowd adults -1 - spot key, riders from here.
const RIDER_SPEAKER := 4_000_000
## No victim (`_incident`): an id no walker (>= 0) or crowd adult (-1 - a key below 2^50) has.
const NO_VICTIM := -4_611_686_018_427_387_904

## A person reacted: &"flinch" (a blow they keep their feet through), &"stagger" or &"fall" (also
## for a knockout: off their feet either way), who: &"walker", &"crowd" or &"rider", at a world point.
signal reacted(band: StringName, who: StringName, at: Vector2)
## A traffic vehicle near an incident honks: its kind (`VehicleType.kind`) and scene position.
signal honk(kind: StringName, at: Vector3)
## A person's voice (`NpcReactions` kinds) at a scene point, pitched for who they are, from a stable
## `speaker` id (`Sound.npc_react` keeps one speaker from repeating).
signal npc_voice(kind: String, at: Vector3, pitch: float, speaker: int)
signal fire_hit(at: Vector3, strength: float)
## Someone was killed (G-1010): who (&"walker", &"crowd"), their id, the world point.
signal killed(who: StringName, id: int, at: Vector2)

var life: CityLife
var driving: Driving
var effects: CrashEffects = null
## The game's wanted level, when it has one (no instance exists yet): incidents are reported.
var wanted: Wanted = null
## Peace zones (G-481): no crime is reported inside one; null: none.
var peace: PeaceZones = null
## The game's crime report (the police: G-418), used instead of `wanted` when set:
## report_crime(crime: String). Through it a crime counts as witnessed only when a unit sees.
var report_crime: Callable = Callable()
## A crime with whether a bystander saw it (G-1015: witnesses call the police): (crime: String,
## seen: bool). Used before `report_crime` when set.
var report_seen: Callable = Callable()
## A person fights back (G-1015): lend_to(who: StringName, id: int, person: String, at: Vector2,
## y: float, heading: float, health: float, weapon: String) -> bool, true when they joined the fight.
## Invalid: nobody fights back.
var lend_to: Callable = Callable()
## A gun is in the player's hand (set each step by the wiring): fewer step up to a gun.
var player_has_gun := false
## Counts for tests and the HUD.
var stats: Dictionary = {"flinch": 0, "stagger": 0, "fall": 0, "ko": 0, "dead": 0, "lent": 0, "shouts": 0, "rider": 0, "children_passed": 0, "tests": 0, "test_usec": 0, "test_usec_max": 0, "gave_way": 0, "kept_clear": 0}
## The game's one rule set for people hurt (G-884): blows wear a person's health down.
var rules := NpcReactions.new()
## Touch tests that found nobody (their cost is the per-step price of driving near people).
var _quiet := Vector2i.ZERO


class Down:
	extends RefCounted
	## &"walker", &"crowd", &"rider".
	var who: StringName
	## Agent id (walker, rider) or crowd spot key.
	var id: int = 0
	var fig: PersonView
	var velocity := Vector3.ZERO
	var ground := 0.0
	## &"flying", &"sliding", &"lying", &"rising", &"walking", &"done".
	var phase: StringName = &"flying"
	var t := 0.0
	## Walker: moved to where they lie (the AI's obstacle) once landed.
	var placed := false
	var heading := 0.0
	var view: TrafficVehicleView = null
	## Rider: where they walk back to (scene), the seat's foot point.
	var back_to := Vector3.ZERO
	## Rider: the knocked-over vehicle's slide (scene, m/s), and whether the AI agent was moved to
	## where it came to rest.
	var shove := Vector3.ZERO
	var agent_moved := false
	## Frames spent nudging the shoved vehicle out of another one after it stopped (bounded).
	var nudges := 0
	## Seconds lying before getting up (a knockout lies longer).
	var lie := StreetHits.LIE
	## Killed (G-1010): lies as a body, fades, never gets up.
	var dead := false


var _downs: Array[Down] = []
var _spare: Dictionary[String, Array] = {}
var _minors: Dictionary[String, bool] = {}
## Rider falls judged by `Driving` (a node signal), applied at the next step: [view, launch].
var _riders: Array[Array] = []
## Blows from the player on foot (G-416), applied at the next step: [id, from, heavy, damage,
## weapon, move].
var _strikes: Array[Array] = []
## The player's blow being applied now (`_apply_strikes`): its move scales the reel (G-1301); "" none.
var _blow_move := ""
## Where the player stood for it, and the same while the person struck is lent to the fight (INF
## otherwise): whoever takes them (`CivilianDefenders`) makes them reel from it first.
var _blow_at := Vector2.INF
var blow_from := Vector2.INF
var _honk_in := -1.0
var _honk_kind: StringName = &""
var _honk_at := Vector3.ZERO
## People lent to the fight (G-1015): walker id or -1 - crowd key -> true; and what to do with them
## at the next step: [id, &"back" or &"dead", at: Vector2, heading].
var _lent: Dictionary[int, bool] = {}
var _lent_changes: Array[Array] = []
## Walkers killed while lent (their body is the fighters'): id -> where they fell; the agent is put
## back far off once the player is further than `NpcRules.BODY_GONE_BEYOND` from there (G-1160).
var _lent_gone: Dictionary[int, Vector2] = {}
## Gunfire and the like near the street, to scare people at the next step: [at, radius, seconds].
var _scares: Array[Array] = []


static func make(city_life: CityLife, session: Driving) -> StreetReactions:
	var r := StreetReactions.new()
	r.name = "StreetReactions"
	r.life = city_life
	r.driving = session
	return r


func _ready() -> void:
	life.between_steps.connect(_step)
	driving.crashed.connect(_on_vehicle_hit)
	driving.bumped.connect(_on_vehicle_hit)
	if life.cast != null:
		for e in life.cast.entries:
			# Minors and students: no vehicle, blast or blow reaches them (G-1604).
			if FightSafety.protected(str(e.get("id", "")), e):
				_minors[str(e["id"])] = true


## Mean cost of a touch test that found nobody, µs (desktop measurement in the tests).
func quiet_test_usec() -> float:
	return float(_quiet.y) / maxf(1.0, float(_quiet.x))


## People down now (tests).
func downed_count() -> int:
	return _downs.size()


## The figures of the people down now (tests: none is ever a child).
func downed_people() -> PackedStringArray:
	var out := PackedStringArray()
	for d in _downs:
		out.append(d.fig.person_id if d.fig != null else "")
	return out


## Whether `person` is never hurt: a minor or a student (`FightSafety.protected`).
func is_minor(person: String) -> bool:
	return _minors.has(person)


## A crowd spot's person a vehicle, blast or blow can reach: never a child, a spot at play, a minor
## or a student.
func _crowd_can_be_hit(p: CrowdField.Person) -> bool:
	return StreetHits.can_be_hit(p.child, p.play) and not is_minor(life.cast.crowd_person(p.look, p.child, p.play))


func _on_vehicle_hit(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	var hit := outcome.hit
	if hit == null or not (hit.other is TrafficVehicleView) or not is_instance_valid(hit.other):
		return
	var view := hit.other as TrafficVehicleView
	if not view.open_seat or view.agent_id < 0 or life.taken.has(view.agent_id):
		return
	var theirs := outcome.impact_kmh * v.mass / maxf(1.0, view.variant.type.spec.mass)
	if not StreetHits.rider_falls(view.variant.type.crash.fall_from, theirs):
		return
	# Momentum shared (G-750): the solver stopped this vehicle as if the light one were a wall.
	var m_self := v.mass
	var m_other := view.variant.type.spec.mass
	var f := -view.global_basis.z
	var theirs_v := Vector2(f.x, f.z).normalized() * view.moving
	var common := (hit.approach * m_self + theirs_v * m_other) / (m_self + m_other)
	view.set_solid(false)
	v.carry_on(common)
	stats["gave_way"] = int(stats["gave_way"]) + 1
	var off := Vector2(view.global_position.x - v.global_position.x, view.global_position.z - v.global_position.z)
	var travel := common.normalized() if common.length() > 0.5 else hit.approach.normalized()
	var right := Vector2(-travel.y, travel.x)
	var side := signf(off.dot(right)) if absf(off.dot(right)) > 0.05 else 1.0
	var closing := (hit.approach - theirs_v).length()
	var slide := common + right * side * maxf(SHOVE_SIDE_MIN, closing * SHOVE_SIDE_SHARE)
	var vel := common if common.length() >= 1.0 else hit.approach
	_riders.append([view, StreetHits.launch(vel, off), Vector3(slide.x, 0.0, slide.y)])


## Between the AI's steps: hand back people who are up, start rider falls, test the touch.
## The player struck someone on foot (`Combat`'s civilianHit): walker agent `id` (>= 0) or crowd
## spot key `-1 - id`, from world point `from`, with `Combat`'s damage, weapon and move: the band
## is `NpcReactions.strike`'s (without a damage, heavy blows knock an adult down and light ones
## make them stagger, as before). Applied between the AI's steps; never a child (checked there).
func strike_person(id: int, from: Vector2, heavy: bool, damage: float = -1.0, weapon: String = "fists", move: String = "") -> void:
	_strikes.append([id, from, heavy, damage, weapon, move])


func _apply_strikes() -> void:
	if life.population == null:
		_strikes.clear()
		return
	var walkers := life.population.walkers
	for s in _strikes:
		var id: int = s[0]
		var from: Vector2 = s[1]
		var damage: float = s[3]
		_blow_move = str(s[5])
		_blow_at = from
		if id >= 0:
			if id >= walkers.agents.size():
				continue
			var a := walkers.agents[id]
			if not a.active or walkers.is_held(a) or life.downed.has(a.id):
				continue
			var who := life.cast.walker(a.id)
			if is_minor(who):
				continue
			var band := _strike_band(id, who, s)
			if _fights_back(band, &"walker", id, who, a.pos, a.y, a.heading):
				continue
			var push := (a.pos - from).normalized() * 3.0
			_walker_hit(a, band, from, push, null)
		else:
			for p in life.population.people:
				if p.key == -1 - id and _crowd_can_be_hit(p) and not life.downed_crowd.has(p.key):
					var who := life.cast.crowd_person(p.look, p.child, p.play)
					var band := _strike_band(id, who, s)
					if _fights_back(band, &"crowd", id, who, p.pos, 0.0, p.yaw):
						break
					_crowd_hit(p, band, from, (p.pos - from).normalized() * 3.0, null)
					break
	_strikes.clear()
	_blow_move = ""


## The band of a queued blow on person `id` (cast `who`): `NpcReactions` with their own health
## (G-1010); without a damage, heavy knocks down and light staggers (as before).
func _strike_band(id: int, who: String, s: Array) -> StringName:
	var damage: float = s[3]
	if damage < 0.0:
		return NpcReactions.FALL if bool(s[2]) else NpcReactions.STAGGER
	return rules.strike(id, damage, str(s[4]), str(s[5]), NpcRules.health_of(who, life.cast.entry(who) if who != "" else {}))


## A person struck who keeps their feet and has the courage fights back (G-1015): lent to the
## fight. True when they were (the blow's reaction is then the fighter's).
func _fights_back(band: StringName, kind: StringName, id: int, who: String, at: Vector2, y: float, heading: float) -> bool:
	if band != NpcReactions.FLINCH and band != NpcReactions.STAGGER:
		return false
	if who == "" or is_minor(who) or not lend_to.is_valid():
		return false
	if not NpcRules.fights_back(id, who, life.cast.entry(who), player_has_gun):
		return false
	blow_from = _blow_at
	var lent := _lend(kind, id, who, at, y, heading)
	blow_from = Vector2.INF
	return lent


## Lend person `id` to the fight; the agent is held and hidden here while they fight. `via`: who
## takes them (`lend_to`'s signature; invalid: `lend_to`).
func _lend(kind: StringName, id: int, who: String, at: Vector2, y: float, heading: float, via: Callable = Callable()) -> bool:
	if _lent.has(id) or is_minor(who) or FightSafety.protected(who, life.cast.entry(who)):
		return false
	var max_health := NpcRules.health_of(who, life.cast.entry(who))
	var taker := via if via.is_valid() else lend_to
	if not taker.is_valid() or not bool(taker.call(kind, id, who, at, y, heading, rules.health_of(id, max_health), NpcRules.weapon_of(who))):
		return false
	_lent[id] = true
	stats["lent"] = int(stats["lent"]) + 1
	if kind == &"walker":
		var a := life.population.walkers.agents[id]
		life.population.walkers.hold(a)
		life.downed[id] = true
	else:
		life.downed_crowd[-1 - id] = true
	# Someone squaring up to the attacker: the people round them scatter.
	life.population.walkers.scare(at, maxf(StreetHits.BYSTANDER_REACH, 18.0), maxf(StreetHits.SCARE_SECONDS, 7.0))
	_say(NpcReactions.SHOUT, WorldOrigin.to_scene(at, y + 1.5), who, id)
	return true


## Walker `id` picks a fight with the player (G-1601, `StreetTrouble`): lent through `via` like a
## defender, held and hidden here while they fight. Call between the AI's steps. False when they
## cannot be (a minor, already lent or down, not active, refused by `via`).
func lend_walker(id: int, via: Callable) -> bool:
	var walkers := life.population.walkers
	if id < 0 or id >= walkers.agents.size() or life.downed.has(id):
		return false
	var a := walkers.agents[id]
	if not a.active or walkers.is_held(a):
		return false
	var who := life.cast.walker(id)
	if who == "" or is_minor(who) or FightSafety.protected(who, life.cast.entry(who)):
		return false
	return _lend(&"walker", id, who, a.pos, a.y, a.heading, via)


## A lent person is back from the fight at world point `at` facing `heading` (they gave up or the
## player left): applied at the next step.
func give_back(id: int, at: Vector2, heading: float) -> void:
	_lent_changes.append([id, &"back", at, heading])


## A lent person was killed in the fight (their body is the fighters'): applied at the next step.
func lent_died(id: int, at: Vector2) -> void:
	_lent_changes.append([id, &"dead", at, 0.0])


## Whether person `id` is lent to the fight now (tests).
func is_lent(id: int) -> bool:
	return _lent.has(id)


## Gunfire or the like at world point `at`: walkers within `radius` run for `seconds` (G-1010).
func scare_at(at: Vector2, radius: float, seconds: float) -> void:
	_scares.append([at, radius, seconds])


## A vehicle's blast at world point `at` (G-1320, `BlastRules`): walkers and crowd adults within
## `lethal` metres are killed (they lie as bodies, G-1160), those within `wound` are knocked off
## their feet, and everyone near by runs. Applied between the AI's steps; never a child (children
## and crowd spots at play are skipped, the cast's minors checked again).
func blast(at: Vector2, lethal: float, wound: float) -> void:
	_blasts.append([at, lethal, wound])


## Blasts waiting for the next step: [at, lethal, wound].
var _blasts: Array[Array] = []


func _apply_blasts() -> void:
	if life.population == null:
		_blasts.clear()
		return
	var walkers := life.population.walkers
	for b in _blasts:
		var at: Vector2 = b[0]
		var lethal: float = b[1]
		var wound: float = b[2]
		for a in walkers.agents:
			if not a.active or walkers.is_held(a) or life.downed.has(a.id):
				continue
			var d := a.pos.distance_to(at)
			if d > wound or is_minor(life.cast.walker(a.id)):
				continue
			_walker_hit(a, NpcReactions.DEAD if d <= lethal else NpcReactions.FALL, at, Vector2.ZERO, null)
		for p in life.population.people:
			if not _crowd_can_be_hit(p) or life.downed_crowd.has(p.key):
				continue
			var d := p.pos.distance_to(at)
			if d > wound:
				continue
			_crowd_hit(p, NpcReactions.DEAD if d <= lethal else NpcReactions.FALL, at, Vector2.ZERO, null)
		walkers.scare(at, NpcReactions.DEATH_PANIC_REACH, NpcReactions.DEATH_PANIC_SECONDS)
	_blasts.clear()


func _apply_lent(_dt: float) -> void:
	var walkers := life.population.walkers
	for c in _lent_changes:
		var id: int = c[0]
		if not _lent.has(id):
			continue
		_lent.erase(id)
		if c[1] == &"back":
			if id >= 0:
				var a := walkers.agents[id]
				walkers.move_agent(a, c[2] as Vector2, float(c[3]))
				walkers.let_go(a)
				life.downed.erase(id)
			else:
				life.downed_crowd.erase(-1 - id)
		else:
			stats["dead"] = int(stats["dead"]) + 1
			if id >= 0:
				_lent_gone[id] = c[2] as Vector2
			# A dead crowd adult's spot stays in `downed_crowd` for good (G-1160).
	_lent_changes.clear()
	var focus := life.focus_world()
	for id: int in _lent_gone.keys():
		if _lent_gone[id].distance_to(focus) > NpcRules.BODY_GONE_BEYOND:
			_lent_gone.erase(id)
			# The player is far from the body: the agent comes back far off, out of sight, as someone new.
			walkers.let_go(walkers.agents[id], true, focus)
			life.downed.erase(id)


func _step(dt: float) -> void:
	rules.advance(dt)
	if not _strikes.is_empty():
		_apply_strikes()
	if not _blasts.is_empty():
		_apply_blasts()
	if life.population != null:
		_apply_lent(dt)
		for sc in _scares:
			life.population.walkers.scare(sc[0] as Vector2, float(sc[1]), float(sc[2]))
	_scares.clear()
	for d in _downs:
		_settle(d)
	for i in range(_downs.size() - 1, -1, -1):
		if _downs[i].phase == &"done":
			_release(_downs[i])
			_downs.remove_at(i)
	for r in _riders:
		_knock_rider(r[0] as TrafficVehicleView, r[1] as Vector3, r[2] as Vector3)
	_riders.clear()
	var v := driving.vehicle
	if v == null or life.population == null:
		return
	var vel := Vector2(v.linear_velocity.x, v.linear_velocity.z)
	var speed := vel.length()
	if speed < StreetHits.STAGGER_FROM:
		return
	var t0 := Time.get_ticks_usec()
	var before := _downs.size() + int(stats["stagger"])
	_touch_test(v, vel, speed, dt)
	var spent := Time.get_ticks_usec() - t0
	if _downs.size() + int(stats["stagger"]) == before:
		_quiet += Vector2i(1, spent)
	stats["tests"] = int(stats["tests"]) + 1
	stats["test_usec"] = int(stats["test_usec"]) + spent
	stats["test_usec_max"] = maxi(int(stats["test_usec_max"]), spent)


func _touch_test(v: Vehicle, vel: Vector2, speed: float, dt: float) -> void:
	var centre := WorldOrigin.to_world(v.global_position)
	var f3 := -v.global_basis.z
	var forward := Vector2(f3.x, f3.z).normalized()
	var h := v.type.spec.half_extents
	var half := Vector2(h.x, h.z)
	var walkers := life.population.walkers
	for a in walkers.agents:
		if not a.active or walkers.is_held(a) or life.downed.has(a.id) or life.stagger.has(a.id):
			continue
		if a.pos.distance_squared_to(centre) > 64.0 or is_minor(life.cast.walker(a.id)):
			continue
		if StreetHits.swept(centre, forward, half, vel, dt, a.pos, StreetHits.RADIUS):
			_walker_hit(a, _vehicle_band(a.id, life.cast.walker(a.id), speed), centre, vel, v)
	for p in life.population.people:
		if p.pos.distance_squared_to(centre) > 64.0:
			continue
		if not _crowd_can_be_hit(p):
			if StreetHits.swept(centre, forward, half, vel, dt, p.pos, StreetHits.RADIUS):
				stats["children_passed"] = int(stats["children_passed"]) + 1
			continue
		if life.downed_crowd.has(p.key):
			continue
		if StreetHits.swept(centre, forward, half, vel, dt, p.pos, StreetHits.RADIUS):
			_crowd_hit(p, _vehicle_band(-1 - p.key, life.cast.crowd_person(p.look, p.child, p.play), speed), centre, vel, v)


## The band of a vehicle reaching person `id` (cast `who`) at `speed` m/s, with their health (G-1010).
func _vehicle_band(id: int, who: String, speed: float) -> StringName:
	return rules.vehicle_hit(id, speed, StreetHits.STAGGER_FROM, StreetHits.FALL_FROM, NpcRules.health_of(who, life.cast.entry(who) if who != "" else {}))


const SHOVE_FLINCH := 0.35
const SHOVE_STAGGER := 0.7
## A blow in the back carries them further: nothing to brace against.
const SHOVE_BEHIND := 1.5


func _walker_hit(a: AgentSystem.Agent, band: StringName, centre: Vector2, vel: Vector2, v: Vehicle) -> void:
	var walkers := life.population.walkers
	var who := life.cast.walker(a.id)
	if not NpcReactions.knocked_down(band) or is_minor(who):
		# Rocked back, looking at the attacker (fear: step back if facing it, else hurry on); a
		# flinch is a shorter lean and a shorter fright.
		var flinch := band == NpcReactions.FLINCH
		walkers.scare(centre, a.pos.distance_to(centre) + 0.3, NpcReactions.flee_seconds(band) if v == null else 2.0)
		var away := a.pos - centre
		var facing := Vector2(-sin(a.heading), -cos(a.heading))
		life.figures.stumble(CityLife.WALKER_KEY - a.id, away.normalized(), 0.7 if flinch else 1.0)
		if v == null:
			# The blow carries them a step (G-1968), forwards when it came from behind; then they turn
			# round to whoever it was, and make off.
			var carried := SHOVE_FLINCH if flinch else SHOVE_STAGGER
			if away.dot(facing) > 0.45 * away.length():
				carried *= SHOVE_BEHIND
			walkers.struck(a, centre, away.normalized() * carried, NpcReactions.flee_seconds(band))
		life.stagger[a.id] = StreetHits.STAGGER_TIME * (0.5 if flinch else 1.0)
		if v == null and not is_minor(who):
			# City life's key for walker agent `id`'s view.
			_reel(CityLife.WALKER_KEY - a.id, centre, _reel_strength(flinch))
		_emit_impact_fx(a.pos, a.y, v != null, band, who, a.id)
		_incident(band if band == NpcReactions.FLINCH else &"stagger", &"walker", a.pos, v != null, a.id)
		return
	var fig := _take_fig(who)
	if fig == null:
		return
	walkers.hold(a)
	life.downed[a.id] = true
	var d := Down.new()
	d.who = &"walker"
	d.id = a.id
	d.fig = fig
	d.heading = a.heading
	d.lie = NpcReactions.lie_seconds(band)
	d.dead = NpcReactions.is_dead(band)
	var at := WorldOrigin.to_scene(a.pos, a.y)
	d.ground = at.y
	fig.global_transform = Transform3D(Basis(Vector3.UP, a.heading), at)
	_fall(d, StreetHits.launch(vel, a.pos - centre) if v != null else _blow_launch(a.pos - centre))
	if v != null:
		v.knock(0.9)
	_emit_impact_fx(a.pos, a.y, v != null, band, who, a.id)
	_incident(band, &"walker", a.pos, v != null, a.id)


func _crowd_hit(p: CrowdField.Person, band: StringName, centre: Vector2, vel: Vector2, v: Vehicle) -> void:
	var who := life.cast.crowd_person(p.look, p.child, p.play)
	if not NpcReactions.knocked_down(band) or who == "" or is_minor(who):
		if v == null and who != "" and not is_minor(who):
			_reel(p.key, centre, _reel_strength(band == NpcReactions.FLINCH))
			var away := (p.pos - centre).normalized()
			var flinch := band == NpcReactions.FLINCH
			var carried := SHOVE_FLINCH if flinch else SHOVE_STAGGER
			if away.dot(Vector2(-sin(p.yaw), -cos(p.yaw))) > 0.45:
				carried *= SHOVE_BEHIND
			life.figures.stumble(p.key, away, 0.7 if flinch else 1.0)
			life.population.shove_crowd(p.key, away * carried, centre)
		_emit_impact_fx(p.pos, 0.0, v != null, band if who != "" and not is_minor(who) else NpcReactions.FLINCH, who, -1 - p.key)
		_incident(band if band == NpcReactions.FLINCH else &"stagger", &"crowd", p.pos, v != null, -1 - p.key)
		return
	var fig := _take_fig(who)
	if fig == null:
		return
	life.downed_crowd[p.key] = true
	var d := Down.new()
	d.who = &"crowd"
	d.id = p.key
	d.fig = fig
	d.heading = p.yaw
	d.lie = NpcReactions.lie_seconds(band)
	d.dead = NpcReactions.is_dead(band)
	var at := WorldOrigin.to_scene(p.pos, 0.0)
	d.ground = at.y
	fig.global_transform = Transform3D(Basis(Vector3.UP, p.yaw), at)
	_fall(d, StreetHits.launch(vel, p.pos - centre) if v != null else _blow_launch(p.pos - centre))
	if v != null:
		v.knock(0.9)
	_emit_impact_fx(p.pos, 0.0, v != null, band, who, -1 - p.key)
	_incident(band, &"crowd", p.pos, v != null, -1 - p.key)


## A person punched by the player who stays on their feet reels (G-632): the hit clips when
## standing, the posed bend over a walk (`PersonView`); the first blow asks for the clips.
## How hard someone struck on foot reels: 0.7 a flinch, 1.3 a stagger, times the player's blow
## (`MeleeFeel`, G-1301: a jab rocks, a cross harder, a kick reels), at most a big hit's 1.75.
func _reel_strength(flinch: bool) -> float:
	var base := 0.7 if flinch else 1.3
	if not MeleeFeel.BLOWS.has(_blow_move):
		return base
	return minf(1.75, base * float(MeleeFeel.blow(_blow_move)["react"]))


func _reel(key: int, centre: Vector2, strength: float = 1.0) -> void:
	var fig := life.pool.view_for(key) if life.pool != null else null
	if fig == null:
		return
	fig.load_actions()
	fig.play_flinch(WorldOrigin.to_scene(centre, fig.global_position.y + 1.3), strength)


## A person knocked down by a blow on foot (not a vehicle): back and a little up, away from the
## attacker, slow enough to fall backwards rather than dive (`Knockdown.DIVE_SPEED`).
static func _blow_launch(away: Vector2) -> Vector3:
	var dir := away.normalized() if away.length() > 0.01 else Vector2(0.0, 1.0)
	return Vector3(dir.x * 2.2, 1.1, dir.y * 2.2)


## A melee blow on foot at `at` facing `heading` within `reach` hits a riding traffic bike rider
## and knocks them off (returning the bike's world XZ, or `Vector2.INF`).
func strike_rider(at: Vector2, heading: float, reach: float, _damage: float = 0.0) -> Vector2:
	if life == null or life.population == null:
		return Vector2.INF
	var fwd := Vector2(-sin(heading), -cos(heading))
	var traffic := life.population.traffic
	for v in life.views:
		if not is_instance_valid(v) or not v.visible or not v.open_seat or v.agent_id < 0 or life.taken.has(v.agent_id):
			continue
		var a := traffic.agents[v.agent_id]
		if not a.active:
			continue
		var pos := WorldOrigin.to_world(v.global_position)
		var delta := pos - at
		var dist := delta.length()
		if dist > reach + 0.95:
			continue
		if dist > 0.75 and (delta / dist).dot(fwd) < -0.2:
			continue
		var who := life.cast.driver(traffic.kinds[a.kind].group, a.id)
		if is_minor(who) or FightSafety.protected(who, life.cast.entry(who)):
			continue
		_riders.append([v, _blow_launch(delta) * 1.15, Vector3.ZERO])
		return pos
	return Vector2.INF


## A gunshot hitting `node`: when it is an active traffic bike (`open_seat`), knocks its rider off.
func shoot_rider(node: Object, from: Vector2, _damage: float = 0.0) -> bool:
	if life == null or life.population == null or not (node is TrafficVehicleView):
		return false
	var v := node as TrafficVehicleView
	if not v.open_seat or v.agent_id < 0 or life.taken.has(v.agent_id):
		return false
	var traffic := life.population.traffic
	var a := traffic.agents[v.agent_id]
	if not a.active:
		return false
	var who := life.cast.driver(traffic.kinds[a.kind].group, a.id)
	if is_minor(who) or FightSafety.protected(who, life.cast.entry(who)):
		return false
	var pos := WorldOrigin.to_world(v.global_position)
	_riders.append([v, _blow_launch(pos - from) * 1.4, Vector3.ZERO])
	return true


func _knock_rider(view: TrafficVehicleView, launch: Vector3, shove: Vector3 = Vector3.ZERO) -> void:
	if not is_instance_valid(view) or view.agent_id < 0 or life.taken.has(view.agent_id):
		if is_instance_valid(view) and not life.taken.has(view.agent_id):
			view.set_solid(true)
		return
	var traffic := life.population.traffic
	var a := traffic.agents[view.agent_id]
	if not a.active:
		view.set_solid(true)
		return
	var group := traffic.kinds[a.kind].group
	var who := life.cast.driver(group, a.id)
	traffic.hold(a)
	life.taken[a.id] = true
	var d := Down.new()
	d.who = &"rider"
	d.id = a.id
	d.view = view
	d.heading = a.heading
	d.ground = view.global_position.y - view.ride_height()
	d.shove = shove
	d.agent_moved = shove == Vector3.ZERO
	var seat := view.driver_transform()
	d.back_to = _beside_seat(view, d.ground)
	# The vehicle stops where it is and goes over (a bike on its side, away from the push).
	var side := -1.0 if launch.dot(view.global_basis.x) > 0.0 else 1.0
	view.model.set_roll(side * (BIKE_DOWN if view.variant.type.leans else AUTO_LEAN))
	var fig := _take_fig(who) if not is_minor(who) else null
	if fig == null:
		# Nobody to draw (never a minor): the vehicle just waits a moment and drives on.
		d.phase = &"lying"
		_downs.append(d)
		return
	d.fig = fig
	fig.global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * CityLife.SEAT_HIP)
	_fall(d, launch + Vector3(0, 0.6, 0))
	var at := WorldOrigin.to_world(view.global_position)
	_emit_impact_fx(at, d.ground, true, NpcReactions.FALL, who, RIDER_SPEAKER + a.id)
	_incident(&"fall", &"rider", at)


func _emit_impact_fx(pos: Vector2, y: float, by_vehicle: bool, band: StringName, who: String = "", speaker: int = -1) -> void:
	_say(NpcReactions.voice(band, by_vehicle), WorldOrigin.to_scene(pos, y + 1.3), who, speaker)
	# No fireball or burning spot where a person is hit (G-990: fire comes only from a vehicle's own
	# burning body; 09e0d36a lit one under everyone knocked down). `fire_hit` stays for its listeners.


func _fall(d: Down, launch: Vector3) -> void:
	d.velocity = launch
	d.phase = &"flying"
	d.t = 0.0
	d.fig.set_seat(null)
	d.fig.play(&"idle")
	d.fig.play_fall(launch, d.dead)
	_downs.append(d)
	if d.dead:
		_cap_bodies()


## At most `NpcRules.BODIES_MAX` bodies lie at once: past it the one furthest from the player fades
## now (G-1160; before, the oldest, wherever it lay).
func _cap_bodies() -> void:
	var lying: Array[Down] = []
	for d in _downs:
		if d.dead and d.phase in [&"flying", &"sliding", &"lying"]:
			lying.append(d)
	if lying.size() > NpcRules.BODIES_MAX:
		var focus := life.focus_world()
		var furthest := lying[0]
		var best := -1.0
		for d in lying:
			var gap := WorldOrigin.to_world(d.fig.global_position).distance_to(focus) if d.fig != null else INF
			if gap > best:
				best = gap
				furthest = d
		furthest.phase = &"fading"
		furthest.t = 0.0


## The reaction around an incident: counted, bystanders, the crowd looks, a honk, the crime.
func _incident(band: StringName, who: StringName, at: Vector2, v_crime: bool = true, victim: int = NO_VICTIM) -> void:
	if band == NpcReactions.DEAD:
		_killing(who, at, victim)
		return
	var key: StringName = &"rider" if who == &"rider" else band
	stats[key] = int(stats[key]) + 1
	if band == NpcReactions.KO:
		# Off their feet like a fall for everyone listening; counted as both.
		band = &"fall"
		stats["fall"] = int(stats["fall"]) + 1
	reacted.emit(band, who, at)
	if NpcReactions.witness_shouts(band, v_crime):
		# A bystander may step in against an attacker on foot, never against a vehicle (G-1015).
		_witness_shout(at, victim, not v_crime)
	life.population.walkers.scare(at, maxf(StreetHits.BYSTANDER_REACH, 18.0), maxf(StreetHits.SCARE_SECONDS, 7.0))
	life.report_incident(&"rider_down" if who == &"rider" else (&"person_down" if band == &"fall" else &"stagger"), at)
	if band == &"fall":
		_honk_from_near(at)
		if v_crime and (peace == null or peace.allows("wanted", at)):
			if report_crime.is_valid():
				report_crime.call("pedestrianInjured")
			elif wanted != null:
				wanted.report("pedestrianInjured", true)


## Someone killed (G-1010): counted, heard, everyone near runs, and a bystander who saw it calls the
## police (`pedestrianKilled`: a star at once, two when it was seen).
func _killing(who: StringName, at: Vector2, victim: int) -> void:
	stats["dead"] = int(stats["dead"]) + 1
	reacted.emit(NpcReactions.DEAD, who, at)
	killed.emit(who, victim, at)
	var seen := _witness_shout(at, victim)
	life.population.walkers.scare(at, NpcReactions.DEATH_PANIC_REACH, NpcReactions.DEATH_PANIC_SECONDS)
	life.report_incident(&"person_down", at, NpcReactions.DEATH_PANIC_SECONDS)
	_honk_from_near(at)
	# A killing is a crime whether by a blow, a bullet or a vehicle.
	if peace == null or peace.allows("wanted", at):
		if report_seen.is_valid():
			report_seen.call("pedestrianKilled", seen)
		elif report_crime.is_valid():
			report_crime.call("pedestrianKilled")
		elif wanted != null:
			wanted.report("pedestrianKilled", seen)


## The nearest walker or crowd adult to an incident (not the victim, within the bystander reach)
## shouts at the one who did it; a brave one may step in instead (G-1015). True when someone saw it.
func _witness_shout(at: Vector2, victim: int, may_step_in: bool = false) -> bool:
	var best := Vector3.INF
	var best_id := NO_VICTIM
	var best_who := ""
	var best_d := NpcReactions.BYSTANDER_REACH * NpcReactions.BYSTANDER_REACH
	var walkers := life.population.walkers
	for a in walkers.agents:
		if not a.active or a.id == victim or life.downed.has(a.id) or is_minor(life.cast.walker(a.id)):
			continue
		var d := a.pos.distance_squared_to(at)
		if d < best_d and d > 0.25:
			best_d = d
			best = Vector3(a.pos.x, a.y, a.pos.y)
			best_id = a.id
			best_who = life.cast.walker(a.id)
	for p in life.population.people:
		if p.child or p.play or -1 - p.key == victim or life.downed_crowd.has(p.key):
			continue
		var d := p.pos.distance_squared_to(at)
		if d < best_d and d > 0.25:
			best_d = d
			best = Vector3(p.pos.x, 0.0, p.pos.y)
			best_id = -1 - p.key
			best_who = life.cast.crowd_person(p.look, false, false)
	if best == Vector3.INF:
		return false
	stats["shouts"] = int(stats["shouts"]) + 1
	_say(NpcReactions.SHOUT, WorldOrigin.to_scene(Vector2(best.x, best.z), best.y + 1.5), best_who, best_id)
	# A brave bystander steps in for the one struck (never for a victim already dead: they run).
	if may_step_in and lend_to.is_valid() and best_who != "" and NpcRules.intervenes(best_id, best_who, life.cast.entry(best_who), player_has_gun):
		if best_id >= 0:
			var a := life.population.walkers.agents[best_id]
			if not life.population.walkers.is_held(a):
				_lend(&"walker", best_id, best_who, Vector2(best.x, best.z), best.y, a.heading)
		else:
			_lend(&"crowd", best_id, best_who, Vector2(best.x, best.z), 0.0, 0.0)
	return true


## A voice through `npc_voice`, pitched for cast member `who` ("" unknown).
func _say(kind: String, at: Vector3, who: String, speaker: int) -> void:
	var pitch := 1.0
	if who != "" and life.cast != null:
		var e := life.cast.entry(who)
		pitch = NpcReactions.voice_pitch(str(e.get("sex", "")), str(e.get("age", "")), speaker)
	npc_voice.emit(kind, at, pitch, speaker)


func _honk_from_near(at: Vector2) -> void:
	var traffic := life.population.traffic
	var best: AgentSystem.Agent = null
	var best_d := StreetHits.HONK_REACH
	for a in traffic.agents:
		if not a.active or life.taken.has(a.id):
			continue
		var dist := a.pos.distance_to(at)
		if dist < best_d:
			best_d = dist
			best = a
	if best == null:
		return
	_honk_in = HONK_AFTER
	_honk_kind = VehicleCatalog.variant(traffic.kinds[best.kind].name).type.kind
	_honk_at = WorldOrigin.to_scene(best.pos, best.y)


## A walker lying in the road is where the AI sees them; up again, handed back there.
func _settle(d: Down) -> void:
	if d.phase == &"gone":
		# A body that has been cleared (G-1011, G-1160): a walker's agent comes back far off, out of
		# sight, as someone new; a crowd spot stays empty for good (`downed_crowd` keeps its key).
		if d.who == &"walker":
			life.population.walkers.let_go(life.population.walkers.agents[d.id], true, life.focus_world())
			life.downed.erase(d.id)
		d.phase = &"done"
		return
	if d.who == &"walker":
		var a := life.population.walkers.agents[d.id]
		if d.phase in [&"lying", &"rising", &"fading"] and not d.placed:
			d.placed = true
			life.population.walkers.move_agent(a, WorldOrigin.to_world(d.fig.global_position), d.heading)
		elif d.phase == &"walking":
			life.population.walkers.move_agent(a, WorldOrigin.to_world(d.fig.global_position), d.heading)
			life.population.walkers.let_go(a)
			life.downed.erase(d.id)
			d.phase = &"done"
	elif d.who == &"crowd" and d.phase == &"walking":
		life.downed_crowd.erase(d.id)
		d.phase = &"done"
	elif d.who == &"rider" and not d.agent_moved and d.shove == Vector3.ZERO and is_instance_valid(d.view):
		# The shoved vehicle came to rest: the AI's agent is put there (held), so letting it go later
		# carries on from where it lies, not from where it was hit.
		var f := -d.view.global_basis.z
		life.population.traffic.move_agent(life.population.traffic.agents[d.id], WorldOrigin.to_world(d.view.global_position), atan2(-f.x, -f.z))
		d.agent_moved = true
	if d.who == &"rider" and d.phase == &"walking" and (d.agent_moved or not is_instance_valid(d.view)) and _back(d):
		if is_instance_valid(d.view):
			d.view.model.set_roll(0.0)
			d.view.set_solid(true)
			life.taken.erase(d.id)
			life.population.traffic.let_go(life.population.traffic.agents[d.id])
		d.phase = &"done"


func _back(d: Down) -> bool:
	if d.fig == null:
		return true
	var gap := Vector2(d.back_to.x - d.fig.global_position.x, d.back_to.z - d.fig.global_position.z).length()
	return gap < 0.3 or d.t > WALK_BACK_MAX


func _physics_process(dt: float) -> void:
	if _honk_in >= 0.0:
		_honk_in -= dt
		if _honk_in < 0.0:
			honk.emit(_honk_kind, _honk_at)
	if _downs.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	for d in _downs:
		_animate(d, dt)
		# A body that has settled is held as it lies (no skeleton cost, G-1011).
		if d.fig != null and not (d.dead and d.phase in [&"lying", &"fading"] and d.t > NpcRules.BODY_SETTLE):
			d.fig.advance(dt, d.fig.global_position.distance_to(cam.global_position) if cam != null else 0.0, true)


func _animate(d: Down, dt: float) -> void:
	d.t += dt
	if d.shove != Vector3.ZERO:
		_slide_vehicle(d, dt)
	var fig := d.fig
	if fig != null and d.phase in [&"flying", &"sliding", &"lying", &"rising"]:
		_keep_clear(d)
	match d.phase:
		&"flying":
			d.velocity.y -= GRAVITY * dt
			var p := _blocked(d, fig.global_position, fig.global_position + d.velocity * dt)
			if p.y <= d.ground and d.velocity.y < 0.0:
				p.y = d.ground
				d.velocity.y = 0.0
				fig.play_landed()
				d.phase = &"sliding"
			fig.global_position = p
		&"sliding":
			var flat := Vector2(d.velocity.x, d.velocity.z)
			var speed := maxf(0.0, flat.length() - SCRAPE * dt)
			flat = flat.normalized() * speed if speed > 0.0 else Vector2.ZERO
			d.velocity = Vector3(flat.x, 0.0, flat.y)
			var to := _blocked(d, fig.global_position, fig.global_position + d.velocity * dt)
			to.y = d.ground
			fig.global_position = to
			if speed <= 0.0:
				d.phase = &"lying"
				d.t = 0.0
		&"lying":
			if d.dead:
				# A body (G-1011, G-1160): lies still for as long as the player is near; cleared only
				# once the player is further than `NpcRules.BODY_GONE_BEYOND` (nobody sees it go).
				if fig == null or WorldOrigin.to_world(fig.global_position).distance_to(life.focus_world()) > NpcRules.BODY_GONE_BEYOND:
					d.phase = &"fading"
					d.t = 0.0
			elif d.t >= (StreetHits.RIDER_LIE if d.who == &"rider" else d.lie):
				d.t = 0.0
				if fig == null:
					d.phase = &"walking"
				else:
					fig.play_getup()
					d.phase = &"rising"
		&"rising":
			if fig.knockdown_state() == &"" or d.t > Knockdown.GETUP_TIME + 0.5:
				d.t = 0.0
				d.phase = &"walking"
				# Up again, hurt: they limp and stoop (G-963).
				fig.injury = 0.7
				if d.who == &"rider":
					fig.play(&"walk", WALK_BACK_SPEED)
		&"fading":
			if fig != null:
				fig.set_fade(1.0 - d.t / NpcRules.BODY_FADE)
			if d.t >= NpcRules.BODY_FADE:
				d.phase = &"gone"
		&"walking":
			if d.who == &"rider" and fig != null and not _back(d):
				if is_instance_valid(d.view):
					d.back_to = _beside_seat(d.view, d.ground)
				var to := d.back_to - fig.global_position
				to.y = 0.0
				var step := minf(to.length(), WALK_BACK_SPEED * dt)
				fig.global_transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), fig.global_position + to.normalized() * step)


## The body's move from `from` to `to` stopped by walls, poles and vehicles (a ray at the waist),
## and the ground under it followed (kerbs, pavements). Only for people in motion: one or two
## rays a frame each, for the second or two they slide.
func _blocked(d: Down, from: Vector3, to: Vector3) -> Vector3:
	var space := life.get_world_3d().direct_space_state
	var waist := Vector3(0, 0.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from + waist, to + waist, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
	if d.view != null and is_instance_valid(d.view):
		q.exclude = [d.view.get_rid()]
	var hit := space.intersect_ray(q)
	var out := to
	if not hit.is_empty():
		var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
		var at := (hit["position"] as Vector3) - waist - flat.normalized() * 0.3
		out = Vector3(at.x, to.y, at.z)
		d.velocity = Vector3(0.0, minf(0.0, d.velocity.y), 0.0)
	var down := PhysicsRayQueryParameters3D.create(out + Vector3(0, 1.0, 0), out + Vector3(0, -1.5, 0), PhysicsLayers.WORLD)
	var ground := space.intersect_ray(down)
	if not ground.is_empty():
		d.ground = (ground["position"] as Vector3).y
	return out


## Where a rider stands to get back on: beside the seat, clear of the vehicle's side (scene).
func _beside_seat(view: TrafficVehicleView, ground: float) -> Vector3:
	var seat := view.driver_transform()
	var p := Vector3(seat.origin.x, ground, seat.origin.z) + view.global_basis.x * (view.variant.type.spec.half_extents.x + 0.5)
	return p


## The knocked-over vehicle slides on its side away from the hit (G-750): it scrapes to a stop,
## walls stop it, and it is pushed out of the player's vehicle rather than ridden over.
func _slide_vehicle(d: Down, dt: float) -> void:
	var view := d.view
	if view == null or not is_instance_valid(view):
		d.shove = Vector3.ZERO
		return
	var flat := Vector2(d.shove.x, d.shove.z)
	var speed := maxf(0.0, flat.length() - SHOVE_SCRAPE * dt)
	flat = flat.normalized() * speed if speed > 0.0 else Vector2.ZERO
	var from := view.global_position
	var to := from + Vector3(flat.x, 0.0, flat.y) * dt
	var space := life.get_world_3d().direct_space_state
	var lift := Vector3(0, 0.4, 0)
	var q := PhysicsRayQueryParameters3D.create(from + lift, to + lift + Vector3(flat.x, 0.0, flat.y).normalized() * 0.4, PhysicsLayers.WORLD)
	q.exclude = [view.get_rid()]
	if speed > 0.0 and not space.intersect_ray(q).is_empty():
		to = from
		flat = Vector2.ZERO
	var half := view.variant.type.spec.half_extents
	var p := _out_of_vehicles(Vector2(to.x, to.z), maxf(half.x, half.z * 0.5), view)
	to = Vector3(p.x, to.y, p.y)
	view.global_position = to
	d.shove = Vector3(flat.x, 0.0, flat.y)
	if d.shove == Vector3.ZERO and d.nudges < MAX_NUDGES and _overlaps_vehicle(Vector2(to.x, to.z), maxf(half.x, half.z * 0.5), view):
		# Came to rest against a vehicle: nudged out over the next frames (never for ever: wedged
		# between two, it stays where it is and is solid again once they have gone).
		d.nudges += 1
		d.shove = Vector3(0.001, 0.0, 0.0)


## A person down kept out of every vehicle's footprint; pushed by a moving vehicle, they are
## carried along with it and off to the side (never ridden inside the body).
func _keep_clear(d: Down) -> void:
	var fig := d.fig
	var at := fig.global_position
	var p := Vector2(at.x, at.z)
	var out := _out_of_vehicles(p, BODY_RADIUS, d.view, d)
	if out == p:
		return
	fig.global_position = Vector3(out.x, at.y, out.y)
	stats["kept_clear"] = int(stats["kept_clear"]) + 1


## `p` (scene x, z) pushed out of the footprints of the vehicles near it (the driven one, parked
## ones, traffic), `radius` clear; `skip` is left out (a rider's own vehicle). With `d`, a body
## pushed by a moving vehicle takes on its speed (and goes on sliding).
func _out_of_vehicles(p: Vector2, radius: float, skip: Node3D, d: Down = null) -> Vector2:
	var out := p
	for body in _vehicles_near(p):
		if body == skip:
			continue
		var box := _footprint(body)
		var moved := StreetHits.out_of_box(box[0] as Vector2, box[1] as Vector2, box[2] as Vector2, out, radius)
		if moved == out:
			continue
		if d != null:
			var vel := Vector2.ZERO
			var rb := body as RigidBody3D
			if rb != null:
				vel = Vector2(rb.linear_velocity.x, rb.linear_velocity.z)
			if vel.length() > 0.5:
				var push := (moved - out).normalized()
				var flat := Vector2(d.velocity.x, d.velocity.z)
				# At least the vehicle's own speed, plus a step off to the side it was pushed.
				if flat.dot(vel.normalized()) < vel.length():
					flat = vel + push * 1.5
				d.velocity = Vector3(flat.x, d.velocity.y, flat.y)
				if d.phase == &"lying":
					d.phase = &"sliding"
		out = moved
	return out


func _overlaps_vehicle(p: Vector2, radius: float, skip: Node3D) -> bool:
	for body in _vehicles_near(p):
		if body == skip:
			continue
		var box := _footprint(body)
		if StreetHits.out_of_box(box[0] as Vector2, box[1] as Vector2, box[2] as Vector2, p, radius) != p:
			return true
	return false


## The drivable vehicles (driven, parked) and the shown traffic near `p` (scene x, z).
func _vehicles_near(p: Vector2) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var reach2 := CLEAR_REACH * CLEAR_REACH
	for node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		var v := node as Vehicle
		if v != null and v.is_inside_tree() and Vector2(v.global_position.x, v.global_position.z).distance_squared_to(p) < reach2:
			out.append(v)
	for view in life.views:
		if view != null and view.visible and Vector2(view.global_position.x, view.global_position.z).distance_squared_to(p) < reach2:
			out.append(view)
	return out


## [centre, unit forward, half width and half length] of a vehicle's chassis boxes on the ground.
func _footprint(body: Node3D) -> Array:
	var spec: VehicleSpec = null
	var v := body as Vehicle
	if v != null:
		spec = v.type.spec
	else:
		spec = (body as TrafficVehicleView).variant.type.spec
	var e := spec.extent()
	var xf := body.global_transform
	var c := xf * e.get_center()
	var f := -xf.basis.z
	return [Vector2(c.x, c.z), Vector2(f.x, f.z).normalized(), Vector2(e.size.x, e.size.z) * 0.5]


func _take_fig(who: String) -> PersonView:
	if who == "" or is_minor(who):
		return null
	var list: Array = _spare.get(who, [])
	var fig: PersonView = list.pop_back() if not list.is_empty() else life.pool.make_view(who)
	if fig == null:
		return null
	if fig.get_parent() == null:
		life.pool.add_child(fig)
	fig.reset_body()
	fig.visible = true
	fig.rotation = Vector3.ZERO
	fig.injury = 0.0
	return fig


func _release(d: Down) -> void:
	if d.fig == null:
		return
	d.fig.reset_body()
	d.fig.visible = false
	if not _spare.has(d.fig.person_id):
		_spare[d.fig.person_id] = []
	_spare[d.fig.person_id].append(d.fig)
	d.fig = null
