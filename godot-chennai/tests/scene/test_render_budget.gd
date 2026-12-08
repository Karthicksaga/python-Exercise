extends TestCase
## The render budget per quality level (G-1263): what the 3D scene asks the GPU to draw at the start
## of play, counted from the scene (`RenderBudget`, headless has no renderer to ask), may not creep
## back above what the owner's Adreno 613 was measured to hold. Caps are the counts measured when
## the budget was set (7 Dec 2026, docs/performance.md "Phone frame rate") plus a margin; raise one
## only with a phone measurement that shows the frame still holds.

const MAIN := preload("res://src/app/main.tscn")
const PATH := "user://test-render-budget.json"
const LOAD_FRAMES := 60 * 120

## Level → [draws, triangles, shadow draws, shadow triangles, skinned figures in view].
const CAPS: Dictionary[int, Array] = {
	QualitySettings.LOW: [260, 260_000, 40, 60_000, 16],
	QualitySettings.HIGH: [420, 700_000, 160, 400_000, 46],
}


func _clean() -> void:
	for p: String in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func test_the_start_of_play_stays_inside_each_levels_budget() -> bool:
	_clean()
	var s := QualitySettings.new()
	s.path = PATH
	s.load_saved()
	QualitySettings.use_shared(s)
	var main: Main = MAIN.instantiate()
	root.add_child(main)
	await wait_until(func() -> bool: return main.state != &"loading", LOAD_FRAMES)
	main.play()
	for level: int in [QualitySettings.HIGH, QualitySettings.LOW]:
		s.set_preset(level)
		# Streets, parked vehicles and the street life settle at this level's distances and caps.
		await wait_physics_frames(60)
		await wait_until(func() -> bool: return main.world.streamer.queue_counts() == Vector3i.ZERO, 60 * 60)
		await wait_physics_frames(120)
		var env := main.play_wiring.environment.environment
		var reach := env.sun.directional_shadow_max_distance if env.sun.shadow_enabled else 0.0
		var c := RenderBudget.count(main, main.rig.camera.camera, reach)
		print("[budget] %s: %s" % [QualitySettings.NAMES[level], RenderBudget.line(c)])
		var cap: Array = CAPS[level]
		var name := QualitySettings.NAMES[level]
		assert_true(int(c["draws"]) <= int(cap[0]), "%s: %d draw calls in view (cap %d)" % [name, int(c["draws"]), int(cap[0])])
		assert_true(int(c["triangles"]) <= int(cap[1]), "%s: %d triangles in view (cap %d)" % [name, int(c["triangles"]), int(cap[1])])
		assert_true(int(c["shadow_draws"]) <= int(cap[2]), "%s: %d draws into the sun's shadow map (cap %d)" % [name, int(c["shadow_draws"]), int(cap[2])])
		assert_true(int(c["shadow_triangles"]) <= int(cap[3]), "%s: %d triangles into the shadow map (cap %d)" % [name, int(c["shadow_triangles"]), int(cap[3])])
		assert_true(int(c["skinned"]) <= int(cap[4]), "%s: %d skinned figures in view (cap %d)" % [name, int(c["skinned"]), int(cap[4])])
	QualitySettings.reset_shared()
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 5
	_clean()
	return true
