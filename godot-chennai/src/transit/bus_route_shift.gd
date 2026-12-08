class_name BusRouteShift
extends RefCounted
## The bus route side job's rules (G-616): drive a real mapped route as its driver, stop by stop.
## Pure logic: the game feeds it the bus's front door point, heading and speed each step, the
## DOORS button and the crashes; it answers with events and the HUD's lines. No conductor job
## (the owner: "Bus driving only as a side mission. No conductor job.").
##
## Every stop is scored out of `STOP_POINTS` and every rule is explained on the HUD:
## - **Bay** (40): stand with the front door within `BAY_GOOD` m of the pole, the pole on the kerb
##   (left) side, stopped; up to `BAY_FAR` m still serves the stop, for fewer points.
## - **Doors** only when stopped (a press while moving costs points and is refused); driving off
##   with them open costs points and shuts them.
## - **Dwell** (30): the doors stay open while passengers alight and board (one alights every
##   `ALIGHT_EACH` s, one boards every `BOARD_EACH` s); closing early leaves the rest behind.
## - **Timetable** (30): on time within `EARLY_GRACE` early / `LATE_GRACE` late at each stop.
## - **No skipped stops:** driving past one costs `SKIP_PENALTY`; more than `MAX_SKIPS` fails.
## - **Slow** near the next stop (`NEAR_STOP` m: `NEAR_STOP_KMH`) and in quiet zones (`ZONE_KMH`).
## - **No crashes:** a person `PERSON_PENALTY`, a vehicle `VEHICLE_PENALTY`.
## - **Fares:** each passenger who boards pays `TransitFare.ticket` for the rest of the route.
## The pay at the end is the fares plus `PAY_PER_STOP` x stops x the score's share; the medal
## follows the share (`medal_for`). All figures are game-design estimates.

const STOP_POINTS := 100
const BAY_POINTS := 40
const DWELL_POINTS := 30
const TIME_POINTS := 30
const BAY_GOOD := 6.0
const BAY_FAR := 15.0
## Half the bus's width (m): see `kerb_side`.
const KERB_SLACK := 1.3
## Slower than this (m/s) counts as stopped.
const STOPPED := 0.4
## Faster than this with the doors open is driving off with them open.
const MOVING_OPEN := 1.0
const ALIGHT_EACH := 1.0
const BOARD_EACH := 1.5
const MIN_DWELL := 5.0
const EARLY_GRACE := 45.0
const LATE_GRACE := 90.0
## A stop the front has come this close to and then left this far behind is skipped.
const APPROACH := 45.0
const SKIP_BEHIND := 25.0
const SKIP_PENALTY := 60
const MAX_SKIPS := 2
const NEAR_STOP := 60.0
const NEAR_STOP_KMH := 20.0
const ZONE_KMH := 25.0
## Seconds over a limit before it costs, and between two such costs.
const SPEED_GRACE := 2.0
const SPEED_EVERY := 6.0
const SPEED_PENALTY := 10
const DOORS_MOVING_PENALTY := 15
const MOVING_OPEN_PENALTY := 30
const PERSON_PENALTY := 50
const VEHICLE_PENALTY := 20
const PAY_PER_STOP := 25
const GOLD_SHARE := 0.85
const SILVER_SHARE := 0.65
const BRONZE_SHARE := 0.4
## The timetable's average speed (estimate; a city bus between stops in light traffic).
const TIMETABLE_SPEED := 22.0 / 3.6
const SEATS := 50


## One stop of the job: where its pole is, when it is due, who gets on and off.
class Stop:
	extends RefCounted
	var name := ""
	var name_ta := ""
	var x := 0.0
	var z := 0.0
	## Seconds after the start by which the bus is due here.
	var due := 0.0
	var boarding := 0
	var alighting := 0
	## Metres along the route (for the fare).
	var along := 0.0
	## Metres along the whole mapped route (where the stop's pole projects on it), and the pole as
	## mapped. `x`/`z` start at the pole and move to the bay at the kerb (`TransitJobs.bay_point`,
	## G-624) once the game knows the road there.
	var route_at := 0.0
	var pole := Vector2.ZERO
	var bay_fitted := false

	static func make(stop_name: String, px: float, pz: float, due_s: float, board: int, alight: int, along_m: float = 0.0) -> Stop:
		var s := Stop.new()
		s.name = stop_name
		s.x = px
		s.z = pz
		s.due = due_s
		s.boarding = board
		s.alighting = alight
		s.along = along_m
		s.pole = Vector2(px, pz)
		return s

	func position() -> Vector2:
		return Vector2(x, z)


