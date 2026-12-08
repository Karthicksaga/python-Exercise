class_name TransitJobsLayer
extends Node
## The bus and train side jobs in the game, and taking a bus by force (G-615…G-619): composition
## glue from the pure rules (`BusRouteShift`, `TrainRunJob`, `TransitJobs`, `Carjack`) to the
## city, the HUD and the other layers. No rules of its own.
##
## - **Depots** (`TransitJobs.load_depots`, the overlay's `work` list): a ring with the job's name
##   (the missions beacon's entrances) and a letter plate on the maps; on foot within reach the
##   ACTION button reads BUS JOB or TRAIN JOB and opens a plate card with the rules, START and
##   NOT NOW. Never while a mission, a city job or a story is being played.
## - **Bus route**: a city bus waits on the route before the first stop (or the player brings any
##   bus, a stolen one too). Each step the shift gets the bus's front door point, heading and
##   speed; the DOORS plate opens and shuts the doors; crashes and people hit cost points. The job
##   panel (plates) explains each rule as it applies. Pay and a medal at the end.
## - **Train run**: the player drives a train of the job's line from its first station
##   (the railway's DRIVE); the job reads the cab every step.
## - **Failure**: RETRY from the last stop served (the medal at most silver), QUIT, and after
##   `SKIP_AFTER` failures SKIP at half pay with no medal (the redesign's rules, G-593).
## - **No fast travel** while a job runs (`TransitLayer.job_running`).
## - **Stealing a bus** (`Carjacking`, G-615): this layer gives it the hour, keeps it off while the
##   player rides a bus, and tells the transit layer to end a taken bus's route.

signal job_finished(result: Dictionary)
signal job_failed(reason: String)

## TALK-like reach round a depot, metres beyond its radius.
const REACH := 2.5
## Depots show their ring within this distance.
const SHOW := 90.0
## Out of the bus this long (s) and the job fails.
const LEFT_BUS := 60.0
const SKIP_AFTER := 3
## The job's bus waits this far (metres along the route) before the first stop, and this far to the
## left of the route's centre line (India keeps left).
const SPAWN_BEFORE := 35.0
const SPAWN_LEFT := 3.0
const PANEL_WIDTH := 330.0
## The DOORS plate, and the room it keeps from the driving controls (px).
const DOORS_SIZE := Vector2(132, 48)
const DOORS_CLEAR := 4.0

var main: Node = null
var transit: TransitLayer = null
var railway: Railway = null
var missions: MissionsLayer = null
var driving: Driving = null
var rig: PlayerRig = null
var carjacking: Carjacking = null
var depots: Array[TransitJobs.Depot] = []
## The job running: its depot and rules (one of `shift` and `train`), else null.
var depot: TransitJobs.Depot = null
var shift: BusRouteShift = null
var train: TrainRunJob = null
## The bus the job put at the start, and the route it drives.
var job_bus: Vehicle = null
var route: TransitNetwork.Route = null
## The bus last given the job's destination sign (`_apply_bus_sign`), cleared at `_end`: the player's
## own bus, if one was already driven into the depot, rather than `job_bus` (G-860).
var _signed_bus: Vehicle = null
## The people drawn getting on, sitting in and getting off the job's bus (G-790).
var passengers: BusJobPassengers = null
var _font: Font
var fails := 0
var retried := false
var active := true
## For tests: events seen ({type, ...}) since the job started.
var events_seen: Array[Dictionary] = []
var _out_of_bus := 0.0
var _canvas: CanvasLayer
var panel: PanelContainer
var lines_box: VBoxContainer
var doors_button: Button
var card: PanelContainer
var _card_title: Label
var _card_body: Label
var _card_buttons: HBoxContainer
var _card_depot: TransitJobs.Depot = null
var _action_source: Callable = Callable()
var _hud_tick := 0
## The in-bus strip: route, via, stops in order and the next stop, while driving a job bus.
var strip: BusStrip
## The train job's whole stretch (for a retry from a station on the way) and the points carried.
var _train_to := -1


