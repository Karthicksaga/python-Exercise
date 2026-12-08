extends SceneTree
## The animals in the real game (G-675, G-676): loads `main.tscn`, goes to a few places, saves
## pictures and prints draw calls, primitives and mean frame time with the animals shown and hidden.
## Needs a display; run with `--disable-vsync` so the frame times mean something:
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --disable-vsync \
##     --audio-driver Dummy --resolution 915x412 --script res://tests/tools/animals_play_shot.gd \
##     -- --out=D:/tmp-build/animals/play [--beach-only] [--kinds=a,b]

const MAIN := "res://src/app/main.tscn"
const KINDS: Array[String] = ["marina_fish_stalls", "marina_boats", "market_shed", "tea_kadai", "park"]
const FRAMES := 150

var main: Node
var out_dir := "user://animals"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	var kinds: Array[String] = KINDS.duplicate()
	if OS.get_cmdline_user_args().has("--beach-only"):
		kinds.clear()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kinds="):
			kinds.assign(arg.trim_prefix("--kinds=").split(","))
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 600:
		if main.get("state") == &"play":
			break
		if main.get("state") == &"title":
			main.call("play")
		if main.get("state") == &"failed":
			print("[animals] loading failed")
			quit(1)
			return
		await physics_frame
	var clock: Object = root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", 10.0)
	var stage := (load("res://tests/tools/animals_play_stage.gd") as GDScript).new() as Node
	root.add_child(stage)
	await stage.call("shoot", main, out_dir, kinds, FRAMES)
	quit(0)
