class_name ChunkStreamer
extends Node
## Keeps the chunks near a point in the scene and frees the ones left behind (`ChunkManager.ts`,
## decisions G-50, G-51).
##
## - **Off the main thread:** reading, decoding and building a chunk (meshes, colliders, node
##   trees not yet in the scene) run on `WorkerThreadPool`, at most `in_flight` at once,
##   nearest first (`ChunkBuilder`), on the streamer's own threads (`ChunkWorkers`): the shared
##   pool's `add_task` stalled the main thread for milliseconds, and its low-priority tasks
##   could be starved by other background work.
## - **Time-sliced on the main thread:** finished builds are added in small steps (one collider
##   body, or the chunk's visual node) while the frame's budget lasts, at least one step a frame;
##   unloads are freed one piece a step, their data released on a worker (G-470). A chunk's
##   meshes join the scene in one step, once its
##   colliders are in, so nothing half-built is ever seen.
## - **Gating (§7 lesson):** `world_ready_around(point)` is true only when every chunk within
##   reach of the point is in the scene **and** a physics step has run since its last collider was
##   added. AI and combat wait on it (`await wait_ready_around(...)`).
## - **Floating origin (G-7):** each chunk's two roots (colliders, meshes) are placed at its
##   centre in scene space and join `WorldOrigin.GROUP`, so a recentre moves them; meshes are
##   local to the chunk centre, so they stay precise anywhere in the region.

signal chunk_shown(cell: Vector2i)
signal chunk_hidden(cell: Vector2i)
## Emitted (with the point) when an area someone waits on becomes ready.
signal area_ready(point: Vector2)

## Chunks whose nearest edge is within this distance are loaded (metres).
@export var load_distance: float = 260.0
## Chunks further than this are freed; larger than `load_distance` to avoid thrashing.
@export var unload_distance: float = 340.0
## Chunk builds running on worker threads at once: leaves two cores to the main and render
## threads (a test on 4 cores with every core busy saw the main thread pre-empted mid-frame).
@export var in_flight: int = clampi(OS.get_processor_count() - 2, 1, 3)
## Chunks whose nearest edge is within this distance of the focus show their near look (walls
## with the facade kit, props); the others their far look (G-53). Hysteresis: a near chunk
## turns far only past `near_distance + 20`.
@export var near_distance: float = 120.0
## Main-thread time for adding and freeing chunk parts per frame, microseconds.
@export var budget_usec: int = 2500
## Phones (G-1155 L0, G-1481): every chunk shows its quick level first (`ChunkBuilder.build_l0`:
## ground, roads, decks, one box per building, their colliders), and the full build replaces it
## when ready, nearest first, once every wanted chunk has its quick level. Off: full builds only.
@export var quick_first: bool = false

var kit: ChunkBuilder.Kit
## The point (world metres) the streamer keeps loaded round; set it every frame.
var focus: Vector2 = Vector2.ZERO
var active: bool = false

## Per-chunk state: &"building" (task on a worker), &"adding" (bodies going in), &"shown".
class Slot:
	extends RefCounted
	var cell: Vector2i
	var state: StringName = &"building"
	var task: int = -1
	var build: ChunkBuilder.Build
	var bodies_root: Node3D
	var added: int = 0
	## Physics frame when the last part joined the scene.
	var shown_frame: int = -1
	## `quick_first`: the full build replacing a shown quick level (a Slot of its own: building, then
	## adding its bodies), null when none runs; whether `chunk_shown` was emitted for this cell.
	var upgrade: Slot = null
	var announced: bool = false
	var upgrade_failed: bool = false

var _slots: Dictionary[Vector2i, Slot] = {}
var _workers := ChunkWorkers.new()
## Builds whose chunk went out of range while building: freed once their task finishes.
var _orphans: Array[Slot] = []
## Roots to take apart and free, one small piece a step (G-470).
var _doomed: Array[Node] = []
## Meshes, MultiMeshes and shapes of nodes freed this frame: their last reference is dropped on a
## worker, so the main thread never pays for releasing their buffers (G-470).
var _held: Array[Resource] = []
var _waiters: Array[Array] = []  # [point, radius]
var _physics_frames: int = 0
## Statistics for tests, the HUD and the report.
var stats := {
	"built": 0, "failed": 0, "freed": 0,
	"last_frame_usec": 0, "max_frame_usec": 0, "max_step_usec": 0,
	"max_build_usec": 0, "total_build_usec": 0, "max_overhead_usec": 0,
}
var last_error: String = ""


