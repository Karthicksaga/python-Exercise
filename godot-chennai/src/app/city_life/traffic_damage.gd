class_name TrafficDamage
extends Node
## AI traffic the player has set on fire (decision G-990). Hits are judged by `Driving` (each view
## keeps its own `VehicleHealth`) and the fire is drawn by `DrivingWiring`; this node does what
## only the life layer can, between the AI's steps:
## - a vehicle whose bonnet is in flames stops where it is: its agent is held, it is no longer
##   drawn by the AI (`CityLife.taken`) and walkers near by run off;
## - its driver (an adult from the cast) is seen in the seat for a moment, gets out on the driver's
##   side, runs off and is gone once out of the way (G-1380);
## - a burned-out wreck no longer holds its lane: the traffic behind passes it as it passes a parked
##   vehicle (`AgentSystem.Agent.wreck`, the wreck fed to the AI as an obstacle; G-1380). While it
##   still burns they wait behind it;
## - once the wreck has faded it is handed back: hidden, repaired and the agent let go to a new
##   place out of sight (the AI's respawn);
## - a view whose agent was respawned while it was only dented is a new vehicle: clean again.

## Walkers within this many metres of a vehicle catching fire run off for this long.
const SCARE_REACH := 14.0
const SCARE_SECONDS := 8.0
## The driver sits this long after the flames start (less on a short fuse: half of what is left),
## then is out and runs for `RUN_SECONDS` at `RUN_SPEED` m/s.
const BAIL_AFTER := 1.2
const RUN_SECONDS := 6.0
const RUN_SPEED := 3.4
## Out of the door: this far beyond the body's side, metres.
const DOOR_CLEAR := 0.7
## How far ahead a running driver looks for a wall or a vehicle, and the turns tried, radians.
const LOOK_AHEAD := 1.3
const TURNS: Array[float] = [0.0, 0.9, -0.9, 1.6, -1.6, 2.4, -2.4]


## A driver leaving a burning vehicle.
class Bail:
	extends RefCounted
	var figure: PersonView
	## The agent whose vehicle it was.
	var agent_id: int = -1
	## Seconds left in the seat, then seconds left running.
	var seated: float = 0.0
	var running: float = RUN_SECONDS
	var out: bool = false
	## Scene-space way run (flat, unit).
	var way: Vector3 = Vector3.ZERO


var life: CityLife
## Agents stopped by fire (agent id -> true).
var burning: Dictionary[int, bool] = {}
var bails: Array[Bail] = []


static func make(city_life: CityLife) -> TrafficDamage:
	var t := TrafficDamage.new()
	t.name = "TrafficDamage"
	t.life = city_life
	return t


func _ready() -> void:
	life.between_steps.connect(_step)
	life.add_obstacles(_wreck_circles)


func _step(dt: float) -> void:
	if life.population == null:
		return
	var traffic := life.population.traffic
	for i in mini(life.views.size(), traffic.agents.size()):
		var view := life.views[i]
		if view.body == null:
			continue
		var a := traffic.agents[i]
		if view.body_generation < 0:
			view.body_generation = a.generation
		if burning.has(i):
			if view.body.fade() >= 1.0:
				_hand_back(i, view, a)
			elif view.body.stage() == VehicleHealth.Stage.WRECK:
				a.wreck = true
			continue
		if view.disabled():
			if life.taken.has(i):
				continue  # carjacked: the player's now
			traffic.hold(a)
			life.taken[i] = true
			burning[i] = true
			life.population.walkers.scare(a.pos, SCARE_REACH, SCARE_SECONDS)
			life.report_incident(&"fire", a.pos)
			_seat_driver(i, view, a)
		elif view.body_generation >= 0 and view.body_generation != a.generation:
			view.repair()
	_step_bails(dt)


## The burned-out wrecks as circles along each body (as `CityLife` shapes parked vehicles), world
## metres: what the traffic passes round.
func _wreck_circles() -> PackedVector3Array:
	var out := PackedVector3Array()
	if life.population == null:
		return out
	var traffic := life.population.traffic
	for i: int in burning:
		if i >= traffic.agents.size() or i >= life.views.size() or not traffic.agents[i].wreck:
			continue
		var a := traffic.agents[i]
		var h := life.views[i].variant.type.spec.half_extents
		var fwd := Vector2(-sin(a.heading), -cos(a.heading))
		var r := maxf(h.x, 0.4) + 0.15
		var pieces := maxi(1, ceili(h.z / r))
		for k in pieces:
			var t := 0.0 if pieces == 1 else lerpf(-1.0, 1.0, float(k) / (pieces - 1))
			var p := a.pos + fwd * (h.z - r) * t
			out.append(Vector3(p.x, p.y, r))
	return out