static func attach(game: Node) -> TransitJobsLayer:
	var layer := TransitJobsLayer.new()
	layer.name = "TransitJobsLayer"
	layer.main = game
	layer.transit = game.get(&"transit") as TransitLayer
	layer.railway = game.get(&"railway") as Railway
	layer.missions = game.find_child("MissionsLayer", false, false) as MissionsLayer
	layer.rig = game.get(&"rig") as PlayerRig
	layer.carjacking = game.get(&"carjacking") as Carjacking
	var pw: Variant = game.get(&"play_wiring")
	if pw is PlayWiring:
		layer.driving = (pw as PlayWiring).driving
	# After the player, Driving and the missions in each step.
	layer.process_physics_priority = 20
	return layer


func _ready() -> void:
	depots = TransitJobs.load_depots()
	_font = TransitFonts.with_tamil()
	passengers = BusJobPassengers.new()
	passengers.name = "BusJobPassengers"
	add_child(passengers)
	if transit != null and transit.life != null:
		passengers.setup(transit.life.pool, transit.life.cast)
	_build_ui()
	if rig != null and rig.controls != null:
		_action_source = rig.controls.action_context.add_source(_action)
	if transit != null:
		transit.job_running = running
	if carjacking != null:
		carjacking.hour_of = func() -> float: return GameLoop.clock.hour
		if transit != null:
			var t := transit
			carjacking.buses_allowed = func() -> bool: return t.ride == null or not t.ride.riding()
			carjacking.bus_taken.connect(t.on_bus_taken)
	if missions != null:
		missions.extra_markers = depot_markers
		missions.extra_entrances = depot_entrances
		# G-623: the job panel joins the HUD's left column under the stats, where the story's
		# objective was (it steps aside while a job runs), so nothing overlaps it.
		missions.side_job = running
		if missions.hud != null and missions.hud.column != null:
			panel.get_parent().remove_child(panel)
			panel.position = Vector2.ZERO
			missions.hud.add_column_row(panel)
	if driving != null:
		driving.crashed.connect(_on_crash)
	var reactions: Variant = main.get(&"street_reactions") if main != null else null
	if reactions is StreetReactions:
		(reactions as StreetReactions).reacted.connect(_on_person_hit)
	var combat: Variant = main.get(&"combat") if main != null else null
	if combat is CombatWiring:
		(combat as CombatWiring).allowed_kinds_extra = func() -> Array: return ["bus"] if shift != null else []
	print("[transit-jobs] %d depots" % depots.size())


func running() -> bool:
	return shift != null or train != null


# --- Depots on the map and the ACTION button ----------------------------------------------------


func _player_world() -> Vector2:
	if driving != null and driving.mode() == &"driving" and driving.vehicle != null:
		return WorldOrigin.to_world(driving.vehicle.global_position)
	if rig == null or rig.body == null:
		return Vector2.ZERO
	return WorldOrigin.to_world(rig.body.global_position)


func _busy_elsewhere() -> bool:
	return missions != null and missions.session != null and missions.session.busy()


## The depot the player on foot stands at, or null.
func depot_near(at: Vector2) -> TransitJobs.Depot:
	for d in depots:
		if d.position().distance_to(at) <= d.radius + REACH:
			return d
	return null


func _action() -> Variant:
	if not active or running() or rig == null or not rig.body.is_on_foot():
		return null
	if driving != null and driving.mode() != &"foot":
		return null
	if railway != null and railway.state != &"foot":
		return null
	var at := _player_world()
	var d := depot_near(at)
	if d == null or _busy_elsewhere():
		return null
	var word := Tr.t("tjob.act.bus" if d.kind == TransitJobs.BUS_ROUTE else "tjob.act.train")
	return ActionCandidate.make(word, ActionContext.P_TALK, d.position().distance_to(at), open_offer.bind(d))


