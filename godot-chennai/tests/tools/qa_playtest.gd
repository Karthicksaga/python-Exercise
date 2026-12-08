extends SceneTree
## Fast-mode QA playthrough & tap/audio/UI auditor for Madras 24/7.
## Run with:
##   godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##     --resolution 915x412 --audio-driver Dummy --script res://tests/tools/qa_playtest.gd

const MAIN := "res://src/app/main.tscn"
const JUMP_SCRIPT := "res://tests/support/mission_jump.gd"
const OUT_DIR := "C:/Users/karthick/.gemini/antigravity/brain/565b51c2-f5ae-4117-afc7-bc2c89f43d25/scratch/qa_shots"
const REPORT_PATH := "C:/Users/karthick/.gemini/antigravity/brain/565b51c2-f5ae-4117-afc7-bc2c89f43d25/scratch/qa_report.json"

var _main: Node = null
var _bugs: Array[Dictionary] = []
var _missions_results: Array[Dictionary] = []
var _ui_checks: Array[Dictionary] = []
var _shots: Array[String] = []
var _touch_seq: int = 10


func _initialize() -> void:
	_run.call_deferred()


func _log_bug(area: String, severity: String, title: String, detail: String) -> void:
	_bugs.append({
		"area": area,
		"severity": severity,
		"title": title,
		"detail": detail,
	})
	print("[QA-BUG][%s][%s] %s: %s" % [severity, area, title, detail])


