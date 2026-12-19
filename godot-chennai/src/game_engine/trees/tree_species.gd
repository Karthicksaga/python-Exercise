class_name TreeSpecies
extends RefCounted
## The tree kit's species (decision G-381): ids, kind, size and the numbers the planner, the
## models and the LOD swap read. Plain data, no nodes. Heights are the model's own height in metres
## before the per-instance scale (a tree's `scale` is about 1). Everything is estimated from how
## Chennai's trees look (owner photographs, `docs/trees.md`); nothing here is mapped by OSM.

## Kinds. Trees and palms stand solid (a collider box); bushes, grass, scrub and dead wood do not
## (a dead trunk still blocks).
const TREE := &"tree"
const PALM := &"palm"
const BUSH := &"bush"
const GRASS := &"grass"
const DEAD := &"dead"

## LOD indices: 0 the full model, 1 about a third of it, 2 a few cards (distant).
const LODS := 3

const NEEM := &"neem"
const RAIN := &"rain"
const BANYAN := &"banyan"
const TAMARIND := &"tamarind"
const GULMOHAR := &"gulmohar"
const COCONUT := &"coconut"
const PALMYRA := &"palmyra"
const MANGO := &"mango"
const PEEPAL := &"peepal"
const CASUARINA := &"casuarina"
const OLEANDER := &"oleander"
const BOUGAINVILLEA := &"bougainvillea"
const CROTON := &"croton"
const GRASS_TUFT := &"grass_tuft"
const SCRUB := &"scrub"
const DEAD_BARE := &"dead_bare"
const DEAD_SNAG := &"dead_snag"
const DEAD_PALM := &"dead_palm"

## Every species in a fixed order (the order of the models and of the draw calls).
const IDS: Array[StringName] = [
	NEEM, RAIN, BANYAN, TAMARIND, GULMOHAR, COCONUT, PALMYRA, MANGO, PEEPAL, CASUARINA,
	OLEANDER, BOUGAINVILLEA, CROTON, GRASS_TUFT, SCRUB, DEAD_BARE, DEAD_SNAG, DEAD_PALM,
]

## kind, height (m), crown width (m), trunk radius for the collider (m), sway (1 = a leafy tree),
## far (the distance beyond which it is not drawn at High, m), size jitter (+- share), caster.
# Palm collider radii match their LOD 0 ground flares in `TreeModels`; `ChunkBuilder` uses 90% of
# each value for its half extents (coconut 0.351 m, palmyra 0.510 m, dead palm 0.280 m).
const TABLE: Dictionary[StringName, Dictionary] = {
	NEEM: {"kind": TREE, "height": 11.0, "width": 9.0, "trunk": 0.32, "sway": 1.0, "far": 320.0, "jitter": 0.18},
	RAIN: {"kind": TREE, "height": 14.0, "width": 19.0, "trunk": 0.45, "sway": 0.8, "far": 340.0, "jitter": 0.18},
	BANYAN: {"kind": TREE, "height": 16.0, "width": 22.0, "trunk": 0.8, "sway": 0.5, "far": 340.0, "jitter": 0.15},
	TAMARIND: {"kind": TREE, "height": 13.0, "width": 10.0, "trunk": 0.42, "sway": 0.7, "far": 320.0, "jitter": 0.15},
	GULMOHAR: {"kind": TREE, "height": 8.5, "width": 11.0, "trunk": 0.3, "sway": 0.9, "far": 300.0, "jitter": 0.18},
	COCONUT: {"kind": PALM, "height": 12.0, "width": 8.0, "trunk": 0.39, "sway": 1.3, "far": 320.0, "jitter": 0.15},
	PALMYRA: {"kind": PALM, "height": 14.0, "width": 5.0, "trunk": 0.57, "sway": 0.6, "far": 320.0, "jitter": 0.15},
	MANGO: {"kind": TREE, "height": 10.0, "width": 11.5, "trunk": 0.4, "sway": 0.7, "far": 300.0, "jitter": 0.15},
	PEEPAL: {"kind": TREE, "height": 14.0, "width": 11.0, "trunk": 0.45, "sway": 1.2, "far": 320.0, "jitter": 0.15},
	CASUARINA: {"kind": TREE, "height": 15.0, "width": 5.0, "trunk": 0.22, "sway": 1.5, "far": 320.0, "jitter": 0.18},
	OLEANDER: {"kind": BUSH, "height": 2.6, "width": 2.4, "trunk": 0.0, "sway": 0.6, "far": 110.0, "jitter": 0.25},
	BOUGAINVILLEA: {"kind": BUSH, "height": 2.4, "width": 3.0, "trunk": 0.0, "sway": 0.4, "far": 110.0, "jitter": 0.25},
	CROTON: {"kind": BUSH, "height": 1.3, "width": 1.3, "trunk": 0.0, "sway": 0.3, "far": 90.0, "jitter": 0.25},
	GRASS_TUFT: {"kind": GRASS, "height": 0.8, "width": 1.2, "trunk": 0.0, "sway": 1.0, "far": 70.0, "jitter": 0.35},
	SCRUB: {"kind": GRASS, "height": 1.2, "width": 1.8, "trunk": 0.0, "sway": 0.5, "far": 90.0, "jitter": 0.3},
	DEAD_BARE: {"kind": DEAD, "height": 8.0, "width": 6.0, "trunk": 0.3, "sway": 0.1, "far": 260.0, "jitter": 0.15},
	DEAD_SNAG: {"kind": DEAD, "height": 5.5, "width": 3.0, "trunk": 0.3, "sway": 0.0, "far": 220.0, "jitter": 0.15},
	DEAD_PALM: {"kind": DEAD, "height": 9.0, "width": 4.0, "trunk": 0.31, "sway": 0.3, "far": 260.0, "jitter": 0.15},
}


