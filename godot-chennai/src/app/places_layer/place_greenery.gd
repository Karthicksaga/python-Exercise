class_name PlaceGreenery
extends RefCounted
## The approved green models that belong to places (G-672): beach parasols beside the stalls on the
## sand, hibiscus and tulsi beds in the parks and by the shore shrine, banana plants at the shrine's
## corners, and marigold swags under some tea kadais' boards. Scenery only (no collision, nothing to
## buy), one MultiMesh per model and LOD in a place, freed with the place's view. A missing model
## simply does not appear.

## Plan positions `[x, deep]` in the kind's footprint, metres (`PlaceCatalog.local`).
## The parasol poles stand inside the footprint, in the strip behind the stalls that the model leaves
## empty: the plot was found on free ground, while the ground beside it may be road, building or water.
const PARASOLS: Dictionary[String, Array] = {
	"beach_stalls": [[2.0, 8.7], [7.0, 8.6], [13.2, 8.8], [18.0, 8.6]],
	"marina_corn": [[2.2, 5.4], [7.8, 5.2]],
	"marina_fish_stalls": [[9.0, 5.7]],
}
const BEDS: Dictionary[String, Array] = {
	"park": [[4.2, 3.6], [31.8, 3.6], [4.2, 26.4], [31.8, 26.4]],
	"shore_shrine": [[3.0, 2.5], [8.0, 2.5], [32.0, 2.5], [37.0, 2.5]],
}
const BANANAS: Dictionary[String, Array] = {"shore_shrine": [[2.0, 33.0], [38.0, 33.0]]}
## Every this many tea kadais hangs marigold swags.
const GARLAND_EVERY := 3
const GARLAND_SCALE := 0.62


## Adds the greenery of a place to its view node (local space of the kind's model).
static func dress(view: Node3D, site: PlaceCatalog.Site) -> void:
	var kind := site.kind.id
	var holder := Node3D.new()
	holder.name = "Greenery"
	var spread := site.radius() * 0.6
	if PARASOLS.has(kind):
		var rainbow: Array[Transform3D] = []
		var green: Array[Transform3D] = []
		var spots: Array = PARASOLS[kind]
		for i in spots.size():
			var xf := _at(spots[i], float(PlaceCatalog.pick(site.id, 700 + i, 360)), 1.0)
			if (site.id + i) % 2 == 0:
				rainbow.append(xf)
			else:
				green.append(xf)
		RealPlants.add_static(holder, RealPlants.find(RealPlants.PARASOL_RAINBOW), rainbow, spread)
		RealPlants.add_static(holder, RealPlants.find(RealPlants.PARASOL_GREEN), green, spread)
	if BEDS.has(kind):
		var hibiscus: Array[Transform3D] = []
		var tulsi: Array[Transform3D] = []
		var beds: Array = BEDS[kind]
		for i in beds.size():
			var p: Array = beds[i]
			for k in 3:
				var turn := float(PlaceCatalog.pick(site.id, 720 + i * 3 + k, 360))
				hibiscus.append(_at([float(p[0]) + (k - 1) * 0.9, p[1]], turn, 1.6))
			tulsi.append(_at([p[0], float(p[1]) + 0.8], float(i) * 83.0, 1.2))
		RealPlants.add_static(holder, RealPlants.find(RealPlants.HIBISCUS), hibiscus, spread)
		RealPlants.add_static(holder, RealPlants.find(RealPlants.TULSI), tulsi, spread)
	if BANANAS.has(kind):
		var bananas: Array[Transform3D] = []
		for p: Array in BANANAS[kind]:
			bananas.append(_at(p, float(PlaceCatalog.pick(site.id, 740, 360)), 1.0))
		RealPlants.add_static(holder, RealPlants.find(RealPlants.BANANA), bananas, spread)
	if kind == "tea_kadai" and site.id % GARLAND_EVERY == 0:
		_garlands(holder, site)
	if holder.get_child_count() > 0:
		view.add_child(holder)
	else:
		holder.free()


## A swag near each end of the name board, its top at the board's lower edge, facing the street.
static func _garlands(holder: Node3D, site: PlaceCatalog.Site) -> void:
	var m := RealPlants.find(RealPlants.GARLAND)
	if m == null:
		return
	for b in site.kind.boards:
		if b.text != &"name":
			continue
		var turn := Basis(Vector3.UP, b.yaw + PI)
		var forward := Vector3(-sin(b.yaw), 0.0, -cos(b.yaw))
		var xfs: Array[Transform3D] = []
		for side: float in [-1.0, 1.0]:
			var at := b.at + turn.x * side * (b.size.x * 0.5 - 0.45) + forward * 0.05
			at.y -= b.size.y * 0.5 + m.size.y * GARLAND_SCALE - 0.03
			xfs.append(Transform3D(turn.scaled(Vector3.ONE * GARLAND_SCALE), at))
		RealPlants.add_static(holder, m, xfs, 2.0)
		return


static func _at(plan: Array, degrees: float, size: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)).scaled(Vector3.ONE * size), PlaceCatalog.local(plan))
