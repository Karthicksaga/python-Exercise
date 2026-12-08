class_name CarPaint
extends RefCounted
## Lacquered vehicle paint (decision G-970): a clear coat over the body colour, the thin glossy
## layer that gives real car paint its sharp highlight and, where the sky is reflected (High), the
## mirror of the sky along the bonnet and doors. The paint itself stays as the model made it.
##
## Every shared paint material (`VehicleModel._painted`) passes through `finish`; the composition
## root turns the coat on or off for all of them with the quality level (`QualitySettings` key
## "clearcoat": Medium and High). Off, the materials are exactly as before (Low: no second
## specular lobe a pixel on the Adreno 613).

const COAT := 0.85
const COAT_ROUGHNESS := 0.12
## The base under the coat: slightly smoother than the models' default, a touch of metal flake.
const BASE_ROUGHNESS := 0.38
const BASE_METALLIC := 0.18

static var enabled: bool = false
static var _materials: Array[StandardMaterial3D] = []
static var _bases: Dictionary[StandardMaterial3D, Vector2] = {}


## Registers a paint material and gives it the coat if the level allows it now.
static func finish(m: StandardMaterial3D) -> void:
	if m == null or _bases.has(m):
		return
	_bases[m] = Vector2(m.roughness, m.metallic)
	_materials.append(m)
	_apply(m)


static func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	enabled = on
	var alive: Array[StandardMaterial3D] = []
	for m in _materials:
		if is_instance_valid(m):
			alive.append(m)
			_apply(m)
	_materials = alive


static func count() -> int:
	return _materials.size()


static func _apply(m: StandardMaterial3D) -> void:
	var base: Vector2 = _bases.get(m, Vector2(m.roughness, m.metallic))
	m.clearcoat_enabled = enabled
	if enabled:
		m.clearcoat = COAT
		m.clearcoat_roughness = COAT_ROUGHNESS
		m.roughness = minf(base.x, BASE_ROUGHNESS)
		m.metallic = maxf(base.y, BASE_METALLIC)
	else:
		m.roughness = base.x
		m.metallic = base.y
