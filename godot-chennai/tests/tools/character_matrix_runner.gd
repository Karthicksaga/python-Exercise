extends Node
## The work of `character_matrix.gd`. Not a test.


func run() -> void:
	var out := "user://matrix"
	var from := 0
	var to := 1000
	var ids := PackedStringArray()
	var actions := CharacterChecks.actions()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		elif a.begins_with("--actions="):
			actions.clear()
			for n in a.trim_prefix("--actions=").split(","):
				if n != "mesh":  # (always measured)
					actions.append(StringName(n))
		elif a.begins_with("--from="):
			from = int(a.trim_prefix("--from="))
		elif a.begins_with("--to="):
			to = int(a.trim_prefix("--to="))
		elif a.begins_with("--gaits="):
			_gaits_from(a.trim_prefix("--gaits="))
	var rows := {}
	if FileAccess.file_exists(out + ".json"):
		rows = JSON.parse_string(FileAccess.get_file_as_string(out + ".json")) as Dictionary
	var cast := PlayerCast.load_cast()
	# The carjacker of every pull: the hero.
	var hero := HumanFigure.new()
	add_child(hero)
	hero.position = Vector3(0, 0, 40)
	await hero.load_model(cast.choices[0].path, cast.choices[0].height)
	for k in 600:
		if hero.has_action(&"player_pull_l"):
			break
		await get_tree().process_frame
	var pulls := not OS.get_cmdline_user_args().has("--no-pulls")
	var n := -1
	for c in cast.choices:
		n += 1
		if n < from or n >= to or (not ids.is_empty() and not ids.has(c.id)):
			continue
		var f := HumanFigure.new()
		f.gentle_run = c.gentle
		add_child(f)
		var error := await f.load_model(c.path, c.height)
		var row: Dictionary = rows.get(c.id, {})
		if error != "":
			row["load"] = error
		else:
			for k in 600:
				if f.has_action(&"car_enter_r"):
					break
				await get_tree().process_frame
			for far: bool in [false, true]:
				var h := MeshHoles.measure(f, f.skeleton, far)
				row["mesh far" if far else "mesh near"] = "" if float(h["worst"]) <= CharacterChecks.HOLES else "holes: %s" % h["spots"]
			if pulls:
				await f.load_moves(MoveClips.PULLED)
				for pull in CharacterChecks.PULLS:
					row["pull " + pull] = PullPairCheck.run(hero, f, pull)["why"]
				f.global_transform = Transform3D.IDENTITY
			var checks := CharacterChecks.new(f)
			checks.woman = LocomotionClips.walk_of_model(c.path) == &"woman"
			for action in actions:
				var began := Time.get_ticks_msec()
				row[String(action)] = checks.run(action)["why"]
				if OS.get_cmdline_user_args().has("--times"):
					print("%s %s %d ms" % [c.id, action, Time.get_ticks_msec() - began])
		rows[c.id] = row
		var failed := PackedStringArray()
		for k: String in row:
			if row[k] != "":
				failed.append("%s: %s" % [k, row[k]])
		print("%s %s" % [c.id, "PASS" if failed.is_empty() else "; ".join(failed)])
		f.queue_free()
		await get_tree().process_frame
		FileAccess.open(out + ".json", FileAccess.WRITE).store_string(JSON.stringify(rows, " "))
	_table(out, rows)


## Everyone on the gaits of another file (an older bake, to compare), with nobody's arm room.
func _gaits_from(path: String) -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(path, state)
	var scene := doc.generate_scene(state) as Node3D
	var player := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for n in LocomotionClips.NAMES + LocomotionClips.VARIANTS:
		if player.has_animation(n):
			LocomotionClips._clips[n] = player.get_animation(n)
	LocomotionClips._source = RigData.from_joints(scene.find_child("Armature", true, false) as Node3D, scene)
	LocomotionClips._from_moves = true
	ArmRoom.off = true


func _table(out: String, rows: Dictionary) -> void:
	var columns: Array[String] = ["mesh near", "mesh far"]
	for a in CharacterChecks.actions():
		columns.append(String(a))
	for p in CharacterChecks.PULLS:
		columns.append("pull " + p)
	var text := "| Person | %s |\n|---|%s\n" % [" | ".join(columns), "---|".repeat(columns.size())]
	var faults := ""
	var passed := 0
	var all := 0
	for id: String in rows:
		var row: Dictionary = rows[id]
		var line := PackedStringArray()
		for c in columns:
			if not row.has(c):
				line.append("")
				continue
			all += 1
			if row[c] == "":
				passed += 1
			else:
				faults += "- **%s, %s**: %s\n" % [id, c, row[c]]
			line.append("PASS" if row[c] == "" else "FAIL")
		text += "| %s | %s |\n" % [id, " | ".join(line)]
	FileAccess.open(out + ".md", FileAccess.WRITE).store_string("%d of %d checks pass, %d people.\n\n%s\n## Why\n\n%s" % [passed, all, rows.size(), text, faults])
	print("matrix: %d of %d pass" % [passed, all])
