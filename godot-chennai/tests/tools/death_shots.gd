extends SceneTree
## Screenshots of the respawn flow (G-1170) for the `chennai-game-design` §7 review: the knock-out's
## fall (slow motion, vignette, title), its panel, the wake-up at the hospital, BUSTED, and the
## opening's wake-up, in English and Tamil. Compatibility renderer; write to a scratch folder,
## never the repository:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/death_shots.gd -- --out=C:/scratch/death/d915
##
## Writes <out>_ko_fall.png, _ko_panel.png, _ko_panel_ta.png, _ko_wake.png, _busted.png,
## _busted_ta.png, _opening.png on a flat test ground with the hero figure (no city: the overlays
## and the figure are what is reviewed here). Uses throwaway saves; waits in frames.

const RUNNER := "res://tests/tools/death_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://death"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run", out)
