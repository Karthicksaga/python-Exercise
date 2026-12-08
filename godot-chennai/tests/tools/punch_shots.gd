extends SceneTree
## Screenshots of a punch combo (G-1300…G-1303) for the `chennai-game-design` §7 review: the
## player's whole HIT chain (jab, cross, hook, uppercut, the finishing front kick) on one of stage
## 7's thugs, on the fight ground with the real combat wiring, each blow at its wind-up, the moment
## it lands (inside its hit-stop) and the reaction after. Compatibility renderer; write the pictures
## to a scratch folder, never the repository. A HEAVY slot run (it renders):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/punch_shots.gd -- --out=<scratch>/punch
##
## Writes <out>/punch_<n>_<move>_{windup,contact,reaction}.png, punch_6_down.png (the finisher's
## knockdown) and punch_7_up.png (up again), and prints the hit-stop's frames and the time scale.

const RUNNER := "res://tests/tools/punch_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://punch"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run", out)
