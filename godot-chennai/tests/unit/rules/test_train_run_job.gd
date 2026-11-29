## The train side job's rules (G-617, `TrainRunJob` over `CabDrive`): it attaches to a cab on its
## line at its first stop, scores the timetable at every stop on top of the cab's stop marks,
## costs the vigilance brake, finishes standing at the last stop and fails when the train runs
## past it or the player leaves the cab.
extends "res://tests/unit/rules/rules_test.gd"

const DT := 1.0 / 30.0


func _line() -> RailLine:
	return RailLine.from_data({
		"id": "south", "name": "Test", "points": [0, 0, 0, 9000],
		"stops": [
			{"id": "a", "name": "Alpha", "s": 1000, "side": 1},
			{"id": "b", "name": "Bravo", "s": 2500, "side": 1},
			{"id": "c", "name": "Charlie", "s": 4000, "side": 1},
			{"id": "d", "name": "Delta", "s": 5500, "side": 1},
		],
		"from": {"name": "North", "beyond": true}, "to": {"name": "South", "beyond": true},
		"headwayMinutes": 8, "offsetMinutes": 0,
	})


## A cab standing at stop `at` with its doors open, as the railway's DRIVE makes it.
func _cab(line: RailLine, at: int) -> CabDrive:
	var cab := CabDrive.new(line, line.stops[at].s)
	cab.doors_open = true
	cab.dwell = 3.0
	cab.next = at
	cab.served[at] = true
	return cab


## The test's driver: power to the line's limit, brake to stop on the next mark (or past it when
## `overrun` metres are asked for). Runs until the cab stands at a stop with its doors open again
## or `seconds` pass. Returns the job's events.
func _drive_to_next(job: TrainRunJob, cab: CabDrive, seconds: float = 400.0, overrun: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var made := cab.stops_made
	for i in roundi(seconds / DT):
		var mark := cab.to_mark() + overrun
		# Under the limit here and the one ahead within braking reach, braking at 0.4 m/s² to the mark.
		var ahead := cab.v * cab.v / (2.0 * 0.4) + 30.0
		var lim := minf(cab.limit(), cab.limit_at(cab.s + ahead)) / 3.6 - 1.5
		var want := minf(lim, sqrt(maxf(0.0, 2.0 * 0.4 * maxf(0.0, mark - 0.5))))
		if cab.doors_open:
			cab.set_notch(CabDrive.OFF)
		elif cab.v > want + 0.2:
			cab.set_notch(1 if cab.v > want + 1.5 else (2 if cab.v > want + 0.7 else 3))
		elif cab.v < want - 0.5:
			cab.set_notch(8 if mark > 300.0 else 6)
		else:
			cab.set_notch(CabDrive.OFF)
		if mark < 1.0 and cab.v > 0.0:
			cab.set_notch(1)
		cab.step(DT)
		out.append_array(job.step(DT, cab))
		if cab.stops_made > made and cab.doors_open:
			break
		if job.done or job.failed:
			break
	return out


func _types(events: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for e in events:
		out.append(String(e["type"]))
	return out


func test_due_times_follow_the_lines_timetable_with_slack() -> bool:
	var line := _line()
	var due := TrainRunJob.due_times(line, 0, 2)
	eq(due.size(), 3, "a due time per stop")
	eq(due[0], 0.0, "the first stop is the start")
	# The timetable's running time without its 30 s station stop (the job's clock starts when the
	# train moves), stretched; the cab's own door dwell at the stop in between.
	var dwell := line.profile.spec.dwell
	near(due[1], (line.profile.arrivals[1] - line.profile.arrivals[0] - dwell) * TrainRunJob.SLACK, 2, "the run time, stretched")
	near(due[2], (line.profile.arrivals[2] - line.profile.arrivals[0] - 2.0 * dwell) * TrainRunJob.SLACK + CabDrive.DOOR_DWELL, 2, "plus the door dwell at Bravo")
	return true


func test_only_a_cab_on_its_line_at_its_stretch_starts_the_job() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 0, 2)
	no(job.fits(null), "no cab")
	ok(job.fits(_cab(line, 0)), "the cab at the first stop")
	no(job.fits(_cab(line, 3)), "a cab beyond the last stop")
	no(job.fits(_cab(_line(), 0)), "a cab on another line")
	ok(_types(job.step(DT, null)).is_empty(), "nothing before a cab")
	ok(_types(job.step(DT, _cab(line, 0))).has("started"), "the job starts with the cab")
	return true


func test_two_platforms_scored_then_done_at_the_last() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 0, 2)
	var cab := _cab(line, 0)
	job.step(DT, cab)
	var ev := _drive_to_next(job, cab)
	ok(_types(ev).has("arrived"), "arrived at Bravo: %s" % [_types(ev)])
	eq(job.stops_made, 1, "one stop made")
	ok(job.cab_points > 0, "the cab scored the stop mark (%d)" % job.cab_points)
	eq(int(job.arrivals[0]["index"]), 1, "at stop 1")
	var ev2 := _drive_to_next(job, cab)
	ok(_types(ev2).has("completed") and job.done, "standing at Charlie with the doors open finishes it: %s" % [_types(ev2)])
	eq(job.stops_made, 2, "two stops made")
	ok(job.score() > 0 and job.score() <= job.max_score(), "a score (%d of %d)" % [job.score(), job.max_score()])
	var r := job.result()
	ok(job.arrivals.all(func(a: Dictionary) -> bool: return int(a["points"]) == TrainRunJob.TIME_POINTS), "on time at both: %s" % [job.arrivals])
	ok(String(r["medal"]) != "", "a medal for a clean run (%s, %.2f)" % [String(r["medal"]), float(r["share"])])
	eq(int(r["pay"]), roundi(TrainRunJob.PAY_PER_STOP * 2 * job.share()), "paid by the share")
	return true


