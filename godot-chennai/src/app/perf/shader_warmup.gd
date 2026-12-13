class_name ShaderWarmup
extends Node3D
## First-use pipeline compiles moved to loading (decision G-346). Behind the loading screen, one
## copy of each kind of thing play draws but the start does not show yet (a walker, one traffic
## vehicle of every kind) stands in front of the camera for a few drawn frames, so the renderer
## compiles their shader pipelines (skinned and not, shadow casters, the vehicle materials) before
## play, not at the first sighting. The city's chunks, the player and the parked vehicles are on
## screen during loading anyway. Then everything here is freed.
##
## Vulkan counts the compiles (`Performance.PIPELINE_COMPILATIONS_*`); the Compatibility renderer
## compiles its GL shaders on first draw the same way but counts nothing.

const FRAMES := 3
## Metres in front of the camera, and between copies.
const AHEAD := 9.0
const SPACING := 2.2

var shown: int = 0


## Total pipeline compilations so far (0 where the renderer does not count them).
static func pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


## Shows the copies for FRAMES drawn frames under `parent`, then frees them. Returns
## {"meshes": copies shown, "pipelines": compiles during the warm-up, "usec": time}.
static func run(parent: Node, life: CityLife) -> Dictionary:
	var started := Time.get_ticks_usec()
	var before := pipelines()
	var w := ShaderWarmup.new()
	w.name = "ShaderWarmup"
	parent.add_child(w)
	w._fill(life, parent as CityWorld)
	var tree := parent.get_tree()
	for i in FRAMES:
		if DisplayServer.get_name() == "headless":
			await tree.process_frame
		else:
			await RenderingServer.frame_post_draw
	var out := {"meshes": w.shown, "pipelines": pipelines() - before, "usec": Time.get_ticks_usec() - started}
	w.queue_free()
	return out


func _fill(life: CityLife, world: CityWorld = null) -> void:
	var things: Array[Node3D] = []
	if world != null and world.materials != null and world.materials.landmark != null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.05, 0.05)
		mm.mesh = box
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = world.materials.landmark
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		things.append(mmi)
	# The lamps' glow (G-761) draws only at night, and loading ends at golden hour: warm it here.
	var env := world.get_node_or_null("CityEnvironment") as CityEnvironment if world != null else null
	if env != null:
		var glow := MultiMesh.new()
		glow.transform_format = MultiMesh.TRANSFORM_3D
		glow.use_colors = true
		glow.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2(0.05, 0.05)
		glow.mesh = quad
		glow.instance_count = 1
		glow.set_instance_transform(0, Transform3D.IDENTITY)
		var gi := MultiMeshInstance3D.new()
		gi.multimesh = glow
		gi.material_override = env.street_lights.glow_material()
		gi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		things.append(gi)
	# Vehicle lamps (G-1801): the beam shader, and the spot light that lights the copies here.
	var lamps := world.get_node_or_null("VehicleLights") as VehicleLights if world != null else null
	if lamps != null:
		things.append(lamps.warmup_beams())
	# The police helicopter's searchlight (G-1500): two shaders first seen at five stars.
	things.append_array(PoliceAirWiring.warmup_light())
	# The helicopters' rotor blur (first seen at the first take-off or police helicopter).
	things.append(HeliModel.warmup_disc())
	# Gunfire (G-1031): tracers and muzzle flashes, one multimesh shader; the first shot must not hitch.
	var shots := MultiMesh.new()
	shots.transform_format = MultiMesh.TRANSFORM_3D
	shots.use_custom_data = true
	var shot_quad := QuadMesh.new()
	shot_quad.size = Vector2(0.05, 0.05)
	shots.mesh = shot_quad
	shots.instance_count = 1
	shots.set_instance_transform(0, Transform3D.IDENTITY)
	shots.set_instance_custom_data(0, Color(1.0, 0.0, 0.05, 1.0))
	var shots_view := MultiMeshInstance3D.new()
	shots_view.multimesh = shots
	shots_view.material_override = GunFx.material()
	shots_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	things.append(shots_view)
	# Street signage (G-932): one shader for every chunk's hoardings and lettering; the start may show none.
	var sign := MeshInstance3D.new()
	var sign_quad := QuadMesh.new()
	sign_quad.size = Vector2(0.05, 0.05)
	sign.mesh = sign_quad
	sign.material_override = SignageAtlas.material_for(null)
	things.append(sign)
	# Signal countdown boxes, lamp glows and pole bands (G-1441): three shaders; the start may show no junction.
	if life != null and life.heads != null:
		things.append_array(life.heads.warm_copies())
	# First-use VFX & rain shaders (fire, smoke, rain streaks, road-works lamp) so mid-play events do not hitch.
	for sh_path: String in [
		"res://src/vehicles/explosion/fire_glow.gdshader",
		"res://src/vehicles/explosion/smoke_sprite.gdshader",
		"res://src/game_engine/environment/rain.gdshader",
		"res://src/game_engine/road_works/works_lamp.gdshader",
		"res://src/game_engine/airport/airport_lights.gdshader",
	]:
		if ResourceLoader.exists(sh_path):
			var sh := load(sh_path) as Shader
			if sh != null:
				var qm := QuadMesh.new()
				qm.size = Vector2(0.02, 0.02)
				var mat := ShaderMaterial.new()
				mat.shader = sh
				var mi := MeshInstance3D.new()
				mi.mesh = qm
				mi.material_override = mat
				mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				things.append(mi)
	if life != null and life.pool != null and life.cast != null:
		var ids := life.cast.used_ids()
		if not ids.is_empty():
			var person := life.pool.make_view(ids[0])
			if person != null:
				things.append(person)
	if life != null and life.population != null:
		var seen: Dictionary[StringName, bool] = {}
		for k in life.population.traffic_settings.kinds:
			if seen.has(k.name):
				continue
			seen[k.name] = true
			things.append(TrafficVehicleView.make(k.name, 0.0))
	var cam := get_viewport().get_camera_3d()
	var at := Transform3D.IDENTITY
	if cam != null:
		at = cam.global_transform
	var forward := -at.basis.z
	var right := at.basis.x
	for i in things.size():
		var n := things[i]
		add_child(n)
		var side := (float(i) - (things.size() - 1) / 2.0) * SPACING
		n.global_position = at.origin + forward * AHEAD + right * side - at.basis.y * 1.0
		n.visible = true
	shown = things.size()
	if lamps != null:
		var headlight := lamps.warmup_light()
		add_child(headlight)
		headlight.global_transform = at
