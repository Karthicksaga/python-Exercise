extends SceneTree
## Review evidence for the carjack (G-1460, suggestion 2026-12-07 enter/exit, option A): plays
## carjacks in the real game (`main.tscn`) and writes frame sequences from the game camera and from a
## camera standing beside the car, a contact sheet per take, and the beats' timings and distances.
## Not a test. Compatibility renderer, a fresh APPDATA (it plays a new game), the heavy slot:
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --fixed-fps 60 \
##       --script res://tests/tools/carjack_shots.gd -- --out=<scratch> [--only=car_run,bike_run,...]
##
## Takes: car_run, car_plead, car_fight, car_chase, auto_run, bike_run, parked_car.

const RUNNER := "res://tests/tools/carjack_shots_runner.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
