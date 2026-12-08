class_name PlaceProps
extends RefCounted
## The approved home, food, culture and game models that belong to places (G-681): a chai glass,
## a plate of samosas and a customer's helmet on and by the tea kadai's bench, idlis on a banana
## leaf on the coffee mess's idli tables (in place of the scripted plate), the old tiled house in
## the shore shrine's west strip and two brass oil lamps flanking its sanctum door, a cricket bat on
## the sand behind the beach stalls. Scenery only (nothing to buy; the house is solid), one
## MultiMesh per model and LOD in a place, freed with the place's view. A missing model simply
## does not appear (the coffee mess then keeps its scripted idli plate).

## Plan positions `[x, deep, up]` in the kind's footprint, metres (`PlaceCatalog.local`), and a
## turn in degrees. The tea kadai's bench spans x 4.1..5.9, deep 0.2..0.7, top 0.5; its two
## sitters are at x 4.55 and 5.45, so the plate and the glass go between them.
const TEA_CHAI: Array = [[5.12, 0.6, 0.5, 0.0]]
const TEA_SAMOSA: Array = [[4.95, 0.4, 0.5, 20.0]]
const TEA_HELMET: Array = [[6.15, 0.45, 0.0, 115.0]]
## The shore shrine's west strip (x 0..9 outside the compound wall, between the paved west
## approach at deep 14.6..17.4 and the casuarina at deep 30): the house's yard opens towards the
## approach. Its sanctum door faces east at x 27.8, deep 15.2..16.8, on the 1 m platform.
const SHRINE_HOUSE: Array = [[4.6, 20.7, 0.0, 0.0]]
const SHRINE_LAMPS: Array = [[28.5, 14.6, 1.0, 0.0], [28.5, 17.4, 1.0, 0.0]]
## A bat lying on its face on the sand in the strip behind the beach stalls (between parasols).
const BEACH_BAT: Array = [[10.2, 9.3, 0.035, 0.0]]


## Adds the props of a place to its view node (local space of the kind's model).
static func dress(view: Node3D, site: PlaceCatalog.Site) -> void:
	var holder := Node3D.new()
	holder.name = "HomeProps"
	var spread := site.radius() * 0.6
	match site.kind.id:
		"tea_kadai":
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.CHAI), _xfs(TEA_CHAI), spread)
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.SAMOSA), _xfs(TEA_SAMOSA), spread)
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.HELMET), _xfs(TEA_HELMET), spread)
		"coffee_mess":
			var idli := idli_spots(site.kind)
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.IDLI), idli, spread)
		"shore_shrine":
			var house := RealHomeProps.find(RealHomeProps.HOUSE)
			var at := _xfs(SHRINE_HOUSE)
			RealHomeProps.add_static(holder, house, at, 0.0)
			RealHomeProps.add_collision(holder, house, at[0])
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.LAMP), _xfs(SHRINE_LAMPS), spread)
		"beach_stalls":
			var bats := _xfs(BEACH_BAT)
			for i in bats.size():
				# On its face: the blade's length along the sand, its back up.
				var t := bats[i]
				t.basis = t.basis * Basis(Vector3.RIGHT, -PI * 0.5)
				bats[i] = t
			RealHomeProps.add_static(holder, RealHomeProps.find(RealHomeProps.BAT), bats, spread)
	if holder.get_child_count() > 0:
		view.add_child(holder)
	else:
		holder.free()


## Where the coffee mess's idli plates are (its `dishes` of item "idli"), as model transforms.
static func idli_spots(kind: PlaceCatalog.Kind) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in kind.dishes.size():
		var d: Array = kind.dishes[i]
		if str(d[0]) == "idli":
			out.append(Transform3D(Basis(Vector3.UP, deg_to_rad(25.0 + 40.0 * float(i))), d[1] as Vector3))
	return out


## Whether the scripted plate of `item` gives way to a model.
static func replaces_dish(item: String) -> bool:
	return item == "idli" and RealHomeProps.find(RealHomeProps.IDLI) != null


static func _xfs(spots: Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for s: Array in spots:
		out.append(Transform3D(Basis(Vector3.UP, deg_to_rad(float(s[3]))), PlaceCatalog.local([s[0], s[1], s[2]])))
	return out
