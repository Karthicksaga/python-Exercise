class_name BeachAnimals
extends Node3D
## Street dogs and led ponies on the sand round the player (G-556): composition glue over `SandWalk`.
## Near a beach place (the places catalog's sites on sand) it finds sand points on a worker, then
## shows a few dogs that walk, trot, stand and lie about, and ponies walking slowly beside their
## handler (a walker of the cast). Models: the realistic dog and pony of `assets/animals/real`
## (`AnimalModels`, G-675); the older CC0 ones of `assets/animals` stand in only when a real file is
## missing. Never on unloaded ground; nothing here can be hit.

const DOG_ID := "street_dog"
const HORSE_ID := "beach_pony"
const DOG_FALLBACK := "res://assets/animals/street_dog.glb"
const HORSE_FALLBACK := "res://assets/animals/beach_horse.glb"
## Animals are made for sand within this distance of the player and freed beyond FREE, metres.
const NEAR := 120.0
const FREE := 170.0
const DOGS_PER_PATCH := 5
const HORSES_PER_PATCH := 1
## Clip speeds (m/s at speed_scale 1), estimated from the clips' stride against the model's legs.
## The real dog's are in its manifest (`clip_speeds`); these are for the stand-ins and the pony.
const DOG_WALK_CLIP := 1.0
const HORSE_WALK_CLIP := 1.2
## Faster than this the real dog trots, metres per second.
const DOG_TROT_FROM := 1.4
## The dogs keep this far from the player when choosing where to go, metres.
const KEEP := 3.0

var world: CityWorld
var focus: Node3D
var pool: PeoplePool
var walkers: PackedStringArray = PackedStringArray()
var catalog: PlaceCatalog
var active: bool = true
## Load the models only when a beach is near (phones, G-1153); false loads them in `prepare`. Tests set it.
var on_demand: bool = OS.has_feature("mobile")
var stats: Dictionary = {"patches": 0, "dogs": 0, "horses": 0}

var _scenes: Dictionary[String, PackedScene] = {}
var _patches: Dictionary[int, Patch] = {}
var _tasks: Dictionary[int, BackgroundTask] = {}
var _pending_animals: Array[Dictionary] = []
var _check: float = 0.0


class Animal:
	extends RefCounted
	var node: Node3D
	var player: AnimationPlayer
	var walk: SandWalk.Wanderer
	var clip_speed: float = 1.0
	var horse: bool = false
	## The model is the realistic one.
	var real: bool = false
	var handler: PersonView = null


class Patch:
	extends RefCounted
	var site_id: int = 0
	var points: PackedVector2Array = PackedVector2Array()
	var animals: Array[Animal] = []


static func make(city: CityWorld, player_body: Node3D, people: PeoplePool, walker_ids: PackedStringArray, places: PlaceCatalog) -> BeachAnimals:
	var b := BeachAnimals.new()
	b.name = "BeachAnimals"
	b.world = city
	b.focus = player_body
	b.pool = people
	b.walkers = walker_ids
	b.catalog = places
	return b


## The model file of the dog or the pony: the real one, or the stand-in when it is missing.
static func model_path(horse: bool) -> String:
	var id := HORSE_ID if horse else DOG_ID
	if AnimalModels.available(id):
		return AnimalModels.path(id)
	return HORSE_FALLBACK if horse else DOG_FALLBACK


## On a phone nothing loads at the start (G-1153): the dog and the pony load in the background, a
## few files at a time, once a beach is near (`_models_ready`). Elsewhere every animal model loads
## behind the loading screen as before 7 Dec (owner's rule: mobile-only shortcuts), through the
## throttle. Always "".
func prepare() -> String:
	if on_demand:
		return ""
	await AnimalModels.preload_all(get_tree())
	while not _models_ready():
		await get_tree().process_frame
	return ""


