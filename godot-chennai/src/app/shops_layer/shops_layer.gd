class_name ShopsLayer
extends Node
## The open shops and petrol bunks of the streets (G-1700, G-1711), composition glue. The rules live
## in `src/places/shops/` (`ShopCatalog`, `ShopRules`, `PetrolBunks`); where shops stand is decided
## by the chunk builder (`OpenFronts`, its `Spot`s arrive with each shown chunk). Round the player:
## - distance levels: beyond `far` only the chunk's own board and open room show (baked with the
##   facade); within `far` the shop-front kit (counter, rolled shutter, awning, tube light) and the
##   goods set's far mesh; within `near` the full goods set; the keeper (a figure of the cast, an
##   adult of the shop's trade) only for the nearest `keepers` shops. All of the shops' meshes are
##   MultiMesh instances of one atlas material (`ShopInstances`), so they cost one draw call per mesh;
## - the petrol bunks within `BUNK_DRAW` metres: forecourt, islands, pumps, canopy, kiosk, a PETROL
##   board, colliders for the islands, pumps, columns and kiosk, and an attendant;
## - the ACTION button at a counter (on foot) opens the shop's touch panel (`ShopPanel`): items,
##   prices, what each does; BUY charges the mission purse, eats/drinks (health back), puts things in
##   the bag (the places' basket, one save) or plays a carrom round. At a bunk the panel sells petrol
##   into the vehicle (`fuel_space`, `fuel_pour`, set by `FuelWiring`) and a 5 L can.
## The game is paused while the panel is open. Distances and counts follow the quality preset.
##
## In the game: `ShopsWiring.add(main)`. Tests give their own catalog, bunks, a plain focus and pool.

signal bought(kind: StringName, item: String, cost: int)
signal panel_opened(kind: StringName)
signal panel_closed

## Seconds between looks for shops to draw and keepers to place.
const CHECK_EVERY := 0.25
## Distance levels by quality preset: goods near/far, metres; shops drawn; keepers drawn.
const LEVELS: Array[Dictionary] = [
	{"near": 16.0, "far": 34.0, "shops": 10, "keepers": 3},
	{"near": 22.0, "far": 46.0, "shops": 16, "keepers": 4},
	{"near": 30.0, "far": 70.0, "shops": 28, "keepers": 6},
]
## The keeper stands this far inside the opening (the room's frame), metres.
const KEEPER_Z := -1.15
## Keepers are drawn only this near, metres.
const KEEPER_REACH := 24.0
## The ACTION button offers a shop within this distance of its counter's front, metres.
const COUNTER_REACH := 2.4
## Petrol bunks drawn within this distance, metres; their low mesh beyond `BUNK_NEAR`.
const BUNK_DRAW := 220.0
const BUNK_NEAR := 80.0
## The attendant is drawn within this distance of a bunk.
const BUNK_KEEPER := 40.0
## On foot, the PETROL panel opens within this distance of a pump island, metres.
const ISLAND_REACH := 3.0
## Shop kinds without the kit's counter (a carrom club is a room of boards).
const NO_COUNTER: Array[StringName] = [&"carrom", &"salon"]
## The petrol board's category (sign_categories.json).
const PETROL_SIGN := "petrol"
## The bunk model's frame (petrol_bunk.glb, +Z towards the road): island top, kiosk centre, the board
## on the canopy's road-side fascia.
const ISLAND_TOP := 0.15
const KIOSK_Z := -5.2
const BOARD_AT := Vector3(0.0, 5.46, 4.08)
## The panel's title of each shop kind.
const KIND_KEYS: Dictionary[StringName, String] = {
	&"fruit": "shop.kind.fruit", &"juice": "shop.kind.juice", &"vegetables": "shop.kind.vegetables",
	&"fish": "shop.kind.fish", &"snacks": "shop.kind.snacks", &"tea": "shop.kind.tea",
	&"grocery": "shop.kind.grocery", &"medical": "shop.kind.medical", &"mobile": "shop.kind.mobile",
	&"carrom": "shop.kind.carrom", &"bakery": "shop.kind.bakery", &"textiles": "shop.kind.textiles",
	&"hardware": "shop.kind.hardware", &"salon": "shop.kind.salon", &"tailor": "shop.kind.tailor",
	&"flowers": "shop.kind.flowers", &"books": "shop.kind.books", &"footwear": "shop.kind.footwear",
	&"repair": "shop.kind.repair", &"petrol": "shop.kind.petrol",
}
## Below this health a healing thing in the bag is offered on ACTION.
const HURT := 60.0
## Seconds a keeper turns to serve after a sale.
const SERVE_SECONDS := 2.5

