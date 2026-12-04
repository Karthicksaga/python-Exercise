extends TestCase
## Hitting a passenger on a station platform in the real game (G-884; the owner: "I cannot hit
## passengers at the station"). The player walks up to a waiting passenger at Egmore and presses
## HIT: the passenger flinches and cries out, the people round them scatter; caught again, the
## passenger is knocked down (a bystander shouts), lies on the platform, gets up and runs. Every
## passenger's id is first pushed past 100, where the old target ids could not reach anyone (a few
## minutes of trains at a busy platform). No child is ever among the people the player can strike.
## Game time only.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 240
const LINE := "beach-tambaram"

var main: Main
var rail: Railway


func _start() -> bool:
	main = MAIN.instantiate()
	root.add_child(main)
	var reached := await wait_until(func() -> bool: return main.state == &"title" or main.state == &"failed", LOAD_FRAMES)
	if not reached or main.state == &"failed":
		return false
	main.play()
	rail = main.railway
	return rail != null and main.combat != null


func _stop(line: RailLine, name: String) -> int:
	for i in line.stops.size():
		if line.stops[i].name == name:
			return i
	return -1


## The player onto a stop's platform `u` metres along it, once the ground is there.
func _to_platform(line: RailLine, index: int, u: float) -> void:
	var stop := line.stops[index]
	var p := line.path.beside(stop.s + u, stop.side * RailRules.platform_offset(stop))
	WorldOrigin.recentre(p.x, p.y)
	main.rig.place(WorldOrigin.to_scene(p, line.height_at(stop.s) + RailRules.PLATFORM_HEIGHT + 0.1), line.path.at(stop.s).yaw)
	await main.world.wait_ready_around(p, -1.0, 60 * 60)
	await wait_until(func() -> bool: return rail.stations_view.shown() > 0, 60 * 30)
	await wait_physics_frames(30)


func _at() -> Vector2:
	return WorldOrigin.to_world(main.rig.body.global_position)


func _voices() -> int:
	var played := Sound.state()["played"] as Dictionary
	var n := 0
	for kind in NpcReactions.VOICES:
		n += int(played.get("npc.%s" % kind, 0))
	return n


func _hits() -> int:
	return int(rail.crowd_hits["flinch"]) + int(rail.crowd_hits["stagger"]) + int(rail.crowd_hits["fall"]) + int(rail.crowd_hits["ko"])


## The player put `gap` metres behind passenger `q` (along the platform, the side they came from)
## facing them, standing on the deck.
func _stand_behind(key: String, q: StationCrowd.Passenger, gap: float) -> void:
	var p := rail._crowd_platforms[key]
	var target := p.world(q.u, q.w)
	var side := -1.0 if q.u > 0.0 else 1.0
	var from := p.world(q.u + side * gap, q.w)
	var d := target - from
	main.rig.place(WorldOrigin.to_scene(from, p.base() + RailRules.PLATFORM_HEIGHT + 0.05), atan2(-d.x, -d.y))