## True once the dog's and the pony's scenes are in `_scenes`; asks for them (a threaded load
## through `ThreadedLoads`) when they are not. Main thread.
func _models_ready() -> bool:
	var out := true
	for horse: bool in [false, true]:
		var path := model_path(horse)
		if _scenes.has(path):
			continue
		var id := HORSE_ID if horse else DOG_ID
		if path == AnimalModels.path(id):
			if AnimalModels.ready(id) and AnimalModels.scene(id) != null:
				_scenes[path] = AnimalModels.scene(id)
			else:
				out = false
			continue
		# A stand-in (the real file is missing).
		var st := ThreadedLoads.status(path)
		if st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ThreadedLoads.request(path)
			out = false
		elif st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			out = false
		else:
			var scene := ThreadedLoads.take(path) as PackedScene
			if scene != null:
				_scenes[path] = scene
			else:
				out = false
	return out


func _here() -> Vector2:
	return WorldOrigin.to_world(focus.global_position)


func _process(dt: float) -> void:
	if not active or focus == null or catalog == null:
		return
	var here := _here()
	_check += dt
	if _check >= 0.5:
		_check = 0.0
		_stream(here)
	if not _pending_animals.is_empty():
		_spawn_one_queued()
	for id: int in _patches:
		var patch := _patches[id]
		for a in patch.animals:
			_step(a, patch, dt, here)


## Patches round beach sites near the player: sand points on a worker, animals once they are in.
func _stream(here: Vector2) -> void:
	for id: int in _patches.keys():
		if catalog.sites[id].centre().distance_to(here) > FREE:
			for a in _patches[id].animals:
				a.node.queue_free()
				if a.handler != null:
					a.handler.queue_free()
			_patches.erase(id)
			for q_idx in range(_pending_animals.size() - 1, -1, -1):
				if int(_pending_animals[q_idx]["site_id"]) == id:
					_pending_animals.remove_at(q_idx)
	for s in catalog.near(here, NEAR):
		if s.kind.ground != &"sand" or _patches.has(s.id):
			continue
		if not _tasks.has(s.id):
			if _tasks.size() < 1 and (world == null or world.world_ready_around(s.centre(), 1.0)):
				var source: WorldSource = world.source if world != null else null
				var centre: Vector2 = s.centre()
				if source != null:
					_tasks[s.id] = BackgroundTask.start(func() -> PackedVector2Array: return SandWalk.sand_points(source, centre))
			continue
		if not _tasks[s.id].is_done():
			continue
		# The models load once a beach is near, never at the start (G-1153).
		if not _models_ready():
			continue
		var points := _tasks[s.id].result() as PackedVector2Array
		_tasks.erase(s.id)
		# Patches of neighbouring sites overlap: one patch per 60 m.
		var near_other := false
		for id: int in _patches:
			if catalog.sites[id].centre().distance_to(s.centre()) < 60.0:
				near_other = true
		if near_other:
			continue
		_queue_patch(s, points)
		break
	stats["patches"] = _patches.size()


func _queue_patch(s: PlaceCatalog.Site, points: PackedVector2Array) -> void:
	var patch := Patch.new()
	patch.site_id = s.id
	patch.points = points
	_patches[s.id] = patch
	if points.size() < 6:
		return
	for k in DOGS_PER_PATCH + HORSES_PER_PATCH:
		_pending_animals.append({"site_id": s.id, "site": s, "points": points, "k": k})


func _spawn_one_queued() -> void:
	var job: Dictionary = _pending_animals.pop_front()
	var site_id := int(job["site_id"])
	if not _patches.has(site_id):
		return
	var s := job["site"] as PlaceCatalog.Site
	var points := job["points"] as PackedVector2Array
	var k := int(job["k"])
	var a := _build_animal(s, points, k)
	_patches[site_id].animals.append(a)


