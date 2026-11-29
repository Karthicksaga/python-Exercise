extends SceneTree
## Measures when the wanted level rises after stealing a vehicle in the real game (`main.tscn`):
## a street-parked car and a traffic car (carjacking), each taken away from the police, with the
## bystanders near the scene counted. Prints every `Wanted.raised` with the game time since the
## theft and the call stack, and the stars over the following game seconds. Not a test:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/theft_star_probe.gd
##
## Use a fresh APPDATA (it plays a new game). Waits in game time; loading takes minutes.

const RUNNER := "res://tests/tools/theft_star_probe_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
