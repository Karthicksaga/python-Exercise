class_name WeaponModels
extends RefCounted
## Low-poly weapons in a figure's right hand (port of `packages/player/src/weaponModels.ts`,
## decision G-433): the cricket bat and a stick for fights, the street props of G-1600 (a
## coconut-leaf broom, a ladle, a frying pan, a chappal, an umbrella, a badminton racket, a plastic
## stool, a steel tiffin carrier, a dried fish, a banana stem: blunt, nothing sharp; the bottle of
## G-433 was retired because a bottle in a fight reads as broken glass), and the pistol, pump
## shotgun and compact SMG the Three.js game also had. Each is a few boxes or prisms built by
## script into one mesh coloured from the shared palette texture (`LowPoly`), so a held weapon
## is one draw call, every figure shares the same meshes and the one material, and there is
## nothing to download. A single-box silhouette takes over beyond `LOD_DISTANCE` metres.
##
## Mesh space: the grip is at the origin, the barrel or blade along +Z, up is +Y; sizes are
## estimates of the real objects, metres. `attach` mounts it on the right hand bone (a
## `BoneAttachment3D`) turned to the hand's own axes: a club lies across the palm with its blade
## beyond the thumb side, a gun's barrel runs along the fingers with the sights towards the thumb.
## Only the right hand holds (as in the Three.js game).

## Clubs and props (code-built), then every gun of the catalog (`Weapons.guns()`, 13 Dec 2026).
const MELEE_IDS: Array[StringName] = [&"bat", &"stick",
	&"broom", &"ladle", &"pan", &"chappal", &"umbrella", &"racket", &"stool", &"tiffin", &"dried_fish", &"banana_stem",
	&"coconut", &"mop", &"cooker_pot", &"pillow", &"bucket", &"chapati_pin"]
static var GUNS: Array[StringName] = _gun_ids()
static var IDS: Array[StringName] = _all_ids()
## How each club or prop is carried when only held (`AimPose`, G-1600): &"shoulder" resting on the
## right shoulder (long things), &"low" hanging from the right hand by the hip (a pan by its handle,
## a stool by a leg, a tiffin by its carrier). Guns are not listed (they have their own holds).
const HOLD: Dictionary[StringName, StringName] = {
	&"bat": &"shoulder", &"stick": &"shoulder", &"broom": &"shoulder", &"umbrella": &"shoulder",
	&"racket": &"shoulder", &"banana_stem": &"shoulder", &"mop": &"shoulder", &"pillow": &"shoulder",
	&"ladle": &"low", &"pan": &"low", &"chappal": &"low", &"stool": &"low", &"tiffin": &"low",
	&"dried_fish": &"low", &"coconut": &"low", &"cooker_pot": &"low", &"bucket": &"low", &"chapati_pin": &"low",
}
## Beyond this distance (metres) the one-box silhouette is drawn.
const LOD_DISTANCE := 25.0
## Name of the attachment node under the skeleton.
const NODE_NAME := "HeldWeapon"
## The end of each gun's barrel in mesh space (G-1031; `GunStats.muzzle`): where a shot leaves, its
## flash shows and its tracer starts.
static var MUZZLE: Dictionary[StringName, Vector3] = _points(true)
## Where the left palm holds each two-handed gun, mesh space (`GunStats.foregrip`; zero: none).
static var FOREGRIP: Dictionary[StringName, Vector3] = _points(false)

static var _near: Dictionary[StringName, ArrayMesh] = {}
static var _far: Dictionary[StringName, ArrayMesh] = {}
static var _extent: Dictionary[StringName, Vector3] = {}


static func _gun_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in Weapons.guns():
		out.append(StringName(id))
	return out


static func _all_ids() -> Array[StringName]:
	var out: Array[StringName] = MELEE_IDS.duplicate()
	out.append_array(_gun_ids())
	return out


static func _points(muzzles: bool) -> Dictionary[StringName, Vector3]:
	var out: Dictionary[StringName, Vector3] = {}
	for id in Weapons.guns():
		var g := Weapons.stats(id)
		out[StringName(id)] = g.muzzle if muzzles else g.foregrip
	return out


## The left palm's place on gun `id` in scene space while held by `figure` (INF: none).
static func foregrip(figure: CombatFigure) -> Vector3:
	if figure == null or figure.held_node == null or figure.poser == null:
		return Vector3.INF
	var f: Vector3 = FOREGRIP.get(figure.held_id, Vector3.ZERO)
	if f == Vector3.ZERO:
		return Vector3.INF
	return grip_global(figure) * f


