class_name TransitJobDriver
extends RefCounted
## A scripted driver for the bus route and train side jobs (G-616, G-617) in the real game, shared
## by the scene test and the screenshot tool. It drives like a player: the bus through `Driving`
## (gas, brake, handbrake, steer) and the DOORS plate, the train through the rail HUD's lever and
## vigilance handle. It never moves a vehicle itself. Not a test file and not game code.

## Cruise and near-stop speeds (m/s): under the job's 20 km/h near a stop.
const CRUISE := 8.0
## Into the bay slower than `StreetHits.FALL_FROM` (4 m/s): people stand at the kerb there, and the
## speed swings 0.7 m/s above this.
const NEAR := 3.2
## The bus's centre this far left of the route's centre line (as the job places it).
const LANE := 3.0

var tree: SceneTree
var main: Main
var jobs: TransitJobsLayer
## What happened, for a failing test's message.
var notes: PackedStringArray = PackedStringArray()
## Press DOORS once while the bus goes faster than 2 m/s (the rule test), and whether it was.
var press_doors_moving := false
var pressed_moving := false


func _init(game: Main) -> void:
	main = game
	tree = game.get_tree()
	jobs = game.transit_jobs


# --- Bus ----------------------------------------------------------------------------------------


## Metres along `route` of the point nearest `p`, searched from `hint` - 40 to `hint` + 80.
static func along(route: TransitNetwork.Route, p: Vector2, hint: float) -> float:
	var best := hint
	var bd := INF
	var a := maxf(0.0, hint - 40.0)
	while a <= minf(route.length(), hint + 80.0):
		var d := route.point_at(a).distance_squared_to(p)
		if d < bd:
			bd = d
			best = a
		a += 0.5
	return best


## Metres along the route of the job's stop `k`.
func stop_along(k: int) -> float:
	var s := jobs.shift.stops[k]
	if s.route_at > 0.0:
		return s.route_at
	var route := jobs.route
	var best := 0.0
	var bd := INF
	for i in route.stops.size():
		var d := main.transit.network.stops[route.stops[i]].position.distance_to(s.pole)
		if d < bd:
			bd = d
			best = route.stop_at[i]
	return best


static func left_of(route: TransitNetwork.Route, a: float) -> Vector2:
	var f := route.direction_at(a)
	return Vector2(f.y, -f.x)


## How far left of the centre line the bus runs at `a`: `LANE`, edging towards the stop's mark
## (its bay at the kerb, G-624) over the last 40 m so the front door ends beside it.
func lane_at(a: float, stop_a: float, pole: Vector2) -> float:
	var route := jobs.route
	var pole_left := (pole - route.point_at(stop_a)).dot(left_of(route, stop_a))
	# The door is on the bus's left side, 1.3 m from its middle.
	var bay := clampf(pole_left - 1.3, 1.0, 6.0)
	var t := clampf(1.0 - (stop_a - a) / 40.0, 0.0, 1.0)
	return lerpf(LANE, bay, t * t * (3.0 - 2.0 * t))