var title := ""
var stops: Array[Stop] = []
## Metres of the whole job (fares are for the rest of it).
var length := 0.0
## Index of the stop to serve next (stops.size() once done).
var next := 0
var elapsed := 0.0
var started := false
var done := false
var failed := false
var fail_reason := ""
var score := 0
var fares := 0
var aboard := 0
var skips := 0
var crashes := 0
var doors_open := false
## At the stop now: served (doors opened in the bay), passengers still to alight and board, the
## time the doors have been open, and the parts already scored.
var serving := false
var to_alight := 0
var to_board := 0
var dwell_time := 0.0
var _board_clock := 0.0
var _approached := false
var _moving_open_cost := false
var _speeding := 0.0
var _speed_cool := 0.0
## Fares and passengers aboard when the stop being served was reached (a RETRY takes it back).
var _arrived_fares := 0
var _arrived_aboard := 0
## The last line of each kind the HUD shows (what was scored and why).
var last_note := ""
## Per stop: {bay, dwell, time, notes}.
var results: Array[Dictionary] = []


## A shift over `job_stops` (in order). `metres`: the route's length from the first stop to the last.
static func make(job_title: String, job_stops: Array[Stop], metres: float) -> BusRouteShift:
	var s := BusRouteShift.new()
	s.title = job_title
	s.stops = job_stops
	s.length = metres
	return s


## How many stops the job has.
func count() -> int:
	return stops.size()


func stop() -> Stop:
	return stops[next] if next < stops.size() else null


## The most points the job can give.
func max_score() -> int:
	return STOP_POINTS * stops.size()


## The share of the most points scored, 0..1.
func share() -> float:
	return clampf(float(score) / float(maxi(1, max_score())), 0.0, 1.0)


static func medal_for(share_of_max: float) -> String:
	if share_of_max >= GOLD_SHARE:
		return Medals.GOLD
	if share_of_max >= SILVER_SHARE:
		return Medals.SILVER
	if share_of_max >= BRONZE_SHARE:
		return Medals.BRONZE
	return Medals.NONE


## Whether the pole at `pole` is on the bus's kerb (left) side: India keeps left, the doors are
## on the left. `forward` is the bus's unit direction in world metres (x east, z south); `front`
## is the front door, on the bus's left side: a mark up to `KERB_SLACK` (half the bus) to the
## right of it still lies on the bus's left half (G-624: a bay on a narrow road).
static func kerb_side(front: Vector2, forward: Vector2, pole: Vector2) -> bool:
	var right := Vector2(-forward.y, forward.x)
	return (pole - front).dot(right) < KERB_SLACK


## Bay points for a front door `distance` m from the pole, on the kerb side or not.
static func bay_points(distance: float, on_kerb: bool) -> int:
	if not on_kerb or distance > BAY_FAR:
		return 0
	if distance <= BAY_GOOD:
		return BAY_POINTS
	return roundi(BAY_POINTS * 0.5 * (1.0 - (distance - BAY_GOOD) / (BAY_FAR - BAY_GOOD)))


## Timetable points for arriving `early_late` seconds after the due time (negative: early).
static func time_points(early_late: float) -> int:
	if early_late >= -EARLY_GRACE and early_late <= LATE_GRACE:
		return TIME_POINTS
	if early_late >= -EARLY_GRACE * 2.0 and early_late <= LATE_GRACE * 2.0:
		return TIME_POINTS / 2
	return 0


## Seconds the doors must stay open for this many people.
static func dwell_for(alight: int, board: int) -> float:
	return maxf(MIN_DWELL, alight * ALIGHT_EACH + board * BOARD_EACH)


## Seconds the doors still have to stay open at the stop being served: the rest of its dwell, or
## the people still getting off and on if that takes longer (the last stop: everyone gets off).
func wait_left() -> float:
	var s := stop()
	if not serving or s == null:
		return 0.0
	var people := to_alight * ALIGHT_EACH + to_board * BOARD_EACH - _board_clock
	return maxf(0.0, maxf(dwell_for(s.alighting, s.boarding) - dwell_time, people))