static func is_weapon(id: StringName) -> bool:
	return IDS.has(id)


static func is_gun(id: StringName) -> bool:
	return GUNS.has(id)


## How a club or prop is held (`HOLD`), &"" for a gun or nothing.
static func hold_kind(id: StringName) -> StringName:
	return HOLD[id] if HOLD.has(id) else &""


## The full mesh of a weapon (built once, shared).
static func mesh(id: StringName) -> ArrayMesh:
	if not _near.has(id):
		_build(id)
	return _near[id]


## Triangles in a held weapon's near mesh (for the draw-cost budget).
static func triangles(id: StringName) -> int:
	var m := mesh(id)
	var n := 0
	for surf in m.get_surface_count():
		var arrays := m.surface_get_arrays(surf)
		var idx := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		n += idx.size() / 3 if idx.size() > 0 else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


static func _build(id: StringName) -> void:
	var from_file := _model_mesh(id)
	if from_file != null:
		_near[id] = from_file
		var fbox := from_file.get_aabb()
		_extent[id] = fbox.size
		var ffar := LowPoly.Builder.new()
		ffar.add_box(maxf(0.03, fbox.size.x), maxf(0.03, fbox.size.y), fbox.size.z, fbox.get_center().x, fbox.get_center().y, fbox.get_center().z, LowPoly.DARK)
		_far[id] = ffar.build()
		return
	var b := LowPoly.Builder.new()
	match id:
		&"bat":
			# A taped handle, the shoulder, then the flat willow blade with its raised spine.
			b.add_box(0.034, 0.034, 0.30, 0, 0, 0.08, LowPoly.TAPE_RED)
			b.add_box(0.034, 0.034, 0.05, 0, 0, -0.095, LowPoly.DARK)
			b.add_box(0.064, 0.038, 0.12, 0, 0, 0.27, LowPoly.WILLOW)
			b.add_box(0.108, 0.036, 0.50, 0, 0, 0.58, LowPoly.WILLOW)
			b.add_box(0.050, 0.060, 0.38, 0, -0.012, 0.56, LowPoly.WOOD)
		&"stick":
			# A plain wooden staff with a darker grip wrap.
			b.add_prism(0.016, 0.014, -0.10, 0.90, 0, 0, 6, LowPoly.STICK)
			b.add_prism(0.019, 0.019, -0.08, 0.14, 0, 0, 6, LowPoly.DARK_WOOD)
		&"broom":
			# A coconut-leaf broom (thudappam): the midribs tied into a grip, a cord, then splaying out.
			b.add_prism(0.026, 0.03, -0.08, 0.34, 0, 0, 7, LowPoly.WILLOW)
			b.add_prism(0.033, 0.033, 0.27, 0.31, 0, 0, 7, LowPoly.DARK_WOOD)
			b.add_prism(0.03, 0.12, 0.34, 0.98, 0, 0, 9, LowPoly.WILLOW)
			b.add_prism(0.02, 0.07, 0.4, 1.0, 0, 0.02, 6, LowPoly.CARDBOARD)
		&"ladle":
			# A steel ladle (karandi): wooden grip, steel shaft, a round-edged bowl.
			b.add_prism(0.015, 0.014, -0.08, 0.15, 0, 0, 6, LowPoly.DARK_WOOD)
			b.add_prism(0.008, 0.008, 0.15, 0.31, 0, 0, 6, LowPoly.STEEL)
			_y_prism(b, 0.03, 0.048, -0.06, -0.012, 0.0, 0.355, 8, LowPoly.STEEL)
		&"pan":
			# A black iron frying pan held by its wooden handle.
			b.add_prism(0.017, 0.015, -0.1, 0.17, 0, 0, 6, LowPoly.DARK_WOOD)
			b.add_box(0.03, 0.02, 0.07, 0, 0, 0.19, LowPoly.METAL)
			_y_prism(b, 0.11, 0.135, -0.03, 0.02, 0.0, 0.355, 12, LowPoly.METAL)
			_y_prism(b, 0.105, 0.105, 0.0, 0.003, 0.0, 0.355, 12, LowPoly.GREY)
		&"chappal":
			# A rubber chappal held by the heel: the sole and its V strap.
			b.add_box(0.095, 0.02, 0.26, 0, 0, 0.11, LowPoly.TAPE)
			b.add_box(0.098, 0.006, 0.262, 0, -0.012, 0.11, LowPoly.GREY)
			b.add_box(0.085, 0.022, 0.014, 0, 0.02, 0.1, LowPoly.TAPE_RED)
			b.add_box(0.012, 0.02, 0.09, 0, 0.02, 0.16, LowPoly.TAPE_RED)
		&"umbrella":
			# A long black umbrella, folded: crook handle, shaft, the furled canopy, a flat capped tip.
			b.add_box(0.03, 0.03, 0.14, 0, 0, 0.0, LowPoly.DARK_WOOD)
			b.add_box(0.03, 0.09, 0.03, 0, -0.04, -0.08, LowPoly.DARK_WOOD)
			b.add_prism(0.008, 0.008, 0.07, 0.2, 0, 0, 6, LowPoly.STEEL)
			b.add_prism(0.04, 0.014, 0.2, 0.84, 0, 0, 8, LowPoly.METAL)
			b.add_prism(0.016, 0.016, 0.84, 0.89, 0, 0, 6, LowPoly.GREY)
		&"racket":
			# A badminton racket (about 0.67 m): taped grip, thin shaft, an oval frame round its strings.
			b.add_prism(0.015, 0.013, -0.1, 0.18, 0, 0, 6, LowPoly.TAPE_RED)
			b.add_prism(0.005, 0.005, 0.18, 0.35, 0, 0, 5, LowPoly.STEEL)
			b.add_box(0.012, 0.012, 0.2, -0.1, 0, 0.465, LowPoly.LABEL)
			b.add_box(0.012, 0.012, 0.2, 0.1, 0, 0.465, LowPoly.LABEL)
			b.add_box(0.15, 0.012, 0.012, 0, 0, 0.35, LowPoly.LABEL)
			b.add_box(0.15, 0.012, 0.012, 0, 0, 0.58, LowPoly.LABEL)
			b.add_box(0.06, 0.012, 0.03, -0.075, 0, 0.365, LowPoly.LABEL)
			b.add_box(0.06, 0.012, 0.03, 0.075, 0, 0.365, LowPoly.LABEL)
			b.add_box(0.06, 0.012, 0.03, -0.075, 0, 0.565, LowPoly.LABEL)
			b.add_box(0.06, 0.012, 0.03, 0.075, 0, 0.565, LowPoly.LABEL)
			b.add_box(0.19, 0.003, 0.22, 0, 0, 0.465, LowPoly.PAPER)
		&"stool":
			# A red plastic stool held by one leg: four legs to the round seat.
			for leg: Vector2 in [Vector2(0, 0), Vector2(0.21, 0), Vector2(0, 0.21), Vector2(0.21, 0.21)]:
				b.add_box(0.032, 0.032, 0.4, leg.x, leg.y, 0.2, LowPoly.LABEL)
			b.add_prism(0.175, 0.175, 0.4, 0.43, 0.105, 0.105, 12, LowPoly.LABEL)
			b.add_prism(0.12, 0.12, 0.3, 0.32, 0.105, 0.105, 8, LowPoly.LABEL)
		&"tiffin":
			# A steel tiffin carrier: three tiers stacked in the frame, carried by its handle.
			b.add_box(0.18, 0.016, 0.016, 0, 0, 0.0, LowPoly.STEEL)
			for side: float in [-0.082, 0.082]:
				b.add_box(0.012, 0.014, 0.34, side, 0, 0.17, LowPoly.GREY)
			# Three eight-sided tiers with a gap between (the budget is 160 triangles).
			for tier in 3:
				var z0 := 0.04 + tier * 0.1
				b.add_prism(0.074, 0.074, z0, z0 + 0.092, 0, 0, 8, LowPoly.STEEL)
		&"dried_fish":
			# A big dried fish held by the tail: tail fin, the flat body widening to the head.
			b.add_box(0.008, 0.07, 0.05, 0, 0, -0.02, LowPoly.CARDBOARD)
			b.add_box(0.018, 0.04, 0.08, 0, 0, 0.04, LowPoly.TAPE)
			b.add_box(0.024, 0.08, 0.13, 0, 0, 0.14, LowPoly.TAPE)
			b.add_box(0.028, 0.11, 0.15, 0, 0, 0.28, LowPoly.CARDBOARD)
			b.add_box(0.026, 0.09, 0.09, 0, 0, 0.4, LowPoly.TAPE)
			b.add_box(0.03, 0.012, 0.012, 0, 0.02, 0.42, LowPoly.METAL)
		&"banana_stem":
			# A thick banana stem (vaazhai thandu), cut flat at both ends.
			b.add_prism(0.06, 0.058, -0.05, 0.74, 0, 0, 10, LowPoly.GLASS)
			b.add_prism(0.056, 0.056, 0.74, 0.75, 0, 0, 10, LowPoly.PAPER)
			b.add_prism(0.056, 0.056, -0.06, -0.05, 0, 0, 10, LowPoly.PAPER)
		&"coconut":
			# Whole tender coconut (elaneer): green tapered ovoid + calyx cap, seated on the palm.
			b.add_prism(0.08, 0.09, -0.02, 0.19, 0, 0.065, 8, LowPoly.GLASS)
			b.add_box(0.04, 0.04, 0.03, 0, 0.065, 0.205, LowPoly.DARK_WOOD)
		&"mop":
			# Sticky wet street mop: long pole, red clip collar, thick cotton mop strings.
			b.add_prism(0.015, 0.015, -0.10, 0.80, 0, 0, 6, LowPoly.STICK)
			b.add_box(0.08, 0.035, 0.05, 0, 0, 0.82, LowPoly.LABEL)
			b.add_box(0.18, 0.055, 0.14, 0, 0, 0.90, LowPoly.PAPER)
			b.add_box(0.22, 0.04, 0.10, 0, 0.01, 0.96, LowPoly.TAPE)
		&"cooker_pot":
			# Big steel pressure pot held by its bakelite handle, pot body outward from palm.
			b.add_box(0.032, 0.024, 0.18, 0, 0, 0.06, LowPoly.DARK)
			_y_prism(b, 0.13, 0.135, -0.01, 0.17, 0.0, 0.30, 10, LowPoly.STEEL)
			b.add_box(0.05, 0.04, 0.05, 0, 0.19, 0.30, LowPoly.DARK)
		&"pillow":
			# Soft yellow bolster pillow held by its tied red neck, bolster resting clear over the arm.
			b.add_prism(0.115, 0.115, 0.05, 0.58, 0, 0.065, 10, LowPoly.CLOTH_YELLOW)
			b.add_prism(0.035, 0.07, -0.04, 0.05, 0, 0.01, 6, LowPoly.TAPE_RED)
			b.add_prism(0.095, 0.035, 0.58, 0.64, 0, 0.065, 6, LowPoly.TAPE_RED)
		&"bucket":
			# Plastic bucket hanging vertically below its wire bail grip.
			b.add_box(0.18, 0.016, 0.016, 0, 0, 0.0, LowPoly.STEEL)
			for side: float in [-0.084, 0.084]:
				b.add_box(0.012, 0.012, 0.08, side, 0.01, 0.04, LowPoly.STEEL)
			b.add_prism(0.145, 0.105, 0.07, 0.35, 0, 0.03, 10, LowPoly.LABEL)
		&"chapati_pin":
			# Wooden rolling pin: thick rolling barrel between two tapered handles.
			b.add_prism(0.016, 0.014, -0.06, 0.06, 0, 0, 6, LowPoly.WOOD)
			b.add_prism(0.030, 0.030, 0.06, 0.32, 0, 0, 8, LowPoly.WILLOW)
			b.add_prism(0.014, 0.016, 0.32, 0.42, 0, 0, 6, LowPoly.WOOD)
		&"pistol":
			b.add_box(0.034, 0.045, 0.19, 0, 0.045, 0.06, LowPoly.METAL)
			b.add_box(0.03, 0.10, 0.045, 0, -0.005, 0.0, LowPoly.DARK)
		&"revolver":
			b.add_box(0.03, 0.105, 0.042, 0, -0.005, 0.0, LowPoly.DARK_WOOD)
			b.add_prism(0.026, 0.026, 0.01, 0.08, 0, 0.048, 8, LowPoly.STEEL)
			b.add_box(0.024, 0.034, 0.23, 0, 0.052, 0.125, LowPoly.STEEL)
		&"shotgun":
			b.add_box(0.03, 0.03, 0.62, 0, 0.055, 0.30, LowPoly.METAL)
			b.add_box(0.026, 0.024, 0.48, 0, 0.022, 0.26, LowPoly.DARK)
			b.add_box(0.045, 0.045, 0.16, 0, 0.022, 0.38, LowPoly.WOOD)
			b.add_box(0.045, 0.07, 0.14, 0, 0.03, 0.02, LowPoly.METAL)
			b.add_box(0.04, 0.09, 0.30, 0, -0.005, -0.17, LowPoly.WOOD)
		&"coach_gun":
			b.add_box(0.026, 0.028, 0.56, -0.016, 0.055, 0.28, LowPoly.DARK)
			b.add_box(0.026, 0.028, 0.56, 0.016, 0.055, 0.28, LowPoly.DARK)
			b.add_box(0.054, 0.036, 0.20, 0, 0.025, 0.22, LowPoly.WOOD)
			b.add_box(0.052, 0.065, 0.12, 0, 0.028, 0.02, LowPoly.METAL)
			b.add_box(0.042, 0.09, 0.28, 0, -0.005, -0.16, LowPoly.WOOD)
		&"smg":
			b.add_box(0.045, 0.07, 0.26, 0, 0.05, 0.08, LowPoly.METAL)
			b.add_box(0.02, 0.02, 0.09, 0, 0.065, 0.25, LowPoly.DARK)
			b.add_box(0.03, 0.15, 0.04, 0, -0.04, 0.0, LowPoly.DARK)
		&"country_pistol":
			# A back-street single shot: a plain steel tube on a rough block, a wooden grip, wire guard.
			b.add_prism(0.011, 0.011, 0.02, 0.205, 0, 0.046, 8, LowPoly.STEEL)
			b.add_box(0.03, 0.042, 0.075, 0, 0.04, 0.02, LowPoly.METAL)
			b.add_box(0.032, 0.105, 0.046, 0, -0.012, -0.01, LowPoly.WOOD)
			b.add_box(0.006, 0.03, 0.045, 0, -0.005, 0.045, LowPoly.DARK)
		&"service_rifle":
			# Assault-style service rifle: receiver, curved magazine, handguard, barrel, fixed stock.
			b.add_box(0.04, 0.07, 0.30, 0, 0.045, 0.1, LowPoly.DARK)
			b.add_box(0.05, 0.055, 0.22, 0, 0.05, 0.36, LowPoly.WOOD)
			b.add_prism(0.011, 0.011, 0.25, 0.74, 0, 0.055, 8, LowPoly.METAL)
			b.add_box(0.012, 0.05, 0.02, 0, 0.1, 0.5, LowPoly.METAL)
			b.add_box(0.03, 0.15, 0.05, 0, -0.06, 0.16, LowPoly.DARK)
			b.add_box(0.03, 0.10, 0.04, 0, -0.04, 0.0, LowPoly.DARK)
			b.add_box(0.04, 0.09, 0.26, 0, 0.0, -0.17, LowPoly.WOOD)
		&"hunting_rifle":
			# Bolt-action rifle: one long wooden stock, the barrel, the bolt handle and a scope.
			b.add_box(0.045, 0.05, 0.40, 0, 0.03, 0.30, LowPoly.WOOD)
			b.add_prism(0.01, 0.009, 0.1, 0.88, 0, 0.06, 8, LowPoly.METAL)
			b.add_box(0.035, 0.04, 0.18, 0, 0.055, 0.03, LowPoly.METAL)
			b.add_box(0.05, 0.012, 0.012, 0.03, 0.06, 0.0, LowPoly.STEEL)
			b.add_prism(0.018, 0.018, -0.05, 0.25, 0, 0.11, 8, LowPoly.DARK)
			b.add_box(0.03, 0.09, 0.05, 0, -0.03, -0.02, LowPoly.WOOD)
			b.add_box(0.042, 0.11, 0.30, 0, 0.0, -0.2, LowPoly.WOOD)
		&"carbine":
			b.add_box(0.036, 0.068, 0.26, 0, 0.045, 0.08, LowPoly.DARK)
			b.add_box(0.024, 0.024, 0.44, 0, 0.055, 0.42, LowPoly.METAL)
			b.add_box(0.042, 0.042, 0.18, 0, 0.04, 0.31, LowPoly.DARK)
			b.add_box(0.028, 0.15, 0.048, 0, -0.05, 0.12, LowPoly.DARK)
			b.add_box(0.038, 0.08, 0.28, 0, -0.002, -0.15, LowPoly.METAL)
		_:
			b.add_box(0.03, 0.1, 0.2, 0, 0, 0.05, LowPoly.DARK)
	_near[id] = b.build()
	var box := _near[id].get_aabb()
	_extent[id] = box.size
	var far := LowPoly.Builder.new()
	far.add_box(maxf(0.03, box.size.x), maxf(0.03, box.size.y), box.size.z, box.get_center().x, box.get_center().y, box.get_center().z, LowPoly.DARK)
	_far[id] = far.build()