## Drive the bus the player is driving to the job's stop `k`: the front door stops `short` metres
## before the pole's point on the route (0: level with it). Ends standing, the handbrake on.
func drive_to_stop(k: int, short: float = 0.0, max_frames: int = 60 * 240) -> bool:
	var d := main.play_wiring.driving
	var route := jobs.route
	var v := jobs.driven_bus()
	if v == null:
		notes.append("no bus driven")
		return false
	var target := stop_along(k) - short
	var pole := jobs.shift.stops[k].position()
	# From the last stop (or the job bus's place before the first).
	var door_a := along(route, TransitJobsLayer.front_door(v), stop_along(maxi(0, k - 1)) - 40.0)
	var still := 0
	var stuck := 0
	var held := 0
	var push := 0
	d.handbrake = false
	for frame in max_frames:
		v = jobs.driven_bus()
		if v == null:
			notes.append("left the bus at frame %d" % frame)
			return false
		# The mark moves to the bay once the job has looked at the road there (its next step).
		pole = jobs.shift.stops[k].position() if jobs.shift != null and k < jobs.shift.count() else pole
		var door := TransitJobsLayer.front_door(v)
		door_a = along(route, door, door_a)
		var left := target - door_a
		var speed := v.forward_speed()
		stuck = stuck + 1 if d.gas and absf(speed) < 0.3 else 0
		if stuck == 120:
			notes.append("stop %d: held at %.1f m/s with the gas on; %s" % [k, speed, blockers(v)])
		if press_doors_moving and speed > 2.0:
			press_doors_moving = false
			pressed_moving = true
			jobs.press_doors()
		var want := minf(CRUISE, sqrt(maxf(0.0, 2.0 * 1.0 * maxf(0.0, left - 0.8))))
		if stop_along(k) - door_a < 75.0:
			want = minf(want, NEAR)
		# Close enough (the bay counts 6 m), held against the kerb for 3 s near the mark, or held
		# 3 s by a bus standing in the bay ahead with the mark within the bay's reach.
		var arrive := left < 2.0 or (stuck > 180 and left < 8.0) or (held > 180 and left < 5.0)
		if arrive:
			want = 0.0
		else:
			# Like a driver: keep behind the traffic and people in the bus's path (a queue at a light,
			# a route bus standing at the stop), never push through them.
			# After 20 s held (two drivers waiting for each other) it creeps on for 4 s.
			if held >= 60 * 20:
				held = 0
				push = 60 * 4
				notes.append("stop %d: held 20 s by %s; creeping on" % [k, ahead_of(v)])
			if push > 0:
				push -= 1
				want = minf(want, 1.5)
			else:
				want = minf(want, sqrt(maxf(0.0, 2.0 * 1.5 * maxf(0.0, gap_ahead(v) - 3.0))))
		# Steer at the lane 9 m ahead of the bus's middle.
		var here := WorldOrigin.to_world(v.global_position)
		var mid_a := along(route, here, door_a - 5.0)
		var aim_a := mid_a + 9.0
		var aim := route.point_at(aim_a) + left_of(route, aim_a) * lane_at(aim_a, stop_along(k), pole)
		var heading := atan2(-(aim.x - here.x), -(aim.y - here.y))
		var err := wrapf(heading - v.yaw(), -PI, PI)
		d.steer = clampf(-err * 2.2, -1.0, 1.0)
		if not arrive and frame % 600 == 300:
			var crash := "" if d.last_crash == null else "%s %.0f km/h" % [d.last_crash.type, d.last_crash.impact_kmh]
			notes.append("stop %d t=%ds: %.0f m to go, %.1f m/s (want %.1f), gear %s, gas %s brake %s, off the lane %.1f m, crash %s; %s" % [k, frame / 60, left, speed, want, d.gear_label(), d.gas, d.brake, here.distance_to(route.point_at(mid_a) + left_of(route, mid_a) * LANE), crash, ahead_of(v)])
		if arrive:
			d.gas = false
			d.brake = speed > 0.3
			d.brake_amount = 1.0
			if speed <= 0.3:
				d.handbrake = true
				d.brake = false
				still += 1
				if still > 20:
					d.steer = 0.0
					notes.append("stop %d: door %.1f m from the pole, %.1f m before the mark" % [k, door.distance_to(pole), left])
					return true
		elif want < 0.3:
			# Held by the traffic ahead: on the brake, not the handbrake, until it moves.
			still = 0
			held += 1
			d.handbrake = false
			d.gas = false
			d.brake = true
			d.brake_amount = 1.0
		else:
			still = 0
			held = 0
			d.handbrake = false
			d.gas = speed < want - 0.3
			d.gas_amount = 1.0 if speed < want - 2.0 else 0.5
			d.brake = speed > want + 0.7
			d.brake_amount = clampf((speed - want) / 3.0, 0.3, 1.0)
		await tree.physics_frame
	d.gas = false
	d.steer = 0.0
	notes.append("stop %d: not reached in %d frames (%.0f m left)" % [k, max_frames, target - door_a])
	return false


