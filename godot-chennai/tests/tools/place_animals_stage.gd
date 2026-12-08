extends Node
## The stage of `place_animals_shot.gd` (G-676).


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _point(text: String) -> Vector3:
	var p := text.split(",")
	return PlaceCatalog.local([float(p[0]), float(p[1]), float(p[2])])


## Builds the stage and saves the pictures.
func shoot() -> void:
	var catalog := PlaceCatalog.load_files(PlaceCatalog.KINDS_PATH, "")
	var models := PlaceModels.new()
	var scene := Node3D.new()
	add_child(scene)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -140, 0)
	sun.shadow_enabled = true
	scene.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.74, 0.88)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.76, 0.8)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.6, 0.52, 0.4)
	ground.material_override = gm
	scene.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = float(_arg("fov", "55"))
	cam.near = 0.03
	scene.add_child(cam)
	var kind_id := _arg("kind", "marina_fish_stalls")
	var kind: PlaceCatalog.Kind = catalog.kinds[kind_id]
	models.load_now(kind)
	var site := catalog.add_site(kind, Vector2.ZERO, 0.0, "Marina")
	# The first site number whose every n-th animals are all there.
	var all: Array = PlaceAnimals.SPOTS.get(kind_id, [])
	for n in 20000:
		if PlaceAnimals.spots(n, kind_id).size() == all.size():
			site.id = n
			break
	var view := PlaceView.make(site, catalog, models, 0.0)
	scene.add_child(view)
	var shots := _arg("shots", "7,-6,3:7,3,0.4").split(";")
	for i in shots.size():
		var pair := shots[i].split(":")
		cam.look_at_from_position(view.to_global(_point(pair[0])), view.to_global(_point(pair[1])), Vector3.UP)
		cam.current = true
		for f in 50:
			await get_tree().process_frame
		var path := "%s_%d.png" % [_arg("out", "res://tests/out/animals/%s" % kind_id), i]
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT ", path, " draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tris=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " site=", site.id)
