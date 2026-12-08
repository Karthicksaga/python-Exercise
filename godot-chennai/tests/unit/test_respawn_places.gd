extends TestCase
## Where a knocked-out player wakes (G-1170): the nearest hospital of the world data (OSM points of
## kind `hospital`) or the game's own hospital place, inside the world's bounds; the spawn when
## there is none. On-screen names are generic: the neighbourhood, never the mapped hospital's name.


func _place(kind: StringName, x: float, z: float, place_name: String = "") -> Place:
	var p := Place.new()
	p.kind = kind
	p.position = Vector2(x, z)
	p.name = place_name
	return p


func _index() -> WorldIndex:
	var index := WorldIndex.new()
	index.pois.append(_place(&"hospital", 1000.0, 0.0, "Some Real Hospital"))
	index.pois.append(_place(&"hospital", -400.0, 300.0))
	index.pois.append(_place(&"hospital", -2600.0, -1800.0))
	index.pois.append(_place(&"police", 10.0, 10.0))
	index.pois.append(_place(&"clinic", 5.0, 5.0))
	index.districts.append(_place(&"suburb", 950.0, 40.0, "Egmore"))
	index.districts.append(_place(&"suburb", -2000.0, 2000.0, "Far Away"))
	return index


const CONTENT: Array[Dictionary] = [
	{"id": "home", "kind": "home", "x": 0.0, "z": 0.0},
	{"id": "hospital", "kind": "hospital", "name": "Sugam Hospital", "x": 3581.6, "z": 179.4},
]
const SPAWN := {"x": 12.65, "z": 54.5, "yaw": 3.08}


func test_the_nearest_hospital_wins_and_is_named_by_its_neighbourhood() -> bool:
	var h := RespawnPlaces.hospital_for(_index(), CONTENT, SPAWN, Vector2(900.0, 0.0))
	assert_eq(h["source"], "osm", "a mapped hospital")
	assert_vec_near(Vector2(float(h["x"]), float(h["z"])), Vector2(1000.0, 0.0), 0.01, "the nearest one")
	assert_eq(h["name"], "Egmore", "named by the neighbourhood, not the mapped name (TD-18)")
	var h2 := RespawnPlaces.hospital_for(_index(), CONTENT, SPAWN, Vector2(-300.0, 250.0))
	assert_vec_near(Vector2(float(h2["x"]), float(h2["z"])), Vector2(-400.0, 300.0), 0.01, "the other one from the west")
	var h3 := RespawnPlaces.hospital_for(_index(), CONTENT, SPAWN, Vector2(-2500.0, -1700.0))
	assert_vec_near(Vector2(float(h3["x"]), float(h3["z"])), Vector2(-2600.0, -1800.0), 0.01, "the far south-west one")
	assert_eq(h3["name"], "", "no named district within reach: no name")
	return true


func test_police_points_and_clinics_are_not_hospitals() -> bool:
	var list := RespawnPlaces.hospitals(_index(), [])
	assert_eq(list.size(), 3, "three hospitals")
	for p in list:
		assert_false(Vector2(float(p["x"]), float(p["z"])).distance_to(Vector2(10, 10)) < 1.0, "not the police point")
	return true


func test_the_game_hospital_counts_and_keeps_its_own_name() -> bool:
	var h := RespawnPlaces.hospital_for(_index(), CONTENT, SPAWN, Vector2(3500.0, 150.0))
	assert_eq(h["source"], "content", "the content's hospital is nearer")
	assert_eq(h["name"], "Sugam Hospital", "its own (invented) name")
	var none := RespawnPlaces.hospital_for(null, CONTENT, SPAWN, Vector2(0.0, 0.0))
	assert_eq(none["source"], "content", "no world data: the content's hospital")
	return true


func test_bounds_keep_the_respawn_inside_the_world_and_the_spawn_is_the_last_resort() -> bool:
	var bounds := Rect2(-500.0, -500.0, 1000.0, 1000.0)
	var h := RespawnPlaces.hospital_for(_index(), CONTENT, SPAWN, Vector2(900.0, 0.0), bounds)
	assert_vec_near(Vector2(float(h["x"]), float(h["z"])), Vector2(-400.0, 300.0), 0.01, "the hospital outside the bounds is skipped")
	assert_true(bounds.has_point(Vector2(float(h["x"]), float(h["z"]))), "inside the world")
	var empty: Array[Dictionary] = []
	var s := RespawnPlaces.hospital_for(WorldIndex.new(), empty, SPAWN, Vector2(5.0, 5.0))
	assert_eq(s["source"], "spawn", "no hospital at all: the start")
	assert_vec_near(Vector2(float(s["x"]), float(s["z"])), Vector2(12.65, 54.5), 0.01, "at the spawn")
	return true


## The wake-up names the hospital (it read "Woke up at Nearest hospital"): the game's own by name;
## a mapped one, which has no name on screen (TD-18), as words that fit the sentence.
func test_the_wake_up_words_name_the_hospital() -> bool:
	var own := RespawnFlow.place_words({"source": "content", "name": "Sugam Hospital"})
	assert_eq(own, PackedStringArray(["Sugam Hospital", "Sugam Hospital"]), "the game's hospital by its name")
	var start := RespawnFlow.place_words({"source": "built", "id": "hospital-start", "name": "Egmore", "own": false})
	assert_eq(start, PackedStringArray(["Government Hospital", "Government Hospital"]), "the built one at the start by the name on its board")
	var mapped := RespawnFlow.place_words({"source": "osm", "name": "Egmore"})
	assert_eq(mapped[1], "the hospital in Egmore", "a mapped one by its neighbourhood")
	var nowhere := RespawnFlow.place_words({"source": "osm", "name": ""})
	assert_eq(nowhere[1], "the nearest hospital", "or as the nearest one")
	for site in HospitalSites.all():
		var words := RespawnFlow.place_words({"source": "built", "id": site.id, "name": "Sugam Hospital" if site.place != "" else "", "own": site.place != ""})
		assert_false(words[1].contains("earest"), "%s has a name of its own (%s)" % [site.id, words[1]])
		assert_eq(words[1].to_upper(), site.name_en, "the one on its boards")
	return true