## What the bus's boxes touch (grown by 0.25 m), for a stuck run's message: each collider's name,
## its parent's and where it is in the bus's frame (x right, z ahead of the middle, y up), metres.
func blockers(v: Vehicle) -> String:
	var out := PackedStringArray()
	var space := v.get_world_3d().direct_space_state
	var seen: Dictionary = {}
	for c in v.get_children():
		var cs := c as CollisionShape3D
		if cs == null or not (cs.shape is BoxShape3D):
			continue
		var grown := BoxShape3D.new()
		grown.size = (cs.shape as BoxShape3D).size + Vector3(0.5, 0.0, 0.5)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = grown
		q.transform = cs.global_transform
		q.collision_mask = v.collision_mask
		q.exclude = [v.get_rid()]
		for hit in space.intersect_shape(q, 16):
			var obj: Object = hit.get("collider")
			var key := "%d:%d" % [int(hit.get("collider_id", 0)), int(hit.get("shape", 0))]
			if obj == null or seen.has(key):
				continue
			seen[key] = true
			var n := obj as Node
			out.append("%s/%s#%d" % [n.get_parent().name if n != null and n.get_parent() != null else "?", n.name if n != null else str(obj), int(hit.get("shape", 0))])
		# The deepest contact of this box, in the bus's frame.
		var rest := space.get_rest_info(q)
		if not rest.is_empty():
			var local := v.global_transform.affine_inverse() * (rest["point"] as Vector3)
			out.append("(%s deepest at x %.1f ahead %.1f up %.1f)" % [cs.name, local.x, -local.z, local.y])
	return "touching: " + ("nothing" if out.is_empty() else ", ".join(out))


## Metres of clear road ahead of `v`'s nose: to the nearest vehicle or walker within 40 m whose
## footprint overlaps the bus's path (its width and a little more). INF: nothing.
func gap_ahead(v: Vehicle) -> float:
	var here := WorldOrigin.to_world(v.global_position)
	var f := Vector2(-sin(v.yaw()), -cos(v.yaw()))
	var right := Vector2(-f.y, f.x)
	var half_len := v.type.spec.half_extents.z
	var half_w := v.type.spec.half_extents.x
	var best := INF
	var traffic := main.life.population.traffic
	for a in traffic.agents:
		if not a.active:
			continue
		var kind := traffic.kinds[a.kind]
		best = minf(best, _gap_to(a.pos - here, f, right, half_len, half_w, kind.half_length, kind.half_width + 0.4))
	# People only right in front of the bus (not those on the footpath beside a bay).
	for a in main.life.population.walkers.agents:
		if a.active:
			best = minf(best, _gap_to(a.pos - here, f, right, half_len, half_w, 0.3, 0.6))
	return best


static func _gap_to(rel: Vector2, f: Vector2, right: Vector2, half_len: float, half_w: float, their_len: float, their_w: float) -> float:
	var ahead := rel.dot(f)
	if ahead <= 0.0 or ahead > 40.0 or absf(rel.dot(right)) > half_w + their_w:
		return INF
	return ahead - half_len - their_len


## The traffic within 25 m ahead of `v` (for a stuck run's message).
func ahead_of(v: Vehicle) -> String:
	var out := PackedStringArray()
	var here := WorldOrigin.to_world(v.global_position)
	var f := Vector2(-sin(v.yaw()), -cos(v.yaw()))
	var traffic := main.life.population.traffic
	for a in traffic.agents:
		if not a.active:
			continue
		var rel := a.pos - here
		if rel.dot(f) > 0.0 and rel.length() < 25.0:
			var routed := main.transit.buses != null and main.transit.buses.follows.has(a.id)
			out.append("%s#%d %.0fm %.1fm/s side %.1f%s%s%s" % [traffic.kinds[a.kind].group, a.id, rel.length(), a.speed, rel.dot(Vector2(-f.y, f.x)), " route" if routed else "", " signal" if a.at_signal else "", " giving-way" if a.giving_way else ""])
	for a in main.life.population.walkers.agents:
		var rel := a.pos - here
		if a.active and rel.dot(f) > 0.0 and rel.length() < 25.0:
			out.append("walker#%d %.0fm side %.1f" % [a.id, rel.length(), rel.dot(Vector2(-f.y, f.x))])
	return "ahead: " + ", ".join(out)


