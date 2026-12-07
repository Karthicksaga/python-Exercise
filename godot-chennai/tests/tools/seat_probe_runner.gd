extends Node
## The work of `seat_probe.gd`. Not a test.

var only := PackedStringArray()


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	VehicleModel.split_headless = true
	for id in only:
		await _probe(StringName(id))
	get_tree().quit()


func _node(m: Node3D, n: String) -> String:
	var node := m.find_child(n, true, false) as Node3D
	if node == null:
		return "-"
	return str(VehicleModel._in(m, node))


func _probe(id: StringName) -> void:
	var variant := VehicleCatalog.variant(id)
	var t := variant.type
	var m := VehicleModel.build(t, variant)
	var tris := await CabinCut.body_triangles(m)
	var hip := t.driver - m.position
	print("== %s (%s) model.position %s, hip (model) %s, seat_drop %.3f, lean %.2f, roof %.3f" % [id, t.model, m.position, hip, t.pose.seat_drop, t.pose.lean, t.roof - m.position.y])
	print("   nodes: seat_driver %s grip_r %s grip_l %s grip_steer_r %s steering %s foot_r %s" % [_node(m, "seat_driver"), _node(m, "grip_r"), _node(m, "grip_l"), _node(m, "grip_steer_r"), _node(m, "steering"), _node(m, "foot_r")])
	print("   pose: hand %s foot %s hub %s -> right palm target %s, right ankle target %s" % [t.pose.hand, t.pose.foot, t.pose.hub, hip + t.pose.hand, hip + t.pose.foot])
	# The surfaces under x = hip.x along z (seat and floor tops): first hit down from 1.3 m over the hips.
	var row: Array[String] = []
	for k in range(-12, 13):
		var z := hip.z + k * 0.1
		var from := Vector3(hip.x, hip.y + 0.35, z)
		var d := CabinCut.first_hit(tris, from, Vector3.DOWN, 2.0)
		row.append("%.1f:%s" % [z, "-" if d < 0.0 else "%.2f" % (from.y - d)])
	print("   top surface under the hips' line (z:y): ", " ".join(row))
	# The roof over the hips' line: first hit up from the hips.
	row.clear()
	for k in range(-8, 9):
		var z := hip.z + k * 0.1
		var from := Vector3(hip.x, hip.y + 0.2, z)
		var d := CabinCut.first_hit(tris, from, Vector3.UP, 2.0)
		row.append("%.1f:%s" % [z, "-" if d < 0.0 else "%.2f" % (from.y + d)])
	print("   roof liner over the hips' line (z:y): ", " ".join(row))
	# The drawn surface nearest the right grip target and the outermost bar point near it.
	var grip := hip + t.pose.hand
	var best := INF
	var at := Vector3.ZERO
	var end_x := 0.0
	for tri in tris:
		for p: Vector3 in [tri.a, tri.b, tri.c]:
			if absf(p.y - grip.y) < 0.1 and absf(p.z - grip.z) < 0.15 and p.x > 0.0:
				end_x = maxf(end_x, p.x)
			var d := p.distance_to(grip)
			if d < best:
				best = d
				at = p
	print("   nearest drawn vertex to the right grip %s: %s (%.1f cm); bar end x near it %.3f" % [grip, at, best * 100.0, end_x])
	# Where the drawn bar is: vertices in a box ahead of the hips at grip height, by x band.
	var bands: Dictionary[int, Vector3] = {}
	var counts: Dictionary[int, int] = {}
	for tri in tris:
		for p: Vector3 in [tri.a, tri.b, tri.c]:
			if p.z < hip.z - 0.9 or p.z > hip.z - 0.15 or p.y < hip.y - 0.1 or p.y > hip.y + 0.6:
				continue
			var b := int(floor(p.x / 0.05))
			bands[b] = bands.get(b, Vector3.ZERO) + p
			counts[b] = counts.get(b, 0) + 1
	var keys := bands.keys()
	keys.sort()
	var out: Array[String] = []
	for b: int in keys:
		if b * 0.05 > -0.05:
			var c: Vector3 = bands[b] / float(counts[b])
			out.append("x%.2f n%d (%.2f,%.2f)" % [b * 0.05, counts[b], c.y, c.z])
	print("   vertices ahead of the hips by x band (mean y,z): ", " ".join(out))
	# The bar ends: the outermost vertices each side ahead of the hips and above the seat.
	for sgn: float in [1.0, -1.0]:
		var pts: Array[Vector3] = []
		for tri in tris:
			for p: Vector3 in [tri.a, tri.b, tri.c]:
				if p.x * sgn > 0.08 and p.y > hip.y + 0.05 and p.y < hip.y + 0.55 and p.z < hip.z - 0.1 and p.z > hip.z - 1.0:
					pts.append(p)
		pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * sgn > b.x * sgn)
		var top: Array[String] = []
		for i in mini(pts.size(), 40):
			if i % 2 == 0:
				top.append("(%.3f,%.3f,%.3f)" % [pts[i].x, pts[i].y, pts[i].z])
		print("   outermost %s: %s" % ["right" if sgn > 0.0 else "left", " ".join(top)])
		# Slices by |x| (2 cm): the y and z range of the vertices there.
		var sl: Array[String] = []
		for k in range(4, 24):
			var lo := k * 0.02
			var ymin := INF
			var ymax := -INF
			var zmin := INF
			var zmax := -INF
			var n := 0
			for p in pts:
				if absf(p.x) >= lo and absf(p.x) < lo + 0.02:
					ymin = minf(ymin, p.y)
					ymax = maxf(ymax, p.y)
					zmin = minf(zmin, p.z)
					zmax = maxf(zmax, p.z)
					n += 1
			if n > 0:
				sl.append("|x|%.2f n%d y%.2f..%.2f z%.2f..%.2f" % [lo, n, ymin, ymax, zmin, zmax])
		print("   slices %s: %s" % ["right" if sgn > 0.0 else "left", "; ".join(sl)])
	m.free()
