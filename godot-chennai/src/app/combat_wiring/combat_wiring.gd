class_name CombatWiring
extends Node
## Combat, weapons, gangs, the wanted level and the police in the running game (phase 5,
## G-410…G-429; the Three.js `Game.fight`, `knockedOut`, `arrested`, `storyPolice`). Composition
## glue only: the rules are `src/combat/` (`Combat`, `Arsenal`, `WeaponPickups`, `Gangs`, `Wanted`,
## `PoliceFleet`, `Strikes`, `FightSafety`); this node feeds them the player's real state each fixed
## step and turns their events into figures (`Fighters`), effects (`CombatFx`), the HUD
## (`CombatHud`), sound cues, camera shake and the missions' `cleared`, `wanted` and `down`.
##
## - **Enemies exist only while their objective is current** (a stage's defeat group, a reach
##   objective's hostiles), plus gang crews on their corners near the player (`ArmsWiring`) and
##   police officers on foot (`PoliceWiring`). A city job or a story holds stage fights back.
## - **Nothing fights on ground that is not loaded** (brief §7: an enemy charging through a wall
##   not yet built was sealed in it): enemies hold still and no group is placed until the chunks
##   round the player are in (`CityWorld.world_ready_around`).
## - **HIT** starts a punch or bat swing; the blow lands at the end of its wind-up (`SwingClock`),
##   when the figure's strike is drawn landing. **FIRE** shoots while held. Blows turn the player to
##   the locked enemy (`Melee.choose_lock`), so a thumb on HIT is enough on a phone.
## - **Knocked out**: a ₹100 hospital bill, the stage starts again, back at the start. **Busted**:
##   the fine, every weapon taken, let go outside the nearest police station.
## - **Children are never in a fight** (`FightSafety`): only adults are civilians the rules may hit,
##   and the crowd's children are kept out of the ring round any fight (`CityLife.fight_points`).
## - **Thread safety**: walkers are read only in `CityLife.between_steps`; blows on them are queued
##   to `StreetReactions`, which applies them there.
## - **Death, reinforcements and fighting back (G-1010 to G-1016)**: the dead stay down as bodies
##   (`Fighters`), drop their gun as a pickup (`DroppedWeapons`), the police keep coming
##   (`PoliceWiring`, `PoliceResponse`), civilians who fight back are lent to the fight
##   (`CivilianDefenders`), gunfire scatters the street and killings are reported as seen.

signal knocked_out(bill: int)
signal busted(fine: int, stars: int)

const HOSPITAL_BILL := 100
## Chest height for the rules' rays, metres above the ground.
const CHEST := 1.2
## Civilians the rules may hit: walkers and crowd adults this near the player.
const CIVILIAN_REACH := 6.0
## A bystander this close sees a vehicle theft (metres; an estimate, no line-of-sight test).
const WITNESS_REACH := 15.0
## People the player can strike are within this height of the player's feet (metres): not the
## platform above a player in the street, nor the street below a platform.
const LEVEL_REACH := 1.6
## Who owns a civilian the rules may hit (`civilianHit`'s source): the street life or the railway.
const STREET_SOURCE := "street"
const RAIL_SOURCE := "rail"
## Speaker ids for the voices (`Sound.npc_react`): fighters from FIGHTER_SPEAKER + id, the witness.
const FIGHTER_SPEAKER := 3_000_000
const WITNESS_SPEAKER := 2_999_999
## Hit-stop on a landed blow: physics frames the struck enemies hold still (game-feel: a few).
const HIT_STOP_FRAMES := 3
const HEAVY_HIT_STOP_FRAMES := 5
## The chain's finisher and a parried blow hold the struck a little longer (G-950, G-951).
const FINISHER_HIT_STOP_FRAMES := 6
const PARRY_HIT_STOP_FRAMES := 4
## Camera trauma: a punch, kick, bat, a blow taken, a bullet taken, or a blocked blow; the finisher
## and a parry (game-feel: shake kept small, the finisher the strongest the player deals).
const TRAUMA := {"punch": 0.25, "bat": 0.4, "front_kick": 0.36, "low_kick": 0.24, "taken": 0.45, "taken_bat": 0.6, "shot": 0.2, "blocked": 0.16, "finisher": 0.42, "parried": 0.2}
## A manual lock (the switch, G-951) is kept this long before the automatic choice takes over again.
const MANUAL_LOCK_FOR := 4.0
## The player faces the locked enemy while walking (strafing, G-951) within this distance, metres.
const STRAFE_REACH := 6.0
## The player's look of injury (`HumanFigure.injury`) starts below this share of health and is
## full at INJURED_FULL.
const INJURED_FROM := 0.5
const INJURED_FULL := 0.1

var world: CityWorld = null
var rig: PlayerRig = null
var driving: Driving = null
var life: CityLife = null
var layer: MissionsLayer = null
var street_reactions: StreetReactions = null
var railway: Railway = null
## () -> Array: vehicle kinds another layer's job lets the player take (a side job's bus, G-618).
var allowed_kinds_extra: Callable = Callable()
var content: GameContent
var combat: Combat
var arms: ArmsWiring
var fighters: Fighters
var police: PoliceWiring
var hud: CombatHud
## The player's guns: aim, lock-on, the shot from the muzzle and its effects (G-1031).
var gunplay: GunPlay
## Weapons the dead dropped (G-1014) and civilians fighting back (G-1015).
var dropped: DroppedWeapons
var defenders: CivilianDefenders
var puffs: HitPuffs = null
var swing := SwingClock.new()
## Enemy groups beaten during the current stage (the missions' `cleared`).
var cleared: Dictionary = {}
var active := true
## False: no figures or car models (fast scene tests of the rules in play).
var load_models := true
## Main-thread cost of the fixed step, µs: last, max, total, steps (the 2.5 ms budget).
var stats: Dictionary = {"usec": 0, "usec_max": 0, "usec_total": 0, "steps": 0}
var _civilians: Array[Dictionary] = []
## Bystanders within `WITNESS_REACH` of the player, taken between AI steps (world metres).
var _witnesses := PackedVector2Array()
var _minors: Dictionary = {}
var _shots := PackedVector3Array()
var _shown := ""
var _hitstop := 0
var _down_now := false
var _respawn_pending := Vector3.INF
var _lock := -1
var _last_objective: MissionData.Objective = null
var _space: PhysicsDirectSpaceState3D = null
## The player's HIT chain (G-950): which blow each swing throws; the rules land the same move.
var chain := ComboChain.new()
## The swing winding up: its move and whether it finishes the chain.
var _swing_move := ""
var _swing_finisher := false
var _counter_ready := 0.0
var _blocking := false
## Seconds BLOCK has been held (the timed block, G-951).
var _block_for := 99.0
var _dodge_side := 1.0
## Seconds the manually switched lock is kept (G-951).
var _manual_lock_for := 0.0
var _carrying := false
var _obstacles_hooked := false
const SAMPLES := 300
var _samples := PackedInt32Array()
var _sample_at := 0
var _runner: MissionRunner = null


