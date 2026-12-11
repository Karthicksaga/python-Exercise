extends TestCase
## A bus's destination board is on the bus (G-1971), not in the air ahead of its windscreen.


func test_the_board_is_against_the_front_of_every_bus() -> bool:
	for id: StringName in [&"bus", &"bus_lowfloor", &"bus_mofussil"]:
		var v := VehicleCatalog.variant(id)
		var model := VehicleModel.build(v.type, v)
		root.add_child(model)
		var sign_board := RouteSign.for_vehicle(v, model, null)
		root.add_child(sign_board)
		var front := model.find_child("dest_front*", true, false) as MeshInstance3D
		assert_true(front != null, "%s has its panel" % id)
		var face := (front.global_transform * front.get_aabb()).position.z
		var at := (sign_board.get_child(0) as Node3D).global_position.z
		assert_true(absf(at - face) < 0.06, "%s: board %.2f m from the face" % [id, at - face])
		var side := (sign_board.get_child(1) as Node3D).global_position.x
		assert_true(absf(side + 1.313) < 0.1, "%s: the kerb side board at %.2f" % [id, side])
	return true
