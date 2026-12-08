extends SceneTree
## What the traffic separation (G-992) costs a step: the same crowded streets (a 3 x 3 grid of
## 200 m blocks, `--count` vehicles, default 60) stepped `--steps` times (default 3600, 1/60 s) with
## `AgentSystem.separation` off and on, alternating, three rounds. Prints the mean and worst
## microseconds of `AgentSystem.update`. Not a test (numbers depend on the PC; the game steps the
## AI on a worker thread).
##
##     godot --headless --audio-driver Dummy --path . --script res://tests/tools/separation_cost.gd

const DT := 1.0 / 60.0
const Streets := preload("res://tests/unit/test_ai_traffic.gd")


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.trim_prefix("--%s=" % name)
	return fallback


func _run() -> void:
	var count := int(_arg("count", "60"))
	var steps := int(_arg("steps", "3600"))
	var g := RoadGraph.build(Streets.grid(3, 200.0), AiArea.vehicle_road)
	var total := {false: 0, true: 0}
	var worst := {false: 0, true: 0}
	for round_i in 3:
		for on: bool in [false, true]:
			AgentSystem.separation = on
			var s := AgentSystem.new(g, Rect2(-2000, -2000, 4000, 4000), AgentPresets.traffic(count), 7)
			s.use_signals(TrafficSignals.build(g))
			s.populate(Vector2.ZERO)
			var sum := 0
			var most := 0
			for i in steps:
				var t := Time.get_ticks_usec()
				s.update(DT, PackedVector3Array(), Vector2.ZERO)
				var us := Time.get_ticks_usec() - t
				sum += us
				most = maxi(most, us)
			if round_i > 0:
				total[on] = int(total[on]) + sum
				worst[on] = maxi(int(worst[on]), most)
			print("SEPARATION_COST round %d %s: mean %.1f us, worst %d us, %d active" % [round_i, "on " if on else "off", float(sum) / steps, most, s.active_count()])
	AgentSystem.separation = true
	for on: bool in [false, true]:
		print("SEPARATION_COST rounds 2-3 %s: mean %.1f us a step, worst %d us" % ["on " if on else "off", float(total[on]) / (2.0 * steps), int(worst[on])])
	quit(0)
