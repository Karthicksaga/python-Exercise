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
## - **Knocked out**: a ₹100 hospital bill, the stage starts again, waking at the nearest hospital.
##   **Busted**: the fine, every weapon taken, let go outside the nearest police station. Both
##   play as GTA-like sequences in `RespawnFlow` (G-1170).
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
## Civilians a shot may hit: this near (the pistol's range, the longest gun's). Before (7 Dec 2026,
## owner: "I am not able to attack any NPC"), shots were given only the CIVILIAN_REACH list, so a
## bullet went through every person more than 6 m away (seen in `tests/tools/fight_probe.gd`).
const SHOT_REACH := 45.0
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
## A landed blow's hit-stop, shake, puff and sound come from `MeleeFeel` by blow (G-1301), the stop
## itself from `HitStop` (G-1302: the whole picture, at most 3 drawn frames). A parried blow's stop:
const PARRY_HIT_STOP := 0.06
## Camera trauma of a blow taken, a bullet taken, a blocked blow and a parry (game-feel: kept small;
## the player's own blows are `MeleeFeel.BLOWS`). None with reduced motion (`_camera_trauma`).
const TRAUMA := {"taken": 0.45, "taken_bat": 0.6, "shot": 0.2, "blocked": 0.16, "parried": 0.2}
## A manual lock (the switch, G-951) is kept this long before the automatic choice takes over again.
const MANUAL_LOCK_FOR := 4.0
## A driver still in a burning vehicle is hurt in steps this long (seconds), G-1380.
const BURN_TICK := 0.5
## The player faces the locked enemy while walking (strafing, G-951) within this distance, metres.
const STRAFE_REACH := 6.0
## The player's look of injury (`HumanFigure.injury`) starts below this share of health and is
## full at INJURED_FULL.
const INJURED_FROM := 0.5
const INJURED_FULL := 0.1

var world: CityWorld = null
## Tests: FOCUS held without a key.
var force_focus := false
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
## The helicopter and the motorbikes (G-1500, G-1501).
var extras: PoliceExtras
var hud: CombatHud
## The player's guns: aim, lock-on, the shot from the muzzle and its effects (G-1031).
var gunplay: GunPlay
## The weapon wheel and quick switches (13 Dec 2026).
var switcher: WeaponSwitch = null
var _carried: Dictionary = {}
## Weapons the dead dropped (G-1014) and civilians fighting back (G-1015).
var dropped: DroppedWeapons
var defenders: CivilianDefenders
## Street hard cases, props at hand, tells and cash (G-1600…G-1603).
var brawls: StreetBrawls
var puffs: HitPuffs = null
## The helicopter's round now being applied (`_air_splash` reads it; no closure per round).
var _air_base := 0.0
## The hit-stop of landed blows (G-1302), a child of this node.
var hit_stop: HitStop = null
var swing := SwingClock.new()
## Enemy groups beaten during the current stage (the missions' `cleared`).
var cleared: Dictionary = {}
var active := true
## False: no figures or car models (fast scene tests of the rules in play).
var load_models := true
## Main-thread cost of the fixed step, µs: last, max, total, steps (the 2.5 ms budget).
var stats: Dictionary = {"usec": 0, "usec_max": 0, "usec_total": 0, "steps": 0}
var _civilians: Array[Dictionary] = []
## Adults within SHOT_REACH at the player's level (the guns' list; `FightSafety.adults_only`).
var _shot_civilians: Array[Dictionary] = []
## Bystanders within `WITNESS_REACH` of the player, taken between AI steps (world metres).
var _witnesses := PackedVector2Array()
var _minors: Dictionary = {}
var _shots := PackedVector3Array()
var _shown := ""
var _down_now := false
## Why the player is going down, for the knock-out's title: &"" a beating or a blast, &"drowned".
var _death_cause: StringName = &""
var _respawn_pending := Vector3.INF
## Seconds sat in the flames since the last burn step.
var _burn_owed := 0.0
var _lock := -1
var _last_objective: MissionData.Objective = null
var _space: PhysicsDirectSpaceState3D = null
## The player's HIT chain (G-950): which blow each swing throws; the rules land the same move.
var chain := ComboChain.new()
## The swing winding up: its move and whether it finishes the chain.
var _swing_move := ""
var _swing_finisher := false
## The swing's aimed target (G-1300, `MeleeReach`): {enemy: id} or {civilian: id, source}, or {}.
var _swing_aim: Dictionary = {}
## The adult the soft lock turned the player to for this swing (G-1300), or {}.
var _soft_civilian: Dictionary = {}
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
## The carjacking, whose pulled driver may fight back (`Carjacking.in_fight`): while that duel is
## on, the fight's presses are kept here for it (its step runs only between the AI's steps, every
## other physics frame, and a press read and dropped here in between never reached it: the owner's
## "I'm just idling" of 7 Dec 2026).
var _jack: Carjacking = null
var _duel_hit := false
var _duel_kick := false
var _duel_dodge := false
var _duel_block := false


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
	w.extras = PoliceExtras.make(w.combat, w.police)
	w.fighters = Fighters.make(w.combat, streets.pool if streets != null else null)
	w.hud = CombatHud.make()
	w.gunplay = GunPlay.make(player, w.combat, w.fighters)
	w.dropped = DroppedWeapons.make(w.combat)
	w.defenders = CivilianDefenders.make(w.combat, w.fighters)
	w.brawls = StreetBrawls.make(w.combat, w.fighters, w.dropped, w.defenders, w.police, w.arms, missions)
	w.hit_stop = HitStop.new()
	w.add_child(w.hit_stop)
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
	_watch_the_game_state()
	dropped.load_models = load_models
	holder.add_child(dropped)
	defenders.report_seen = func(crime: String, seen: bool) -> void: police.report(crime, seen)
	dropped.picked.connect(func(weapon: String, added: int) -> void:
		arms.save()
		Sound.cue("select")
		var spec := Weapons.spec(weapon)
		layer.hud.toast(Tr.t("toast.picked_up", [ArmsWiring.label(weapon)]), Tr.t("toast.picked_rounds", [added, combat.arsenal.ammo_of(weapon)]) if Weapons.is_gun(weapon) else Tr.t("toast.picked_melee"), 2.5))
	var err := await fighters.prepare()
	if err != "":
		return err
	police.prepare()
	police.graph_source = _graph
	# The police see past vehicles (the player's own box would block every ray to them).
	police.line_clear = func(a: Vector2, b: Vector2) -> bool: return _line_clear_2d(a, b, PhysicsLayers.WORLD)
	police.stations = _stations()
	police.station_spot = func(at: Vector2) -> Dictionary: return station_release_spot(at)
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
	var extras_err := await _prepare_extras(holder)
	if extras_err != "":
		return extras_err
	hud.attach(layer.hud)
	switcher = WeaponSwitch.make(arms, rig.controls, hud.wheel, _draw_to)
	switcher.blocked = func() -> bool: return layer.hud.dialog_open() or (layer.phone != null and layer.phone.is_open())
	holder.add_child(switcher)
	layer.combat_status = _fill_status
	layer.board_refusal = func() -> String: return police.job_refusal(layer.session.jobs.job() != null)
	_watch_runner()
	layer.session.heat_raised.connect(func(stars: int) -> void: police.set_stars(mini(Wanted.MAX_STARS, police.wanted.stars + stars)))
	arms.notice.connect(func(t: String, d: String, s: float) -> void: layer.hud.toast(t, d, s))
	arms.reloaded.connect(func(_w: String) -> void:
		if rig.body.figure != null:
			rig.body.figure.play_reload())
	# G-917: a gun taken from a police station's rack is seen by the station itself.
	arms.crime_committed.connect(func(crime: String) -> void:
		police.report(crime, true)
		layer.hud.toast(Tr.t("toast.armoury_theft"), Tr.t("toast.armoury_theft_detail"), 3.0))
	street_reactions = reactions
	if reactions != null:
		reactions.wanted = police.wanted
		# The street's dead bleed too (owner, 10 Dec 2026), the same dark green as the fighters'.
		reactions.killed.connect(func(_who: StringName, _victim: int, at: Vector2) -> void:
			var gy := _ground_y(at.x, at.y)
			BloodFx.death(world, WorldOrigin.to_scene_xz(at.x, at.y, gy + 1.0), gy))
		reactions.report_crime = func(crime: String) -> void: police.report(crime)
		# Witnesses call the police (G-1015): a killing a bystander saw counts as seen.
		reactions.report_seen = func(crime: String, seen: bool) -> void: police.report(crime, seen)
		reactions.lend_to = defenders.lend
		defenders.street = reactions
	brawls.load_models = load_models
	holder.add_child(brawls)
	brawls.line_clear = func(a: Vector2, b: Vector2) -> bool: return _line_clear_2d(a, b)
	brawls.quiet_now = func() -> bool:
		var s := layer.session
		if s.jobs.job() != null or s.stories.story() != null or (_jack != null and _jack.in_fight()):
			return false
		var o := s.objective()
		return o == null or (o.type != "defeat" and o.hostiles == "")
	brawls.prepare(life, reactions, rig)
	if carjacking != null:
		carjacking.wanted = police.wanted
		# G-720: a theft reaches the police only when they see it or a witness reports it.
		carjacking.report_theft = police.report_theft
		carjacking.police_source = police.takeable_cars
		carjacking.police_take = police.take_car
		# The pulled driver's duel (he fights back): PUNCH, KICK, DODGE and BLOCK, kept by
		# `_latch_duel` until the duel's own step reads them.
		_jack = carjacking
		carjacking.controls = rig.controls
		carjacking.consume_hit = func() -> bool:
			var out := _duel_hit
			_duel_hit = false
			return out
		carjacking.consume_kick = func() -> bool:
			var out := _duel_kick
			_duel_kick = false
			return out
		carjacking.consume_dodge = func() -> bool:
			var out := _duel_dodge
			_duel_dodge = false
			return out
		carjacking.is_blocking = func() -> bool: return _duel_block
		carjacking.wants_to_walk = _wants_to_walk
		carjacking.show_hint = func(text: String) -> void: layer.hud.toast(text, "", 4.0)
		carjacking.hit_fx = _duel_hit_fx
	police.witness_shouted.connect(func(_crime: String, at: Vector2, seconds: float) -> void:
		# The witness is heard (G-884): a shout from where they stand.
		_voice(NpcReactions.SHOUT, at, "", WITNESS_SPEAKER)
		layer.hud.toast(Tr.t("toast.witness"), Tr.t("toast.witness_detail", [int(seconds), int(Wanted.WITNESS_ESCAPE)]), 4.0))
	if life != null:
		life.between_steps.connect(_between_steps)
		if life.cast != null:
			for e in life.cast.entries:
				# Never a target: minors and students (`FightSafety.protected`).
				if FightSafety.protected(str(e.get("id", "")), e):
					_minors[str(e["id"])] = true
	# The knock-out, arrest and wake-up screens, the hit buzz and the star stinger (G-1170).
	_respawn_flow()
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
	if world == null or world.source == null:
		return PackedVector2Array()
	return PoliceStations.points(world.source)


