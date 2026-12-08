class_name StreetBrawls
extends Node3D
## Street fights with the street's hard cases (decisions G-1600…G-1603; the owner, 8 Dec 2026: "make
## street fights rugged and engaging"). Composition glue around the fight rules (`Combat`, whose
## hard-case rules are `StreetToughs` and whose props are `FightProps`):
##
## - **Trouble** (`_between_steps`): now and then a street rowdy picks a fight with the player, with
##   one or two mates from near by (`StreetToughs` "rowdy": props, they surround); running into a
##   short-tempered walker (an auto driver squares up as "auto_driver": a chappal thrown first) does
##   it too. They are walkers lent through `StreetReactions.lend_walker` into one group
##   (`CivilianDefenders.join_trouble`): they walk up and square up (`enemyTaunt`); walking away lets
##   it go, the first blow either way starts it. Only on foot, not wanted, no fight or story/job
##   fight on, and at most `trouble_cap` (2 on the phone presets, from the fighters' cap) at once.
## - **What is at hand**: when trouble starts, two street props lie near the player
##   (`DroppedWeapons`, walked over to take with the hands free); a fighter who gives up, is knocked
##   out or is shot drops theirs; a thrown chappal lies where it lands.
## - **The tell**: an amber chevron over a fighter winding up a blow (red for a heavy prop or from
##   behind), growing as the blow comes, so the player can dodge or block; a blocked blow shows the
##   fighter's guard.
## - **Cash**: a knocked-down hard case may drop a few rupees (`StreetToughs.cash_of`, less than a
##   job pays); walked over on foot it is the player's (`MissionRunner.earn`), and if a bystander or
##   the police saw, it is reported (`looting`).
## - **Sounds**: a prop's own sound where it hits (`PropSounds`), a crack when one breaks.
## Children are never in any of it: only grown men of the trouble cast are lent (minors refused
## twice), and fights keep children away (`FightSafety`).

const TELLS := 4
const TELL_REACH := 18.0
const TELL_HEIGHT := 2.15
## The tell's colours: the game's amber, and red for a heavy blow.
const TELL_COLOUR := Color("#ffb703")
const TELL_HEAVY := Color("#e8483a")
## Running into a walker this close at this speed may start trouble.
const BUMP_REACH := 0.9
const BUMP_SPEED := 3.0
## Of the courage of someone run into, this share starts trouble (`NpcRules.courage_of`).
const BUMP_SHARE := 0.7
## Seconds between chances of rowdies picking a fight (a random time in the range), and the
## chance each time.
const TROUBLE_EVERY := Vector2(150.0, 300.0)
const TROUBLE_CHANCE := 0.5
## Where the rowdies' leader is found (metres from the player) and how near his mates are.
const LEADER_FROM := 8.0
const LEADER_TO := 32.0
const MATES_REACH := 7.0
## Street props that may lie at hand when trouble starts.
const AT_HAND: Array[String] = ["stool", "broom", "umbrella", "tiffin", "racket", "chappal", "banana_stem", "dried_fish",
	"coconut", "mop", "cooker_pot", "pillow", "bucket", "chapati_pin"]
const AT_HAND_COUNT := 4
## Seconds between bonus prop drops while a brawl stays active.
const MID_FIGHT_DROP_EVERY := 7.5
## Seconds a prop the player let go cannot be picked up again (it lies at their feet).
const DROP_WAIT := 2.0
const DRAW_REACH := 60.0
## Each prop's name in the catalogs (written out so the catalog check sees every key).
const PROP_KEYS := {"broom": "prop.broom", "ladle": "prop.ladle", "pan": "prop.pan", "chappal": "prop.chappal",
	"umbrella": "prop.umbrella", "racket": "prop.racket", "stool": "prop.stool", "tiffin": "prop.tiffin",
	"dried_fish": "prop.dried_fish", "banana_stem": "prop.banana_stem", "coconut": "prop.coconut",
	"mop": "prop.mop", "cooker_pot": "prop.cooker_pot", "pillow": "prop.pillow", "bucket": "prop.bucket",
	"chapati_pin": "prop.chapati_pin"}
## Brawl level-up titles and unlock descriptions (explicit keys for the i18n scanner).
const SKILL_TITLES := {1: "brawl.skill.1", 2: "brawl.skill.2", 3: "brawl.skill.3", 4: "brawl.skill.4", 5: "brawl.skill.5"}
const SKILL_DETAILS := {1: "brawl.skill_detail.1", 2: "brawl.skill_detail.2", 3: "brawl.skill_detail.3",
	4: "brawl.skill_detail.4", 5: "brawl.skill_detail.5"}

