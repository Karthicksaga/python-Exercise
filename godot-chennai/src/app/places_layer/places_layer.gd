class_name PlacesLayer
extends Node
## The places of the street in the game (G-550…G-555), composition glue: tea kadais, messes,
## market sheds, beach stalls, bus stands, parks and the shore shrine stand where
## `data/places/sites.json` puts them, with their people, and sell what lies on their counters.
## No rules live here (`PlaceCatalog`, `PlaceShop` in `src/places/`). Round the player it:
## - shows the places within `LOAD` metres once the streets under them are built, one new place a
##   check, and frees them beyond `FREE`;
## - gives the nearest `people_max` of their people a figure of the cast (sellers by trade,
##   customers from the adult walkers; never a child) and runs their poses;
## - floats a label over the thing the player stands at ("Tomato, ₹40 a kg") and offers it on the
##   ACTION button: BUY for the basket, EAT and DRINK on the spot (health back);
## - says the place's name once when the player walks in.
## It reads the player only and never touches the AI's agents (G-364).
##
## In the game: `PlacesLayer.make(world, rig.body, life.pool, life.cast.walkers)`, `world.add_child`,
## `await prepare()`; the composition root sets `on_foot`, `money_of`, `charge`, `heal` and `toast`
## and adds `offer` to the ACTION button's sources. Tests and tools give their own `catalog`, a
## plain node as the `focus` and their own pool.

signal bought(item: String, cost: int)
signal refused(item: String, reason: StringName)
signal place_entered(site_id: int)

## Places are shown within this distance of the player and freed beyond `FREE`, metres.
const LOAD := 260.0
const FREE := 330.0
## Seconds between looks for places to show and people to draw.
const CHECK_EVERY := 0.25
## The label over the goods and the offer are looked up this often, seconds.
const GOODS_EVERY := 0.1
## Figures made in one check at most (each is a scene instance, about 0.1 ms plus its skeleton).
const MAKE_PER_CHECK := 1
## A person leaves when this many better (nearer) people wait, or this far beyond the kind's range.
const KEEP_EXTRA := 4
const KEEP_BEYOND := 12.0
## The same place greets again after this long, seconds.
const GREET_AGAIN := 90.0
## Who can play what (`PlaceCatalog.Person.cast`): cast ids of `assets/people/people.json`.
const CAST: Dictionary[StringName, Array] = {
	&"tea": ["tea-vendor"],
	&"veg": ["vegetable-vendor", "shopkeeper-f"],
	&"fruit": ["fruit-vendor", "street-shop-owner"],
	&"flower": ["flower-vendor"],
	&"tiffin": ["tiffin-vendor", "baker"],
	&"shop": ["shopkeeper-m", "shopkeeper-f", "street-shop-owner"],
	&"temple": ["temple-goer-m", "temple-goer-f", "woman-traditional"],
}

var world: CityWorld
## The player's body (anything with a place in the scene): the places follow it.
var focus: Node3D
## The figures of the cast (`CityLife`'s pool) and the adults who can be customers.
var pool: PeoplePool
var walkers: PackedStringArray = PackedStringArray()
## Whether the player is on foot now (goods are offered only then); the composition root sets it.
var on_foot: Callable = func() -> bool: return true
var catalog: PlaceCatalog = null
var shop: PlaceShop = null
var models: PlaceModels = PlaceModels.new()
var views: Dictionary[int, PlaceView] = {}
## The purse and the health, set by the composition root (the mission session, the fight rules).
var money_of: Callable = func() -> int: return 0
var charge: Callable = func(_rupees: int) -> void: pass
var heal: Callable = func(_amount: float) -> void: pass
## (title, detail, seconds): the mission HUD's toast.
var toast: Callable = Callable()
var save_path: String = SaveStore.DEFAULT_PATH
## Only works while true (play, not the title).
var active: bool = true
## The most people of the places drawn at once.
var people_max: int = 16
## The thing the player stands at now (null: nothing) and its place.
var good: PlaceCatalog.Good = null
var good_view: PlaceView = null
var label: Label3D = null
## Counts for tests and the overlay.
var stats: Dictionary = {"shown": 0, "made": 0, "figures": 0, "bought": 0, "refused": 0, "greeted": 0}

