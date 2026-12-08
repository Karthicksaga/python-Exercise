extends TestCase
## Chunks at levels on phones (G-1155 L0, G-1481, `ChunkStreamer.quick_first`): every chunk shows its
## quick level first (ground and roads in the ground material, one box per building, colliders) and
## the full build replaces it in one step; while the focus walks (1.4 m/s) and drives (15 m/s), no
## shown chunk lacks the ground with its material or its buildings, and the chunks round the focus
## are never missing. Waits in game time.

const SPAWN := Vector2(40.0, 60.0)
const MAX_FRAMES := 60 * 240
## Chunks whose nearest edge is this close to the focus must be in the scene once the start is ready.
const REQUIRED := 30.0

var streamer: ChunkStreamer
var kit: ChunkBuilder.Kit


func before_each() -> void:
	(tree.root.get_node("/root/WorldOrigin") as Node).call("recentre", 0.0, 0.0)
	kit = CityTestKit.regional_kit()
	streamer = ChunkStreamer.new()
	streamer.name = "Chunks"
	streamer.quick_first = true
	root.add_child(streamer)
	streamer.focus = SPAWN
	streamer.start(kit)


## "" when a shown chunk is dressed (ground with the ground material; its buildings drawn), else why not.
func _undressed(cell: Vector2i) -> String:
	var b := streamer.build_of(cell)
	if b == null or b.error != "":
		return ""
	if b.view == null or not b.view.is_inside_tree():
		return "view not in the scene"
	var ground := b.view.get_node_or_null(^"Ground") as MeshInstance3D
	if ground == null or ground.mesh == null or ground.mesh.surface_get_material(0) != kit.materials.ground:
		return "no ground with the ground material"
	if b.chunk != null and not b.chunk.buildings.is_empty():
		var drawn := b.view.get_node_or_null(^"Proxies") != null if b.level == 0 else (b.view.get_node_or_null(^"Far/Far") != null or b.view.get_node_or_null(^"Near/Walls") != null or b.view.get_node_or_null(^"Near/PackBuildings") != null)
		if not drawn:
			return "%d buildings not drawn (level %d)" % [b.chunk.buildings.size(), b.level]
	return ""


## Counts this frame's faults: shown chunks not dressed, and required chunks not shown.
func _faults(p: Vector2, seen: Dictionary) -> int:
	var n := 0
	for cell in streamer.shown_cells():
		var why := _undressed(cell)
		if why != "":
			n += 1
			if not seen.has(why):
				seen[why] = cell
	for cell in streamer.wanted(p, REQUIRED):
		if streamer.slot_state(cell) != &"shown":
			n += 1
			seen["required chunk not shown"] = cell
	return n


func test_quick_level_first_then_the_full_build() -> bool:
	var shown_cells: Array[Vector2i] = []
	streamer.chunk_shown.connect(func(cell: Vector2i) -> void: shown_cells.append(cell))
	var ready := await wait_until(func() -> bool: return streamer.world_ready_around(SPAWN, 40.0), MAX_FRAMES)
	assert_true(ready, "the start's first ring is in")
	var quick := 0
	for cell in streamer.wanted(SPAWN, 40.0):
		var b := streamer.build_of(cell)
		quick += 1 if b.level == 0 else 0
		assert_eq(_undressed(cell), "", "chunk %s is dressed at level %d" % [cell, b.level])
	assert_true(quick > 0, "the first ring came at its quick level (%d chunks)" % quick)
	assert_true(int(streamer.stats.get("built_l0", 0)) > 0, "quick levels were built")
	# Every wanted chunk reaches its full build; nothing is ever drawn bare on the way.
	var seen := {}
	var faults := 0
	var full := false
	for i in MAX_FRAMES:
		await wait_frames(1)
		faults += _faults(SPAWN, seen)
		full = true
		for cell in streamer.wanted(SPAWN):
			var b := streamer.build_of(cell)
			if b == null or b.level != 2 or streamer.slot_state(cell) != &"shown":
				full = false
				break
		if full:
			break
	assert_true(full, "every wanted chunk got its full build (%d upgraded)" % int(streamer.stats.get("upgraded", 0)))
	assert_eq(faults, 0, "no bare or missing chunk on the way: %s" % str(seen))
	for cell in streamer.wanted(SPAWN):
		assert_eq(shown_cells.count(cell), 1, "chunk %s announced once, with its full build" % cell)
	assert_true(streamer.is_near(streamer.wanted(SPAWN)[0]), "the nearest chunk shows its near look")
	return true


func test_never_bare_while_walking_and_driving() -> bool:
	assert_true(await wait_until(func() -> bool: return streamer.world_ready_around(SPAWN, REQUIRED), MAX_FRAMES), "the start is in")
	for speed: float in [1.4, 15.0]:
		var p := SPAWN
		var seen := {}
		var faults := 0
		# 10 s of game time east along the start's street grid, one process frame at a time.
		for i in 600:
			p.x += speed / 60.0
			streamer.focus = p
			await wait_frames(1)
			faults += _faults(p, seen)
		assert_eq(faults, 0, "%.1f m/s: no shown chunk without ground or buildings, no required chunk missing: %s" % [speed, str(seen)])
		streamer.focus = SPAWN
		assert_true(await wait_until(func() -> bool: return streamer.world_ready_around(SPAWN, REQUIRED), MAX_FRAMES), "back at the start")
	return true
