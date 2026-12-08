extends TestCase
## A traffic vehicle on fire in the streamed city (G-1380; found 7 Dec 2026: the drivers did not
## get out, and a burned-out wreck kept its lane about 55 s): the driver, an adult, is seen in the
## seat, gets out and runs; the vehicle is held while it burns, and once burned out it is an
## obstacle the traffic passes, not traffic it queues behind. Waits in game time.

const CITY := "res://src/game_world/city/city_world.tscn"
const MAX_FRAMES := 60 * 240

var world: CityWorld
var body: PlayerController
var life: CityLife
var fire: TrafficDamage


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	world = (load(CITY) as PackedScene).instantiate() as CityWorld
	root.add_child(world)


func _start() -> bool:
	if not check(await world.setup(CityTestKit.v1()) == "", "the city sets up"):
		return false
	var spawn: Vector2 = world.spawn["point"]
	body = PlayerController.new()
	body.input = PlayerInput.new()
	world.add_child(body)
	body.global_position = WorldOrigin.to_scene(spawn, 0.1)
	world.focus_node = body
	if not check(await world.wait_ready_around(spawn, -1.0, MAX_FRAMES), "the start's streets load"):
		return false
	life = CityLife.make(world, body)
	life.hour_override = 18.0
	world.add_child(life)
	if not check(await life.prepare(spawn) == "", "traffic and people are made"):
		return false
	fire = TrafficDamage.make(life)
	world.add_child(fire)
	return true


func test_the_driver_gets_out_and_runs_and_the_wreck_stops_holding_the_lane() -> bool:
	if not await _start():
		return false
	# A motorbike burns out (a car explodes and is gone at once, G-1322). Set alight between the
	# AI's steps, as every change to the agents is.
	var state := {"id": -1}
	var light := func(_dt: float) -> void:
		if int(state["id"]) >= 0:
			return
		var t := life.population.traffic
		for a in t.agents:
			if a.active and t.kinds[a.kind].group == &"bike" and not life.taken.has(a.id) and life.views[a.id].visible and a.pos.distance_to(life.focus_world()) < 70.0:
				var view := life.views[a.id]
				while view.body == null or view.body.stage() < VehicleHealth.Stage.BURNING:
					view.take_hit(VehicleHealth.REFERENCE_KMH, a.generation)
				state["id"] = a.id
				return
	life.between_steps.connect(light)
	if not assert_true(await wait_until(func() -> bool: return int(state["id"]) >= 0, 60 * 60), "a traffic bike comes near"):
		return true
	var id: int = state["id"]
	var traffic := life.population.traffic
	var a := traffic.agents[id]
	var view := life.views[id]
	assert_false(view.body.exploded, "it will burn out, not blow up")
	assert_true(await wait_until(func() -> bool: return fire.bails.size() == 1, 60 * 2), "its driver is drawn")
	if fire.bails.is_empty():
		return true
	var bail := fire.bails[0]
	var figure := bail.figure
	assert_false(bail.out, "in the seat as the flames start")
	assert_true(traffic.is_held(a), "the vehicle stops")
	for entry in life.cast.entries:
		if str(entry["id"]) == figure.person_id:
			assert_false(CastPicker.is_minor(entry), "an adult drives (%s)" % figure.person_id)
	assert_true(await wait_until(func() -> bool: return bail.out, 60 * 4), "and gets out")
	var out_at := figure.global_position
	await wait_game_seconds(2.0)
	if is_instance_valid(figure):
		var run := Vector2(figure.global_position.x - out_at.x, figure.global_position.z - out_at.z).length()
		assert_true(run > 2.0, "running from it (%.1f m in 2 s)" % run)
	assert_true(await wait_until(func() -> bool: return fire.bails.is_empty(), 60 * 12), "and is gone")
	assert_false(a.wreck, "still burning: the traffic waits behind it")
	# The AI stops drawing it, so the wiring that steps the fire is not here: burn it down.
	var left := view.body.burn_left()
	if left < INF:
		view.step_body(left + 0.1)
	assert_eq(view.body.stage(), VehicleHealth.Stage.WRECK, "burned out")
	assert_true(await wait_until(func() -> bool: return a.wreck, 60 * 2), "marked a wreck for the traffic to pass")
	assert_false(fire._wreck_circles().is_empty(), "and fed to the AI as an obstacle")
	assert_eq(int(life.stats.get("off_step_changes", 0)), 0, "no agent changed while the AI step may run (G-364)")
	view.step_body(VehicleHealth.WRECK_STAY + VehicleHealth.FADE_TIME)
	assert_true(await wait_until(func() -> bool: return not fire.burning.has(id), 60 * 2), "faded: handed back")
	assert_false(a.wreck, "a new vehicle")
	return true
