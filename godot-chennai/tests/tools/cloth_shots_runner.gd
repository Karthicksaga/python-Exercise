extends "res://tests/tools/cast_show_runner.gd"
## The work of `cloth_shots.gd`. Not a test.

const PER_PAGE := 3


func run_sheets(args: PackedStringArray) -> void:
	var zoom := args.has("--zoom")
	var tag := "now"
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		elif a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(out)
	if ids.is_empty():
		ids = PeopleManifest.open(PeoplePool.MANIFEST).ids()
	_stage()
	pool = PeoplePool.new()
	add_child(pool)
	var cast := PackedStringArray()
	for id in ids:
		if id != HERO:
			cast.append(id)
	print(await pool.prepare(cast))
	await pool.gaits_ready(cast)
	const VIEWS: Array[float] = [FRONT, SIDE, 0.0]
	var page := 0
	for start in range(0, ids.size(), PER_PAGE):
		var kids: Array[Node] = []
		var n := mini(PER_PAGE, ids.size() - start)
		for i in n:
			var id := ids[start + i]
			for row in 3:
				for col in 3:
					var at := Vector3(i * 3.0 + col * 0.9, -row * 2.15, 0)
					var p := await _person(id, at, VIEWS[col])
					var clip := [&"idle", &"walk", &"run"][row] as StringName
					var woman := LocomotionClips.walk_of(pool.manifest.entry(id)) == &"woman" if id != HERO else false
					var step := 2.17 if row == 0 else (2.15 if woman else 2.4)
					if row == 2:
						step = 2.25
					_pose(p, clip, _pace(p, clip, -1.0), step)
					kids.append(p)
			kids.append(_tag(id, Vector3(i * 3.0 + 0.9, 1.95, 0), 26))
		for row in 3:
			kids.append(_ground(Vector3(4.0, -row * 2.15, -0.8), 10))
		if zoom:
			# Hips to knees of the walking row, large.
			_look(Vector2i(2400, 900), Vector3((n - 1) * 1.5 + 0.9, -2.15 + 0.7, 0), 1.2)
		else:
			_look(Vector2i(2400, 1800), Vector3((n - 1) * 1.5 + 0.9, -2.15 + 0.05, 0), 6.6)
		await _save("%s_%s_%d" % ["zoom" if zoom else "sheet", tag, page])
		for k in kids:
			k.queue_free()
		await get_tree().process_frame
		page += 1
	print("done")