func _physics_process(_delta: float) -> void:
	_physics_frames += 1


func _process(_delta: float) -> void:
	if active:
		step()


## Starts streaming with a ready kit.
func start(with_kit: ChunkBuilder.Kit) -> void:
	kit = with_kit
	if _workers.size() == 0:
		_workers.start(in_flight)
	active = true


## One frame of streaming: start builds, collect finished ones, spend the main-thread budget.
func step() -> void:
	var started := Time.get_ticks_usec()
	kit.layouts.prefetch(focus)
	var t1 := Time.get_ticks_usec()
	_drop_far()
	var t2 := Time.get_ticks_usec()
	_collect()
	var t3 := Time.get_ticks_usec()
	_start_builds()
	var t4 := Time.get_ticks_usec()
	if OS.has_environment("STREAM_DEBUG"):
		# Control: a fixed bit of arithmetic that takes no lock; if it spikes too, the thread
		# was pre-empted by the OS, not stalled by streaming.
		var c0 := Time.get_ticks_usec()
		var acc := 0
		for i in 2000:
			acc += i * i
		var c := Time.get_ticks_usec() - c0
		stats["max_control_usec"] = maxi(int(stats.get("max_control_usec", 0)), c)
		if c > 2000:
			print("control spike %d us" % c)
	if OS.has_environment("STREAM_DEBUG") and t4 - started > 3000:
		print("stream bookkeeping prefetch %d drop %d collect %d start %d" % [t1 - started, t2 - t1, t3 - t2, t4 - t3])
	stats["max_overhead_usec"] = maxi(stats["max_overhead_usec"], Time.get_ticks_usec() - started)
	_update_looks()
	for kind: String in ["free", "body", "view"]:
		stats["last_%s_n" % kind] = 0
		stats["last_%s_usec" % kind] = 0
	var steps := 0
	while true:
		var t := Time.get_ticks_usec()
		if not _one_main_step():
			break
		steps += 1
		stats["max_step_usec"] = maxi(stats["max_step_usec"], Time.get_ticks_usec() - t)
		if Time.get_ticks_usec() - started >= budget_usec:
			break
	_settle()
	_release_held()
	_workers.flush()
	var spent := Time.get_ticks_usec() - started
	stats["last_frame_usec"] = spent
	stats["max_frame_usec"] = maxi(stats["max_frame_usec"], spent)


## Shows the near or far look of every shown chunk for the current focus.
func _update_looks() -> void:
	for slot: Slot in _slots.values():
		if slot.state == &"shown" and slot.build != null and slot.build.view != null:
			_set_look(slot)


func _set_look(slot: Slot) -> void:
	var near := slot.build.view.get_node_or_null(^"Near") as Node3D
	var far := slot.build.view.get_node_or_null(^"Far") as Node3D
	if near == null or far == null:
		return
	var d := distance_to_cell(slot.cell, focus)
	var want := d <= near_distance or (near.visible and d <= near_distance + 20.0)
	if near.visible != want or far.visible == want:
		near.visible = want
		far.visible = not want


## True when a shown chunk shows its near look (tests, HUD).
func is_near(cell: Vector2i) -> bool:
	var slot: Slot = _slots.get(cell)
	if slot == null or slot.build == null or slot.build.view == null:
		return false
	var near := slot.build.view.get_node_or_null(^"Near") as Node3D
	return near != null and near.visible


## Distance from a point to a chunk square's nearest edge (0 inside it).
func distance_to_cell(cell: Vector2i, p: Vector2) -> float:
	var size := kit.source.get_chunk_size()
	var lo := kit.source.get_grid_origin() + Vector2(cell) * size
	return p.distance_to(p.clamp(lo, lo + Vector2(size, size)))


## Chunks in load range of a point, nearest first.
func wanted(p: Vector2, reach: float = -1.0) -> Array[Vector2i]:
	return kit.source.chunks_near(p, load_distance if reach < 0.0 else reach)


