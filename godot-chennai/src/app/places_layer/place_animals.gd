class_name PlaceAnimals
extends RefCounted
## The realistic animals that belong to places (G-676): the day's fish on the Marina's stall
## counters, a dog asleep beside some tea kadais, cats by some messes, cattle, goats and hens at the
## market sheds and the shore shrine, a bull at the back of some bus stands, a pet dog and mynas in
## the parks, crows and crabs on the sand. Scenery only: no collision, nothing here leaves its spot
## or can be hit or bought. Unmoving animals that repeat in a place share one MultiMesh per mesh;
## clips play only near the camera. Freed with the place's view; a missing model does not appear.

## Clips play within this of the camera, metres.
const ANIMATE := 45.0

## Per kind: [animal, x, deep, height, yaw degrees, clip ("" none), every n-th site].
## `x, deep` are plan positions in the kind's footprint (`PlaceCatalog.local`) on ground the model
## and its people leave free; yaw 0 faces into the place, 180 faces the street.
const SPOTS: Dictionary[String, Array] = {
	"tea_kadai": [
		["street_dog_mat", 5.6, 2.35, 0.0, 70.0, "", 3],
		["crow_perched", 5.9, 0.1, 0.0, 140.0, "", 2],
	],
	"coffee_mess": [
		["cat_black", 9.25, 0.0, 0.0, 150.0, "groom", 3],
		["myna", 0.0, -0.1, 0.0, 250.0, "", 4],
	],
	"market_shed": [
		["cow_white", -3.6, 13.2, 0.0, 200.0, "", 1],
		["buffalo", -3.8, 0.4, 0.0, 170.0, "graze", 2],
		["goat_brown", 1.0, 14.4, 0.0, 115.0, "", 1],
		["goat_white", 2.6, 15.1, 0.0, 255.0, "", 1],
		["hen", 31.0, 14.3, 0.0, 60.0, "peck", 1],
		["hen_brown", 32.1, 13.6, 0.0, 290.0, "", 1],
		["street_dog", 33.8, 1.2, 0.0, 215.0, "lie", 1],
	],
	"bus_stand": [
		["zebu_bull", 37.4, 20.8, 0.0, 160.0, "idle", 2],
		["street_dog_mat", 3.0, 21.8, 0.0, 30.0, "", 1],
	],
	"park": [
		["pet_dog", 9.0, 21.8, 0.0, 130.0, "idle", 2],
		# The myna's wings are half open, as if just landing: one at a time.
		["myna", 13.6, 8.4, 0.0, 30.0, "", 1],
		["cat_ginger", 33.0, 9.0, 0.0, 250.0, "", 3],
	],
	"shore_shrine": [
		["zebu_bull", 5.5, 21.0, 0.0, 120.0, "idle", 1],
		["buffalo", 4.5, 13.5, 0.0, 70.0, "graze", 1],
		["goat_brown", 4.0, 29.5, 0.0, 40.0, "", 1],
		["goat_white", 6.2, 30.4, 0.0, 300.0, "", 1],
		["hen", 36.5, 22.0, 0.0, 150.0, "peck", 1],
		["hen_brown", 37.4, 22.8, 0.0, 20.0, "", 1],
	],
	"beach_stalls": [
		["crow", 7.2, 1.1, 0.0, 35.0, "takeoff", 2],
		["crow_perched", 8.1, 0.7, 0.0, 300.0, "", 2],
		["crab", 18.6, 1.2, 0.0, 80.0, "", 3],
	],
	"marina_corn": [
		["crow", 8.4, 1.8, 0.0, 250.0, "takeoff", 1],
		["crow_perched", 9.1, 2.6, 0.0, 80.0, "", 1],
		["myna", 8.8, 4.2, 0.0, 190.0, "", 1],
	],
	"marina_boats": [
		["crow_perched", 1.2, 1.0, 0.0, 120.0, "", 1],
		["crow_perched", 12.8, 1.3, 0.0, 230.0, "", 1],
		["crow", 14.2, 6.2, 0.0, 300.0, "takeoff", 1],
		["crab", 2.4, 0.7, 0.0, 10.0, "", 1],
		["crab", 13.6, 0.6, 0.0, 190.0, "", 1],
		["street_dog", 14.8, 5.0, 0.0, 45.0, "lie", 1],
	],
	# The zoo's pens; the elephants play their idle clip, the others stand in the pose they were sculpted in.
	# yaw 270 faces east and 90 west (the visitors' sides): the elephants' wall is on the east, the tigers' and hippos' on the west.
	"zoo": [
		["elephant", 14.0, 36.0, 0.03, 270.0, "idle", 1],
		["elephant", 11.0, 44.0, 0.03, 250.0, "idle", 1],
		["elephant", 8.0, 47.5, 0.03, 300.0, "idle", 1],
		["tiger", 96.0, 44.5, 0.03, 100.0, "", 1],
		["tiger", 91.0, 55.0, 0.03, 70.0, "", 1],
		["hippo", 93.0, 25.3, 0.03, 90.0, "", 1],
		["hippo", 96.0, 19.0, 0.03, 120.0, "", 1],
		["deer", 36.0, 73.0, 0.03, 160.0, "", 1],
		["deer", 48.0, 75.0, 0.03, 200.0, "", 1],
		["deer", 40.0, 78.0, 0.03, 120.0, "", 1],
		["monkey", 64.5, 74.8, 0.5, 200.0, "", 1],
		["monkey", 70.2, 75.0, 0.5, 40.0, "", 1],
		["monkey", 66.0, 77.4, 0.5, 300.0, "", 1],
		["crocodile", 93.0, 71.0, 0.12, 90.0, "", 1],
		["crocodile", 96.0, 74.5, 0.12, 250.0, "", 1],
	],
	"marina_fish_stalls": [
		["cat_ginger", 10.5, 0.9, 0.0, 330.0, "", 1],
		["crow_perched", 0.2, 1.0, 0.0, 100.0, "", 1],
		["crow", 13.4, 0.7, 0.0, 200.0, "takeoff", 1],
		["crab", 0.75, 1.45, 0.3, 40.0, "", 1],
		["crab", 8.25, 1.45, 0.3, 300.0, "", 1],
	],
}
## The catch on the counters and in the tubs: [animal, x, deep, height, yaw degrees], one a fish.
const TRAYS: Dictionary[String, Array] = {
	"marina_fish_stalls": [
		["fish_tuna", 1.02, 2.45, 0.585, 80.0],
		["fish_snapper", 1.64, 2.42, 0.63, 8.0], ["fish_snapper", 1.96, 2.46, 0.63, 186.0],
		# One prawn a place: the scan is 21.6k triangles, 27 times the small-prop budget (G-677).
		["prawn", 3.45, 2.42, 0.63, 20.0],
		["fish_mackerel", 4.12, 2.4, 0.63, 5.0], ["fish_mackerel", 4.24, 2.43, 0.63, 178.0],
		["fish_mackerel", 4.38, 2.41, 0.63, 12.0], ["fish_mackerel", 4.52, 2.45, 0.63, 184.0],
		["fish_tuna", 6.02, 2.45, 0.585, 100.0],
		["crab", 6.66, 2.36, 0.63, 25.0], ["crab", 6.98, 2.58, 0.63, 200.0],
		["fish_snapper", 8.36, 2.44, 0.63, 4.0], ["fish_snapper", 8.7, 2.42, 0.63, 176.0],
		["fish_mackerel", 5.68, 1.42, 0.3, 30.0], ["fish_mackerel", 5.8, 1.5, 0.3, 215.0],
	],
}
## The boats' catch: a big fish lying on its side on the sand (`fish_swim`, still: the sea is
## drawn opaque, so nothing swimming in it would be seen): [x, deep, yaw degrees].
const CATCH: Dictionary[String, Array] = {"marina_boats": [[5.2, 1.0, 75.0], [5.5, 1.6, 100.0]]}


