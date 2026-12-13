extends Node
## The work of `vehicle_matrix.gd`, loaded once the autoloads exist. Not a test.

var out := "user://vehicle_matrix"
var only := PackedStringArray()
var shots := false
## `--parts=f`: only these steps (a quick look; the table then says FAIL for the rest).
var parts := "abcdefg"
var checks: VehicleChecks
var cam: Camera3D
var _id: StringName = &""


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--parts="):
			parts = arg.trim_prefix("--parts=")
		elif arg.begins_with("--pull-fit="):
			Carjacking.fit_override = 1 if arg.ends_with("on") else 0
		elif arg == "--no-fling":
			Driving.fling_in_pull = false
		elif arg == "--shots":
			shots = true
	DirAccess.make_dir_recursive_absolute(out)
	VehicleModel.split_headless = true
	await get_tree().process_frame
	for id in VehicleCatalog.variant_ids():
		if VehicleChecks.LEFT_OUT.has(id) or not (only.is_empty() or only.has(String(id))):
			continue
		_id = id
		var t0 := Time.get_ticks_msec()
		var yard := VehicleYard.new()
		get_tree().root.add_child(yard)
		await yard.load_player()
		checks = VehicleChecks.new()
		checks.tree = get_tree()
		checks.yard = yard
		checks.stage = TheftStage.new()
		yard.add_child(checks.stage)
		var error := await checks.stage.prepare(yard)
		if error != "":
			push_error("vehicle_matrix: %s" % error)
		if shots:
			cam = Camera3D.new()
			cam.fov = 45.0
			yard.add_child(cam)
			checks.on_moment = _moment
		await checks.run(id, parts)
		var f := FileAccess.open(out.path_join("row_%s.json" % id), FileAccess.WRITE)
		f.store_string(JSON.stringify(checks.rows, "  "))
		f.close()
		print("[matrix] %s: %d failed (%s), %.0f s" % [id, checks.fails().size(), ", ".join(checks.fails()), (Time.get_ticks_msec() - t0) / 1000.0])
		yard.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	_write_table()
	get_tree().quit()


## The table of every vehicle measured so far into this folder.
func _write_table() -> void:
	var all: Dictionary = {}
	var lines := PackedStringArray(["# Vehicle matrix", "", "| vehicle | " + " | ".join(VehicleChecks.CHECKS) + " |", "|---".repeat(VehicleChecks.CHECKS.size() + 1) + "|"])
	var totals := {"PASS": 0, "FAIL": 0, "NA": 0}
	for id in VehicleCatalog.variant_ids():
		var path := out.path_join("row_%s.json" % id)
		if not FileAccess.file_exists(path):
			continue
		var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		all[String(id)] = row
		var cells := PackedStringArray([String(id)])
		for c in VehicleChecks.CHECKS:
			var cell: Dictionary = row.get(c, {"r": "FAIL", "v": "not reached"})
			totals[String(cell["r"])] = int(totals[String(cell["r"])]) + 1
			cells.append("%s: %s" % [cell["r"], cell["v"]])
		lines.append("| " + " | ".join(cells) + " |")
	lines.append("")
	var sum := "%d vehicles: %d pass, %d fail, %d not applicable." % [all.size(), totals["PASS"], totals["FAIL"], totals["NA"]]
	lines.append(sum)
	for id: StringName in VehicleChecks.LEFT_OUT:
		lines.append("Left out: %s (%s)." % [id, VehicleChecks.LEFT_OUT[id]])
	var md := FileAccess.open(out.path_join("matrix.md"), FileAccess.WRITE)
	md.store_string("\n".join(lines) + "\n")
	md.close()
	var js := FileAccess.open(out.path_join("matrix.json"), FileAccess.WRITE)
	js.store_string(JSON.stringify(all, "  "))
	js.close()
	print("[matrix] ", sum)


func _moment(what: String, v: Vehicle) -> void:
	var fc := checks.yard.camera()
	var own := what.begins_with("view_") or what.begins_with("driver_")
	if own:
		fc.camera.make_current()
	else:
		var h := v.type.spec.half_extents
		var side := float(v.type.entry.side)
		if v.type.kind == &"bus" and what.begins_with("theft"):
			side = float(v.type.entry.side)
		if what.begins_with("theft2"):
			side = -side
		var at := v.global_transform * Vector3(0, 0.2, v.type.driver.z * 0.8)
		var eye := v.global_transform * Vector3(side * (h.x + 3.6), 1.1, v.type.driver.z - 2.4)
		if what.begins_with("theft") and not doorless_leaf(v):
			# From behind the door, looking in past the leaf.
			eye = v.global_transform * Vector3(side * (h.x + 3.0), 1.2, v.type.entry.point.y + 2.6)
		if what.begins_with("theft"):
			at = v.global_transform * Vector3(side * h.x, 0.1, v.type.entry.point.y)
		if what.ends_with("_down"):
			# The thrown driver in the middle of the picture.
			at = v.global_transform * Vector3(side * (h.x + 1.25), 0.2, v.type.entry.point.y + 0.6)
		if what.ends_with("_in_seat"):
			# The player in the seat as he sits: through the open door (a car), the windscreen (a bus,
			# an auto, a bike: from ahead).
			var seat_at := v.global_transform * v.type.driver
			if not v.type.entry.aisle.is_empty():
				# Inside the bus, across the cab from the driver at his shoulder height: his head, hands,
				# the wheel and the seat side on (from the aisle behind, the passenger seats hid him).
				var inward := -signf(v.type.driver.x)
				eye = v.global_transform * (v.type.driver + Vector3(inward * 1.35, 0.75, 0.35))
				seat_at = v.global_transform * (v.type.driver + Vector3(0.0, 0.3, -0.15))
			elif v.type.kind == &"auto":
				# An auto is open at the side: from beside it at seat height (through the windscreen
				# from ahead the cabin was dark).
				eye = v.global_transform * (v.type.driver + Vector3(side * 1.9, 0.45, 0.5))
				seat_at = v.global_transform * (v.type.driver + Vector3(0.0, 0.3, 0.0))
			elif doorless_leaf(v):
				eye = v.global_transform * (v.type.driver + Vector3(side * 0.6, 0.5, -h.z - v.type.driver.z - 2.2))
			else:
				eye = v.global_transform * Vector3(side * (h.x + 1.6), v.type.driver.y + 0.9, v.type.entry.point.y + 0.3)
			at = seat_at
		if what.ends_with("_seated"):
			# From ahead and to the side, high: the driver's seat through the windscreen and the thrown
			# driver beside the door in one picture.
			var seat := v.type.driver
			var lands := Vector3(side * (h.x + 1.25), 0.0, v.type.entry.point.y + 0.6)
			eye = v.global_transform * Vector3(side * (h.x + 2.0), seat.y + 1.6, -h.z - 3.5)
			at = v.global_transform * ((seat + lands) * 0.5)
		elif what.begins_with("steer"):
			eye = v.global_transform * Vector3(side * 1.6, 1.0, -h.z - 4.5)
		elif what == "far":
			eye = v.global_transform * Vector3(side * (h.x + 5.5), 1.8, -h.z - 4.0)
			at = v.global_position
		cam.global_position = eye
		cam.look_at(at)
		cam.make_current()
	for i in 3:
		await get_tree().process_frame
	get_tree().root.get_viewport().get_texture().get_image().save_png(out.path_join("%s_%s.png" % [_id, what]))
	if not own:
		fc.camera.make_current()


func doorless_leaf(v: Vehicle) -> bool:
	return v.type.entry.door == "none"
