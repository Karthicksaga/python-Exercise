extends SceneTree
## Saves the invented signage atlas (G-932) as a PNG to look at every hoarding, message, shop name
## and the stop header in Tamil and English, and a sheet of per-place lettering (stop board, route
## plate, gantry, street name):
##
##     godot --headless --path . --audio-driver Dummy --script res://tests/tools/signage_atlas_shot.gd -- --out=atlas.png


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://signage_atlas.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var img := SignageAtlas.paint_image(SignageCatalog.shared())
	var sheet := Image.create_empty(512, 64 * 4 + 128, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.3, 0.3, 0.3))
	SignPainter.paint_text(sheet, Rect2i(0, 0, 256, 64), &"stop", "அரும்பாக்கம்", "Arumbakkam", 0)
	SignPainter.paint_text(sheet, Rect2i(256, 0, 256, 64), &"route", "", "21G  M70  588C", 0)
	SignPainter.paint_text(sheet, Rect2i(0, 64, 256, 64), &"street", "காளியம்மன் கோயில் தெரு", "Kaliamman Koil Street", 0)
	SignPainter.paint_text(sheet, Rect2i(256, 64, 256, 64), &"stop", "பேருந்து நிறுத்தம்", "Bus Stop", 0)
	SignPainter.paint_text(sheet, Rect2i(0, 128, 512, 128), &"gantry", "திருவள்ளூர் சாலை", "Thiruvallur Road", SignagePlan.ARROW_LEFT | SignagePlan.ARROW_RIGHT)
	var both := Image.create_empty(img.get_width(), img.get_height() + sheet.get_height() * 2, false, Image.FORMAT_RGBA8)
	both.fill(Color(0.2, 0.2, 0.2))
	both.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	both.blit_rect(sheet, Rect2i(Vector2i.ZERO, sheet.get_size()), Vector2i(0, img.get_height() + 8))
	both.save_png(out)
	print("signage_atlas_shot %s %dx%d" % [out, both.get_width(), both.get_height()])
	quit(0)
