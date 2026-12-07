class_name RoadDamageView
extends MultiMeshInstance3D
## Draws the flood's damage to the roads round the focus (decision G-1433): potholes and mud
## patches as one MultiMesh of round flat marks (`road_damage.gdshader`), placed by
## `RoadDamage.spots` on a worker from the roads near the focus, rebuilt when the focus has moved
## REBUILD_AT metres or the damage has mended a step. One draw call; in `WorldOrigin.GROUP`.
## Holds no gameplay.

const SHADER := preload("res://src/game_engine/environment/road_damage.gdshader")
const REACH := 260.0
const REBUILD_AT := 60.0
## Rebuild when the damage's strength has changed this much.
const STRENGTH_STEP := 0.1
## Marks sit this far above the drawn ground.
const LIFT := 0.035

## (at: Vector2, radius: float) -> Array[Road], thread-safe.
var roads_near: Callable = Callable()
## (scene: Vector3) -> float: the drawn ground's height (main thread).
var ground_y: Callable = Callable()
var centre: Vector2 = Vector2(INF, INF)
var built_strength: float = -1.0
var _task: BackgroundTask = null
var _task_centre: Vector2 = Vector2.ZERO
var _task_strength: float = 0.0


func _ready() -> void:
	name = "RoadDamageView"
	add_to_group(WorldOrigin.GROUP)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	plane.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = plane
	multimesh = mm
	visible = false


func count() -> int:
	return multimesh.instance_count if multimesh != null else 0


## Every frame: `damage` (world point -> 0…1, thread-safe) and its strength now (0 hides).
func follow(focus: Vector2, damage: Callable, strength: float) -> void:
	if _task != null:
		if not _task.is_done():
			return
		var spots: Array[Vector4] = _task.result()
		_task = null
		_apply(spots, _task_centre, _task_strength)
	if strength <= 0.0:
		if visible:
			visible = false
			multimesh.instance_count = 0
			built_strength = -1.0
		return
	if focus.distance_to(centre) < REBUILD_AT and absf(strength - built_strength) < STRENGTH_STEP:
		return
	_task_centre = focus
	_task_strength = strength
	var source := roads_near
	_task = BackgroundTask.start(func() -> Array[Vector4]:
		var roads: Array = source.call(focus, REACH) if source.is_valid() else []
		return RoadDamage.spots(roads, damage, focus, REACH))


func _apply(spots: Array[Vector4], at: Vector2, strength: float) -> void:
	centre = at
	built_strength = strength
	position = WorldOrigin.to_scene(at)
	multimesh.instance_count = spots.size()
	for i in spots.size():
		var s := spots[i]
		var world := Vector2(s.x, s.y)
		var scene := WorldOrigin.to_scene(world)
		var y := float(ground_y.call(scene)) if ground_y.is_valid() else 0.0
		var local := Vector3(world.x - at.x, y + LIFT + s.w * 0.004, world.y - at.y)
		var spin := float(i % 7) * 0.9
		var basis := Basis(Vector3.UP, spin).scaled(Vector3(s.z, 1.0, s.z * 0.75))
		multimesh.set_instance_transform(i, Transform3D(basis, local))
		multimesh.set_instance_color(i, Color(s.w, fmod(float(i) * 0.137, 1.0), 0.0, 1.0))
	visible = spots.size() > 0