## The AI stops drawing a taken vehicle's driver, so this node seats one until they get out.
func _seat_driver(i: int, view: TrafficVehicleView, a: AgentSystem.Agent) -> void:
	if life.cast == null or life.pool == null:
		return
	var who := life.cast.driver(life.population.traffic.kinds[a.kind].group, i)
	var figure := life.pool.make_view(who) if who != "" else null
	if figure == null:
		return
	life.pool.add_child(figure)
	var seat := view.driver_transform()
	figure.global_transform = Transform3D(seat.basis, seat.origin - seat.basis.y * CityLife.SEAT_HIP)
	figure.play(&"sit")
	figure.set_seat(life.driver_seat(view.variant.type, view.stopped_foot()))
	figure.advance(0.016, 0.0, true)
	figure.visible = true
	var b := Bail.new()
	b.figure = figure
	b.agent_id = i
	b.seated = minf(BAIL_AFTER, view.body.burn_left() * 0.5)
	bails.append(b)


func _step_bails(dt: float) -> void:
	if bails.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	for i in range(bails.size() - 1, -1, -1):
		var b := bails[i]
		# Freed from outside (a scene change): forget it.
		if not is_instance_valid(b.figure):
			bails.remove_at(i)
			continue
		var figure := b.figure
		if not b.out:
			b.seated -= dt
			if b.seated <= 0.0:
				_get_out(b)
		else:
			b.running -= dt
			var way := _way_round(figure.global_position, b.way)
			if way == Vector3.ZERO:
				if figure.clip != &"idle":
					figure.play(&"idle")
			else:
				if way != b.way or figure.clip != &"run":
					figure.global_rotation.y = atan2(-way.x, -way.z)
					figure.play(&"run", RUN_SPEED)
				b.way = way
				figure.global_position += way * RUN_SPEED * dt
		figure.advance(dt, figure.global_position.distance_to(camera.global_position) if camera != null else 0.0)
		if b.running <= 0.0:
			figure.queue_free()
			bails.remove_at(i)


## Out on the driver's side (the right, as every taken vehicle's driver), feet on the road, and
## away from the vehicle and the way it faces.
func _get_out(b: Bail) -> void:
	b.out = true
	var view := life.views[b.agent_id]
	var half := view.variant.type.spec.half_extents
	var side := Vector3(view.global_basis.x.x, 0.0, view.global_basis.x.z).normalized()
	var back := Vector3(view.global_basis.z.x, 0.0, view.global_basis.z.z).normalized()
	var feet := view.global_position + side * (half.x + DOOR_CLEAR)
	feet.y = view.global_position.y + view.model.position.y
	b.way = (side * 0.6 + back * 0.8).normalized()
	b.figure.set_seat(null)
	b.figure.global_transform = Transform3D(Basis(Vector3.UP, atan2(-b.way.x, -b.way.z)), feet)
	b.figure.play(&"run", RUN_SPEED)


## The way a runner at `from` (scene space) can go nearest to `dir`, nothing solid within
## `LOOK_AHEAD` at the waist; zero when boxed in.
func _way_round(from: Vector3, dir: Vector3) -> Vector3:
	if dir == Vector3.ZERO or not life.is_inside_tree():
		return dir
	var space := life.get_world_3d().direct_space_state
	var waist := from + Vector3(0, 0.6, 0)
	for turn in TURNS:
		var d := dir.rotated(Vector3.UP, turn)
		var q := PhysicsRayQueryParameters3D.create(waist, waist + d * LOOK_AHEAD, PhysicsLayers.WORLD | PhysicsLayers.VEHICLES)
		if space.intersect_ray(q).is_empty():
			return d
	return Vector3.ZERO


func _hand_back(i: int, view: TrafficVehicleView, a: AgentSystem.Agent) -> void:
	burning.erase(i)
	life.taken.erase(i)
	view.set_shown(false)
	view.repair()
	view.model.position.y = float(view.model.get_meta(&"rest_y", view.model.position.y))
	life.population.traffic.let_go(a, true, life.focus_world())
