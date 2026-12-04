class_name HillAnimals
extends Node3D
## The city's animals on Kurinji Hill (G-895): composition glue over the hill's herd zones
## (`HillData.zones`, written by `tools/hill/build_hill.py`) and the realistic models of
## `assets/animals/real` (`AnimalModels`). Owner (4 Dec 2026): "all the animals whatever we have in the
## project, just wire into the hill station".
## - Herds wander their zones (`SandWalk.Wanderer`) with their feet on the slope (the zone's height
##   grid): cattle, goats, hens and a dog in the meadow by the foot road, cattle and a goat in a glade
##   higher up, goats on the steep upper slopes, street dogs about the falls bay, a pony for rides,
##   a pet dog and cats on the view point's pad. Animals without a walk clip stand (or graze, groom).
## - Crows and mynas perch on the view point's railing and shelter roof, and by the pool.
## - Crows wheel over the valley below the view point and over the falls.
## - Now and then a fish leaps in the falls pool (the city's water is drawn opaque, so a fish under
##   it would not be seen).
## The sea's catch (fish on their side, prawns, crabs) stays on the Marina. Scenery only: nothing
## here can be hit; it lives under the hill's view (local metres) and goes with it.

## Clips play and herds move within this of the camera, metres.
const ANIMATE := 90.0
## Flying crows are drawn to this distance (the model's own range is for a crow on the ground).
const FLY_SEEN := 160.0
## The herds keep this far from the visitor when choosing where to go, metres.
const KEEP := 3.5
## Walkers: [walk m/s, trot m/s, share of trots, the walk clip's own speed (m/s at speed_scale 1)].
const WALKERS: Dictionary[String, Array] = {
	"street_dog": [1.0, 2.4, 0.25, 1.0],
	"zebu_bull": [0.55, 0.55, 0.0, 0.9],
	"cow_white": [0.5, 0.5, 0.0, 0.85],
	"beach_pony": [0.8, 0.8, 0.0, 1.2],
	"hen": [0.45, 1.2, 0.15, 0.5],
}
## The clip an animal that does not walk plays (none: it stands as modelled).
const STANDING: Dictionary[String, StringName] = {
	"buffalo": &"graze", "cat_black": &"groom", "pet_dog": &"idle",
}

var data: HillData
var focus: Node3D
var beasts: Array[Beast] = []
var birds: Array[Bird] = []
var fish: Array[Fish] = []
var stats: Dictionary = {"herds": 0, "perched": 0, "flying": 0, "fish": 0}
var ready_now: bool = false
var _time: float = 0.0


class Beast:
	extends RefCounted
	var id: String = ""
	var node: Node3D
	var player: AnimationPlayer = null
	var walk: SandWalk.Wanderer = null
	var zone: HillData.Zone
	var cover: float = 1.0


class Bird:
	extends RefCounted
	var node: Node3D
	var centre: Vector3 = Vector3.ZERO
	var radius: float = 20.0
	## Radians a second round the circle (the sign is the way round).
	var turn: float = 0.4
	var phase: float = 0.0


class Fish:
	extends RefCounted
	var node: Node3D
	var wait: float = 4.0
	var leap: float = -1.0
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	var _seed: int = 1

	func rand() -> float:
		_seed = (_seed * 1103515245 + 12345) & 0x7fffffff
		return float(_seed % 10000) / 10000.0


static func make(hill: HillData, player_body: Node3D) -> HillAnimals:
	var a := HillAnimals.new()
	a.name = "HillAnimals"
	a.data = hill
	a.focus = player_body
	return a


func _ready() -> void:
	_build.call_deferred()


func _build() -> void:
	# Loaded on worker threads first, so the hill does not stop the game to load a model.
	await AnimalModels.preload_all(get_tree())
	if not is_inside_tree():
		return
	for z in data.zones:
		_add_herd(z)
	_add_perched()
	_add_flying()
	if data.has_falls:
		_add_fish()
	ready_now = true