## The depots as map markers (letter plates in their colour, named).
func depot_markers(at: Vector2, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in depots:
		if reach != INF and d.position().distance_to(at) > reach:
			continue
		out.append({"x": d.x, "z": d.z, "radius": 0.0, "kind": MarkerKind.CONTACT, "label": Tr.t("work.%s.title" % d.id), "letter": d.icon, "colour": d.colour, "primary": false, "id": d.id})
	return out


## The depots near the player as rings with their names (the beacon's entrances).
func depot_entrances(at: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if running():
		return out
	for d in depots:
		if d.position().distance_to(at) <= SHOW:
			out.append({"position": WorldOrigin.to_scene_xz(d.x, d.z, 0.0), "radius": d.radius, "name": "%s · %s" % [d.icon, Tr.t("work.%s.title" % d.id)]})
	return out


# --- The card ------------------------------------------------------------------------------------


func _build_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.name = "TransitJobsUi"
	_canvas.layer = 7
	add_child(_canvas)
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(root)
	# The in-bus strip (G-1326) while the player drives a bus job.
	strip = BusStrip.new()
	root.add_child(strip)
	# The job panel: plates, top left (moved into the mission column's stats once it is there).
	var p := PlateBack.card(10, 14.0)
	panel = p["card"]
	panel.name = "JobPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(16.0, 96.0)
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	panel.visible = false
	root.add_child(panel)
	lines_box = VBoxContainer.new()
	lines_box.add_theme_constant_override("separation", 2)
	(p["body"] as MarginContainer).add_child(lines_box)
	# DOORS: bottom, left of the speed readout (bottom centre) and right of the steering stick.
	doors_button = PlateBack.button(Tr.t("tjob.doors"), PlateStyle.Tone.GO, 17, DOORS_SIZE)
	doors_button.name = "Doors"
	doors_button.visible = false
	doors_button.pressed.connect(press_doors)
	root.add_child(doors_button)
	# Clear of the driving controls in every scheme, hand and size (they move with the settings).
	_place_doors()
	ControlSettings.shared().changed.connect(_place_doors)
	get_viewport().size_changed.connect(_place_doors)
	# The offer and result card: centred.
	var c := PlateBack.card(12, 18.0)
	card = c["card"]
	card.name = "JobCard"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	# Wide and centred both ways, so the rules fit a 412 px high phone screen.
	card.custom_minimum_size = Vector2(600.0, 0.0)
	card.offset_left = -300.0
	card.offset_right = 300.0
	card.offset_top = 0.0
	card.offset_bottom = 0.0
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.visible = false
	root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	(c["body"] as MarginContainer).add_child(v)
	_card_title = Label.new()
	_card_title.add_theme_font_size_override("font_size", 20)
	_card_title.add_theme_color_override("font_color", UiTheme.AMBER)
	_card_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_card_title)
	_card_body = Label.new()
	_card_body.add_theme_font_size_override("font_size", 14)
	_card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_card_body)
	_card_buttons = HBoxContainer.new()
	_card_buttons.add_theme_constant_override("separation", 10)
	_card_buttons.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(_card_buttons)


## Where DOORS goes on a `screen` this size: the first free spot nearest bottom centre-left (left
## of the speed readout), row by row upwards in the lower half, clear of every driving button,
## the readout, CAMERA and the steering ring as `DrivingControls` places them (its 16 px gutter).
static func doors_rect(screen: Vector2, settings: ControlSettings) -> Rect2:
	var size := DOORS_SIZE
	var g := DrivingControls.GUTTER
	var area := screen - Vector2.ONE * g * 2.0
	var drive := ControlsLayout.driving(area, settings)
	var blocked: Array[Rect2] = []
	for key: Variant in ControlsLayout.buttons_of(drive):
		blocked.append((drive[key] as Rect2))
	blocked.append(drive[&"readout"] as Rect2)
	blocked.append(ControlsLayout.camera(area, settings))
	if settings.scheme != ControlSettings.SCHEME_ARROWS:
		blocked.append(drive[&"steer_rest"] as Rect2)
	for i in blocked.size():
		blocked[i] = Rect2(blocked[i].position + Vector2.ONE * g, blocked[i].size).grow(DOORS_CLEAR)
	var preferred := screen.x * 0.5 - 250.0
	var xs: Array[float] = []
	var x := g
	while x <= screen.x - g - size.x:
		xs.append(x)
		x += 8.0
	xs.sort_custom(func(a: float, b: float) -> bool: return absf(a - preferred) < absf(b - preferred))
	var y := screen.y - 12.0 - size.y
	while y >= screen.y * 0.45:
		for px: float in xs:
			var r := Rect2(px, y, size.x, size.y)
			if not blocked.any(func(b: Rect2) -> bool: return b.intersects(r)):
				return r
		y -= size.y + 8.0
	return Rect2(maxf(g, preferred), screen.y - 12.0 - size.y, size.x, size.y)


func _place_doors() -> void:
	if doors_button == null or not is_inside_tree():
		return
	var r := doors_rect(get_viewport().get_visible_rect().size, ControlSettings.shared())
	doors_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	doors_button.position = r.position
	doors_button.size = r.size