func _drop_far() -> void:
	for cell: Vector2i in _slots.keys():
		if distance_to_cell(cell, focus) <= unload_distance:
			continue
		var slot: Slot = _slots[cell]
		_slots.erase(cell)
		if slot.state == &"building":
			_orphans.append(slot)
			continue
		_drop_upgrade(slot)
		if slot.bodies_root != null:
			_doomed.append(slot.bodies_root)
		if slot.state == &"shown":
			if slot.build.view != null:
				_doomed.append(slot.build.view)
			if slot.announced:
				chunk_hidden.emit(cell)
		else:
			_discard_unadded(slot)
		_release_later(slot)


## Lets go of a slot's running or half-added full build (its chunk was dropped).
func _drop_upgrade(slot: Slot) -> void:
	var up := slot.upgrade
	if up == null:
		return
	slot.upgrade = null
	if up.state == &"building":
		_orphans.append(up)
		return
	if up.bodies_root != null:
		_doomed.append(up.bodies_root)
	_discard_unadded(up)
	_release_later(up)


## Lets go of a dropped chunk's build on a worker thread, once its nodes are queued for freeing:
## freeing a dense chunk's thousands of buildings, trees and props took 5–14 ms on the main thread
## in a test (G-51), and since the road detail (G-310…G-317) its road plan (kerb runs, posts,
## crossings, marks) 1–19 ms more (G-470). The main thread only moves references.
func _release_later(slot: Slot) -> void:
	var b := slot.build
	if b == null:
		return
	slot.build = null
	# Its nodes are freed in steps (`_doomed`); the build forgets them here, on the main thread.
	b.view = null
	b.tree_batch = null
	b.bodies = []
	# One box holds the last references, so clearing it frees everything on the worker.
	var box: Array = [b, b.chunk, b.props, b.furniture, b.roads]
	b.chunk = null
	b.props = []
	b.furniture = null
	b.roads = null
	b = null
	_workers.push(func() -> void:
		var chunk := box[1] as ChunkData
		var furniture := box[3] as StreetFurniture.Result
		if chunk != null:
			chunk.buildings.clear()
			chunk.trees.clear()
			chunk.areas.clear()
		if furniture != null:
			furniture.poles.clear()
			furniture.shelters.clear()
			furniture.kerbs.clear()
		chunk = null
		furniture = null
		box.clear(), false)


## Queues the parts of a build that never entered the tree for freeing, a few a frame (freeing
## a chunk's meshes at once took 6 ms in a test).
func _discard_unadded(slot: Slot) -> void:
	if slot.build == null:
		return
	for i in range(slot.added, slot.build.bodies.size()):
		_doomed.append(slot.build.bodies[i])
	if slot.build.view != null and not slot.build.view.is_inside_tree():
		_doomed.append(slot.build.view)


func _collect() -> void:
	for slot: Slot in _slots.values():
		if slot.state == &"building" and _workers.take_done(slot.task):
			_finish(slot)
		var up := slot.upgrade
		if up != null and up.state == &"building" and _workers.take_done(up.task):
			up.task = -1
			if up.build.error != "":
				# The quick level stays; no second try for this cell while it is kept.
				push_warning("Chunk %s: %s" % [slot.cell, up.build.error])
				slot.upgrade_failed = true
				slot.upgrade = null
				_discard_unadded(up)
				_release_later(up)
				continue
			stats["upgraded"] = int(stats.get("upgraded", 0)) + 1
			stats["max_build_usec"] = maxi(stats["max_build_usec"], up.build.usec)
			stats["total_build_usec"] += up.build.usec
			up.state = &"adding"
	for i in range(_orphans.size() - 1, -1, -1):
		var o := _orphans[i]
		if _workers.take_done(o.task):
			_discard_unadded(o)
			_release_later(o)
			_orphans.remove_at(i)


func _finish(slot: Slot) -> void:
	slot.task = -1
	if slot.build.error != "":
		stats["failed"] += 1
		last_error = slot.build.error
		push_warning("Chunk %s: %s" % [slot.cell, slot.build.error])
	stats["built"] += 1
	if slot.build.level == 0:
		stats["built_l0"] = int(stats.get("built_l0", 0)) + 1
	stats["max_build_usec"] = maxi(stats["max_build_usec"], slot.build.usec)
	stats["total_build_usec"] += slot.build.usec
	slot.state = &"adding"