var world: CityWorld
## The player's body: shops follow it.
var focus: Node3D
var pool: PeoplePool
var catalog: ShopCatalog = null
var bunks: PetrolBunks = null
var models: ShopModels = ShopModels.new()
var instances: ShopInstances = null
var panel: ShopPanel = null
var canvas: CanvasLayer = null
## Set by the composition root: on foot now, the purse, health and the HUD's toast.
var on_foot: Callable = func() -> bool: return true
var money_of: Callable = func() -> int: return 0
var charge: Callable = func(_rupees: int) -> void: pass
var earn: Callable = func(_rupees: int) -> void: pass
var heal: Callable = func(_amount: float) -> void: pass
## The player's health now (0..`Combat.PLAYER_MAX_HEALTH`): healing bag items are offered when hurt.
var health_of: Callable = func() -> float: return 100.0
var toast: Callable = Callable()
## The bag: the places' basket (`PlacesLayer.shop`); null makes our own from the save.
var bag_of: Callable = func() -> PlaceShop: return null
## Petrol: room in the vehicle being filled (litres; < 0: no vehicle here) and pouring into it.
var fuel_space: Callable = func() -> float: return -1.0
var fuel_pour: Callable = func(_litres: float) -> float: return 0.0
var save_path: String = SaveStore.DEFAULT_PATH
var active: bool = true
## Distance levels (from the quality preset, `apply_level`).
var near: float = 22.0
var far: float = 46.0
var max_shops: int = 16
var max_keepers: int = 4
## Pause the game while the panel is open (tests switch it off).
var pause_on_open: bool = true
var stats: Dictionary = {"spots": 0, "shown": 0, "near": 0, "keepers": 0, "bunks": 0, "bought": 0, "refused": 0, "panels": 0}

## Chunk cell → its open shops.
var _spots: Dictionary[Vector2i, Array] = {}
## The shops drawn now, nearest first, and their distances.
var _shown: Array[OpenFronts.Spot] = []
var _shown_d: PackedFloat32Array = PackedFloat32Array()
var _keepers: Dictionary[String, PersonView] = {}
var _keeper_spots: Dictionary[String, OpenFronts.Spot] = {}
var _serve_until: Dictionary[String, float] = {}
var _bunk_views: Dictionary[int, Node3D] = {}
var _bunk_far: Dictionary[int, bool] = {}
var _bunk_keepers: Dictionary[int, PersonView] = {}
var _open_spot: OpenFronts.Spot = null
var _open_bunk: PetrolBunks.Bunk = null
var _own_bag: PlaceShop = null
var _rng := RandomNumberGenerator.new()
var _check: float = 0.0
var _clock: float = 0.0
var _sign_mesh: ArrayMesh = null


static func make(city: CityWorld, player_body: Node3D, people: PeoplePool, shops: ShopCatalog = null, petrol: PetrolBunks = null, save_file: String = SaveStore.DEFAULT_PATH) -> ShopsLayer:
	var l := ShopsLayer.new()
	l.name = "ShopsLayer"
	l.world = city
	l.focus = player_body
	l.pool = people
	l.catalog = shops
	l.bunks = petrol
	l.save_path = save_file
	l.process_physics_priority = 17
	return l


## Reads the catalog and bunks (worker thread), loads the keepers of the cast and starts the kit's
## load. "" or what went wrong.
func prepare() -> String:
	if catalog == null:
		catalog = await BackgroundTask.start(func() -> ShopCatalog: return ShopCatalog.load_file()).finish(get_tree()) as ShopCatalog
	if catalog == null or catalog.error != "":
		push_warning("shops: %s" % (catalog.error if catalog != null else "no catalog"))
		if catalog == null:
			return "The shops could not be read."
	if bunks == null:
		bunks = await BackgroundTask.start(func() -> PetrolBunks: return PetrolBunks.load_file()).finish(get_tree()) as PetrolBunks
	if bunks != null and bunks.error != "":
		push_warning("shops: %s" % bunks.error)
	_rng.seed = 1700
	apply_level(QualitySettings.shared().current().get("preset", QualitySettings.MEDIUM) as int)
	# Keepers load on demand (`keeper_for`), one figure model at a time, never at the start (G-1153).
	models.request(ShopModels.KIT)
	instances = ShopInstances.new()
	instances.name = "ShopInstances"
	add_child(instances)
	canvas = CanvasLayer.new()
	canvas.name = "ShopUi"
	canvas.layer = 6
	canvas.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)
	panel = ShopPanel.new()
	canvas.add_child(panel)
	panel.chosen.connect(_on_row)
	panel.closed.connect(_on_closed)
	if world != null and world.streamer != null:
		world.streamer.chunk_shown.connect(_on_chunk_shown)
		world.streamer.chunk_hidden.connect(_on_chunk_hidden)
		for cell in world.streamer.shown_cells():
			_on_chunk_shown(cell)
	WorldOrigin.shifted.connect(func(_o: Vector3) -> void: _check = CHECK_EVERY)
	return ""


