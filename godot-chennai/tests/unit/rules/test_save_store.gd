## New Godot tests for the save file (G-43): the Three.js localStorage keys and shapes, a
## damaged file loading as a new game, and the progress write keeping the life state.
extends "res://tests/unit/rules/rules_test.gd"

const PATH := "user://rules-test-save.json"


func _fresh() -> SaveStore:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	return SaveStore.new(PATH)


func test_round_trip_keeps_every_section_in_the_ts_shapes() -> bool:
	var store := _fresh()
	var runner := MissionRunner.new([MissionData.Mission.make("walk", 1, 50, [MissionData.Objective.reach("Go", 0, 0, 3)])])
	runner.update(0.1, MissionData.PlayerStatus.make(0, 0))
	store.save_progress(runner.progress())
	var jobs := JobRunner.new({"reputation": 61, "done": 2, "failed": 1, "best": {"courier": 520}})
	store.set_section(SaveStore.JOBS, jobs.record())
	var arsenal := Arsenal.new()
	arsenal.give("shotgun", 7)
	store.set_section(SaveStore.WEAPONS, arsenal.save())
	var visited := VisitedDistricts.new()
	visited.visit("Egmore")
	store.set_section(SaveStore.DISTRICTS, visited.list())
	store.set_section(SaveStore.HOUR, GameClock.new(9.25).hour)
	store.set_section(SaveStore.WEATHER, "rain")
	eq(store.write(), OK)
	var back := SaveStore.new(PATH).read()
	eq(back.progress(), {"completed": ["walk"], "money": 50})
	eq(MissionRunner.new([MissionData.Mission.make("walk", 1, 50, [])], back.progress()).stages_done(), 1)
	eq(JobRunner.new(back.section(SaveStore.JOBS)).record(), jobs.record())
	var copy := Arsenal.new()
	copy.load_save(back.section(SaveStore.WEAPONS))
	eq(copy.ammo_of("shotgun"), 7)
	eq(VisitedDistricts.new(back.section(SaveStore.DISTRICTS)).list(), ["Egmore"])
	eq(back.section(SaveStore.HOUR), 9.25)
	eq(back.section(SaveStore.WEATHER), "rain")
	return true


func test_progress_write_keeps_the_life_state() -> bool:
	var store := _fresh()
	var life := Life.new()
	life.workout(Life.now_of(9), 5)
	store.set_section(SaveStore.PROGRESS, Life.save_with_life({"completed": [], "money": 0}, life.state()))
	store.save_progress({"completed": ["morning-walk"], "money": 350})
	eq(store.progress(), {"completed": ["morning-walk"], "money": 350})
	eq(Life.new(Life.life_from_save(store.section(SaveStore.PROGRESS))).fitness(), 1)
	return true


func test_a_missing_or_damaged_file_is_a_new_game() -> bool:
	var store := _fresh().read()
	eq(store.data, {})
	eq(store.progress(), {})
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	eq(SaveStore.new(PATH).read().progress(), {})
	store.set_section(SaveStore.PROGRESS, {"completed": "x", "money": 3})
	eq(store.progress(), {}, "wrong types are ignored, as loadProgress does")
	DirAccess.remove_absolute(PATH)
	return true


## G-594: a version 2 save (before the open world) reads 1:1: the same completed ids, money,
## medals, choices and extras; the new `madras-world-v1` section is added empty, and the graph
## reads the progress where it was. Written back, it is version 3 with nothing else changed.
func test_a_version_2_save_migrates_to_version_3_one_to_one() -> bool:
	var store := _fresh()
	var v2 := {
		"chennai-save-version": 2,
		"cow-progress-v1": {"completed": ["morning-walk", "borrowed-wheels", "auto-shift", "parcel-run"], "money": 4321,
			"medals": {"parcel-run": "silver"}, "flags": {"took_envelope": true}, "extrasDone": ["hall-ticket"],
			"life": {"day": 4, "stories": ["paati-checkup"]}},
		"cow-jobs-v1": {"reputation": 63, "done": 3, "failed": 1, "best": {}},
		"chennai-settings-v1": {"language": "ta"},
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(v2))
	f.close()
	store.read()
	eq(store.read_version, 2)
	eq(store.progress(), {"completed": ["morning-walk", "borrowed-wheels", "auto-shift", "parcel-run"], "money": 4321}, "progress unchanged")
	eq(store.extras(), {"medals": {"parcel-run": "silver"}, "flags": {"took_envelope": true}, "extrasDone": ["hall-ticket"]}, "medals, choices, extras unchanged")
	eq(store.world(), SaveStore.empty_world(), "the open-world section is added empty")
	# The graph reads the same progress: Stand 3 is next, Street (after Stand 2) is open.
	var runner := MissionRunner.new(GameContent.load_file().missions, store.progress(), GameContent.load_file().extras, store.extras())
	var g := GameContent.load_file().graph
	runner.use_graph(g)
	var done := runner.done_ids()
	done["paati-checkup"] = true
	eq(g.next_in("stand", done), "cross-town", "Stand 3 next")
	ok(g.is_available("park-trouble", done), "Street opened by the parcels")
	ok(done.has("hall-ticket"), "the extra done before counts in its strand")
	is_nil(runner.mission(), "the prologue is done: nothing plays by itself")
	eq(store.write(), OK)
	var back := SaveStore.new(PATH).read()
	eq(back.read_version, 3, "written as version 3")
	eq(back.progress(), store.progress())
	eq(back.extras(), store.extras())
	eq((back.section(SaveStore.JOBS, {}) as Dictionary)["reputation"], 63)
	eq(back.section("chennai-settings-v1"), {"language": "ta"}, "other sections kept")
	ok(SaveStore.PROGRESS_KEYS.has(SaveStore.WORLD), "NEW GAME clears the open-world section too")
	return true
