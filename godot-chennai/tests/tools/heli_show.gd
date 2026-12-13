extends SceneTree
## Pictures, frame sequences and numbers of the player's helicopter in the real city: the rotor
## turning (chase camera and from the street) and a flight at full speed into a building wall (does
## it crash, the fire, the wreck). For the `chennai-game-design` §7 review; not a test. Needs a
## display; writes to a scratch folder, never the repository:
##
##     godot --path . --audio-driver Dummy --resolution 915x412 --fixed-fps 30 \
##       --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --script res://tests/tools/heli_show.gd -- --out=C:/scratch/heli/run [--preset=low] [--frames=90]
##
## `--fixed-fps 30` gives every frame the same 1/30 s (what a phone at 30 FPS shows), so a frame
## sequence is a faithful video (assemble with ffmpeg at the same rate). Prints `[heli]` lines.

const RUNNER := "res://tests/tools/heli_show_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	runner.call(&"run")