## Road-facing gate spot {at: Vector2, yaw: float} of the nearest planned PoliceStations.Site to `at`, or {}.
func station_release_spot(at: Vector2) -> Dictionary:
	var parent := get_parent()
	if parent == null:
		return {}
	var layer_obj := parent.get(&"stations") as PoliceStationLayer
	if layer_obj == null or layer_obj.sites.is_empty():
		return {}
	var best_site: PoliceStations.Site = null
	var best_d := 80.0 * 80.0
	for key: int in layer_obj.sites:
		var site: PoliceStations.Site = layer_obj.sites[key]
		if site == null:
			continue
		var d := minf(site.point.distance_squared_to(at), site.centre.distance_squared_to(at))
		if d < best_d:
			best_d = d
			best_site = site
	if best_site == null:
		return {}
	var gate_x := best_site.gate_x if best_site.kind == PoliceStations.COMPOUND else 0.0
	return {
		"at": best_site.to_world(Vector3(gate_x, 0.0, 2.5)),
		"yaw": wrapf(best_site.yaw + PI, -PI, PI),
	}


## Between the AI's steps (the only time walkers may be read): the adults near the player and the
## drive graph for the police.
func _between_steps(_dt: float) -> void:
	if life.population == null:
		return
	if life.population.area != null:
		_graph_cache = life.population.area.drive
	_civilians.clear()
	_shot_civilians.clear()
	_witnesses.clear()
	var at := _player_at()
	var r2 := CIVILIAN_REACH * CIVILIAN_REACH
	var s2 := SHOT_REACH * SHOT_REACH
	var w2 := WITNESS_REACH * WITNESS_REACH
	# The player's feet (world height): only people at this level can be struck.
	var feet := rig.body.global_position.y
	var walkers := life.population.walkers
	# The shot list (up to SHOT_REACH, often a hundred people in a busy street) is only filled while a
	# gun is out: with hands free or a bat, no Dictionary per passer-by each step.
	if arms == null or not arms.gun_drawn():
		s2 = r2
	for a in walkers.agents:
		if a.active and a.pos.distance_squared_to(at) < w2 and not life.downed.has(a.id):
			_witnesses.append(a.pos)
		if a.active and a.pos.distance_squared_to(at) < s2 and not life.downed.has(a.id) and absf(a.y - feet) <= LEVEL_REACH:
			var c := {"id": a.id, "x": a.pos.x, "z": a.pos.y, "person": life.cast.walker(a.id), "source": STREET_SOURCE}
			_shot_civilians.append(c)
			if a.pos.distance_squared_to(at) < r2:
				_civilians.append(c)
	for p in life.population.people:
		if p.pos.distance_squared_to(at) < w2 and not life.downed_crowd.has(p.key):
			_witnesses.append(p.pos)
		if p.pos.distance_squared_to(at) > s2 or life.downed_crowd.has(p.key):
			continue
		var cp := {"id": -1 - p.key, "x": p.pos.x, "z": p.pos.y, "person": life.cast.crowd_person(p.look, p.child, p.play), "source": STREET_SOURCE}
		_shot_civilians.append(cp)
		if p.pos.distance_squared_to(at) <= r2:
			_civilians.append(cp)
	if railway != null:
		# Platform passengers (G-884): tagged so their blows go to the railway (street crowd ids are
		# negative too and once fell in the railway's id range: no crowd adult could be struck),
		# and only those at the player's own level (not the platform above a player in the street).
		for rc in railway.crowd_targets(at, WITNESS_REACH):
			var wp := Vector2(float(rc["x"]), float(rc["z"]))
			_witnesses.append(wp)
			if absf(float(rc["y"]) - feet) <= LEVEL_REACH:
				var rcv := {"id": int(rc["id"]), "x": wp.x, "z": wp.y, "person": str(rc["person"]), "source": RAIL_SOURCE}
				_shot_civilians.append(rcv)
				if wp.distance_squared_to(at) <= r2:
					_civilians.append(rcv)
	_civilians = FightSafety.adults_only(_civilians, _minors)
	_shot_civilians = FightSafety.adults_only(_shot_civilians, _minors)


