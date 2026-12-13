class_name TrafficVehicleView
extends AnimatableBody3D
## One AI traffic vehicle as drawn and felt (G-124): the same `VehicleModel` as the drivable
## vehicle of its variant (so taking it swaps nothing the player can see), a paint from the
## model's own Chennai colour list, wheels turning at its speed, and a kinematic chassis box on
## the vehicles layer, so the player's vehicle hits it and the player cannot walk through it.
## Moved by the AI (`CityLife`), never by physics. No driving logic here.
##
## **Jumps are not drives (G-360).** Jolt moves every kinematic body with `MoveKinematic`, even with
## `sync_to_physics` off: a transform set from code is reached in one step at whatever speed that
## takes. A view the AI puts somewhere new (a respawn out of sight, a carjacked agent let go, a view
## shown again) would cross the gap at thousands of m/s and smash anything its box overlapped at
## the start: the taken bike stood exactly in its hidden box, and the rider was flung tens of
## metres the step they sat down (the owner's report on afed12f). So a jump of more than `JUMP`
## metres beyond its speed, and every `set_shown(true)`, happens with the box off; the box comes
## back one physics step later, at the new place.

## Wheels are turned only this close to the camera (the near model has them), metres.
const WHEELS_NEAR := VehicleModel.LOD_DISTANCE
static var shadows_enabled: bool = true
## A pose further than this (metres) beyond what its speed covers in the step is a jump.
const JUMP := 1.5

var variant: VehicleCatalog.VariantInfo
var model: VehicleModel
var paint: Color = Color.WHITE
## The driver's seat in the view's frame (hips), and whether the seat is open (bikes, autos).
var driver_seat: Vector3 = Vector3.ZERO
var open_seat: bool = false
## The AI agent this view draws (-1 while not in use).
var agent_id: int = -1
## Its speed along its heading at the last pose, m/s (a hit shares momentum with it, G-750).
var moving: float = 0.0
var _hub_y: PackedFloat32Array = PackedFloat32Array()
var _spin: float = 0.0
var _shapes: Array[CollisionShape3D] = []
## Each box's centre height in the view's frame as built (`_lift_boxes` moves them from there).
var _shape_y: PackedFloat32Array = PackedFloat32Array()
## How far the view is drawn above the road point it was posed at (`set_pose`'s `lift`), metres.
var _lift: float = 0.0
## False while something else owns the space (a knocked-over two-wheeler shoved out of the way,
## G-750): the boxes stay off until `set_solid(true)` finds the place clear.
var _solid_wanted: bool = true
var _shown: bool = true
## The physics frame of the last jump: the box stays off until a step after it.
var _jump_frame: int = -1
## Route buses (G-214): the near model keeps its door nodes (not merged) so the doors open at
## stops, and a destination sign can be shown (`set_route_sign`).
var keeps_doors: bool = false
var route_sign: RouteSign = null
var _doors_open: float = 0.0
## Self-driven light-bar flashing for ambient traffic (detail-audit item 4): on by default while
## shown, so a background police car or ambulance's light bar is never left permanently dark.
## `PoliceWiring` sets this false on the views of its own fleet, which it drives itself frame by
## frame (chase, parked, and off once a car is abandoned, item 2).
var auto_flash_beacons: bool = true
var _beacon_clock: float = 0.0
## Nose-up angle along the road (G-740), eased from the climb since the last pose, and that pose.
var _pitch: float = 0.0
var _last_road: Vector3 = Vector3.ZERO
var _has_road: bool = false
## Two-wheelers (G-1102): the bank drawn now and the heading of the last pose.
var leans: bool = false
const STOP_FOOT_BELOW := 1.0
var _lean: float = 0.0
var _heading: float = 0.0
var _has_heading: bool = false
## The body's health once the player has hit it (G-990), else null; the AI agent's generation it
## belongs to (a respawned agent is a new vehicle).
var body: VehicleHealth = null
var body_generation: int = -1


## The player's vehicle hit this one with `severity_kmh` (its share): dents, smoke, fire.
func take_hit(severity_kmh: float, generation: int = -1) -> float:
	if body == null:
		body = VehicleHealth.new(variant.type.durability)
		body_generation = generation
	var lost := body.hit(severity_kmh)
	if lost > 0.0:
		_show_body()
	return lost