func _running() -> int:
	var n := _orphans.size()
	for slot: Slot in _slots.values():
		if slot.state == &"building":
			n += 1
		if slot.upgrade != null and slot.upgrade.state == &"building":
			n += 1
	return n


## `full_only`: full builds even with `quick_first` (`fill_now`).
func _start_builds(full_only: bool = false) -> void:
	var quick := quick_first and not full_only
	var running := _running()
	if running >= in_flight:
		return
	var cells := wanted(focus)
	for cell in cells:
		if running >= in_flight:
			return
		if _slots.has(cell):
			continue
		var slot := Slot.new()
		slot.cell = cell
		var k := kit
		k.focus = focus  # the trees sort themselves to a LOD for it on the worker (G-385)
		if quick:
			slot.task = _workers.push(func() -> void: slot.build = ChunkBuilder.build_l0(k, cell))
		else:
			slot.task = _workers.push(func() -> void: slot.build = ChunkBuilder.build(k, cell))
		_slots[cell] = slot
		running += 1
	# Every wanted chunk has a slot: full builds replace the quick levels, nearest first.
	for cell in cells:
		if running >= in_flight:
			return
		var slot: Slot = _slots[cell]
		if slot.state != &"shown" or slot.build == null or slot.build.level != 0 or slot.upgrade != null or slot.upgrade_failed:
			continue
		var up := Slot.new()
		up.cell = cell
		var k := kit
		k.focus = focus
		up.task = _workers.push(func() -> void: up.build = ChunkBuilder.build(k, cell))
		slot.upgrade = up
		running += 1


## One unit of main-thread work: one piece of a root to free, add a collider body, or show a
## chunk's meshes. False when there was nothing to do.
func _one_main_step() -> bool:
	if not _doomed.is_empty():
		var t := Time.get_ticks_usec()
		_free_piece()
		_note(&"free", t)
		return true
	var next: Slot = null
	var best := INF
	for slot: Slot in _slots.values():
		if slot.state != &"adding" and (slot.upgrade == null or slot.upgrade.state != &"adding"):
			continue
		var d := distance_to_cell(slot.cell, focus)
		if d < best:
			best = d
			next = slot
	if next == null:
		return false
	if next.state == &"shown":
		return _upgrade_step(next)
	var b := next.build
	if b.error != "":
		next.state = &"shown"
		next.shown_frame = _physics_frames
		return true
	if next.bodies_root == null:
		next.bodies_root = Node3D.new()
		next.bodies_root.name = "Solids_%d_%d" % [next.cell.x, next.cell.y]
		next.bodies_root.position = WorldOrigin.to_scene(b.centre)
		next.bodies_root.add_to_group(WorldOrigin.GROUP)
		add_child(next.bodies_root)
		return true
	if next.added < b.bodies.size():
		var t := Time.get_ticks_usec()
		next.bodies_root.add_child(b.bodies[next.added])
		next.added += 1
		_note(&"body", t)
		return true
	var t0 := Time.get_ticks_usec()
	_set_look(next)
	b.view.position = WorldOrigin.to_scene(b.centre)
	b.view.add_to_group(WorldOrigin.GROUP)
	add_child(b.view)
	_note(&"view", t0)
	next.state = &"shown"
	next.shown_frame = _physics_frames
	# A quick level is announced with its full build (`_upgrade_step`): the layers that dress a
	# shown chunk (places, stalls, the drawn ground's kerbs) wait for it.
	if b.level != 0:
		next.announced = true
		chunk_shown.emit(next.cell)
	return true


