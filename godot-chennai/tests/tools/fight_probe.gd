extends SceneTree
## Plays the owner's combat complaints of 7 Dec 2026 in the real game (`main.tscn`) and prints what
## happens: punching walkers and crowd adults again and again (who is offered to the rules, whether
## the swing reaches, the band each blow gives, knock-down and death), and a carjack where the
## pulled driver fights back (whether the player's presses reach the duel, what the player's figure
## does when no button is pressed, how long the duel lasts). Not a test:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/fight_probe.gd
##
## Use a fresh APPDATA (it plays a new game). Waits in game time; loading takes minutes.
## `-- --only=civilians|carjack|gun` runs one part.

const RUNNER := "res://tests/tools/fight_probe_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
