extends SceneTree
## Screenshots of the real game (`main.tscn`: the city, parked vehicles, missions, the player,
## traffic and people) at the default start, a few seconds apart once play has begun, so the
## streets have filled. Needs a display (the Compatibility renderer on a desktop; xvfb in CI):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 915x412 --script res://tests/tools/play_shot.gd \
##       -- --out=res://tests/out/shots/play --at=8,25,45
##
## Saves <out>_<seconds>.png for each entry of --at (game seconds after play began). Waits in
## game time; loading itself can take minutes on a slow machine.
##
## --character=<cast id> starts the game as that person (written to the save as CHARACTER would; set
## APPDATA/XDG_DATA_HOME to a scratch folder so the real save is not touched); --walk holds "forward" from
## the first shot on, so the later shots show the player walking.
##
## --quality=low|medium|high pins the preset (default: auto-detect) so a review shot can show a
## level other than what the running machine would pick on its own (xvfb's software GPU auto-detects Low).

const MAIN := "res://src/app/main.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://play")
	var ats := _arg("at", "8,25,45").split(",")
	await process_frame
	var character := _arg("character", "")
	if character != "":
		var wiring: GDScript = load("res://src/app/character_wiring/character_wiring.gd")
		var save: GDScript = load("res://src/missions/save_store.gd")
		var path := String(save.get_script_constant_map()["DEFAULT_PATH"])
		print("play_shot: as %s: %s" % [character, error_string(int(wiring.call("write_choice", path, character, 0)))])
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	var quality_arg := _arg("quality", "")
	if quality_arg != "":
		var p: int = ["low", "medium", "high"].find(quality_arg)
		if p >= 0:
			QualitySettings.shared().set_preset(p)
	# The title shows once loading is done; press PLAY.
	for i in 60 * 600:
		var state: StringName = main.get("state")
		if state == &"title":
			break
		await physics_frame
	main.call("play")
	for i in 60 * 600:
		var state: StringName = main.get("state")
		if state == &"play":
			break
		await physics_frame
	print("play_shot: playing")
	# --hour=H sets the game clock (22 for night); --rain starts steady rain at once (night look review).
	var hour_arg := _arg("hour", "")
	if hour_arg != "":
		var clock: Object = root.get_node("GameLoop").get("clock")
		clock.set("hours_per_second", 0.0)
		clock.set("hour", float(hour_arg))
	if OS.get_cmdline_user_args().has("--rain"):
		root.get_node("Weather").call("set_raining", true, true, false)
	var elapsed := 0.0
	for s in ats:
		var want := float(s)
		while elapsed < want:
			await physics_frame
			elapsed += 1.0 / 60.0
		await process_frame
		await process_frame
		if OS.get_cmdline_user_args().has("--walk"):
			Input.action_press(&"player_forward")
		var path := "%s_%ds.png" % [out, int(want)]
		var image := root.get_texture().get_image()
		var err := image.save_png(path)
		print("play_shot %s (%dx%d): %s" % [path, image.get_width(), image.get_height(), error_string(err)])
	quit(0)
