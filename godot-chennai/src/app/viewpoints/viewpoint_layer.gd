class_name ViewpointLayer
extends Node
## Viewpoints in the running game (owner request, 10 Dec 2026): beside a tall landmark, on foot,
## the ACTION button offers CLIMB; the screen fades and the player stands on an invisible disc
## (a StaticBody3D on the WORLD layer) at about 80 percent of the structure's height, free to walk
## round the top and look at the city. On the disc the button offers CLIMB DOWN: fade, back on the
## ground at the spot they climbed from. Jumping off is just falling (the game has no fall damage).
## Not while wanted (stars above 0), in a vehicle, swimming or in a fade. Rules: `Viewpoints`.

const FADE := 0.45
## Counts as on top while within the disc's radius plus this (metres), above the platform less this.
const TOP_SLACK := 2.0

var world: Node3D
var rig: PlayerRig
var driving: Driving
## Returns the wanted level (stars).
var stars: Callable = Callable()
var active: bool = false
var sites: Array[Viewpoints.Site] = []

var _main: Node
var _fade: ColorRect
var _busy: bool = false
var _site: Viewpoints.Site = null
var _platform: StaticBody3D = null
## Where the player climbed from (world x, z) and the ground height there.
var _from: Vector2 = Vector2.ZERO
var _ground_y: float = 0.0


func _init() -> void:
	name = "ViewpointLayer"
	process_mode = Node.PROCESS_MODE_ALWAYS


static func for_main(main: Node) -> ViewpointLayer:
	var layer := ViewpointLayer.new()
	layer._main = main
	return layer


func _ready() -> void:
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 20
	fade_layer.name = "Fade"
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	fade_layer.add_child(_fade)
	add_child(fade_layer)
	if _main != null:
		_attach_main()


func _attach_main() -> void:
	var main_driving: Variant = (_main.get(&"play_wiring") as Object).get(&"driving") if _main.get(&"play_wiring") != null else null
	stars = func() -> int:
		var c: CombatWiring = _main.get(&"combat") as CombatWiring
		return c.police.wanted.stars if c != null and c.police != null and c.police.wanted != null else 0
	setup(_main.get(&"world") as Node3D, _main.get(&"rig") as PlayerRig, main_driving as Driving, LandmarkSpec.load_all())
	_main.connect(&"state_changed", func(s: StringName) -> void: active = (s == &"play"))
	active = str(_main.get(&"state")) == "play"


## Wires the layer: where to put the platform, the player, the driving rules and the landmark specs.
func setup(city: Node3D, player: PlayerRig, drive: Driving, specs: Array[LandmarkSpec]) -> void:
	world = city
	rig = player
	driving = drive
	sites = Viewpoints.sites(specs)
	rig.controls.action_context.add_source(offer)


## True when the player stands on (or just above) the site's disc.
func on_top() -> bool:
	if _site == null or rig == null:
		return false
	var p := rig.body.global_position
	var w := WorldOrigin.to_world(p)
	return w.distance_to(_site.centre) <= _site.radius + TOP_SLACK and p.y > _ground_y + _site.platform_height() - TOP_SLACK


func _allowed() -> bool:
	if not active or _busy or rig == null or driving == null:
		return false
	if driving.mode() != &"foot" or rig.body.swimming or not rig.body.is_on_foot():
		return false
	return not stars.is_valid() or int(stars.call()) <= 0


## The ACTION button's offer: CLIMB DOWN on the disc, CLIMB beside a tall landmark.
func offer() -> Variant:
	if not _allowed():
		return null
	if on_top():
		return ActionCandidate.make(Tr.t("act.climb_down"), ActionContext.P_ENTER, 0.0, climb_down)
	var w := WorldOrigin.to_world(rig.body.global_position)
	var s := Viewpoints.nearest(sites, w)
	if s == null:
		return null
	return ActionCandidate.make(Tr.t("act.climb"), ActionContext.P_ENTER, s.edge_distance(w), climb.bind(s))


func climb(s: Viewpoints.Site) -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0)
	_from = WorldOrigin.to_world(rig.body.global_position)
	_ground_y = rig.body.global_position.y
	_site = s
	_make_platform(s)
	var at := s.stand_point(_from)
	var top := _ground_y + s.platform_height()
	rig.place(WorldOrigin.to_scene(at, top + 0.1), rig.body.yaw)
	await _fade_to(0.0)
	_busy = false


func climb_down() -> void:
	if _busy or _site == null:
		return
	_busy = true
	await _fade_to(1.0)
	var down := WorldOrigin.to_scene(_from, _ground_y + 0.05)
	rig.place(down, rig.body.yaw)
	_free_platform()
	_site = null
	await _fade_to(0.0)
	_busy = false


func _physics_process(_delta: float) -> void:
	# Left the top by jumping off: the disc goes.
	if _platform != null and not _busy and not on_top():
		_free_platform()
		_site = null


func _make_platform(s: Viewpoints.Site) -> void:
	_free_platform()
	_platform = StaticBody3D.new()
	_platform.name = "Viewpoint_" + s.id
	_platform.collision_layer = PhysicsLayers.WORLD
	_platform.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = s.radius
	shape.height = 0.4
	var cs := CollisionShape3D.new()
	cs.shape = shape
	_platform.add_child(cs)
	_platform.add_to_group(WorldOrigin.GROUP)
	world.add_child(_platform)
	# The disc's top is at the platform height.
	_platform.global_position = WorldOrigin.to_scene(s.centre, _ground_y + s.platform_height() - 0.2)


func _free_platform() -> void:
	if _platform != null and is_instance_valid(_platform):
		_platform.queue_free()
	_platform = null


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade, "modulate:a", alpha, FADE)
	await tween.finished