## The session makes a new runner when it reloads (NEW GAME, a test's save): follow it.
func _watch_runner() -> void:
	var r := layer.session.runner
	if r == _runner:
		return
	_runner = r
	r.stage_completed.connect(_on_stage_completed)


static func make(city: CityWorld, player: PlayerRig, drive: Driving, missions: MissionsLayer, streets: CityLife = null, save_path: String = ArmsWiring.DEFAULT_SAVE) -> CombatWiring:
	var w := CombatWiring.new()
	w.name = "CombatWiring"
	w.world = city
	w.rig = player
	w.driving = drive
	w.layer = missions
	w.life = streets
	w.content = missions.session.content
	w.combat = Combat.new(w._combat_world(), SeededRandom.new(4091))
	w.arms = ArmsWiring.make(w.combat, w.content, save_path)
	w.police = PoliceWiring.make(w.combat)
	w.fighters = Fighters.make(w.combat, streets.pool if streets != null else null)
	w.hud = CombatHud.make()
	w.gunplay = GunPlay.make(player, w.combat, w.fighters)
	w.dropped = DroppedWeapons.make(w.combat)
	w.defenders = CivilianDefenders.make(w.combat, w.fighters)
	# After the player, Driving (-10) and the rig, before the missions (10) read `cleared`.
	w.process_physics_priority = 5
	w.process_mode = Node.PROCESS_MODE_PAUSABLE
	return w


## Loading work (awaited): the fighters' people and the police cars, the HUD row, the hooks into
## the missions, the street reactions and the carjacking. "" or the error.
func prepare(reactions: StreetReactions = null, carjacking: Carjacking = null) -> String:
	var holder: Node = world if world != null else get_parent()
	fighters.load_models = load_models
	police.load_models = load_models
	holder.add_child(fighters)
	holder.add_child(arms)
	holder.add_child(police)
	dropped.load_models = load_models
	holder.add_child(dropped)
	defenders.report_seen = func(crime: String, seen: bool) -> void: police.report(crime, seen)
	dropped.picked.connect(func(weapon: String, added: int) -> void:
		arms.save()
		Sound.cue("select")
		var spec := Weapons.spec(weapon)
		layer.hud.toast(Tr.t("toast.picked_up", [str(spec["name"])]), Tr.t("toast.picked_rounds", [added, combat.arsenal.ammo_of(weapon)]) if Weapons.is_gun(weapon) else Tr.t("toast.picked_melee"), 2.5))
	var err := await fighters.prepare()
	if err != "":
		return err
	police.prepare()
	police.graph_source = _graph
	# The police see past vehicles (the player's own box would block every ray to them).
	police.line_clear = func(a: Vector2, b: Vector2) -> bool: return _line_clear_2d(a, b, PhysicsLayers.WORLD)
	police.stations = _stations()
	police.bystanders_see = func(at: Vector2) -> bool:
		for w in _witnesses:
			if w.distance_squared_to(at) < WITNESS_REACH * WITNESS_REACH:
				return true
		return false
	police.busted.connect(_on_busted)
	if world != null:
		fighters.ground_y = func(x: float, z: float) -> float: return world.drawn_ground_y(WorldOrigin.to_scene_xz(x, z, 0.0))
	else:
		fighters.ground_y = func(_x: float, _z: float) -> float: return 0.0
	if load_models:
		puffs = HitPuffs.new()
		holder.add_child(puffs)
	gunplay.puffs = puffs
	gunplay.line_clear = func(a: Vector2, b: Vector2) -> bool: return _line_clear_2d(a, b)
	gunplay.fx = GunFx.new()
	holder.add_child(gunplay.fx)
	hud.attach(layer.hud)
	layer.combat_status = _fill_status
	layer.board_refusal = func() -> String: return police.job_refusal(layer.session.jobs.job() != null)
	_watch_runner()
	layer.session.heat_raised.connect(func(stars: int) -> void: police.set_stars(mini(Wanted.MAX_STARS, police.wanted.stars + stars)))
	arms.notice.connect(func(t: String, d: String, s: float) -> void: layer.hud.toast(t, d, s))
	# G-917: a gun taken from a police station's rack is seen by the station itself.
	arms.crime_committed.connect(func(crime: String) -> void:
		police.report(crime, true)
		layer.hud.toast(Tr.t("toast.armoury_theft"), Tr.t("toast.armoury_theft_detail"), 3.0))
	street_reactions = reactions
	if reactions != null:
		reactions.wanted = police.wanted
		reactions.report_crime = func(crime: String) -> void: police.report(crime)
		# Witnesses call the police (G-1015): a killing a bystander saw counts as seen.
		reactions.report_seen = func(crime: String, seen: bool) -> void: police.report(crime, seen)
		reactions.lend_to = defenders.lend
		defenders.street = reactions
	if carjacking != null:
		carjacking.wanted = police.wanted
		# G-720: a theft reaches the police only when they see it or a witness reports it.
		carjacking.report_theft = police.report_theft
		# The pulled driver's struggle (holds the wheel, fights back): HIT taps count.
		carjacking.consume_hit = func() -> bool: return rig.controls.consume_hit() or Input.is_action_just_pressed(&"player_hit")
	police.witness_shouted.connect(func(_crime: String, at: Vector2, seconds: float) -> void:
		# The witness is heard (G-884): a shout from where they stand.
		_voice(NpcReactions.SHOUT, at, "", WITNESS_SPEAKER)
		layer.hud.toast(Tr.t("toast.witness"), Tr.t("toast.witness_detail", [int(seconds), int(Wanted.WITNESS_ESCAPE)]), 4.0))
	if life != null:
		life.between_steps.connect(_between_steps)
		if life.cast != null:
			for e in life.cast.entries:
				if CastPicker.is_minor(e):
					_minors[str(e["id"])] = true
	return ""


func wanted() -> Wanted:
	return police.wanted


# --- What the rules ask of the world ---------------------------------------------------------

func _combat_world() -> CombatWorld:
	return CombatWorld.make(
		func(ax: float, az: float, bx: float, bz: float) -> bool: return _line_clear_2d(Vector2(ax, az), Vector2(bx, bz)),
		func(x: float, z: float, dx: float, dz: float, m: float) -> Variant:
			var hit: Variant = _ray(Vector2(x, z) + Vector2(dx, dz) * 0.6, Vector2(dx, dz), m)
			return null if hit == null else float(hit) + 0.6,
		func(x: float, z: float, dx: float, dz: float, m: float) -> Variant: return _ray(Vector2(x, z), Vector2(dx, dz), m))