func test_a_platform_passenger_struck_flinches_cries_out_then_goes_down_and_gets_up() -> bool:
	if not assert_true(await _start(), "the game reaches play with the railway"):
		return true
	var line := rail.network.line(LINE)
	await _to_platform(line, _stop(line, "Chennai Egmore"), 15.0)
	if not assert_true(await wait_until(func() -> bool: return rail.crowd_targets(_at(), 40.0).size() >= 4, 60 * 30), "passengers wait on the platform"):
		return true
	# Every passenger's id past the old packing (100 per platform), partners kept.
	for key: String in rail.crowds:
		var crowd := rail.crowds[key]
		for q in crowd.people:
			q.id += 500
			if q.partner >= 0:
				q.partner += 500
		crowd._next_id += 500
	# A passenger standing and waiting, not on a stair: the one to walk up to.
	var key := ""
	var target: StationCrowd.Passenger = null
	for rc in rail.crowd_targets(_at(), 40.0):
		var crowd := rail.crowds[str(rc["key"])]
		for q in crowd.people:
			if q.id == int(rc["person_id"]) and q.state == StationCrowd.WAITING and q.pose == StationCrowd.STAND and absf(q.u) < 40.0:
				key = str(rc["key"])
				target = q
		if target != null:
			break
	if not assert_true(target != null, "someone stands waiting"):
		return true
	assert_true(target.id >= 100, "past the hundredth id (%d)" % target.id)
	var minors := 0
	for rc in rail.crowd_targets(_at(), 40.0):
		var e := main.life.cast.entry(str(rc["person"]))
		if CastPicker.is_minor(e) or str(rc["person"]) == "":
			minors += 1
	assert_eq(minors, 0, "only adults on the platform can be struck")

	# The first blow: a jab on a fresh adult. They flinch and cry out; a bystander shouts.
	var voices := _voices()
	var shouts := int(rail.crowd_hits["shouts"])
	_stand_behind(key, target, 1.1)
	await wait_physics_frames(6)
	var start := Vector2(target.u, target.w)
	main.rig.controls.press_hit()
	var landed := await wait_until(func() -> bool: return _hits() > 0, 60 * 2)
	if not assert_true(landed, "the blow lands on the passenger (hits %s)" % [rail.crowd_hits]):
		return true
	assert_eq(int(rail.crowd_hits["missed"]), 0, "no blow aimed at a passenger missed its target")
	assert_eq(int(rail.crowd_hits["flinch"]), 1, "a jab on a fresh adult: a flinch (%s)" % [rail.crowd_hits])
	assert_true(target.struck(), "reeling")
	assert_true(_voices() > voices, "the passenger cries out (%d voices before, %d after)" % [voices, _voices()])
	assert_eq(int(rail.crowd_hits["shouts"]), shouts, "nobody shouts at a flinch")
	var fig: PersonView = rail.figure_of.call(Railway.figure_key(key, target.id)) as PersonView
	assert_true(fig != null, "the struck passenger is drawn")
	await wait_game_seconds(0.8)
	assert_true(Vector2(target.u, target.w).distance_to(start) > 0.4, "away from the player (%.2f m)" % Vector2(target.u, target.w).distance_to(start))
	assert_true(target.panic_for > 0.0 and target.state == StationCrowd.ALIGHTING, "running for an exit")

	# Caught again within their health's memory: the next blow knocks them down.
	var falls := int(rail.crowd_hits["fall"])
	var down := await wait_until(func() -> bool:
		if int(rail.crowd_hits["fall"]) > falls:
			return true
		if not target.struck() and rail.crowds.has(key) and rail.crowds[key].people.has(target):
			_stand_behind(key, target, 1.0)
			main.rig.controls.press_hit()
		return false, 60 * 8)
	if not assert_true(down, "the second blow knocks them down (%s)" % [rail.crowd_hits]):
		return true
	assert_true(target.down_for > 0.0, "on the ground")
	assert_true(int(rail.crowd_hits["shouts"]) > shouts, "a bystander shouts at the attacker")
	await wait_physics_frames(2)
	fig = rail.figure_of.call(Railway.figure_key(key, target.id)) as PersonView
	if not assert_true(fig != null, "drawn while down"):
		return true
	var seen: Dictionary[StringName, bool] = {}
	var lying := Vector2(target.u, target.w)
	var up := await wait_until(func() -> bool:
		var f := rail.figure_of.call(Railway.figure_key(key, target.id)) as PersonView
		if f != null:
			seen[f.knockdown_state()] = true
		return not target.struck(), 60 * 10)
	assert_true(up, "up again")
	assert_true(seen.has(&"falling") or seen.has(&"down"), "fell and lay on the platform (%s)" % [seen.keys()])
	assert_true(seen.has(&"rising"), "got up (%s)" % [seen.keys()])
	assert_true(Vector2(target.u, target.w).distance_to(lying) < 0.6, "lay where they fell")
	await wait_game_seconds(0.6)
	assert_true(target.panic_for > 0.0, "then ran")
	print("    platform blows: %s" % [rail.crowd_hits])
	return true
