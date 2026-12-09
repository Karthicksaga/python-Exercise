class_name ThreadedLoads
extends RefCounted
## Threaded resource loads, at most `in_flight_limit()` at once (decision G-1153). Same calls as
## `ResourceLoader.load_threaded_request / _get_status / _get`, from the main thread only:
##
##     ThreadedLoads.request(path)
##     while ThreadedLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
##         await get_tree().process_frame
##     var scene := ThreadedLoads.take(path) as PackedScene
##
## Why: Godot 4.7.2's Forward Mobile renderer deadlocks when every worker-pool thread is inside a
## threaded load that builds a mesh while the main thread compiles a new shader version. The main
## thread (`RenderingServer.draw` → `MaterialData.update_parameters` → `ShaderRD._compile_version_end`)
## holds the shader version's mutex and waits for its compile group task on the pool; each loading
## thread (`ArrayMesh._set_surfaces` → `RenderForwardMobile.mesh_generate_pipelines` →
## `ShaderRD.version_is_valid`) waits for that mutex, so the compile tasks never get a thread. On the
## POCO M6 Pro (8 pool threads) the 28 animal models requested at once froze the start for good
## (native stacks of 7 Dec 2026 in `docs/handoff.md`). With a few loads at a time the pool always has
## free threads for the compile. A queued path reports THREAD_LOAD_IN_PROGRESS until it has run.

## Loads let into the pool at once: on a phone 2 (1 with 4 cores or fewer); elsewhere half the cores
## (the deadlock needs every pool thread inside a load, so half always leaves room; desktops keep
## loading about as fast as before, owner's rule of 7 Dec: mobile-only shortcuts).
static func in_flight_limit() -> int:
	var cores := OS.get_processor_count()
	if OS.has_feature("mobile"):
		return 1 if cores <= 4 else 2
	return maxi(2, cores / 2)


static var _queue: PackedStringArray = PackedStringArray()
static var _hints: Dictionary[String, String] = {}
## Paths handed to the ResourceLoader and not yet taken: their last status this frame.
static var _flight: Dictionary[String, int] = {}
static var _polled_frame: int = -1
## Requests not yet matched by a `take`, and what the loader handed over while others still wait.
static var _users: Dictionary[String, int] = {}
static var _got: Dictionary[String, Resource] = {}
static var _req_frame: Dictionary[String, int] = {}
## Loads started through here (tests and the boot log).
static var started: int = 0


static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Queues a threaded load; each request is matched by one `take` (like the ResourceLoader's). A path
## already queued, running or loaded and not yet taken by everyone is not loaded twice.
## OK, or ERR_FILE_NOT_FOUND when there is no such resource.
static func request(path: String, type_hint: String = "") -> Error:
	if _flight.has(path) or _queue.has(path):
		_users[path] = int(_users.get(path, 1)) + 1
		return OK
	if not ResourceLoader.exists(path, type_hint):
		return ERR_FILE_NOT_FOUND
	_users[path] = 1
	_queue.append(path)
	_hints[path] = type_hint
	_req_frame[path] = Engine.get_process_frames()
	_pump()
	return OK


## Like `ResourceLoader.load_threaded_get_status`; IN_PROGRESS while still queued, INVALID_RESOURCE
## for a path never requested (or already taken).
static func status(path: String) -> ResourceLoader.ThreadLoadStatus:
	_pump()
	if _queue.has(path):
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if not _flight.has(path):
		return ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	return _flight[path] as ResourceLoader.ThreadLoadStatus


## True once the path has finished (loaded or failed) and can be taken.
static func is_done(path: String) -> bool:
	var s := status(path)
	return s != ResourceLoader.THREAD_LOAD_IN_PROGRESS


## The loaded resource (null when it failed). Call once `status` is no longer IN_PROGRESS; a path
## still queued is started and waited for here (it blocks: tools and tests only).
static func take(path: String) -> Resource:
	if _queue.has(path):
		_queue.remove_at(_queue.find(path))
		_start(path)
	if not _flight.has(path):
		return null
	if not _got.has(path):
		_got[path] = ResourceLoader.load_threaded_get(path)
		_flight[path] = ResourceLoader.THREAD_LOAD_LOADED if _got[path] != null else ResourceLoader.THREAD_LOAD_FAILED
	var res: Resource = _got[path]
	var left := int(_users.get(path, 1)) - 1
	if left <= 0:
		_flight.erase(path)
		_hints.erase(path)
		_got.erase(path)
		_users.erase(path)
		_req_frame.erase(path)
	else:
		_users[path] = left
	_pump()
	return res


## Loads queued or running now.
static func pending() -> int:
	return _queue.size() + _running()


## Polls the running loads once a frame (a second poll of a path in one frame makes the loader sync
## the rendering server) and lets queued ones in while there is room.
static func _pump() -> void:
	var frame := Engine.get_process_frames()
	if frame != _polled_frame:
		_polled_frame = frame
		for p: String in _flight:
			if _flight[p] == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_flight[p] = ResourceLoader.load_threaded_get_status(p)
	while not _queue.is_empty() and _running() < in_flight_limit():
		var p := _queue[0]
		if _headless() and frame <= int(_req_frame.get(p, -1)):
			break
		_queue.remove_at(0)
		_start(p)
		if _headless():
			break


static func _start(path: String) -> void:
	if _headless():
		var res := ResourceLoader.load(path, str(_hints.get(path, "")))
		_got[path] = res
		_flight[path] = ResourceLoader.THREAD_LOAD_LOADED if res != null else ResourceLoader.THREAD_LOAD_FAILED
		started += 1
		return
	var err := ResourceLoader.load_threaded_request(path, str(_hints.get(path, "")))
	_flight[path] = ResourceLoader.THREAD_LOAD_IN_PROGRESS if err == OK else ResourceLoader.THREAD_LOAD_FAILED
	started += 1


static func _running() -> int:
	var n := 0
	for p: String in _flight:
		if _flight[p] == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			n += 1
	return n
