class_name TrainRunJob
extends RefCounted
## The train side job's rules (G-617): drive a suburban train from the cab (`CabDrive`, G-326) on
## a real line from one station to another, stopping at every platform on the way. Pure logic:
## the game hands it the player's `CabDrive` each step; this job reads it and adds what the cab
## alone does not judge: the stretch's start and end, the timetable at every stop and the
## vigilance brake. The cab keeps its own rules and points (stop marks, the doors interlock,
## speed limits, signals passed at danger), and they count in the job's score.
##
## Score: the cab's points over the run, plus `TIME_POINTS` per stop on time (`EARLY_GRACE` early
## to `LATE_GRACE` late against the line's timetable, given `SLACK` because the player starts from
## a standing train), minus `VIGILANCE_PENALTY` each time the vigilance brake trips. The most is
## `STOP_MAX` a stop. Pay: `PAY_PER_STOP` x stops x the share; the medal as `BusRouteShift`.
## Ends when the train stands at the last stop with its doors open; fails when it passes the last
## stop or the player leaves the cab before. Estimates throughout.

const TIME_POINTS := 30
## The cab's best stop (CabDrive: 100) plus the timetable.
const STOP_MAX := 130
const EARLY_GRACE := 20.0
const LATE_GRACE := 60.0
## The timetable's run times stretched by this (the player drives the 40/60/80 limits, not the
## timetable's top speed, and leaves a standing start).
const SLACK := 1.25
const VIGILANCE_PENALTY := 50
const PAY_PER_STOP := 60

var line: RailLine
## Stop indices on the line: where the job starts (the train stands there) and its last stop.
var from: int = 0
var to: int = 0
## Seconds since the cab took over.
var elapsed: float = 0.0
var done := false
var failed := false
var fail_reason := ""
## Points from the cab since the job began, and the job's own.
var cab_points: int = 0
var own_points: int = 0
var trips: int = 0
var stops_made: int = 0
var last_note := ""
## A retry from a station on the way (G-619): the points of the run before it, and the whole
## run's most points (0: this stretch's).
var carried: int = 0
var total_max: int = 0
## Per stop reached: {index, late, points}.
var arrivals: Array[Dictionary] = []
var _start_score: int = 0
var _start_stops: int = 0
var _was_tripped := false
var _attached := false
var _due: PackedFloat64Array = PackedFloat64Array()


static func make(on_line: RailLine, from_stop: int, to_stop: int) -> TrainRunJob:
	var j := TrainRunJob.new()
	j.line = on_line
	j.from = from_stop
	j.to = clampi(to_stop, from_stop + 1, on_line.stops.size() - 1)
	j._due = due_times(on_line, from_stop, j.to)
	return j