## The ride the player is on (null: none) and the seconds left of it.
var riding: PlaceView = null
var _ride_left: float = 0.0
var _ride_pose: SeatPose = null
## The player buys a ride within this distance of its ticket spot, metres.
const RIDE_REACH := 2.4
## The player's own EAT/DRINK action in progress (empty: none; G-55x, the owner's "real action"
## request): a short pose with a prop (the approved chai glass, or a served-dish mesh, the same
## ones `PlaceView` already gives NPC customers) held to the mouth before the health lands, so
## buying food is not an instant toast. Movement is held off meanwhile (`controls_enabled`).
var _eating: Dictionary = {}
const DRINK_DURATION := 2.2
const EAT_DURATION := 2.6
var _check: float = 0.0
var _goods: float = 0.0
var _good_distance: float = 0.0
var _inside: int = -1
var _greeted: Dictionary[int, float] = {}
var _clock: float = 0.0


static func make(city: CityWorld, player_body: Node3D, people: PeoplePool, walker_ids: PackedStringArray, places: PlaceCatalog = null, save_file: String = SaveStore.DEFAULT_PATH) -> PlacesLayer:
	var l := PlacesLayer.new()
	l.name = "PlacesLayer"
	l.world = city
	l.focus = player_body
	l.pool = people
	l.walkers = walker_ids
	l.catalog = places
	l.save_path = save_file
	# After the player and `Driving` in each step.
	l.process_physics_priority = 16
	return l


## Reads the catalog (worker thread), the basket from the save, loads the sellers of the cast and
## the models of the places round the start. "" or what went wrong.
func prepare() -> String:
	if catalog == null:
		var task := BackgroundTask.start(func() -> PlaceCatalog: return PlaceCatalog.load_files())
		catalog = await task.finish(get_tree()) as PlaceCatalog
	if catalog == null:
		return "The places could not be read."
	if catalog.error != "":
		push_warning("places: %s" % catalog.error)
	shop = PlaceShop.load_from(SaveStore.new(save_path).read())
	# The approved home and food models the places and homes wear (G-680): once, behind the loading screen.
	BootLog.mark("places: catalog read, home and food models loading")
	# On a worker (G-1153): 0.8-2.2 s of loading and mesh merging held the phone's main thread here.
	# Nothing asks `RealHomeProps.find` before play (the places draw nothing while loading).
	await BackgroundTask.start(RealHomeProps.load_all).finish(get_tree())
	BootLog.mark("places: home and food models loaded")
	if pool != null:
		var ids := PackedStringArray()
		for key: StringName in CAST:
			for id: String in CAST[key]:
				if not ids.has(id) and pool.manifest.model_path(id) != "":
					ids.append(id)
		var error := await pool.prepare(ids)
		if error != "":
			return error
		BootLog.mark("places: stall people loaded")
	if focus != null:
		for s in catalog.near(_here(), LOAD):
			models.request(s.kind)
	_make_label()
	return ""


func _make_label() -> void:
	if label != null:
		return
	label = Label3D.new()
	label.name = "GoodsLabel"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font = PlaceView.sign_font()
	label.font_size = 44
	label.outline_size = 14
	label.outline_modulate = Color(0.05, 0.05, 0.06, 0.92)
	label.modulate = Color(1.0, 0.97, 0.86)
	label.pixel_size = 0.0042
	label.line_spacing = -6.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.visible = false
	add_child(label)


func _here() -> Vector2:
	return WorldOrigin.to_world(focus.global_position)


func _on_foot() -> bool:
	return bool(on_foot.call())


func _physics_process(dt: float) -> void:
	if not active or catalog == null or focus == null:
		if label != null:
			label.visible = false
		return
	_step_ride(dt)
	_step_eating(dt)


