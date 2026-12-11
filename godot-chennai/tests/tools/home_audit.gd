extends SceneTree
## Audits every home for sale as the city draws it (G-2480) and prints one row each: the footprint
## against the carriageways, the door on the drawn wall, the standing spot, the board, the road the
## door faces, and the building pack. Also checks the content's own "Home" place (GO INSIDE).
##     godot --headless --path . --script res://tests/tools/home_audit.gd [-- --before] [-- --at=x,z]
## `--before`: doors on the raw OSM outline, as before G-2480. `--time`: what one lookup costs (raw vs drawn). `--at=x,z --radius=r`: audit every
## house round a point instead (to choose replacement listings), best first.

## The work is in `home_audit_run.gd`, loaded once the tree is up: it names classes that use the
## autoloads (`WorldOrigin`), which a `--script` main script cannot compile against.

func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	await process_frame
	var runner: Object = (load("res://tests/tools/home_audit_run.gd") as GDScript).new()
	runner.call("run", OS.get_cmdline_user_args())
	quit(0)