func test_running_past_the_last_stop_fails() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 0, 1)
	var cab := _cab(line, 0)
	job.step(DT, cab)
	var ev := _drive_to_next(job, cab, 400.0, 200.0)
	ok(_types(ev).has("failed") and job.failed, "ran 200 m past Bravo: failed: %s" % [_types(ev)])
	ok(job.fail_reason.contains("Bravo"), "the reason names the station: %s" % job.fail_reason)
	return true


func test_leaving_the_cab_fails_and_the_vigilance_brake_costs() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 0, 2)
	var cab := _cab(line, 0)
	cab.vigilance_on = true
	cab.handle_held = false
	job.step(DT, cab)
	# Let the handle go at speed: the warning, then the brake.
	for i in roundi(60.0 / DT):
		cab.set_notch(6 if not cab.doors_open else CabDrive.OFF)
		cab.step(DT)
		job.step(DT, cab)
		if cab.tripped:
			break
	ok(cab.tripped, "the vigilance brake tripped")
	job.step(DT, cab)
	eq(job.trips, 1, "counted once")
	eq(job.own_points, -TrainRunJob.VIGILANCE_PENALTY, "and it costs")
	var ev := job.step(DT, null)
	ok(_types(ev).has("failed") and job.failed, "out of the cab mid-run: failed")
	return true


## Standing at the first station the HUD names the job's first stop (not "Stop 0/2" and the station
## the train stands at), and its mark as far as the stations are apart.
func test_the_hud_at_the_start_names_the_first_stop_ahead() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 0, 2)
	var cab := _cab(line, 0)
	job.step(DT, cab)
	var first := job.hud_lines(cab)[0]
	var mark := roundi(cab.to_mark() + 1500.0)
	eq(first, Tr.t("tjob.hud.stop", [1, 2, "Bravo", mark]), "the first stop ahead: %s" % first)
	var ev := _drive_to_next(job, cab)
	ok(_types(ev).has("arrived"), "at Bravo")
	ok(job.hud_lines(cab)[0].contains("Bravo"), "standing there, the HUD still names it until the doors close: %s" % job.hud_lines(cab)[0])
	return true


func test_a_retry_carries_the_points_and_the_whole_runs_most() -> bool:
	var line := _line()
	var job := TrainRunJob.make(line, 1, 3)
	job.carried = 120
	job.total_max = 4 * TrainRunJob.STOP_MAX
	eq(job.score(), 120, "the carried points count")
	eq(job.max_score(), 4 * TrainRunJob.STOP_MAX, "out of the whole run's most")
	return true