## Plays a place's clips only while the camera is near.
class Clips:
	extends Node
	var players: Array[AnimationPlayer] = []
	var at: Array[Node3D] = []
	var _wait: float = 0.0

	func _process(dt: float) -> void:
		_wait -= dt
		if _wait > 0.0:
			return
		_wait = 0.4
		var camera := get_viewport().get_camera_3d()
		if camera == null:
			return
		for i in players.size():
			players[i].active = at[i].global_position.distance_to(camera.global_position) < PlaceAnimals.ANIMATE


## The spots of a site that have their animal (the every n-th rule applied).
static func spots(site_id: int, kind: String) -> Array:
	var out: Array = []
	var all: Array = SPOTS.get(kind, [])
	for i in all.size():
		var s: Array = all[i]
		var every: int = s[6]
		if PlaceCatalog.pick(site_id, 800 + i, every) == 0:
			out.append(s)
	return out


## The animals one site shows (its spots, trays and catch).
static func ids_for(site: PlaceCatalog.Site) -> PackedStringArray:
	var kind := String(site.kind.id)
	var out := PackedStringArray()
	for s: Array in spots(site.id, kind):
		if not out.has(str(s[0])):
			out.append(str(s[0]))
	var trays: Array = TRAYS.get(kind, [])
	for t: Array in trays:
		if not out.has(str(t[0])):
			out.append(str(t[0]))
	if CATCH.has(kind):
		out.append("fish_swim")
	return out


## True once the site's animals can be placed without loading on the main thread (G-1153): their
## models are asked for here and load a few at a time while the player comes near.
static func ready_for(site: PlaceCatalog.Site) -> bool:
	return AnimalModels.all_ready(ids_for(site))