var combat: Combat
var fighters: Fighters
var dropped: DroppedWeapons
var defenders: CivilianDefenders
var police: PoliceWiring
var arms: ArmsWiring
var layer: MissionsLayer
var life: CityLife = null
var street: StreetReactions = null
var rig: PlayerRig = null
## Nothing solid between two world points (the combat wiring's ray).
var line_clear: Callable = Callable()
## Whether trouble may start now beyond the rules here (the combat wiring: no story/job fight).
var quiet_now: Callable = Callable()
var load_models := true
## Trouble-makers out at once (`CivilianDefenders.trouble_cap`).
var trouble_cap := 3
## Cash lying: [{x, z, y, amount, left}] world metres, y the ground's scene height.
var cash: Array[Dictionary] = []
var stats := {"troubles": 0, "bumps": 0, "scattered": 0, "cash_dropped": 0, "cash_picked": 0, "rupees": 0, "looting_seen": 0, "props_broken": 0, "tells": 0}
var _trouble_in := 200.0
var _brawl_drop_in := 0.0
var _rng := RandomNumberGenerator.new()
var _bumped: Dictionary[int, bool] = {}
var _on_foot := true
var _player_speed := 0.0
var _at := Vector2.ZERO
var _scatter_at := Vector2.INF
var _tells: Array[MeshInstance3D] = []
var _flying: Array[MeshInstance3D] = []
var _cash_views: Array[Node3D] = []
var _guarding: Dictionary[int, bool] = {}
var _players: Array[AudioStreamPlayer3D] = []
var _next_player := 0
var _spin := 0.0
var _warm_task := -1


static func make(rules: Combat, figures: Fighters, drops: DroppedWeapons, lent: CivilianDefenders, cops: PoliceWiring, weapons: ArmsWiring, missions: MissionsLayer) -> StreetBrawls:
	var b := StreetBrawls.new()
	b.name = "StreetBrawls"
	b.combat = rules
	b.fighters = figures
	b.dropped = drops
	b.defenders = lent
	b.police = cops
	b.arms = weapons
	b.layer = missions
	b._rng.seed = 16001
	return b


## The name of weapon or prop `id` to show (props through the catalogs; the table's weapons keep
## their names as before).
static func label(id: String) -> String:
	if FightProps.is_prop(id):
		return Tr.t(str(PROP_KEYS.get(id, id)))
	return str(Weapons.spec(id)["name"]) if Weapons.is_weapon(id) else id


## Loading work: hooks, and the props' sounds rendered on a worker thread.
func prepare(streets: CityLife, reactions: StreetReactions, player: PlayerRig) -> void:
	life = streets
	street = reactions
	rig = player
	defenders.trouble_cap = trouble_cap
	if life != null:
		life.between_steps.connect(_between_steps)
	dropped.may_take = _may_take
	dropped.picked.connect(_on_picked)
	arms.prop_dropped.connect(_on_prop_dropped)
	_warm_task = WorkerThreadPool.add_task(func() -> void: PropSounds.warm(), false, "prop sounds")
	if load_models:
		for i in 3:
			var p := AudioStreamPlayer3D.new()
			p.bus = &"World"
			p.unit_size = 6.0
			p.max_distance = 45.0
			add_child(p)
			_players.append(p)


func _exit_tree() -> void:
	if _warm_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_warm_task)
		_warm_task = -1


## The fighters' cap sets how many may make trouble at once (the phone presets: 2).
func set_fighter_cap(cap: int) -> void:
	trouble_cap = 2 if cap <= 10 else StreetToughs.GROUP_MAX
	defenders.trouble_cap = trouble_cap


# --- Picking props up and letting go -------------------------------------------------------------

## A street prop is taken only with the hands free of a gun and of another prop (walking through a
## fight with a gun out does not swap it for a fish); anything else as before.
func _may_take(weapon: String) -> bool:
	if not FightProps.is_prop(weapon):
		return true
	return combat.arsenal.prop == "" and not arms.gun_drawn()


func _on_picked(weapon: String, _added: int) -> void:
	if FightProps.is_prop(weapon):
		arms.take_out(weapon)


func _on_prop_dropped(prop: String) -> void:
	var at := _at
	if rig != null:
		at = WorldOrigin.to_world(rig.body.global_position)
		var fwd := Vector2(-sin(rig.body.yaw), -cos(rig.body.yaw))
		at += fwd * 0.6
	dropped.drop(prop, 0, at.x, at.y, _ground(at.x, at.y), DROP_WAIT)


