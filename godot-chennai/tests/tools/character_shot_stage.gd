extends Node
## The work of `character_shot.gd` (see there).


func run(args: PackedStringArray) -> void:
	var out_dir := "user://char"
	var picks := PackedStringArray([PlayerCast.HERO, "homemaker", "auto-driver"])
	var tint := 0
	var lock := ""
	var tag := "%dx%d" % [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]
	for a in args:
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--picks="):
			picks = a.trim_prefix("--picks=").split(",")
		elif a.begins_with("--tint="):
			tint = a.trim_prefix("--tint=").to_int()
		elif a == "--lang=ta":
			Tr.set_mode(Tr.Mode.TAMIL)
		elif a == "--lock":
			lock = "char.lock.vehicle"
		elif a.begins_with("--name="):
			tag = a.trim_prefix("--name=")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var w := CharacterWiring.new()
	w.save_path = "user://character-shot.json"
	add_child(w)
	await get_tree().process_frame
	w.screen.reduced_motion = true
	if lock != "":
		w.screen.open(PlayerCast.HERO, 0, "char.choose", lock)
	else:
		w.open_for_new_game()
	for id in picks:
		w.screen.pick(id)
		w.screen.set_tint(tint)
		var loaded := false
		for i in 900:
			await get_tree().process_frame
			var m := w.screen.preview_model()
			if m != null and m.visible and not (w.screen.find_child("Loading", true, false) as Control).visible:
				loaded = true
				break
		for i in 40:
			await get_tree().process_frame
		var image := get_viewport().get_texture().get_image()
		var path := out_dir.path_join("character_%s_%s_t%d%s.png" % [tag, id, tint, "_ta" if Tr.mode == Tr.Mode.TAMIL else ""])
		var err := image.save_png(path)
		print("character shot %s (%dx%d, preview loaded %s): %s" % [path, image.get_width(), image.get_height(), loaded, error_string(err)])
