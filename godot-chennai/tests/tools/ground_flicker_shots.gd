extends SceneTree
## The real game round the player's start (`main.tscn`) seen from fixed cameras, for the owner's
## 6 Dec 2026 bug list (items 2 and 4: the ground beside the roads, flickering). Needs a display
## (Compatibility renderer):
##
##     godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##       --audio-driver Dummy --resolution 1830x824 --script res://tests/tools/ground_flicker_shots.gd \
##       -- --out=<scratch>/ground [--wait=20] [--near=0.35]
##
## For each view (`VIEWS`: offsets from the player, scene frame, and where it looks) saves
## `<out>_<name>.png` and `<out>_<name>_shimmer.png`: the camera is moved 1.5 cm sideways and the
## frame drawn again; pixels whose colour changes by more than `CHANGE` while the first frame is
## flat round them (no edge within a pixel), and that did not change in a second frame from the
## unmoved camera (animation: swaying trees and their shadows, walkers), are painted red on a
## darkened copy. A 1.5 cm move barely
## changes a flat surface, so those pixels are depth fights (two layers swapping) or texture
## shimmer. Prints `shimmer <name>: <pixels> of <flat pixels>` per view. Waits in game time.

const MAIN := "res://src/app/main.tscn"
const CHANGE := 0.16
const FLAT := 0.06
## name -> [camera offset from the player (scene frame), look-at offset from the player]
const VIEWS := {
	"street_low": [Vector3(4.0, 1.7, 6.0), Vector3(-2.0, 0.0, -10.0)],
	"street_high": [Vector3(6.0, 6.0, 10.0), Vector3(-3.0, 0.0, -14.0)],
	"verge_left": [Vector3(-3.0, 2.2, 3.0), Vector3(-10.0, 0.0, -6.0)],
	"verge_right": [Vector3(3.0, 2.2, 3.0), Vector3(10.0, 0.0, -6.0)],
	"far": [Vector3(0.0, 3.0, 4.0), Vector3(0.0, 0.0, -60.0)],
	"overhead": [Vector3(0.5, 22.0, 6.0), Vector3(0.0, 0.0, -2.0)],
}


func _initialize() -> void:
	_run.call_deferred()


func _arg(arg_name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % arg_name):
			return a.trim_prefix("--%s=" % arg_name)
	return fallback


func _run() -> void:
	var out := _arg("out", "user://ground")
	var wait := float(_arg("wait", "20"))
	var near := float(_arg("near", "0.35"))
	var only := _arg("only", "")
	await process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	root.add_child(main)
	for i in 60 * 600:
		if main.get("state") == &"title":
			break
		await physics_frame
	main.call("play")
	for i in 60 * 600:
		if main.get("state") == &"play":
			break
		await physics_frame
	var clock: Object = root.get_node("GameLoop").get("clock")
	clock.set("hours_per_second", 0.0)
	clock.set("hour", float(_arg("hour", "17")))
	for i in int(wait * 60.0):
		await physics_frame
	var rig := main.get("rig") as PlayerRig
	var at := rig.body.global_position
	print("ground_flicker_shots: player at scene %s, world %s" % [at, root.get_node("WorldOrigin").call("to_world", at)])
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = near
	cam.far = 750.0
	root.add_child(cam)
	for view_name: String in VIEWS:
		if only != "" and not only.split(",").has(view_name):
			continue
		var v: Array = VIEWS[view_name]
		var from: Vector3 = at + (v[0] as Vector3)
		var to: Vector3 = at + (v[1] as Vector3)
		cam.look_at_from_position(from, to)
		cam.make_current()
		for i in 20:
			await process_frame
		var a := root.get_texture().get_image()
		a.save_png("%s_%s.png" % [out, view_name])
		# The same camera two frames later: what moves by itself (swaying trees, walkers) is not a fight.
		await process_frame
		await process_frame
		var still := root.get_texture().get_image()
		cam.look_at_from_position(from + cam.global_basis.x * 0.015, to + cam.global_basis.x * 0.015)
		await process_frame
		await process_frame
		var b := root.get_texture().get_image()
		var counts := _shimmer(a, b, still, "%s_%s_shimmer.png" % [out, view_name])
		print("shimmer %s: %d of %d flat pixels (%.2f %%)" % [view_name, counts.x, counts.y, 100.0 * float(counts.x) / maxf(1.0, float(counts.y))])
	quit(0)


## Red where a flat pixel of `a` changed in `b`; returns (changed flat pixels, flat pixels).
func _shimmer(a: Image, b: Image, still: Image, path: String) -> Vector2i:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	still.convert(Image.FORMAT_RGB8)
	var w := a.get_width()
	var h := a.get_height()
	var outimg := Image.create(w, h, false, Image.FORMAT_RGB8)
	var changed := 0
	var flat := 0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c := a.get_pixel(x, y)
			var edge := 0.0
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := a.get_pixel(x + d.x, y + d.y)
				edge = maxf(edge, absf(n.r - c.r) + absf(n.g - c.g) + absf(n.b - c.b))
			var shown := c.darkened(0.6)
			if edge < FLAT:
				flat += 1
				var e := b.get_pixel(x, y)
				var f := still.get_pixel(x, y)
				var moved_alone := absf(f.r - c.r) + absf(f.g - c.g) + absf(f.b - c.b) > CHANGE * 0.5
				if not moved_alone and absf(e.r - c.r) + absf(e.g - c.g) + absf(e.b - c.b) > CHANGE:
					changed += 1
					shown = Color(1, 0, 0)
			outimg.set_pixel(x, y, shown)
	outimg.save_png(path)
	return Vector2i(changed, flat)