func _show_card(title: String, body: String, buttons: Array) -> void:
	_card_title.text = title
	_card_body.text = body
	for b in _card_buttons.get_children():
		b.queue_free()
	for pair: Variant in buttons:
		var a: Array = pair
		var btn := PlateBack.button(str(a[0]), PlateStyle.Tone.GO if bool(a[2]) else PlateStyle.Tone.NEUTRAL, 16, Vector2(120, 48))
		var cb: Callable = a[1]
		btn.pressed.connect(cb)
		_card_buttons.add_child(btn)
	card.visible = true


func close_card() -> void:
	card.visible = false
	_card_depot = null


## The depot's card: what the job is, its rules, START and NOT NOW.
func open_offer(d: TransitJobs.Depot) -> void:
	_card_depot = d
	var rules := Tr.t("tjob.rules.bus", [roundi(BusRouteShift.BAY_GOOD), roundi(BusRouteShift.NEAR_STOP_KMH), BusRouteShift.MAX_SKIPS]) if d.kind == TransitJobs.BUS_ROUTE else Tr.t("tjob.rules.train")
	_show_card(Tr.t("work.%s.title" % d.id), "%s\n\n%s" % [Tr.t("work.%s.brief" % d.id), rules], [
		[Tr.t("tjob.not_now"), close_card, false],
		[Tr.t("tjob.start"), func() -> void: start(d), true],
	])


# --- Starting, running, ending -------------------------------------------------------------------


func _toast(title: String, detail: String = "", seconds: float = 3.0) -> void:
	if missions != null and missions.hud != null:
		missions.hud.toast(title, detail, seconds)


## Start the depot's job. False when it cannot be made from the data now.
func start(d: TransitJobs.Depot) -> bool:
	close_card()
	if running() or _busy_elsewhere():
		return false
	events_seen.clear()
	fails = 0
	retried = false
	if d.kind == TransitJobs.BUS_ROUTE:
		if transit == null or transit.network == null:
			return false
		var made := TransitJobs.shift_for(transit.network, d, GameLoop.clock.hour)
		if made == null:
			_toast(Tr.t("tjob.no_data"))
			return false
		depot = d
		shift = made
		route = TransitJobs.find_route(transit.network, d.route)
		_out_of_bus = 0.0
		_place_job_bus(0)
		_toast(Tr.t("work.%s.title" % d.id), Tr.t("tjob.go_bus", [shift.stops[0].name]), 5.0)
		return true
	if railway == null or railway.network == null:
		return false
	var job := TransitJobs.train_job_for(railway.network, d)
	if job == null:
		_toast(Tr.t("tjob.no_data"))
		return false
	depot = d
	train = job
	_train_to = job.to
	_toast(Tr.t("work.%s.title" % d.id), Tr.t("tjob.go_train", [job.line.stops[job.from].name]), 5.0)
	return true


## Start a bus route job on an already made shift (tests, tools): no depot card.
func start_shift(made: BusRouteShift, on_route: TransitNetwork.Route, spawn_bus: bool = true) -> void:
	events_seen.clear()
	fails = 0
	retried = false
	depot = TransitJobs.Depot.new()
	depot.id = "custom"
	depot.kind = TransitJobs.BUS_ROUTE
	shift = made
	route = on_route
	_out_of_bus = 0.0
	if spawn_bus:
		_place_job_bus(0)


## Start a train job on an already made job (tests, tools).
func start_train(job: TrainRunJob) -> void:
	events_seen.clear()
	fails = 0
	retried = false
	depot = TransitJobs.Depot.new()
	depot.id = "custom"
	depot.kind = TransitJobs.TRAIN_RUN
	train = job
	_train_to = job.to


## Where the job's bus waits before stop `k` of the shift: {position (world), yaw}.
func bus_spot(k: int) -> Dictionary:
	var s := shift.stops[clampi(k, 0, shift.stops.size() - 1)]
	var pos := Vector2(s.x, s.z)
	var forward := Vector2(0, -1)
	if route != null:
		# The stop's distance along the route (a hand-made shift may not know it), then back from it.
		var best := s.route_at
		if best <= 0.0:
			var bd := INF
			for i in route.stops.size():
				var d := transit.network.stops[route.stops[i]].position.distance_to(s.pole)
				if d < bd:
					bd = d
					best = route.stop_at[i]
		var at := maxf(0.0, best - SPAWN_BEFORE)
		forward = route.direction_at(at)
		# In the left lane, clear of the kerb on a narrow road (the bus is 2.6 m wide).
		var kerb := kerb_left(at)
		var lane := SPAWN_LEFT if kerb < 0.0 else clampf(kerb - 1.6, 0.0, SPAWN_LEFT)
		pos = route.point_at(at) + Vector2(forward.y, -forward.x) * lane
	return {"position": pos, "yaw": atan2(-forward.x, -forward.y)}


