extends SceneTree
## Finds an unlit lane for the night review (`night_shot.gd`): near a point, a lane or residential
## street with no lamp head within 25 m of its middle stretch once its chunk is built (the poles
## the city places and the mapped lamps). Prints candidates as "x, z, yaw". Not a test.
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/night_spot_finder.gd -- --near=2240,5360

func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var parts := _arg("near", "2240,5360").split(",")
	var near := Vector2(float(parts[0]), float(parts[1]))
	var kit := CityTestKit.regional_kit()
	var c0 := kit.source.cell_at(near)
	var lamps := PackedVector3Array()
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var b := ChunkBuilder.build(kit, c0 + Vector2i(dx, dy))
			lamps.append_array(b.lamp_points)
			CityTestKit.free_build(b)
	print("lamps around: %d" % lamps.size())
	var layout := kit.layouts.layout_for(c0)
	var found := 0
	for r in layout.roads:
		var klass := RoadStyle.klass_of(r)
		if klass != RoadStyle.LANE and klass != RoadStyle.RESIDENTIAL:
			continue
		if r.kind == &"service" or r.points.size() < 2:
			continue
		var length := 0.0
		for i in range(1, r.points.size()):
			length += r.points[i].distance_to(r.points[i - 1])
		if length < 60.0:
			continue
		var mid := r.points[r.points.size() / 2]
		if mid.distance_to(near) > 600.0:
			continue
		var closest := INF
		for l in lamps:
			closest = minf(closest, Vector2(l.x, l.z).distance_to(mid))
		if closest < 25.0:
			continue
		var a := r.points[r.points.size() / 2 - 1] if r.points.size() > 2 else r.points[0]
		var dir := (mid - a).normalized()
		print("%s %s w=%.1f len=%.0f nearest lamp %.0f m: %.1f, %.1f, yaw %.2f (%s)" % [klass, r.kind, r.width, length, closest, mid.x, mid.y, atan2(-dir.x, -dir.y), r.name])
		found += 1
		if found >= 15:
			break
	quit(0)