func _process(dt: float) -> void:
	if not active or catalog == null or focus == null:
		return
	_clock += dt
	var here := _here()
	_check += dt
	if _check >= CHECK_EVERY:
		_check = 0.0
		var added := _stream(here)
		_choose_people(not added)
	_goods += dt
	if _goods >= GOODS_EVERY:
		_goods = 0.0
		_find_good(here)
		_greet(here)
	if views.is_empty():
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam := camera.global_position if camera != null else (focus.global_position if focus != null else Vector3.ZERO)
	for id: int in views:
		var v := views[id]
		if v.figure_count() > 0 or v.has_motion():
			v.step(dt, cam, camera)


# --- the places round the player --------------------------------------------------------------

func _stream(here: Vector2) -> bool:
	for id: int in views.keys():
		var v := views[id]
		if v.site.centre().distance_to(here) > FREE + v.site.radius() and v != riding:
			v.queue_free()
			views.erase(id)
			if good_view == v:
				good = null
				good_view = null
	var added := false
	for s in catalog.near(here, LOAD):
		if views.has(s.id):
			continue
		if not models.ready(s.kind):
			continue
		# Its animals load on demand too (G-1153): the view waits for them rather than load them here.
		if not PlaceAnimals.ready_for(s):
			continue
		if added:
			continue
		# Only on built streets (nothing stands on ground that has not loaded).
		if world != null and not world.world_ready_around(s.centre(), 1.0):
			continue
		var l := models.loaded(s.kind)
		if l == null or l.error != "":
			continue
		var v := PlaceView.make(s, catalog, models, _ground(s))
		(world if world != null else self).add_child(v)
		views[s.id] = v
		stats["made"] = int(stats["made"]) + 1
		added = true
	stats["shown"] = views.size()
	return added


## The drawn ground under a site: the highest of its corners and middle (the model's own floor
## covers what lies lower).
func _ground(s: PlaceCatalog.Site) -> float:
	if world == null or world.drawn_ground == null:
		return 0.0
	var y := world.drawn_ground.height_at(s.centre(), 0.0)
	for c in s.corners():
		y = maxf(y, world.drawn_ground.height_at(c, 0.0))
	return clampf(y, 0.0, 0.4)


# --- people -----------------------------------------------------------------------------------

func _choose_people(allow_spawn: bool = true) -> void:
	if pool == null or focus == null:
		return
	var at := focus.global_position
	# Everyone in range of their place, nearest first: [distance, view, index].
	var wanted: Array[Array] = []
	for id: int in views:
		var v := views[id]
		var near := v.site.kind.near
		if v.global_position.distance_to(at) > near + v.site.radius() + KEEP_BEYOND:
			for i in v.figures.size():
				if v.has_figure(i):
					v.drop_figure(i)
			continue
		for i in v.people_count():
			var d := v.person_scene(i).distance_to(at)
			if d <= near + (KEEP_BEYOND if v.has_figure(i) else 0.0):
				wanted.append([d, v, i])
			elif v.has_figure(i):
				v.drop_figure(i)
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var made := 0
	var shown := 0
	for rank in wanted.size():
		var v := wanted[rank][1] as PlaceView
		var i := int(wanted[rank][2])
		if rank < people_max:
			if allow_spawn and not v.has_figure(i) and made < MAKE_PER_CHECK:
				var who := cast_for(v.site, i)
				var fig := pool.make_view(who) if who != "" else null
				if fig != null:
					v.set_figure(i, fig, who)
					made += 1
			if v.has_figure(i):
				shown += 1
		elif v.has_figure(i):
			if rank >= people_max + KEEP_EXTRA:
				v.drop_figure(i)
			else:
				shown += 1
	stats["figures"] = shown