func _ground(x: float, z: float) -> float:
	return float(fighters.ground_y.call(x, z)) if fighters.ground_y.is_valid() else 0.0


# --- Trouble -------------------------------------------------------------------------------------

## Whether trouble may start now: on foot, not wanted, no fight on (no fighter alerted, no one lent),
## nothing else saying no.
func may_start() -> bool:
	if not _on_foot or police.wanted.stars > 0 or not defenders.groups().is_empty():
		return false
	if quiet_now.is_valid() and not bool(quiet_now.call()):
		return false
	for e in combat.enemies:
		if e.health > 0.0 and e.alerted and not e.calm:
			return false
	return true


## Each fixed step (after the fight's): timers, the cash walked over.
func step(dt: float, at: Vector2, on_foot: bool, speed: float) -> void:
	_at = at
	_on_foot = on_foot
	_player_speed = speed
	_trouble_in -= dt
	if on_foot and combat != null and dropped != null and not combat.enemies.is_empty():
		_brawl_drop_in -= dt
		if _brawl_drop_in <= 0.0:
			_brawl_drop_in = MID_FIGHT_DROP_EVERY
			if dropped.drops.size() < 6 and _active_brawl_near(at):
				_scatter_count(at, 2)
	else:
		_brawl_drop_in = 3.0
	for i in range(cash.size() - 1, -1, -1):
		var c := cash[i]
		c["left"] = float(c["left"]) - dt
		if float(c["left"]) <= 0.0:
			cash.remove_at(i)
			continue
		if on_foot and Vector2(float(c["x"]), float(c["z"])).distance_to(at) <= StreetToughs.CASH_RADIUS:
			cash.remove_at(i)
			_take_cash(int(c["amount"]), at)


func _take_cash(amount: int, at: Vector2) -> void:
	stats["cash_picked"] = int(stats["cash_picked"]) + 1
	stats["rupees"] = int(stats["rupees"]) + amount
	if layer != null and layer.session != null:
		layer.session.runner.earn(float(amount))
		layer.session.save()
	Sound.cue("cash")
	# Picking a downed man's pocket is a crime when someone sees it (G-1601).
	var seen := police.seen_now or (police.bystanders_see.is_valid() and bool(police.bystanders_see.call(at)))
	if seen:
		stats["looting_seen"] = int(stats["looting_seen"]) + 1
		police.report("looting", true)
	if layer != null and layer.hud != null:
		layer.hud.toast(Tr.t("brawl.cash", [amount]), Tr.t("brawl.cash_seen") if seen else Tr.t("brawl.cash_detail"), 2.4)


## Between the AI's steps (the only time walkers may be read or lent): a bump, or the timer's turn.
func _between_steps(_dt: float) -> void:
	if street == null or life == null or life.population == null or life.cast == null:
		return
	if not may_start():
		return
	var walkers := life.population.walkers
	var yaw := rig.body.yaw if rig != null else 0.0
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	if _player_speed >= BUMP_SPEED:
		for a in walkers.agents:
			if not a.active or life.downed.has(a.id) or _bumped.has(a.id):
				continue
			var d := a.pos - _at
			if d.length() > BUMP_REACH or d.dot(fwd) < 0.0:
				continue
			_bumped[a.id] = true
			if _bump(a.id):
				return
	if _trouble_in > 0.0:
		return
	_trouble_in = _rng.randf_range(TROUBLE_EVERY.x, TROUBLE_EVERY.y)
	if _rng.randf() < TROUBLE_CHANCE:
		start_rowdies()


## Someone the player ran into may take offence (by their courage): he squares up alone, as who
## he is (an auto driver throws his chappal first).
func _bump(id: int) -> bool:
	var who := life.cast.walker(id)
	if not _trouble_person(who):
		return false
	var entry := life.cast.entry(who)
	if NpcRules.roll(id, 11) >= NpcRules.courage_of(who, entry) * BUMP_SHARE:
		return false
	var profile := "auto_driver" if StreetToughs.profile_of(who) == "auto_driver" else "rowdy"
	var group := defenders.new_trouble_group()
	if not street.lend_walker(id, _via(group, profile)):
		return false
	stats["bumps"] = int(stats["bumps"]) + 1
	_started(group)
	return true


