class_name SignalHeads
extends Node3D
## The traffic lights the AI obeys, drawn (G-123): a pole at the kerb before each stop line with a
## head of three lamps facing the traffic, the lit one bright, and a white stop line across the
## lanes coming in. All heads near the player in two `MultiMesh`es (poles and stop lines; lamps
## with a colour per instance, unshaded), so the whole junction costs three draw calls.
## Rebuilt from the approaches within REACH every REFRESH frames; colours every frame.

const REACH := 140.0
const REFRESH := 20
const POLE_HEIGHT := 3.4
const LAMP_SPACING := 0.3
const KERB_OUT := 0.7
const LIT := {TrafficSignals.RED: Color(1.0, 0.12, 0.08), TrafficSignals.AMBER: Color(1.0, 0.62, 0.05), TrafficSignals.GREEN: Color(0.15, 1.0, 0.45)}
const DIM := Color(0.08, 0.08, 0.08)

## Artist-made heads (G-770). `model_id` names one of MODELS (or of `review_models`); "" falls back
## to the box heads above (kept as the fallback, also used when a model fails to load). The shipped
## model lives in assets/vehicles/signals/. The other candidates stay in assets/real/signals/ (review
## only, not exported): the tests and the comparison-shot tool register them in `review_models`, so
## no shipped code names a file the export leaves out (`test_export_size`).
const MODELS: Dictionary[String, String] = {
	"kerb_sinowatcher": "res://assets/vehicles/signals/sig5_kerb_sinowatcher.glb",
}
## Review-only candidates (id -> path), registered by tests and tools; empty in the game.
static var review_models: Dictionary[String, String] = {}


## The file of a head model, shipped or registered for review; "" when unknown.
static func path_of(id: String) -> String:
	return MODELS.get(id, review_models.get(id, ""))
