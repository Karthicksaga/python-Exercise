extends TestCase
## Missions and city jobs played end to end by `MissionBot` (owner, 10 Dec 2026: "if I am a taxi
## driver I should pick someone up and drop them; an ambulance driver picks up the patient and drops
## them at the hospital; same for the auto"): a representative handful through the real
## `MissionsLayer`, `Driving`, vehicles and `FareFigures`, plus the failures players hit. The whole
## set runs with `tests/tools/mission_bot_run.gd`. In game time, on `MissionsGround`.

var bot: MissionBot


func before_each() -> void:
	bot = MissionBot.new(tree, root)


func _play(kind: String, id: String, options: Dictionary = {}) -> bool:
	var r: Dictionary = await bot.play({"kind": kind, "id": id}, options)
	bot.close()
	assert_eq(str(r["error"]), "", "%s plays to the end (stuck at: %s)" % [id, r["step"]])
	for c: String in r["checks"]:
		check(false, "%s: %s" % [id, c])
	return bool(r["ok"])


func test_taxi_picks_up_the_fare_and_drops_them() -> bool:
	await _play("job", "cab-ride")
	return true


func test_ambulance_picks_up_the_patient_and_drops_them_at_the_hospital() -> bool:
	await _play("job", "ambulance-run")
	return true


func test_auto_stage_picks_up_and_drops_its_passenger() -> bool:
	await _play("mission", "auto-shift")
	return true


func test_share_auto_carries_passengers_it_can_be_seen_picking_up() -> bool:
	await _play("job", "share-auto")
	return true


## G-1950: the patient of a fragile (stability-meter) leg is drawn and gets out at the hospital.
func test_monsoon_night_patient_is_carried_to_the_hospital() -> bool:
	await _play("mission", "monsoon-night")
	return true


func test_story_with_a_pickup_and_a_place_activity() -> bool:
	await _play("story", "paati-checkup")
	return true


func test_getting_out_mid_fare_keeps_the_job_and_back_in_finishes_it() -> bool:
	await _play("job", "cab-ride", {"leave": true})
	return true


func test_the_clock_running_out_fails_the_job_cleanly() -> bool:
	await _play("job", "courier", {"timeout": true})
	return true