## Distance along a horizontal ray at chest height to the first building, tree or vehicle, or null.
func _ray(from: Vector2, dir: Vector2, length: float, mask: int = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES) -> Variant:
	if _space == null or length <= 0.0:
		return null
	var a := WorldOrigin.to_scene_xz(from.x, from.y, CHEST)
	var b := WorldOrigin.to_scene_xz(from.x + dir.x * length, from.y + dir.y * length, CHEST)
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	var hit := _space.intersect_ray(q)
	if hit.is_empty():
		return null
	return a.distance_to(hit["position"] as Vector3)


func _line_clear_2d(a: Vector2, b: Vector2, mask: int = PhysicsLayers.WORLD | PhysicsLayers.VEHICLES) -> bool:
	var d := a.distance_to(b)
	if d < 1.4:
		return true
	var dir := (b - a) / d
	return _ray(a + dir * 0.6, dir, d - 1.2, mask) == null


func _graph() -> RoadGraph:
	return _graph_cache


var _graph_cache: RoadGraph = null


func _stations() -> PackedVector2Array:
	var out := PackedVector2Array()
	if world == null or world.source == null:
		return out
	var index: WorldIndex = world.source.index_at(WorldOrigin.to_world(rig.body.global_position))
	if index != null:
		for p in index.pois:
			if p.kind == &"police":
				out.append(p.position)
	return out


## Between the AI's steps (the only time walkers may be read): the adults near the player and the
## drive graph for the police.
func _between_steps(_dt: float) -> void:
	if life.population == null:
		return
	if life.population.area != null:
		_graph_cache = life.population.area.drive
	_civilians.clear()
	_witnesses.clear()
	var at := _player_at()
	var r2 := CIVILIAN_REACH * CIVILIAN_REACH
	var w2 := WITNESS_REACH * WITNESS_REACH
	# The player's feet (world height): only people at this level can be struck.
	var feet := rig.body.global_position.y
	var walkers := life.population.walkers
	for a in walkers.agents:
		if a.active and a.pos.distance_squared_to(at) < w2 and not life.downed.has(a.id):
			_witnesses.append(a.pos)
		if a.active and a.pos.distance_squared_to(at) < r2 and not life.downed.has(a.id) and absf(a.y - feet) <= LEVEL_REACH:
			_civilians.append({"id": a.id, "x": a.pos.x, "z": a.pos.y, "person": life.cast.walker(a.id), "source": STREET_SOURCE})
	for p in life.population.people:
		if p.pos.distance_squared_to(at) < w2 and not life.downed_crowd.has(p.key):
			_witnesses.append(p.pos)
		if p.child or p.play or p.pos.distance_squared_to(at) > r2 or life.downed_crowd.has(p.key):
			continue
		_civilians.append({"id": -1 - p.key, "x": p.pos.x, "z": p.pos.y, "person": life.cast.crowd_person(p.look, p.child, p.play), "source": STREET_SOURCE})
	if railway != null:
		# Platform passengers (G-884): tagged so their blows go to the railway (street crowd ids are
		# negative too and once fell in the railway's id range: no crowd adult could be struck),
		# and only those at the player's own level (not the platform above a player in the street).
		for rc in railway.crowd_targets(at, WITNESS_REACH):
			var wp := Vector2(float(rc["x"]), float(rc["z"]))
			_witnesses.append(wp)
			if wp.distance_squared_to(at) <= r2 and absf(float(rc["y"]) - feet) <= LEVEL_REACH:
				_civilians.append({"id": int(rc["id"]), "x": wp.x, "z": wp.y, "person": str(rc["person"]), "source": RAIL_SOURCE})
	_civilians = FightSafety.adults_only(_civilians, _minors)


# --- The fixed step -----------------------------------------------------------------------

func _player_at() -> Vector2:
	var v := _vehicle()
	return WorldOrigin.to_world(v.global_position if v != null else rig.body.global_position)


func _vehicle() -> Vehicle:
	if driving == null or driving.mode() != &"driving":
		return null
	return driving.vehicle


func _on_foot() -> bool:
	return driving == null or driving.mode() == &"foot"


func _fill_status(p: MissionData.PlayerStatus) -> void:
	p.cleared = cleared
	p.wanted = police.wanted.stars
	p.down = p.down or _down_now