func _place_job_bus(k: int) -> void:
	# A bus the player already drives will do.
	if driving != null and driving.mode() == &"driving" and driving.vehicle != null and driving.vehicle.type.kind == &"bus":
		_apply_bus_sign(driving.vehicle)
		return
	var spot := bus_spot(k)
	if job_bus == null or not is_instance_valid(job_bus):
		job_bus = Vehicle.create(&"bus", &"job-bus")
		job_bus.add_to_group(WorldOrigin.GROUP)
		var holder: Node = transit.world if transit != null and transit.world != null else get_parent()
		holder.add_child(job_bus)
	elif job_bus.is_driven():
		return
	job_bus.place(WorldOrigin.to_scene(spot["position"] as Vector2, 0.0), float(spot["yaw"]))
	_apply_bus_sign(job_bus)


## The job's destination board (G-214, G-860): the same Tamil-and-English route sign a traffic bus
## on this route shows, so the player's own bus is never the only one on the street with a blank
## board. The shift keeps one route for the whole job, so this is set once per bus.
func _apply_bus_sign(v: Vehicle) -> void:
	if route == null or v == null:
		return
	_signed_bus = v
	v.set_route_sign(route.ref, route.to_name, route.to_ta, _font, RouteBoard.pages(transit.network if transit != null else null, route))


func _physics_process(dt: float) -> void:
	if not active or (missions != null and missions.held):
		return
	if shift != null:
		_step_bus(dt)
	elif train != null:
		_step_train(dt)
	_hud_tick += 1
	if _hud_tick % 3 == 0:
		_refresh_hud()


## The bus the player drives now, or null.
func driven_bus() -> Vehicle:
	if driving == null or driving.mode() != &"driving" or driving.vehicle == null:
		return null
	return driving.vehicle if driving.vehicle.type.kind == &"bus" else null


## The front door's point (kerb side) of `v` in world metres.
static func front_door(v: Vehicle) -> Vector2:
	var e := v.type.entry.point
	return WorldOrigin.to_world(v.global_transform * Vector3(e.x, 0.0, e.y))


static func forward_of(v: Vehicle) -> Vector2:
	var f := -v.global_basis.z
	return Vector2(f.x, f.z).normalized()


## Metres from the route's line at `at` to the left kerb of the road it runs on, or -1 (no road
## within 8 m: the data's road and the route disagree there). One road lookup in the loaded city.
func kerb_left(at: float) -> float:
	var world: CityWorld = transit.world if transit != null else null
	if world == null or route == null or world.layouts == null:
		return -1.0
	var p := route.point_at(at)
	var hit := world.nearest_road_point(p)
	if hit.is_empty() or float(hit.get("distance", INF)) > 8.0:
		return -1.0
	var road: Road = world.layouts.layout_for(world.source.cell_at(p)).roads[int(hit["road_index"])]
	var f := route.direction_at(at)
	return ((hit["point"] as Vector2) - p).dot(Vector2(f.y, -f.x)) + road.width / 2.0


## The next stop's mark moves from the mapped pole to its bay at the kerb (G-624), once, when it
## becomes the next stop (its streets are near by then).
func _fit_next_bay() -> void:
	var s := shift.stop()
	if s != null and not s.bay_fitted and route != null:
		TransitJobs.fit_bay(route, s, kerb_left(s.route_at))


func _step_bus(dt: float) -> void:
	# Failed (the card waits for RETRY, QUIT or SKIP) or done: nothing more is scored or failed.
	if shift.failed or shift.done:
		return
	_fit_next_bay()
	var v := driven_bus()
	if v == null:
		_out_of_bus += dt
		if shift.started and _out_of_bus > LEFT_BUS:
			shift.abandon(Tr.t("tjob.fail.left_bus"))
			_fail(shift.fail_reason)
		return
	_out_of_bus = 0.0
	var front := front_door(v)
	var in_zone := driving.peace != null and not driving.peace.allows("horn", front)
	# Under power: gas or reverse applied (a shove from the traffic is not driving off).
	var events := shift.step(dt, front, forward_of(v), v.forward_speed(), in_zone, absf(v.throttle) > 0.05)
	_handle_bus(events, v)