## Who of the cast plays person `i` of a site: sellers by their trade, the rest adult walkers
## (never a child or a teenager), stable per site so the same people stand there every visit.
func cast_for(site: PlaceCatalog.Site, i: int) -> String:
	var trade: StringName = site.kind.people[i].cast if i < site.kind.people.size() else &"any"
	var list := PackedStringArray()
	for id: String in CAST.get(trade, []):
		if pool.has_person(id):
			list.append(id)
	if list.is_empty():
		for id in walkers:
			if pool.has_person(id):
				list.append(id)
	if list.is_empty():
		return ""
	return list[(PlaceCatalog.pick(site.id, 500, list.size()) + i * 5 + PlaceCatalog.pick(site.id, 600 + i, 3)) % list.size()]


# --- goods, the label and the ACTION button ---------------------------------------------------

func _find_good(here: Vector2) -> void:
	var best: PlaceCatalog.Good = null
	var best_view: PlaceView = null
	var best_d := INF
	if _on_foot():
		for id: int in views:
			var v := views[id]
			if v.site.kind.goods.is_empty() or not v.site.contains(here, 3.0):
				continue
			for g in v.site.kind.goods:
				var d := v.site.to_world(g.at).distance_to(here)
				if d <= g.reach and d < best_d:
					best_d = d
					best = g
					best_view = v
	_good_distance = best_d
	if best == good and best_view == good_view:
		return
	good = best
	good_view = best_view
	_show_label()


func _show_label() -> void:
	if label == null:
		return
	if good == null or good_view == null:
		label.visible = false
		return
	label.text = label_text(catalog.item(good.item))
	if label.get_parent() != good_view:
		label.reparent(good_view, false)
	label.position = good.at + Vector3(0, 0.55, 0)
	label.visible = true


## What the label over an item says: its name, and the price for one unit.
static func label_text(item: PlaceCatalog.Item) -> String:
	if item == null:
		return ""
	return "%s\n%s" % [Tr.t(item.name_key()), Tr.line("place.price", [item.price, Tr.ref(item.unit_key())])]


## The ACTION button's source (`ActionContext.add_source`): BUY, EAT or DRINK the thing at hand.
func offer() -> Variant:
	if not active or shop == null or riding != null or not _on_foot() or not _eating.is_empty():
		return null
	var ride := _ride_offer()
	if ride != null:
		return ride
	if good == null or good_view == null:
		return null
	var item := catalog.item(good.item)
	if item == null:
		return null
	var key := "place.act.buy"
	if item.type == &"food":
		key = "place.act.eat"
	elif item.type == &"drink":
		key = "place.act.drink"
	elif item.type == &"play":
		key = "place.act.play"
	var c := ActionCandidate.make(Tr.t(key, [item.price]), ActionContext.P_TALK, _good_distance, buy_here)
	c.enabled = shop.can_buy(item, int(money_of.call()))
	return c


# --- rides (G-557) -----------------------------------------------------------------------------

## The place with a ride whose ticket spot the player stands at (within RIDE_REACH), or null.
func ride_here() -> PlaceView:
	var here := _here()
	for id: int in views:
		var v := views[id]
		var ride := v.site.kind.ride
		if ride != null and v.has_motion() and v.site.to_world(ride.entry).distance_to(here) <= RIDE_REACH:
			return v
	return null


func _ride_offer() -> ActionCandidate:
	var v := ride_here()
	if v == null:
		return null
	var ride := v.site.kind.ride
	var c := ActionCandidate.make(Tr.t("place.act.ride", [ride.price]), ActionContext.P_TALK + 1, v.site.to_world(ride.entry).distance_to(_here()), func() -> void: start_ride(v))
	c.enabled = int(money_of.call()) >= ride.price
	return c