## The distance levels of a quality preset (0 Low, 1 Medium, 2 High).
func apply_level(preset: int) -> void:
	var l: Dictionary = LEVELS[clampi(preset, 0, LEVELS.size() - 1)]
	near = float(l["near"])
	far = float(l["far"])
	max_shops = int(l["shops"])
	max_keepers = int(l["keepers"])


## Whether a cast id is a child or teenager (never a keeper).
static func keeper_is_minor(people: PeoplePool, id: String) -> bool:
	var e := people.manifest.entry(id) if people != null and people.manifest != null else {}
	return CastPicker.is_minor(e)


func _on_chunk_shown(cell: Vector2i) -> void:
	var b := world.streamer.build_of(cell)
	if b == null:
		return
	var open: Array = []
	for s in b.shop_spots:
		if s.kind != &"":
			open.append(s)
	if not open.is_empty():
		_spots[cell] = open
	_check = CHECK_EVERY


func _on_chunk_hidden(cell: Vector2i) -> void:
	_spots.erase(cell)
	_check = CHECK_EVERY


## Adds open shops directly (tests and tools without streamed chunks).
func add_spots(cell: Vector2i, spots: Array[OpenFronts.Spot]) -> void:
	_spots[cell] = spots
	_check = CHECK_EVERY


func _here() -> Vector2:
	return WorldOrigin.to_world(focus.global_position)


func _physics_process(dt: float) -> void:
	if not active or focus == null or catalog == null:
		return
	_clock += dt
	_check += dt
	if _check >= CHECK_EVERY:
		_check = 0.0
		var here := _here()
		_refresh(here)
		_place_keepers(here)
		_stream_bunks(here)


func _process(dt: float) -> void:
	if not active:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam := camera.global_position if camera != null else (focus.global_position if focus != null else Vector3.ZERO)
	for key: String in _keepers:
		var fig := _keepers[key]
		var s := _keeper_spots[key]
		fig.transform = keeper_transform(s)
		var serving := float(_serve_until.get(key, 0.0)) > _clock
		fig.play(&"talk" if serving else &"idle", 0.0, float(s.bay) * 0.37)
		var seen := camera == null or camera.is_position_in_frustum(fig.global_position + Vector3(0, 1.0, 0))
		fig.advance(dt, fig.global_position.distance_to(cam), seen)
	for id: int in _bunk_keepers:
		var f := _bunk_keepers[id]
		var b := bunks.bunks[id]
		var at := b.to_world(b.islands()[0].x + 1.3, b.islands()[0].y)
		f.transform = Transform3D(Basis(Vector3.UP, b.yaw + PI), WorldOrigin.to_scene(at, _ground(b.at)))
		f.play(&"idle", 0.0, 0.5)
		f.advance(dt, f.global_position.distance_to(cam), camera == null or camera.is_position_in_frustum(f.global_position + Vector3(0, 1.0, 0)))


# --- the shops round the player ----------------------------------------------------------------

## A shop's frame in the scene (x across the opening scaled to its width, z out of the room).
static func shop_transform(s: OpenFronts.Spot) -> Transform3D:
	var sx := s.width / OpenFronts.DESIGN_WIDTH
	var sz := s.depth / OpenFronts.DEPTH
	return Transform3D(Basis(Vector3.UP, s.yaw) * Basis.from_scale(Vector3(sx, 1.0, sz)), WorldOrigin.to_scene(s.at, 0.0))