## A rowdy and up to two mates near him pick a fight with the player. True when anyone did.
func start_rowdies() -> bool:
	if street == null or life == null or life.population == null:
		return false
	var walkers := life.population.walkers
	var leader := -1
	var best := INF
	for a in walkers.agents:
		if not a.active or life.downed.has(a.id) or walkers.is_held(a):
			continue
		var d := a.pos.distance_to(_at)
		if d < LEADER_FROM or d > LEADER_TO or not _trouble_person(life.cast.walker(a.id)):
			continue
		if d < best:
			best = d
			leader = a.id
	if leader < 0:
		return false
	var at := walkers.agents[leader].pos
	var crew: Array[int] = [leader]
	for a in walkers.agents:
		if crew.size() >= trouble_cap:
			break
		if a.id == leader or not a.active or life.downed.has(a.id) or walkers.is_held(a):
			continue
		if a.pos.distance_to(at) <= MATES_REACH and _adult_man(life.cast.walker(a.id)):
			crew.append(a.id)
	var group := defenders.new_trouble_group()
	var via := _via(group, "rowdy")
	var n := 0
	for id in crew:
		if street.lend_walker(id, via):
			n += 1
	if n == 0:
		return false
	stats["troubles"] = int(stats["troubles"]) + 1
	_started(group)
	return true


func _via(group: String, profile: String) -> Callable:
	return func(who: StringName, id: int, person: String, at: Vector2, y: float, heading: float, _health: float, _weapon: String) -> bool:
		return defenders.join_trouble(group, profile, who, id, person, at, y, heading)


## A grown man of the trouble cast (never a minor: `CastPicker.is_minor`).
func _trouble_person(who: String) -> bool:
	return StreetToughs.TROUBLE_CAST.has(who) and _adult_man(who)


func _adult_man(who: String) -> bool:
	if who == "" or life.cast == null:
		return false
	var e := life.cast.entry(who)
	return not FightSafety.protected(who, e) and not CastPicker.is_minor(e) and str(e.get("sex", "")) == "male" and NpcRules.courage_of(who, e) > 0.0


## Trouble began: what is at hand lies near the player, and the HUD says what is going on.
func _started(_group: String) -> void:
	_scatter(_at)
	if layer != null and layer.hud != null:
		layer.hud.toast(Tr.t("brawl.trouble"), Tr.t("brawl.trouble_detail"), 3.2)


## `AT_HAND_COUNT` street props on clear ground 2.5 to 5 m round `at`.
func _scatter(at: Vector2) -> void:
	if _scatter_at != Vector2.INF and _scatter_at.distance_to(at) < 12.0:
		return
	_scatter_at = at
	_scatter_count(at, AT_HAND_COUNT)


func _scatter_count(at: Vector2, target_count: int) -> void:
	var placed := 0
	for k in target_count * 4:
		if placed >= target_count:
			break
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(2.5, 5.0)
		var p := at + Vector2(-sin(ang), -cos(ang)) * r
		if line_clear.is_valid() and not bool(line_clear.call(at, p)):
			continue
		var prop := AT_HAND[_rng.randi() % AT_HAND.size()]
		dropped.drop(prop, 0, p.x, p.y, _ground(p.x, p.y))
		placed += 1
		stats["scattered"] = int(stats["scattered"]) + 1


func _active_brawl_near(at: Vector2) -> bool:
	for e in combat.enemies:
		if e.health > 0.0 and Vector2(e.x, e.z).distance_to(at) <= 18.0:
			return true
	return false


# --- What the fight did --------------------------------------------------------------------------