# --- The fixed step -----------------------------------------------------------------------

func _player_at() -> Vector2:
	var v := _vehicle()
	return WorldOrigin.to_world(v.global_position if v != null else rig.body.global_position)


## The fire reaches whoever stays in the seat (G-990, G-1380): `VehicleHealth.DRIVER_BURN` a second
## off the player's real health (`RiderLink.health`, which `Driving` also lowers, is read by
## nothing), so staying in can knock the player out.
func _burn_driver(dt: float, v: Vehicle, events: Array[Dictionary]) -> void:
	if v == null or v.body.stage() != VehicleHealth.Stage.BURNING:
		_burn_owed = 0.0
		return
	_burn_owed += dt
	if _burn_owed >= BURN_TICK - 0.0001:
		events.append_array(combat.hurt(VehicleHealth.DRIVER_BURN * _burn_owed))
		_burn_owed = 0.0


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
	gunplay.drawn = arms.gun_drawn()
	var events: Array[Dictionary] = []
	_burn_driver(dt, v, events)
	var reads := rig.reads_devices
	_latch_duel(reads)
	arms.keep_drawn()
	# Swimming (G-2620): hands for strokes; the weapon is put away and no blow, kick or shot starts.
	var afloat := rig.body.swimming
	if (not on_foot or afloat) and arms.drawn != "":
		# Into a vehicle: the weapon is put away (drawn again on foot with the button).
		arms.holster()
	if switcher != null:
		switcher.step(on_foot, reads)
	var key_tap := switcher.consume_tap() if switcher != null else (reads and Input.is_action_just_pressed(&"player_weapon"))
	if (rig.controls.consume_weapon() or key_tap) and on_foot and not afloat and not arms.drawable().is_empty():
		_draw_next()
	var hit := rig.controls.consume_hit() or (reads and Input.is_action_just_pressed(&"player_hit"))
	var kick := on_foot and reads and Input.is_action_just_pressed(&"player_kick")
	var block := on_foot and reads and Input.is_action_pressed(&"player_block")
	var dodge := on_foot and reads and Input.is_action_just_pressed(&"player_dodge")
	var switch_lock := on_foot and reads and Input.is_action_just_pressed(&"player_lock_switch")
	var tapped := rig.controls.consume_fire()
	var fire := rig.controls.fire_held or tapped or (reads and Input.is_action_pressed(&"player_fire"))
	gunplay.focus = (force_focus and fire) or (on_foot and reads and (Input.is_action_pressed(&"player_focus") or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4))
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
	if on_foot and not afloat and not block and (hit or kick):
		swing.press("kick" if kick else "hit")
	if on_foot and not block and swing.pending() != "" and swing.kind() == "":
		var melee_id := str(combat.arsenal.melee()["id"])
		var probe := Strikes.swing_of(melee_id) if swing.pending() == "hit" else "punch"
		if combat.arsenal.melee_ready_in() <= Strikes.windup(probe):
			_face_target(at)
			state.heading = rig.body.yaw
			_begin_swing(swing.pending(), melee_id, state)
	# FIRE (G-1031): the gun aims at the crosshair or the locked enemy and the shot leaves the muzzle
	# once the gun is up and the body faces the aim (`GunPlay`; it draws the tracer, flash and puffs).
	var shot := gunplay.step(dt, at, on_foot and not afloat and not block, fire and not block, state, events, _shot_civilians, _lock)
	if bool(shot["fired"]):
		var shot_stats := Weapons.stats(str(shot["weapon"]))
		if shot_stats != null:
			Sound.gun_shot(shot_stats.sound, shot_stats.sound_pitch, shot_stats.sound_gain)
		else:
			Sound.cue("shot")
		_shots.append(Vector3(at.x, at.y, 0.0))
		police.gunfire(at, Vector2(float(shot["to_x"]), float(shot["to_z"])))
		# Rounds that met a police car hit its body and maybe someone inside (G-1161).
		for vh: Array in shot.get("vehicles", []) as Array:
			var obj := vh[0] as Object
			var dmg := float(vh[1])
			if police.shoot_car(obj, dmg):
				pass
			elif extras.bikes.shoot(obj, dmg, police.wanted.stars):
				police.report("officerAssaulted")
			elif street_reactions != null and street_reactions.shoot_rider(obj, at, dmg):
				_scare_street(at, 20.0)
				police.report("pedestrianAssaulted")
		if railway != null:
			railway.disturb_near(at, 24.0)
	_strafe_and_injury(at, on_foot)
	gunplay.after_strafe()
	# The enemies take their turn (a landed blow's hit-stop holds the whole picture instead, G-1302).
	if ground:
		events.append_array(combat.update(dt, state))
	_handle(events, at)
	brawls.handle(events, at)
	var seen_as := _police_view(at, state.speed, v, on_foot)
	police.step(dt, seen_as)
	extras.step(dt, seen_as, rig.body.global_position, _space)
	defenders.step(dt, at)
	brawls.step(dt, at, on_foot, state.speed)
	dropped.step(dt, at, on_foot)
	var gun_in_hand := state.armed and arms.gun_drawn()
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
	elif Strikes.strike_kind(melee_id) == "bat":
		# The bat, or a street prop's own swing (G-1600).
		move = melee_id
	else:
		var counter := _counter_ready > 0.0
		move = chain.next_hit(state.speed >= 4.0, counter)
		if counter:
			_counter_ready = 0.0
		finisher = chain.finisher
	var kind := move if move in ["front_kick", "low_kick", "bat"] or FightProps.is_prop(move) else "punch"
	if not swing.begin(kind):
		return
	swing.consume()
	_swing_move = move
	_swing_finisher = finisher
	_aim_swing(_player_at())
	var fig := rig.body.figure
	if kind == "front_kick" or kind == "low_kick":
		CombatFx.kick(fig, StringName(kind), 0 if kind == "front_kick" else 1)
	else:
		var shown := _shown_move(move, fig)
		var side := 1 if shown in ["cross", "mix_cross", "mix_hook", "bat"] else 0
		CombatFx.strike(fig, StringName(shown), side, Strikes.windup(move) if FightProps.is_prop(move) else -1.0)


