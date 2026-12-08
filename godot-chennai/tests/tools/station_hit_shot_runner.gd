extends Node
## The work of `station_hit_shot.gd`, loaded once the autoloads exist (a `--script` tool is
## compiled before them, so it cannot name `WorldOrigin` or the game's classes itself).

const MAIN := "res://src/app/main.tscn"
const LINE := "beach-tambaram"


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## The shot, and a second with the station's info card hidden (it sits over the middle of the
## screen, where the player and the passenger stand: `<path>` and `<path minus .png>_clear.png`).
func _shot(path: String) -> void:
	await _grab(path)
	var main := get_tree().root.get_node(^"Main") as Main
	if main != null and main.railway != null and main.railway.hud != null:
		main.railway.hud.info.modulate.a = 0.0
		await _grab(path.trim_suffix(".png") + "_clear.png")
		main.railway.hud.info.modulate.a = 1.0


func _grab(path: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var image := get_tree().root.get_texture().get_image()
	print("station_hit_shot %s: %s" % [path, error_string(image.save_png(path))])


## The player `gap` metres along the platform from passenger `q` (and `aside` metres across it,
## towards the middle), facing them; or, `past`, on their far side facing away, so the chase
## camera looks over the passenger at the player (the struck one in view, not behind the player).
func _behind(main: Main, rail: Railway, key: String, q: StationCrowd.Passenger, gap: float, aside: float = 0.0, past: bool = false) -> void:
	var p := rail._crowd_platforms[key]
	var side := (-1.0 if q.u > 0.0 else 1.0) * (-1.0 if past else 1.0)
	var across := signf(p.middle() - q.w) if absf(p.middle() - q.w) > 0.05 else 1.0
	var from := p.world(q.u + side * gap, q.w + across * aside)
	var d := (p.world(q.u, q.w) - from) * (-1.0 if past else 1.0)
	main.rig.place(WorldOrigin.to_scene(from, p.base() + RailRules.PLATFORM_HEIGHT + 0.05), atan2(-d.x, -d.y))


func run(out: String) -> void:
	await get_tree().process_frame
	var main := (load(MAIN) as PackedScene).instantiate() as Main
	get_tree().root.add_child(main)
	for i in 60 * 600:
		if main.state == &"title":
			break
		await get_tree().physics_frame
	main.play()
	var rail := main.railway
	var line := rail.network.line(LINE)
	var index := 0
	for i in line.stops.size():
		if line.stops[i].name == "Chennai Egmore":
			index = i
	var stop := line.stops[index]
	var at := line.path.beside(stop.s + 15.0, stop.side * RailRules.platform_offset(stop))
	WorldOrigin.recentre(at.x, at.y)
	main.rig.place(WorldOrigin.to_scene(at, line.height_at(stop.s) + RailRules.PLATFORM_HEIGHT + 0.1), line.path.at(stop.s).yaw)
	await main.world.wait_ready_around(at, -1.0, 60 * 60)
	await _frames(240)
	var key := ""
	var target: StationCrowd.Passenger = null
	for rc in rail.crowd_targets(WorldOrigin.to_world(main.rig.body.global_position), 40.0):
		for q in rail.crowds[str(rc["key"])].people:
			if q.id == int(rc["person_id"]) and q.state == StationCrowd.WAITING and q.pose == StationCrowd.STAND and absf(q.u) < 40.0:
				key = str(rc["key"])
				target = q
		if target != null:
			break
	if target == null:
		print("station_hit_shot: nobody waiting")
		get_tree().quit(1)
		return
	_behind(main, rail, key, target, 1.6)
	await _frames(90)
	await _shot("%s_before.png" % out)
	_behind(main, rail, key, target, 1.1)
	await _frames(6)
	main.rig.controls.press_hit()
	for i in 60:
		if target.struck():
			break
		await get_tree().physics_frame
	await _frames(8)
	await _shot("%s_flinch.png" % out)
	print("station_hit_shot: hits %s" % [rail.crowd_hits])
	for i in 60 * 8:
		if int(rail.crowd_hits["fall"]) > 0:
			break
		if not target.struck():
			_behind(main, rail, key, target, 1.0)
			main.rig.controls.press_hit()
		await get_tree().physics_frame
	# Step past them so the camera sees them lying in front of it.
	await _frames(70)
	_behind(main, rail, key, target, 1.8, 0.6, true)
	await _frames(20)
	await _shot("%s_down.png" % out)
	for i in 60 * 6:
		var fig := rail.figure_of.call(Railway.figure_key(key, target.id)) as PersonView
		if fig != null and fig.knockdown_state() == &"rising":
			break
		await get_tree().physics_frame
	await _frames(20)
	await _shot("%s_rising.png" % out)
	print("station_hit_shot: hits %s" % [rail.crowd_hits])
	get_tree().quit(0)