## The step's fight events (after the combat wiring's own handling).
func handle(events: Array[Dictionary], at: Vector2) -> void:
	for ev in events:
		match str(ev["type"]):
			"enemyHit", "enemyBlocked":
				var w := str(ev.get("weapon", ""))
				if FightProps.is_prop(w):
					var he := ev["enemy"] as Combat.Enemy
					_prop_sound(FightProps.sound(w), Vector2(he.x, he.z), 1.0 if str(ev["type"]) == "enemyHit" else 0.6)
				elif str(ev["type"]) == "enemyBlocked":
					# A fist on a raised guard: a dull knock, not the body blow.
					Sound.cue("thud")
			"civilianHit":
				var cw := str(ev.get("weapon", ""))
				if FightProps.is_prop(cw) and ev.has("toX"):
					_prop_sound(FightProps.sound(cw), Vector2(float(ev["toX"]), float(ev["toZ"])), 1.0)
			"enemyPunch":
				var pe := ev["enemy"] as Combat.Enemy
				if FightProps.is_prop(pe.weapon):
					_prop_sound(FightProps.sound(pe.weapon), at, 0.9)
			"propHitPlayer":
				_prop_sound("slap", at, 1.0)
			"enemyDropped":
				var x := float(ev["x"])
				var z := float(ev["z"])
				dropped.drop(str(ev["weapon"]), 0, x, z, _ground(x, z))
			"propLanded":
				var lx := float(ev["x"])
				var lz := float(ev["z"])
				dropped.drop(str(ev["prop"]), 0, lx, lz, _ground(lx, lz), 0.6)
			"propBroke":
				stats["props_broken"] = int(stats["props_broken"]) + 1
				_prop_sound("crack", at, 1.0)
				if layer != null and layer.hud != null:
					layer.hud.toast(Tr.t("brawl.broke", [label(str(ev["prop"]))]), "", 1.6)
			"propThrown":
				_prop_sound("swish", at, 0.7)
			"cashDropped":
				var cx := float(ev["x"])
				var cz := float(ev["z"])
				cash.append({"x": cx, "z": cz, "y": _ground(cx, cz), "amount": int(ev["amount"]), "left": StreetToughs.CASH_STAY})
				stats["cash_dropped"] = int(stats["cash_dropped"]) + 1
				while cash.size() > StreetToughs.CASH_MAX:
					cash.remove_at(0)
			"enemyTaunt", "enemyTauntOver":
				_voice(ev["enemy"] as Combat.Enemy, NpcReactions.SHOUT)
			"enemyGaveUp":
				_voice(ev["enemy"] as Combat.Enemy, NpcReactions.PANIC)
			"enemyWindup":
				stats["tells"] = int(stats["tells"]) + 1
			"massSkill":
				_prop_sound("boing", at, 1.0)
			"brawlLevelUp":
				var lvl := clampi(int(ev.get("level", 1)), 1, 5)
				Sound.cue("cash")
				if layer != null and layer.hud != null:
					layer.hud.toast(Tr.t("brawl.skill_up", [lvl, Tr.t(str(SKILL_TITLES.get(lvl, "brawl.skill.1")))]), Tr.t(str(SKILL_DETAILS.get(lvl, "brawl.skill_detail.1"))), 3.4)


func _voice(e: Combat.Enemy, kind: String) -> void:
	if e == null:
		return
	var pitch := 1.0
	var person := fighters.person_for(e)
	if life != null and life.cast != null and person != "":
		var entry := life.cast.entry(person)
		pitch = NpcReactions.voice_pitch(str(entry.get("sex", "")), str(entry.get("age", "")), CombatWiring.FIGHTER_SPEAKER + e.id)
	Sound.npc_react(kind, WorldOrigin.to_scene_xz(e.x, e.z, _ground(e.x, e.z) + 1.5), pitch, CombatWiring.FIGHTER_SPEAKER + e.id)


func _prop_sound(material: String, at: Vector2, gain: float) -> void:
	if _players.is_empty() or not Sound.enabled:
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = PropSounds.stream(material)
	p.volume_linear = gain
	p.pitch_scale = 0.94 + _rng.randf() * 0.12
	p.global_position = WorldOrigin.to_scene_xz(at.x, at.y, _ground(at.x, at.y) + 1.2)
	p.play()


# --- Drawing -------------------------------------------------------------------------------------

## Each frame: the tells over fighters winding up, the guard of one who blocked, chappals in flight,
## cash lying near the player.
func draw(dt: float, at: Vector2) -> void:
	if not load_models:
		return
	_spin += dt
	_draw_tells(at)
	_draw_flying()
	_draw_cash(at)


## The chevron over each fighter winding up near the player: amber, red for a heavy prop's swing, a
## throw or a blow from behind; it grows as the blow comes.
func _draw_tells(at: Vector2) -> void:
	var shown := 0
	for e in combat.enemies:
		var v := fighters.view_of(e)
		if v != null:
			var guard := e.guard_up > 0.0
			if guard != _guarding.get(e.id, false):
				_guarding[e.id] = guard
				CombatFx.block(v, guard)
		if e.windup < 0.0 or e.health <= 0.0 or v == null or not v.visible or shown >= TELLS:
			continue
		if Vector2(e.x, e.z).distance_to(at) > TELL_REACH:
			continue
		var t := _tell(shown)
		var k := clampf(1.0 - e.windup / maxf(0.01, e.windup_total), 0.0, 1.0)
		var heavy := e.throwing or e.weapon == "bat" or FightProps.floors(e.weapon) or (FightProps.is_prop(e.weapon) and FightProps.enemy_windup(e.weapon) >= 0.1)
		(t.material_override as StandardMaterial3D).albedo_color = TELL_HEAVY if heavy else TELL_COLOUR
		t.visible = true
		t.scale = Vector3.ONE * (0.8 + 0.5 * k)
		t.global_position = v.global_position + Vector3(0.0, TELL_HEIGHT * v.scale.y, 0.0)
		shown += 1
	for i in range(shown, _tells.size()):
		_tells[i].visible = false
	for id: int in _guarding.keys():
		var alive := false
		for e in combat.enemies:
			if e.id == id:
				alive = true
				break
		if not alive:
			_guarding.erase(id)