static func kind_of(species: StringName) -> StringName:
	return (TABLE[species] as Dictionary)["kind"] if TABLE.has(species) else TREE


static func number(species: StringName, key: String) -> float:
	return float((TABLE[species] as Dictionary)[key])


## Trees, palms and dead wood count as "trees" for the density and the colliders; bushes and
## grass are the understory (a lower density on weak phones).
static func is_understory(species: StringName) -> bool:
	var k := kind_of(species)
	return k == BUSH or k == GRASS


static func solid(species: StringName) -> bool:
	return TABLE.has(species) and number(species, "trunk") > 0.0


## A bush stands solid too, as a box round its middle of this half width (m, before the plant's own
## scale): walking into one drew it round the player like a huge flower basket (owner, 13 Dec 2026).
## 0 for trees, palms, dead wood and grass.
static func bush_half(species: StringName) -> float:
	return BUSH_SOLID * number(species, "width") if kind_of(species) == BUSH else 0.0


## The share of a bush's width that is solid: its dense middle, the loose edge still brushes past.
const BUSH_SOLID := 0.3


## How far each tree's low foliage reaches (G-1904): per tree, palm and dead-wood species, the largest
## horizontal distance from the trunk of any part of its LOD 0 model at or below each whole metre of
## height (index k: k + 1 m, the model's own size). Measured from the models when the kit is built
## (`measure_reach`, on the worker that builds them, before any chunk); `low_reach` falls back to the
## table's crown width until then.
static var reach_profile: Dictionary[StringName, PackedFloat32Array] = {}
const PROFILE_TOP := 24


static func measure_reach(models: TreeModels) -> void:
	var out: Dictionary[StringName, PackedFloat32Array] = {}
	for id in IDS:
		var k := kind_of(id)
		if k != TREE and k != PALM and k != DEAD:
			continue
		var prof := PackedFloat32Array()
		prof.resize(PROFILE_TOP)
		prof.fill(0.0)
		var core := number(id, "trunk") * 1.6
		for v in models.builder(id, 0).positions:
			var r := Vector2(v.x, v.z).length()
			if r <= core:
				continue
			for h in range(clampi(ceili(v.y) - 1, 0, PROFILE_TOP - 1), PROFILE_TOP):
				prof[h] = maxf(prof[h], r)
		out[id] = prof
	reach_profile = out


## Largest horizontal reach (m) of a tree's parts below `height` metres when drawn at `scale`.
static func low_reach(species: StringName, scale: float, height: float) -> float:
	var prof: PackedFloat32Array = reach_profile.get(species, PackedFloat32Array())
	var model_h := height / maxf(scale, 0.01)
	if prof.is_empty():
		var k := kind_of(species)
		if k == BUSH or k == GRASS:
			return number(species, "width") / 2.0 * scale
		return number(species, "width") / 2.0 * scale if model_h > 2.0 else 0.0
	var idx := clampi(ceili(model_h) - 1, -1, PROFILE_TOP - 1)
	if idx < 0:
		return 0.0
	return prof[idx] * scale
