extends TestCase
## Start-up time budget (13 Dec 2026): the real main scene loads headless from a fixed start and each
## loading phase, read from the boot log's own stamps (`BootLog`), stays inside a budget. The budgets
## are about three times what the phases took headless on the 8 GB development PC on 13 Dec 2026, so
## a busy PC passes and a regression of whole seconds (a load made serial again, a minute-long wait)
## fails. The start is a police station's parking spot, where the player stands on the spot: that
## start used to wait the whole minute for a car that could never park there, then fail loading.
##
## The wait itself is in game time (`wait_until`); the budgets compare the log's stamps.

const MAIN := preload("res://src/app/main.tscn")
const LOAD_FRAMES := 60 * 240
## The start whose parking spot is under the player (world metres; the random start of 13 Dec 2026).
const STATION_START := Vector2(-11125.0, -4909.0)
## Seconds per phase: [from stage, to stage, budget].
const PHASES: Array[Array] = [
	["state loading", "step 2/5 done", 6.0],
	["step 3/5 begins", "step 3/5 done", 60.0],
	["step 4/5 begins", "step 4/5 done", 40.0],
	["step 5/5 begins", "step 5/5 done", 25.0],
	["shader warm-up begins", "shader warm-up done", 10.0],
	["state loading", "state title", 110.0],
]


## Seconds since the process started at the first boot-log line whose stage starts with `stage`, or -1.
static func stamp(lines: PackedStringArray, stage: String) -> float:
	for line in lines:
		if BootLog.stage_of(line).begins_with(stage) and line.begins_with("+"):
			return line.substr(1, line.find(" s |") - 1).to_float()
	return -1.0


func test_loading_phases_stay_in_budget_from_a_station_start() -> bool:
	var main: Main = MAIN.instantiate()
	main.start_at = STATION_START
	root.add_child(main)
	var reached := await wait_until(func() -> bool: return main.state != &"loading", LOAD_FRAMES)
	assert_true(reached, "loading finished")
	assert_eq(main.state, &"title", "the station start reaches the title (it failed at step 4 before)")
	var lines := BootLog.lines()
	assert_true(stamp(lines, "start place %d, %d (--start-at)" % [roundi(STATION_START.x), roundi(STATION_START.y)]) >= 0.0, "the fixed start was used")
	var report := PackedStringArray()
	for p: Array in PHASES:
		var a := stamp(lines, str(p[0]))
		var b := stamp(lines, str(p[1]))
		if not assert_true(a >= 0.0 and b >= a, "the log has %s and %s" % [p[0], p[1]]):
			continue
		report.append("%s → %s %.1f s" % [p[0], p[1], b - a])
		assert_true(b - a <= float(p[2]), "%s → %s took %.1f s (budget %.0f s)" % [p[0], p[1], b - a, float(p[2])])
	print("[boot budget] " + "; ".join(report))
	return true