func _handle_bus(events: Array[Dictionary], v: Vehicle) -> void:
	for e in events:
		events_seen.append(e)
		match String(e["type"]):
			"doors":
				if v != null:
					v.set_door(1.0 if bool(e["open"]) else 0.0)
					Sound.door("bus")
					passengers.bind(v)
					if not bool(e["open"]):
						passengers.doors_closed()
			"arrived":
				if v != null and shift != null:
					# Those waiting at the kerb for the doors (G-790).
					passengers.bind(v)
					passengers.wait_for(shift.to_board)
			"alighted":
				if v != null:
					passengers.bind(v)
					passengers.alight()
			"boarded":
				if v != null:
					passengers.bind(v)
					passengers.board()
			"completed":
				_complete(shift.result())
				return
			"failed":
				_fail(String(e["reason"]))
				return


## DOORS: open or shut the bus's doors (refused while moving).
func press_doors() -> void:
	if shift == null:
		return
	var v := driven_bus()
	var speed := v.forward_speed() if v != null else 0.0
	var events := shift.set_doors(not shift.doors_open, speed)
	for e in events:
		if String(e["type"]) == "doors_refused":
			_toast(Tr.t("tjob.doors_stop_first"))
	_handle_bus(events, v)


func _on_crash(v: Vehicle, outcome: CrashRules.Outcome) -> void:
	if shift == null or v == null or v != driven_bus():
		return
	if outcome != null:
		_handle_bus(shift.crash("vehicle"), v)


func _on_person_hit(band: StringName, who: StringName, at: Vector2) -> void:
	var v := driven_bus()
	if shift == null or v == null or band != &"fall" or who == &"rider":
		return
	if WorldOrigin.to_world(v.global_position).distance_to(at) < 12.0:
		_handle_bus(shift.crash("person"), v)


func _step_train(dt: float) -> void:
	if train.failed or train.done:
		return
	var cab: CabDrive = railway.cab if railway != null else null
	var events := train.step(dt, cab)
	for e in events:
		events_seen.append(e)
		match String(e["type"]):
			"completed":
				_complete(train.result())
				return
			"failed":
				_fail(String(e["reason"]))
				return


func _complete(result: Dictionary) -> void:
	var medal := String(result["medal"])
	if retried and int(Medals.RANK.get(medal, 0)) > int(Medals.RANK[Medals.SILVER]):
		medal = Medals.SILVER
	result["medal"] = medal
	var pay := int(result["pay"])
	# The medal is kept with the missions' medals (saved with the session by `_earn`).
	if missions != null and missions.session != null and depot != null and depot.id != "custom":
		missions.session.runner.record_medal(medal_key(depot.id), medal)
		if pay <= 0:
			missions.session.save()
	_earn(pay)
	var title := Tr.t("work.%s.title" % depot.id) if depot.id != "custom" else (shift.title if shift != null else train.line.name)
	var medal_text := Tr.t(Medals.KEYS[medal]) if Medals.KEYS.has(medal) else Tr.t("tjob.no_medal")
	_end()
	_show_card(Tr.t("tjob.done_title", [title]), Tr.t("tjob.done_body", [int(result["score"]), int(result["max"]), medal_text, pay]), [[Tr.t("tjob.ok"), close_card, true]])
	job_finished.emit(result)


## The key a depot's best medal is kept under in the mission runner's medals.
static func medal_key(depot_id: String) -> String:
	return "work:%s" % depot_id


func _earn(rupees: int) -> void:
	if rupees <= 0 or missions == null or missions.session == null:
		return
	missions.session.runner.earn(float(rupees))
	missions.session.save()


func _fail(reason: String) -> void:
	_out_of_bus = 0.0
	fails += 1
	job_failed.emit(reason)
	var buttons: Array = [[Tr.t("tjob.quit"), quit, false], [Tr.t("tjob.retry"), retry, true]]
	if fails >= SKIP_AFTER:
		buttons.insert(1, [Tr.t("tjob.skip"), skip, false])
	_show_card(Tr.t("tjob.failed_title"), reason, buttons)


