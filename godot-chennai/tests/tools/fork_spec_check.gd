extends SceneTree
## Which of the Kathipara landmark's copied road pieces (assets/landmarks/kathipara-junction/spec.json)
## now differ in height from the live world (G-760 moves ramp feet), and by how much. Headless:
##     godot --headless --path . --script res://tests/tools/fork_spec_check.gd


func _initialize() -> void:
	var spec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/landmarks/kathipara-junction/spec.json"))
	var o: Array = spec.get("origin", [0, 0])
	var origin := Vector2(float(o[0]), float(o[1]))
	var src := RegionalWorldSource.new()
	src.open()
	var live: Dictionary = {}
	for r in src.roads_near(origin, 320.0):
		live["%d/%d" % [r.id, r.piece]] = r
	var differ := 0
	for d: Dictionary in spec["decks"]:
		var r: Road = live.get("%d/%d" % [int(d["id"]), int(d["piece"])])
		if r == null:
			continue
		var hs: Array = d["heights"]
		var worst := 0.0
		for i in mini(hs.size(), r.heights.size()):
			worst = maxf(worst, absf(float(hs[i]) - r.heights[i]))
		if worst > 0.02:
			differ += 1
			var near := INF
			for p in r.points:
				near = minf(near, p.distance_to(origin))
			print("fork_spec_check road %d/%d %s bridge %s: worst height change %.2f m, nearest point %.0f m from the junction" % [int(d["id"]), int(d["piece"]), r.name, d.get("bridge", false), worst, near])
	print("fork_spec_check: %d of %d copied pieces differ" % [differ, (spec["decks"] as Array).size()])
	quit(0)
