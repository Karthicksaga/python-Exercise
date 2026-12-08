class_name DroppedWeapons
extends Node3D
## Weapons the dead drop (decision G-1014; the owner's playtest of 4 Dec 2026: "dead police must
## drop their weapon as a pickup"). An armed officer or enemy who dies leaves their gun (or bat) on
## the ground where they fell, with a few rounds (`PoliceResponse.DROP_AMMO`); the player walks over
## it on foot to take it (`WeaponPickups.PICKUP_RADIUS`), as with the pickups in the world. A drop
## is taken once (it never comes back) and lies `STAY` s at most; at most `MAX` lie at once (the
## oldest goes first). Drawn lying flat with a faint ring, only within `DRAW_REACH` m of the player.
## Composition glue: `CombatWiring` drops and steps it; the arsenal is the rules' (`Arsenal.give`).

## A drop picked up: the weapon, the rounds added (the wiring shows the notice and saves).
signal picked(weapon: String, added: int)

const STAY := 90.0
const MAX := 8
const DRAW_REACH := 60.0

var combat: Combat = null
## Whether the player may take a drop of `weapon` now (G-1600: a street prop only with the hands
## free, `StreetBrawls`); invalid: always.
var may_take: Callable = Callable()
## False: no views (headless rules tests).
var load_models := true
## [{id, weapon, ammo, x, z, y, left}] world metres, y the ground's scene height.
var drops: Array[Dictionary] = []
var _next := 1
var _views: Array[Node3D] = []
var _ring_mesh: TorusMesh = null
var _spin := 0.0


static func make(rules: Combat) -> DroppedWeapons:
	var d := DroppedWeapons.new()
	d.name = "DroppedWeapons"
	d.combat = rules
	return d


## `weapon` ("pistol", "shotgun", "smg", "bat", or a street prop, G-1600) left at world (x, z) on
## ground `y` with `ammo` rounds (guns). Fists drop nothing. `wait`: seconds before it can be taken
## (a prop the player just let go lies at their feet).
func drop(weapon: String, ammo: int, x: float, z: float, y: float = 0.0, wait: float = 0.0) -> void:
	if not Weapons.is_weapon(weapon) or weapon == "fists":
		return
	drops.append({"id": _next, "weapon": weapon, "ammo": ammo, "x": x, "z": z, "y": y, "left": STAY, "wait": wait})
	_next += 1
	while drops.size() > MAX:
		drops.remove_at(0)


## Advance by `dt`; the player on foot at `at` takes any drop in reach. Returns those taken.
func step(dt: float, at: Vector2, on_foot: bool) -> Array[Dictionary]:
	var taken: Array[Dictionary] = []
	for i in range(drops.size() - 1, -1, -1):
		var d := drops[i]
		d["left"] = float(d["left"]) - dt
		if float(d["left"]) <= 0.0:
			drops.remove_at(i)
			continue
		if float(d.get("wait", 0.0)) > 0.0:
			d["wait"] = float(d["wait"]) - dt
			continue
		if not on_foot or Vector2(float(d["x"]), float(d["z"])).distance_to(at) > WeaponPickups.PICKUP_RADIUS:
			continue
		if may_take.is_valid() and not bool(may_take.call(str(d["weapon"]))):
			continue
		drops.remove_at(i)
		taken.append(d)
		if combat != null:
			var weapon := str(d["weapon"])
			var added := combat.arsenal.give(weapon, int(d["ammo"]) if Weapons.is_gun(weapon) else -1)
			if Weapons.is_gun(weapon):
				combat.arsenal.select(weapon)
			picked.emit(weapon, added)
	return taken


## Each frame: the drops near the player drawn lying on the ground, turning slowly.
func draw(dt: float, at: Vector2) -> void:
	if not load_models:
		return
	_spin += dt
	var shown := 0
	for d in drops:
		var p := Vector2(float(d["x"]), float(d["z"]))
		if p.distance_to(at) > DRAW_REACH or shown >= MAX:
			continue
		var v := _view(shown, str(d["weapon"]))
		v.visible = true
		v.global_transform = Transform3D(Basis(Vector3.UP, float(d["id"]) * 1.7), WorldOrigin.to_scene_xz(p.x, p.y, float(d["y"])))
		var ring := v.get_child(0) as MeshInstance3D
		ring.scale = Vector3(1.0, 0.08, 1.0) * (0.85 + 0.1 * sin(_spin * 4.0))
		shown += 1
	for i in range(shown, _views.size()):
		_views[i].visible = false


## View `i`, showing `weapon` (made the first time; a view's weapon is swapped when it changes).
func _view(i: int, weapon: String) -> Node3D:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.38
		_ring_mesh.outer_radius = 0.5
		_ring_mesh.rings = 20
		_ring_mesh.ring_segments = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.86, 0.45, 0.6)
		_ring_mesh.material = mat
	while _views.size() <= i:
		var v := Node3D.new()
		v.name = "Drop_%d" % _views.size()
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.position.y = 0.04
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		v.add_child(ring)
		var gun := MeshInstance3D.new()
		gun.name = "Weapon"
		gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Lying on its side on the ground.
		gun.transform = Transform3D(Basis(Vector3.FORWARD, PI / 2.0).scaled(Vector3.ONE * 1.2), Vector3(0.0, 0.05, 0.0))
		v.add_child(gun)
		v.set_meta(&"weapon", "")
		add_child(v)
		_views.append(v)
	var view := _views[i]
	if str(view.get_meta(&"weapon", "")) != weapon:
		view.set_meta(&"weapon", weapon)
		var mi := view.get_node(^"Weapon") as MeshInstance3D
		mi.mesh = WeaponModels.mesh(StringName(weapon)) if WeaponModels.is_weapon(StringName(weapon)) else null
	return view


## Drops drawn now (tests).
func views_shown() -> int:
	var n := 0
	for v in _views:
		if v.visible:
			n += 1
	return n
