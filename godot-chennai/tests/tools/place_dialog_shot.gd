extends SceneTree
## Pictures of the GO INSIDE dialog (G-2481) at the Home and the mall, in English, Tamil and both,
## at the window's size. Needs a display (xvfb, Compatibility):
##     xvfb-run -a -s "-screen 0 1830x824x24" godot --path . --rendering-method gl_compatibility \
##       --rendering-driver opengl3 --audio-driver Dummy --resolution 915x412 \
##       --script res://tests/tools/place_dialog_shot.gd -- --out=/tmp/shots/place

var out := "user://place_dialog"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	await process_frame
	var session: Object = (load("res://src/missions/mission_session.gd") as GDScript).call("open", "user://place-dialog-shot.json")
	var tr: GDScript = load("res://src/i18n/tr.gd")
	for mode: int in [0, 1, 2]:
		tr.call("set_mode", mode)
		for place_id: String in ["home", "mall"]:
			var hud: Control = (load("res://src/ui/mission_hud/mission_hud.gd") as GDScript).new()
			var layer := CanvasLayer.new()
			layer.add_child(hud)
			root.add_child(layer)
			for i in 3:
				await process_frame
			var rows: Array[Dictionary] = []
			for r: Dictionary in session.call("place_actions", place_id, 21.0):
				r["title"] = r["label"]
				r["button"] = tr.call("t", "dlg.go")
				rows.append(r)
			var content: Object = session.get("content")
			var place: Dictionary = content.call("place", place_id)
			var actions: Array[Dictionary] = [{"id": "close", "label": tr.call("t", "dlg.leave"), "quiet": true}]
			hud.call("show_dialog", tr.call("src", str(place.get("name", ""))), "21:00 · ₹500", rows, actions)
			for i in 20:
				await process_frame
			var path := "%s_%s_%d.png" % [out, place_id, mode]
			root.get_texture().get_image().save_png(path)
			print("place_dialog_shot %s" % path)
			layer.queue_free()
			await process_frame
	quit(0)