## The mesh of a gun's model file (`GunStats.model`, a GLB built in Blender with the grip at the
## origin, the barrel along +Z), merged into one mesh; null when it has none or it did not load.
static func _model_mesh(id: StringName) -> ArrayMesh:
	var g := Weapons.stats(str(id))
	if g == null or g.model == "" or not ResourceLoader.exists(g.model):
		return null
	var scene := load(g.model) as PackedScene
	if scene == null:
		return null
	var root := scene.instantiate()
	var st := SurfaceTool.new()
	var out := ArrayMesh.new()
	for mi: MeshInstance3D in _mesh_nodes(root):
		var xf := _to_root(mi, root)
		for surf in mi.mesh.get_surface_count():
			st.clear()
			st.create_from(mi.mesh, surf)
			var part := st.commit()
			st.clear()
			st.append_from(part, 0, xf)
			st.set_material(mi.get_active_material(surf))
			st.commit(out)
	root.free()
	return out if out.get_surface_count() > 0 else null


static func _mesh_nodes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_mesh_nodes(c))
	return out


static func _to_root(n: Node3D, root: Node) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## A round piece whose axis is the mesh's Y (a pan, a ladle's bowl): radius `r0` at `y0` to `r1` at
## `y1`, centred on (x, z). `add_prism` turned a quarter round about X (a mirror of its axes, so
## each face is wound the other way round to keep it facing out).
static func _y_prism(b: LowPoly.Builder, r0: float, r1: float, y0: float, y1: float, x: float, z: float, sides: int, colour: int) -> void:
	var o := Vector3(x, 0.0, z)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var n := ((d0 + d1) * 0.5).normalized()
		b._quad(o + d1 * r0 + Vector3(0, y0, 0), o + d0 * r0 + Vector3(0, y0, 0), o + d0 * r1 + Vector3(0, y1, 0), o + d1 * r1 + Vector3(0, y1, 0), n, colour)
		for cap: Array in [[y0, r0, Vector3.DOWN, false], [y1, r1, Vector3.UP, true]]:
			var y: float = cap[0]
			var r: float = cap[1]
			var top: bool = cap[3]
			var base := b.verts.size()
			var tri := PackedVector3Array([o + Vector3(0, y, 0), o + d1 * r + Vector3(0, y, 0), o + d0 * r + Vector3(0, y, 0)])
			if not top:
				tri = PackedVector3Array([o + Vector3(0, y, 0), o + d0 * r + Vector3(0, y, 0), o + d1 * r + Vector3(0, y, 0)])
			for v in tri:
				b.verts.append(v)
				b.normals.append(cap[2] as Vector3)
				b.uvs.append(b._uv(colour))
			b.indices.append_array([base, base + 2, base + 1])


