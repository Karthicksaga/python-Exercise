extends SceneTree
## Collision audit (owner, 7 Dec 2026: "In some places I am going inside, my legs and arms are going
## inside the home ... Some places the car is just going inside, like all the props"). Not a test:
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/collision_audit.gd -- [--mode=city|body] [--places=start,george_town] [--radius=40]
##
## - `city` (default): streams the city (the game's `CityWorld`: buildings, the Blender pack,
##   landmarks, hospitals, street furniture, signage) and the street dressing layer at each place,
##   then measures with `CollisionCoverage` which drawn surfaces in the body band have no collider or
##   one smaller than the drawing, per kind of thing (street objects are named after the nearest
##   planned item: pole kinds, shelters, props, mapped objects, railings, signs...). Also prints the
##   colliders the chunks hold (bodies, shapes, trimesh triangles) and the physics step time with
##   the chunks in.
## - `body`: the player's drawn body against the collision cylinder (radius
##   `PlayerController.RADIUS`): how far the skinned vertices reach from its axis standing, walking
##   and running in the open, and how deep they go into a wall when the stick pushes at 90, 60 and 30
##   degrees to it, walking and running.
##
## `--before` switches the G-1450 fixes off (`ChunkBuilder.Kit.prop_colliders`, the dressing's
## colliders, `PlayerController.keep_clear`) for a before and after comparison in one build.
## Waits in game time. Prints lines starting with `[collide]`.

const RUNNER := "res://tests/tools/collision_audit_run.gd"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var runner: Node = (load(RUNNER) as GDScript).new()
	root.add_child(runner)
	await runner.call(&"run")
	quit()