## Timetable due times for stops at these distances along the route, counted from leaving the
## first stop (due 0): driving at TIMETABLE_SPEED plus the dwell of the stops in between.
static func due_times(along: PackedFloat32Array, dwells: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var t := 0.0
	for k in along.size():
		if k > 0:
			t += (along[k] - along[k - 1]) / TIMETABLE_SPEED + (dwells[k - 1] if k > 1 else 0.0)
		out.append(t)
	return out


## The DOORS button. Opening is refused while moving (and costs points during the job).
func set_doors(open: bool, speed: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if done or failed:
		return events
	if open == doors_open:
		return events
	if open and absf(speed) > STOPPED:
		if started:
			_add(-DOORS_MOVING_PENALTY, Tr.t("bjob.note.doors_moving"), events)
		events.append({"type": "doors_refused"})
		return events
	doors_open = open
	if open:
		# Each opening can cost once if the bus then drives off with them open (anywhere).
		_moving_open_cost = false
	events.append({"type": "doors", "open": open})
	if not open and serving:
		_close_at_stop(events)
	return events


## A crash while on the job: `what` "person" or "vehicle".
func crash(what: String) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if done or failed or not started:
		return events
	crashes += 1
	if what == "person":
		_add(-PERSON_PENALTY, Tr.t("bjob.note.hit_person"), events)
	else:
		_add(-VEHICLE_PENALTY, Tr.t("bjob.note.hit_vehicle"), events)
	return events


## One step. `front`: the front door's point in world metres; `forward`: the bus's unit direction;
## `speed` m/s; `in_zone`: inside a quiet zone (a temple's peace zone, a school); `powered`: the
## driver has the bus under power (gas, or reversing). A bus shoved by the traffic with its doors
## open has not driven off: the doors stay open and the dwell waits until it stands again.
func step(dt: float, front: Vector2, forward: Vector2, speed: float, in_zone: bool = false, powered: bool = true) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if done or failed or stops.is_empty():
		return events
	if not started:
		started = true
		events.append({"type": "started"})
	elapsed += dt
	_speed_cool = maxf(0.0, _speed_cool - dt)
	var s := stop()
	if s == null:
		return events
	var d := front.distance_to(s.position())
	# Driving off with the doors open.
	if doors_open and absf(speed) > MOVING_OPEN and powered:
		if not _moving_open_cost:
			_moving_open_cost = true
			_add(-MOVING_OPEN_PENALTY, Tr.t("bjob.note.moving_open"), events)
		doors_open = false
		events.append({"type": "doors", "open": false})
		if serving:
			_close_at_stop(events)
			return events
	if serving:
		if doors_open and absf(speed) <= STOPPED:
			dwell_time += dt
			_board_clock += dt
			# First everyone off, then everyone on.
			while to_alight > 0 and _board_clock >= ALIGHT_EACH:
				_board_clock -= ALIGHT_EACH
				to_alight -= 1
				aboard = maxi(0, aboard - 1)
				events.append({"type": "alighted", "left": to_alight})
			while to_alight == 0 and to_board > 0 and _board_clock >= BOARD_EACH:
				_board_clock -= BOARD_EACH
				to_board -= 1
				aboard = mini(SEATS, aboard + 1)
				var fare := TransitFare.ticket(maxf(0.0, length - s.along))
				fares += fare
				events.append({"type": "boarded", "left": to_board, "fare": fare})
			if to_alight == 0 and to_board == 0 and dwell_time >= dwell_for(s.alighting, s.boarding):
				if not bool(results[next].get("ready", false)):
					results[next]["ready"] = true
					events.append({"type": "ready"})
		return events
	# Approaching the next stop: the speed near it, then the bay when the doors open.
	if d < APPROACH:
		_approached = true
	_speed_rules(dt, d, speed, in_zone, events)
	if doors_open and absf(speed) <= STOPPED and d <= BAY_FAR:
		_arrive(front, forward, d, events)
		return events
	# Skipped: came close, then left it behind; or reached the stop after it.
	var behind := _approached and d > SKIP_BEHIND and (s.position() - front).dot(forward) < 0.0
	var at_after := next + 1 < stops.size() and front.distance_to(stops[next + 1].position()) < APPROACH * 0.5
	if behind or at_after:
		_skip(events)
	return events


func _speed_rules(dt: float, d: float, speed: float, in_zone: bool, events: Array[Dictionary]) -> void:
	var kmh := absf(speed) * 3.6
	var limit := INF
	var why := ""
	if d < NEAR_STOP:
		limit = NEAR_STOP_KMH
		why = Tr.t("bjob.note.fast_stop", [roundi(NEAR_STOP_KMH)])
	if in_zone and ZONE_KMH < limit:
		limit = ZONE_KMH
		why = Tr.t("bjob.note.fast_zone", [roundi(ZONE_KMH)])
	if kmh > limit:
		_speeding += dt
		if _speeding > SPEED_GRACE and _speed_cool <= 0.0:
			_speed_cool = SPEED_EVERY
			_speeding = 0.0
			_add(-SPEED_PENALTY, why, events)
	else:
		_speeding = maxf(0.0, _speeding - dt)


func _arrive(front: Vector2, forward: Vector2, d: float, events: Array[Dictionary]) -> void:
	var s := stop()
	var on_kerb := kerb_side(front, forward, s.position())
	var bay := bay_points(d, on_kerb)
	var late := elapsed - s.due
	var tp := time_points(late) if next > 0 else TIME_POINTS
	var notes: Array[String] = []
	if not on_kerb:
		notes.append(Tr.t("bjob.note.wrong_side"))
	elif d <= BAY_GOOD:
		notes.append(Tr.t("bjob.note.bay_good", ["%.1f" % d]))
	else:
		notes.append(Tr.t("bjob.note.bay_far", ["%.1f" % d]))
	if next > 0:
		if late < -EARLY_GRACE:
			notes.append(Tr.t("bjob.note.early", [roundi(-late)]))
		elif late > LATE_GRACE:
			notes.append(Tr.t("bjob.note.late", [roundi(late)]))
		else:
			notes.append(Tr.t("bjob.note.on_time"))
	serving = true
	_arrived_fares = fares
	_arrived_aboard = aboard
	dwell_time = 0.0
	_board_clock = 0.0
	to_alight = mini(s.alighting, aboard)
	to_board = s.boarding if next < stops.size() - 1 else 0
	if next == stops.size() - 1:
		# Everyone off at the end of the route.
		to_alight = aboard
	results.append({"bay": bay, "time": tp, "dwell": 0, "distance": d, "kerb": on_kerb, "late": late, "notes": notes, "ready": false})
	_add(bay + tp, ", ".join(notes), events)
	events.append({"type": "arrived", "index": next, "bay": bay, "time": tp, "distance": d, "kerb": on_kerb})


## The doors closed at a stop: the dwell is scored and the stop is served.
func _close_at_stop(events: Array[Dictionary]) -> void:
	var s := stop()
	var full := to_alight == 0 and to_board == 0 and dwell_time >= dwell_for(s.alighting, s.boarding)
	var dp := DWELL_POINTS if full else 0
	if full:
		_add(dp, Tr.t("bjob.note.dwell_done"), events)
	elif to_board + to_alight == 0:
		# Nobody left to wait for, but the doors shut before the stop's time was over.
		_add(0, Tr.t("bjob.note.too_soon", [ceili(wait_left())]), events)
	else:
		# Those still waiting to get on and those who could not get off (at the last stop, everyone).
		_add(0, Tr.t("bjob.note.left_behind", [to_board + to_alight]), events)
	results[next]["dwell"] = dp
	results[next]["left"] = to_board
	results[next]["kept_aboard"] = to_alight
	serving = false
	to_alight = 0
	to_board = 0
	_moving_open_cost = false
	_approached = false
	events.append({"type": "served", "index": next, "dwell": dp})
	# The timetable runs from leaving the first stop.
	if next == 0:
		elapsed = 0.0
	next += 1
	if next >= stops.size():
		done = true
		events.append({"type": "completed"})


func _skip(events: Array[Dictionary]) -> void:
	skips += 1
	_add(-SKIP_PENALTY, Tr.t("bjob.note.skipped", [stop().name]), events)
	results.append({"bay": 0, "time": 0, "dwell": 0, "skipped": true, "notes": []})
	events.append({"type": "skipped", "index": next})
	_approached = false
	next += 1
	if skips > MAX_SKIPS:
		failed = true
		fail_reason = Tr.t("bjob.fail.skips", [skips])
		events.append({"type": "failed", "reason": fail_reason})
	elif next >= stops.size():
		done = true
		events.append({"type": "completed"})


func _add(points: int, why: String, events: Array[Dictionary]) -> void:
	score += points
	last_note = Tr.t("bjob.note.points", ["+" if points >= 0 else "", points, why])
	events.append({"type": "scored", "points": points, "why": why})


## Give up (the bus left behind, the player arrested): the job fails.
func abandon(reason: String) -> void:
	if done or failed:
		return
	failed = true
	fail_reason = reason


## RETRY after a failure: the job goes on before the stop it failed at (the game puts the bus there
## and the timetable's clock at that stop's due time). A stop being served when it failed is served
## again from the start: its bay and time points, its fares and its passengers are taken back, so
## it is scored once. A failure by skips goes back to the last stop skipped (also when that was the
## last stop). Penalties already scored stay; the skip allowance starts again. False if not failed.
func resume() -> bool:
	if not failed or done or stops.is_empty():
		return false
	if serving and not results.is_empty():
		var r: Dictionary = results.pop_back()
		score -= int(r.get("bay", 0)) + int(r.get("time", 0))
		fares = _arrived_fares
		aboard = _arrived_aboard
	elif skips > MAX_SKIPS and next > 0 and not results.is_empty() and bool(results[results.size() - 1].get("skipped", false)):
		results.pop_back()
		next -= 1
	next = clampi(next, 0, stops.size() - 1)
	while results.size() > next:
		results.pop_back()
	failed = false
	fail_reason = ""
	skips = 0
	serving = false
	doors_open = false
	to_alight = 0
	to_board = 0
	dwell_time = 0.0
	_board_clock = 0.0
	_approached = false
	_moving_open_cost = false
	_speeding = 0.0
	_speed_cool = 0.0
	elapsed = stops[next].due
	return true


## Rupees for a finished job: the fares, plus the pay for the stops at the score's share.
func pay() -> int:
	return fares + roundi(PAY_PER_STOP * stops.size() * share())


## The final result: {score, max, share, medal, pay, fares, skips, crashes}.
func result() -> Dictionary:
	return {"score": score, "max": max_score(), "share": share(), "medal": medal_for(share()), "pay": pay(), "fares": fares, "skips": skips, "crashes": crashes}


## The HUD's lines, rules first, each a short sentence (the plates panel draws them).
## `front`: as for `step`.
func hud_lines(front: Vector2) -> PackedStringArray:
	var out := PackedStringArray()
	if done:
		out.append(Tr.t("bjob.hud.done", [score, max_score()]))
		return out
	var s := stop()
	if s == null:
		return out
	var label := s.name if s.name != "" else Tr.t("bjob.hud.unnamed")
	out.append(Tr.t("bjob.hud.stop", [next + 1, stops.size(), label, roundi(front.distance_to(s.position()))]))
	if serving:
		# Until the dwell is over (the last few seconds with nobody left count too): closing now
		# gives no dwell points.
		if wait_left() > 0.0:
			out.append(Tr.t("bjob.hud.boarding", [to_board, to_alight, ceili(wait_left())]))
		else:
			out.append(Tr.t("bjob.hud.close_doors"))
	elif front.distance_to(s.position()) < NEAR_STOP:
		out.append(Tr.t("bjob.hud.bay_rule", [roundi(BAY_GOOD)]))
		out.append(Tr.t("bjob.hud.doors_rule"))
	else:
		out.append(Tr.t("bjob.hud.slow_rule", [roundi(NEAR_STOP_KMH), roundi(NEAR_STOP)]))
	if next > 0:
		var late := elapsed - s.due
		out.append(Tr.t("bjob.hud.late", [_clock(late)]) if late > 0.0 else Tr.t("bjob.hud.early", [_clock(-late)]))
	out.append(Tr.t("bjob.hud.score", [score, fares, aboard, skips, MAX_SKIPS + 1]))
	if last_note != "":
		out.append(last_note)
	return out


static func _clock(seconds: float) -> String:
	var t := roundi(absf(seconds))
	return "%d:%02d" % [t / 60, t % 60]