func _shot(name: String) -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	var path := OUT_DIR.path_join(name + ".png")
	var err := img.save_png(path)
	if err == OK:
		_shots.append(path)
		print("[QA-SHOT] %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	else:
		_log_bug("capture", "minor", "Screenshot failed: " + name, error_string(err))


func _tap_pos(pos: Vector2) -> void:
	var win_pt: Vector2 = root.get_screen_transform() * pos
	for down: bool in [true, false]:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		b.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		b.position = win_pt
		b.global_position = win_pt
		root.push_input(b)
		await process_frame
		await process_frame


func _tap_control(ctrl: Control, label: String) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		_log_bug("ui-tap", "major", "Missing control for tap: " + label, "Control is null")
		return false
	if not ctrl.is_visible_in_tree():
		_log_bug("ui-tap", "major", "Control not visible for tap: " + label, ctrl.name)
		return false
	var rect := ctrl.get_global_rect()
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		_log_bug("ui-tap", "major", "Zero-size control: " + label, str(rect))
		return false
	if rect.size.x < 44.0 or rect.size.y < 44.0:
		_log_bug("ui-a11y", "minor", "Touch target smaller than 44dp: " + label, "size=%s" % str(rect.size))
	var vp := root.get_visible_rect()
	if not vp.encloses(rect):
		_log_bug("ui-layout", "major", "Control extends outside viewport: " + label, "rect=%s vp=%s" % [str(rect), str(vp)])
	await _tap_pos(rect.get_center())
	return true


func _drag_vertical(pos: Vector2, dy: float) -> void:
	var win_pt: Vector2 = root.get_screen_transform() * pos
	var idx := _touch_seq
	_touch_seq += 1
	var press := InputEventScreenTouch.new()
	press.index = idx
	press.position = win_pt
	press.pressed = true
	root.push_input(press)
	await process_frame
	var steps := 8
	for s in range(1, steps + 1):
		var drag := InputEventScreenDrag.new()
		drag.index = idx
		drag.position = win_pt + Vector2(0, dy * float(s) / float(steps))
		drag.relative = Vector2(0, dy / float(steps))
		root.push_input(drag)
		await process_frame
	var release := InputEventScreenTouch.new()
	release.index = idx
	release.position = win_pt + Vector2(0, dy)
	release.pressed = false
	root.push_input(release)
	await process_frame


func _wait_state(target: StringName, max_frames: int = 60 * 60) -> bool:
	for i in max_frames:
		if _main.get("state") == target:
			return true
		await physics_frame
	return false


func _run() -> void:
	await process_frame
	_main = (load(MAIN) as PackedScene).instantiate()
	root.add_child(_main)

	if not await _wait_state(&"title"):
		_log_bug("boot", "blocker", "Game never reached title state", str(_main.get("state")))
		_finish()
		return

	for i in 35:
		await process_frame
	await _shot("01_title")

	# 1. Test Title Menu taps
	var title_menu: Node = _main.get("title") as Node
	if title_menu != null:
		var about_btn: Button = title_menu.find_child("about", true, false) as Button
		if about_btn != null and about_btn.is_visible_in_tree():
			await _tap_control(about_btn, "Title.About")
			await _shot("02_about")
			var close_about: Button = title_menu.find_child("Back", true, false) as Button
			if close_about != null and close_about.is_visible_in_tree():
				await _tap_control(close_about, "Title.About.Back")
		var play_btn: Button = title_menu.find_child("continue", true, false) as Button
		if play_btn == null or not play_btn.is_visible_in_tree():
			play_btn = title_menu.find_child("new_game", true, false) as Button
		if play_btn != null and play_btn.is_visible_in_tree():
			await _tap_control(play_btn, "Title.Play")
	if _main.get("state") != &"play":
		_log_bug("title-tap", "major", "Tapping Title Play button did not enter play state", "Using fallback play() call; state=" + str(_main.get("state")))
		_main.call("play")
		await _wait_state(&"play", 600)

	# Wait for TitleWiring ground-release loading screen to finish if active
	for f in 5:
		await process_frame
	var loading_screen: CanvasItem = _main.get("loading") as CanvasItem
	if loading_screen != null:
		for i in 60 * 30:
			if not loading_screen.visible:
				break
			await physics_frame
	for f in 5:
		await process_frame

	await _shot("03_play_hud")

	# 2. UI & Tap Audit
	await _audit_ui_and_taps()

	# 3. Fast-mode playthrough of ALL missions
	await _play_all_missions()

	# 4. Transit Jobs audit
	await _audit_transit_jobs()

	# 5. Audio / Sound telemetry capture
	var sound_state: Dictionary = _audit_audio()

	_finish(sound_state)


func _audit_ui_and_taps() -> void:
	var pause_menu: Node = _main.get("pause_menu") as Node
	var pause_btn: Button = pause_menu.find_child("Pause", true, false) as Button if pause_menu != null else null
	if pause_btn != null:
		await _tap_control(pause_btn, "HUD.Pause")
		if _main.get("state") != &"paused":
			_log_bug("pause-tap", "major", "Tapping Pause button did not pause game", "state=" + str(_main.get("state")))
		else:
			await _shot("04_pause_plates")
			# Settings
			var settings_btn: Button = pause_menu.find_child("Settings", true, false) as Button
			if settings_btn != null:
				await _tap_control(settings_btn, "Pause.Settings")
				await _shot("05_settings_game")
				var controls_tab: Button = pause_menu.find_child("TabControls", true, false) as Button
				if controls_tab != null:
					await _tap_control(controls_tab, "Settings.Controls")
					await _shot("06_settings_controls")
				# Test scroll drag
				var sc: ScrollContainer = pause_menu.find_child("Scroll", true, false) as ScrollContainer
				if sc != null and sc.is_visible_in_tree():
					var before_y := sc.scroll_vertical
					await _drag_vertical(sc.get_global_rect().get_center(), -120.0)
					_ui_checks.append({"check": "settings_touch_scroll", "before": before_y, "after": sc.scroll_vertical})
				var back_btn: Button = pause_menu.find_child("Back", true, false) as Button
				if back_btn != null:
					await _tap_control(back_btn, "Settings.Back")
			# Phone
			var phone_btn: Button = pause_menu.find_child("Phone", true, false) as Button
			if phone_btn != null:
				await _tap_control(phone_btn, "Pause.Phone")
				await _shot("07_phone")
				var missions_layer: Node = _main.find_child("MissionsLayer", false, false)
				var phone_node: Control = missions_layer.get("phone") as Control if missions_layer != null else null
				if phone_node != null and phone_node.is_visible_in_tree():
					var m_tab: Button = phone_node.find_child("Tab_missions", true, false) as Button
					if m_tab != null:
						await _tap_control(m_tab, "Phone.MissionsTab")
					var c_tab: Button = phone_node.find_child("Tab_checklist", true, false) as Button
					if c_tab != null:
						await _tap_control(c_tab, "Phone.ChecklistTab")
					var p_close: Button = phone_node.find_child("Close", true, false) as Button
					if p_close != null:
						await _tap_control(p_close, "Phone.Close")
				else:
					_log_bug("phone-tap", "major", "Phone did not open from Pause menu", "")
			# Re-open pause if needed, then Map
			if _main.get("state") != &"paused" and pause_btn != null:
				await _tap_control(pause_btn, "HUD.Pause2")
			var map_btn: Button = pause_menu.find_child("Map", true, false) as Button
			if map_btn != null and map_btn.is_visible_in_tree():
				await _tap_control(map_btn, "Pause.Map")
				await _shot("08_full_map")
				var full_map: Node = _main.find_child("FullMap", true, false)
				if full_map != null:
					var m_close: Button = full_map.find_child("Close", true, false) as Button
					if m_close != null:
						await _tap_control(m_close, "FullMap.Close")
			# Resume
			if _main.get("state") == &"paused":
				var resume_btn: Button = pause_menu.find_child("Resume", true, false) as Button
				if resume_btn != null and resume_btn.is_visible_in_tree():
					await _tap_control(resume_btn, "Pause.Resume")
				if _main.get("state") != &"play":
					_main.call("resume")
					await _wait_state(&"play", 60)

	# Jobs button
	var missions_layer: Node = _main.find_child("MissionsLayer", false, false)
	if missions_layer != null:
		var hud: Control = missions_layer.get("hud") as Control
		var jobs_btn: Button = hud.get("jobs_button") as Button
		if jobs_btn != null and jobs_btn.is_visible_in_tree():
			await _tap_control(jobs_btn, "HUD.Jobs")
			await _shot("09_jobs_board")
			var close_dlg: Button = hud.find_child("close", true, false) as Button
			if hud.call("dialog_open"):
				var buttons: Dictionary = hud.get("buttons") as Dictionary
				if buttons.has("close"):
					await _tap_control(buttons["close"] as Control, "Jobs.Close")
				elif close_dlg != null:
					await _tap_control(close_dlg, "Jobs.Close")
				if hud.call("dialog_open"):
					hud.call("press", "close")
			else:
				_log_bug("jobs-tap", "major", "Tapping JOBS button did not open dialog", "")


func _play_all_missions() -> void:
	var missions_layer: Node = _main.find_child("MissionsLayer", false, false)
	if missions_layer == null:
		_log_bug("missions", "blocker", "MissionsLayer missing", "")
		return
	var session: MissionSession = missions_layer.get("session") as MissionSession
	var hud: MissionHud = missions_layer.get("hud") as MissionHud
	var rig: Node3D = _main.get("rig") as Node3D
	var play_wiring: Node = _main.get("play_wiring") as Node
	var driving: Node = play_wiring.get("driving") as Node if play_wiring != null else null
	var jump_script: GDScript = load(JUMP_SCRIPT) as GDScript

	Engine.time_scale = 4.0
	var shot_driving := false
	var shot_choice := false
	var shot_medals := false

	# Gather all mission IDs from content.missions + world_missions stories
	var ids: Array[String] = []
	for m: MissionData.Mission in session.content.missions:
		ids.append(m.id)
	var graph: MissionGraph = session.runner.graph()
	if graph != null:
		for eid: String in graph.ids():
			if not ids.has(eid):
				ids.append(eid)

	print("[QA] Starting fast-mode playthrough of %d missions..." % ids.size())
	for id: String in ids:
		var t0 := Time.get_ticks_msec()
		var start_money := session.runner.balance()
		# Dismiss any leftover dialog
		if hud.call("dialog_open"):
			var btns: Dictionary = hud.get("buttons") as Dictionary
			if btns.has("continue"):
				hud.call("press", "continue")
			elif btns.has("close"):
				hud.call("press", "close")
		# Exit vehicle if driving
		if driving != null and driving.get("vehicle") != null:
			driving.call("exit")
			await physics_frame

		var ok: bool = jump_script.call("to", session, id, start_money)
		if not ok:
			_missions_results.append({"id": id, "status": "skip_or_unavailable", "error": "Jump.to returned false"})
			_log_bug("missions", "major", "Cannot start mission: " + id, "MissionJump.to returned false")
			continue

		await physics_frame
		var m: MissionData.Mission = session.runner.mission()
		if m == null:
			# Story-only mission (e.g. paati-checkup, first-show, gym-bet)
			_missions_results.append({"id": id, "status": "story_ok", "time_ms": Time.get_ticks_msec() - t0})
			continue

		var obj_count := m.objectives.size()
		var guard := 0
		var failed_reason := ""
		while session.runner.mission() != null and session.runner.mission().id == id and guard < 2400:
			guard += 1
			var o: MissionData.Objective = session.runner.objective()
			if o == null:
				break

			if hud.call("dialog_open"):
				var btns: Dictionary = hud.get("buttons") as Dictionary
				if o.type == "choice" and not o.options.is_empty():
					if not shot_choice:
						shot_choice = true
						await _shot("11_choice_dialog")
					var opt_id := str(o.options[0].get("id", ""))
					if btns.has(opt_id):
						await _tap_control(btns[opt_id] as Control, "Choice." + opt_id)
					else:
						hud.call("press", opt_id)
				elif btns.has("retry"):
					failed_reason = str(hud.dialog_title.text)
					_log_bug("mission-play", "minor", "Mission triggered retry: " + id, failed_reason)
					hud.call("press", "retry")
				else:
					break
				await physics_frame
				continue

			# Satisfy current objective through real world/session state
			var status := MissionData.PlayerStatus.new()
			var wo: Node = root.get_node_or_null("WorldOrigin")
			var ox: float = float(wo.get("origin_x")) if wo != null else 0.0
			var oz: float = float(wo.get("origin_z")) if wo != null else 0.0
			status.x = rig.global_position.x + ox if rig != null else 0.0
			status.z = rig.global_position.z + oz if rig != null else 0.0
			status.mode = "foot"
			if o.type == "enter":
				status.mode = o.vehicle
				if not shot_driving:
					shot_driving = true
					await _shot("10_driving_mission")
			elif o.type == "defeat":
				status.cleared[o.group] = true
			elif o.type == "evade":
				status.wanted = 1 if guard % 4 == 1 else 0
			elif o.type == "tail":
				var q: Dictionary = session.runner.tail_target()
				status.x = float(q.get("x", 0.0)) + 40.0
				status.z = float(q.get("z", 0.0))
				status.mode = o.mode if o.mode != "" else "auto"
				status.speed = 8.0
			elif o.type == "chase":
				var q2: Variant = session.runner.quarry()
				if q2 is Dictionary:
					status.x = float((q2 as Dictionary).get("x", 0.0))
					status.z = float((q2 as Dictionary).get("z", 0.0))
				status.mode = o.mode if o.mode != "" else "bike"
				status.speed = 12.0
			else:
				status.x = o.x
				status.z = o.z
				status.mode = o.mode if o.mode != "" else "foot"
				status.speed = 0.0 if o.stop else 5.0
				if o.by_train:
					status.on_train = true

			session.step(0.25, status)
			await physics_frame

		# Check medals dialog
		var completed: bool = session.runner.done_ids().has(id) or session.runner.mission() == null or session.runner.mission().id != id
		if hud.call("dialog_open"):
			if not shot_medals:
				shot_medals = true
				await _shot("12_medals_screen")
			var btns2: Dictionary = hud.get("buttons") as Dictionary
			if btns2.has("continue"):
				await _tap_control(btns2["continue"] as Control, "Medals.Continue")
			if hud.call("dialog_open"):
				_log_bug("medals-tap", "major", "Tapping CONTINUE on Medals dialog did not close it: " + id, "")
				hud.call("press", "continue")

		var delta_money := session.runner.balance() - start_money
		_missions_results.append({
			"id": id,
			"title": m.title,
			"status": "completed" if completed else "timeout",
			"objectives": obj_count,
			"steps": guard,
			"money_earned": delta_money,
			"medal": session.runner.medal_of(id),
			"time_ms": Time.get_ticks_msec() - t0,
		})
		if not completed:
			_log_bug("mission-flow", "major", "Mission timed out in fast playthrough: " + id, "last_obj=" + str(session.runner.objective().label if session.runner.objective() != null else "none"))

	Engine.time_scale = 1.0


func _audit_transit_jobs() -> void:
	var tj: Node = _main.get("transit_jobs") as Node
	if tj == null:
		_log_bug("transit-jobs", "major", "TransitJobsLayer not attached to Main", "")
		return
	var depots: Array = tj.get("depots") as Array
	_ui_checks.append({"check": "transit_job_depots", "count": depots.size()})
	if depots.size() < 4:
		_log_bug("transit-jobs", "major", "Expected 4 transit job depots", "found=%d" % depots.size())


func _audit_audio() -> Dictionary:
	var snd: Node = root.get_node_or_null("Sound")
	if snd == null:
		_log_bug("audio", "blocker", "Sound autoload not found", "")
		return {}
	snd.call("horn", "auto")
	snd.call("horn", "bus")
	snd.call("door", "bus")
	snd.call("crash", 0.6)
	snd.call("cue", "cash")
	snd.call("cue", "fanfare")
	snd.call("cue", "fail")
	var st: Dictionary = snd.call("state") as Dictionary
	if not bool(st.get("enabled", false)):
		_log_bug("audio", "minor", "Sound is disabled by default", "")
	var played: Dictionary = st.get("played", {}) as Dictionary
	if not played.has("cue.fanfare"):
		_log_bug("audio", "minor", "cue.fanfare not recorded in Sound.state()", "")
	return st


func _finish(sound_state: Dictionary = {}) -> void:
	var report := {
		"timestamp": Time.get_datetime_string_from_system(),
		"bugs_count": _bugs.size(),
		"bugs": _bugs,
		"missions_tested": _missions_results.size(),
		"missions": _missions_results,
		"ui_checks": _ui_checks,
		"shots": _shots,
		"sound_state": sound_state,
	}
	var f := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
		print("[QA-REPORT] Saved to %s (%d bugs, %d missions, %d shots)" % [REPORT_PATH, _bugs.size(), _missions_results.size(), _shots.size()])
	else:
		printerr("[QA-REPORT] Failed to write report to " + REPORT_PATH)
	quit(0)