func _add_herd(z: HillData.Zone) -> void:
	if z.walk.is_empty():
		return
	var k := 0
	for row in z.herd:
		var id: String = row[0]
		for i in int(row[1]):
			k += 1
			var model := AnimalModels.instance(id)
			if model == null:
				continue
			var b := Beast.new()
			b.id = id
			b.zone = z
			var seed_value := absi(hash(z.name)) % 100000 + k * 37
			var start := z.walk[seed_value % z.walk.size()]
			# The models face glTF +Z; the game's heading 0 faces -Z.
			model.rotation.y = PI
			var body := Node3D.new()
			body.name = "%s_%s_%d" % [z.name, id, i]
			body.set_meta(&"animal", id)
			body.add_child(model)
			add_child(body)
			b.node = body
			b.player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if b.player != null:
				for clip in b.player.get_animation_list():
					b.player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			if WALKERS.has(id) and b.player != null and b.player.has_animation(&"walk"):
				var w: Array = WALKERS[id]
				b.walk = SandWalk.Wanderer.make(start, seed_value, w[0], w[1], w[2])
				b.cover = w[3]
			else:
				model.position.y = AnimalModels.feet_offset(id)
				var clip: StringName = STANDING.get(id, &"")
				if b.player != null and clip != &"" and b.player.has_animation(clip):
					b.player.play(clip)
					b.player.seek(fposmod(float(seed_value) * 0.37, 3.0), true)
				elif b.player != null:
					b.player.stop()
			body.position = Vector3(start.x, z.height_at(start), start.y)
			body.rotation.y = fposmod(float(seed_value) * 1.618, TAU)
			beasts.append(b)
	stats["herds"] = int(stats["herds"]) + 1


func _bird(id: String, at: Vector3, yaw: float) -> Node3D:
	var model := AnimalModels.instance(id)
	if model == null:
		return null
	model.rotation.y = PI
	model.position.y = AnimalModels.feet_offset(id)
	var body := Node3D.new()
	body.name = "%s_%d" % [id, get_child_count()]
	body.set_meta(&"animal", id)
	body.add_child(model)
	add_child(body)
	body.position = at
	body.rotation.y = yaw
	stats["perched"] = int(stats["perched"]) + 1
	return body


## On the view point's railing (round the far side from the road) and shelter roof, and by the pool.
func _add_perched() -> void:
	var s := data.summit
	var away := atan2(data.shelter.z - s.z, data.shelter.x - s.x)
	var rail := data.summit_radius - 0.3
	var spots: Array[Array] = [
		["crow_perched", away - 0.55], ["myna", away - 0.3], ["crow_perched", away + 0.45], ["myna", away + 0.85],
	]
	for row in spots:
		var a: float = row[1]
		_bird(row[0], s + Vector3(cos(a) * rail, 1.05, sin(a) * rail), a + PI * 0.5)
	_bird("crow_perched", data.shelter + Vector3(-1.4, 3.3, 0.3), 0.6)
	_bird("myna", data.shelter + Vector3(1.1, 3.3, -0.4), 2.4)
	if data.has_falls:
		var r := data.falls_relax
		_bird("myna", r + Vector3(1.2, 0.0, -1.0), 1.1)
		_bird("crow_perched", r + Vector3(-0.6, 0.0, 1.6), 3.9)


## Crows wheeling over the valley below the view point and over the falls.
func _add_flying() -> void:
	var s := data.summit
	# Out over the bends, where the view point looks.
	var out := data.view_dir()
	var rings: Array[Array] = [
		[s + out * 60.0 + Vector3(0, -8, 0), 34.0, 0.32],
		[s + out * 85.0 + Vector3(0, -18, 0), 46.0, -0.26],
		[s + out * 40.0 + Vector3(0, 6, 0), 22.0, 0.45],
	]
	if data.has_falls:
		rings.append([data.falls_lip + Vector3(0, 9, 12), 18.0, -0.5])
		rings.append([data.falls_lip + Vector3(-6, 15, 18), 26.0, 0.36])
	for i in rings.size():
		var model := AnimalModels.instance("crow")
		if model == null:
			return
		for n in model.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).visibility_range_end = FLY_SEEN
		model.rotation.y = PI
		var body := Node3D.new()
		body.name = "crow_flying_%d" % i
		body.set_meta(&"animal", "crow")
		body.add_child(model)
		add_child(body)
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player != null and player.has_animation(&"takeoff"):
			player.get_animation(&"takeoff").loop_mode = Animation.LOOP_LINEAR
			player.play(&"takeoff")
			player.seek(float(i) * 1.7, true)
		var b := Bird.new()
		b.node = body
		b.centre = rings[i][0]
		b.radius = rings[i][1]
		b.turn = rings[i][2]
		b.phase = float(i) * 2.1
		birds.append(b)
		_fly(b)
	stats["flying"] = birds.size()


