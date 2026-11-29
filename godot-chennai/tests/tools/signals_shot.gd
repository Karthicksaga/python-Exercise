extends SceneTree
## Photographs the traffic-signal heads in the real game (see signals_stage.gd), the box heads beside
## each artist model (G-770). Not a test.
##
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy ##     --resolution 915x412 --script res://tests/tools/signals_shot.gd -- --out=D:/tmp-build/fragments/signals/shots ##     [--models=,mast_kunkun,kerb_ferreira,kerb_sinowatcher] [--hours=12,21.5]
##
## "" in --models is the box heads. Loading the game takes minutes; one load serves every shot.

const MAIN := "res://src/app/main.tscn"
const STAGE := "res://tests/tools/signals_stage.gd"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://signals")
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 600:
		if main.get("state") == &"title":
			break
		await physics_frame
	main.call("play")
	for i in 60 * 600:
		if main.get("state") == &"play":
			break
		await physics_frame
	print("signals_shot: playing")
	var stage: Node = (load(STAGE) as GDScript).new()
	root.add_child(stage)
	await stage.call("shoot", main, out, _arg("models", ",mast_kunkun,kerb_ferreira,kerb_sinowatcher").split(","), _arg("hours", "12,21.5").split(","))
	quit(0)