const RECOMMENDED_MODEL := "kerb_sinowatcher"
static var model_id: String = RECOMMENDED_MODEL
## Lens glow multiplier (the lit aspect is unshaded; more than 1 blooms where glow is on).
static var lens_glow: float = 1.6
const LIT_INDEX: Dictionary[int, int] = {TrafficSignals.RED: 0, TrafficSignals.AMBER: 1, TrafficSignals.GREEN: 2}
## One draw call for all lenses: UV.x holds the aspect (0 red, 1 amber, 2 green), the instance
## custom data x the lit aspect.
const LENS_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 red = vec3(1.0, 0.1, 0.06);
uniform vec3 amber = vec3(1.0, 0.58, 0.04);
uniform vec3 green = vec3(0.1, 1.0, 0.4);
uniform float glow = 1.6;
varying flat vec3 tint;
void vertex() {
	float a = round(UV.x);
	vec3 c = a < 0.5 ? red : (a < 1.5 ? amber : green);
	// Unlit lenses keep a dim tint and a little sky sheen, as real LED lenses do (at 0.05 they
	// vanished into the black housing and the head read as a slab with one dot).
	tint = abs(a - INSTANCE_CUSTOM.x) < 0.25 ? c * glow : c * 0.13 + vec3(0.035);
}
void fragment() {
	ALBEDO = tint;
}
"""

var signals: TrafficSignals = null
## Optional: `blocked(Vector2) -> bool`, true where a pole cannot stand (a carriageway, crossing
## roads and junction areas too, or the railway; G-701). The pole then stands at the right-hand
## kerb, and is not drawn where that is shut too (the stop line is still painted).
var blocked: Callable = Callable()
var _poles := MultiMeshInstance3D.new()
var _lamps := MultiMeshInstance3D.new()
var _lines := MultiMeshInstance3D.new()
var _shown: Array[TrafficSignals.Approach] = []
## The model in use ("" = box heads); fixed when the node is made.
var _model: String = ""
## Model mode only: what was last written to the MultiMeshes (a headless run has no render server to
## read them back from), per approach in `_shown` order.
var placed: Array[Transform3D] = []
var lit: PackedInt32Array = PackedInt32Array()
var _frame: int = 0


func _init() -> void:
	name = "SignalHeads"
	var pole := BoxMesh.new()
	pole.size = Vector3(0.16, POLE_HEIGHT, 0.16)
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.16, 0.17, 0.18)
	pole_mat.roughness = 0.85
	pole_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	pole.material = pole_mat
	# The head (a dark box) is part of the pole mesh: one draw call for both.
	var head := BoxMesh.new()
	head.size = Vector3(0.36, 1.0, 0.24)
	var st := SurfaceTool.new()
	st.append_from(pole, 0, Transform3D(Basis.IDENTITY, Vector3(0, POLE_HEIGHT / 2.0, 0)))
	st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, POLE_HEIGHT + 0.5, 0)))
	var body := st.commit()
	body.surface_set_material(0, pole_mat)
	_poles.multimesh = _multi(body, false)
	var lamp := SphereMesh.new()
	lamp.radius = 0.1
	lamp.height = 0.2
	lamp.radial_segments = 8
	lamp.rings = 4
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.vertex_color_use_as_albedo = true
	lamp.material = lamp_mat
	_lamps.multimesh = _multi(lamp, true)
	var line := PlaneMesh.new()
	line.size = Vector2(1.0, 0.35)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.86, 0.86, 0.82)
	line_mat.roughness = 0.9
	line_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	line.material = line_mat
	_lines.multimesh = _multi(line, false)
	for m: MultiMeshInstance3D in [_poles, _lamps, _lines]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Rebuilt dynamically as intersections enter/leave view: disable physics interpolation.
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m)
	_poles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if model_id != "" and path_of(model_id) != "":
		_apply_model(model_id)


## Swap the box pole and the sphere lamps for an artist model: its `Body` mesh as the pole
## MultiMesh, its `LensR/A/G` meshes merged into one lens mesh (one draw call, one lit per head).
func _apply_model(id: String) -> void:
	var scene := load(path_of(id)) as PackedScene
	if scene == null:
		push_warning("SignalHeads: model %s did not load; keeping the box heads" % id)
		return
	var root := scene.instantiate() as Node3D
	var body := root.find_child("Body", true, false) as MeshInstance3D
	var lens: Array[Mesh] = []
	for k: String in ["LensR", "LensA", "LensG"]:
		var mi := root.find_child(k, true, false) as MeshInstance3D
		if mi != null:
			lens.append(mi.mesh)
	if body != null and lens.size() == 3:
		for si in body.mesh.get_surface_count():
			var bm := body.mesh.surface_get_material(si) as BaseMaterial3D
			if bm != null and body.mesh.surface_get_arrays(si)[Mesh.ARRAY_COLOR] != null:
				bm.vertex_color_use_as_albedo = true  # a body painted in vertex colours
		_poles.multimesh = _multi(body.mesh, false)
		var shader := Shader.new()
		shader.code = LENS_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("glow", lens_glow)
		var merged := merge_lens(lens)
		merged.surface_set_material(0, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = merged
		_lamps.multimesh = mm
		_model = id
	root.free()


## The three aspect meshes (red, amber, green) as one surface with the aspect in UV.x.
static func merge_lens(meshes: Array[Mesh]) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for k in meshes.size():
		for s in meshes[k].get_surface_count():
			var arrays := meshes[k].surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var base := verts.size()
			verts.append_array(v)
			if n.size() == v.size():
				normals.append_array(n)
			else:
				for _i in v.size():
					normals.append(Vector3.UP)
			for _i in v.size():
				uvs.append(Vector2(float(k), 0.0))
			var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			if ix.is_empty():
				for i in v.size():
					indices.append(base + i)
			else:
				for i in ix:
					indices.append(base + i)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


static func _multi(mesh: Mesh, colours: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colours
	mm.mesh = mesh
	return mm


func use(next: TrafficSignals) -> void:
	signals = next
	_frame = 0


## Draw the heads round `focus` (world metres) in the current origin; `ground` gives the road
## height at a point (decks, G-122; 0 on the ground).
func refresh(focus: Vector2) -> void:
	if signals == null:
		return
	if _frame % REFRESH == 0:
		_shown = signals.approaches_near(focus, REACH)
		_place()
	_frame += 1
	var mm := _lamps.multimesh
	for i in _shown.size():
		var light := signals.light_for(_shown[i])
		if _model != "":
			mm.set_instance_custom_data(i, Color(float(LIT_INDEX[light]), 0.0, 0.0, 0.0))
			if lit.size() == _shown.size():
				lit[i] = LIT_INDEX[light]
			continue
		for k in 3:
			var state: int = [TrafficSignals.RED, TrafficSignals.AMBER, TrafficSignals.GREEN][k]
			mm.set_instance_color(i * 3 + k, LIT[state] if light == state else DIM)


## Where an approach's pole stands (world metres): at the left kerb before the stop line, else at
## the right-hand kerb, else nowhere (INF) when `blocked` shuts both.
static func foot_of(a: TrafficSignals.Approach, is_blocked: Callable) -> Vector2:
	var left := Vector2(a.dir.y, -a.dir.x)
	var side := foot_side(a, is_blocked)
	if side == 0.0:
		return Vector2(INF, INF)
	return a.point + left * side * (a.width / 2.0 + KERB_OUT)


## Which kerb `foot_of` uses: 1 left, -1 right (a mast arm then reaches the other way), 0 neither.
static func foot_side(a: TrafficSignals.Approach, is_blocked: Callable) -> float:
	var left := Vector2(a.dir.y, -a.dir.x)
	for side: float in [1.0, -1.0]:
		var foot := a.point + left * side * (a.width / 2.0 + KERB_OUT)
		if not is_blocked.is_valid() or is_blocked.call(foot) != true:
			return side
	return 0.0


func _place() -> void:
	var n := _shown.size()
	if _poles.multimesh.instance_count != n:
		_poles.multimesh.instance_count = n
		_lamps.multimesh.instance_count = n if _model != "" else n * 3
		_lines.multimesh.instance_count = n
	placed.resize(n)
	lit.resize(n)
	for i in n:
		var a := _shown[i]
		var left := Vector2(a.dir.y, -a.dir.x)
		var foot := foot_of(a, blocked)
		var at := WorldOrigin.to_scene(foot, 0.0) if foot.x < INF else Vector3.ZERO
		# The head faces the oncoming traffic (against `dir`).
		var facing := atan2(a.dir.x, a.dir.y)
		var basis := Basis(Vector3.UP, facing)
		# No kerb free of carriageways: no pole (a zero-size instance draws nothing).
		var none := Transform3D(Basis.from_scale(Vector3.ZERO), at)
		# The stop line across the lanes coming in (the left half of a two-way road).
		var centre := a.point + left * (a.width / 4.0)
		var line_basis := Basis(Vector3.UP, facing).scaled(Vector3(maxf(1.0, a.width / 2.0 - 0.3), 1.0, 1.0))
		_lines.multimesh.set_instance_transform(i, Transform3D(line_basis, WorldOrigin.to_scene(centre, 0.075)))
		if _model != "":
			# The model faces +Z and a mast arm reaches +X: turned to face the traffic the arm
			# reaches over the road from the left kerb, mirrored when the pole stands at the right.
			var side := foot_side(a, blocked)
			var mb := Basis(Vector3.UP, facing + PI)
			if side < 0.0:
				mb = mb * Basis.from_scale(Vector3(-1, 1, 1))
			var mt := Transform3D(mb, at) if side != 0.0 else none
			_poles.multimesh.set_instance_transform(i, mt)
			_lamps.multimesh.set_instance_transform(i, mt)
			placed[i] = mt
			continue
		_poles.multimesh.set_instance_transform(i, Transform3D(basis, at) if foot.x < INF else none)
		var toward := Vector3(-a.dir.x, 0.0, -a.dir.y) * 0.155
		for k in 3:
			var lamp := at + Vector3(0, POLE_HEIGHT + 0.5 + LAMP_SPACING * (1 - k), 0) + toward
			_lamps.multimesh.set_instance_transform(i * 3 + k, Transform3D(Basis.IDENTITY, lamp) if foot.x < INF else none)
