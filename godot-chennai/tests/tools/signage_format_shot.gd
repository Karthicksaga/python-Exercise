extends SceneTree
## The signage atlas as the GPU gets it in each lean texel format (G-1152): a crop of the painted
## atlas in RGBA8, RGB565 and RGBA4444 side by side, to judge the 4-bit banding on Adreno phones:
##
##     godot --headless --path . --audio-driver Dummy --script res://tests/tools/signage_format_shot.gd -- --out=formats.png


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://signage_formats.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var img := SignageAtlas.paint_image(SignageCatalog.shared())
	var crop := img.get_region(Rect2i(0, 0, mini(1024, img.get_width()), mini(512, img.get_height())))
	var sheet := Image.create_empty(crop.get_width(), crop.get_height() * 3 + 16, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.15, 0.15, 0.15))
	var y := 0
	for f: Image.Format in [Image.FORMAT_RGBA8, Image.FORMAT_RGB565, Image.FORMAT_RGBA4444]:
		var c := crop.duplicate() as Image
		c.convert(f)
		c.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(c, Rect2i(Vector2i.ZERO, c.get_size()), Vector2i(0, y))
		y += c.get_height() + 8
	sheet.save_png(out)
	print("saved %s" % out)
	quit()
