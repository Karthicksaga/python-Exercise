class_name HillWiring
extends Node
## Kurinji Hill in the game (G-890…G-892): shows the hill (`HillView`) when the player comes within
## `SHOW` metres of it and frees it beyond `HIDE`, runs its ghat-road traffic (`HillTraffic`) with
## the usual traffic views while it is shown, and greets the player at the foot of the ghat road.
## Composition only: the rules are in `HillTraffic`, the drawing in `HillView`.

## Show the hill within this distance of its area's edge (it stands 340 m over the plain), metres.
const SHOW := 2500.0
const HIDE := 3200.0
## Vehicles on the ghat road at once.
const TRAFFIC := 12
## The greeting at the foot: within this distance of the centre line, between these distances along.
const GREET_OFF := 12.0
const GREET_FROM := 120.0
const GREET_TO := 300.0

var data: HillData
var view: HillView = null
var traffic: HillTraffic = null
var views: Array[TrafficVehicleView] = []
var active: bool = true
## The player's body (on foot or in a vehicle the body rides along).
var player: Node3D = null
## `func(title: String, detail: String, seconds: float)`: the mission HUD's toast.
var toast: Callable = Callable()
## Where the player is on the ghat road: distance along, metres off the centre line (INF when far).
var player_s: float = -1.0
var player_off: float = INF
var _parent: Node = null
var _greeted: bool = false
var _search_clock: float = 0.0


static func make(parent: Node, body: Node3D, hill: HillData = null) -> HillWiring:
	var w := HillWiring.new()
	w.name = "HillWiring"
	w.data = hill if hill != null else HillData.load_file()
	w.player = body
	w._parent = parent
	return w


func _physics_process(dt: float) -> void:
	if data == null or player == null or not active:
		return
	var here := WorldOrigin.to_world(player.global_position)
	var local := data.to_local(here)
	var outside := maxf(absf(local.x) - data.half.x, absf(local.y) - data.half.y)
	if view == null and outside < SHOW:
		_show()
	elif view != null and outside > HIDE:
		_hide()
	if view == null:
		return
	_locate(local, dt)
	var dir := 0
	if player_off < 7.0:
		dir = _player_dir()
	traffic.step(dt, player_s, dir, local)
	_draw(dt)
	_greet()


func _show() -> void:
	# The city's own tree kit and ground material: the hill's trees and road are the streets' (G-893).
	var city := _parent as CityWorld
	var kit: TreeKit = city.tree_kit if city != null else null
	var ground: ShaderMaterial = city.materials.ground if city != null and city.materials != null else null
	view = HillView.make(data, kit, ground)
	(_parent if _parent != null else get_parent()).add_child(view)
	traffic = HillTraffic.new(data, TRAFFIC)
	for a in traffic.agents:
		var v := TrafficVehicleView.make(a.profile.variant, a.variation)
		v.set_shown(false)
		view.add_child(v)
		views.append(v)


func _hide() -> void:
	view.queue_free()
	view = null
	views.clear()
	traffic = null
	_greeted = false


## Finds the player's place on the road: a short search round the last place, a full one now and then.
func _locate(local: Vector2, dt: float) -> void:
	_search_clock -= dt
	if _search_clock <= 0.0 or player_s < 0.0:
		_search_clock = 1.5
		var n := data.nearest(local)
		player_s = n.x
		player_off = n.y
		return
	var best := INF
	var best_s := player_s
	var s := player_s - 40.0
	while s <= player_s + 40.0:
		var p := data.point_at(s)
		var d := Vector2(p.x, p.z).distance_to(local)
		if d < best:
			best = d
			best_s = s
		s += 1.0
	player_s = clampf(best_s, 0.0, data.length())
	player_off = best


## Up (+1) or down (-1) the road, from the way the player's body faces.
func _player_dir() -> int:
	var f := -player.global_transform.basis.z
	var h := data.heading_at(player_s)
	return 1 if Vector2(f.x, f.z).dot(h) >= 0.0 else -1


func _draw(dt: float) -> void:
	if view == null or not view.is_solid():
		for v in views:
			v.set_shown(false)
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for i in traffic.agents.size():
		var a := traffic.agents[i]
		var v := views[i]
		if not a.shown():
			if v.visible:
				v.set_shown(false)
			continue
		var pose := traffic.pose(a)
		var local: Vector3 = pose[0]
		var at := view.global_transform * local
		if not v.visible:
			v.set_shown(true)
		var dist := cam.global_position.distance_to(at) if cam != null else 0.0
		v.set_pose(at, float(pose[1]), float(pose[2]), dt, dist)


func _greet() -> void:
	if _greeted or player_off > GREET_OFF or player_s < GREET_FROM or player_s > GREET_TO:
		return
	_greeted = true
	if toast.is_valid():
		toast.call(Tr.t(data.name_key), Tr.t("hill.greeting", [data.hairpin_count()]), 4.0)