## The clip name a chain move is drawn with on the player: the combat file's cross, hook and
## uppercut where the figure has them, else the poses' jab, cross and hook.
static func _shown_move(move: String, fig: HumanFigure) -> String:
	if FightProps.is_prop(move):
		return "bat"
	var has_clips := fig != null and fig.has_action(&"mix_cross")
	match move:
		"cross":
			return "mix_cross" if has_clips else "cross"
		"hook":
			return "mix_hook" if has_clips else "hook"
		"uppercut":
			return "uppercut" if fig != null and fig.has_action(&"uppercut") else "hook"
	return move


## The blow of the swing that just finished its wind-up meets whoever is in front: the swing's aimed
## target first (G-1300). What it feels like comes from the blow (`MeleeFeel`, G-1301): the puff,
## the shake, the hit-stop (G-1302) and the body's sound (G-1303).
func _land_blow(landed: String, state: Combat.PlayerState, events: Array[Dictionary], at: Vector2) -> void:
	var ev_before := events.size()
	var is_kick := landed in ["front_kick", "low_kick"]
	var aim := _swing_aim
	_swing_aim = {}
	var got: Variant = combat.kick(state, landed, events, _civilians, _swing_finisher, aim) if is_kick else combat.punch(state, events, _civilians, "" if _swing_move == "bat" else _swing_move, aim)
	var civ_hit := _has_event_since(events, ev_before, "civilianHit")
	var move := _swing_move if _swing_move != "" else landed
	var sound := "kick" if is_kick else "punch"
	if got is Combat.Enemy:
		var e := got as Combat.Enemy
		var counter := _last_event_flag(events, ev_before, "enemyHit", "counter")
		var finisher := _last_event_flag(events, ev_before, "enemyHit", "finisher")
		var feel := MeleeFeel.blow(move, finisher, counter)
		_blow_lands(Vector2(e.x, e.z), at, "bat" if landed == "bat" else "punch", float(feel["puff"]))
		_blow_felt(feel, 1.0)
		Sound.melee_impact(sound, float(feel["weight"]))
	elif civ_hit:
		var cfeel := MeleeFeel.blow(move)
		_blow_felt(cfeel, MeleeFeel.CIVILIAN_TRAUMA_MULT)
		Sound.melee_impact(sound, float(cfeel["weight"]))
	elif got == null:
		var reach := float(combat.arsenal.melee()["range"])
		var dmg := float(combat.arsenal.melee()["damage"])
		var cop_bike := extras.bikes.strike_at(at, state.heading, reach, dmg, police.wanted.stars) if _on_foot() and extras != null and extras.bikes != null else Vector2.INF
		var bike_pos := street_reactions.strike_rider(at, state.heading, reach, dmg) if _on_foot() and cop_bike == Vector2.INF and street_reactions != null else Vector2.INF
		if cop_bike != Vector2.INF:
			_blow_lands(cop_bike, at, "bat" if landed == "bat" else "punch", 1.1)
			Sound.melee_impact(sound, 0.75)
			_camera_trauma(0.22)
			police.report("officerAssaulted")
			_scare_street(at, 18.0)
		elif bike_pos != Vector2.INF:
			_blow_lands(bike_pos, at, "bat" if landed == "bat" else "punch", 1.1)
			Sound.melee_impact(sound, 0.75)
			_camera_trauma(0.22)
			police.report("pedestrianAssaulted")
			_scare_street(at, 18.0)
		# A blow on a police car's side brings its crew out (G-1161); otherwise a whiff.
		elif _on_foot() and police.strike_car(at, state.heading, reach + 0.3):
			Sound.cue(sound)
			_camera_trauma(0.15)
		else:
			Sound.cue("whiff")


## A landed blow felt: the camera's shake and FOV kick (none with reduced motion) and the hit-stop.
func _blow_felt(feel: Dictionary, trauma_mult: float) -> void:
	_camera_trauma(float(feel["trauma"]) * trauma_mult, float(feel["fov"]))
	if hit_stop != null:
		hit_stop.stop(float(feel["hit_stop"]))


## Camera trauma and an optional FOV kick (degrees) from a hit, given or taken: nothing with reduced
## motion (`UiPrefs`, read per hit: the setting can change in the pause menu). The camera's own Screen
## shake setting (G-1206) scales what is left.
func _camera_trauma(amount: float, fov: float = 0.0) -> void:
	var calm := UiPrefs.shared().reduces_motion()
	rig.camera.shake_strength = 0.0 if calm else 1.0
	if calm:
		return
	rig.camera.add_trauma(amount)
	if fov > 0.0:
		rig.camera.add_hit_punch(fov)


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
## with the switch is kept while it lasts (G-951). With no enemy to lock on, the soft lock turns the
## player a little to an adult in front (G-1300, `_soft_lock_civilian`).
func _face_target(at: Vector2) -> void:
	_soft_civilian = {}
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
		_soft_lock_civilian(at)
		return
	var locked := _enemy(_lock)
	if locked != null and Vector2(locked.x, locked.z).distance_to(at) > reach + 1.0:
		# The fighter is out of reach and somebody else stands right in front of the fists: the blow
		# goes to them (a constable ten metres off swung the player round into thin air).
		_soft_lock_civilian(at, reach)
		if not _soft_civilian.is_empty():
			_lock = -1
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