## One step of a full build replacing a shown quick level: its collider root, one body, then the
## swap in one step (the full view in, the quick view out of the tree at once, its bodies freed a
## piece a step), so the chunk is never blank and never drawn twice.
func _upgrade_step(slot: Slot) -> bool:
	var up := slot.upgrade
	var b := up.build
	if up.bodies_root == null:
		up.bodies_root = Node3D.new()
		up.bodies_root.name = "Solids_%d_%d" % [slot.cell.x, slot.cell.y]
		up.bodies_root.position = WorldOrigin.to_scene(b.centre)
		up.bodies_root.add_to_group(WorldOrigin.GROUP)
		add_child(up.bodies_root)
		return true
	if up.added < b.bodies.size():
		var t := Time.get_ticks_usec()
		up.bodies_root.add_child(b.bodies[up.added])
		up.added += 1
		_note(&"body", t)
		return true
	var t0 := Time.get_ticks_usec()
	var old := slot.build
	if old.view != null and old.view.is_inside_tree():
		old.view.get_parent().remove_child(old.view)
		_doomed.append(old.view)
	if slot.bodies_root != null:
		_doomed.append(slot.bodies_root)
	_release_later(slot)
	slot.build = b
	slot.bodies_root = up.bodies_root
	slot.added = up.added
	slot.upgrade = null
	_set_look(slot)
	b.view.position = WorldOrigin.to_scene(b.centre)
	b.view.add_to_group(WorldOrigin.GROUP)
	add_child(b.view)
	_note(&"view", t0)
	# `shown_frame` stays: the quick level's colliders stood here until now, so the area stays ready.
	slot.announced = true
	chunk_shown.emit(slot.cell)
	return true


## Takes one piece off the last doomed root (G-470). Freeing a whole chunk view in one go took
## 2–19 ms here (40 nodes, their meshes and MultiMesh buffers), removing a chunk's bodies from the
## physics space 3 ms. So:
## - a root in the scene with collider bodies loses one body a step (each leaves the space alone);
## - any other root in the scene leaves it whole (cheap: its meshes stop drawing at once, nothing
##   half-freed is ever seen, and no script under it runs again);
## - a root out of the scene is freed one leaf a step, deepest first; the leaf's mesh, MultiMesh
##   or shape is held and released on a worker at the end of the frame.
func _free_piece() -> void:
	var root: Node = _doomed.back()
	if not is_instance_valid(root):
		_doomed.pop_back()
		return
	if root.is_inside_tree():
		var last := root.get_child(root.get_child_count() - 1) if root.get_child_count() > 0 else null
		if last is CollisionObject3D:
			root.remove_child(last)
			_doomed.append(last)
		else:
			root.get_parent().remove_child(root)
		return
	var leaf := root
	while leaf.get_child_count() > 0:
		leaf = leaf.get_child(leaf.get_child_count() - 1)
	var whole := leaf == root
	_hold(leaf)
	var parent := leaf.get_parent()
	if parent != null:
		parent.remove_child(leaf)
	leaf.free()
	if whole:
		_doomed.pop_back()
		stats["freed"] += 1


## Keeps the heavy resource of a node about to be freed, for `_release_held`.
func _hold(node: Node) -> void:
	var res: Resource = null
	if node is MeshInstance3D:
		res = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D:
		res = (node as MultiMeshInstance3D).multimesh
	elif node is CollisionShape3D:
		res = (node as CollisionShape3D).shape
	if res != null:
		_held.append(res)


## Drops this frame's held resources on a worker: a shared one (a kit mesh) only loses a
## reference, a chunk's own is freed there (its server RID with it).
func _release_held() -> void:
	if _held.is_empty():
		return
	var batch := _held
	_held = []
	_workers.push(func() -> void: batch.clear(), false)


func _note(kind: StringName, since: int) -> void:
	var spent := Time.get_ticks_usec() - since
	var key := "max_%s_usec" % kind
	stats[key] = maxi(int(stats.get(key, 0)), spent)
	# This frame's count and time per kind, for the perf overlay's hitch line (G-340).
	stats["last_%s_n" % kind] = int(stats.get("last_%s_n" % kind, 0)) + 1
	stats["last_%s_usec" % kind] = int(stats.get("last_%s_usec" % kind, 0)) + spent


## True when every chunk within `radius` (default: the load distance) of a point is in the
## scene with its colliders, and a physics step has run since.
func world_ready_around(point: Vector2, radius: float = -1.0) -> bool:
	if kit == null:
		return false
	for cell in wanted(point, radius):
		var slot: Slot = _slots.get(cell)
		if slot == null or slot.state != &"shown" or slot.shown_frame >= _physics_frames:
			return false
	return true


