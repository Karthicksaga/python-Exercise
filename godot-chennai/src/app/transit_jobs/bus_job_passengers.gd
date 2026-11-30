class_name BusJobPassengers
extends Node
## The people of the bus route job (G-790, the owner's complaint of 29 Nov: "when passengers board,
## they don't sit in the bus, they just stand"). The rules (`BusRouteShift`) only count people; this
## draws them: each one who boards waits on the pavement by the front door, walks in, up the step
## and down the aisle to a free seat of the bus's own manifest (`VehicleType.seats`) and sits
## (`SeatPose.passenger`, as the transit layer's seated passengers); standing by the aisle only
## when every seat is taken. Each one who alights gets up, walks to the door, down the step and away
## along the pavement, then is gone. All the walking is `BusBoarding`, the plan the player's own
## boarding uses, in the bus's frame, so it fits every bus model.
## People are cast adults (`CastPicker.walker`, `PeoplePool.make_view`). They are children of the
## bus's model, so they move with it and roll with it.

const FIRST_ID := 41
## Boarders wait this far outside the door (m), spread along the kerb this far apart (m).
const WAIT_OUT := 2.4
const SPREAD := 0.7
## Alighters walk this far beyond the door's pavement spot before they are gone (m).
const WALK_AWAY := 5.0
## Standing places of a full bus: rows back from the conductor's seat (m), and across the aisle.
const STAND_ROW := 0.6
const STAND_ACROSS := 0.4
## People at a stop hurry: their plans run this much faster than the player's own boarding.
const HURRY := 1.6


class Rider:
	extends RefCounted
	var view: PersonView = null
	var plan: BusBoarding = null
	var time := 0.0
	var seat := -1
	var waiting := false
	var leaving := false
	## Seated or standing in the bus, no longer walking.
	var settled := false
	var gone := false


var bus: Vehicle = null
var pool: PeoplePool = null
var cast: CastPicker = null
## Everyone drawn now.
var riders: Array[Rider] = []
var _count := 0
var _taken := PackedInt32Array()
var _conductor := Vector3.ZERO
var _pose: SeatPose = null


func setup(people_pool: PeoplePool, picker: CastPicker) -> void:
	pool = people_pool
	cast = picker


## Start with this bus (every rider of an earlier one is gone).
func bind(v: Vehicle) -> void:
	if v == bus:
		return
	clear()
	bus = v
	if v == null:
		return
	var t := v.type
	var manifest := VehicleCatalog.manifest_for(t)
	_conductor = BusBoarding.conductor_of(t, manifest.data if manifest != null else {})
	var drop := clampf((t.seats[0].y if not t.seats.is_empty() else 0.5) - BusBoarding.floor_of(t), 0.3, 0.5)
	_pose = SeatPose.passenger(BusBoarding.SEAT_HIP, drop)


func clear() -> void:
	for r in riders:
		_release(r)
	riders.clear()
	_taken = PackedInt32Array()
	bus = null


func _release(r: Rider) -> void:
	if r.view != null and is_instance_valid(r.view):
		r.view.queue_free()
	r.view = null
	r.gone = true


func _prune() -> void:
	var kept: Array[Rider] = []
	for r in riders:
		if not r.gone:
			kept.append(r)
	riders = kept


func _local(p: Vector3) -> Vector3:
	return p - bus.model.position


func _new_view() -> PersonView:
	if pool == null or cast == null or bus == null:
		return null
	_count += 1
	# One step at a time through the walkers: a stride of 7 over the 14-walker cast (Low) gave only
	# two people, every other passenger the same one (seen in the bus shots, 29 Nov 2026).
	var who := cast.walker(FIRST_ID + _count)
	if who == "":
		return null
	var view := pool.make_view(who)
	if view == null:
		return null
	bus.model.add_child(view)
	return view


## People waiting on the pavement at the door (the stop's boarders), idle until `board`.
func wait_for(n: int) -> void:
	for i in n:
		var r := _make_boarder()
		if r != null:
			r.waiting = true
			_place(r)


## Someone gets on: the first of those waiting (else one who just arrives) walks from the pavement
## by the front door to a free seat (else a standing place).
func board() -> Rider:
	for r in riders:
		if r.waiting and not r.gone:
			r.waiting = false
			return r
	var made := _make_boarder()
	if made != null:
		_place(made)
	return made


