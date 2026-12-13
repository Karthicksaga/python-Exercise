class_name MeshHoles
extends RefCounted
## Holes in a person's mesh: places round the arms, legs, trunk and neck where one looks into the body, or
## through it, because no skin or cloth faces outwards there (a sleeve that stops short of the arm's
## skin, a hem above the ankle's). From inside each limb, at the standing rest, rays go out all round.

const STATIONS := 14
const AROUND := 10
## Limbs as bone to bone, with the part of the way looked at and how far out the surface may be.
const LIMBS: Array[Array] = [
	["LeftArm", "LeftForeArm", 0.35, 1.0, 0.16], ["LeftForeArm", "LeftHand", 0.0, 0.95, 0.14],
	["RightArm", "RightForeArm", 0.35, 1.0, 0.16], ["RightForeArm", "RightHand", 0.0, 0.95, 0.14],
	["LeftUpLeg", "LeftLeg", 0.35, 1.0, 0.45], ["LeftLeg", "LeftFoot", 0.0, 0.95, 0.45],
	["RightUpLeg", "RightLeg", 0.35, 1.0, 0.45], ["RightLeg", "RightFoot", 0.0, 0.95, 0.45],
	["Hips", "Spine2", 0.0, 1.0, 0.45], ["Neck", "Head", 0.1, 0.9, 0.3],
]


## {"holes": share of the rays that find no surface, "where": the worst limb and its share}.
static func measure(person: Node3D, skeleton: Skeleton3D, far: bool) -> Dictionary:
	var meshes: Array[TriangleMesh] = []
	for n in person.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if String(mi.name).ends_with("_LOD1") == far and mi.skin != null:
			meshes.append(mi.mesh.generate_triangle_mesh())
	if meshes.is_empty():
		return {"holes": 0.0, "worst": 0.0, "where": "", "spots": ""}
	var at := {}
	for b in skeleton.get_bone_count():
		at[BoneNames.plain(skeleton.get_bone_name(b))] = skeleton.get_bone_global_rest(b).origin
	var missed := 0
	var total := 0
	var worst := 0.0
	var where := ""
	var spots := PackedStringArray()
	for limb in LIMBS:
		var a: Vector3 = at[limb[0]]
		var b: Vector3 = at[limb[1]]
		var along := (b - a).normalized()
		var side := along.cross(Vector3.BACK if absf(along.z) < 0.8 else Vector3.UP).normalized()
		var other := along.cross(side)
		var here := 0
		for s in STATIONS:
			var p := a.lerp(b, lerpf(float(limb[2]), float(limb[3]), float(s) / (STATIONS - 1)))
			for k in AROUND:
				var d := side * cos(TAU * k / AROUND) + other * sin(TAU * k / AROUND)
				total += 1
				if not _faced(meshes, p, d, float(limb[4])):
					missed += 1
					here += 1
		var share := float(here) / (STATIONS * AROUND)
		if share > 0.0:
			spots.append("%s %.0f%%" % [limb[0], share * 100.0])
		if share > worst:
			worst = share
			where = String(limb[0])
	return {"holes": float(missed) / total, "worst": worst, "where": where, "spots": ", ".join(spots)}


## A surface that faces outwards on the way from `p` along `d` (what one sees looking in from there).
static func _faced(meshes: Array[TriangleMesh], p: Vector3, d: Vector3, reach: float) -> bool:
	for m in meshes:
		# From outside inwards: the first surface met must show its front.
		var from := p + d * reach
		var left := reach
		for step in 6:
			var hit := m.intersect_ray(from, -d)
			if hit.is_empty():
				break
			var at: Vector3 = hit["position"]
			var gone := from.distance_to(at)
			if gone > left:
				break
			var normal: Vector3 = hit["normal"]
			if normal.dot(d) > 0.0:
				return true
			from = at - d * 0.0005
			left -= gone + 0.0005
	return false