## At a stop: open the doors (DOORS), wait while people get off and on, close them. With
## `close_early` the doors shut after a second (people left behind). True when served.
func serve(k: int, close_early: bool = false, max_frames: int = 60 * 60) -> bool:
	var shift := jobs.shift
	if shift == null:
		return false
	jobs.press_doors()
	# The shift takes the stop at its next step with the doors open.
	for i in 10:
		if shift.serving:
			break
		await tree.physics_frame
	if not shift.serving:
		notes.append("stop %d: the doors did not serve it (%s)" % [k, shift.last_note])
		return false
	if close_early:
		for i in 60:
			await tree.physics_frame
	else:
		var fastest := 0.0
		var ready := false
		for frame in max_frames:
			if shift.results.size() > k and bool(shift.results[k].get("ready", false)):
				ready = true
				break
			var v := jobs.driven_bus()
			if v != null:
				var sp := absf(v.forward_speed())
				if sp > 1.0 and fastest <= 1.0:
					notes.append("stop %d: the bus moved at %.1f m/s with the doors open (throttle %.2f, handbrake %s); %s; %s" % [k, sp, v.throttle, main.play_wiring.driving.handbrake, blockers(v), ahead_of(v)])
				fastest = maxf(fastest, sp)
			await tree.physics_frame
		if not ready:
			notes.append("stop %d: not ready in %d s: doors %s, serving %s, %d to get off, %d to get on, open %.1f s, fastest %.2f m/s while open; %s" % [k, max_frames / 60, shift.doors_open, shift.serving, shift.to_alight, shift.to_board, shift.dwell_time, fastest, shift.last_note])
	jobs.press_doors()
	main.play_wiring.driving.handbrake = false
	return true


# --- Train --------------------------------------------------------------------------------------


## Drive the player's cab to the next stop's mark and stand there with the doors open (the cab
## opens them). Holds the vigilance handle and waits at a red starter signal.
func drive_cab_to_next(max_frames: int = 60 * 400) -> bool:
	var rail := main.railway
	var cab := rail.cab
	if cab == null:
		return false
	rail.hud.handle.set_held(true)
	var made := cab.stops_made
	for frame in max_frames:
		cab = rail.cab
		if cab == null:
			notes.append("out of the cab")
			return false
		if cab.stops_made > made and cab.doors_open and cab.v < 0.2:
			return true
		var mark := cab.to_mark()
		# A red starter behind the last stop (the train ahead): wait before it.
		if not cab.doors_open and cab.next > 0 and cab.aspect(cab.next - 1) == &"red":
			var sig := cab.line.stops[cab.next - 1].s + CabDrive.SIGNAL_AHEAD - cab.s
			if sig > 0.0:
				mark = minf(mark, sig - 3.0)
		var ahead := cab.v * cab.v / (2.0 * 0.4) + 30.0
		var lim := minf(cab.limit(), cab.limit_at(cab.s + ahead)) / 3.6 - 1.5
		var want := minf(lim, sqrt(maxf(0.0, 2.0 * 0.4 * maxf(0.0, mark - 0.5))))
		var notch := CabDrive.OFF
		if cab.doors_open:
			notch = CabDrive.OFF
		elif cab.v > want + 0.2:
			notch = 1 if cab.v > want + 1.5 else (2 if cab.v > want + 0.7 else 3)
		elif cab.v < want - 0.5:
			notch = 8 if mark > 300.0 else 6
		if mark < 1.0 and cab.v > 0.0:
			notch = 1
		if rail.hud.lever != null:
			rail.hud.lever.set_notch(notch, true)
		await tree.physics_frame
	notes.append("cab: not at the next mark in %d frames (%.0f m)" % [max_frames, cab.to_mark()])
	return false
