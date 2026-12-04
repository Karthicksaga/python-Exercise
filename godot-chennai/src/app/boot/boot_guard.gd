class_name BootGuard
extends RefCounted
## Notices starts that never finished loading and makes the next one safer (decision G-1021).
##
## Each start writes "loading" to `user://boot_state.cfg` before any work and "ok" once the title
## or play is reached ("failed" when the failure screen is shown). A start that finds "loading"
## left behind knows the one before it crashed, hung or was killed while loading: that start is
## counted, and from the first one in a row the game starts SAFE (Low graphics held for the run, the
## title stays at the player instead of streaming a faraway spot, the loading film holds still).
##
## On Android it also arms the renderer fallback (G-1022): from the first unfinished start it writes
## `user://renderer.cfg`, which `project.godot` names in `application/config/project_settings_override`,
## asking for the Compatibility renderer (OpenGL ES 3). The file takes effect only at the next start,
## and a safe start that reaches the title removes it again: the game changes renderer only after
## two starts in a row did not finish on the Mobile (Vulkan) renderer. A renderer the player picks
## on the title's SETTINGS is the same file, written by hand. Godot's own switch
## (`rendering/rendering_device/fallback_to_opengl3`, on) covers phones without Vulkan; this covers
## phones whose Vulkan driver starts and then fails.
##
## Pure file logic, no nodes; `Main` owns one. Tests give their own paths and `can_switch`.

const STATE_PATH := "user://boot_state.cfg"
## Must match `application/config/project_settings_override` in project.godot.
const RENDERER_PATH := "user://renderer.cfg"
const GL := "gl_compatibility"
## Unfinished starts in a row before a start is safe.
const SAFE_AFTER := 1

var state_path: String = STATE_PATH
var renderer_path: String = RENDERER_PATH
## Unfinished starts in a row before this one (0: the last start reached the title or play).
var unfinished: int = 0
## The previous start's last log line when it did not finish, else "".
var previous_stage: String = ""
## Whether the renderer can be changed by the file (Android; tests set it).
var can_switch: bool = false
## The rendering method this start runs on (`RenderingServer.get_current_rendering_method`).
var renderer: String = ""
## This start wrote the fallback file itself (removed again if it finishes).
var armed: bool = false
## The renderer file was written by the fallback (not chosen by the player).
var auto_gl: bool = false


## Reads the last start's state and records that this one is loading. `previous_line`: the last
## line of the previous start's log (`BootLog.last_line_of`).
static func open(current_renderer: String, switchable: bool, previous_line: String = "", state: String = STATE_PATH, renderer_file: String = RENDERER_PATH) -> BootGuard:
	var g := BootGuard.new()
	g.state_path = state
	g.renderer_path = renderer_file
	g.renderer = current_renderer
	g.can_switch = switchable
	var cfg := ConfigFile.new()
	var had := cfg.load(state) == OK
	var last := String(cfg.get_value("boot", "state", "ok")) if had else "ok"
	var count := int(cfg.get_value("boot", "unfinished", 0)) if had else 0
	g.auto_gl = bool(cfg.get_value("boot", "auto_gl", false)) if had else false
	g.unfinished = count + 1 if last == "loading" else 0
	if g.unfinished > 0:
		g.previous_stage = BootLog.stage_of(previous_line) if previous_line != "" else String(cfg.get_value("boot", "stage", ""))
	if g.unfinished >= SAFE_AFTER and g.can_switch and current_renderer != GL and not g.gl_chosen():
		g.armed = g.write_renderer(GL)
		if g.armed:
			g.auto_gl = true
	g._save("loading")
	return g


## This start is a safe one: the one before it did not finish.
func safe_start() -> bool:
	return unfinished >= SAFE_AFTER


## This start runs on OpenGL because Vulkan starts did not finish (for the loading screen's note).
func fell_back() -> bool:
	return renderer == GL and auto_gl and gl_chosen()


## The stage the game is in now, saved so a killed start leaves it even without the log.
func note_stage(stage: String) -> void:
	var cfg := _read()
	cfg.set_value("boot", "stage", stage)
	cfg.save(state_path)


## The title, play or the failure screen was reached: this start finished.
func reached(state_name: StringName) -> void:
	if state_name == &"title" or state_name == &"play":
		if armed:
			# The safe start made it on this renderer: no reason to leave it.
			remove_renderer()
			armed = false
			auto_gl = false
		unfinished = 0
		_save("ok")
	elif state_name == &"failed":
		unfinished = 0
		_save("failed")


## True when the renderer file asks for OpenGL (from the next start on, or now).
func gl_chosen() -> bool:
	if not FileAccess.file_exists(renderer_path):
		return false
	var cfg := ConfigFile.new()
	return cfg.load(renderer_path) == OK and String(cfg.get_value("rendering", "renderer/rendering_method", "")) == GL


## The player's choice on the title's SETTINGS (Android): OpenGL or the project's renderer, from the
## next start.
func choose_gl(on: bool) -> void:
	armed = false
	auto_gl = false
	if on:
		write_renderer(GL)
	else:
		remove_renderer()
	_save(String(_read().get_value("boot", "state", "ok")))


## Writes the project settings override for `method` (both the base key and the mobile feature's,
## which the engine defines and which wins on phones).
func write_renderer(method: String) -> bool:
	var f := FileAccess.open(renderer_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_line("; Written by the game (BootGuard, G-1022): the renderer from the next start.")
	f.store_line("config_version=5")
	f.store_line("")
	f.store_line("[rendering]")
	f.store_line("")
	f.store_line("renderer/rendering_method=\"%s\"" % method)
	f.store_line("renderer/rendering_method.mobile=\"%s\"" % method)
	f.close()
	return true


func remove_renderer() -> void:
	if FileAccess.file_exists(renderer_path):
		DirAccess.remove_absolute(renderer_path)


func _read() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(state_path)
	return cfg


func _save(state_name: String) -> void:
	var cfg := _read()
	cfg.set_value("boot", "state", state_name)
	cfg.set_value("boot", "unfinished", unfinished)
	cfg.set_value("boot", "auto_gl", auto_gl)
	cfg.set_value("boot", "renderer", renderer)
	cfg.save(state_path)