## With no fight enemy to lock on (G-1300): the nearest adult in a small cone in front, a little
## beyond reach and with nothing solid between, becomes the swing's aim and the player turns to them
## (at most `MeleeReach.SOFT_CONE`). `_civilians` holds adults only (`FightSafety.adults_only`).
func _soft_lock_civilian(at: Vector2, within: float = INF) -> void:
	var reach := float(combat.arsenal.melee()["range"])
	var i := MeleeReach.soft_target(at.x, at.y, rig.body.yaw, _civilians, reach, func(k: int) -> bool:
		return _reach_clear(at, Vector2(float(_civilians[k]["x"]), float(_civilians[k]["z"]))))
	if i < 0 or Vector2(float(_civilians[i]["x"]), float(_civilians[i]["z"])).distance_to(at) > within:
		return
	_soft_civilian = _civilians[i]
	rig.body.yaw = MeleeReach.facing(at.x, at.y, float(_soft_civilian["x"]), float(_soft_civilian["z"]))


## Nothing solid (a building, tree or vehicle) between the player and the front of a body at `to`.
func _reach_clear(at: Vector2, to: Vector2) -> bool:
	var d := at.distance_to(to)
	if d <= MeleeReach.BODY_RADIUS + 0.05:
		return true
	return not MeleeReach.blocked(_ray(at, (to - at) / d, d), d)


## The swing's aim (G-1300): the locked enemy, else the soft-locked adult; the player steps in so the
## blow lands at `MeleeReach.CONTACT` (a nudge of at most 0.32 m), not on the air in front of them.
func _aim_swing(at: Vector2) -> void:
	_swing_aim = {}
	var target := Vector2.INF
	var e: Combat.Enemy = _enemy(_lock) if _lock >= 0 else null
	if e != null and e.health > 0.0 and e.floored <= 0.0:
		_swing_aim = {"enemy": e.id}
		target = Vector2(e.x, e.z)
	elif not _soft_civilian.is_empty():
		_swing_aim = {"civilian": int(_soft_civilian["id"]), "source": str(_soft_civilian.get("source", ""))}
		target = Vector2(float(_soft_civilian["x"]), float(_soft_civilian["z"]))
	if target == Vector2.INF:
		return
	var d := target - at
	var dist := d.length()
	if dist < 2.6:
		var v := MeleeReach.step_in_speed(dist)
		if v > 0.0:
			rig.body.knock(Vector3(d.x / dist, 0.0, d.y / dist) * v)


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
					# Scaled by the blow (G-1301): a jab rocks, a cross staggers, a kick or the finisher reels.
					CombatFx.flinch(fighters.view_of(he), WorldOrigin.to_scene_xz(at.x, at.y, 1.2), MeleeFeel.reaction_strength(str(ev.get("move", "")), heavy, counter, bool(ev.get("finisher", false))))
				# Every blow or bullet that lands is heard; the last one's groan comes with enemyDown.
				if he.health > 0.0:
					_fighter_voice(he, NpcReactions.voice(band))
				_scare_street(at, 18.0)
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
				_camera_trauma(float(TRAUMA["parried"]))
				if hit_stop != null:
					hit_stop.stop(PARRY_HIT_STOP)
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
				var dy := _ground_y(de.x, de.z)
				BloodFx.death(world, WorldOrigin.to_scene_xz(de.x, de.z, dy + 1.0), WorldOrigin.to_scene_xz(de.x, de.z, dy).y)
				_scare_street(at, 40.0)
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
				_camera_trauma(float(TRAUMA["blocked"]))
				Sound.cue("block")
				if _on_foot():
					rig.body.knock(Vector3(-fwd.x, 0.0, -fwd.y) * 1.4)
			"dodged":
				Sound.cue("dodge")
			"playerShot":
				# Gunfire scatters the street (G-1010): everyone near runs, the crowd looks (owner, 10 Dec 2026).
				_scare_street(at, 50.0)
			"enemyShot":
				_scare_street(Vector2(float(ev["fromX"]), float(ev["fromZ"])), 22.0)
				Sound.cue("shot")
				_enemy_shot_fx(ev)
				_shots.append(Vector3(float(ev["fromX"]), float(ev["fromZ"]), 0.0))
				if bool(ev["hit"]):
					_camera_trauma(float(TRAUMA["shot"]))
			"enemyKnockedOut":
				_scare_street(at, 18.0)
			"enemyPunch":
				var e := ev["enemy"] as Combat.Enemy
				var bat := Strikes.strike_kind(e.weapon) == "bat"
				if _blocking or combat.dodging_now():
					continue
				# The player reels by the enemy's blow (G-1301): a jab rocks, a hook staggers, a kick shoves.
				var took := MeleeFeel.taken(str(ev.get("move", "")), bat)
				Sound.melee_impact("punch", 0.85 if bat else 0.5)
				_blow_lands(at, Vector2(e.x, e.z), "bat" if bat else "punch")
				_camera_trauma(float(TRAUMA["taken_bat" if bat else "taken"]))
				CombatFx.flinch(rig.body.figure, WorldOrigin.to_scene_xz(e.x, e.z, 1.2), float(took["react"]))
				if _on_foot():
					var push := (at - Vector2(e.x, e.z)).normalized() * float(took["push"])
					rig.body.knock(Vector3(push.x, 0.0, push.y))
				_scare_street(at, 18.0)
			"playerHurt":
				hud.flash_hurt()
				Sound.cue("hurt")
			"groupCleared":
				cleared[str(ev["group"])] = true
			"civilianHit":
				var from := Vector2(float(ev["fromX"]), float(ev["fromZ"]))
				if ev.has("toX") and ev.has("toZ"):
					var hit_by := str(ev.get("move", ""))
					var puff := float(MeleeFeel.blow(hit_by)["puff"]) if MeleeFeel.BLOWS.has(hit_by) else (1.2 if bool(ev["heavy"]) else 0.95)
					_blow_lands(Vector2(float(ev["toX"]), float(ev["toZ"])), from, "punch", puff)
				var cid := int(ev["id"])
				var damage := float(ev.get("damage", 0.0))
				var weapon := str(ev.get("weapon", "fists"))
				var move := str(ev.get("move", ""))
				# The person's owner decides the reaction and voices it (`NpcReactions`, G-884).
				if railway != null and str(ev.get("source", "")) == RAIL_SOURCE:
					railway.strike_crowd(cid, from, bool(ev["heavy"]), damage, weapon, move)
				elif street_reactions != null:
					street_reactions.strike_person(cid, from, bool(ev["heavy"]), damage, weapon, move)
				_scare_street(at, 18.0)
				police.report("pedestrianAssaulted")
			"playerDied":
				# No hit-stop under the knock-out's slow motion (it keeps the scale it finds, G-1302).
				if hit_stop != null:
					hit_stop.release()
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
		"fighting": combat.is_player_fighting() or _blocking or swing.kind() != "",
		"vehicle_id": vid, "vehicle_kind": String(v.type.kind) if v != null else "",
		"half_length": v.type.spec.half_extents.z if v != null else 0.0, "impact": 0.0, "allowed_kinds": allowed}


## True on the title screen and at home: nothing chases there.
var _out_of_play := false


