extends TestCase
## The owner took the lorries out of the game (11 Dec 2026): none can spawn, and anything old that still
## names one (a save, a mission, a parked place) gets a goods carrier.

const LORRIES: Array[StringName] = [&"truck_a", &"truck_b", &"lorry"]
const LIVE := "user://test-no-lorries.json"


func after_each() -> void:
	if FileAccess.file_exists(LIVE):
		DirAccess.remove_absolute(LIVE)


func test_no_lorry_can_spawn() -> bool:
	for id in LORRIES:
		assert_false(VehicleCatalog.variant_ids().has(id), "%s is not a vehicle of the game" % id)
		assert_true(VehicleCatalog.manifest(String(id)) == null, "%s has no model" % id)
		assert_false(AgentPresets.NIGHT_TAIL.has(id), "%s is not out at night" % id)
		for k in AgentPresets.chennai_mix():
			assert_true(k.name != id, "%s is not in the traffic" % id)
		for p in HillTraffic.profiles():
			assert_true(p.variant != id, "%s is not on the ghat road" % id)
	for s in ParkingSpots.load_all(GameContent.load_file()):
		assert_false(LORRIES.has(s.variant), "no lorry parked at %s" % s.id)
	var total := 0.0
	for k in AgentPresets.chennai_mix():
		total += k.share
		assert_true(VehicleCatalog.variant_ids().has(k.name), "the traffic's %s exists" % k.name)
	assert_near(total, 1.0, 0.001, "the traffic's shares still add up")
	return true


## Nothing the game saves holds a vehicle's kind today; a save that did must load all the same.
func test_an_old_save_with_a_lorry_loads() -> bool:
	for id: StringName in [&"truck_a", &"truck_b"]:
		var f := FileAccess.open(LIVE, FileAccess.WRITE)
		f.store_string(JSON.stringify({
			"chennai-save-version": 3,
			"cow-progress-v1": {"completed": ["koyambedu-4am"], "money": 420, "medals": {}, "flags": {}, "extrasDone": []},
			"parked-vehicle": {"variant": String(id), "x": 10.0, "z": 20.0},
		}))
		f.close()
		var store := SaveStore.new(LIVE).read()
		assert_eq(int(store.progress()["money"]), 420, "the save with a %s loads" % id)
		var kept: Dictionary = store.section("parked-vehicle", {})
		var v := VehicleCatalog.variant(StringName(String(kept["variant"])))
		assert_eq(v.id, &"goods_carrier", "its %s is a goods carrier now" % id)
		var model := VehicleModel.build(v.type, v)
		assert_true(model != null, "which can be built")
		model.free()
	return true
