extends TestCase
## Bug 7 of the owner's list, "cars changing colour": a car is the same colour close up and far away,
## in every paint it can be given, and keeps its paint when it is drawn again.
##
## Near (`Lod0`, with everything fitted) against the far model (`Lod1`, 28 m to 300 m), as the
## matrix's g1 does it (`VehicleChecks._compare`: rays from both sides and both ends, the mean colour
## each way within `VehicleChecks.LOOK_RGB`), but in every traffic paint of the model and a test red
## too (g1 looked at the variant's own paint only, which on most owner models is the colour their far
## atlas was baked in), and ray by ray: at most `RAYS_OFF` of the rays that meet both models may see
## colours more than `RAY_RGB` apart (before the far models were re-made from the near ones, 13 Dec:
## hatch_a 42%, sport_coupe 33%, police, widebody_coupe and sport_bike 26%, sedan_b 24%).
## Not held to it: the buses' `Lod2`, the 308-triangle box drawn from 250 m to 900 m, its windows one
## dark band and its front one block (a simplification, not a paint: 0.10 to 0.19 apart from the far
## model, left as it is).

const RED := Color(0.85, 0.1, 0.1)
const RAY_RGB := 0.2
const RAYS_OFF := 0.2


func test_every_vehicle_is_one_colour_near_and_far_in_every_paint() -> bool:
	for id: StringName in VehicleCatalog.variant_ids():
		if VehicleChecks.LEFT_OUT.has(id):
			continue
		var base := VehicleCatalog.variant(id)
		for paint in _paints(base):
			var m := VehicleModel.build(base.type, VehicleCatalog.repainted(base, paint))
			root.add_child(m)
			var near_c: Array = []
			var near := VehicleChecks.faces(m, 0, 1, near_c)
			var far_c: Array = []
			var far := VehicleChecks.faces(m, 1, 1, far_c)
			if not far.is_empty():
				var d := _rays(near, near_c, far, far_c)
				assert_true(d.x <= VehicleChecks.LOOK_RGB, "%s in %s: mean colour %.3f apart near and far (limit %.2f)" % [id, paint.to_html(false), d.x, VehicleChecks.LOOK_RGB])
				assert_true(d.y <= RAYS_OFF, "%s in %s: %.0f%% of rays see another colour far away (limit %.0f%%)" % [id, paint.to_html(false), d.y * 100.0, RAYS_OFF * 100.0])
			m.free()
	return true


func test_a_car_keeps_its_paint_when_drawn_again() -> bool:
	# Traffic: the paint follows the agent's variation alone, so a view made again (leaving and
	# coming back, a respawn) is the same colour; the drivable car swapped in for a carjack is built
	# from the view's own look.
	for id: StringName in [&"hatch_b", &"sedan_b", &"hatchback", &"saloon"]:
		for variation: float in [0.1, 0.55, 0.95]:
			var a := TrafficVehicleView.make(id, variation)
			var b := TrafficVehicleView.make(id, variation)
			assert_eq(a.paint, b.paint, "%s at %.2f: the same paint made twice" % [id, variation])
			assert_eq(a.variant.paint, a.paint, "%s: the look a carjack builds from carries the view's paint" % id)
			a.free()
			b.free()
	# Parked cars: each spot's paint is in the data, the same every time the spot is filled.
	var first := ParkingSpots.load_all(null)
	var again := ParkingSpots.load_all(null)
	assert_eq(first.size(), again.size(), "the same spots")
	for i in first.size():
		assert_eq(first[i].paint, again[i].paint, "%s: the same paint when filled again" % first[i].id)
	return true


static func _paints(base: VehicleCatalog.VariantInfo) -> Array[Color]:
	var out: Array[Color] = [base.paint, RED]
	var manifest := VehicleCatalog.manifest_for(base.type)
	if manifest != null:
		for p: Dictionary in manifest.data.get("paints", []):
			var c: Array = p.get("srgb", [1, 1, 1])
			out.append(Color(float(c[0]), float(c[1]), float(c[2])))
	return out


## [the largest difference of the mean colour seen from a side or an end, the share of rays meeting
## both whose colours are more than RAY_RGB apart].
static func _rays(fa: PackedVector3Array, ca: Array, fb: PackedVector3Array, cb: Array) -> Vector2:
	var d := VehicleChecks._compare(fa, ca, fb, cb)
	var ta := VehicleChecks.solid(fa)
	var tb := VehicleChecks.solid(fb)
	var box := AABB(fa[0], Vector3.ZERO)
	for p in fa:
		box = box.expand(p)
	var off := 0
	var both := 0
	for side in 4:
		for iu in 40:
			for iv in 20:
				var u := (iu + 0.5) / 40.0
				var y := box.position.y + (iv + 0.5) / 20.0 * box.size.y
				var sg := 1.0 if side % 2 == 0 else -1.0
				var from := Vector3(sg * 6.0, y, box.position.z + u * box.size.z)
				var to := Vector3(-sg * 6.0, y, from.z)
				if side >= 2:
					from = Vector3(box.position.x + u * box.size.x, y, sg * 14.0)
					to = Vector3(from.x, y, -sg * 14.0)
				var ha := ta.intersect_segment(from, to)
				var hb := tb.intersect_segment(from, to)
				if ha.is_empty() or hb.is_empty():
					continue
				both += 1
				var x: Color = ca[int(ha["face_index"])]
				var z: Color = cb[int(hb["face_index"])]
				if Vector3(x.r - z.r, x.g - z.g, x.b - z.b).length() > RAY_RGB:
					off += 1
	return Vector2(d[0], float(off) / maxf(1.0, both))