## Seconds after leaving `from_stop` each stop up to `to_stop` is due (index 0 is `from_stop`,
## due 0): the line's timetable running times (`RunProfile`, without its 30 s station stops)
## times SLACK, plus the cab's own door dwell (`CabDrive.DOOR_DWELL`) at each stop in between.
## The job's clock starts when the train first moves, so the start's dwell never counts.
static func due_times(on_line: RailLine, from_stop: int, to_stop: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var prof := on_line.profile
	var arr := prof.arrivals if prof != null else PackedFloat64Array()
	for k in range(from_stop, to_stop + 1):
		if arr.size() > to_stop:
			var run := 0.0
			for ph in prof.phases:
				if ph.stop < 0 and ph.t0 >= arr[from_stop] and ph.t0 < arr[k]:
					run += ph.duration
			out.append(run * SLACK + CabDrive.DOOR_DWELL * maxf(0.0, float(k - from_stop - 1)))
		else:
			# No profile: 45 km/h between stops.
			out.append((on_line.stops[k].s - on_line.stops[from_stop].s) / 12.5)
	return out


## How many stops the job serves after the start.
func count() -> int:
	return to - from


func max_score() -> int:
	return total_max if total_max > 0 else STOP_MAX * count()


func score() -> int:
	return carried + cab_points + own_points


func share() -> float:
	return clampf(float(score()) / float(maxi(1, max_score())), 0.0, 1.0)


## Whether `cab` is a cab this job can run with: on the job's line, standing at its first stop or
## on the stretch before its last.
func fits(cab: CabDrive) -> bool:
	return cab != null and cab.line == line and cab.next <= to and cab.next >= from


## One step with the player's cab (null: the player is not in a cab).
func step(dt: float, cab: CabDrive) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if done or failed:
		return events
	if cab == null:
		if _attached:
			abandon(Tr.t("tjob.fail.left_cab"))
			events.append({"type": "failed", "reason": fail_reason})
		return events
	if not _attached:
		if not fits(cab):
			return events
		_attached = true
		_start_score = cab.score
		_start_stops = cab.stops_made
		_was_tripped = cab.tripped
		events.append({"type": "started"})
	# The clock runs from the first time the train moves.
	if elapsed > 0.0 or cab.v > 0.2:
		elapsed += dt
	cab_points = cab.score - _start_score
	if cab.tripped and not _was_tripped:
		trips += 1
		_add(-VIGILANCE_PENALTY, Tr.t("tjob.note.vigilance"), events)
	_was_tripped = cab.tripped
	# A new stop made: the cab opened its doors at stop `cab.next` (it moves on when they close).
	while cab.stops_made - _start_stops > stops_made:
		stops_made += 1
		var at := cab.next
		var k := at - from
		var late := elapsed - (_due[k] if k >= 0 and k < _due.size() else elapsed)
		var points := TIME_POINTS if late >= -EARLY_GRACE and late <= LATE_GRACE else (TIME_POINTS / 2 if late >= -EARLY_GRACE * 2.0 and late <= LATE_GRACE * 2.0 else 0)
		var why := Tr.t("bjob.note.on_time")
		if late < -EARLY_GRACE:
			why = Tr.t("bjob.note.early", [roundi(-late)])
		elif late > LATE_GRACE:
			why = Tr.t("bjob.note.late", [roundi(late)])
		arrivals.append({"index": at, "late": late, "points": points})
		_add(points, why, events)
		events.append({"type": "arrived", "index": at, "late": late})
	cab_points = cab.score - _start_score
	if cab.doors_open and cab.next == to and cab.served.has(to) and cab.v < 0.2:
		done = true
		events.append({"type": "completed"})
	elif cab.next > to:
		abandon(Tr.t("tjob.fail.passed", [line.stops[to].name]))
		events.append({"type": "failed", "reason": fail_reason})
	return events


func _add(points: int, why: String, events: Array[Dictionary]) -> void:
	own_points += points
	last_note = Tr.t("bjob.note.points", ["+" if points >= 0 else "", points, why])
	events.append({"type": "scored", "points": points, "why": why})


func abandon(reason: String) -> void:
	if done or failed:
		return
	failed = true
	fail_reason = reason


func pay() -> int:
	return roundi(PAY_PER_STOP * count() * share())


func result() -> Dictionary:
	return {"score": score(), "max": max_score(), "share": share(), "medal": BusRouteShift.medal_for(share()), "pay": pay(), "trips": trips, "stops": stops_made}


## The HUD's lines: the next stop and its mark, the timetable, the score. In the cab only three
## (G-623): the rail HUD already says when the doors are open and toasts every point scored, and
## its notch lever stands right under the job panel.
func hud_lines(cab: CabDrive) -> PackedStringArray:
	var out := PackedStringArray()
	if done:
		out.append(Tr.t("bjob.hud.done", [score(), max_score()]))
		return out
	if cab == null or not _attached:
		out.append(Tr.t("tjob.hud.board", [line.stops[from].name, line.stops[to].name]))
		out.append(Tr.t("tjob.hud.rules"))
		return out
	var n := mini(cab.next, to)
	var mark := cab.to_mark()
	if n <= from:
		# Still at the first station (its doors open): the job's first stop is the next one, its mark
		# as far on as the stations are apart.
		n = from + 1
		mark = (mark if mark != INF else 0.0) + line.stops[n].s - line.stops[from].s
	out.append(Tr.t("tjob.hud.stop", [n - from, count(), line.stops[n].name, roundi(mark) if mark != INF else 0]))
	var k := n - from
	if k >= 0 and k < _due.size() and elapsed > 0.0:
		var late := elapsed - _due[k]
		out.append(Tr.t("bjob.hud.late", [BusRouteShift._clock(late)]) if late > 0.0 else Tr.t("bjob.hud.early", [BusRouteShift._clock(-late)]))
	out.append(Tr.t("tjob.hud.score", [score(), max_score(), trips]))
	return out