func _make_boarder() -> Rider:
	if bus == null or bus.type.entry.aisle.is_empty():
		return null
	var t := bus.type
	var view := _new_view()
	if view == null:
		return null
	var r := Rider.new()
	r.view = view
	var ground := bus.model.position.y
	var side := -1.0 if t.entry.point.x < 0.0 else 1.0
	var door := Vector3(t.entry.point.x, ground, t.entry.point.y)
	var k := _count % 5
	var start := door + Vector3(side * (WAIT_OUT + 0.3 * float(k % 2)), 0.0, (float(k) - 2.0) * SPREAD)
	r.seat = BusBoarding.choose_seat(t, _conductor, _taken, false)
	r.plan = BusBoarding.board(t, start, ground, _conductor, r.seat).without_ticket()
	if r.seat >= 0:
		_taken.append(r.seat)
	else:
		var standing := 0
		for o in riders:
			if o.seat < 0 and not o.leaving and not o.gone:
				standing += 1
		var across := STAND_ACROSS * (1.0 if standing % 2 == 0 else -1.0)
		var row := float(floori(standing * 0.5))
		r.plan.stand_at(Vector3(across, BusBoarding.floor_of(t), _conductor.z + BusBoarding.STAND_BEHIND + STAND_ROW * row))
	riders.append(r)
	return r


## Someone gets off: the one sitting longest stands up, walks to the door and away. Null when
## nobody is drawn aboard.
func alight() -> Rider:
	if bus == null:
		return null
	var pick: Rider = null
	for r in riders:
		if r.settled and not r.leaving and not r.gone:
			pick = r
			break
	if pick == null:
		return null
	var t := bus.type
	var ground := bus.model.position.y
	var sat := pick.seat >= 0
	var side := -1.0 if t.entry.point.x < 0.0 else 1.0
	var away := Vector3(t.entry.point.x + side * WALK_AWAY, ground, t.entry.point.y)
	pick.plan = BusBoarding.alight(t, pick.plan.ride_point, sat, ground).walk_on(away)
	if sat:
		var at := _taken.find(pick.seat)
		if at >= 0:
			_taken.remove_at(at)
	pick.leaving = true
	pick.settled = false
	pick.time = 0.0
	return pick


## The doors shut: whoever is still outside has missed the bus.
func doors_closed() -> void:
	for r in riders:
		if r.gone or r.plan == null:
			continue
		if r.leaving:
			# Still in the bus when it leaves: they got off out of sight (the rules said so).
			if r.time < r.plan.total():
				_release(r)
			continue
		if r.settled:
			continue
		if r.waiting:
			if r.seat >= 0:
				var at := _taken.find(r.seat)
				if at >= 0:
					_taken.remove_at(at)
			_release(r)
			continue
		# The rules counted them on board, so they are: still on the step or in the aisle when the
		# doors shut, they are drawn in their place at once (dropping them left fewer people drawn
		# than counted, G-790).
		r.time = r.plan.total()
		_place(r)
	_prune()


## How many are seated or standing in the bus now, and how many of them sit.
func aboard() -> int:
	var n := 0
	for r in riders:
		if r.settled and not r.leaving:
			n += 1
	return n


func seated() -> int:
	var n := 0
	for r in riders:
		if r.settled and not r.leaving and r.seat >= 0:
			n += 1
	return n


func _process(dt: float) -> void:
	if bus == null or not is_instance_valid(bus) or bus.model == null:
		return
	step(dt)


## Move everyone on along their plans (tests call it with game-time steps too).
func step(dt: float) -> void:
	var any_gone := false
	for r in riders:
		if r.gone or r.plan == null:
			continue
		if not r.waiting:
			r.time += dt * HURRY
		_place(r)
		if r.view != null:
			r.view.advance(dt, 4.0, true)
		if r.leaving and bool(r.plan.sample(r.time)["done"]):
			_release(r)
			any_gone = true
	if any_gone:
		_prune()


func _place(r: Rider) -> void:
	var s := r.plan.sample(r.time)
	var view := r.view
	view.position = _local(s["position"] as Vector3)
	view.rotation = Vector3(0.0, float(s["yaw"]), 0.0)
	if r.waiting:
		view.set_seat(null)
		view.play(&"idle")
		return
	var sit := float(s["sit"])
	if not r.leaving and bool(s["done"]):
		r.settled = true
	if r.settled and not r.leaving:
		view.rotation = Vector3.ZERO
		if r.seat >= 0:
			view.set_seat(_pose)
		else:
			view.set_seat(null)
			view.play(&"idle")
		return
	if sit > 0.0:
		view.rotation = Vector3.ZERO
		view.set_seat(_pose)
	elif float(s["speed"]) > 0.0 or StringName(s["kind"]) == BusBoarding.STEP:
		view.set_seat(null)
		view.play(&"walk", BusBoarding.PACE * HURRY)
	else:
		view.set_seat(null)
		view.play(&"idle")