## The game's state (`state_changed` on an ancestor, the composition root) ends the chase on leaving
## the streets.
func _watch_the_game_state() -> void:
	var n := get_parent()
	while n != null:
		if n.has_signal(&"state_changed"):
			n.connect(&"state_changed", on_game_state)
			return
		n = n.get_parent()


## &"title" and &"home" end the police chase and its sound (owner, 8 Dec 2026: the siren was heard
## on the title screen; G-1384). The world goes on running behind the title, so silencing alone was
## undone on the next frame. An "evade" stage raises its stars again once back in play.
func on_game_state(state: StringName) -> void:
	_out_of_play = state == &"title" or state == &"home"
	if not _out_of_play or police == null:
		return
	police.clear()
	_last_objective = null
	Sound.set_police_siren(0.0)


## A stage objective that has just started may call for the police: an "evade" raises the level.
func _story_police(o: MissionData.Objective) -> void:
	if o == _last_objective or _out_of_play:
		return
	_last_objective = o
	if o != null and o.type == "evade":
		police.set_stars(maxi(police.wanted.stars, o.stars))


func _on_stage_completed(m: MissionData.Mission) -> void:
	cleared.clear()
	var line := arms.reward(m)
	if line != "":
		layer.hud.toast("Weapons", line, 3.0)


## Out of health (owner, 6 Dec 2026; G-1170): the GTA-like knock-out of `RespawnFlow` (slow
## motion, the fall, KNOCKED OUT, black), then the panel; behind the black `_ko_blackout`, on WAKE
## UP `_ko_wake` (the bill, the stage again, an autosave) at the nearest hospital.
func _knocked_out() -> void:
	swing.cancel()
	chain.reset()
	_down_now = true
	var cause := _death_cause
	_death_cause = &""
	_respawn_flow().knocked_out(_hospital(), cause)


## The player dies of something that is not a blow (G-2453; `CultureWiring.die`: &"drowned"): the
## same path as any other death, through the player's health (`Combat.hurt`, so a god-mode cheat
## still protects) to `_knocked_out`: the fall, the black, the hospital, the bill, the stage again,
## the wanted level cleared. True when the player is going down; false when nothing happened (no
## combat yet, a respawn already running, or the player cannot be hurt).
func player_died(cause: StringName) -> bool:
	if combat == null or rig == null or _respawn_flow().busy():
		return false
	_death_cause = cause
	var events := combat.hurt(Combat.PLAYER_MAX_HEALTH * 10.0)
	var dies := false
	for ev in events:
		if str(ev["type"]) == "playerDied":
			dies = true
	if not dies:
		_death_cause = &""
		return false
	_handle(events, _player_at())
	return true


## The nearest hospital to the player (`RespawnPlaces`): {x, z, name, source}.
func _hospital() -> Dictionary:
	var at := _player_at()
	var index: WorldIndex = null
	var bounds := Rect2()
	var extra_osm: Array[Dictionary] = []
	if world != null and world.source != null:
		index = world.source.index_at(at)
		bounds = world.source.get_bounds()
		if world.source is RegionalWorldSource:
			var rws := world.source as RegionalWorldSource
			for key: Vector2i in rws.tiles:
				var ti: WorldIndex = rws.tiles[key]
				if ti == index:
					continue
				for poi in ti.pois:
					if poi.kind == &"hospital":
						extra_osm.append({"x": poi.position.x, "z": poi.position.y, "name": "", "source": "osm"})
	var picked := RespawnPlaces.hospital_for(index, content.places, content.spawn, at, bounds, HospitalSites.respawn_entries(), extra_osm)
	if world != null and world.source != null and not bool(picked.get("own", false)) and str(picked.get("source", "")) in ["built", "osm"]:
		var hp := Vector2(float(picked["x"]), float(picked["z"]))
		var district_name := RespawnPlaces.district(world.source.index_at(hp), hp)
		if district_name != "":
			picked["name"] = district_name
	return picked


## Behind the knock-out's black: the fight, the police and the wanted level are gone, health back.
func _ko_blackout() -> void:
	swing.cancel()
	chain.reset()
	cleared.clear()
	combat.keep_only([])
	combat.revive()
	police.clear()


## WAKE UP (or LOAD SAVE): the hospital bill, the stage starts again, saved; the toast (`toast`
## false when another screen takes over) and `knocked_out`.
func _ko_wake(place: String, toast: bool) -> void:
	var session := layer.session
	var bill := session.runner.charge(HOSPITAL_BILL)
	session.cancel_job()
	session.runner.restart_stage()
	session.save()
	_autosave("knocked_out")
	police.clear()
	if toast:
		layer.hud.toast(Tr.t(_respawn_flow().title_key), Tr.t("toast.ko_woke", [place, MissionSession.rupees(bill)]) if bill > 0 else Tr.t("toast.ko_woke_free", [place]), 4.5)
	knocked_out.emit(bill)


## The save slots' rolling autosave after a respawn (G-1163, `SaveStore.autosave`); the session's
## own save is written just before.
func _autosave(reason: String) -> void:
	SaveStore.autosave(reason)


## Busted (the police decided): the fine, the weapons and the stage at once; `RespawnFlow` shows
## BUSTED over the frozen frame and WALK OUT lets the player go outside the station (G-1170).
func _on_busted(fine: int, stars: int, at: Vector2, yaw: float) -> void:
	swing.cancel()
	var session := layer.session
	var paid := session.runner.charge(fine)
	arms.confiscate()
	session.cancel_job()
	session.runner.restart_stage()
	session.save()
	_autosave("busted")
	cleared.clear()
	combat.keep_only([])
	combat.revive()
	police.clear()
	var index: WorldIndex = world.source.index_at(at) if world != null and world.source != null else null
	var district := RespawnPlaces.district(index, at)
	var station := Tr.t("busted.station_at", [district]) if district != "" else Tr.t("busted.station")
	var fine_text := Tr.t("ko.bill_amount", [MissionSession.rupees(paid)]) if paid > 0 else Tr.t("busted.no_money")
	_bust_toast = [Tr.t("busted.title"), Tr.t("toast.busted_detail", ["★".repeat(stars), fine_text, station])]
	_respawn_flow().busted(stars, fine_text, at, yaw, station)
	busted.emit(paid, stars)


var _bust_toast: Array[String] = []
var _flow: RespawnFlow = null


## The respawn flow (G-1170), made on first use.
func _respawn_flow() -> RespawnFlow:
	if _flow == null:
		_flow = RespawnFlow.make(self)
		add_child(_flow)
	return _flow


## WALK OUT: outside the station, the arrest's toast.
func _walk_out_toast() -> void:
	if _bust_toast.size() == 2:
		layer.hud.toast(_bust_toast[0], _bust_toast[1], 5.0)
	_bust_toast = []


