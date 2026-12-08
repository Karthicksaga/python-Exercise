extends TestCase
## `HospitalLayer` (decision G-1350): a hospital shown has its walls at once, then the model with
## its paving and the boards, loaded in game time.


func test_a_site_gets_colliders_at_once_then_the_model_and_boards() -> bool:
	var city := (load("res://src/game_world/city/city_world.tscn") as PackedScene).instantiate() as CityWorld
	root.add_child(city)
	var sites := HospitalSites.all()
	var layer := HospitalLayer.make(city, sites)
	city.add_child(layer)
	layer.show_site(sites[0])
	var node := layer.views[sites[0].id]
	assert_eq(node.get_node(^"Solids").get_child_count(), HospitalSites.solids().size(), "walls solid at once")
	assert_true(await wait_until(func() -> bool: return node.has_node(^"Lod2") and node.has_node(^"Boards"), 60 * 60), "the model and the boards arrive")
	assert_true(node.has_node(^"Ground"), "the paving")
	assert_eq((node.get_node(^"Ground") as MeshInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "casting no shadow")
	assert_eq(layer.meshes.size(), HospitalLayer.LODS + 1, "three levels and the paving")
	city.queue_free()
	await wait_frames(2)
	return true
