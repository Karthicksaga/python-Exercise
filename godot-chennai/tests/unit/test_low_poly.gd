extends TestCase
## The low-poly props (G-433): every face winds the way Godot draws it, the weapons are cheap,
## one material and texture are shared by all of them.


func _faces_outwards(m: ArrayMesh) -> bool:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for t in idx.size() / 3:
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		var geo := (v[i1] - v[i0]).cross(v[i2] - v[i0])
		# Godot's front faces are clockwise: the right-hand normal points into the object.
		if geo.dot(n[i0]) >= 0.0:
			return false
	return true


func test_faces_wind_clockwise_for_every_weapon_and_the_boxes() -> bool:
	for id in WeaponModels.IDS:
		check(_faces_outwards(WeaponModels.mesh(id)), "%s: faces are front-facing" % id)
	return true


func test_weapons_are_cheap() -> bool:
	for id in WeaponModels.IDS:
		var tris := WeaponModels.triangles(id)
		check(tris > 0 and tris <= 160, "%s: %d triangles" % [id, tris])
	return true


func test_all_weapons_share_one_material_and_one_texture() -> bool:
	var mat := LowPoly.material()
	for id in WeaponModels.IDS:
		check(WeaponModels.mesh(id).surface_get_material(0) == mat, "%s uses the shared material" % id)
	check(mat.albedo_texture == LowPoly.texture(), "one texture")
	check(LowPoly.texture().get_width() <= 16, "a 16-colour palette image, no download")
	return true


func test_the_bat_is_a_bat_sized_thing() -> bool:
	var box := WeaponModels.mesh(&"bat").get_aabb()
	check(box.size.z > 0.75 and box.size.z < 0.95, "bat length %.2f m" % box.size.z)
	check(box.size.x < 0.13, "bat width %.2f m" % box.size.x)
	var stick := WeaponModels.mesh(&"stick").get_aabb()
	check(stick.size.z > 0.85 and stick.size.z < 1.1, "stick length %.2f m" % stick.size.z)
	# The broken bottle read as sharp and was retired (owner, 8 Dec: no blades or anything sharp, G-1600).
	check(not WeaponModels.IDS.has(&"bottle"), "no bottle among the weapon models")
	return true


## The street props (G-1600) are the size of the real thing, and none is sharp-named.
func test_street_props_are_their_real_size() -> bool:
	var sizes := {&"broom": [0.8, 1.4], &"ladle": [0.3, 0.55], &"pan": [0.35, 0.6], &"chappal": [0.2, 0.32],
		&"umbrella": [0.7, 1.0], &"racket": [0.55, 0.75], &"stool": [0.25, 0.5], &"tiffin": [0.15, 0.4],
		&"dried_fish": [0.35, 0.7], &"banana_stem": [0.5, 1.0]}
	for id: StringName in sizes:
		check(WeaponModels.IDS.has(id), "%s is a weapon model" % id)
		var box := WeaponModels.mesh(id).get_aabb()
		var r: Array = sizes[id]
		var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
		check(longest > float(r[0]) and longest < float(r[1]), "%s: longest side %.2f m" % [id, longest])
		check(WeaponModels.hold_kind(id) != &"", "%s has a hold" % id)
	for id in WeaponModels.IDS:
		for banned: String in ["knife", "sickle", "blade", "machete", "bottle", "glass", "sword", "axe", "spike", "stump"]:
			check(not String(id).contains(banned), "%s is not sharp" % id)
	return true


## Every triangle of a prop winds the same way as the bat's (the builder's faces face out), so no
## piece is drawn inside out; a mirrored cap or tube would flip the signed volume (G-1600).
func test_street_props_face_outwards() -> bool:
	var ref := _signed_volume(WeaponModels.mesh(&"bat"))
	check(absf(ref) > 1e-6, "the bat has volume")
	for id in FightProps.IDS:
		var vol := _signed_volume(WeaponModels.mesh(StringName(id)))
		check(absf(vol) > 1e-6 and signf(vol) == signf(ref), "%s faces outwards (signed volume %.5f)" % [id, vol])
	return true


func _signed_volume(mesh: ArrayMesh) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		idx = arrays[Mesh.ARRAY_INDEX]
	var n := idx.size() if not idx.is_empty() else verts.size()
	var vol := 0.0
	for t in range(0, n - 2, 3):
		var a := verts[idx[t]] if not idx.is_empty() else verts[t]
		var b := verts[idx[t + 1]] if not idx.is_empty() else verts[t + 1]
		var c := verts[idx[t + 2]] if not idx.is_empty() else verts[t + 2]
		vol += a.dot(b.cross(c)) / 6.0
	return vol
