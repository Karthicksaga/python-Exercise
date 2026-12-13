extends SceneTree
## Step length and cadence of the run, as the game plays it: the player's figure (`HumanFigure`) at
## several speeds, and a street person's (`PersonView`) at the speeds people flee at. Not a test.
## Step length = speed / steps a second; "drawn" = the clip's own step times the stride the game draws
## (`stride_scale`): when the two differ, the feet slide.
##
##   godot --headless --audio-driver Dummy --path . --script res://tests/tools/run_stride.gd -- [--ids=a,b]

const STEP := 1.0 / 60.0
const PLAYER_SPEEDS: Array[float] = [3.0, 4.0, 5.0, 6.2]
## Street people flee at 3.2-3.8 m/s; people in long skirts are shown at their top speed as well.
const PEOPLE_SPEEDS: Array[float] = [HumanFigure.SKIRT_RUN_TOP_SPEED, 3.2, 3.4, 3.8]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var ids := PackedStringArray(["young-man", "homemaker", "shopkeeper-m"])
	var players := PackedStringArray(["hero", "homemaker"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = a.trim_prefix("--ids=").split(",")
		if a.begins_with("--players="):
			players = a.trim_prefix("--players=").split(",")
	for c in PlayerCast.load_cast().choices:
		if not players.has(c.id):
			continue
		var h := HumanFigure.new()
		h.gentle_run = c.gentle
		root.add_child(h)
		if await h.load_model(c.path, c.height) != "":
			continue
		for gait: String in ["run", "sprint"]:
			var own := h.gait_speed(gait)
			var length := h.clip_length(gait)
			print("RUNSTRIDE " + c.id + " %s clip %.3f s, own speed %.2f m/s, own step %.2f m, own cadence %.0f a minute" % [
				gait, length, own, own * length * 0.5, 120.0 / maxf(0.01, length)])
		var speeds: Array[float] = PLAYER_SPEEDS.duplicate()
		if c.gentle:
			speeds.append(HumanFigure.SKIRT_RUN_TOP_SPEED)
		for v: float in speeds:
			var widest := 0.0
			for k in 90:
				h.advance(STEP, v, true)
				if k >= 30:
					widest = maxf(widest, absf(h.poser.at(PoseRig.FOOT[0]).z - h.poser.at(PoseRig.FOOT[1]).z))
			var spm := h.steps_per_minute
			var share := 0.0 if h.gentle_run else smoothstep(HumanFigure.SPRINT_BLEND_FROM, HumanFigure.SPRINT_BLEND_TO, v)
			var own_step := lerpf(h.gait_speed("run") * h.clip_length("run"), h.gait_speed("sprint") * h.clip_length("sprint"), share) * 0.5
			print("RUNSTRIDE %s at %.1f m/s: %.0f steps a minute, step %.2f m, drawn step %.2f m (stride x%.2f), ankles at most %.2f m apart%s" % [
				c.id, v, spm, v * 60.0 / maxf(1.0, spm), own_step * h.stride_scale, h.stride_scale, widest, " (long skirt)" if c.gentle else ""])
		h.queue_free()
	var pool := PeoplePool.new()
	root.add_child(pool)
	await pool.prepare(ids)
	await pool.gaits_ready(ids)
	for id in ids:
		var p := pool.make_view(id)
		root.add_child(p)
		var length := (p.gaits.clips["run"] as Animation).length if p.gaits != null and p.gaits.clips.has("run") else 0.0
		for v in PEOPLE_SPEEDS:
			p.play(&"run", v)
			var widest := 0.0
			for k in 90:
				p.advance(STEP, 1.0, true)
				if k >= 30 and p.poser != null:
					widest = maxf(widest, absf(p.poser.at(PoseRig.FOOT[0]).z - p.poser.at(PoseRig.FOOT[1]).z))
			var rate := p.player.speed_scale
			var spm := 120.0 * rate / maxf(0.01, length)
			var own_step := p.run_clip_speed * length * 0.5
			print("RUNSTRIDE %s at %.1f m/s: own speed %.2f m/s, rate %.2f, %.0f steps a minute, step %.2f m, drawn step %.2f m (stride x%.2f), ankles at most %.2f m apart%s" % [
				id, v, p.run_clip_speed, rate, spm, v * 60.0 / maxf(1.0, spm), own_step * p.stride_length(), p.stride_length(), widest,
				" (long skirt)" if p.long_skirt else ""])
		p.queue_free()
	quit(0)