func _physics_process(dt: float) -> void:
	if not active or rig == null or layer == null or layer.held:
		return
	var t0 := Time.get_ticks_usec()
	_space = rig.body.get_world_3d().direct_space_state
	_down_now = false
	if _respawn_pending != Vector3.INF and _on_foot():
		rig.place(WorldOrigin.to_scene_xz(_respawn_pending.x, _respawn_pending.y, 0.05), _respawn_pending.z)
		_respawn_pending = Vector3.INF
	var at := _player_at()
	var on_foot := _on_foot()
	var v := _vehicle()
	_watch_runner()
	var session := layer.session
	var objective := session.objective() if session.jobs.job() == null and session.stories.story() == null else null
	_story_police(objective)
	var group := ""
	var marker := {}
	if objective != null:
		if objective.type == "defeat":
			group = objective.group
		elif objective.type == "reach" and objective.hostiles != "":
			group = objective.hostiles
		if objective.type in ["reach", "defeat"]:
			marker = {"x": objective.x, "z": objective.z}
	var ground := world == null or world.world_ready_around(at)
	var keep: Array = []
	if ground:
		keep.append_array(arms.step(dt, at, on_foot, marker))
	else:
		keep.append_array(arms.out.keys())
	if group != "":
		keep.append(group)
	keep.append_array(police.groups())
	keep.append_array(defenders.groups())
	_hook_railway()
	combat.keep_only(keep)
	if group != "" and ground and not cleared.has(group) and combat.remaining(group) == 0 and content.enemies.has(group):
		var spots: Array = content.enemies[group]
		combat.spawn_group(group, spots)
		var armed := 0
		for s: EnemySpot in spots:
			if s.armed:
				armed += 1
		if armed > 0:
			combat.ammo = maxi(combat.ammo, armed * 8 + 8)

	var state := Combat.PlayerState.make(at.x, at.y, rig.body.yaw)
	state.in_vehicle = not on_foot
	state.shielded = driving != null and driving.shielded()
	state.speed = absf(v.forward_speed()) if v != null else rig.body.speed
	state.armed = on_foot and arms.armed()
	var events: Array[Dictionary] = []
	var reads := rig.reads_devices
	if (rig.controls.consume_weapon() or (reads and Input.is_action_just_pressed(&"player_weapon"))) and on_foot and combat.arsenal.guns().size() > 1:
		arms.switch_weapon()
	var hit := rig.controls.consume_hit() or (reads and Input.is_action_just_pressed(&"player_hit"))
	var kick := on_foot and reads and Input.is_action_just_pressed(&"player_kick")
	var block := on_foot and reads and Input.is_action_pressed(&"player_block")
	var dodge := on_foot and reads and Input.is_action_just_pressed(&"player_dodge")
	var switch_lock := on_foot and reads and Input.is_action_just_pressed(&"player_lock_switch")
	var fire := rig.controls.fire_held or (reads and Input.is_action_pressed(&"player_fire"))
	_block_for = (_block_for + dt if _blocking else 0.0) if block else 99.0
	state.blocking = block
	state.block_for = _block_for
	if block != _blocking:
		_blocking = block
		CombatFx.block(rig.body.figure, block)
		if block and swing.kind() != "":
			CombatFx.cancel(rig.body.figure)
		swing.cancel()
	# A swing or kick started earlier lands now, where the player faces.
	var landed := ""
	chain.advance(dt)
	_counter_ready = maxf(0.0, _counter_ready - dt)
	_manual_lock_for = maxf(0.0, _manual_lock_for - dt)
	if switch_lock:
		_switch_lock(at)
	if not on_foot:
		if swing.kind() != "":
			CombatFx.cancel(rig.body.figure)
		swing.cancel()
		if _blocking:
			_blocking = false
			CombatFx.block(rig.body.figure, false)
	else:
		landed = swing.step(dt)
	if landed != "":
		_land_blow(landed, state, events, at)
	if dodge and combat.dodge():
		_dodge()
	# HIT and KICK are kept a moment while a blow is still under way (G-950): the next one starts
	# as soon as the fists are ready, so a quick thumb strings the chain together.
	if on_foot and not block and (hit or kick):
		swing.press("kick" if kick else "hit")
	if on_foot and not block and swing.pending() != "" and swing.kind() == "":
		var melee_id := str(combat.arsenal.melee()["id"])
		var probe := "bat" if swing.pending() == "hit" and melee_id == "bat" else "punch"
		if combat.arsenal.melee_ready_in() <= Strikes.windup(probe):
			_face_target(at)
			state.heading = rig.body.yaw
			_begin_swing(swing.pending(), melee_id, state)
	# FIRE (G-1031): the gun aims at the crosshair or the locked enemy and the shot leaves the muzzle
	# once the gun is up and the body faces the aim (`GunPlay`; it draws the tracer, flash and puffs).
	var shot := gunplay.step(dt, at, on_foot and not block, fire and not block, state, events, _civilians, _lock)
	if bool(shot["fired"]):
		Sound.cue("shot")
		_shots.append(Vector3(at.x, at.y, 0.0))
		police.gunfire(at, Vector2(float(shot["to_x"]), float(shot["to_z"])))
		if railway != null:
			railway.disturb_near(at, 24.0)
	_strafe_and_injury(at, on_foot)
	gunplay.after_strafe()
	# Hit-stop: the struck hold still a few frames; otherwise the enemies take their turn.
	if _hitstop > 0:
		_hitstop -= 1
	elif ground:
		events.append_array(combat.update(dt, state))
	_handle(events, at)
	police.step(dt, _police_view(at, state.speed, v, on_foot))
	defenders.step(dt, at)
	dropped.step(dt, at, on_foot)
	var gun_in_hand := state.armed and Weapons.is_gun(str(combat.arsenal.gun()["id"])) and combat.arsenal.ammo_of(str(combat.arsenal.gun()["id"])) > 0 and arms.shown(false) != "bat"
	if street_reactions != null:
		street_reactions.player_has_gun = gun_in_hand
	if railway != null:
		railway.player_has_gun = gun_in_hand
	arms.handle(events)
	fighters.after_step(dt)
	_age_shots(dt)
	if life != null:
		life.fight_points = FightSafety.fight_points(combat, _shots)
	var spent := Time.get_ticks_usec() - t0
	stats["usec"] = spent
	stats["usec_max"] = maxi(int(stats["usec_max"]), spent)
	stats["usec_total"] = int(stats["usec_total"]) + spent
	stats["steps"] = int(stats["steps"]) + 1
	if _samples.size() < SAMPLES:
		_samples.append(spent)
	else:
		_samples[_sample_at] = spent
		_sample_at = (_sample_at + 1) % SAMPLES


## The step's cost over the last SAMPLES steps, µs: {median, p95, max} (a single spike from a busy
## machine does not hide what the step usually costs).
func cost_summary() -> Dictionary:
	var sorted := Array(_samples)
	sorted.sort()
	if sorted.is_empty():
		return {"median": 0, "p95": 0, "max": 0}
	return {"median": sorted[sorted.size() / 2], "p95": sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))], "max": sorted[sorted.size() - 1]}


func reset_cost() -> void:
	_samples.clear()
	_sample_at = 0


