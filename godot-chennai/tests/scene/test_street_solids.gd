extends TestCase
## Whatever stands solid beside the street has a collider as big as its drawing (G-1450, owner 7 Dec
## 2026: "my legs and arms are going inside the home ... the car is just going inside, like all the
## props"). Real chunks are built (`ChunkBuilder`, the regional world) at three places, their
## colliders put in the physics world, and every drawn face in the body band (0.25-1.8 m) is probed
## from both sides (`CollisionCoverage`): a face no collider stands behind is "open", one whose
## collider is more than 8 cm behind it is "shrunk". Per kind of thing (the street objects named
## after the nearest planned item) the open and shrunk shares must stay under the limits below.
## Fails without the G-1450 colliders (`--no-prop-colliders`): see the numbers below.

## Anna Salai (medians with railings, lamp poles, bus stops), T. Nagar (shops, handcarts, crates),
## George Town (lanes with houses at the kerb), world metres: the chunk there and the next ones
## east and west are built and sampled whole.
const PLACES: Array[Vector2] = [Vector2(4940.0, 2915.0), Vector2(2543.0, 5160.0), Vector2(8444.9, -2080.4)]
const NEIGHBOURS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0)]
## Kinds that must be solid -> [most open share, most shrunk share]. Plants, wires, awnings, shrubs,
## gates (left open so walk routes stay open) and sign faces above the band are not listed. Some
## boxes are a little smaller than what is drawn, measured 7 Dec 2026 and kept: the shop props'
## (G-991; handcart 3.4% open and 7.2% shrunk, crates 2.5% and 12.3%: wheels, handles, stacked
## tops), the tree guards' (4.5% and 6.3%: the low leaves of the tree inside), the twin poles' (7.3%
## shrunk) and the median railing's (1.0% and 8.8%, cause not found yet). Without the G-1450
## colliders (`--no-prop-colliders`) benches were 100% open, median railings 95.7%, shelters 19.6%,
## tree guards 37.7%, mast poles 50.5% and arm poles 11.4%.
const LIMITS: Dictionary[String, Vector2] = {
	"Walls": Vector2(0.01, 0.02),
	"pole:pole": Vector2(0.0, 0.05),
	"pole:arm": Vector2(0.0, 0.05),
	"pole:twin": Vector2(0.0, 0.1),
	"pole:rural": Vector2(0.0, 0.05),
	"pole:mast": Vector2(0.0, 0.05),
	"shelter": Vector2(0.02, 0.05),
	"stop_pole": Vector2(0.0, 0.1),
	"prop:handcart": Vector2(0.05, 0.1),
	"prop:crates": Vector2(0.04, 0.15),
	"prop:barrel": Vector2(0.01, 0.05),
	"prop:clay_pots": Vector2(0.01, 0.05),
	"chevron": Vector2(0.0, 0.1),
	"km_stone": Vector2(0.0, 0.05),
	"tree_guard": Vector2(0.06, 0.1),
	"median_railing": Vector2(0.02, 0.1),
	"crash_barrier": Vector2(0.02, 0.05),
	"object:bench": Vector2(0.0, 0.05),
	"object:waste_basket": Vector2(0.0, 0.1),
	"object:post_box": Vector2(0.0, 0.1),
	"object:bollard": Vector2(0.0, 0.05),
	"object:toilets": Vector2(0.02, 0.1),
}

var _builds: Array[ChunkBuilder.Build] = []


func _build_cell(cell: Vector2i) -> ChunkBuilder.Build:
	var kit := CityTestKit.regional_kit()
	var b := ChunkBuilder.build(kit, cell)
	check(b.error == "", "chunk %s builds (%s)" % [cell, b.error])
	root.add_child(b.view)
	b.view.position = WorldOrigin.to_scene(b.centre)
	var holder := Node3D.new()
	holder.position = b.view.position
	root.add_child(holder)
	for body in b.bodies:
		holder.add_child(body)
	return b


func test_what_stands_by_the_street_is_solid() -> bool:
	var space := tree.root.find_world_3d().direct_space_state
	var all := CollisionCoverage.new(space)
	var src := CityTestKit.regional_kit().source as RegionalWorldSource
	for p in PLACES:
		for off in NEIGHBOURS:
			var cell := src.cell_at(p) + off
			if not src.cells.has(cell):
				continue
			_builds.append(await _sample_cell(cell, all))
	var names: Array = all.areas.keys()
	names.sort()
	for label: String in names:
		var row := all.areas[label]
		print("    %-26s band %7.1f m2  open %5.1f%%  shrunk %5.1f%%" % [label, row[0], 100.0 * all.share(label, CollisionCoverage.OPEN), 100.0 * all.share(label, CollisionCoverage.SHRUNK)])
	var tested := 0
	for label: String in LIMITS:
		if not all.areas.has(label) or all.areas[label][0] < 0.5:
			continue
		tested += 1
		var lim := LIMITS[label]
		var open := all.share(label, CollisionCoverage.OPEN)
		var shrunk := all.share(label, CollisionCoverage.SHRUNK)
		var where := PackedStringArray()
		for c: Array in all.clusters(label, 1.5, 3):
			var w := WorldOrigin.to_world(c[0] as Vector3)
			where.append("(%.1f, %.1f)" % [w.x, w.y])
		assert_true(open <= lim.x, "%s: %.1f%% of what is drawn has no collider (at most %.1f%%) %s" % [label, open * 100.0, lim.x * 100.0, ", ".join(where)])
		assert_true(shrunk <= lim.y, "%s: %.1f%% has its collider more than %.0f cm behind the drawing (at most %.1f%%) %s" % [label, shrunk * 100.0, CollisionCoverage.TOL * 100.0, lim.y * 100.0, ", ".join(where)])
	assert_true(tested >= 12, "most listed kinds stand at these places (%d tested)" % tested)
	return true


func _sample_cell(cell: Vector2i, cov: CollisionCoverage) -> ChunkBuilder.Build:
	var b := _build_cell(cell)
	await wait_physics_frames(3)
	var labeler := CollisionCoverage.street_labeler(b, CityTestKit.regional_kit().source)
	for node in b.view.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var label := String(mi.name)
		if label in ["Ground", "Water", "Decks", "Far", "PackFar", "Proxies"] or not mi.is_visible_in_tree():
			continue
		cov.add_mesh(label, mi.mesh, mi.global_transform, labeler if label == "Objects" else Callable())
	return b