## The weapon held now, &"" when none.
static func held(figure: CombatFigure) -> StringName:
	return figure.held_id if figure.held_node != null else &""


## Puts `weapon_id` in the figure's right hand, replacing what it held. Unknown ids (&"fists")
## leave the hand empty.
static func attach(figure: CombatFigure, weapon_id: StringName) -> void:
	detach(figure)
	if not is_weapon(weapon_id) or figure.poser == null:
		return
	var r := figure.poser
	var near := mesh(weapon_id)
	var att := BoneAttachment3D.new()
	att.name = NODE_NAME
	att.bone_name = r.skeleton.get_bone_name(r.index[PoseRig.HAND[1]])
	r.skeleton.add_child(att)
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.transform = grip_transform(r, weapon_id)
	att.add_child(grip)
	var near_view := MeshInstance3D.new()
	near_view.name = "Near"
	near_view.mesh = near
	near_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_view.visibility_range_end = LOD_DISTANCE
	grip.add_child(near_view)
	var far_view := MeshInstance3D.new()
	far_view.name = "Far"
	far_view.mesh = _far[weapon_id]
	far_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_view.visibility_range_begin = LOD_DISTANCE
	grip.add_child(far_view)
	figure.held_id = weapon_id
	figure.held_node = att
	refresh_holsters(figure)


