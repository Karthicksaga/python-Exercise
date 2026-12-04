extends SceneTree
## What the street furniture that gives way (G-991) costs: the same cells built with
## `Kit.knockables` off (every pole and prop in the merged trimesh, as before) and on (one
## `BreakableBody` of boxes per chunk), alternating, three rounds. Prints the build ms on one
## thread, the main-thread ms to add the chunk's collider bodies to the scene (the streamer adds one
## body per step), the bodies and the knockable items, and the physics step ms with a car driving
## through the chunk. Not a test (numbers depend on the PC).
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://tests/tools/knock_cost.gd
##
## `--fixed-fps` lets the physics frames run as fast as they can, so their wall time is their work.

const POINTS: Array[Vector2] = [Vector2(2212.0, 5357.0), Vector2(1993.6, 5378.0), Vector2(1913.3, 5488.8), Vector2(6596.8, 455.5), Vector2(5100.0, 3080.0), Vector2(7750.0, 3290.0)]
const STEPS := 120


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var kit := CityTestKit.regional_kit()
	var build_us := {false: 0, true: 0}
	var add_us := {false: 0, true: 0}
	var add_max := {false: 0, true: 0}
	var step_us := {false: 0, true: 0}
	for p in POINTS:
		var cell := kit.source.cell_at(p)
		var row := {}
		for round_i in 3:
			for on: bool in [false, true]:
				kit.knockables = on
				var t := Time.get_ticks_usec()
				var b := ChunkBuilder.build(kit, cell)
				var us := Time.get_ticks_usec() - t
				var holder := Node3D.new()
				root.add_child(holder)
				var add_total := 0
				var add_worst := 0
				for body in b.bodies:
					var ta := Time.get_ticks_usec()
					holder.add_child(body)
					var one := Time.get_ticks_usec() - ta
					add_total += one
					add_worst = maxi(add_worst, one)
				# A box swept through the chunk's middle each physics step: the broad and narrow
				# phase against the chunk's colliders.
				var probe := RigidBody3D.new()
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(1.8, 1.4, 4.0)
				shape.shape = box
				probe.add_child(shape)
				probe.gravity_scale = 0.0
				probe.collision_mask = PhysicsLayers.WORLD
				holder.add_child(probe)
				probe.global_position = Vector3(-60, 0.8, 0)
				probe.linear_velocity = Vector3(12, 0, 0)
				await physics_frame
				var ts := Time.get_ticks_usec()
				for i in STEPS:
					await physics_frame
				var steps_us := Time.get_ticks_usec() - ts
				var items := b.street.count() if b.street != null else 0
				if round_i > 0:
					build_us[on] = int(build_us[on]) + us
					add_us[on] = int(add_us[on]) + add_total
					add_max[on] = maxi(int(add_max[on]), add_worst)
					step_us[on] = int(step_us[on]) + steps_us
				row[on] = "build %.1f ms, add %.2f ms (worst body %.2f), %d steps %.1f ms, bodies %d, items %d" % [us / 1000.0, add_total / 1000.0, add_worst / 1000.0, STEPS, steps_us / 1000.0, b.bodies.size(), items]
				holder.queue_free()
				b.bodies = []
				CityTestKit.free_build(b)
				await process_frame
		print("KNOCK_COST %s off: %s" % [cell, row[false]])
		print("KNOCK_COST %s on:  %s" % [cell, row[true]])
	for on: bool in [false, true]:
		print("KNOCK_COST total (rounds 2-3) %s: build %.1f ms, add %.2f ms (worst body %.2f ms), physics %.1f ms" % ["on " if on else "off", int(build_us[on]) / 1000.0, int(add_us[on]) / 1000.0, int(add_max[on]) / 1000.0, int(step_us[on]) / 1000.0])
	quit(0)