## Every animal some place shows.
static func placed_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for table: Dictionary in [SPOTS, TRAYS]:
		for rows: Array in table.values():
			for row: Array in rows:
				var id := str(row[0])
				if not out.has(id):
					out.append(id)
	if not CATCH.is_empty():
		out.append("fish_swim")
	return out


## Adds the animals of a place to its view node (local space of the kind's model).
static func dress(view: Node3D, site: PlaceCatalog.Site) -> void:
	var kind := site.kind.id
	if not SPOTS.has(kind) and not TRAYS.has(kind):
		return
	var holder := Node3D.new()
	holder.name = "Animals"
	var still: Dictionary[String, Array] = {}
	var clips := Clips.new()
	clips.name = "Clips"
	var chosen := spots(site.id, kind)
	for i in chosen.size():
		var s: Array = chosen[i]
		var id := str(s[0])
		if not AnimalModels.animated(id):
			_add_still(still, id, s)
			continue
		var model := AnimalModels.instance(id)
		if model == null:
			continue
		var body := _body(id, s)
		body.add_child(model)
		holder.add_child(body)
		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player == null:
			continue
		var clip := str(s[5])
		var wanted := StringName(clip if clip != "" else "idle")
		if not player.has_animation(wanted):
			wanted = StringName(player.get_animation_list()[0])
		player.get_animation(wanted).loop_mode = Animation.LOOP_LINEAR
		player.autoplay = wanted
		# With no clip named, the animal holds the first frame of its clip.
		player.speed_scale = 0.0 if clip == "" else 0.9 + float(PlaceCatalog.pick(site.id, 830 + i, 20)) * 0.01
		clips.players.append(player)
		clips.at.append(body)
	var trays: Array = TRAYS.get(kind, [])
	for t: Array in trays:
		_add_still(still, str(t[0]), t)
	for id: String in still:
		_add_group(holder, id, still[id])
	var catch_spots: Array = CATCH.get(kind, [])
	for s: Array in catch_spots:
		_add_catch(holder, s)
	if clips.players.is_empty():
		clips.free()
	else:
		holder.add_child(clips)
	if holder.get_child_count() == 0:
		holder.free()
		return
	view.add_child(holder)


## Where a spot's animal stands: on the spot, turned (its glTF +Z face turned to heading 0).
static func _body(id: String, s: Array) -> Node3D:
	var body := Node3D.new()
	body.name = id
	body.set_meta(&"animal", id)
	body.position = PlaceCatalog.local([s[1], s[2], s[3]])
	var yaw: float = s[4]
	body.rotation.y = deg_to_rad(yaw) + PI
	return body


static func _add_still(still: Dictionary[String, Array], id: String, s: Array) -> void:
	if not AnimalModels.available(id):
		return
	if not still.has(id):
		still[id] = []
	var at := PlaceCatalog.local([s[1], s[2], s[3]]) + Vector3.UP * AnimalModels.feet_offset(id)
	var yaw: float = s[4]
	still[id].append(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw) + PI), at))


## One MultiMesh a mesh for all the unmoving animals of one sort in a place.
static func _add_group(holder: Node3D, id: String, places: Array) -> void:
	var parts := AnimalModels.parts(id)
	for k in parts.size():
		var part := parts[k] as AnimalModels.Part
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = part.mesh
		multi.instance_count = places.size()
		for i in places.size():
			var at: Transform3D = places[i]
			multi.set_instance_transform(i, at * part.xf)
		var node := MultiMeshInstance3D.new()
		node.name = "%s_%d" % [id, k]
		node.multimesh = multi
		node.visibility_range_end = AnimalModels.hide_distance(id)
		if not AnimalModels.casts_shadow(id):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(node)


static func _add_catch(holder: Node3D, s: Array) -> void:
	var model := AnimalModels.instance("fish_swim")
	if model == null:
		return
	# Held in its swim clip's first frame: the bind pose has its fins spread (G-677).
	AnimalModels.hold(model, &"swim")
	var box := AnimalModels.posed_box(model)
	var body := Node3D.new()
	body.name = "fish_swim"
	body.set_meta(&"animal", "fish_swim")
	body.position = PlaceCatalog.local([s[0], s[1], 0.0])
	var yaw: float = s[2]
	body.rotation.y = deg_to_rad(yaw)
	# Rolled onto its side (a quarter turn about its length: x -> y, y -> -x): its width stands up,
	# its lowest point lies on the sand and its middle over the spot.
	var side := Node3D.new()
	side.basis = Basis(Vector3.BACK, PI * 0.5)
	side.position = Vector3(box.get_center().y, -box.position.x, -box.get_center().z)
	side.add_child(model)
	body.add_child(side)
	holder.add_child(body)
