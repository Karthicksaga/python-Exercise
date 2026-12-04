extends TestCase
## Everyone drawn on the street stands on the ground as it is drawn (G-530): walkers, crowd people,
## the realistic NPCs and the player's figure, measured against the chunk meshes' own triangles
## (`MeshProbe`), in the regional city round the start with its life running. The owner's 27 Nov
## screenshots showed people floating beside a footpath slab and sinking into carriageways; the
## placement before this decision was off by 4 to 12 cm for most of them (`tests/tools/ground_audit.gd`).

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240
## A foot this far off the surface reads as floating or sinking.
const TOL := 0.04

var world: CityWorld
var body: PlayerController
var life: CityLife
var _tris: Dictionary[int, PackedVector3Array] = {}


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	world = (load(CITY) as PackedScene).instantiate() as CityWorld
	root.add_child(world)


func test_people_stand_on_the_drawn_ground() -> bool:
	if not check(await world.setup(CityTestKit.regional()) == "", "the city sets up"):
		return false
	var spawn: Vector2 = world.spawn["point"]
	body = PlayerController.new()
	body.input = PlayerInput.new()
	world.add_child(body)
	body.global_position = WorldOrigin.to_scene(spawn, 0.1)
	body.ground_lift = world.drawn_ground_y
	world.focus_node = body
	if not check(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "the start's streets load"):
		return false
	if not check(await body.load_figure() == "", "the player's figure loads"):
		return false
	life = CityLife.make(world, body)
	life.hour_override = 18.0
	world.add_child(life)
	if not check(await life.prepare(spawn) == "", "the streets' life is made"):
		return false
	assert_true(world.drawn_ground.patch_count > 50, "the shown chunks handed over their raised faces (%d)" % world.drawn_ground.patch_count)
	await wait_physics_frames(60 * 12)
	var measured := 0
	var off := 0
	var worst := 0.0
	var worst_what := ""
	var sum := 0.0
	for sample in 3:
		var by_key: Dictionary = life.pool.get("_by_key")
		for key: int in by_key:
			var fig: Node3D = by_key[key]
			if not fig.visible or (key < 0 and key > -100000) or key < -200000:
				continue
			var e := _error(fig.global_position)
			if e == INF:
				continue
			measured += 1
			sum += absf(e)
			if absf(e) > TOL:
				off += 1
			if absf(e) > absf(worst):
				worst = e
				worst_what = "%s %d at %s" % ["walker" if key < 0 else "crowd", key, WorldOrigin.to_world(fig.global_position)]
		for npc in life.npcs:
			if npc.model_root == null:
				continue
			var e := _error(npc.model_root.global_position)
			if e != INF:
				measured += 1
				sum += absf(e)
				if absf(e) > TOL:
					off += 1
				if absf(e) > absf(worst):
					worst = e
					worst_what = "npc at %s" % WorldOrigin.to_world(npc.global_position)
		var pe := _error(body.figure.global_position)
		if pe != INF:
			measured += 1
			sum += absf(pe)
			if absf(pe) > TOL:
				off += 1
		await wait_physics_frames(60 * 3)
	# Traffic: the road point under each vehicle (its origin less its ride height) on the drawn
	# carriageway (G-913; it sat on the physics plane, 6 to 8 cm under it). Paint lies 1.6 to 3.8 cm
	# over the tarmac, so a vehicle over a lane line reads up to that much "sunk".
	var cars := 0
	var sunk := 0
	var car_sum := 0.0
	var car_worst := 0.0
	for v in life.views:
		if not v.visible or not v.is_inside_tree():
			continue
		var e := _error(v.global_position - Vector3(0.0, v.ride_height(), 0.0))
		if e == INF:
			continue
		cars += 1
		car_sum += absf(e)
		if e < -TOL:
			sunk += 1
		if absf(e) > absf(car_worst):
			car_worst = e
	assert_true(cars >= 3, "traffic was measured (%d vehicles)" % cars)
	assert_true(sunk == 0, "no vehicle sinks into the road by more than %.0f cm (%d of %d; worst %+.1f cm)" % [TOL * 100.0, sunk, cars, car_worst * 100.0])
	assert_true(car_sum / maxi(1, cars) < 0.02, "tyres are on the road on average (%.1f cm)" % (car_sum / maxi(1, cars) * 100.0))
	assert_true(measured >= 20, "people were measured (%d)" % measured)
	assert_true(off == 0, "nobody floats or sinks by more than %.0f cm (%d of %d; worst %+.1f cm: %s)" % [TOL * 100.0, off, measured, worst * 100.0, worst_what])
	assert_true(sum / maxi(1, measured) < 0.01, "feet are on the surface on average (%.1f cm)" % (sum / maxi(1, measured) * 100.0))
	return true


## Figure origin height minus the drawn ground's top under it, or INF when nothing is drawn there.
func _error(p: Vector3) -> float:
	var cell := world.source.cell_at(WorldOrigin.to_world(p))
	var best := -INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var b := world.streamer.build_of(cell + Vector2i(dx, dz))
			if b == null or b.view == null or not b.view.is_inside_tree():
				continue
			var id := b.view.get_instance_id()
			if not _tris.has(id):
				_tris[id] = MeshProbe.flat_triangles_under(b.view)
			best = maxf(best, MeshProbe.top_of_flat(_tris[id], Vector2(p.x, p.z), p.y - 1.5, p.y + 0.6))
	return p.y - best if best > -INF else INF