## The held weapon's grip in scene space, read from the hand bone's pose now (not the attachment
## node, which follows the skeleton only when it next updates). Identity origin at the figure when
## nothing is held.
static func grip_global(figure: CombatFigure) -> Transform3D:
	if figure == null or figure.poser == null or figure.held_node == null:
		return figure.global_transform if figure != null else Transform3D.IDENTITY
	var r := figure.poser
	var grip := figure.held_node.get_node_or_null(^"Grip") as Node3D
	var local := grip.transform if grip != null else grip_transform(r, figure.held_id)
	return r.skeleton.global_transform * r.skeleton.get_bone_global_pose(r.index[PoseRig.HAND[1]]) * local


## Where a shot from the gun in `figure`'s hand leaves (scene space); INF when no gun is held.
static func muzzle(figure: CombatFigure) -> Vector3:
	if figure == null or not MUZZLE.has(figure.held_id) or figure.held_node == null or figure.poser == null:
		return Vector3.INF
	return grip_global(figure) * MUZZLE[figure.held_id]


## The way the held gun's barrel points (scene, unit); zero when no gun is held.
static func barrel(figure: CombatFigure) -> Vector3:
	if figure == null or not MUZZLE.has(figure.held_id) or figure.held_node == null or figure.poser == null:
		return Vector3.ZERO
	return grip_global(figure).basis.z.normalized()


