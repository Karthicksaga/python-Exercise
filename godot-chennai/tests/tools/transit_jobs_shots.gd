extends SceneTree
## Screenshots of the bus and train side jobs and of stealing a bus (G-615…G-619) in the real
## game, for the `chennai-game-design` review (Compatibility renderer; write them to a scratch
## folder, never the repository):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/transit_jobs_shots.gd -- --out=D:/tmp-build/transit/shot
##
## Writes <out>_card.png (the Guindy depot's plate card), <out>_bus_stop.png (the job's bus in the
## bay at Guindy, doors open, the job panel counting people on), <out>_bus_road.png (between
## stops), <out>_steal.png (a bus just taken, its passengers running) and <out>_train.png (the
## train job from the cab at the first platform). Use a fresh APPDATA (it plays a new game).

const RUNNER := "res://tests/tools/transit_jobs_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://transit"
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		# --only=train: just the train job's pictures (a third of the run).
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.set(&"only", only)
	await runner.call(&"run", out)
	quit()
