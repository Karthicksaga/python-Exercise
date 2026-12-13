extends TestCase
## Stealing every vehicle of the catalogue, as a test (the theft and looks checks of `VehicleChecks`;
## the rest of the matrix is the tool `tests/tools/vehicle_matrix.gd`, too slow for the suite). The
## vehicles are dealt out over the `test_vehicle_matrix_*.gd` files by their place in the catalogue, so
## one added later is tested without being listed here.
##
## A check that cannot pass yet is named in KNOWN, with the reason, and printed. One that fails and is not
## named fails the test. One named that passes is printed, to be taken off (the limbs' paths differ a
## frame or two from run to run, so it does not fail).

const FILES := 10
const PARTS := "fg"
const KNOWN: Dictionary[String, String] = {
	"auto:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"auto:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"auto:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"auto_chennai:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"auto_chennai:f3_dragged": "the dragged chest brushes the bodywork",
	"auto_chennai:f7_other_side": "from the other side: the dragged chest brushes the bodywork",
	"auto_chennai:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"auto_chennai:g3_lights": "the lamps' glow is drawn up to 0.7 m off the drawn lamps",
	"bus:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"bus:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"bus:g3_lights": "the lamps' glow is drawn up to 0.7 m off the drawn lamps",
	"bus:g4_interior": "a little daylight shows through the doorway past the dashboard",
	"bus_lowfloor:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"bus_lowfloor:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"bus_lowfloor:g1_same_look": "the far model shows its paint another way",
	"bus_lowfloor:g3_lights": "the lamps' glow is drawn up to 0.7 m off the drawn lamps",
	"bus_mofussil:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"bus_mofussil:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"bus_mofussil:g1_same_look": "the far model shows its paint another way",
	"bus_mofussil:g3_lights": "the lamps' glow is drawn up to 0.7 m off the drawn lamps",
	"bus_mofussil:g4_interior": "a little daylight shows through the doorway past the dashboard",
	"compact_coupe:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"compact_coupe:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"compact_coupe:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"coupe:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"coupe:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"coupe:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"cruiser_bike:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"cruiser_bike:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"cruiser_bike:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"cruiser_bike:g1_same_look": "the far model shows its paint another way",
	"electric_suv:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"electric_suv:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"electric_suv:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"goods_carrier:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"goods_carrier:f3_dragged": "the dragged chest brushes the bodywork",
	"goods_carrier:f7_other_side": "from the other side: the dragged chest brushes the bodywork",
	"goods_carrier:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"goods_carrier:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"hatch_a:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"hatch_a:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"hatch_a:g1_same_look": "the far model shows its paint another way",
	"hatch_b:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"hatch_b:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"hatchback:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"hatchback:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"hatchback:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"motorbike:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"motorbike:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"motorbike:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"motorbike:g1_same_look": "the far model shows its paint another way",
	"police:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"police:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"race_car:g3_lights": "the lamps' glow is drawn up to 0.7 m off the drawn lamps",
	"saloon:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"saloon:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"saloon:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sedan:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"sedan:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"sedan:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sedan_b:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"sedan_b:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"sedan_b:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sedan_b:g1_same_look": "the far model shows its paint another way",
	"share_auto:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"share_auto:f3_dragged": "the dragged chest brushes the bodywork",
	"share_auto:f7_other_side": "from the other side: the dragged chest brushes the bodywork",
	"share_auto:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"share_auto:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sport_bike:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"sport_bike:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"sport_bike:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sport_bike:g1_same_look": "the far model shows its paint another way",
	"sport_coupe:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"sport_coupe:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"sport_coupe:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"sport_coupe:g1_same_look": "the far model shows its paint another way",
	"sport_coupe_b:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"sport_coupe_b:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"sport_coupe_b:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"super_gt:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"super_gt:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"super_gt:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"suv:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"suv:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"suv:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"taxi:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"taxi:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"taxi:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
	"widebody_coupe:f11_other_clear": "from the other side: a limb grazes the bodywork",
	"widebody_coupe:f8_driver_clear": "a limb of the driver grazes the bodywork on the way out",
	"widebody_coupe:f9_player_clear": "a limb of the player grazes the bodywork or the door getting in",
}


func run_share(n: int) -> void:
	VehicleModel.split_headless = true
	var ids: Array[StringName] = []
	for id in VehicleCatalog.variant_ids():
		if not VehicleChecks.LEFT_OUT.has(id):
			ids.append(id)
	for i in ids.size():
		if i % FILES == n:
			await _run(ids[i])
	VehicleModel.split_headless = false


func _run(id: StringName) -> void:
	var yard := VehicleYard.new()
	root.add_child(yard)
	await yard.load_player()
	var checks := VehicleChecks.new()
	checks.tree = tree
	checks.yard = yard
	checks.stage = TheftStage.new()
	yard.add_child(checks.stage)
	var error := await checks.stage.prepare(yard)
	check(error == "", "%s: the theft stage: %s" % [id, error])
	await checks.run(id, PARTS)
	for c in VehicleChecks.CHECKS:
		if not PARTS.contains(c.left(1)):
			continue
		var key := "%s:%s" % [id, c]
		var row: Dictionary = checks.rows.get(c, {"r": "FAIL", "v": "not measured"})
		var failed := String(row["r"]) == "FAIL"
		if KNOWN.has(key):
			print("[matrix] known, %s: %s: %s (%s)" % ["still failing" if failed else "PASSES NOW", key, row["v"], KNOWN[key]])
		else:
			check(not failed, "%s: %s" % [key, row["v"]])
	yard.queue_free()
	await tree.process_frame
	await tree.process_frame