static func keeper_transform(s: OpenFronts.Spot) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, s.yaw + PI), WorldOrigin.to_scene(s.to_world(0.0, KEEPER_Z * s.depth / OpenFronts.DEPTH), 0.0))


func _refresh(here: Vector2) -> void:
	var found: Array[Array] = []
	var total := 0
	var far2 := far * far
	for cell: Vector2i in _spots:
		for s: OpenFronts.Spot in _spots[cell]:
			total += 1
			var d2 := s.at.distance_squared_to(here)
			if d2 <= far2:
				found.append([d2, s])
	found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	if found.size() > max_shops:
		found.resize(max_shops)
	_shown.clear()
	_shown_d.clear()
	for f in found:
		_shown.append(f[1] as OpenFronts.Spot)
		_shown_d.append(sqrt(float(f[0])))
	stats["spots"] = total
	stats["shown"] = _shown.size()
	_draw_shops()


func _draw_shops() -> void:
	var lists: Dictionary[String, Array] = {}
	var kit_ready := models.ready(ShopModels.KIT)
	if instances != null and models.material != null:
		instances.material = models.material
	var near_count := 0
	for i in _shown.size():
		var s := _shown[i]
		var base := shop_transform(s)
		if kit_ready:
			var kit := models.loaded(ShopModels.KIT)
			for part in ShopModels.KIT_PARTS:
				if part == "counter" and NO_COUNTER.has(s.kind):
					continue
				var m := kit.mesh(part)
				if m != null:
					_push(lists, "kit_" + part, m, base * kit.xform(part))
		if not models.ready(s.kind):
			continue
		var goods := models.loaded(s.kind)
		var is_near := _shown_d[i] <= near
		var part := "near" if is_near else "far"
		var mesh := goods.mesh(part)
		if mesh == null:
			part = "near"
			mesh = goods.mesh(part)
		if mesh != null:
			_push(lists, String(s.kind) + "_" + part, mesh, base * goods.xform(part))
			if is_near:
				near_count += 1
	stats["near"] = near_count
	if instances != null:
		instances.set_instances(lists)


static func _push(lists: Dictionary[String, Array], key: String, mesh: Mesh, xform: Transform3D) -> void:
	if not lists.has(key):
		lists[key] = [mesh, [] as Array[Transform3D]]
	((lists[key] as Array)[1] as Array).append(xform)


func _place_keepers(here: Vector2) -> void:
	var want: Dictionary[String, OpenFronts.Spot] = {}
	for i in _shown.size():
		if want.size() >= max_keepers or _shown_d[i] > minf(KEEPER_REACH, far):
			break
		var s := _shown[i]
		if keeper_for(s) != "":
			want[s.key()] = s
	for key: String in _keepers.keys():
		if not want.has(key):
			_keepers[key].queue_free()
			_keepers.erase(key)
			_keeper_spots.erase(key)
	var made := false
	for key: String in want:
		if _keepers.has(key) or made or pool == null:
			continue
		var fig := pool.make_view(keeper_for(want[key]))
		if fig == null:
			continue
		fig.name = "Keeper_" + key.replace(":", "_")
		add_child(fig)
		_keepers[key] = fig
		_keeper_spots[key] = want[key]
		fig.transform = keeper_transform(want[key])
		made = true
	stats["keepers"] = _keepers.size()


## Who keeps a shop: an adult of its trade the pool has, stable per shop ("" when none).
func keeper_for(s: OpenFronts.Spot) -> String:
	var k := catalog.kind(s.kind) if catalog != null else null
	if k == null or pool == null:
		return ""
	var list := PackedStringArray()
	for id in k.cast:
		if pool.has_person(id) and not keeper_is_minor(pool, id):
			list.append(id)
	if list.is_empty():
		# None of the trade is loaded yet: load the first adult of it in the background.
		for id in k.cast:
			if pool.manifest.model_path(id) != "" and not keeper_is_minor(pool, id):
				_load_keeper(id)
				break
		return ""
	return list[absi(s.building * 31 + s.wall * 7 + s.bay) % list.size()]


var _keeper_loading: bool = false


## Loads one keeper's figure model through the pool (one at a time, threaded).
func _load_keeper(id: String) -> void:
	if _keeper_loading or pool == null or not is_inside_tree():
		return
	_keeper_loading = true
	var error := await pool.prepare(PackedStringArray([id]))
	if error != "":
		push_warning("shops: keeper %s: %s" % [id, error])
	_keeper_loading = false


