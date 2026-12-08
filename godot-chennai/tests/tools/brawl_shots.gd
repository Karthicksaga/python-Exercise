extends SceneTree
## Screenshots of a street fight with the hard cases and their props (G-1600…G-1603) for the
## `chennai-game-design` §7 review, and the fight's main-thread cost against plain street fighters.
## Not a test. Compatibility renderer; write to a scratch folder, never the repository:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/brawl_shots.gd -- --out=<scratch>/b915
##
## Writes <out>_taunt.png (three rowdies squaring up), <out>_tell.png (a fighter winding up a prop
## swing, the tell over him), <out>_swing.png (the player swinging a frying pan), <out>_down.png (a
## knocked-out rowdy, his cash and his prop on the ground). Prints the combat step's cost idle, with
## two plain fighters and with three hard cases. Uses a throwaway save; waits in game time.

const RUNNER := "res://tests/tools/brawl_shots_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://brawl"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run", out)
