extends SceneTree
## The built hospitals in the real game (G-1350, G-1351): boots `main.tscn`, knocks the player out
## near each hospital, presses WAKE UP and screenshots the wake spot as the game shows it, then the
## hospital from the street and from above. Prints where the player was put and whether that is
## outside every building. Needs a display (heavy slot); write to a scratch folder:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/hospital_shots.gd -- \
##       --out=<folder>/hosp

const RUNNER := "res://tests/tools/hospital_shots_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://hospital"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run", out)