func _add_fish() -> void:
	for i in 3:
		var model := AnimalModels.instance("fish_swim")
		if model == null:
			return
		AnimalModels.hold(model, &"swim")
		var body := Node3D.new()
		body.name = "fish_%d" % i
		body.set_meta(&"animal", "fish_swim")
		body.add_child(model)
		body.scale = Vector3.ONE * 0.6
		body.visible = false
		add_child(body)
		var f := Fish.new()
		f.node = body
		f._seed = 17 + i * 101
		f.wait = 2.0 + f.rand() * 6.0
		fish.append(f)
	stats["fish"] = fish.size()


func _physics_process(dt: float) -> void:
	if not ready_now:
		return
	_time += dt
	var cam := get_viewport().get_camera_3d()
	var eye := to_local(cam.global_position) if cam != null else Vector3.ZERO
	var here := Vector2(eye.x, eye.z)
	if focus != null and is_instance_valid(focus):
		var f := to_local(focus.global_position)
		here = Vector2(f.x, f.z)
	for b in beasts:
		var near := b.node.position.distance_to(eye) < ANIMATE
		if b.player != null:
			b.player.active = near
		if b.walk == null or not near:
			continue
		b.walk.step(dt, b.zone.walk, here, KEEP)
		b.node.position = Vector3(b.walk.at.x, b.zone.height_at(b.walk.at), b.walk.at.y)
		b.node.rotation.y = b.walk.yaw
		if b.player != null:
			var moving := b.walk.speed > 0.05
			var clip := &"walk"
			if moving and b.walk.speed > 1.4 and b.player.has_animation(&"trot"):
				clip = &"trot"
			elif moving and b.walk.speed > 1.0 and b.player.has_animation(&"run"):
				clip = &"run"
			elif not moving and b.player.has_animation(&"idle"):
				clip = &"idle"
			var covers := AnimalModels.clip_speed(b.id, String(clip), b.cover)
			if b.player.current_animation != clip:
				b.player.play(clip, 0.25)
			# A walker with no standing clip holds its walk still.
			b.player.speed_scale = clampf(b.walk.speed / covers, 0.4, 3.0) if moving else (1.0 if clip != &"walk" else 0.0)
	for bird in birds:
		bird.phase += bird.turn * dt
		_fly(bird)
	for f in fish:
		_swim(f, dt)


func _fly(b: Bird) -> void:
	var a := b.phase
	var bob := sin(a * 2.3) * 1.5
	b.node.position = b.centre + Vector3(cos(a) * b.radius, bob, sin(a) * b.radius)
	# Along the circle, banked into the turn.
	var along := Vector3(-sin(a), 0.0, cos(a)) * signf(b.turn)
	b.node.rotation.y = atan2(-along.x, -along.z)
	b.node.rotation.z = -0.35 * signf(b.turn)


func _swim(f: Fish, dt: float) -> void:
	var pool := data.falls_pool
	if f.leap < 0.0:
		f.wait -= dt
		if f.wait > 0.0:
			return
		var a := f.rand() * TAU
		var r := 0.25 + f.rand() * 0.45
		var c := Vector3(pool.x + cos(a) * pool.z * r, data.falls_water_y, pool.y + sin(a) * pool.w * r)
		var d := Vector3(cos(a + 1.7), 0.0, sin(a + 1.7)) * 0.8
		f.from = c - d
		f.to = c + d
		f.leap = 0.0
		f.node.visible = true
	f.leap += dt / 0.7
	if f.leap >= 1.0:
		f.leap = -1.0
		f.wait = 3.0 + f.rand() * 8.0
		f.node.visible = false
		return
	var t := f.leap
	var p := f.from.lerp(f.to, t) + Vector3.UP * (4.0 * t * (1.0 - t) * 0.55 - 0.2)
	var dir := f.to - f.from
	f.node.position = p
	f.node.rotation = Vector3(lerpf(-0.7, 0.7, t), atan2(dir.x, dir.z), 0.0)
