class_name ArmsWiring
extends Node3D
## The game side of weapons and gangs (port of `apps/game/src/Arms.ts`, G-417): weapons lying in
## the world (a glowing ring with the weapon turning above it, taken by walking over it on foot,
## back after `WeaponPickups.PICKUP_RESPAWN`), the gang crews put on their corners near the player
## (`Gangs.crews_to_field`, at most `max_crews`: quality presets give Low one), a stage's weapon
## rewards, the weapon button's cycle, and the arsenal saved in its own file (`cow-weapons-v1`'s
## shape). The rules are `Weapons`, `Arsenal`, `WeaponPickups`, `Gangs`; this connects them.

const DEFAULT_SAVE := "user://chennai-weapons-v1.json"
## Pickups further than this are not drawn, metres.
const PICKUP_DRAW := 120.0
## Crews are kept off corners this close to the current objective: the stage has its own people.
const STAGE_CLEAR := 150.0

signal notice(title: String, detail: String, seconds: float)
## A pickup that is a crime to take was taken (G-917: a police station's rack); the combat wiring
## reports it to the police.
signal crime_committed(crime: String)
## Rounds were picked up for the gun in the hand (G-1381): the figure reloads.
signal reloaded(weapon: String)
## The street prop in hand was let go (G-1600: another weapon drawn, holstered, into a vehicle):
## `StreetBrawls` lays it at the player's feet.
signal prop_dropped(prop: String)

var combat: Combat
var content: GameContent
var pickups: WeaponPickups
var save_path := DEFAULT_SAVE
var max_crews: int = int(Gangs.GANG_RULES["max_crews"])
## Crews out now (id -> true) and regrouping after being beaten (id -> seconds left).
var out: Dictionary[String, bool] = {}
var regrouping: Dictionary[String, float] = {}
var _views: Dictionary[String, Node3D] = {}
## What the player has drawn: "" hands free (the default), a gun id or "bat" (owner, 7 Dec 2026).
var drawn := ""
## The last one-handed and long gun drawn: the ones carried on the hip and the back.
var _last_hip := ""
var _last_back := ""
var _spin := 0.0
var _ring_mesh: TorusMesh = null


static func make(rules: Combat, game: GameContent, path: String = DEFAULT_SAVE) -> ArmsWiring:
	var a := ArmsWiring.new()
	a.name = "Arms"
	a.combat = rules
	a.content = game
	a.save_path = path
	a.pickups = WeaponPickups.new(game.pickups)
	a.load_saved()
	a.holster()
	return a


func _ready() -> void:
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.55
	_ring_mesh.outer_radius = 0.8
	_ring_mesh.rings = 24
	_ring_mesh.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.35, 0.88, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mesh.material = mat
	for spot: Dictionary in content.pickups:
		_add_view(spot)


## A pickup added while playing (G-917: a police station's rack once its station is planned): it
## joins the rules' spots and gets its view. Ids already known are ignored. Spots may carry `y`
## (scene height of the ground under them) and `crime` (reported when taken).
func add_spot(spot: Dictionary) -> bool:
	var id := str(spot.get("id", ""))
	if id == "" or _views.has(id):
		return false
	for known: Dictionary in content.pickups:
		if str(known["id"]) == id:
			return false
	content.pickups.append(spot)
	if not is_same(pickups.spots, content.pickups):
		pickups.spots.append(spot)
	if _ring_mesh != null:
		_add_view(spot)
	return true


func _add_view(spot: Dictionary) -> void:
	var v := Node3D.new()
	v.name = "Pickup_%s" % str(spot["id"]).replace("-", "_")
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.scale = Vector3(1, 0.08, 1)
	ring.position.y = 0.06
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	v.add_child(ring)
	var pivot := Node3D.new()
	pivot.name = "Weapon"
	pivot.position.y = 0.85
	v.add_child(pivot)
	var model := WeaponModels.mesh(StringName(str(spot["weapon"]))) if WeaponModels.is_weapon(StringName(str(spot["weapon"]))) else null
	if model != null:
		var mi := MeshInstance3D.new()
		mi.mesh = model
		mi.scale = Vector3.ONE * 1.4
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
	v.visible = false
	add_child(v)
	_views[str(spot["id"])] = v