## Takes the weapon out of the hand.
static func detach(figure: CombatFigure) -> void:
	if figure.held_node != null:
		if is_instance_valid(figure.held_node):
			var parent := figure.held_node.get_parent()
			if parent != null:
				parent.remove_child(figure.held_node)
			figure.held_node.queue_free()
		figure.held_node = null
	figure.held_id = &""
	refresh_holsters(figure)


## The weapon's place in the hand bone's own frame (skeleton units): a club's axis along the
## thumb side with its flat back to the back of the hand, a gun's barrel along the fingers.
static func grip_transform(r: PoseRig, id: StringName) -> Transform3D:
	var ax := HandReach.axes(r, 1)
	var finger := ax[0]
	var thumb := ax[1]
	var palm := ax[2]
	var z: Vector3
	var y: Vector3
	if is_gun(id):
		z = finger
		y = thumb
	else:
		z = thumb
		y = -palm
	y = (y - z * y.dot(z)).normalized()
	var x := y.cross(z).normalized()
	# The mesh is in metres, the skeleton may not be.
	var s := maxf(0.0001, r.to_fig.basis.get_scale().x)
	var basis := Basis(x, y, z).scaled(Vector3.ONE / s)
	return Transform3D(basis, ax[3] + palm * (0.012 / s))


