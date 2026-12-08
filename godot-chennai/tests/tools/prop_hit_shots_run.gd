extends Node
## The body of `prop_hit_shots.gd` (loaded after the autoloads are in, as they are named here).

const ITEM_Z := -60.0
const KINDS: Array[StringName] = [&"cone", &"bin", &"drum", &"rail"]

var out_dir := ""


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.substr(key.length() + 3)
	return fallback


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _shot(label: String) -> void:
	await get_tree().process_frame
	var img := get_tree().root.get_viewport().get_texture().get_image()
	var path := out_dir.path_join("prop_hit_%s.png" % label)
	img.save_png(path)
	print("prop_hit_shots: %s" % path)


## The near model of a dressing kind, as the layer draws it.
func _mesh_of(kind: StringName) -> Mesh:
	if kind == &"bench" or kind == &"bin":
		return DetailModels.create().models[&"bench" if kind == &"bench" else &"waste_basket"].commit(StandardMaterial3D.new())
	var files: Array = StreetDressingLayer.FILES[kind]
	return RoadWorksLayer.mesh_of(load(String(files[0])) as PackedScene)


## A row of `kinds` across the road at ITEM_Z (drawn and with their dressing colliders).
func _row(yard: VehicleYard, kinds: Array[StringName]) -> DressingSolids:
	var solids := DressingSolids.make()
	yard.add_child(solids)
	var drawn: Dictionary[Vector3i, MeshInstance3D] = {}
	var entries: Array = []
	for i in kinds.size():
		var mesh := _mesh_of(kinds[i])
		var aabb := mesh.get_aabb()
		var at := Vector3((float(i) - (kinds.size() - 1) / 2.0) * 0.9, 0.0, ITEM_Z)
		var key := Vector3i(5, -3, i)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		yard.add_child(mi)
		mi.global_position = at
		drawn[key] = mi
		entries.append([key, kinds[i], at, 0.0, aabb.size / 2.0, Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z), mesh, at.length_squared()])
	solids.on_down = func(key: Vector3i) -> void:
		if drawn.has(key):
			drawn[key].visible = false
	solids.update(Vector3(0, 0, ITEM_Z), entries)
	return solids


func _drive(yard: VehicleYard, kmh: float) -> Vehicle:
	var half := VehicleCatalog.variant(&"hatchback").type.spec.half_extents.z
	var v := yard.spawn(&"hatchback", Vector3(0, 0, ITEM_Z + 9.0 + half), 0.0, &"ride")
	await _wait(30)
	yard.rider.place(v.ground_point(v.type.entry.point + Vector2(float(v.type.entry.side) * 0.4, 0.0)), 0.0)
	await _wait(1)
	yard.driving.enter(v)
	for i in 60 * 8:
		if yard.driving.mode() == &"driving":
			break
		await get_tree().physics_frame
	await _wait(30)
	v.set_speed(kmh / 3.6)
	return v


func run() -> void:
	await get_tree().process_frame
	out_dir = _arg("out", "user://prop_hit_shots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	for case: Array in [["light", KINDS, 30.0], ["bench", [&"bench"] as Array[StringName], 20.0]]:
		var yard := VehicleYard.new()
		get_tree().root.add_child(yard)
		await _wait(2)
		var knocks := StreetKnocks.make(yard.driving, null, yard.wiring.effects)
		knocks.play_sound = func(_strength: float) -> void: pass
		yard.add_child(knocks)
		var kinds: Array[StringName] = case[1]
		_row(yard, kinds)
		var v := await _drive(yard, float(case[2]))
		var hit_at := ITEM_Z + v.type.spec.half_extents.z
		for i in 60 * 3:
			if v.global_position.z < hit_at + 1.2:
				break
			await get_tree().physics_frame
		await _shot("%s_1_before" % case[0])
		await _wait(12)
		await _shot("%s_2_hit" % case[0])
		await _wait(60)
		await _shot("%s_3_after" % case[0])
		print("prop_hit_shots: %s, car at z %.2f, %.0f km/h, health %.0f, pieces %d" % [case[0], v.global_position.z, v.linear_velocity.length() * 3.6, v.body.health, knocks.pieces()])
		yard.queue_free()
		await _wait(5)