func _tell(i: int) -> MeshInstance3D:
	while _tells.size() <= i:
		var m := MeshInstance3D.new()
		m.name = "Tell_%d" % _tells.size()
		m.mesh = _tell_mesh()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.render_priority = 2
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_tells.append(m)
	return _tells[i]


static var _chevron: ArrayMesh = null


## A downward chevron with a dark rim, about 40 cm across (readable at 915 px wide from the chase camera) (vertex colours: the rim dark, the fill
## white, tinted by the material's colour).
static func _tell_mesh() -> ArrayMesh:
	if _chevron != null:
		return _chevron
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var rim := Color(0.08, 0.06, 0.04, 0.85)
	var fill := Color(1.0, 1.0, 1.0, 1.0)
	for tri: Array in [[0.24, 0.0, rim], [0.18, 0.004, fill]]:
		var s: float = tri[0]
		var z: float = tri[1]
		var c: Color = tri[2]
		for v: Vector3 in [Vector3(-s, s * 0.7, z), Vector3(s, s * 0.7, z), Vector3(0.0, -s * 0.9, z)]:
			verts.append(v)
			colours.append(c)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colours
	_chevron = ArrayMesh.new()
	_chevron.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _chevron


## Tells shown now (tests).
func tells_shown() -> int:
	var n := 0
	for t in _tells:
		if t.visible:
			n += 1
	return n


func _draw_flying() -> void:
	var shown := 0
	for pr in combat.projectiles:
		if shown >= 4:
			break
		while _flying.size() <= shown:
			var m := MeshInstance3D.new()
			m.mesh = WeaponModels.mesh(&"chappal")
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_flying.append(m)
		var m := _flying[shown]
		var x := float(pr["x"])
		var z := float(pr["z"])
		m.visible = true
		m.global_transform = Transform3D(Basis(Vector3.UP, atan2(-float(pr["dx"]), -float(pr["dz"]))) * Basis(Vector3.RIGHT, _spin * 14.0).scaled(Vector3.ONE * 1.2), WorldOrigin.to_scene_xz(x, z, _ground(x, z) + 1.35))
		shown += 1
	for i in range(shown, _flying.size()):
		_flying[i].visible = false


static var _cash_mesh: ArrayMesh = null


## A small bundle of notes with a paper band (no currency design).
static func cash_mesh() -> ArrayMesh:
	if _cash_mesh == null:
		var b := LowPoly.Builder.new()
		b.add_box(0.15, 0.025, 0.07, 0, 0.0125, 0, LowPoly.GLASS)
		b.add_box(0.14, 0.012, 0.065, 0.01, 0.031, 0.004, LowPoly.TAPE)
		b.add_box(0.03, 0.04, 0.074, 0, 0.02, 0, LowPoly.PAPER)
		_cash_mesh = b.build()
	return _cash_mesh


func _draw_cash(at: Vector2) -> void:
	var shown := 0
	for c in cash:
		var p := Vector2(float(c["x"]), float(c["z"]))
		if p.distance_to(at) > DRAW_REACH:
			continue
		while _cash_views.size() <= shown:
			var v := Node3D.new()
			var mi := MeshInstance3D.new()
			mi.mesh = cash_mesh()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.scale = Vector3.ONE * 1.6
			v.add_child(mi)
			add_child(v)
			_cash_views.append(v)
		var view := _cash_views[shown]
		view.visible = true
		view.global_transform = Transform3D(Basis(Vector3.UP, _spin * 1.5), WorldOrigin.to_scene_xz(p.x, p.y, float(c["y"]) + 0.12 + 0.04 * sin(_spin * 3.0)))
		shown += 1
	for i in range(shown, _cash_views.size()):
		_cash_views[i].visible = false


func cash_shown() -> int:
	var n := 0
	for v in _cash_views:
		if v.visible:
			n += 1
	return n
