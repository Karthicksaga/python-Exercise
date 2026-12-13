extends RefCounted
## What `bake_site_pads.gd` writes; `tests/unit/test_site_pads.gd` holds the file to it.

## Open grounds with their own trees: nothing is cleared off them.
const OPEN: PackedStringArray = ["park", "zoo"]


static func collect() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for s in PlaceCatalog.load_files().sites:
		if not OPEN.has(s.kind.id):
			out.append(s.corners())
	for b in PetrolBunks.load_file().bunks:
		var h: Vector2 = PetrolBunks.HALF[b.size]
		out.append(PackedVector2Array([b.to_world(-h.x, -h.y), b.to_world(h.x, -h.y), b.to_world(h.x, h.y), b.to_world(-h.x, h.y)]))
	for p in StationLayout.platforms(RailNetwork.load_file()):
		if p.elevated():
			var st := StationLayout.mrts_stair(p)
			out.append(rect(p, minf(st.landing_from, minf(st.top_u, st.foot_u)), maxf(st.landing_to, maxf(st.top_u, st.foot_u)), st.w0, st.w1))
			continue
		var half := RailRules.PLATFORM_LENGTH / 2.0
		for end: float in [-1.0, 1.0]:
			out.append(rect(p, half * end, (half + 6.0) * end, minf(p.near, p.far), maxf(p.near, p.far)))
		if p.shares_fob:
			continue
		var u1 := p.fob_u + StationLayout.FOB_HALF_WIDTH
		var run := StationLayout.FOB_HEIGHT / StationLayout.STAIR_SLOPE
		if p.stair_from:
			out.append(rect(p, u1, u1 + run + 1.5, p.fob_from, p.fob_from + StationLayout.STAIR_WIDTH))
		if p.stair_to:
			out.append(rect(p, u1, u1 + run + 1.5, p.fob_to - StationLayout.STAIR_WIDTH, p.fob_to))
		if p.has_office:
			out.append(rect(p, p.office_u - StationLayout.OFFICE_HALF_LENGTH, p.office_u + StationLayout.OFFICE_HALF_LENGTH, p.office_w - StationLayout.OFFICE_HALF_DEPTH - 0.6, p.office_w + StationLayout.OFFICE_HALF_DEPTH + 0.6))
		# Where the deck comes down past the last track: the walkway over whatever stands below it.
		out.append(rect(p, p.fob_u - StationLayout.FOB_HALF_WIDTH, u1, p.fob_from, p.fob_to))
	for spec in LandmarkSpec.load_all():
		_landmark(spec, out)
	return out


## A landmark's solid boxes that stand on the ground: they reach further than the footprints its
## spec skips (two mapped buildings stood in Chennai Central's frontage).
static func _landmark(spec: LandmarkSpec, out: Array[PackedVector2Array]) -> void:
	var scene_res := ResourceLoader.load(spec.glb_path(), "PackedScene") as PackedScene
	if scene_res == null:
		return
	var root := scene_res.instantiate() as Node3D
	var found: Array[MeshInstance3D] = []
	LandmarkModels._collect(root, found)
	for mi in found:
		if not mi.name.begins_with("COL_"):
			continue
		var box := LandmarkModels._global_in(root, mi) * mi.mesh.get_aabb()
		if box.position.y > 4.0 or box.end.y < 0.75:
			continue
		var o := spec.origin + Vector2(box.position.x, box.position.z)
		var e := spec.origin + Vector2(box.end.x, box.end.z)
		out.append(PackedVector2Array([o, Vector2(e.x, o.y), e, Vector2(o.x, e.y)]))
	root.free()


static func rect(p: StationLayout.Platform, u0: float, u1: float, w0: float, w1: float) -> PackedVector2Array:
	return PackedVector2Array([p.world(u0, w0), p.world(u1, w0), p.world(u1, w1), p.world(u0, w1)])