## The first message of a NEW GAME, as the eyes open: the first objective.
func _opening_toast() -> void:
	var o := layer.session.objective()
	layer.hud.toast(Tr.t("wake.opening_title"), Tr.src(o.label) if o != null else "", 4.0)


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
	# The first frame of play opens with the wake-up (G-1170).
	_respawn_flow().arm_opening()


# --- Each frame -----------------------------------------------------------------------------

func _process(dt: float) -> void:
	if rig == null:
		return
	_hook_obstacles()
	var at := _player_at()
	arms.draw(dt, at)
	dropped.draw(dt, at)
	brawls.draw(dt, at)
	# A box carried on foot for a goods objective with no vehicle (`carryPose`).
	var goods := layer.session.goods_scene()
	var carry := not goods.is_empty() and str(goods.get("kind", "")) == "" and _on_foot()
	if carry != _carrying:
		_carrying = carry
		CombatFx.carry(rig.body.figure, carry, &"box")
	hud.set_health(combat.health / Combat.PLAYER_MAX_HEALTH)
	if layer != null and layer.session != null:
		if not layer.on_healed.is_valid():
			layer.on_healed = func(h: float) -> void: combat.health = clampf(h, 0.0, Combat.PLAYER_MAX_HEALTH)
		if layer.hud == null or not layer.hud.dialog_open():
			layer.session.health = combat.health
	hud.set_wanted(police.wanted.stars, police.wanted.seen)
	var a := combat.arsenal
	var gun := str(a.gun()["id"])
	# FIRE only with a loaded gun drawn; the weapon pill is DRAW while the hands are free, then the
	# drawn gun's name and rounds (a tap takes out the next weapon, and after the last puts it away),
	# HOLSTER when nothing else follows (owner, 7 Dec 2026).
	var drawn_gun := arms.gun_drawn()
	var can_draw := not arms.drawable().is_empty()
	var pill := Tr.t("ctl.draw")
	if arms.drawn != "":
		var list := arms.drawable()
		var last := list.find(arms.drawn) == list.size() - 1
		if last:
			pill = Tr.t("ctl.holster")
		elif drawn_gun:
			pill = "%s %d" % [ArmsWiring.short_label(gun).to_upper().left(7), a.loaded(gun)]
		else:
			pill = StreetBrawls.label(arms.drawn).to_upper().left(7)
	if _jack == null or not _jack.in_fight():
		rig.controls.set_weapons(Tr.t("ctl.swing") if Strikes.strike_kind(arms.drawn) == "bat" else Tr.t("ctl.hit"), drawn_gun, pill, can_draw and _on_foot())
	var show := arms.shown(swing.kind() == "bat" or FightProps.is_prop(swing.kind())) if _on_foot() else ""
	if show != _shown:
		_shown = show
		CombatFx.hold(rig.body.figure, StringName(show))
	# The guns carried on the body (13 Dec 2026): a sidearm on the hip, a long gun on the back.
	var carried := arms.carried() if _on_foot() else {"hip": "", "back": ""}
	if carried != _carried and rig.body.figure != null and rig.body.figure.poser != null:
		_carried = carried
		CombatFx.holsters(rig.body.figure, StringName(str(carried["hip"])), StringName(str(carried["back"])))
	# The weapon in hand and its rounds on the HUD.
	var held_gun := Weapons.is_gun(arms.drawn)
	hud.badge.show_weapon(arms.drawn if _on_foot() else "", ArmsWiring.short_label(arms.drawn), held_gun, a.loaded(arms.drawn) if held_gun else 0,
		a.reserve(arms.drawn) if held_gun else 0, a.reload_progress() if held_gun and a.reloading() == arms.drawn else 1.0)
	fighters.frozen = hit_stop != null and hit_stop.active()
	# The crosshair where the shot will go, while aiming (G-1031).
	var aim := gunplay.crosshair(hud.crosshair.get_viewport_rect().size.y) if hud.crosshair.is_inside_tree() else {}
	if aim.is_empty():
		hud.crosshair.hide_now()
	else:
		if not hud.crosshair.visible:
			# A long brief in the middle of the screen would sit over the crosshair.
			layer.hud.fade_toast()
		hud.crosshair.show_at(aim["point"] as Vector2, float(aim["gap"]), bool(aim["on_enemy"]))


## Traffic and walkers keep clear of the police cars: they are added to the street life's obstacle
## sources (G-1162). Before, they were wrapped round `CityLife.extra_obstacles` here, and the railway,
## wired in a later loading step, set `extra_obstacles` to its level crossings and dropped them: in
## the game as loaded walkers and traffic did not see police cars at all (the owner's play test of
## 6 Dec 2026: "NPCs walk into cars, like police cars"). The cars' boxes also part walkers and the
## crowd from them after each AI step (`AgentSystem.part_from_boxes`).
func _hook_obstacles() -> void:
	if _obstacles_hooked or life == null:
		return
	_obstacles_hooked = true
	# Police cars brake for AI traffic and never stand inside it (G-992).
	police.traffic_ahead = life.traffic_clear_ahead
	life.add_obstacles(police.obstacles, police.boxes)
	life.add_obstacles(_fighter_circles)
	extras.bikes.traffic_ahead = life.traffic_clear_ahead
	life.add_obstacles(extras.bikes.obstacles, extras.bikes.boxes)


func _fighter_circles() -> PackedVector3Array:
	# Fighters on their feet: traffic stops for them and people go round them (G-1969).
	var out := PackedVector3Array()
	for e in combat.enemies:
		if e.health > 0.0 and e.floored <= 0.0:
			out.append(Vector3(e.x, e.z, 0.35))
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
	for id in Weapons.ids():
		if combat.arsenal.has(id):
			owned.append(id)
	return {"health": combat.health, "ammo": combat.ammo, "enemies": enemies, "crews": crews, "weapon": str(combat.arsenal.gun()["id"]),
		"weapons": owned, "weapon_ammo": ammo, "shown": _shown, "stars": police.wanted.stars, "seen": police.wanted.seen,
		"cars": police.cars(), "officers": police.officers().size(), "last_bust": police.last_bust, "last_crime": police.last_crime}


# --- Draw and holster, the carjack duel (7 Dec 2026) ----------------------------------------------

## The wheel, a number key or the mouse wheel took out `id` ("" hands free), with the same sound and
## note as DRAW (13 Dec 2026).
func _draw_to(id: String) -> void:
	if arms.drawn == id:
		return
	arms.draw_to(id)
	_announce(arms.drawn)


## DRAW / HOLSTER pressed (G-1340): the next weapon out, or hands free after the last; the sound and a
## short note of what is in hand.
func _draw_next() -> void:
	_announce(arms.draw_next())