## RIDE: pays, takes the free seat nearest the ground and rides until the ride's time is up.
func start_ride(v: PlaceView) -> bool:
	var body := focus as PlayerController
	var ride := v.site.kind.ride
	if body == null or ride == null or riding != null:
		return false
	if int(money_of.call()) < ride.price:
		_toast(Tr.t("place.toast.poor", [ride.price]), Tr.t("place.kind.%s" % v.site.kind.id), 2.6)
		return false
	var seat := v.free_seat()
	if seat < 0:
		_toast(Tr.t("place.toast.ride_full"), "", 2.6)
		return false
	charge.call(ride.price)
	shop.spent += ride.price
	riding = v
	v.player_seat = seat
	_ride_left = ride.seconds
	body.enter_vehicle(v, v.seat_anchors[seat])
	if body.figure != null:
		body.figure.position = Vector3.ZERO
		body.figure.rotation = Vector3.ZERO
		if _ride_pose == null:
			_ride_pose = SeatPose.passenger(PlaceView.SEAT_HIP, PlaceView.RIDER_FLOOR + PlaceView.HIP_ABOVE_SEAT)
		body.figure.set_seat(_ride_pose)
	stats["rides"] = int(stats.get("rides", 0)) + 1
	_toast(Tr.t("place.toast.ride", [Tr.ref("place.kind.%s" % v.site.kind.id)]), "", 2.6)
	return true


## The ride is over (or the place went away): back on the sand at its ticket spot.
func end_ride() -> void:
	var body := focus as PlayerController
	var v := riding
	riding = null
	if v == null or body == null:
		return
	v.player_seat = -1
	var ride := v.site.kind.ride
	if body.figure != null:
		body.figure.set_seat(null)
	var at := v.site.to_world(ride.entry)
	body.exit_vehicle(WorldOrigin.to_scene(at, v.ground_y + 0.05), v.site.yaw + ride.entry_yaw)


func _step_ride(dt: float) -> void:
	if riding == null:
		return
	_ride_left -= dt
	if _ride_left <= 0.0 or not is_instance_valid(riding):
		end_ride()


## The ACTION button: buys one of the thing the player stands at.
func buy_here() -> void:
	if good == null:
		return
	buy(good.item)


## Buys one unit of an item with the player's money: true when bought. Food and drink start a
## short EAT/DRINK action (`_begin_consume`) instead of healing at once; a game (`&"play"`) and
## stock bought for the basket stay instant.
func buy(item_id: String) -> bool:
	if not _eating.is_empty():
		return false
	var item := catalog.item(item_id)
	var out := shop.buy(item, int(money_of.call()))
	if not bool(out["ok"]):
		stats["refused"] = int(stats["refused"]) + 1
		var why: StringName = out["reason"]
		if item != null and why == &"poor":
			_toast(Tr.t("place.toast.poor", [item.price]), Tr.t(item.name_key()), 2.6)
		elif item != null and why == &"full":
			_toast(Tr.t("place.toast.full"), Tr.t(item.name_key()), 2.6)
		refused.emit(item_id, why)
		return false
	charge.call(int(out["cost"]))
	stats["bought"] = int(stats["bought"]) + 1
	var name := Tr.ref(item.name_key())
	if item.consumed():
		if item.type == &"play":
			heal.call(float(out["health"]))
			_toast(Tr.t("place.toast.played", [name]), "", 3.0)
		else:
			_begin_consume(item, name, float(out["health"]))
	else:
		_toast(Tr.t("place.toast.bought", [name]), Tr.t("place.toast.basket", [shop.count(item.id), Tr.ref(item.unit_key()), name]), 3.0)
	shop.save(save_path)
	bought.emit(item_id, int(out["cost"]))
	return true


