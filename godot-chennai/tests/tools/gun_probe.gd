extends SceneTree
## Measures where the player's shots start against the gun in the hand (G-1031), headless:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/gun_probe.gd
##
## The work is in `gun_probe_body.gd`, loaded once the autoloads exist.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var body := (load("res://tests/tools/gun_probe_body.gd") as GDScript).new() as Node
	root.add_child(body)