## Waits (frame by frame, game time) until `world_ready_around(point, radius)`; at most
## `max_frames` process frames. Returns whether it became ready.
func wait_ready_around(point: Vector2, radius: float = -1.0, max_frames: int = 60 * 120) -> bool:
	_waiters.append([point, radius])
	for i in max_frames:
		if world_ready_around(point, radius):
			return true
		await get_tree().process_frame
	return world_ready_around(point, radius)


func _settle() -> void:
	for i in range(_waiters.size() - 1, -1, -1):
		var w: Array = _waiters[i]
		if world_ready_around(w[0], w[1]):
			_waiters.remove_at(i)
			area_ready.emit(w[0])


## Builds every chunk round the focus now, on the calling thread's worker pool, and adds them
## at once: for a start-up behind a loading screen or a teleport, never during play.
func fill_now() -> void:
	var guard := 0
	while not world_ready_around(focus) and guard < 100000:
		guard += 1
		_drop_far()
		_start_builds(true)
		for slot: Slot in _slots.values():
			if slot.state == &"building":
				_workers.wait(slot.task)
				_workers.take_done(slot.task, true)
				_finish(slot)
		while _one_main_step():
			pass
		if _running() == 0 and _all_shown():
			break
	_settle()
	_release_held()


func _all_shown() -> bool:
	for cell in wanted(focus):
		var slot: Slot = _slots.get(cell)
		if slot == null or slot.state != &"shown":
			return false
	return true


## Cells whose meshes are in the scene.
func shown_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for slot: Slot in _slots.values():
		if slot.state == &"shown":
			out.append(slot.cell)
	return out


func slot_state(cell: Vector2i) -> StringName:
	var slot: Slot = _slots.get(cell)
	return slot.state if slot != null else &""


## Builds of the chunks that are in the scene (shown), for passes over all of them.
func shown_builds() -> Array[ChunkBuilder.Build]:
	var out: Array[ChunkBuilder.Build] = []
	for slot: Slot in _slots.values():
		if slot.state == &"shown" and slot.build != null:
			out.append(slot.build)
	return out


func build_of(cell: Vector2i) -> ChunkBuilder.Build:
	var slot: Slot = _slots.get(cell)
	return slot.build if slot != null else null


## Chunks known to the streamer in any state, and builds still running for dropped chunks.
func slot_count() -> int:
	return _slots.size()


## Chunks building on the workers, built and waiting to be added, and jobs queued for the
## worker threads (the performance overlay, G-253).
func queue_counts() -> Vector3i:
	var building := _orphans.size()
	var adding := 0
	for slot: Slot in _slots.values():
		if slot.state == &"building":
			building += 1
		elif slot.state == &"adding":
			adding += 1
		if slot.upgrade != null:
			if slot.upgrade.state == &"building":
				building += 1
			else:
				adding += 1
	return Vector3i(building, adding, _workers.pending())


func orphan_count() -> int:
	return _orphans.size()


## Stops streaming and frees everything (waits for running builds).
func clear() -> void:
	active = false
	for slot: Slot in _slots.values():
		if slot.upgrade != null:
			if slot.upgrade.task >= 0:
				_workers.wait(slot.upgrade.task)
			if slot.upgrade.bodies_root != null:
				slot.upgrade.bodies_root.queue_free()
			_discard_unadded(slot.upgrade)
			slot.upgrade = null
		if slot.task >= 0:
			_workers.wait(slot.task)
		if slot.bodies_root != null:
			slot.bodies_root.queue_free()
		if slot.state == &"shown" and slot.build != null and slot.build.view != null:
			slot.build.view.queue_free()
		else:
			_discard_unadded(slot)
	for o in _orphans:
		_workers.wait(o.task)
		_discard_unadded(o)
	_orphans.clear()
	_slots.clear()
	for node in _doomed:
		if not is_instance_valid(node):
			continue
		if node.is_inside_tree():
			node.queue_free()
		else:
			node.free()
	_doomed.clear()
	_held.clear()


func _exit_tree() -> void:
	clear()
	_workers.stop()
