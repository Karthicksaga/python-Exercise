extends YardTest
## Every drivable variant's seated driver on the real figures (owner, 7 Dec 2026: "in some cars the
## head is showing", "in one of the autos the driver's head is showing", "check all the postures and
## whether the driver is properly seated in every vehicle"; "on the bike the hand is not holding the
## handlebar"). Measured against the drawn triangles of the near model (not the manifest's numbers):
## - the top of the head stays under the roof liner or canopy of every closed body and auto, for the
##   default hero and the tallest selectable character (`PlayerCast.PLAYER_MAX` side of the cast);
## - each palm's centre is within `PALM_REACH` of a drawn surface (the wheel's rim or the bar's grip:
##   the palm's own half-thickness plus a little), so no hand floats beside its grip;
## - the ankles reach the pedals, pegs or floor the pose aims at (`SeatPose.ankle_target`).
## Prints one row per variant and figure (head clearance, palms, ankles, hips over the seat).

## The crown may come this close to the liner (metres): hair touching the headlining is fine,
## through it is not.
const HEAD_CLEAR := 0.0
## A palm's centre this far from the nearest drawn triangle at most, metres (`SeatPose.PALM_HALF`
## 1.5 cm plus 2 cm for a grip drawn thinner than `grip_radius`).
const PALM_REACH := 0.035
## An ankle this far from its target at most, metres (the solve's reach).
const ANKLE_MISS := 0.03
## On an open seat the hip joints stand this far over the cushion (metres): min and max.
const HIP_OVER := Vector2(0.03, 0.2)
## The roof rays start this far under the crown, inside the head (metres).
const HEAD_INSIDE := 0.12
## Known seating defects that data cannot fix, with the worst value measured on 7 Dec 2026 so they
## cannot get worse unnoticed (head clearance and palm-to-mesh, metres; INF: not measured). Fix the
## model, then delete the row: the test then holds it to the normal limits.
## - truck_a, truck_b: the lorry models are about 0.75 of real size (docs/handoff.md, 6 Dec bug list
##   item 1): truck_b's cab leaves 0.55 m between the seat and its roof, so any adult's head is
##   through it; lowering the hips puts them through the seat instead. Needs the GLBs rescaled.
## - race_car: the formula GLB's `grip_steer_*` nodes are 0.36 m behind its drawn wheel and its
##   pedals out of reach; the hands and feet are hidden inside the cockpit tub. Needs the nodes moved.
const KNOWN: Dictionary[StringName, Vector2] = {
	&"truck_a": Vector2(-0.20, 0.12),
	&"truck_b": Vector2(INF, 0.06),
	&"race_car": Vector2(INF, 0.12),
}
## The tallest selectable character (drawn 1.826 m).
const TALL := "it-professional-m"


func before_each() -> void:
	VehicleModel.split_headless = true
	await super.before_each()


func after_each() -> void:
	VehicleModel.split_headless = false


func _load(id: String) -> HumanFigure:
	var fig := HumanFigure.new()
	yard.add_child(fig)
	var path := PeopleManifest.DEFAULT_PLAYER
	var height := PlayerController.HEIGHT
	if id != "":
		var m := PeopleManifest.open(PlayerCast.MANIFEST)
		path = m.model_path(id)
		height = PlayerCast.player_height(m.height(id))
	var error := await fig.load_model(path, height)
	check(error == "", "%s loads: %s" % [id, error])
	fig.set_meta(&"height", height)
	return fig


## How far the crown is above the head joint, standing (metres).
func _crown_offset(fig: HumanFigure) -> float:
	fig.set_seat(null)
	for i in 3:
		fig.advance(1.0 / 60.0, 0.0, true)
	return float(fig.get_meta(&"height")) - fig.poser.at(PoseRig.HEAD).y


## Closest point to `p` on triangle abc (Ericson 5.1.5).
static func _closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


## Every triangle drawn up close (the near model, its steering wheel or handlebar included; not
## the far LODs, not a parked two-wheeler's side stand), model frame, three points each.
static func _faces(m: VehicleModel) -> PackedVector3Array:
	var faces := PackedVector3Array()
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or String(mi.name) == "Stand":
			continue
		var far := false
		var up := mi.get_parent()
		while up != null and up != m:
			var s := String(up.name)
			if s.begins_with("Lod") and s != "Lod0":
				far = true
			up = up.get_parent()
		if far:
			continue
		var xf := m.relative(mi)
		var f := mi.mesh.get_faces()
		for i in f.size():
			faces.append(xf * f[i])
	return faces


static func _nearest(faces: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	var i := 0
	while i + 2 < faces.size():
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		i += 3
		if a.distance_squared_to(p) > 0.25 and b.distance_squared_to(p) > 0.25 and c.distance_squared_to(p) > 0.25:
			continue
		best = minf(best, _closest(p, a, b, c).distance_to(p))
	return best


## The nearest triangle hit from `from` along `dir` (a unit vector), metres, or -1.
static func _hit(faces: PackedVector3Array, from: Vector3, dir: Vector3) -> float:
	var best := -1.0
	var i := 0
	while i + 2 < faces.size():
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, faces[i], faces[i + 1], faces[i + 2])
		i += 3
		if hit == null:
			continue
		var d := ((hit as Vector3) - from).length()
		if best < 0.0 or d < best:
			best = d
	return best


