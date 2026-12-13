class_name BootLog
extends RefCounted
## The start-up log (decision G-1020): one line per loading stage with the time since the process
## started, the phone's free memory, the game's own memory and the video memory, written to
## `user://boot.log` and flushed line by line, so a start that hangs or is killed by Android still
## leaves its last line on the phone. The previous start's log is kept as `user://boot.prev.log`.
## Every line is also printed as "[boot] +12.3 s ..." (logcat tag `godot`); none of them reads
## "[boot] play", "[boot] title" or "[boot] failed", which the smoke test waits for.
##
## Thread-safe: `Main`'s frame watchdog writes from its own thread. Video memory is read only on the
## main thread (the renderer's monitor is not thread-safe).

const PATH := "user://boot.log"
const PREV_PATH := "user://boot.prev.log"
## Lines kept in memory for the Settings row and the copy (a start writes about 40).
const KEEP := 400

static var _lock := Mutex.new()
static var _file: FileAccess = null
static var _lines := PackedStringArray()
static var _path: String = PATH
## The last stage named by `mark` (the watchdog repeats it when the main loop stalls).
static var last_stage: String = ""
## Lines marked before `begin` (the first scene, while the game's scripts compile): `begin` writes them first.
static var _early := PackedStringArray()


## Starts the log of this start: the previous one moves to `prev_path`. Tests pass their own paths.
static func begin(path: String = PATH, prev_path: String = PREV_PATH) -> void:
	_lock.lock()
	if _file != null:
		_file.close()
		_file = null
	_lines.clear()
	_path = path
	last_stage = ""
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(prev_path):
			DirAccess.remove_absolute(prev_path)
		DirAccess.rename_absolute(path, prev_path)
	_file = FileAccess.open(path, FileAccess.WRITE)
	for line in _early:
		_lines.append(line)
		if _file != null:
			_file.store_line(line)
	_early.clear()
	if _file != null:
		_file.flush()
	_lock.unlock()


## One line: "+12.345 s | avail 2,113 MB | game 412 MB | vram 230 MB | what". `stage` true makes it
## the stage the watchdog names when the main loop stalls.
static func mark(what: String, stage: bool = true) -> String:
	var line := "+%.3f s | %s | %s" % [Time.get_ticks_msec() / 1000.0, memory_text(), what]
	_lock.lock()
	if stage:
		last_stage = what
	_lines.append(line)
	if _lines.size() > KEEP:
		_lines.remove_at(0)
	if _file != null:
		_file.store_line(line)
		_file.flush()
	_lock.unlock()
	print("[boot] " + line)
	return line


## A line before the log of this start is open (`begin` comes from Main, which the first scene is still
## loading): printed now, kept and written first by the next `begin`.
static func early(what: String) -> void:
	var line := "+%.3f s | %s | %s" % [Time.get_ticks_msec() / 1000.0, memory_text(), what]
	_lock.lock()
	_early.append(line)
	_lock.unlock()
	print("[boot] " + line)


## Free memory of the device, the engine's own allocations and, on the main thread, video memory.
static func memory_text() -> String:
	var info := OS.get_memory_info()
	var avail: Variant = info.get("available", -1)
	var parts := PackedStringArray()
	parts.append("avail %s" % mb(int(avail) if (avail is int or avail is float) else -1))
	parts.append("game %s" % mb(OS.get_static_memory_usage()))
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		parts.append("vram %s" % mb(int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))))
	return " | ".join(parts)


static func mb(bytes: int) -> String:
	return "?" if bytes < 0 else "%d MB" % roundi(bytes / 1048576.0)


## This start's lines so far (oldest first).
static func lines() -> PackedStringArray:
	_lock.lock()
	var out := _lines.duplicate()
	_lock.unlock()
	return out


static func text() -> String:
	return "\n".join(lines())


## The last line of a log file ("" when there is none): what the previous start did last.
static func last_line_of(path: String = PREV_PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var all := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	return all[all.size() - 1].strip_edges() if not all.is_empty() else ""


## The stage part of a log line ("+12.3 s | avail … | what" → "what").
static func stage_of(line: String) -> String:
	var cut := line.rfind(" | ")
	return line.substr(cut + 3) if cut >= 0 else line


## Closes the file (the lines stay readable in memory).
static func close() -> void:
	_lock.lock()
	if _file != null:
		_file.close()
		_file = null
	_lock.unlock()
