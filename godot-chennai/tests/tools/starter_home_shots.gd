extends SceneTree
## Screenshots and render numbers of the family home the game starts in (G-2500…G-2502): the door
## at the GO INSIDE spot, the furnished room by day and at night (TV on), the furnish editor's new
## pieces, and a close look at the wall clock and the calendar against the game's clock and date.
## Needs a display (xvfb, Compatibility):
##
##     xvfb-run -a -s "-screen 0 1830x824x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/starter_home_shots.gd -- --out=/tmp/shots/starter
##
## Goes in by GO INSIDE like a player (the missions HUD's button), in game time, on a throwaway save.
## Prints "starter_shot <name> draw_calls=… primitives=…" for each picture.

const MAIN := "res://src/app/main.tscn"

var main: Node
var layer: Node
var out := "user://starter"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _shot(name: String, settle: int = 10) -> void:
	for i in settle:
		await process_frame
	var image := root.get_texture().get_image()
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var path := "%s_%s.png" % [out, name]
	print("starter_shot %s draw_calls=%d primitives=%d (%dx%d) %s" % [name, draws, prims, image.get_width(), image.get_height(), error_string(image.save_png(path))])


func _wait_for(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
	return false


## Anything drawn in 3D while inside that is not the room (a stray of the street would show through).
func _list_strays(interior: Node3D) -> void:
	var n := 0
	for node in root.find_children("*", "VisualInstance3D", true, false):
		var v := node as VisualInstance3D
		if not v.is_visible_in_tree() or interior.is_ancestor_of(v):
			continue
		if v is Light3D:
			continue
		n += 1
		if n <= 10:
			print("starter_stray %s" % v.get_path())
	print("starter_strays %d" % n)


func _fail(why: String) -> void:
	printerr(why)
	quit(1)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.DEFAULT_PATH))
	await process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	if not await _wait_for(func() -> bool: return main.get("state") == &"title", 60 * 180):
		_fail("no title")
		return
	main.call("play")
	await _frames(60)
	layer = main.get("homes")
	var missions: Node = main.find_child("MissionsLayer", false, false)
	var session: MissionSession = missions.get("session")
	var place := session.content.place("home")
	var spot := Vector2(float(place["x"]), float(place["z"]))
	var rig: Node = main.get("rig")
	var world: Node = main.get("world")
	var origin := root.get_node("/root/WorldOrigin")
	var clock: GameClock = root.get_node("/root/GameLoop").get("clock")
	clock.hour = 10.0
	rig.call("place", origin.call("to_scene", spot, 0.3), 0.0)
	world.call("look_at_world", spot, 0.0)
	await world.call("wait_ready_around", spot, 60.0)
	if not await _wait_for(func() -> bool: return layer.get("ready_to_use") == true and (layer.get("sites") as Dictionary).has("home"), 60 * 40):
		_fail("the starting home was not found")
		return
	var site: Object = (layer.get("sites") as Dictionary)["home"]
	var stand: Vector2 = site.get("stand")
	var normal: Vector2 = site.get("normal")
	var yaw_in: float = site.get("yaw_in")
	# 1. The door from the street, a few metres out, with GO INSIDE on the screen.
	var back := stand + normal * 4.0 - Vector2(-normal.y, normal.x) * 1.2
	rig.call("place", origin.call("to_scene", back, 0.05), yaw_in)
	await _frames(60)
	rig.call("place", origin.call("to_scene", spot, 0.05), yaw_in)
	await _frames(60)
	await _shot("1_door_go_inside")
	# 2. GO INSIDE: in through the door.
	var hud: Node = missions.get("hud")
	(hud.get("inside_button") as Button).pressed.emit()
	if not await _wait_for(func() -> bool: return layer.get("interior") != null and layer.get("_busy") == false, 60 * 30):
		_fail("never got inside")
		return
	var interior: Node3D = layer.get("interior")
	await _wait_for(func() -> bool: return (interior.get("walker") as HomeWalker).arrived(), 60 * 10)
	clock.hour = 10.0 + 10.0 / 60.0
	await _frames(40)
	await _shot("2_inside_day")
	_list_strays(interior)
	print("starter_shot clock=%s hands_minute=%d date=%s room_triangles=%d" % [clock.text(), int(interior.get("hands_minute")), interior.get("date"), int(interior.get("triangles"))])
	# 3. Night, the TV on.
	clock.hour = 21.5
	interior.call("set_tv", true)
	await _frames(40)
	await _shot("3_inside_night_tv")
	# 4. The furnish editor on the Bedroom tab (the new pieces).
	clock.hour = 10.0
	layer.call("set_editing", true)
	var home_hud: Node = layer.get("hud")
	home_hud.call("show_category", "Bedroom")
	await _frames(30)
	await _shot("4_editor_bedroom")
	home_hud.call("show_category", "Pooja and decor")
	await _frames(10)
	await _shot("5_editor_pooja")
	layer.call("set_editing", false)
	# 6. Close looks: the wall clock at 15:20 and the pooja corner, the camera held still.
	clock.hour = 15.0 + 20.0 / 60.0
	await _frames(20)
	(layer.get("hud") as CanvasLayer).visible = false
	interior.set_process(false)
	var cam: Camera3D = interior.get("camera")
	var room: HomeRoom = interior.get("room")
	cam.global_position = interior.to_global(Vector3(7.0, 1.6, 2.9))
	cam.look_at(interior.to_global(Vector3(7.1, 1.4, 0.0)), Vector3.UP)
	await _shot("6_close_clock_pooja")
	cam.global_position = interior.to_global(Vector3(2.2, 1.5, 2.6))
	cam.look_at(interior.to_global(Vector3(0.0, 1.4, 1.2)), Vector3.UP)
	await _shot("7_close_calendar_cot")
	cam.global_position = interior.to_global(Vector3(float(room.width) - 0.6, 1.6, float(room.depth) - 0.3))
	cam.look_at(interior.to_global(Vector3(2.5, 0.6, 1.0)), Vector3.UP)
	await _shot("8_from_the_door")
	interior.set_process(true)
	(layer.get("hud") as CanvasLayer).visible = true
	# Out again.
	layer.call("leave")
	if not await _wait_for(func() -> bool: return layer.get("phase") == &"street" and layer.get("_busy") == false, 60 * 30):
		_fail("never got out")
		return
	await _frames(60)
	await _shot("9_back_at_the_door")
	await _frames(150)
	await _shot("10_door_shut_behind")
	var cam3: Camera3D = root.get_viewport().get_camera_3d()
	var body: Node3D = rig.get("body")
	print("starter_out body=%s cam=%s cam_path=%s door=%s stand=%s normal=%s yaw_out=%.2f" % [origin.call("to_world", body.global_position), origin.call("to_world", cam3.global_position), cam3.get_path(), site.get("door"), stand, normal, float(site.get("yaw_out"))])
	quit(0)
