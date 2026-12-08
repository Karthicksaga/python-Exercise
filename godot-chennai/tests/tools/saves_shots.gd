extends SceneTree
## Screenshots of the SAVES screen (G-1163) with sample slots: the autosave and slot 1 with
## thumbnails made from the loading screen's game shots, slot 2 damaged, slot 3 empty. Needs a
## display (Compatibility renderer). Options after `--`:
##   --mode=title|pause   which way in (default title)
##   --lang=en|ta|both    the language (default en)
##   --armed=1            DELETE of slot 1 pressed once ("SURE?")
##   --toast=1            a toast showing
##   --out=PATH
## It also measures the thumbnail capture on this renderer (the main-thread milliseconds of
## `SaveThumbnail.capture` and of a plain `get_image`) and prints them.
##   godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 915x412 \
##     --script res://tests/tools/saves_shots.gd -- --mode=pause --out=C:/tmp/saves.png

const SHOTS: Array[String] = ["res://assets/branding/loading/shot_1_auto.jpg", "res://assets/branding/loading/shot_2_monsoon.jpg"]
const DIR := "user://shots-saves"
const LIVE := "user://shots-saves-live.json"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var o := {"mode": "title", "lang": "en", "armed": "0", "toast": "0", "out": "user://saves.png"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2:
			o[kv[0]] = kv[1]
	match str(o["lang"]):
		"ta":
			Tr.set_mode(Tr.Mode.TAMIL)
		"both":
			Tr.set_mode(Tr.Mode.BOTH)
		_:
			Tr.set_mode(Tr.Mode.ENGLISH)
	var slots := _sample_slots()
	var s := SavesScreen.new()
	s.slots = slots
	root.add_child(s)
	s.open(StringName(str(o["mode"])))
	if str(o["armed"]) == "1":
		s.card_delete(1).pressed.emit()
	if str(o["toast"]) == "1":
		s.toast(Tr.line("saves.toast_saved", [1]))
	for i in 12:
		await process_frame
	# The capture's cost here (the screen itself is the frame; only the timing matters).
	var t0 := Time.get_ticks_usec()
	var frame := root.get_texture().get_image()
	var sync_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var got := [false]
	var answer := [null]
	var keep := func(f: Variant) -> void:
		got[0] = true
		answer[0] = f
	SaveThumbnail.capture(root, keep, true)
	for i in 3:
		await process_frame
	if answer[0] is Dictionary:
		# The async path: what the save's worker does with it (timed here only to report it).
		var raw: Dictionary = answer[0]
		var t1 := Time.get_ticks_usec()
		var built := Image.create_from_data(int(raw["w"]), int(raw["h"]), false, Image.FORMAT_RGBA8, raw["rgba"] as PackedByteArray)
		print("[saves-shot] async frame %dx%d built in %.2f ms (worker side); thumbnail %d bytes" % [built.get_width(), built.get_height(), (Time.get_ticks_usec() - t1) / 1000.0, SaveSlots.encode_thumbnail(built).size()])
		var thumb := Image.new()
		thumb.load_jpg_from_buffer(SaveSlots.encode_thumbnail(built))
		thumb.save_png(str(o["out"]).trim_suffix(".png") + "_async_thumb.png")
	print("[saves-shot] %s: get_image %.2f ms; SaveThumbnail path %s %.2f ms (answered %s); thumbnail encode of this frame %d bytes" % [
		root.get_texture().get_size(), sync_ms, SaveThumbnail.last_path, SaveThumbnail.last_ms, got[0], SaveSlots.encode_thumbnail(frame).size()])
	var err := frame.save_png(str(o["out"]))
	print("[saves-shot] wrote %s (%s)" % [o["out"], error_string(err)])
	quit(0 if err == OK else 1)


func _sample_slots() -> SaveSlots:
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute("%s/%s" % [DIR, f])
	var s := SaveSlots.new(LIVE, SaveBackend.new(DIR))
	var places: Array[String] = ["Anna Nagar", "Marina Beach"]
	var money: Array[int] = [12450, 3100]
	var done: Array = [["morning-walk", "borrowed-wheels", "auto-shift"], ["morning-walk"]]
	var played: Array[float] = [11520.0, 3900.0]
	var ago: Array[int] = [120, 26 * 3600]
	for i in 2:
		var f := FileAccess.open(LIVE, FileAccess.WRITE)
		f.store_string(JSON.stringify({"cow-progress-v1": {"completed": done[i], "money": money[i]}, "madras-play-v1": {"seconds": played[i]}}))
		f.close()
		var img := Image.load_from_file(ProjectSettings.globalize_path(SHOTS[i]))
		var jpg := SaveSlots.encode_thumbnail(img) if img != null else PackedByteArray()
		s.save_to(i, {}, {"place": places[i], "reason": "job" if i == 0 else "manual", "saved_at": int(Time.get_unix_time_from_system()) - ago[i]}, jpg)
	var bad := FileAccess.open(s.backend.path_of("slot_2.json"), FileAccess.WRITE)
	bad.store_string("{damaged")
	bad.close()
	return s