# --- petrol bunks --------------------------------------------------------------------------------

func _ground(at: Vector2) -> float:
	if world == null or world.drawn_ground == null:
		return 0.0
	return clampf(world.drawn_ground.height_at(at, 0.0), 0.0, 0.4)


func _stream_bunks(here: Vector2) -> void:
	if bunks == null:
		return
	var wanted: Dictionary[int, bool] = {}
	for b in bunks.near(here, BUNK_DRAW):
		if world != null and not world.world_ready_around(b.at, 1.0):
			continue
		wanted[b.id] = true
	for id: int in _bunk_views.keys():
		if not wanted.has(id):
			_bunk_views[id].queue_free()
			_bunk_views.erase(id)
			_bunk_far.erase(id)
	if not wanted.is_empty() and not models.ready(ShopModels.BUNK):
		return
	for id: int in wanted:
		var b := bunks.bunks[id]
		var is_far := b.at.distance_to(here) > BUNK_NEAR
		if _bunk_views.has(id) and _bunk_far.get(id, false) == is_far:
			_bunk_views[id].position = WorldOrigin.to_scene(b.at, _ground(b.at))
			continue
		if _bunk_views.has(id):
			_bunk_views[id].queue_free()
		var v := bunk_view(b, is_far)
		add_child(v)
		_bunk_views[id] = v
		_bunk_far[id] = is_far
	stats["bunks"] = _bunk_views.size()
	for id: int in _bunk_keepers.keys():
		if not _bunk_views.has(id) or bunks.bunks[id].at.distance_to(here) > BUNK_KEEPER:
			_bunk_keepers[id].queue_free()
			_bunk_keepers.erase(id)
	if pool == null:
		return
	var petrol := catalog.kind(&"petrol")
	for id: int in _bunk_views:
		if _bunk_keepers.has(id) or bunks.bunks[id].at.distance_to(here) > BUNK_KEEPER or petrol == null:
			continue
		var who := ""
		for cast in petrol.cast:
			if pool.has_person(cast) and not keeper_is_minor(pool, cast):
				who = cast
				break
		if who == "":
			_load_keeper(petrol.cast[0])
			break
		var f := pool.make_view(who)
		if f != null:
			f.name = "Attendant_%d" % id
			add_child(f)
			_bunk_keepers[id] = f
		break


