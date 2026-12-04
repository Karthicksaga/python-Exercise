class_name TreeSpot
extends RefCounted
## One planted plant (G-383): where, which species and how it looks. Plain data made by
## `TreePlan` and drawn by `TreeBatch`.

## World metres (+X east, -Z north; a point of the map, like `WorldTree.position`).
var position: Vector2 = Vector2.ZERO
## Height of the ground under it, metres in the batch's frame: 0 on the city's flat ground; the
## hill's trees stand on its slopes (G-893).
var height: float = 0.0
var species: StringName = TreeSpecies.NEEM
## Size multiplier around 1.
var scale: float = 1.0
var yaw: float = 0.0
## Lean: the horizontal direction it leans towards (unit, or zero) and the angle in radians.
var lean_dir: Vector2 = Vector2.ZERO
var lean: float = 0.0
## Per-instance colour multiplier (the MultiMesh colour).
var tint: Color = Color.WHITE
## 0..1 from the position's hash; a quality preset keeps the instances whose rank is under its share.
var rank: float = 0.0
## True for the trees the chunk file or a mapped tree row carried, false for plants added around them.
var from_data: bool = true
## Which list made it (G-791): the tree's `origin`, or &"companion", &"wall", &"scrub".
var origin: StringName = &""
## An approved model drawn in place of the kit's plant (a `RealPlants` id, G-670), or &"". The
## species, the collider and the placing rules stay the kit's.
var real: StringName = &""
