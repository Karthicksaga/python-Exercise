extends SceneTree
## What the road rules of G-1901…G-1906 cost (decision G-1901): a tile's layout built with the zebra
## spot filter off and on, then the same chunks built on one thread with every road rule off and on,
## alternating, three rounds (the first is warm-up); prints build ms, the surfaces (draw calls of the
## chunk's near view), triangles by layer and the joint counters. Not a test (numbers depend on the PC).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/road_rules_cost.gd \
##       -- [--preset=low|medium|high] [--new-only]
##
## --new-only: "off" switches only the kerb rule (G-1907) and the junction tree rule (G-1908); the
## rules before them stay on, so off / on is the cost of those two alone.
##
## --preset applies that quality preset's chunk settings to the kit (road extras, tree species), as
## `PerfWiring` does in the game; default: the kit as the tests make it (High's road extras).

const POINTS: Array[Vector2] = [Vector2(12.65, 54.5), Vector2(2543.0, 5160.0), Vector2(4940.0, 2915.0), Vector2(7507.96, 5037.3), Vector2(4311.0, 3910.0), Vector2(-655.0, 8037.0), Vector2(-1236.3, -251.0), Vector2(-1016.5, -4163.4)]
const LAYERS: Array[String] = ["ground", "objects", "signage", "kit", "trees", "palms"]


func _initialize() -> void:
	_run.call_deferred()


static func _rules(on: bool) -> void:
	GroundMeshes.kerb_rules = on
	TreePlan.junction_rules = on
	if OS.get_cmdline_user_args().has("--new-only"):
		return
	GroundMeshes.joint_rules = on
	GroundMeshes.paint_rules = on
	RoadDetail.zebra_rules = on
	TreePlan.clear_rules = on


func _run() -> void:
	var kit := CityTestKit.regional_kit()
	var preset := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preset="):
			preset = ["low", "medium", "high"].find(a.trim_prefix("--preset="))
	if preset >= 0:
		var qv := QualitySettings.values(preset)
		TreeQuality.apply(qv)
		kit.road_extras = preset
		kit.tree_species = int(qv["tree_species"])
		kit.under_species = int(qv["under_species"])
	print("ROAD_COST preset %s road_extras %d" % [["low", "medium", "high"][preset] if preset >= 0 else "kit", kit.road_extras])
	var regional := kit.source as RegionalWorldSource
	# The layout of the start tile, built afresh with the zebra filter off and on (twice each).
	if regional != null:
		var tile := regional.tile_of(kit.source.cell_at(POINTS[0]))
		var layout_us := {false: 0, true: 0}
		for round_i in 2:
			for on: bool in [false, true]:
				_rules(on)
				var fresh := CityLayouts.create(kit.source)
				var t := Time.get_ticks_usec()
				fresh.tile_layout(tile)
				layout_us[on] = int(layout_us[on]) + (Time.get_ticks_usec() - t)
		print("ROAD_COST layout %s: off %.0f ms, on %.0f ms (mean of 2)" % [tile, int(layout_us[false]) / 2000.0, int(layout_us[true]) / 2000.0])
	var totals := {false: 0, true: 0}
	var tris := {false: 0, true: 0}
	var near := {false: 0, true: 0}
	var surfaces := {false: 0, true: 0}
	var by_layer := {false: {}, true: {}}
	for p in POINTS:
		var cell := kit.source.cell_at(p)
		var row := {}
		for round_i in 3:
			for on: bool in [false, true]:
				_rules(on)
				var t := Time.get_ticks_usec()
				var b := ChunkBuilder.build(kit, cell)
				var us := Time.get_ticks_usec() - t
				if round_i > 0:
					totals[on] = int(totals[on]) + us
					tris[on] = int(tris[on]) + int(b.triangles.get("ground", 0))
				if round_i == 2:
					near[on] = int(near[on]) + b.total_triangles(true)
					surfaces[on] = int(surfaces[on]) + b.surfaces
					var lay: Dictionary = by_layer[on]
					for k in LAYERS:
						lay[k] = int(lay.get(k, 0)) + int(b.triangles.get(k, 0))
				var parts := PackedStringArray()
				for k in LAYERS:
					parts.append("%s %d" % [k, int(b.triangles.get(k, 0))])
				row[on] = "%.1f ms, surfaces %d, near total %d tris (%s), barricades %s, direction %s, area %s, kerb runs cut %s" % [us / 1000.0, b.surfaces, b.total_triangles(true), ", ".join(parts), str(b.detail.get("barricades", "-")), str(b.detail.get("sign_direction", 0)), str(b.detail.get("sign_area", 0)), str(b.detail.get("kerbs_cut", "-"))]
				CityTestKit.free_build(b)
		print("ROAD_COST %s off: %s" % [cell, row[false]])
		print("ROAD_COST %s on:  %s" % [cell, row[true]])
	_rules(true)
	print("ROAD_COST total (rounds 2-3) off %.1f ms, on %.1f ms; ground triangles off %d, on %d" % [int(totals[false]) / 1000.0, int(totals[true]) / 1000.0, int(tris[false]), int(tris[true])])
	print("ROAD_COST total (round 3) surfaces off %d, on %d; near triangles off %d, on %d; by layer off %s, on %s" % [int(surfaces[false]), int(surfaces[true]), int(near[false]), int(near[true]), str(by_layer[false]), str(by_layer[true])])
	quit(0)
