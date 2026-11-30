class_name RearMirror
extends Control
## The driving HUD's mirror (owner, 28 Nov 2026, item 4 of the reversing list): what is behind the
## vehicle, seen in a small low-rate view while driving. A car, an auto or a two-wheeler has one
## rear-view pane; a bus has two side mirrors (left and right of the body, looking back along its
## flanks: a bus has no rear window to look through). Each pane is a small `SubViewport` sharing
## the game's world, drawn once every `every` frames (`QualitySettings` "mirror": off on Low, where
## the extra camera costs too much), and shown flipped left-to-right, as a mirror shows it.
##
## The HUD places it (`MissionHud._place_mirror`); the missions layer gives it the vehicle each
## step (`follow`).

## Pane resolution, pixels (small on purpose: a mirror is a glance).
const PANE_SIZE := Vector2i(240, 80)
## The panes' far plane, metres: a mirror shows the street behind, not the skyline.
const FAR := 120.0
## A car's view point: this far behind the rear face and this far below the roof (metres).
const REAR_OUT := 0.3
const REAR_BELOW_ROOF := 0.35
## A bus's side mirrors: this far outside the body's sides, this far back from the front face,
## at the driver's eye height, and turned this far out from straight back (radians).
const SIDE_OUT := 0.3
const SIDE_BACK := 0.4
const SIDE_TURN := 0.08
## The view looks this far down (radians).
const DOWN := 0.16
## Between two panes, pixels.
const GAP := 8.0

class Pane:
	extends RefCounted
	var viewport: SubViewport = null
	var camera: Camera3D = null
	var rect: TextureRect = null
	## The view point and the turn about up from straight back, in the vehicle's frame.
	var at: Vector3 = Vector3.ZERO
	var turn: float = 0.0


var vehicle: Vehicle = null
## Frames between redraws; 0: off.
var every: int = 0
var panes: Array[Pane] = []
## Frames drawn since the start (tests read it).
var redraws: int = 0
var _type: VehicleType = null
var _clock: int = 0


func _init() -> void:
	name = "RearMirror"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Each step: the vehicle driven (null on foot) and the quality's redraw interval (0: off).
func follow(v: Vehicle, redraw_every: int) -> void:
	every = maxi(0, redraw_every)
	vehicle = v if every > 0 else null
	if vehicle == null:
		visible = false
		return
	if vehicle.type != _type:
		_build(vehicle.type)
	visible = not panes.is_empty() and size.x > 0.0


## True for the vehicles that show side mirrors instead of a rear-view pane.
static func side_mirrors(t: VehicleType) -> bool:
	return t.kind == &"bus"


func _build(t: VehicleType) -> void:
	for p in panes:
		p.viewport.queue_free()
		p.rect.queue_free()
	panes.clear()
	_type = t
	var box := t.spec.extent()
	if side_mirrors(t):
		var eye_y := t.driver.y + 0.75
		var z := box.position.z + SIDE_BACK
		for side: float in [-1.0, 1.0]:
			var x := (box.end.x if side > 0.0 else box.position.x) + side * SIDE_OUT
			# A right-hand mirror turns its view further right (+x), the left one further left.
			_add_pane(Vector3(x, eye_y, z), side * SIDE_TURN)
	else:
		_add_pane(Vector3(0.0, box.end.y - REAR_BELOW_ROOF, box.end.z + REAR_OUT), 0.0)
	_layout_panes()


func _add_pane(at: Vector3, turn: float) -> void:
	var p := Pane.new()
	p.at = at
	p.turn = turn
	p.viewport = SubViewport.new()
	p.viewport.size = PANE_SIZE
	p.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	p.viewport.handle_input_locally = false
	p.viewport.gui_disable_input = true
	p.viewport.audio_listener_enable_3d = false
	p.camera = Camera3D.new()
	p.camera.far = FAR
	p.camera.fov = 50.0
	p.camera.current = true
	# Placed by hand at each redraw (not in the physics step): no interpolation.
	p.camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.viewport.add_child(p.camera)
	add_child(p.viewport)
	p.rect = TextureRect.new()
	p.rect.texture = p.viewport.get_texture()
	p.rect.flip_h = true
	p.rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.rect.stretch_mode = TextureRect.STRETCH_SCALE
	p.rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p.rect)
	panes.append(p)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_panes()


## Panes side by side across the mirror's rect (one pane fills it).
func _layout_panes() -> void:
	var n := panes.size()
	if n == 0:
		return
	var w := (size.x - GAP * float(n - 1)) / float(n)
	for i in n:
		var r := panes[i].rect
		r.position = Vector2(float(i) * (w + GAP), 0.0)
		r.size = Vector2(maxf(0.0, w), size.y)


## Where pane `i`'s camera is, in world space, for the vehicle as it stands.
func pane_transform(i: int) -> Transform3D:
	var p := panes[i]
	# Looking back: the vehicle's +Z (its rear), turned by the pane's turn, tipped a little down.
	var look := Basis(Vector3.UP, PI + p.turn) * Basis(Vector3.RIGHT, -DOWN)
	return vehicle.global_transform * Transform3D(look, p.at)


func _process(_dt: float) -> void:
	if not visible or vehicle == null or not is_instance_valid(vehicle) or every <= 0:
		return
	_clock += 1
	if _clock < every:
		return
	_clock = 0
	redraws += 1
	for i in panes.size():
		panes[i].camera.global_transform = pane_transform(i)
		panes[i].viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