## Starts the EAT/DRINK action (G-55x): faces the stall, holds a prop (the approved chai glass for
## a drink, a served-dish mesh for food, exactly as `PlaceView` already gives NPC customers) to the
## mouth with `PlacePoses`, and holds the player's own movement off (`controls_enabled`) until it
## finishes, when `_finish_consume` applies the health and the toast.
func _begin_consume(item: PlaceCatalog.Item, name: Variant, health: float) -> void:
	var body := focus as PlayerController
	var figure: HumanFigure = body.figure if body != null else null
	var drink := item.type == &"drink"
	var prop: MeshInstance3D = null
	if figure != null and figure.poser != null:
		prop = MeshInstance3D.new()
		prop.name = "ConsumedProp"
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var chai := RealHomeProps.find(RealHomeProps.CHAI) if drink else null
		if chai != null:
			prop.mesh = chai.meshes[chai.meshes.size() - 1]
		else:
			prop.mesh = PlaceView.dish_mesh("glass" if drink else item.id)
			prop.material_override = PlaceView.prop_material()
		figure.add_child(prop)
	if body != null:
		if good_view != null:
			var to := WorldOrigin.to_world(good_view.global_position) - _here()
			if to.length_squared() > 0.0001:
				body.yaw = atan2(-to.x, -to.y)
		body.controls_enabled = false
	_eating = {"name": name, "health": health, "drink": drink, "prop": prop, "figure": figure, "body": body, "t": 0.0, "duration": DRINK_DURATION if drink else EAT_DURATION}


## Each physics step while an EAT/DRINK action plays: the hand-to-mouth pose, the prop following
## the palm, then the health and toast once its duration is up.
func _step_eating(dt: float) -> void:
	if _eating.is_empty():
		return
	var t := float(_eating["t"]) + dt
	_eating["t"] = t
	var figure: HumanFigure = _eating["figure"]
	if figure != null and figure.poser != null:
		if bool(_eating["drink"]):
			PlacePoses.drink(figure.poser, t)
			var prop: MeshInstance3D = _eating["prop"]
			if prop != null:
				prop.position = figure.poser.palm(1) + Vector3(0.0, -0.045, -0.02)
		else:
			PlacePoses.eat_standing(figure.poser, t)
	if t >= float(_eating["duration"]):
		_finish_consume()


## The action is over: the prop is gone, the player can move again, then the health lands and
## the toast shows (as `buy` used to do at once).
func _finish_consume() -> void:
	var e := _eating
	_eating = {}
	var prop: MeshInstance3D = e["prop"]
	if prop != null:
		prop.queue_free()
	var body: PlayerController = e["body"]
	if body != null:
		body.controls_enabled = true
	var health: float = e["health"]
	heal.call(health)
	_toast(Tr.t("place.toast.drank" if bool(e["drink"]) else "place.toast.ate", [e["name"]]), Tr.t("place.toast.health", [int(health)]), 3.0)


# --- the place's name when the player walks in ------------------------------------------------

func _greet(here: Vector2) -> void:
	var inside := -1
	for id: int in views:
		if views[id].site.contains(here, -0.3):
			inside = id
			break
	if inside == _inside:
		return
	_inside = inside
	if inside < 0:
		return
	place_entered.emit(inside)
	var s := views[inside].site
	if _clock - float(_greeted.get(inside, -INF)) < GREET_AGAIN or (s.name_en == "" and s.name_ta == ""):
		return
	_greeted[inside] = _clock
	stats["greeted"] = int(stats["greeted"]) + 1
	_toast(place_name(s), Tr.t("place.kind.%s" % s.kind.id), 3.2)


## A place's name in the language setting (Tamil above English in Both).
static func place_name(s: PlaceCatalog.Site) -> String:
	match Tr.mode:
		Tr.Mode.TAMIL:
			return s.name_ta if s.name_ta != "" else s.name_en
		Tr.Mode.BOTH:
			return "%s\n%s" % [s.name_ta, s.name_en] if s.name_ta != "" and s.name_ta != s.name_en else s.name_en
	return s.name_en if s.name_en != "" else s.name_ta


func _toast(title: String, detail: String = "", seconds: float = 3.0) -> void:
	if toast.is_valid():
		toast.call(title, detail, seconds)


## NEW GAME: an empty basket.
func new_game() -> void:
	if shop != null:
		shop.clear()
		shop.save(save_path)


## The place the player is in now (null: none).
func place_here() -> PlaceCatalog.Site:
	return views[_inside].site if _inside >= 0 and views.has(_inside) else null