# --- Holsters (13 Dec 2026, GTA-style carrying) ---------------------------------------------------

## Names of the holster nodes under the skeleton, by place.
const HOLSTER_NODES: Dictionary[StringName, String] = {&"hip": "HolsterHip", &"back": "HolsterBack"}
## Seconds the hand takes to put a gun back (`AimPose.DRAW_TIME`) before it leaves the hand.
const STOW_TIME := 0.3


## Puts the weapon in hand away: a gun goes back along the draw's path (`AimPose` sees the
## `stowing` mark) and leaves the hand after STOW_TIME, then its holster copy shows; anything else,
## or a figure out of the tree, at once.
static func stow(figure: CombatFigure) -> void:
	if figure == null or figure.held_node == null:
		return
	var node := figure.held_node
	if not is_gun(figure.held_id) or not figure.is_inside_tree() or not node.is_inside_tree():
		detach(figure)
		refresh_holsters(figure)
		return
	if node.has_meta(&"stowing"):
		return
	node.set_meta(&"stowing", true)
	var t := node.create_tween()
	t.tween_interval(STOW_TIME)
	t.tween_callback(func() -> void:
		if is_instance_valid(figure) and figure.held_node == node:
			detach(figure)
			refresh_holsters(figure))


## The gun carried at `place` (&"hip" or &"back") on `figure`, &"" for none: shown there while it
## is not the one in the hand.
static func set_holstered(figure: CombatFigure, place: StringName, id: StringName) -> void:
	if figure == null or figure.poser == null or not HOLSTER_NODES.has(place):
		return
	var r := figure.poser
	var name := HOLSTER_NODES[place]
	var att := r.skeleton.get_node_or_null(NodePath(name)) as BoneAttachment3D
	if id == &"" or not is_gun(id):
		if att != null:
			r.skeleton.remove_child(att)
			att.queue_free()
		return
	if att != null and StringName(str(att.get_meta(&"gun", ""))) == id:
		att.visible = figure.held_id != id or figure.held_node == null
		return
	if att != null:
		r.skeleton.remove_child(att)
		att.queue_free()
	var bone := PoseRig.HIPS if place == &"hip" else PoseRig.SPINE2
	att = BoneAttachment3D.new()
	att.name = name
	att.bone_name = r.skeleton.get_bone_name(r.index[bone])
	att.set_meta(&"gun", id)
	r.skeleton.add_child(att)
	var mount := Node3D.new()
	mount.name = "Mount"
	mount.transform = r.pose(bone).affine_inverse() * r.to_skel * holster_place(r, place, id)
	att.add_child(mount)
	var near_view := MeshInstance3D.new()
	near_view.mesh = mesh(id)
	near_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	near_view.visibility_range_end = LOD_DISTANCE
	mount.add_child(near_view)
	att.visible = figure.held_id != id or figure.held_node == null