# --- Saving ---------------------------------------------------------------------------------

func load_saved() -> void:
	var text := FileAccess.get_file_as_string(save_path) if FileAccess.file_exists(save_path) else ""
	var data: Variant = JSON.parse_string(text) if text != "" else null
	combat.arsenal.load_save(data)


func save() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(combat.arsenal.save()))


## Busted: every weapon and round is taken (fists and an empty pistol), and saved.
func confiscate() -> void:
	combat.arsenal.reset()
	holster()
	save()


## New game: fists and an empty pistol, every pickup back, no crews out.
func reset() -> void:
	combat.arsenal.reset()
	holster()
	pickups.reset()
	out.clear()
	regrouping.clear()
	save()


# --- Each step ------------------------------------------------------------------------------

## The weapon button: the next gun.
func switch_weapon() -> void:
	var gun := combat.arsenal.cycle()
	notice.emit(label(gun), Tr.t("toast.drawn_rounds", [combat.arsenal.ammo_of(gun)]), 1.2)
	save()


## A weapon's name for the player (`weapon.<id>`, a street prop's own, the bat's).
static func label(id: String) -> String:
	if id == "" or id == "fists":
		return Tr.t("weapon.fists")
	if FightProps.is_prop(id):
		return StreetBrawls.label(id)
	return Tr.t("weapon.%s" % id)


## The short name on buttons and the HUD (`weapon_short.<id>`).
static func short_label(id: String) -> String:
	if id == "" or id == "fists" or not Weapons.is_gun(id):
		return label(id)
	return Tr.t("weapon_short.%s" % id)


## Crews onto their corners near the player and far ones away; pickups walked over taken. Returns
## the crew groups on the street now. `objective`: {x, z} of the stage objective, or {}.
func step(dt: float, at: Vector2, on_foot: bool, objective: Dictionary) -> Array[String]:
	for id: String in regrouping.keys():
		var left: float = regrouping[id] - dt
		if left <= 0.0:
			regrouping.erase(id)
		else:
			regrouping[id] = left
	# A crew the rules removed (knocked out, a new game) is no longer out.
	for id: String in out.keys():
		var still := false
		for e in combat.enemies:
			if e.group == id:
				still = true
				break
		if not still:
			out.erase(id)
	var blocked: Dictionary = {}
	for id: String in regrouping:
		blocked[id] = true
	if not objective.is_empty():
		for c: Dictionary in content.crews:
			if Vector2(float(c["x"]), float(c["z"])).distance_to(Vector2(float(objective["x"]), float(objective["z"]))) < STAGE_CLEAR:
				blocked[str(c["id"])] = true
	var wanted := Gangs.crews_to_field(content.crews, at.x, at.y, out, blocked, max_crews)
	for id: String in out.keys():
		if not wanted.has(id):
			combat.remove_group(id)
			out.erase(id)
	for c: Dictionary in content.crews:
		var id := str(c["id"])
		if not wanted.has(id) or out.has(id):
			continue
		var spots: Array = []
		for m: Dictionary in c["members"]:
			spots.append(EnemySpot.from_dict(m))
		combat.remove_group(id)
		combat.spawn_group(id, spots)
		# A crew's unarmed hands are gang hard cases with a street prop; the bat stays a bat (G-1601).
		var k := 0
		for e in combat.enemies:
			if e.group == id and not e.armed:
				combat.apply_profile(e, "gang", "?" if e.weapon == "fists" else e.weapon, absi(id.hash()) % 10000 + k)
				k += 1
		out[id] = true
	for spot in pickups.update(dt, at.x, at.y, on_foot):
		var weapon := str(spot["weapon"])
		var added := combat.arsenal.give(weapon, int(spot.get("ammo", -1)))
		var w := Weapons.spec(weapon)
		if w["kind"] == "gun":
			# With another gun in the hand, that one stays (G-1385: selecting the new one put the
			# drawn gun away and FIRE vanished).
			if not Weapons.is_gun(drawn) or drawn == weapon:
				combat.arsenal.select(weapon)
			if drawn == weapon and added > 0:
				reloaded.emit(weapon)
		notice.emit(Tr.t("toast.picked_up", [label(weapon)]), Tr.t("toast.picked_rounds", [added, combat.arsenal.ammo_of(weapon)]) if w["kind"] == "gun" else Tr.t("toast.drawn_melee"), 2.5)
		save()
		if str(spot.get("crime", "")) != "":
			crime_committed.emit(str(spot["crime"]))
	var ids: Array[String] = []
	for id: String in out:
		ids.append(id)
	return ids


