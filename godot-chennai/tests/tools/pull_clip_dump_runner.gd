extends Node
## The work of `pull_clip_dump.gd`, loaded once the autoloads exist. Not a test.


func run() -> void:
	await get_tree().process_frame
	var out := "user://pull_clip_dump"
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	VehicleModel.split_headless = true
	for id in VehicleCatalog.variant_ids():
		if VehicleChecks.LEFT_OUT.has(id) or not (only.is_empty() or only.has(String(id))):
			continue
		var t0 := Time.get_ticks_msec()
		var yard := VehicleYard.new()
		get_tree().root.add_child(yard)
		await yard.load_player()
		var checks := PullDumpChecks.new()
		checks.tree = get_tree()
		checks.yard = yard
		checks.stage = TheftStage.new()
		yard.add_child(checks.stage)
		var error := await checks.stage.prepare(yard)
		if error != "":
			push_error("pull_clip_dump: %s" % error)
		checks.path = out.path_join("dump_%s.json" % id)
		await checks.run(id, "f")
		checks.write()
		var f := FileAccess.open(out.path_join("row_%s.json" % id), FileAccess.WRITE)
		f.store_string(JSON.stringify(checks.rows, "  "))
		f.close()
		var f8: Dictionary = checks.rows.get("f8_driver_clear", {})
		var f9: Dictionary = checks.rows.get("f9_player_clear", {})
		print("[dump] %s: %s; %s; %.0f s" % [id, f8.get("v", ""), f9.get("v", ""), (Time.get_ticks_msec() - t0) / 1000.0])
		yard.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame


class PullDumpChecks:
	extends VehicleChecks
	var path := ""
	var steals: Array[Dictionary] = []
	var _shell_seen: TriangleMesh = null

	static func _v3(p: Vector3) -> Array[float]:
		return [snappedf(p.x, 0.0001), snappedf(p.y, 0.0001), snappedf(p.z, 0.0001)]

	static func _xf(x: Transform3D) -> Array[float]:
		var b := x.basis
		return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, x.origin.x, x.origin.y, x.origin.z]

	func _begin_steal() -> void:
		var shell: Array[float] = []
		for q in faces(_v.model, 0, 0):
			shell.append_array(_v3(q))
		var leaves: Array = []
		for d in _v.model._doors:
			var pts: Array[float] = []
			var parts: Array[Node] = [d]
			parts.append_array(d.find_children("*", "MeshInstance3D", true, false))
			var inverse := _v.model.relative(d).affine_inverse()
			for n in parts:
				var mi := n as MeshInstance3D
				if mi != null and mi.mesh != null:
					var xf := inverse * _v.model.relative(mi)
					for q in mi.mesh.get_faces():
						pts.append_array(_v3(xf * q))
			leaves.append(pts)
		var jack := stage.jack
		steals.append({"id": String(_v.variant.id), "kind": String(_t.kind), "leans": _t.leans, "half": _v3(_t.spec.half_extents),
			"side": jack._pull_side, "pair": String(jack._pull_clip), "driver_person": stage.driver().person_id if stage.driver() != null else "",
			"player_scene": _fig().scene_file_path, "shell": shell, "leaves": leaves, "frames": []})

	func _look(w: Watch, fig: Node3D, rig: PoseRig, seated: bool, note: String, wait: bool = false) -> void:
		if _shell != _shell_seen:
			_shell_seen = _shell
			_begin_steal()
		var player := fig == _fig()
		var model_inv := _v.model.global_transform.affine_inverse()
		var to_model := model_inv * fig.global_transform
		var joints: Array = []
		for i in PoseRig.BONES.size():
			joints.append(_v3(to_model * rig.at(i)))
		var depths: Array[float] = []
		for i in LIMBS.size():
			depths.append(snappedf(_depth(_joint(fig, rig.at(LIMBS[i].x)), _joint(fig, rig.at(LIMBS[i].y))), 0.0001))
		var leaf_x: Array = []
		for l in _leaves:
			leaf_x.append(_xf(_v.model.relative(l["node"] as Node3D)))
		var jack := stage.jack
		var row := {"who": "player" if player else "driver", "note": note, "seated": seated, "wait": wait,
			"t": jack._pull_t, "phase": String(jack._reaction_phase), "pair": String(jack._pull_clip), "pull_side": jack._pull_side, "grip": jack.grip_weight, "joints": joints,
			"palms": [_v3(to_model * rig.palm(0)), _v3(to_model * rig.palm(1))], "fig": _xf(to_model),
			"hip_height": rig.hip_height, "depths": depths, "leaf_x": leaf_x, "resting": w.resting.keys()}
		if player:
			var f := fig as CombatFigure
			if f != null and f.grip_weight > 0.001:
				row["grip_targets"] = [_v3(model_inv * f.grip_palms[0]) if not is_nan(f.grip_palms[0].x) else [], _v3(model_inv * f.grip_palms[1]) if not is_nan(f.grip_palms[1].x) else []]
				row["fig_grip"] = f.grip_weight
		(steals[steals.size() - 1]["frames"] as Array).append(row)
		super._look(w, fig, rig, seated, note, wait)

	func write() -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(steals))
		f.close()