func _announce(now: String) -> void:
	Sound.cue("select")
	if now == "":
		layer.hud.toast(Tr.t("toast.holstered"), Tr.t("toast.holstered_detail"), 1.2)
	elif Weapons.is_gun(now):
		layer.hud.toast(ArmsWiring.label(now), Tr.t("toast.drawn_rounds", [combat.arsenal.ammo_of(now)]), 1.2)
	else:
		layer.hud.toast(StreetBrawls.label(now), Tr.t("toast.drawn_melee"), 1.2)


## While the pulled driver's duel is on (G-1341), the fight's presses are kept for it until its step
## reads them: HIT punches, KICK (K, or the weapon pill relabelled KICK), DODGE (X, or JUMP relabelled
## DODGE), BLOCK held (B, or FIRE relabelled BLOCK).
func _latch_duel(reads: bool) -> void:
	if _jack == null or not _jack.in_fight():
		_duel_hit = false
		_duel_kick = false
		_duel_dodge = false
		_duel_block = false
		return
	if rig.controls.consume_hit() or (reads and Input.is_action_just_pressed(&"player_hit")):
		_duel_hit = true
	if rig.controls.consume_weapon() or (reads and Input.is_action_just_pressed(&"player_kick")):
		_duel_kick = true
	if rig.controls.consume_jump() or (reads and (Input.is_action_just_pressed(&"player_dodge") or Input.is_action_just_pressed(&"player_jump"))):
		_duel_dodge = true
	_duel_block = rig.controls.fire_held or (reads and Input.is_action_pressed(&"player_block"))


## The player pushes the stick: the touch stick, else (when this rig reads the devices) the pad past
## its drift or the keys. A carjack holding them at the door lets them walk away
## (`Carjacking._walk_away_step`).
func _wants_to_walk() -> bool:
	if rig.controls.move.length() >= 0.5:
		return true
	if not rig.reads_devices:
		return false
	var keys := Input.get_vector(&"player_left", &"player_right", &"player_back", &"player_forward")
	return keys.length() >= 0.5 or ControlActions.pad_move().length() >= 0.5


## A blow of the duel met the other fighter (or their guard): the puff, the impact, and the camera's
## shake when the player is the one hit.
func _duel_hit_fx(at: Vector3, from: Vector3, by_player: bool, heavy: bool, blocked: bool) -> void:
	var n := Vector3(from.x - at.x, 0.0, from.z - at.z).normalized()
	CombatFx.puff(puffs, at, n, 0.8 if blocked else (1.3 if heavy else 1.0))
	if blocked:
		Sound.cue("block")
	else:
		Sound.melee_impact("punch", 0.8 if heavy else 0.55)
	if by_player:
		if not blocked:
			_camera_trauma(0.12)
			if hit_stop != null:
				hit_stop.stop(0.04)
	else:
		_camera_trauma(float(TRAUMA["blocked"]) if blocked else float(TRAUMA["taken_bat" if heavy else "taken"]))
		if not blocked:
			hud.flash_hurt()


# --- Vehicle blasts (G-1320) -------------------------------------------------------------------

## The last blast as it was applied (tests): {inside, distance, damage, killed}.
var last_blast: Dictionary = {}


## A vehicle exploded at scene point `at` (`DrivingWiring.exploded`, connected by the composition
## root; the owner's play test of 7 Dec 2026: "when the blast happens I expect the player to die and
## come back from the hospital; this is for all the blasts"). `BlastRules` decides: the player
## inside it or within `LETHAL_REACH` takes more than any health, so the existing knock-out runs
## (`_handle`'s `playerDied` -> `_knocked_out` -> `RespawnFlow`, once: the flow makes the player
## invulnerable); further out a wound falling to nothing at `WOUND_REACH`. Fighters and officers on
## foot (`Combat.blast`), officers still in a police car (`PoliceWiring.blast`) and the street's
## walkers and crowd adults (`StreetReactions.blast`) within reach die or are knocked down; children
## are never where anything can hurt them.
func blast(node: Node3D, at: Vector3) -> void:
	if combat == null or rig == null:
		return
	var inside := false
	var player := rig.body.global_position
	if driving != null:
		if driving.mode() == &"driving" and driving.vehicle != null:
			player = driving.vehicle.global_position
			inside = driving.vehicle == node
		elif driving.mode() == &"boarding" and driving.boarding_vehicle == node:
			inside = true
	var d := Vector2(player.x - at.x, player.z - at.z).length()
	var damage := BlastRules.person_damage(d, inside)
	var events: Array[Dictionary] = []
	if damage > 0.0:
		events.append_array(combat.hurt(damage))
	var w := WorldOrigin.to_world(at)
	events.append_array(combat.blast(w.x, w.y, BlastRules.WOUND_REACH, func(m: float) -> float: return BlastRules.person_damage(m)))
	var killed := police.blast(w, BlastRules.LETHAL_REACH)
	if street_reactions != null:
		street_reactions.blast(w, BlastRules.LETHAL_REACH, BlastRules.WOUND_REACH)
	if railway != null:
		railway.disturb_near(w, 30.0)
	last_blast = {"inside": inside, "distance": d, "damage": damage, "killed": killed}
	_handle(events, w)


## A round from the flyable helicopter's nose gun landed at scene point `to` (G-1920, `FlightWiring`).
## Fighters and officers on foot within the round's splash are wounded through `Combat.blast` (the
## existing damage rules, so knock-downs, deaths and the groups' reactions all apply); a police car
## it met takes the damage as on foot; gunfire is reported to the police (wanted rules) and scatters
## the street. Walkers and the crowd are never hurt by it (no children near anything that hurts).
func air_shot(from: Vector3, to: Vector3, met: Object = null) -> void:
	if combat == null:
		return
	var f := WorldOrigin.to_world(from)
	var w := WorldOrigin.to_world(to)
	_air_base = HeliGun.damage_at_range(from.distance_to(to))
	var events: Array[Dictionary] = combat.blast(w.x, w.y, HeliGun.SPLASH, _air_splash)
	_handle(events, w)
	Sound.cue("shot")
	_shots.append(Vector3(f.x, f.y, 0.0))
	police.gunfire(f, w)
	if met != null and not police.shoot_car(met, _air_base):
		if extras.bikes.shoot(met, _air_base, police.wanted.stars):
			police.report("officerAssaulted")
	_scare_street(f, 26.0)


func _air_splash(m: float) -> float:
	return HeliGun.splash(_air_base, m)


# --- The helicopter and the motorbikes (G-1500, G-1501) -----------------------------------------

## Hooks `PoliceExtras` to the world, the police, the shots' effects, the hurt and the HUD.
func _prepare_extras(holder: Node) -> String:
	extras.hurt_player = func(d: float) -> void: _handle(combat.hurt(d), _player_at())
	extras.toast = func(t: String, d: String, s: float) -> void: layer.hud.toast(t, d, s)
	return await extras.prepare(holder, world, load_models, gunplay.fx, puffs, fighters.pool)