## The seated audit of one variant on one figure: [head clearance m (INF: no roof to check), worst
## palm-to-mesh m, worst ankle miss m, hips over a surface m (-1: nothing under them)].
func _audit(fig: HumanFigure, crown_off: float, id: StringName) -> PackedFloat32Array:
	var variant := VehicleCatalog.variant(id)
	var t := variant.type
	var m := VehicleModel.build(t, variant)
	var seat := RidePoses.driver(t, PlayerRiderLink.HIP_HEIGHT)
	fig.set_seat(seat)
	for i in 2:
		fig.advance(1.0 / 60.0, 0.0, true)
	var r := fig.poser
	# Figure frame -> model frame: the hip joints on the driver's seat (`PlayerRiderLink.hold`).
	var off := t.driver - m.position - Vector3(0, PlayerRiderLink.HIP_HEIGHT, 0)
	var faces := _faces(m)
	var hips := off + r.at(PoseRig.HIPS)
	var head_clear := INF
	if not t.leans and t.kind != &"race":
		var head_up := (r.to_fig.basis * r.pose(PoseRig.HEAD).basis.y).normalized()
		var crown := off + r.at(PoseRig.HEAD) + head_up * crown_off
		for o: Vector3 in [Vector3.ZERO, Vector3(0, 0, -0.05), Vector3(0, 0, 0.05), Vector3(0.05, 0, 0), Vector3(-0.05, 0, 0)]:
			# From inside the skull straight up: the first triangle is the liner over the head (or a
			# roof the crown is already through, which counts against it).
			var from := Vector3(crown.x + o.x, crown.y - HEAD_INSIDE, crown.z + o.z)
			var d := _hit(faces, from, Vector3.UP)
			if d >= 0.0:
				head_clear = minf(head_clear, d - HEAD_INSIDE)
			else:
				head_clear = minf(head_clear, -1.0)
	var palm := 0.0
	var ankle := 0.0
	for side in 2:
		palm = maxf(palm, _nearest(faces, off + r.palm(side)))
		ankle = maxf(ankle, r.at(PoseRig.FOOT[side]).distance_to(seat.ankle_target(side)))
	var under := _hit(faces, hips, Vector3.DOWN)
	m.free()
	return PackedFloat32Array([head_clear, palm, ankle, under])


func test_every_driver_sits_with_the_head_under_the_roof_and_the_hands_on_the_grips() -> bool:
	var rows: Array[String] = []
	for who: String in ["", TALL]:
		var fig := await _load(who)
		if not fig.is_ready():
			return false
		var crown_off := _crown_offset(fig)
		var who_name := "hero" if who == "" else who
		for id in VehicleCatalog.variant_ids():
			var a := await _audit(fig, crown_off, id)
			var t := VehicleCatalog.variant(id).type
			rows.append("%s %s: head %s, palms %.1f cm, ankles %.1f cm, hips over seat %s" % [id, who_name, "-" if is_inf(a[0]) else "%+.1f cm" % (a[0] * 100.0), a[1] * 100.0, a[2] * 100.0, "none" if a[3] < 0.0 else "%.1f cm" % (a[3] * 100.0)])
			if KNOWN.has(id):
				var k: Vector2 = KNOWN[id]
				if not is_inf(a[0]) and not is_inf(k.x):
					assert_true(a[0] >= k.x, "%s (%s), %s: known defect got worse: the crown %.1f cm through the roof (was at most %.1f)" % [id, t.model, who_name, -a[0] * 100.0, -k.x * 100.0])
				assert_true(a[1] <= k.y, "%s (%s), %s: known defect got worse: a palm %.1f cm from the mesh" % [id, t.model, who_name, a[1] * 100.0])
				continue
			if not is_inf(a[0]):
				assert_true(a[0] >= HEAD_CLEAR, "%s (%s), %s: the crown %.1f cm %s the roof liner" % [id, t.model, who_name, absf(a[0]) * 100.0, "above" if a[0] < 0.0 else "under"])
			# Closed bodies have opaque glass: their palms are seen only in the driver's view, which
			# draws a wheel at the grips (`CockpitProp`) where the model has none. Open seats, a drawn
			# wheel or handlebar: the palm is on it.
			var seen := t.leans or t.open_seat or t.kind == &"auto" or t.kind == &"race" or t.pose.wheel_drawn
			if seen:
				assert_true(a[1] <= PALM_REACH, "%s (%s), %s: a palm %.1f cm from any drawn grip" % [id, t.model, who_name, a[1] * 100.0])
			# The hips on an open seat: the joint over the cushion, not in it or in the air.
			if t.leans or t.open_seat or t.kind == &"auto":
				assert_true(a[3] >= HIP_OVER.x and a[3] <= HIP_OVER.y, "%s (%s), %s: the hip joints %.1f cm over the seat" % [id, t.model, who_name, a[3] * 100.0])
			assert_true(a[2] <= ANKLE_MISS, "%s (%s), %s: an ankle %.1f cm short of its pedal, peg or floor" % [id, t.model, who_name, a[2] * 100.0])
		fig.queue_free()
		await wait_physics_frames(2)
	print("    seated drivers (head: crown to roof liner; palms: to the nearest drawn triangle):\n      %s" % "\n      ".join(rows))
	return true