## A round of `damage` points hit this vehicle's body (G-1161): dents, smoke, fire as rounds add up.
func take_shot(damage: float) -> float:
	if body == null:
		body = VehicleHealth.new(variant.type.durability)
	var lost := body.shot(damage)
	if lost > 0.0:
		_show_body()
	return lost


## Advance the fire and the wreck (the wiring calls it for views in `VehicleHealth.GROUP`).
func step_body(dt: float) -> void:
	if body == null:
		return
	body.step(dt)
	_show_body()


## The body of the drivable vehicle that stood in for this one (the player walked away from it).
func adopt_body(h: VehicleHealth, generation: int) -> void:
	body = h
	body_generation = generation
	_show_body()


## Clean again (a respawned agent, a police car back in the spare pool).
func repair() -> void:
	body = null
	body_generation = -1
	remove_from_group(VehicleHealth.GROUP)
	if model != null and model.damage_stage() != 0:
		model.set_damage(0)


## On fire or burned out: the AI stops it and nobody drives it.
func disabled() -> bool:
	return body != null and body.stage() >= VehicleHealth.Stage.BURNING


func _show_body() -> void:
	if body.stage() != VehicleHealth.Stage.CLEAN and not is_in_group(VehicleHealth.GROUP):
		add_to_group(VehicleHealth.GROUP)
	var look := body.look()
	if model != null and look != model.damage_stage():
		model.set_damage(look)


## A view of `variant_id` in a paint picked by `variation` (0..1) from the model's paints;
## `with_doors` keeps the door nodes for a route bus (G-214); `own_paint` keeps the variant's own
## paint (a police car stays white, G-419).
static func make(variant_id: StringName, variation: float, with_doors: bool = false, own_paint: bool = false) -> TrafficVehicleView:
	var v := TrafficVehicleView.new()
	v.keeps_doors = with_doors
	var base := VehicleCatalog.variant(variant_id)
	var own := VehicleCatalog.VariantInfo.new()
	own.id = base.id
	own.type = base.type
	own.label = base.label
	# Kept from the variant (not zeroed, detail-audit item 4): `VehicleModel._build_extras` builds
	# the code light bar for `light_bar` *or* for a siren vehicle whose model has no beacon
	# materials of its own (the ambulance has no `light_bar` flag, only `siren`). Zeroing it here
	# left ambient ambulances with no light bar to flash at all. `TrafficVehicleView` has no siren
	# *audio* or player control to turn on by mistake (that is `Vehicle`'s alone), so keeping the
	# flag only feeds this one decision.
	own.siren = base.siren
	own.light_bar = base.light_bar
	own.roof_sign = base.roof_sign
	own.paint = base.paint
	var manifest := VehicleCatalog.manifest_for(base.type)
	if manifest != null:
		var paints: Array = manifest.data.get("paints", [])
		if not paints.is_empty() and not own_paint:
			var p: Dictionary = paints[mini(paints.size() - 1, floori(variation * paints.size()))]
			var c: Array = p.get("srgb", [1, 1, 1])
			own.paint = Color(float(c[0]), float(c[1]), float(c[2]))
		for s: Dictionary in manifest.data.get("seats", []):
			if String(s.get("role", "")) == "driver":
				var hip: Array = s.get("hip", [0, 0.6, 0])
				v.driver_seat = Vector3(float(hip[0]), float(hip[1]), float(hip[2]))
		v.open_seat = bool(manifest.data.get("open_seat", base.type.open_seat))
	v.variant = own
	v.paint = own.paint
	v.name = "Traffic_%s" % variant_id
	v.sync_to_physics = false
	v.collision_layer = PhysicsLayers.VEHICLES
	v.collision_mask = 0
	var spec := base.type.spec
	# The same chassis boxes as the drivable vehicle of this kind (G-750): one box of the main
	# half-size at the centre left a bus's rear 0.48 m and its top 0.6 m hollow, so a car rear-ending
	# it drove its nose (and the bonnet camera) into the bus before touching anything.
	for b in spec.solid_boxes():
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = (b["half"] as Vector3) * 2.0
		cs.shape = box
		cs.position = b["centre"]
		v.add_child(cs)
		v._shapes.append(cs)
		v._shape_y.append(cs.position.y)
	v.set_physics_process(false)
	v.add_to_group(VehicleLights.TRAFFIC_GROUP)
	v.model = VehicleModel.build(base.type, own)
	v.add_child(v.model)
	# Traffic always has a rider: a two-wheeler's side stand is up (G-1102).
	v.leans = base.type.leans
	v.model.set_stand(false)
	v._merge_far_lods(String(variant_id))
	# The model's ground is at `model.position.y` below the chassis centre; the seat is in the
	# model's frame (ground at 0).
	v.driver_seat += v.model.position
	var sag := RaycastVehicle.GRAVITY / (spec.wheels.size() * RaycastVehicle.SUSPENSION_STIFFNESS)
	for w in spec.wheels:
		v._hub_y.append(w.at.y - (RaycastVehicle.SUSPENSION_REST - sag))
	for i in v._hub_y.size():
		v.model.set_wheel(i, v._hub_y[i], 0.0, 0.0)
	v.set_process(v.model.has_light_bar())
	return v


