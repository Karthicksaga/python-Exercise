extends TestCase
## G-1153: threaded loads go through `ThreadedLoads`, a few at a time. Many at once deadlocked the
## Vulkan start on the POCO M6 Pro (every pool thread waiting on a shader version the main thread was
## compiling); the beach and the places now ask for their animals when they come near, not at the start.

const SMALL: PackedStringArray = ["crow", "myna", "crab", "hen", "cat_black", "goat_white"]


func _paths() -> PackedStringArray:
	var out := PackedStringArray()
	for id in SMALL:
		if AnimalModels.available(id):
			out.append(AnimalModels.path(id))
	return out


func test_no_more_than_the_limit_load_at_once_and_all_arrive() -> bool:
	var paths := _paths()
	assert_true(paths.size() >= 4, "enough small models to queue (%d)" % paths.size())
	for p in paths:
		assert_eq(ThreadedLoads.request(p), OK, "%s is queued" % p)
	var most: Array[int] = [0]
	var ok := await wait_until(func() -> bool:
		for p in paths:
			ThreadedLoads.status(p)
		most[0] = maxi(most[0], ThreadedLoads._running())
		for p in paths:
			if not ThreadedLoads.is_done(p):
				return false
		return true, 60 * 60)
	assert_true(ok, "every load finishes")
	assert_true(most[0] <= ThreadedLoads.in_flight_limit(), "at most %d in the loader at once (saw %d)" % [ThreadedLoads.in_flight_limit(), most[0]])
	for p in paths:
		assert_true(ThreadedLoads.take(p) is PackedScene, "%s arrives as a scene" % p)
		assert_eq(ThreadedLoads.status(p), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "%s is forgotten once taken" % p)
	return true


func test_two_askers_share_one_load_and_each_gets_it() -> bool:
	var p := _paths()[0]
	ThreadedLoads.request(p)
	ThreadedLoads.request(p)
	await wait_until(func() -> bool: return ThreadedLoads.is_done(p), 60 * 30)
	var a := ThreadedLoads.take(p)
	assert_true(a != null, "the first asker gets it")
	assert_true(ThreadedLoads.is_done(p), "still there for the second")
	var b := ThreadedLoads.take(p)
	assert_true(b == a, "the second gets the same resource")
	assert_eq(ThreadedLoads.status(p), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "then it is forgotten")
	return true


func test_a_missing_file_is_refused_and_an_unknown_path_is_invalid() -> bool:
	assert_eq(ThreadedLoads.request("res://assets/no_such_model.glb"), ERR_FILE_NOT_FOUND, "a missing file is refused")
	assert_eq(ThreadedLoads.status("res://assets/never_asked.glb"), ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "a path never asked for is invalid")
	assert_true(ThreadedLoads.take("res://assets/never_asked.glb") == null, "and gives nothing")
	return true


func test_an_animal_loads_on_demand_without_blocking() -> bool:
	var id := "goat_brown"
	if not AnimalModels.available(id):
		return true
	AnimalModels._scenes.erase(id)
	assert_false(AnimalModels.ready(id), "not ready on the first ask: it is loading in the background")
	assert_true(AnimalModels.scene(id) == null, "no blocking load while the threaded one runs")
	var ok := await wait_until(func() -> bool: return AnimalModels.ready(id), 60 * 30)
	assert_true(ok, "ready after some frames")
	assert_true(AnimalModels.scene(id) != null, "then the scene is there")
	return true


func test_the_beach_on_a_phone_loads_nothing_at_the_start() -> bool:
	var before := ThreadedLoads.started
	var beach := BeachAnimals.make(null, null, null, PackedStringArray(), null)
	# The phone's way (G-1153); desktops load every animal behind the loading screen as before.
	beach.on_demand = true
	root.add_child(beach)
	assert_eq(await beach.prepare(), "", "prepare succeeds")
	assert_eq(ThreadedLoads.started, before, "no model load started by the beach before a beach is near")
	beach.queue_free()
	return true