## The drawn bunk: its parts placed in the bunk's frame (near) or its one low mesh (far), the PETROL
## board on the canopy and colliders for what a vehicle must not drive through.
func bunk_view(b: PetrolBunks.Bunk, is_far: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "Bunk_%d" % b.id
	root.position = WorldOrigin.to_scene(b.at, _ground(b.at))
	root.rotation.y = b.yaw
	var model := models.loaded(ShopModels.BUNK)
	if model == null or model.error != "":
		return root
	if is_far:
		_part(root, model, "far", Transform3D.IDENTITY)
		return root
	var compact := b.size == &"compact"
	var scale := Vector3(0.75, 1.0, 0.65) if compact else Vector3.ONE
	_part(root, model, "forecourt", Transform3D(Basis.from_scale(scale), Vector3.ZERO))
	_part(root, model, "canopy", Transform3D.IDENTITY if not compact else Transform3D(Basis.from_scale(Vector3(0.8, 1.0, 1.0)), Vector3.ZERO))
	if not compact:
		_part(root, model, "kiosk", Transform3D.IDENTITY)
	var body := StaticBody3D.new()
	body.name = "Solids"
	root.add_child(body)
	# The bunk's local +Z points to the road (its yaw turns +Z onto the wall-out normal, as shops).
	for isl in b.islands():
		var at := Vector3(isl.x, 0.0, isl.y)
		_part(root, model, "island", Transform3D(Basis.IDENTITY, at))
		for side: float in [-1.0, 1.0]:
			_part(root, model, "pump", Transform3D(Basis.IDENTITY, at + Vector3(side, ISLAND_TOP, 0.0)))
		_box(body, Vector3(3.5, 2.0, 1.0), at + Vector3(0, 1.0, 0))
	# The canopy's four columns (shops_manifest.json layout).
	for cx: float in [-4.6, 4.6]:
		for cz: float in [-2.6, 2.6]:
			_box(body, Vector3(0.4, 5.0, 0.4), Vector3(cx * (0.8 if compact else 1.0), 2.5, cz))
	if not compact:
		_box(body, Vector3(4.4, 3.0, 3.6), Vector3(0.0, 1.5, KIOSK_Z))
	if world != null and world.materials != null and world.materials.kit != null:
		var sign := MeshInstance3D.new()
		sign.name = "PetrolBoard"
		sign.mesh = petrol_sign_mesh()
		sign.material_override = world.materials.kit
		sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sign.position = BOARD_AT
		root.add_child(sign)
	return root


func _part(root: Node3D, model: ShopModels.Loaded, part: String, xform: Transform3D) -> void:
	var m := model.mesh(part)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = part.capitalize().replace(" ", "")
	mi.mesh = m
	mi.material_override = models.material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if part == "forecourt" or part == "island" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.transform = xform * model.xform(part)
	root.add_child(mi)


static func _box(body: StaticBody3D, size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = at
	body.add_child(cs)


## The PETROL signboard: a 4 x 0.7 m board with the category word of the city's sign atlas, facing
## the road (+Z of the bunk is towards the road; the board faces -Z of its node turned to the road).
func petrol_sign_mesh() -> ArrayMesh:
	if _sign_mesh != null:
		return _sign_mesh
	var table := SignCategories.shared()
	var uv := CityAtlas.kit_uv(CityAtlas.sign_rect(table.id_of(PETROL_SIGN)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 2.0
	var h := 0.35
	# The board faces the bunk's +Z, the road.
	var corners: Array[Vector3] = [Vector3(-w, -h, 0), Vector3(w, -h, 0), Vector3(w, h, 0), Vector3(-w, h, 0)]
	var uvs: Array[Vector2] = [Vector2(uv.x, uv.w), Vector2(uv.y, uv.w), Vector2(uv.y, uv.z), Vector2(uv.x, uv.z)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.BACK)
		st.set_uv(uvs[k])
		st.add_vertex(corners[k])
	_sign_mesh = st.commit()
	return _sign_mesh


# --- the ACTION button and the panel -----------------------------------------------------------

## The shop whose counter the player stands at (on foot), or null.
func shop_here() -> OpenFronts.Spot:
	if focus == null:
		return null
	var here := _here()
	var best: OpenFronts.Spot = null
	var best_d := COUNTER_REACH
	for s in _shown:
		var front := s.to_world(0.0, 0.45)
		var d := front.distance_to(here)
		# In front of the opening, not behind the wall.
		if d <= best_d and (here - s.at).dot(s.normal()) > -0.2:
			best_d = d
			best = s
	return best


## The bunk whose pump island the player stands at (on foot), or null.
func bunk_here() -> PetrolBunks.Bunk:
	if bunks == null or focus == null:
		return null
	var here := _here()
	for b in bunks.near(here, 20.0):
		for isl in b.islands():
			if b.to_world(isl.x, isl.y).distance_to(here) <= ISLAND_REACH:
				return b
	return null


## The ACTION button's source (`ActionContext.add_source`): open the shop or bunk at hand.
func offer() -> Variant:
	if not active or catalog == null or (panel != null and panel.is_open()) or not bool(on_foot.call()):
		return null
	var b := bunk_here()
	if b != null:
		var cb := ActionCandidate.make(Tr.t("shop.act.petrol"), ActionContext.P_TALK, 1.0, func() -> void: open_bunk(b))
		return cb
	var s := shop_here()
	if s == null:
		return _use_offer()
	var c := ActionCandidate.make(Tr.t("shop.act.shop"), ActionContext.P_TALK, s.to_world(0.0, 0.45).distance_to(_here()), func() -> void: open_shop(s))
	return c


## Hurt (under `HURT` health) with a healing thing in the bag: ACTION uses the best one (low priority,
## anything else at hand wins).
func _use_offer() -> ActionCandidate:
	if float(health_of.call()) >= HURT:
		return null
	var b := the_bag()
	for id in catalog.healing_items():
		if b.count(id) > 0:
			return ActionCandidate.make(Tr.t("shop.act.use", [Tr.ref(catalog.item(id).name_key())]), ActionContext.P_ENTER - 5, 99.0, func() -> void: use_item(id))
	return null


## Uses one bag item that heals: true when used.
func use_item(id: String) -> bool:
	var b := the_bag()
	var effect := ShopRules.use(catalog, b, id)
	if effect.is_empty() or not effect.has("health"):
		return false
	heal.call(float(effect["health"]))
	b.save(save_path)
	_toast(Tr.t("shop.toast.used", [Tr.ref(catalog.item(id).name_key())]), Tr.t("place.toast.health", [int(effect["health"])]))
	return true


func the_bag() -> PlaceShop:
	var b := bag_of.call() as PlaceShop
	if b != null:
		return b
	if _own_bag == null:
		_own_bag = PlaceShop.load_from(SaveStore.new(save_path).read())
	return _own_bag


func _wallet() -> String:
	return "₹%s" % MissionSession.rupees(int(money_of.call()))


## Opens a shop's panel.
func open_shop(s: OpenFronts.Spot) -> void:
	if panel == null or catalog.kind(s.kind) == null:
		return
	_open_spot = s
	_open_bunk = null
	_serve(s)
	panel.open(Tr.t(KIND_KEYS.get(s.kind, "shop.act.shop")), _wallet(), shop_rows(s.kind))
	_opened(s.kind)


## Opens a petrol bunk's panel (on foot at an island, or from the driving HUD's PETROL button).
func open_bunk(b: PetrolBunks.Bunk) -> void:
	if panel == null:
		return
	_open_bunk = b
	_open_spot = null
	panel.open(Tr.t("shop.kind.petrol"), _wallet(), bunk_rows())
	_opened(&"petrol")


func _opened(kind: StringName) -> void:
	stats["panels"] = int(stats["panels"]) + 1
	if pause_on_open and is_inside_tree():
		get_tree().paused = true
	panel_opened.emit(kind)


func _on_closed() -> void:
	_open_spot = null
	_open_bunk = null
	if pause_on_open and is_inside_tree():
		get_tree().paused = false
	panel_closed.emit()


func is_panel_open() -> bool:
	return panel != null and panel.is_open()


## The rows of a shop kind's panel.
func shop_rows(kind: StringName) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var k := catalog.kind(kind)
	if k == null:
		return rows
	var money := int(money_of.call())
	var bag := the_bag()
	for id in k.items:
		var it := catalog.item(id)
		rows.append({"id": id, "title": Tr.t(it.name_key()), "detail": "%s · %s" % [Tr.line("place.price", [it.price, Tr.ref(it.unit_key())]), effect_text(it, bag.count(id))], "button": Tr.t("place.act.%s" % ShopCatalog.verb_of(it), [it.price]), "disabled": not bag.can_buy(it, money)})
	return rows


## What a thing does, in words.
func effect_text(it: PlaceCatalog.Item, held: int) -> String:
	var use := catalog.use_of(it.id)
	var play := catalog.plays.get(it.id, {}) as Dictionary
	if not play.is_empty():
		return Tr.t("shop.detail.prize", [int(play.get("prize", 0))])
	if it.consumed():
		return Tr.t("shop.detail.health", [it.health]) if it.health > 0 else Tr.t("shop.detail.service")
	if use.has("fuel"):
		return Tr.t("shop.detail.can", [float(use["fuel"]), held])
	if use.has("health"):
		return Tr.t("shop.detail.bag_heal", [held, int(use["health"])])
	return Tr.t("shop.detail.bag", [held])


## The rows of a petrol bunk's panel: petrol into the vehicle (full, ₹100, ₹200), then the can and
## the bunk's other goods.
func bunk_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var money := int(money_of.call())
	var space := float(fuel_space.call())
	for wanted: int in [0, 100, 200]:
		var q := ShopRules.petrol_quote(maxf(space, 0.0), money, wanted)
		var litres := float(q["litres"])
		var title := Tr.t("shop.petrol.full") if wanted == 0 else Tr.t("shop.petrol.worth", [wanted])
		var detail := Tr.t("shop.petrol.none") if space < 0.0 else (Tr.t("shop.petrol.tank_full") if space < 0.1 else Tr.t("shop.petrol.litres", [snappedf(litres, 0.1), ShopCatalog.PETROL_PRICE]))
		rows.append({"id": "petrol:%d" % wanted, "title": title, "detail": detail, "button": Tr.t("shop.act.fill", [int(q["cost"])]), "disabled": space < 0.1 or litres <= 0.0})
	var k := catalog.kind(&"petrol")
	if k != null:
		var bag := the_bag()
		for id in k.items:
			var it := catalog.item(id)
			rows.append({"id": id, "title": Tr.t(it.name_key()), "detail": "%s · %s" % [Tr.line("place.price", [it.price, Tr.ref(it.unit_key())]), effect_text(it, bag.count(id))], "button": Tr.t("place.act.%s" % ShopCatalog.verb_of(it), [it.price]), "disabled": not bag.can_buy(it, money)})
	return rows


func _on_row(id: String) -> void:
	if id.begins_with("petrol:"):
		buy_petrol(int(id.trim_prefix("petrol:")))
	else:
		buy(id)
	if panel != null and panel.is_open():
		panel.refresh(_wallet(), bunk_rows() if _open_bunk != null else (shop_rows(_open_spot.kind) if _open_spot != null else ([] as Array[Dictionary])))


## Buys one of an item at the open shop (or bunk): true when bought.
func buy(item_id: String) -> bool:
	var it := catalog.item(item_id)
	if it == null:
		return false
	var bag := the_bag()
	var out := ShopRules.buy(catalog, bag, item_id, int(money_of.call()), _rng.randf())
	var name := Tr.ref(it.name_key())
	if not bool(out["ok"]):
		stats["refused"] = int(stats["refused"]) + 1
		var why: StringName = out["reason"]
		if why == &"poor":
			_toast(Tr.t("place.toast.poor", [it.price]), Tr.t(it.name_key()))
		elif why == &"full":
			_toast(Tr.t("place.toast.full"), Tr.t(it.name_key()))
		return false
	var cost := int(out["cost"])
	charge.call(cost)
	stats["bought"] = int(stats["bought"]) + 1
	var prize := int(out["prize"])
	if catalog.plays.has(item_id):
		if prize > 0:
			earn.call(prize)
			_toast(Tr.t("shop.toast.won", [prize]), Tr.t(it.name_key()))
		else:
			_toast(Tr.t("shop.toast.lost"), Tr.t(it.name_key()))
	elif it.type == &"food" or it.type == &"drink":
		heal.call(float(out["health"]))
		_toast(Tr.t("place.toast.drank" if it.type == &"drink" else "place.toast.ate", [name]), Tr.t("place.toast.health", [int(out["health"])]))
	elif it.consumed():
		if int(out["health"]) > 0:
			heal.call(float(out["health"]))
		_toast(Tr.t("shop.toast.done", [name]), "")
	else:
		_toast(Tr.t("place.toast.bought", [name]), Tr.t("place.toast.basket", [bag.count(item_id), Tr.ref(it.unit_key()), name]))
	bag.save(save_path)
	if _open_spot != null:
		_serve(_open_spot)
	bought.emit(_open_spot.kind if _open_spot != null else &"petrol", item_id, cost)
	return true


## Buys petrol for the vehicle at the bunk: `rupees` worth (0: a full tank). True when poured.
func buy_petrol(rupees: int) -> bool:
	var space := float(fuel_space.call())
	if space < 0.1:
		_toast(Tr.t("shop.petrol.none") if space < 0.0 else Tr.t("shop.petrol.tank_full"), "")
		return false
	var q := ShopRules.petrol_quote(space, int(money_of.call()), rupees)
	var litres := float(q["litres"])
	if litres <= 0.0:
		_toast(Tr.t("place.toast.poor", [ceili(0.1 * ShopCatalog.PETROL_PRICE)]), Tr.t("shop.kind.petrol"))
		stats["refused"] = int(stats["refused"]) + 1
		return false
	var poured := float(fuel_pour.call(litres))
	var cost := ceili(poured * ShopCatalog.PETROL_PRICE)
	charge.call(cost)
	stats["bought"] = int(stats["bought"]) + 1
	_toast(Tr.t("shop.toast.filled", [snappedf(poured, 0.1)]), "₹%d" % cost)
	bought.emit(&"petrol", "petrol", cost)
	return true


func _serve(s: OpenFronts.Spot) -> void:
	_serve_until[s.key()] = _clock + SERVE_SECONDS


func _toast(title: String, detail: String, seconds: float = 2.6) -> void:
	if toast.is_valid():
		toast.call(title, detail, seconds)


## NEW GAME: nothing kept here (the bag is the places' basket and is cleared there).
func new_game() -> void:
	if panel != null:
		panel.close()


## The shops drawn now (tests).
func shown() -> Array[OpenFronts.Spot]:
	return _shown


func keeper_count() -> int:
	return _keepers.size()


func keeper_of(s: OpenFronts.Spot) -> PersonView:
	return _keepers.get(s.key())
