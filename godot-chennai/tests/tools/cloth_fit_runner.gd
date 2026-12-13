extends Node
## The work of `cloth_fit.gd`. Not a test.

const KEYS: Array[String] = ["out", "out_skin", "stretch", "tear"]


func run() -> void:
	var out := "user://cloth"
	var ids := PackedStringArray()
	var actions: Array[StringName] = ClothFit.ACTIONS.duplicate()
	var far := false
	var detail := OS.get_cmdline_user_args().has("--detail")
	var dump := ""
	## A folder of other copies of the people's GLBs (an earlier state of them) whose meshes are measured on the
	## same skeleton and moves; `legacy/x.glb` is looked for as `legacy_x.glb`.
	var from := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			dump = a.trim_prefix("--dump=")
	var dumped := {}
	var spots := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		elif a.begins_with("--actions="):
			actions.clear()
			for n in a.trim_prefix("--actions=").split(","):
				actions.append(StringName(n))
		elif a == "--far":
			far = true
		elif a.begins_with("--from="):
			from = a.trim_prefix("--from=")
	var rows := {}
	if FileAccess.file_exists(out + ".json"):
		rows = JSON.parse_string(FileAccess.get_file_as_string(out + ".json")) as Dictionary
	var cast := PlayerCast.load_cast()
	for c in cast.choices:
		if not ids.is_empty() and not ids.has(c.id):
			continue
		var began := Time.get_ticks_msec()
		var f := HumanFigure.new()
		f.gentle_run = c.gentle
		add_child(f)
		var error := await f.load_model(c.path, c.height)
		var row := {}
		if error != "":
			row["load"] = error
		else:
			for k in 600:
				if f.has_action(&"car_enter_r"):
					break
				await get_tree().process_frame
			if from != "":
				var swapped := _swap_meshes(f, from.path_join(("legacy_" if c.path.contains("/legacy/") else "") + c.path.get_file()))
				if swapped != "":
					row["load"] = swapped
			var checks := CharacterChecks.new(f)
			checks._rest()
			var fit := ClothFit.make(f, f.skeleton, far)
			row["covered"] = fit._covered.size()
			row["rest holes"] = MeshHoles.measure(f, f.skeleton, far)["worst"]
			for action in actions:
				var worst := {"out": 0, "out_skin": 0, "deep": 0.0, "stretch": 0, "most": 0.0, "tear": 0, "gap": 0.0, "holes": 0.0, "where": ""}
				var n := [0]
				var frames := []
				var look := func() -> void:
					if dump != "":
						frames.append(Array(fit.bind_matrices()))
					fit.pose()
					var m := fit.faults(detail)
					if detail and int(m["out"]) + int(m["stretch"]) + int(m["tear"]) > int(worst.get("_sum", -1)):
						worst["_sum"] = int(m["out"]) + int(m["stretch"]) + int(m["tear"])
						var list := []
						for sp: Array in m["spots"]:
							var at: Vector3 = sp[0]
							list.append([snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001), sp[1], snappedf(float(sp[2]), 0.001)])
						spots["%s %s" % [c.id, action]] = list
					for k: String in m:
						if worst.has(k) and k != "spots" and k != "_sum" and float(m[k]) > float(worst[k]):
							worst[k] = m[k]
					if n[0] % 2 == 0:
						var h := fit.holes()
						if float(h["worst"]) > float(worst["holes"]):
							worst["holes"] = h["worst"]
							worst["where"] = h["where"]
					n[0] += 1
				ClothFit.play(f, checks, action, look)
				row[String(action)] = worst
				if dump != "":
					dumped["%s %s" % [c.id, action]] = frames
					dumped["%s names" % c.id] = Array(fit.bind_names())
				print("%s %s out %d (skin %d, %.1f cm) stretch %d (x%.2f) tear %d (%.1f cm) holes %.0f%% %s" % [c.id, action,
					worst["out"], worst["out_skin"], float(worst["deep"]) * 100.0, worst["stretch"], worst["most"],
					worst["tear"], float(worst["gap"]) * 100.0, float(worst["holes"]) * 100.0, worst["where"]])
		rows[c.id] = row
		print("%s done in %d ms" % [c.id, Time.get_ticks_msec() - began])
		f.queue_free()
		await get_tree().process_frame
		FileAccess.open(out + ".json", FileAccess.WRITE).store_string(JSON.stringify(rows, " "))
		if detail:
			FileAccess.open(out + "_spots.json", FileAccess.WRITE).store_string(JSON.stringify(spots))
		if dump != "":
			FileAccess.open(dump, FileAccess.WRITE).store_string(JSON.stringify(dumped))
	_table(out, rows, actions)


## Gives the figure's skinned meshes the meshes and skins of the same names in the GLB at `file` (read as it is,
## not imported). Returns what went wrong, or "".
func _swap_meshes(figure: Node3D, file: String) -> String:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(file, state) != OK:
		return "could not read " + file
	var scene := doc.generate_scene(state)
	var theirs := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		theirs[String(n.name)] = n
	var done := 0
	for n in figure.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin != null and theirs.has(String(mi.name)):
			var other := theirs[String(mi.name)] as MeshInstance3D
			mi.mesh = other.mesh
			mi.skin = other.skin
			done += 1
	scene.free()
	return "" if done > 0 else "no meshes swapped from " + file


func _table(out: String, rows: Dictionary, actions: Array[StringName]) -> void:
	var text := "Per person, the worst moment of each action: points out of their cloth (of them skin) / stretched edges / torn seam points / posed holes.\n\n"
	text += "| Person | covered | rest holes | %s |\n|---|---|---|%s\n" % [" | ".join(actions), "---|".repeat(actions.size())]
	for id: String in rows:
		var row: Dictionary = rows[id]
		var line := PackedStringArray()
		for a in actions:
			if not row.has(String(a)):
				line.append("")
				continue
			var m: Dictionary = row[String(a)]
			line.append("%d (%d) / %d / %d / %.0f%%" % [m["out"], m["out_skin"], m["stretch"], m["tear"], float(m["holes"]) * 100.0])
		text += "| %s | %s | %.0f%% | %s |\n" % [id, row.get("covered", ""), float(row.get("rest holes", 0.0)) * 100.0, " | ".join(line)]
	FileAccess.open(out + ".md", FileAccess.WRITE).store_string(text)