## React to combat: beaten crews regroup; warnings and provocations get a message.
func handle(events: Array[Dictionary]) -> void:
	for e in events:
		var group := str(e.get("group", ""))
		if group == "":
			continue
		var crew := _crew(group)
		if crew.is_empty():
			continue
		var gang := _gang(str(crew["gang"]))
		var name_ := str(gang.get("name", "The gang"))
		match str(e["type"]):
			"groupCleared":
				out.erase(group)
				regrouping[group] = float(Gangs.GANG_RULES["regroup_time"])
				notice.emit("%s crew beaten" % name_, "Their corner is quiet for now.", 3.0)
			"crewWarning":
				notice.emit("%s turf" % name_, "They don't like your weapon on their corner. Move on.", 2.6)
			"crewProvoked":
				notice.emit("%s are after you" % name_, "%s of %s" % [gang.get("meaning", ""), gang.get("district", "")] if not gang.is_empty() else "", 2.6)


func _crew(id: String) -> Dictionary:
	for c: Dictionary in content.crews:
		if str(c["id"]) == id:
			return c
	return {}


func _gang(id: String) -> Dictionary:
	for g: Dictionary in content.gangs:
		if str(g["id"]) == id:
			return g
	return {}


## A stage finished: its weapons. Returns a line for the message (" · Shotgun +14"), or "".
func reward(m: MissionData.Mission) -> String:
	if m == null or m.weapons.is_empty():
		return ""
	var lines := PackedStringArray()
	for w: Dictionary in m.weapons:
		var id := str(w["id"])
		if not Weapons.is_weapon(id):
			continue
		var ammo := int(w.get("ammo", 0))
		combat.arsenal.give(id, ammo)
		lines.append("%s%s" % [label(id), " +%d" % ammo if ammo > 0 else ""])
	save()
	return " · ".join(lines)


## The weapon to show in the hand (owner, 7 Dec 2026: "I should pick the gun only when I tap some
## button, otherwise I should be free"): only what the player has drawn (`drawn`), a loaded gun or
## the bat; hands free ("") otherwise. A drawn gun that runs dry is put away.
func shown(swinging: bool) -> String:
	var a := combat.arsenal
	if drawn == "bat":
		return "bat" if a.has("bat") else ""
	if FightProps.is_prop(drawn):
		return drawn if a.prop == drawn else ""
	if swinging:
		return ""
	if drawn != "" and Weapons.is_gun(drawn) and a.ammo_of(drawn) > 0 and str(a.gun()["id"]) == drawn:
		return drawn
	return ""


## A weapon in hand (gang members don't like it).
func armed() -> bool:
	return shown(false) != ""


## A loaded gun is drawn now (FIRE shows, the gun is held and aimed).
func gun_drawn() -> bool:
	var s := shown(false)
	return s != "" and Weapons.is_gun(s)


## What the DRAW button can take out, in order: every loaded gun, then the bat.
func drawable() -> Array[String]:
	var out: Array[String] = []
	var a := combat.arsenal
	for g in a.guns():
		if a.ammo_of(g) > 0:
			out.append(g)
	if a.has("bat"):
		out.append("bat")
	# A street prop held (G-1600) is last: DRAW past it lets it go.
	if a.prop != "":
		out.append(a.prop)
	return out


## DRAW / HOLSTER (the weapon pill, Q, pad Y): hands free -> the first weapon -> the next ... ->
## hands free again. Returns what is in hand now ("" free).
func draw_next() -> String:
	var list := drawable()
	var was := drawn
	if list.is_empty():
		drawn = ""
	else:
		var at := list.find(drawn)
		if at < 0:
			drawn = list[0]
		elif at + 1 < list.size():
			drawn = list[at + 1]
		else:
			drawn = ""
	if drawn != "" and Weapons.is_gun(drawn):
		combat.arsenal.select(drawn)
		_remember(drawn)
		combat.arsenal.bat_drawn = false
	else:
		combat.arsenal.bat_drawn = drawn == "bat"
	if FightProps.is_prop(was) and drawn != was:
		_let_go_prop()
	return drawn