## The gun at `place` (&"" none).
static func holstered(figure: CombatFigure, place: StringName) -> StringName:
	if figure == null or figure.poser == null or not HOLSTER_NODES.has(place):
		return &""
	var att := figure.poser.skeleton.get_node_or_null(NodePath(HOLSTER_NODES[place]))
	return StringName(str(att.get_meta(&"gun", ""))) if att != null else &""


## Whether the holster copy at `place` shows now.
static func holster_shown(figure: CombatFigure, place: StringName) -> bool:
	if figure == null or figure.poser == null or not HOLSTER_NODES.has(place):
		return false
	var att := figure.poser.skeleton.get_node_or_null(NodePath(HOLSTER_NODES[place])) as Node3D
	return att != null and att.visible


## The holster copy's grip in scene space (identity when none).
static func holster_global(figure: CombatFigure, place: StringName) -> Transform3D:
	if figure == null or figure.poser == null or not HOLSTER_NODES.has(place):
		return Transform3D.IDENTITY
	var r := figure.poser
	var att := r.skeleton.get_node_or_null(NodePath(HOLSTER_NODES[place])) as BoneAttachment3D
	if att == null:
		return Transform3D.IDENTITY
	var mount := att.get_node(^"Mount") as Node3D
	var bone := PoseRig.HIPS if place == &"hip" else PoseRig.SPINE2
	return r.skeleton.global_transform * r.skeleton.get_bone_global_pose(r.index[bone]) * mount.transform


## Shows each holster copy unless its gun is the one in the hand.
static func refresh_holsters(figure: CombatFigure) -> void:
	if figure == null or figure.poser == null:
		return
	for place: StringName in HOLSTER_NODES:
		var att := figure.poser.skeleton.get_node_or_null(NodePath(HOLSTER_NODES[place])) as Node3D
		if att != null:
			att.visible = figure.held_node == null or StringName(str(att.get_meta(&"gun", ""))) != figure.held_id


## Where a holstered gun sits, figure frame (metres; the mesh's grip at the origin): a one-handed
## gun upright on the right hip, muzzle down, its top facing forward; a long gun slung across the
## back, muzzle up over the left shoulder, its top away from the back.
static func holster_place(r: PoseRig, place: StringName, id: StringName) -> Transform3D:
	var size := mesh(id).get_aabb().size
	if place == &"hip":
		var hips := r.at(PoseRig.HIPS)
		var z := Vector3(0.0, -1.0, 0.08).normalized()
		var y := Vector3(0.0, 0.0, -1.0)
		y = (y - z * y.dot(z)).normalized()
		var x := y.cross(z).normalized()
		var at := hips + Vector3(r.hip_half_width + 0.075, 0.04, 0.02)
		return Transform3D(Basis(x, y, z), at)
	var back := r.at(PoseRig.SPINE2)
	var zb := Vector3(-0.55, 0.83, 0.0).normalized()
	var yb := Vector3(0.0, 0.0, 1.0)
	var xb := yb.cross(zb).normalized()
	# The gun's middle on the middle of the back, clear of the body.
	var mid_z := size.z * 0.35
	return Transform3D(Basis(xb, yb, zb), back + Vector3(0.0, -0.05, 0.17) - zb * mid_z)