## Each model (`Lod0` near, `Lod1`/`Lod2` far: six to eighteen surfaces each) becomes one mesh
## with a surface per material, shared by every view of the same look and paint; the far ones
## cast no shadow. The wheels stay apart (they turn; `VehicleModel` moved them out of `Lod0`).
## Traffic doors never open, except on route buses (`keeps_doors`): their near model is merged
## around the door nodes, which stay apart to swing. A traffic vehicle costs about four draw calls
## instead of seven to eighteen (G-127, measured with `traffic_shot.gd`).
##
## Not headless: the dummy renderer's mesh store is not thread-safe, and the city builds chunk
## meshes on worker threads meanwhile (nothing is drawn headless anyway).
func _merge_far_lods(look: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for child in model.get_children():
		var lod := child as Node3D
		if lod == null or not String(lod.name).begins_with("Lod"):
			continue
		if keeps_doors and lod.name == &"Lod0" and model.has_doors():
			_merge_around_doors(look, lod)  # the doors must swing (route buses at their stops)
			continue
		var parts := lod.find_children("*", "MeshInstance3D", true, false)
		if parts.is_empty():
			continue
		var first := parts[0] as MeshInstance3D
		var key := "%s:%s:%s" % [look, lod.name, paint.to_html()]
		var mesh: ArrayMesh = _merged.get(key)
		if mesh == null:
			mesh = _merge(lod, parts)
			_merged[key] = mesh
		var merged := MeshInstance3D.new()
		merged.name = "Merged"
		merged.mesh = mesh
		merged.visibility_range_begin = first.visibility_range_begin
		merged.visibility_range_end = first.visibility_range_end
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (shadows_enabled and lod.name == &"Lod0") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.adopt_merged(merged, parts)
		for n in lod.get_children():
			lod.remove_child(n)
			n.queue_free()
		lod.add_child(merged)


## A route bus's near model: every mesh not on a door becomes one merged mesh (as above); the
## door leaves stay separate nodes so `set_doors` can swing them. A mesh that holds a door below it
## keeps its node (empty) so the door keeps its place. Measured near a stop: 42 extra draw calls
## for an unmerged route bus, a handful once merged around its doors (`docs/transit.md` §5).
func _merge_around_doors(look: String, lod: Node3D) -> void:
	var fixed: Array[Node] = []
	for n in lod.find_children("*", "MeshInstance3D", true, false):
		if not model.is_door_part(n):
			fixed.append(n)
	if fixed.is_empty():
		return
	var first := fixed[0] as MeshInstance3D
	var key := "%s:%s:%s:doors" % [look, lod.name, paint.to_html()]
	var mesh: ArrayMesh = _merged.get(key)
	if mesh == null:
		mesh = _merge(lod, fixed)
		_merged[key] = mesh
	var merged := MeshInstance3D.new()
	merged.name = "Merged"
	merged.mesh = mesh
	merged.visibility_range_begin = first.visibility_range_begin
	merged.visibility_range_end = first.visibility_range_end
	merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.adopt_merged(merged, fixed)
	for n in fixed:
		(n as MeshInstance3D).mesh = null
	lod.add_child(merged)


## Live-updates Lod0 shadow casting when the quality preset changes.
func apply_shadows() -> void:
	if model == null:
		return
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lod0 := model.get_node_or_null(^"Lod0")
	if lod0 == null:
		return
	for n in lod0.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = mode
	if lod0 is GeometryInstance3D:
		(lod0 as GeometryInstance3D).cast_shadow = mode


static var _merged: Dictionary = {}


static func _merge(lod: Node3D, parts: Array[Node]) -> ArrayMesh:
	var tools: Dictionary = {}
	var inverse := lod.global_transform.affine_inverse() if lod.is_inside_tree() else Transform3D.IDENTITY
	for n in parts:
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _relative(mi, lod) if not lod.is_inside_tree() else inverse * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if not tools.has(mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				tools[mat] = st
			(tools[mat] as SurfaceTool).append_from(mi.mesh, s, xf)
	var out := ArrayMesh.new()
	for mat: Variant in tools:
		(tools[mat] as SurfaceTool).commit(out)
	return out


static func _relative(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		var n3 := n as Node3D
		if n3 != null:
			xf = n3.transform * xf
		n = n.get_parent()
	return xf


## Height of the chassis centre above the road surface.
func ride_height() -> float:
	return -model.position.y


## Shown and felt, or hidden with its box off. Shown again, the box waits a step (G-360): pose it
## at its new place in the same physics frame.
func set_shown(on: bool) -> void:
	visible = on
	_shown = on
	_set_boxes(false)
	if on:
		# Shown anew (a respawn, a view handed back): solid again whatever happened to it before.
		_solid_wanted = true
		_mark_jump()
	set_process(on and model.has_light_bar())


## Ambient traffic's own light bar (detail-audit item 4): a background police car or ambulance
## flashes continuously (no "responding" vs. "patrol" flag exists to gate it on, so this is the
## simple, always-visible choice). `auto_flash_beacons` is checked here too, not only through
## `set_process`, so the guard holds even if something calls this directly (tests; `PoliceWiring`
## keeps its own views at `auto_flash_beacons = false` and drives them itself, item 2's fix).
func _process(delta: float) -> void:
	if not auto_flash_beacons:
		return
	# Red and blue take turns, about three flashes a second (as the player's own siren).
	_beacon_clock += delta
	model.flash_beacons(int(floor(_beacon_clock * 6.0)) % 2)


func is_solid() -> bool:
	return not _shapes.is_empty() and not _shapes[0].disabled


## Felt by other bodies or not (G-750). Off at once; back on from the next physics step, and only
## once no vehicle or person overlaps the boxes (turning a box on inside a car would fling it).
func set_solid(on: bool) -> void:
	_solid_wanted = on
	if on:
		_mark_jump()
	else:
		_waits_clear = true
		_set_boxes(false)


func _set_boxes(on: bool) -> void:
	for cs in _shapes:
		cs.disabled = not on


## True when a vehicle, the player or a person overlaps one of the boxes now.
func _overlapped() -> bool:
	if not is_inside_tree():
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = PhysicsLayers.VEHICLES | PhysicsLayers.PLAYER | PhysicsLayers.PEOPLE
	q.exclude = [get_rid()]
	for cs in _shapes:
		q.shape = cs.shape
		q.transform = global_transform * cs.transform
		if not space.intersect_shape(q, 1).is_empty():
			return true
	return false


## Put the view at a road point (scene position of the road surface the AI gives: the physics
## plane, or a deck) facing `heading`. `lift` draws it that much higher, on the carriageway as drawn
## (G-913), while its boxes stay where the driven vehicles are felt, on the road point: lifted with
## the view, a low car's nose went under a traffic bike's box and the hit read as a wall.
func set_pose(road_point: Vector3, heading: float, speed: float, dt: float, camera_distance: float, lift: float = 0.0) -> void:
	moving = speed
	if absf(lift - _lift) > 0.001:
		_lift_boxes(lift)
	var to := road_point + Vector3(0, ride_height() + lift, 0)
	var jumped := global_position.distance_to(to) > JUMP + absf(speed) * dt
	if is_solid() and jumped:
		_set_boxes(false)
		_mark_jump()
	# Pitched along a ramp like the driven vehicles (G-740): a level bus dug its nose into the
	# ramp and floated its tail.
	if jumped or not _has_road:
		_pitch = 0.0
	else:
		var run := Vector2(road_point.x - _last_road.x, road_point.z - _last_road.z).length()
		if run > 0.05:
			var want := clampf(atan2(road_point.y - _last_road.y, run), -RaycastVehicle.MAX_PITCH, RaycastVehicle.MAX_PITCH)
			if absf(want) < RaycastVehicle.PITCH_DEADBAND:
				want = 0.0
			_pitch = move_toward(_pitch, want, RaycastVehicle.PITCH_RATE * maxf(dt, 1.0 / 60.0))
	_last_road = road_point
	_has_road = true
	if leans:
		_bank(heading, speed, dt, jumped)
	global_transform = Transform3D(Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, _pitch), to)
	if jumped:
		reset_physics_interpolation()
	if camera_distance < WHEELS_NEAR and speed > 0.05:
		var spec := variant.type.spec
		_spin = fposmod(_spin + speed * dt / maxf(0.2, spec.wheels[0].radius), TAU)
		for i in _hub_y.size():
			model.set_wheel(i, _hub_y[i], 0.0, _spin)


## A traffic two-wheeler banks into its turns like the player's (G-1102): the balancing lean from
## its speed and turn rate. Stopped (a signal, a jam) it stands upright on the rider's left foot,
## which `CityLife` puts down (`stopped_foot`). Drawn only; the box stays upright.
func _bank(heading: float, speed: float, dt: float, jumped: bool) -> void:
	if jumped or not _has_heading or dt <= 0.0:
		_lean = 0.0
		_heading = heading
		_has_heading = true
		model.set_roll(0.0)
		return
	var turn_rate := wrapf(heading - _heading, -PI, PI) / dt
	_heading = heading
	var want := clampf(atan(speed * turn_rate / 9.81) * Vehicle.LEAN_SHARE, -Vehicle.MAX_LEAN, Vehicle.MAX_LEAN)
	_lean += (want - _lean) * minf(1.0, dt * 5.0)
	if absf(_lean) < 0.0005 and absf(want) < 0.0005:
		_lean = 0.0
	model.set_roll(_lean)


## True while a traffic two-wheeler is stopped and its rider has a foot down.
func stopped_foot() -> bool:
	return leans and absf(moving) < STOP_FOOT_BELOW * 0.5


## The boxes `lift` metres under where they were built, so they stay on the road point.
func _lift_boxes(lift: float) -> void:
	_lift = lift
	for i in _shapes.size():
		_shapes[i].position.y = _shape_y[i] - lift


## Open (1) or close (0) every door leaf (a route bus at a stop). Cheap when unchanged.
func set_doors(amount: float) -> void:
	if is_equal_approx(amount, _doors_open) or not model.has_doors():
		return
	_doors_open = amount
	for leaf in 4:
		model.set_door(leaf, amount)


func doors_open() -> float:
	return _doors_open


## Shows (or with an empty `ref`, hides) the destination sign: route number, Tamil and English
## destination. `font` should carry a Tamil fallback.
func set_route_sign(ref: String, english: String, tamil: String, font: Font, pages: Array[String] = []) -> void:
	if ref == "":
		if route_sign != null:
			route_sign.visible = false
		return
	if route_sign == null:
		route_sign = RouteSign.for_vehicle(variant, model, font)
		add_child(route_sign)
	route_sign.show_route(ref, english, tamil, pages, UiPrefs.shared().reduces_motion())
	route_sign.visible = true


## Where the driver's hips are, in the scene.
func driver_transform() -> Transform3D:
	# Through the model, so a banked two-wheeler's rider leans with it (G-1102).
	return model.global_transform * Transform3D(Basis.IDENTITY, driver_seat - model.position)


func _mark_jump() -> void:
	_jump_frame = Engine.get_physics_frames()
	set_physics_process(true)


## Only while a jump is pending: the box comes back once the step that moved the view is over.
func _physics_process(_delta: float) -> void:
	if Engine.get_physics_frames() <= _jump_frame:
		return
	if not _shown or not _solid_wanted:
		set_physics_process(false)
		return
	if not _solid_wanted_clear():
		return
	set_physics_process(false)
	_set_boxes(true)


## Ready to be solid again: after a jump at once (G-360 behaviour); after `set_solid(false)` only
## once nothing overlaps the boxes.
var _waits_clear: bool = false


func _solid_wanted_clear() -> bool:
	if not _waits_clear:
		return true
	if _overlapped():
		return false
	_waits_clear = false
	return true