## Give up the job (nothing paid).
func quit() -> void:
	close_card()
	_end()


## Again from the last stop served (the bus waits before it; the train from its station).
func retry() -> void:
	close_card()
	retried = true
	if shift != null:
		# The stop being served is served again from the start; a fail by skips goes back to the
		# stop last skipped (`BusRouteShift.resume`).
		shift.resume()
		_out_of_bus = 0.0
		var v := driven_bus()
		if v != null:
			v.set_door(0.0)
		elif job_bus != null and is_instance_valid(job_bus):
			job_bus.set_door(0.0)
		_place_job_bus(shift.next)
	elif train != null:
		var from := train.from
		if not train.arrivals.is_empty():
			from = int(train.arrivals[train.arrivals.size() - 1]["index"])
		var carried := train.score()
		var total := train.max_score()
		var again := TrainRunJob.make(train.line, mini(from, _train_to - 1), _train_to)
		again.carried = carried
		again.total_max = total
		train = again


## After SKIP_AFTER failures: the job ends at half its pay, with no medal.
func skip() -> void:
	close_card()
	var pay := 0
	if shift != null:
		pay = roundi(BusRouteShift.PAY_PER_STOP * shift.count() * 0.5) + shift.fares
	elif train != null:
		pay = roundi(TrainRunJob.PAY_PER_STOP * train.count() * 0.5)
	_earn(pay)
	_end()
	_toast(Tr.t("tjob.skipped", [pay]))


func _end() -> void:
	if passengers != null:
		passengers.clear()
	if shift != null and job_bus != null and is_instance_valid(job_bus) and not job_bus.is_driven():
		job_bus.queue_free()
		job_bus = null
	if _signed_bus != null and is_instance_valid(_signed_bus):
		_signed_bus.set_route_sign("", "", "", _font)
	_signed_bus = null
	shift = null
	train = null
	depot = null
	route = null
	panel.visible = false
	doors_button.visible = false


# --- HUD -----------------------------------------------------------------------------------------


func _refresh_hud() -> void:
	var lines := PackedStringArray()
	if shift != null:
		var v := driven_bus()
		if v == null:
			lines.append(Tr.t("tjob.hud.get_in"))
			lines.append_array(shift.hud_lines(_player_world()))
		else:
			lines = shift.hud_lines(front_door(v))
		_update_strip(v)
		doors_button.visible = v != null and not card.visible
		if doors_button.visible:
			doors_button.text = Tr.t("tjob.doors_close" if shift.doors_open else "tjob.doors")
	elif train != null:
		strip.hide_strip()
		lines = train.hud_lines(railway.cab if railway != null else null)
		doors_button.visible = false
	else:
		strip.hide_strip()
		panel.visible = false
		doors_button.visible = false
		return
	panel.visible = true
	_set_lines(lines)


## The strip for the job's bus: the route's stop that is the shift's next stop (the nearest route
## stop to it, within 80 m) and the straight distance from the front door to it.
func _update_strip(v: Vehicle) -> void:
	if v == null or route == null or transit == null or transit.network == null or shift.done or shift.failed:
		strip.hide_strip()
		return
	var net := transit.network
	var at := shift.stop().position()
	var best := -1
	var best_d := 80.0
	for k in route.stops.size():
		var d := net.stops[route.stops[k]].position.distance_to(at)
		if d < best_d:
			best_d = d
			best = k
	if best < 0:
		strip.hide_strip()
		return
	var dist := front_door(v).distance_to(at)
	strip.place_below(BusStrip.TOP)
	strip.show_state(RouteBoard.strip_from_distance(net, route, best, dist, shift.serving, strip.window_size()))


func _set_lines(lines: PackedStringArray) -> void:
	while lines_box.get_child_count() < lines.size():
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 14)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(PANEL_WIDTH - 20.0, 0.0)
		lines_box.add_child(l)
	for i in lines_box.get_child_count():
		var l := lines_box.get_child(i) as Label
		l.visible = i < lines.size()
		if i < lines.size():
			l.text = lines[i]
			l.add_theme_color_override("font_color", UiTheme.AMBER if i == 0 else UiTheme.TEXT)


func _exit_tree() -> void:
	if _action_source.is_valid() and rig != null and rig.controls != null:
		rig.controls.action_context.remove_source(_action_source)