func _remember(gun: String) -> void:
	if str(Weapons.stats(gun).holster) == "hip":
		_last_hip = gun
	else:
		_last_back = gun


## The street prop in hand is let go (it is not carried away like a gun).
func _let_go_prop() -> void:
	var p := combat.arsenal.drop_prop()
	if p != "":
		prop_dropped.emit(p)


## The previous weapon (the mouse wheel up): the DRAW order backwards, hands free before the first.
func draw_prev() -> String:
	var list: Array[String] = [""]
	list.append_array(drawable())
	return draw_to(WeaponWheel.step(list, drawn, -1))


## The weapon wheel's entries now (`WeaponWheel.entries`): hands free, then what can be drawn.
func wheel_entries() -> Array[String]:
	return WeaponWheel.entries(drawable())


## Number key `slot` (0 hands free): the first weapon of the slot, the next one there when one is
## out already (`WeaponWheel.pick_slot`). Returns what is in hand now.
func draw_slot(slot: int) -> String:
	return draw_to(WeaponWheel.pick_slot(wheel_entries(), drawn, slot))


## What number key `slot` would take out (nothing changes).
func draw_slot_peek(slot: int) -> String:
	return WeaponWheel.pick_slot(wheel_entries(), drawn, slot)


## Takes out `id` ("" hands free); what is in hand now.
func draw_to(id: String) -> String:
	if id == "":
		holster()
	else:
		take_out(id)
	return drawn


## The guns carried on the body now (`CombatFx.holsters`): {hip, back}, each the last one of its
## kind drawn, else the first loaded one; never the one in the hand's place twice.
func carried() -> Dictionary:
	var hip := ""
	var back := ""
	var a := combat.arsenal
	for g in a.guns():
		if a.ammo_of(g) <= 0:
			continue
		var place := str(Weapons.stats(g).holster)
		if place == "hip" and (hip == "" or g == _last_hip):
			hip = g
		elif place == "back" and (back == "" or g == _last_back):
			back = g
	return {"hip": hip, "back": back}


## Takes out weapon `id` directly (the cheat phone, tests): false when it cannot be drawn (not owned,
## or a gun with no rounds).
func take_out(id: String) -> bool:
	if not drawable().has(id):
		return false
	if FightProps.is_prop(drawn) and id != drawn:
		_let_go_prop()
	drawn = id
	if Weapons.is_gun(id):
		combat.arsenal.select(id)
		_remember(id)
	combat.arsenal.bat_drawn = id == "bat"
	combat.arsenal.prop_drawn = FightProps.is_prop(id)
	return true


## Hands free (a respawn, a vehicle, a new game).
func holster() -> void:
	drawn = ""
	combat.arsenal.bat_drawn = false
	_let_go_prop()


## Keeps `drawn` true to what is owned and loaded: a gun that ran dry or was taken is put away.
func keep_drawn() -> void:
	if drawn != "" and not drawable().has(drawn):
		holster()
	combat.arsenal.bat_drawn = drawn == "bat"
	combat.arsenal.prop_drawn = drawn != "" and drawn == combat.arsenal.prop


## Each frame: the pickups near the player turn and bob.
func draw(dt: float, at: Vector2) -> void:
	_spin += dt
	for spot: Dictionary in content.pickups:
		var id := str(spot["id"])
		var v: Node3D = _views.get(id)
		if v == null:
			continue
		var p := Vector2(float(spot["x"]), float(spot["z"]))
		v.visible = pickups.available(id) and p.distance_to(at) < PICKUP_DRAW
		if v.visible:
			v.position = WorldOrigin.to_scene_xz(p.x, p.y, float(spot.get("y", 0.0)))
			var w := v.get_child(1) as Node3D
			w.rotation.y = _spin * 1.6
			w.position.y = 0.85 + sin(_spin * 2.4) * 0.08


func pickup_views_shown() -> int:
	var n := 0
	for id: String in _views:
		if _views[id].visible:
			n += 1
	return n