func _age_shots(dt: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var s := _shots[i]
		s.z += dt
		if s.z > FightSafety.SHOT_MEMORY:
			_shots.remove_at(i)
		else:
			_shots[i] = s


## Start the swing for a waiting press (G-950): the chain's next blow (or a kick, or the bat), drawn
## on the figure; the rules land the same move when its wind-up ends.
func _begin_swing(input: String, melee_id: String, state: Combat.PlayerState) -> void:
	var move := ""
	var finisher := false
	if input == "kick":
		move = chain.next_kick()
	elif melee_id == "bat":
		move = "bat"
	else:
		var counter := _counter_ready > 0.0
		move = chain.next_hit(state.speed >= 4.0, counter)
		if counter:
			_counter_ready = 0.0
		finisher = chain.finisher
	var kind := move if move in ["front_kick", "low_kick", "bat"] else "punch"
	if not swing.begin(kind):
		return
	swing.consume()
	_swing_move = move
	_swing_finisher = finisher
	_lunge_toward_lock(_player_at())
	var fig := rig.body.figure
	if kind == "front_kick" or kind == "low_kick":
		CombatFx.kick(fig, StringName(kind), 0 if kind == "front_kick" else 1)
	else:
		var shown := _shown_move(move, fig)
		var side := 1 if shown in ["cross", "mix_cross", "mix_hook", "bat"] else 0
		CombatFx.strike(fig, StringName(shown), side)


## The clip name a chain move is drawn with on the player: the combat file's cross, hook and
## uppercut where the figure has them, else the poses' jab, cross and hook.
static func _shown_move(move: String, fig: HumanFigure) -> String:
	var has_clips := fig != null and fig.has_action(&"mix_cross")
	match move:
		"cross":
			return "mix_cross" if has_clips else "cross"
		"hook":
			return "mix_hook" if has_clips else "hook"
		"uppercut":
			return "uppercut" if fig != null and fig.has_action(&"uppercut") else "hook"
	return move


## The blow of the swing that just finished its wind-up meets whoever is in front.
func _land_blow(landed: String, state: Combat.PlayerState, events: Array[Dictionary], at: Vector2) -> void:
	var ev_before := events.size()
	var is_kick := landed in ["front_kick", "low_kick"]
	var got: Variant = combat.kick(state, landed, events, _civilians, _swing_finisher) if is_kick else combat.punch(state, events, _civilians, "" if _swing_move == "bat" else _swing_move)
	var civ_hit := _has_event_since(events, ev_before, "civilianHit")
	if got is Combat.Enemy:
		var e := got as Combat.Enemy
		var counter := _last_event_flag(events, ev_before, "enemyHit", "counter")
		var finisher := _last_event_flag(events, ev_before, "enemyHit", "finisher")
		var heavy := e.heavy_hit or landed in ["bat", "front_kick"] or _swing_move in ["hook", "uppercut"]
		_blow_lands(Vector2(e.x, e.z), at, "bat" if landed == "bat" else "punch", 1.6 if finisher else (1.45 if (heavy or counter) else 1.0))
		var trauma := float(TRAUMA["finisher"]) if finisher else float(TRAUMA.get(landed, TRAUMA["punch"])) * (1.3 if counter else 1.0)
		rig.camera.add_trauma(trauma)
		if heavy or counter or finisher:
			rig.camera.add_hit_punch(3.6 if (counter or finisher) else 2.4)
		_hitstop = FINISHER_HIT_STOP_FRAMES if finisher else (HEAVY_HIT_STOP_FRAMES if (heavy or counter) else HIT_STOP_FRAMES)
		Sound.cue("kick" if is_kick else "punch")
	elif civ_hit:
		_hitstop = HIT_STOP_FRAMES
		rig.camera.add_trauma(0.22)
		Sound.cue("kick" if is_kick else "punch")
	elif got == null:
		Sound.cue("whiff")


## A dodge the way the stick points (G-951): to either side, or back when the stick is pulled back;
## centred or forward, a slip to the other side from last time.
func _dodge() -> void:
	if swing.kind() != "":
		CombatFx.cancel(rig.body.figure)
	swing.cancel()
	var yaw := rig.body.yaw
	var dd := Melee.dodge_direction(_stick_local(), _dodge_side)
	_dodge_side = float(dd["side"])
	var local: Vector2 = dd["dir"]
	var right := Vector2(cos(yaw), -sin(yaw))
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var push := (right * local.x + forward * local.y).normalized() * 5.8
	rig.body.knock(Vector3(push.x, 0.0, push.y))
	CombatFx.dodge(rig.body.figure, _dodge_side, str(dd["kind"]) == "back")
	_counter_ready = float(Melee.COMBAT_FEEL["counter_window"])
	Sound.cue("dodge")


## The movement stick in the player's own frame (x right, y forward): touch, keyboard and pad alike
## (the rig's `input` is camera-relative).
func _stick_local() -> Vector2:
	var i := rig.body.input
	if i == null or i.move.length() < 0.05:
		return Vector2.ZERO
	var s := sin(i.camera_yaw)
	var c := cos(i.camera_yaw)
	var world := Vector2(i.move.x * c - i.move.y * s, -i.move.x * s - i.move.y * c)
	var yaw := rig.body.yaw
	return Vector2(world.dot(Vector2(cos(yaw), -sin(yaw))), world.dot(Vector2(-sin(yaw), -cos(yaw))))


func _lock_candidates() -> Array:
	var candidates: Array = []
	for e in combat.enemies:
		if e.health > 0.0 and e.floored <= 0.0 and not e.calm:
			candidates.append({"id": e.id, "x": e.x, "z": e.z})
	return candidates


## LOCK SWITCH (G-951): the next enemy round the player from the current lock, kept a while.
func _switch_lock(at: Vector2) -> void:
	var next := Melee.switch_lock(at.x, at.y, _lock_candidates(), _lock, 1, func(c: Dictionary) -> bool: return _line_clear_2d(at, Vector2(float(c["x"]), float(c["z"]))))
	if next < 0:
		return
	_lock = next
	_manual_lock_for = MANUAL_LOCK_FOR
	Sound.cue("select")
	var e := _enemy(_lock)
	if e != null:
		var d := Vector2(e.x, e.z) - at
		if d.length() > 0.1:
			rig.body.yaw = atan2(-d.x, -d.y)


func _enemy(id: int) -> Combat.Enemy:
	for e in combat.enemies:
		if e.id == id:
			return e
	return null


## The locked enemy still fighting near the player, or null.
func _live_lock(at: Vector2, reach: float) -> Combat.Enemy:
	var e: Combat.Enemy = _enemy(_lock) if _lock >= 0 else null
	if e == null or e.health <= 0.0 or e.calm or Vector2(e.x, e.z).distance_to(at) > reach:
		return null
	return e


## In a close fight the player faces the locked enemy while walking (strafing, G-951; running
## breaks away), the lock is marked, and a badly hurt player moves hurt (G-963's `injury`).
func _strafe_and_injury(at: Vector2, on_foot: bool) -> void:
	var lock: Combat.Enemy = _live_lock(at, STRAFE_REACH) if on_foot else null
	if lock == null and on_foot:
		# The nearest enemy already fighting becomes the lock when none is.
		var best_d := STRAFE_REACH
		for e in combat.enemies:
			if e.health > 0.0 and e.alerted and not e.calm and e.floored <= 0.0:
				var d := Vector2(e.x, e.z).distance_to(at)
				if d < best_d:
					best_d = d
					lock = e
		if lock != null and _manual_lock_for <= 0.0:
			_lock = lock.id
	fighters.mark_lock(lock.id if lock != null else -1)
	var i := rig.body.input
	var running := i != null and (i.run or i.move.length() > PlayerController.RUN_THRESHOLD)
	var face := NAN
	if lock != null and not running and lock.floored <= 0.0:
		var d := Vector2(lock.x, lock.z) - at
		if d.length() > 0.3:
			face = atan2(-d.x, -d.y)
	rig.body.face_yaw = face
	var fig := rig.body.figure
	if fig != null:
		var share := combat.health / Combat.PLAYER_MAX_HEALTH
		fig.injury = clampf((INJURED_FROM - share) / (INJURED_FROM - INJURED_FULL), 0.0, 1.0)


## Turn the player to the enemy their blows lock on to (the nearest in front, kept while near).
## Someone already in reach in front is hit as they are: the player is not turned. A lock chosen
## with the switch is kept while it lasts (G-951).
func _face_target(at: Vector2) -> void:
	var manual: Combat.Enemy = _live_lock(at, float(Melee.COMBAT_FEEL["lock_keep"])) if _manual_lock_for > 0.0 else null
	if manual != null:
		var md := Vector2(manual.x, manual.z) - at
		if md.length() > 0.1:
			rig.body.yaw = atan2(-md.x, -md.y)
		return
	var candidates: Array = []
	var reach := float(combat.arsenal.melee()["range"]) + 0.3
	for e in combat.enemies:
		if e.health > 0.0 and e.floored <= 0.0:
			candidates.append({"id": e.id, "x": e.x, "z": e.z})
			var d := Vector2(e.x, e.z) - at
			if d.length() < reach and RulesMath.angle_between(atan2(-d.x, -d.y), rig.body.yaw) < 0.6:
				_lock = e.id
				return
	_lock = Melee.choose_lock(at.x, at.y, rig.body.yaw, candidates, _lock, func(c: Dictionary) -> bool: return _line_clear_2d(at, Vector2(float(c["x"]), float(c["z"]))))
	if _lock < 0:
		return
	for c: Dictionary in candidates:
		if int(c["id"]) == _lock:
			var d := Vector2(float(c["x"]), float(c["z"])) - at
			if d.length() > 0.1:
				rig.body.yaw = atan2(-d.x, -d.y)
			return


## An enemy's shot drawn (G-1031): from the muzzle of the gun in their hand (they raise it at the
## player and it kicks), to the player's chest, or whizzing past when it missed.
func _enemy_shot_fx(ev: Dictionary) -> void:
	var fx := gunplay.fx
	if fx == null:
		return
	var from_x := float(ev["fromX"])
	var from_z := float(ev["fromZ"])
	var shooter: Combat.Enemy = null
	for e in combat.enemies:
		if e.x == from_x and e.z == from_z:
			shooter = e
			break
	var chest := (driving.vehicle.global_position if _vehicle() != null else rig.body.global_position) + Vector3(0.0, CHEST, 0.0)
	var view: PersonView = fighters.view_of(shooter) if shooter != null else null
	var muzzle := WeaponModels.muzzle(view) if view != null else Vector3.INF
	if muzzle == Vector3.INF:
		var y := float(fighters.ground_y.call(from_x, from_z)) if fighters.ground_y.is_valid() else rig.body.global_position.y
		var base := WorldOrigin.to_scene_xz(from_x, from_z, y + 1.35)
		muzzle = base + (Vector3(chest.x, base.y, chest.z) - base).normalized() * 0.5
	var to := chest
	if not bool(ev["hit"]):
		# A miss passes beside the player and on.
		var d := (chest - muzzle).normalized()
		var side := d.cross(Vector3.UP).normalized()
		to = chest + side * (0.6 if (Engine.get_physics_frames() % 2) == 0 else -0.6) + d * 6.0
	fx.tracer(muzzle, to)
	if view != null and WeaponModels.held(view) != &"":
		fx.flash(muzzle, WeaponModels.barrel(view), 1.0)
		view.aim_gun(chest - muzzle, 1.2)
		view.gun_kick()
	else:
		fx.flash(muzzle, (to - muzzle).normalized(), 0.8)


## A puff where a blow or bullet meets someone at `who`, struck from `from`.
func _blow_lands(who: Vector2, from: Vector2, by: String, boost: float = 1.0) -> void:
	var d := from - who
	var front := minf(0.3, d.length() * 0.5)
	var n := d.normalized() if d.length() > 0.01 else Vector2(0, 1)
	var height := {"punch": 1.3, "bat": 1.1, "shot": 1.15}
	var strength := {"punch": 1.0, "bat": 1.4, "shot": 0.6}
	var p := who + n * front
	CombatFx.puff(puffs, WorldOrigin.to_scene_xz(p.x, p.y, float(height.get(by, 1.25))), Vector3(n.x, 0.0, n.y), float(strength.get(by, 1.0)) * boost)


func _has_event_since(events: Array[Dictionary], from_idx: int, ev_type: String) -> bool:
	for i in range(from_idx, events.size()):
		if str(events[i].get("type", "")) == ev_type:
			return true
	return false


func _last_event_flag(events: Array[Dictionary], from_idx: int, ev_type: String, key: String) -> bool:
	for i in range(events.size() - 1, from_idx - 1, -1):
		if str(events[i].get("type", "")) == ev_type:
			return bool(events[i].get(key, false))
	return false


## Slight step-in toward a nearby locked enemy on strike/kick start so blows connect solidly.
func _lunge_toward_lock(at: Vector2) -> void:
	if _lock < 0:
		return
	for e in combat.enemies:
		if e.id == _lock and e.health > 0.0:
			var d := Vector2(e.x, e.z) - at
			var dist := d.length()
			if dist > 1.05 and dist < 2.6:
				var dir := d / dist
				rig.body.knock(Vector3(dir.x, 0.0, dir.y) * 3.2)
			return


## A voice at world point `at` (G-884), pitched for `person` (a cast id, "" unknown): through
## `Sound.npc_react`, which keeps one speaker from repeating and lets several people cry at once.
func _voice(kind: String, at: Vector2, person: String, speaker: int, height: float = 1.5) -> void:
	var pitch := 1.0
	if person != "" and life != null and life.cast != null:
		var e := life.cast.entry(person)
		pitch = NpcReactions.voice_pitch(str(e.get("sex", "")), str(e.get("age", "")), speaker)
	Sound.npc_react(kind, WorldOrigin.to_scene_xz(at.x, at.y, height), pitch, speaker)


func _fighter_voice(e: Combat.Enemy, kind: String) -> void:
	if e != null:
		_voice(kind, Vector2(e.x, e.z), fighters.person_for(e), FIGHTER_SPEAKER + e.id)


## The standing member of a group nearest the player, or null.
func _nearest_of_group(group: String, at: Vector2) -> Combat.Enemy:
	var best: Combat.Enemy = null
	var best_d := INF
	for e in combat.enemies:
		if e.group == group and e.health > 0.0:
			var d := Vector2(e.x, e.z).distance_squared_to(at)
			if d < best_d:
				best_d = d
				best = e
	return best


func _handle(events: Array[Dictionary], at: Vector2) -> void:
	for ev in events:
		match str(ev["type"]):
			"enemyWindup":
				var we := ev["enemy"] as Combat.Enemy
				fighters.windup(we)
				# The attacker's grunt as the blow comes (G-884): the player hears it coming.
				_fighter_voice(we, NpcReactions.EFFORT)
			"enemyHit":
				var he := ev["enemy"] as Combat.Enemy
				var heavy := bool(ev["heavy"])
				var counter := bool(ev.get("counter", false))
				var band := StringName(ev.get("band", NpcReactions.enemy_band(heavy, counter, false)))
				# A flinch, a stagger or a big hit by band (G-954); a finisher's fall is the
				# fighters' (`Fighters._floor_step`), the knockout's comes with enemyDown.
				# A light blow traded (G-952) leaves the enemy's own blow under way: no flinch clip.
				if not NpcReactions.knocked_down(band) and not bool(ev.get("trades", false)):
					CombatFx.flinch(fighters.view_of(he), WorldOrigin.to_scene_xz(at.x, at.y, 1.2), 1.6 if counter else (1.4 if heavy else 1.0))
				# Every blow or bullet that lands is heard; the last one's groan comes with enemyDown.
				if he.health > 0.0:
					_fighter_voice(he, NpcReactions.voice(band))
			"enemyFeint":
				fighters.feint(ev["enemy"] as Combat.Enemy)
			"enemyCalls":
				# Shouting for the rest of the group (G-953): they come running.
				_fighter_voice(ev["enemy"] as Combat.Enemy, NpcReactions.SHOUT)
			"parried":
				# The timed block (G-951): the blow is turned aside with a sharp knock, the attacker
				# reels open and the next HIT is the riposte.
				var pe := ev["enemy"] as Combat.Enemy
				var pfwd := Vector2(-sin(rig.body.yaw), -cos(rig.body.yaw))
				_blow_lands(at + pfwd * 0.45, at, "punch", 1.3)
				CombatFx.parry(rig.body.figure)
				CombatFx.flinch(fighters.view_of(pe), WorldOrigin.to_scene_xz(at.x, at.y, 1.2), 1.6)
				_counter_ready = float(Melee.COMBAT_FEEL["parry_counter_window"])
				rig.camera.add_trauma(float(TRAUMA["parried"]))
				_hitstop = maxi(_hitstop, PARRY_HIT_STOP_FRAMES)
				Sound.cue("block")
			"enemyDown":
				# A dead fighter's gun (or bat) lies where they fell (G-1014).
				var de := ev["enemy"] as Combat.Enemy
				if de.weapon != "fists":
					# Beside the body (to its right), not under it, so it can be seen and walked to.
					var gx := de.x + cos(de.heading) * 0.9
					var gz := de.z - sin(de.heading) * 0.9
					dropped.drop(de.weapon, PoliceResponse.drop_ammo(de.weapon), gx, gz, _ground_y(gx, gz))
				_fighter_voice(ev["enemy"] as Combat.Enemy, NpcReactions.DOWN)
			"crewWarning", "crewProvoked":
				# A gang member shouts at the player: a warning, then the call to fight.
				var shouter := _nearest_of_group(str(ev["group"]), at)
				if shouter != null:
					_fighter_voice(shouter, NpcReactions.SHOUT)
			"blocked":
				var fwd := Vector2(-sin(rig.body.yaw), -cos(rig.body.yaw))
				_blow_lands(at + fwd * 0.45, at, "punch", 0.9)
				CombatFx.parry(rig.body.figure)
				_counter_ready = 0.9
				rig.camera.add_trauma(float(TRAUMA["blocked"]))
				Sound.cue("block")
				if _on_foot():
					rig.body.knock(Vector3(-fwd.x, 0.0, -fwd.y) * 1.4)
			"dodged":
				Sound.cue("dodge")
			"playerShot":
				# Gunfire scatters the street (G-1010): walkers run, the crowd looks.
				_scare_street(at, 26.0)
			"enemyShot":
				_scare_street(Vector2(float(ev["fromX"]), float(ev["fromZ"])), 22.0)
				Sound.cue("shot")
				_enemy_shot_fx(ev)
				_shots.append(Vector3(float(ev["fromX"]), float(ev["fromZ"]), 0.0))
				if bool(ev["hit"]):
					rig.camera.add_trauma(float(TRAUMA["shot"]))
			"enemyPunch":
				var e := ev["enemy"] as Combat.Enemy
				var bat := e.weapon == "bat"
				if _blocking or combat.dodging_now():
					continue
				Sound.cue("punch")
				_blow_lands(at, Vector2(e.x, e.z), "bat" if bat else "punch")
				rig.camera.add_trauma(float(TRAUMA["taken_bat" if bat else "taken"]))
				CombatFx.flinch(rig.body.figure, WorldOrigin.to_scene_xz(e.x, e.z, 1.2), 1.4 if bat else 1.0)
				if _on_foot():
					var push := (at - Vector2(e.x, e.z)).normalized() * (2.2 if bat else 1.5)
					rig.body.knock(Vector3(push.x, 0.0, push.y))
			"playerHurt":
				hud.flash_hurt()
				Sound.cue("hurt")
			"groupCleared":
				cleared[str(ev["group"])] = true
			"civilianHit":
				var from := Vector2(float(ev["fromX"]), float(ev["fromZ"]))
				if ev.has("toX") and ev.has("toZ"):
					_blow_lands(Vector2(float(ev["toX"]), float(ev["toZ"])), from, "punch", 1.2 if bool(ev["heavy"]) else 0.95)
				var cid := int(ev["id"])
				var damage := float(ev.get("damage", 0.0))
				var weapon := str(ev.get("weapon", "fists"))
				var move := str(ev.get("move", ""))
				# The person's owner decides the reaction and voices it (`NpcReactions`, G-884).
				if railway != null and str(ev.get("source", "")) == RAIL_SOURCE:
					railway.strike_crowd(cid, from, bool(ev["heavy"]), damage, weapon, move)
				elif street_reactions != null:
					street_reactions.strike_person(cid, from, bool(ev["heavy"]), damage, weapon, move)
				police.report("pedestrianAssaulted")
			"playerDied":
				_knocked_out()


## Ground height (scene y) under a world point for things lying on it.
func _ground_y(x: float, z: float) -> float:
	return float(fighters.ground_y.call(x, z)) if fighters.ground_y.is_valid() else 0.0


## People within `radius` of a gunshot at `at` run (walkers) or look (the crowd), G-1010.
func _scare_street(at: Vector2, radius: float) -> void:
	if street_reactions != null:
		street_reactions.scare_at(at, radius, 8.0)
		if life != null:
			life.report_incident(&"stagger", at)


## The railway's passengers follow the same rules as the street (G-1016): its killings are reported
## as seen, and a brave passenger is lent to the fight. Hooked once the railway is there.
func _hook_railway() -> void:
	if railway == null or railway.lend_to.is_valid():
		return
	railway.lend_to = defenders.lend
	railway.report_seen = func(crime: String, seen: bool) -> void: police.report(crime, seen)


func _police_view(at: Vector2, speed: float, v: Vehicle, on_foot: bool) -> Dictionary:
	var vel := Vector2(v.linear_velocity.x, v.linear_velocity.z) if v != null else Vector2(-sin(rig.body.yaw), -cos(rig.body.yaw)) * rig.body.speed
	var allowed: Array = []
	var session := layer.session
	var job := session.jobs.job()
	if job != null:
		allowed.append(job.vehicle)
	var o := session.objective()
	if o != null and o.type == "enter":
		allowed.append(o.vehicle)
	if allowed_kinds_extra.is_valid():
		allowed.append_array(allowed_kinds_extra.call())
	var vid := ""
	if v != null:
		vid = String(v.id)
	return {"x": at.x, "z": at.y, "speed": speed, "vx": vel.x, "vz": vel.y, "on_foot": on_foot,
		"vehicle_id": vid, "vehicle_kind": String(v.type.kind) if v != null else "",
		"half_length": v.type.spec.half_extents.z if v != null else 0.0, "impact": 0.0, "allowed_kinds": allowed}


## A stage objective that has just started may call for the police: an "evade" raises the level.
func _story_police(o: MissionData.Objective) -> void:
	if o == _last_objective:
		return
	_last_objective = o
	if o != null and o.type == "evade":
		police.set_stars(maxi(police.wanted.stars, o.stars))


func _on_stage_completed(m: MissionData.Mission) -> void:
	cleared.clear()
	var line := arms.reward(m)
	if line != "":
		layer.hud.toast("Weapons", line, 3.0)


## Out of health: a hospital bill, the stage starts again, back at the start.
func _knocked_out() -> void:
	swing.cancel()
	chain.reset()
	_down_now = true
	var session := layer.session
	var bill := session.runner.charge(HOSPITAL_BILL)
	session.runner.restart_stage()
	session.save()
	cleared.clear()
	combat.keep_only([])
	combat.revive()
	police.clear()
	var s := content.spawn
	_go_to(Vector2(float(s.get("x", 0.0)), float(s.get("z", 0.0))), float(s.get("yaw", 0.0)))
	Sound.cue("fail")
	layer.hud.toast("Knocked out", "Hospital bill ₹%d. The stage starts again." % bill if bill > 0 else "The stage starts again.", 4.5)
	knocked_out.emit(bill)


## Busted (the police decided): the fine, the weapons, released outside the station.
func _on_busted(fine: int, stars: int, at: Vector2, yaw: float) -> void:
	swing.cancel()
	var session := layer.session
	var paid := session.runner.charge(fine)
	arms.confiscate()
	session.runner.restart_stage()
	session.save()
	cleared.clear()
	combat.keep_only([])
	combat.revive()
	_go_to(at, yaw)
	Sound.cue("fail")
	layer.hud.toast("Busted", "%s · %s · weapons taken. Released at the police station." % ["★".repeat(stars), "Fine ₹%s" % MissionSession.rupees(paid) if paid > 0 else "No money for the fine"], 5.0)
	busted.emit(paid, stars)


func _go_to(at: Vector2, yaw: float) -> void:
	if not _on_foot():
		driving.cancel_boarding()
		if driving.mode() == &"driving":
			driving.exit()
		_respawn_pending = Vector3(at.x, at.y, yaw)
		return
	rig.place(WorldOrigin.to_scene_xz(at.x, at.y, 0.05), yaw)


## NEW GAME: no fights, not wanted, the arsenal and pickups as new.
func new_game() -> void:
	cleared.clear()
	combat.keep_only([])
	combat.revive()
	police.clear()
	arms.reset()


# --- Each frame -----------------------------------------------------------------------------

func _process(dt: float) -> void:
	if rig == null:
		return
	_hook_obstacles()
	var at := _player_at()
	arms.draw(dt, at)
	dropped.draw(dt, at)
	# A box carried on foot for a goods objective with no vehicle (`carryPose`).
	var goods := layer.session.goods_scene()
	var carry := not goods.is_empty() and str(goods.get("kind", "")) == "" and _on_foot()
	if carry != _carrying:
		_carrying = carry
		CombatFx.carry(rig.body.figure, carry, &"box")
	hud.set_health(combat.health / Combat.PLAYER_MAX_HEALTH)
	hud.set_wanted(police.wanted.stars, police.wanted.seen)
	var a := combat.arsenal
	var gun := str(a.gun()["id"])
	var loaded := a.ammo_of(gun) > 0
	rig.controls.set_weapons("SWING" if a.has("bat") else "HIT", loaded, "%s %d" % [str(Weapons.spec(gun)["name"]).to_upper().left(7), a.ammo_of(gun)], a.guns().size() > 1)
	var show := arms.shown(swing.kind() == "bat") if _on_foot() else ""
	if show != _shown:
		_shown = show
		CombatFx.hold(rig.body.figure, StringName(show))
	fighters.frozen = _hitstop > 0
	# The crosshair where the shot will go, while aiming (G-1031).
	var aim := gunplay.crosshair(hud.crosshair.get_viewport_rect().size.y) if hud.crosshair.is_inside_tree() else {}
	if aim.is_empty():
		hud.crosshair.hide_now()
	else:
		if not hud.crosshair.visible:
			# A long brief in the middle of the screen would sit over the crosshair.
			layer.hud.fade_toast()
		hud.crosshair.show_at(aim["point"] as Vector2, float(aim["gap"]), bool(aim["on_enemy"]))


## Traffic stops for the police cars: they join the street life's extra obstacles (after the
## railway has set its level crossings there, so both count).
func _hook_obstacles() -> void:
	if _obstacles_hooked or life == null:
		return
	_obstacles_hooked = true
	# Police cars brake for AI traffic and never stand inside it (G-992).
	police.traffic_ahead = life.traffic_clear_ahead
	var before := life.extra_obstacles
	life.extra_obstacles = func() -> PackedVector3Array:
		var out := (before.call() as PackedVector3Array) if before.is_valid() else PackedVector3Array()
		out.append_array(police.obstacles())
		return out


## For tests and the debug panel: the fight as the Three.js snapshot showed it.
func snapshot() -> Dictionary:
	var enemies: Array[Dictionary] = []
	for e in combat.enemies:
		if not Wanted.is_police_group(e.group):
			enemies.append({"id": e.id, "x": e.x, "z": e.z, "health": e.health, "armed": e.armed, "group": e.group, "calm": e.calm, "weapon": e.weapon})
	var crews: Array[Dictionary] = []
	for c: Dictionary in content.crews:
		crews.append({"id": c["id"], "gang": c["gang"], "x": c["x"], "z": c["z"], "street": c["street"], "out": arms.out.has(str(c["id"]))})
	var ammo := {}
	for g in combat.arsenal.guns():
		ammo[g] = combat.arsenal.ammo_of(g)
	var owned: Array[String] = []
	for id in Weapons.IDS:
		if combat.arsenal.has(id):
			owned.append(id)
	return {"health": combat.health, "ammo": combat.ammo, "enemies": enemies, "crews": crews, "weapon": str(combat.arsenal.gun()["id"]),
		"weapons": owned, "weapon_ammo": ammo, "shown": _shown, "stars": police.wanted.stars, "seen": police.wanted.seen,
		"cars": police.cars(), "officers": police.officers().size(), "last_bust": police.last_bust, "last_crime": police.last_crime}