func _build_animal(s: PlaceCatalog.Site, points: PackedVector2Array, k: int) -> Animal:
	var horse := k >= DOGS_PER_PATCH
	var start := points[PlaceCatalog.pick(s.id, 2000 + k, points.size())]
	var a := Animal.new()
	a.horse = horse
	a.walk = SandWalk.Wanderer.make(start, s.id * 31 + k * 7 + 1, 0.8 if horse else 1.0, 1.1 if horse else 2.8, 0.0 if horse else 0.3)
	var path := model_path(horse)
	var id := HORSE_ID if horse else DOG_ID
	a.real = path == AnimalModels.path(id)
	var model := _scenes[path].instantiate() as Node3D
	if a.real:
		AnimalModels.limit(model, id)
	model.name = "Horse" if horse else "Dog"
	# The models face glTF +Z; the game's heading 0 faces -Z.
	model.rotation.y = PI
	var body := Node3D.new()
	body.add_child(model)
	a.node = body
	add_child(body)
	a.player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if a.player != null:
		for clip in a.player.get_animation_list():
			a.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	a.clip_speed = HORSE_WALK_CLIP if horse else DOG_WALK_CLIP
	if horse and pool != null and not walkers.is_empty():
		var who := walkers[PlaceCatalog.pick(s.id, 2100 + k, walkers.size())]
		a.handler = pool.make_view(who)
		if a.handler != null:
			add_child(a.handler)
	stats["horses" if horse else "dogs"] = int(stats["horses" if horse else "dogs"]) + 1
	return a


func _add_patch(s: PlaceCatalog.Site, points: PackedVector2Array) -> void:
	var patch := Patch.new()
	patch.site_id = s.id
	patch.points = points
	_patches[s.id] = patch
	if points.size() < 6:
		return
	for k in DOGS_PER_PATCH + HORSES_PER_PATCH:
		patch.animals.append(_build_animal(s, points, k))


func _ground(p: Vector2) -> float:
	if world == null or world.drawn_ground == null:
		return 0.0
	return world.drawn_ground.height_at(p, 0.0)


## The clip and its speed_scale for an animal going at `speed` m/s: [StringName, float]. The real
## dog trots above DOG_TROT_FROM and its clips cover the manifest's speeds; `covers` is the stand-in's.
static func gait(player: AnimationPlayer, real: bool, horse: bool, speed: float, covers: float) -> Array:
	var moving := speed > 0.05
	var clip := &"walk" if moving else &"idle"
	if horse and moving and speed < 0.95 and player.has_animation(&"walk_slow"):
		clip = &"walk_slow"
	if real and not horse and moving:
		if speed > DOG_TROT_FROM and player.has_animation(&"trot"):
			clip = &"trot"
		covers = AnimalModels.clip_speed(DOG_ID, String(clip), covers)
	return [clip, clampf(speed / covers, 0.4, 3.0) if moving else 1.0]


func _step(a: Animal, patch: Patch, dt: float, here: Vector2) -> void:
	a.walk.step(dt, patch.points, here, KEEP)
	a.node.global_position = WorldOrigin.to_scene(a.walk.at, _ground(a.walk.at))
	a.node.rotation.y = a.walk.yaw
	if a.player != null:
		var g := gait(a.player, a.real, a.horse, a.walk.speed, a.clip_speed)
		var clip: StringName = g[0]
		if a.player.current_animation != clip:
			a.player.play(clip, 0.25)
		a.player.speed_scale = g[1]
	if a.handler != null:
		# The handler walks at the horse's left shoulder, holding the rope.
		var side := Vector2(-cos(a.walk.yaw), sin(a.walk.yaw))
		var fwd := Vector2(-sin(a.walk.yaw), -cos(a.walk.yaw))
		var p := a.walk.at + side * 0.9 + fwd * 0.6
		a.handler.global_transform = Transform3D(Basis(Vector3.UP, a.walk.yaw), WorldOrigin.to_scene(p, _ground(p)))
		a.handler.play(&"walk" if a.walk.speed > 0.05 else &"idle", a.walk.speed)
		var d := a.handler.global_position.distance_to(focus.global_position)
		a.handler.advance(dt, d, true)
