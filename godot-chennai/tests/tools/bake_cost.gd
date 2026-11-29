extends SceneTree
## What the baked lamp light (G-760) costs a chunk build, on one thread: the same cells built with
## `Kit.lamp_bake` off and on, alternating, three rounds; prints build ms, ground and wall triangles
## and vertices, lamps, fill lamps and baked vertices. Not a test (numbers depend on the PC).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/bake_cost.gd

const POINTS: Array[Vector2] = [Vector2(2212.0, 5357.0), Vector2(1993.6, 5378.0), Vector2(1913.3, 5488.8), Vector2(6596.8, 455.5), Vector2(5100.0, 3080.0), Vector2(7750.0, 3290.0)]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kit := CityTestKit.regional_kit()
	var totals := {false: 0, true: 0}
	for p in POINTS:
		var cell := kit.source.cell_at(p)
		var row := {}
		for round_i in 3:
			for bake: bool in [false, true]:
				kit.lamp_bake = bake
				var t := Time.get_ticks_usec()
				var b := ChunkBuilder.build(kit, cell)
				var us := Time.get_ticks_usec() - t
				var ground := b.view.get_node_or_null("Ground") as MeshInstance3D
				var walls := b.view.get_node_or_null("Near/Walls") as MeshInstance3D
				var gv := (ground.mesh as ArrayMesh).surface_get_array_len(0) if ground != null else 0
				var wv := (walls.mesh as ArrayMesh).surface_get_array_len(0) if walls != null else 0
				if round_i > 0:
					totals[bake] = int(totals[bake]) + us
				row[bake] = "%.1f ms, ground %d tris / %d verts, walls %d verts, lamps %d (fill %s), baked %s+%s" % [us / 1000.0, int(b.triangles.get("ground", 0)), gv, wv, b.lamp_points.size(), str(b.detail.get("lamp_fill", "-")), str(b.detail.get("lamp_baked_ground", "-")), str(b.detail.get("lamp_baked_walls", "-"))]
				CityTestKit.free_build(b)
		print("BAKE_COST %s off: %s" % [cell, row[false]])
		print("BAKE_COST %s on:  %s" % [cell, row[true]])
	print("BAKE_COST total (rounds 2-3) off %.1f ms, on %.1f ms" % [int(totals[false]) / 1000.0, int(totals[true]) / 1000.0])
	quit(0)
