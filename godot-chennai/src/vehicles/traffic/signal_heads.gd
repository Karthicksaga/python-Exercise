class_name SignalHeads
extends Node3D
## The traffic lights the AI obeys, drawn (G-123): a pole at the kerb before each stop line with a
## head of three lamps facing the traffic, the lit one bright, and a white stop line across the
## lanes coming in. All heads near the player in two `MultiMesh`es (poles and stop lines; lamps
## with a colour per instance, unshaded), so the whole junction costs three draw calls.
## Rebuilt from the approaches within REACH every REFRESH frames; colours every frame.
##
## With an artist model (G-1441) each head also gets what Chennai's signals have: a countdown box
## under the head (two red or green LED digits, the seconds left; blank on amber), a soft glow
## round the lit lamp that grows at night, and black-and-yellow bands on the lower pole. Three
## more draw calls for the whole junction.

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

## Countdown box under the head: two seven-segment digits from the instance custom data
## (x the number, y the aspect, z 1 when shown); housing in UV.x < 0, the face in UV 0..1, y up.
const COUNT_SHADER := """shader_type spatial;
render_mode cull_back;
uniform vec3 red = vec3(1.0, 0.1, 0.06);
uniform vec3 amber = vec3(1.0, 0.58, 0.04);
uniform vec3 green = vec3(0.1, 1.0, 0.4);
uniform float glow = 1.4;
varying flat vec4 info;
float seg(vec2 p, vec2 c, vec2 h) {
	vec2 d = abs(p - c) - h;
	return step(max(d.x, d.y), 0.0);
}
float digit(vec2 p, int n) {
	int bits[10] = {63, 6, 91, 79, 102, 109, 125, 7, 127, 111};
	int b = bits[clamp(n, 0, 9)];
	float on = 0.0;
	float any = 0.0;
	vec2 hs = vec2(0.30, 0.065);
	vec2 vs = vec2(0.075, 0.19);
	float s[7] = {seg(p, vec2(0.5, 0.92), hs), seg(p, vec2(0.85, 0.71), vs), seg(p, vec2(0.85, 0.29), vs),
		seg(p, vec2(0.5, 0.08), hs), seg(p, vec2(0.15, 0.29), vs), seg(p, vec2(0.15, 0.71), vs), seg(p, vec2(0.5, 0.5), hs)};
	for (int i = 0; i < 7; i++) {
		any = max(any, s[i]);
		if (((b >> i) & 1) == 1) {
			on = max(on, s[i]);
		}
	}
	return on > 0.5 ? 1.0 : (any > 0.5 ? 0.12 : 0.0);
}
void vertex() {
	info = INSTANCE_CUSTOM;
}
void fragment() {
	ALBEDO = vec3(0.045, 0.047, 0.05);
	ROUGHNESS = 0.6;
	if (UV.x >= 0.0) {
		ALBEDO = vec3(0.015);
		float a = round(info.y);
		vec3 c = a < 0.5 ? red : (a < 1.5 ? amber : green);
		int n = int(round(info.x));
		vec2 p = (UV - vec2(0.1, 0.12)) / vec2(0.8, 0.76);
		float lit = 0.0;
		if (p.x >= 0.0 && p.x <= 1.0 && p.y >= 0.0 && p.y <= 1.0) {
			vec2 q = vec2(fract(p.x * 2.0), p.y);
			q.x = (q.x - 0.08) / 0.84;
			int d = p.x < 0.5 ? n / 10 : n - (n / 10) * 10;
			lit = digit(q, d);
			if (info.z < 0.5) {
				lit = min(lit, 0.12);
			}
		}
		EMISSION = c * lit * glow;
	}
}
"""
## The glow round the lit lamp: an additive camera-facing disc, faint by day, full at night.
const HALO_SHADER := """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float city_night;
uniform vec3 red = vec3(1.0, 0.12, 0.05);
uniform vec3 amber = vec3(1.0, 0.55, 0.05);
uniform vec3 green = vec3(0.1, 1.0, 0.45);
uniform float strength = 1.1;
varying flat vec3 tint;
void vertex() {
	float a = round(INSTANCE_CUSTOM.x);
	tint = a < 0.5 ? red : (a < 1.5 ? amber : green);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float f = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	ALBEDO = tint * f * strength * mix(0.12, 1.0, clamp(city_night, 0.0, 1.0));
}
"""
## Black-and-yellow bands on the lower pole, 0.25 m each, as painted on Chennai signal poles.
const BANDS_SHADER := """shader_type spatial;
varying float h;
void vertex() {
	h = VERTEX.y;
}
void fragment() {
	float s = step(0.5, fract(h * 2.0));
	ALBEDO = mix(vec3(0.025), vec3(0.86, 0.66, 0.06), s);
	ROUGHNESS = 0.75;
}
"""
## Countdown box size (metres) and the gap left under the head.
const COUNT_SIZE := Vector3(0.42, 0.30, 0.12)
const COUNT_GAP := 0.06
const HALO_SIZE := 1.1
## The banded part of the pole, metres above the foot.
const BANDS_FROM := 0.55
const BANDS_TO := 2.05
## No countdown shows more than this (two digits).
const COUNT_MAX := 99

var signals: TrafficSignals = null
## Optional: `blocked(Vector2) -> bool`, true where a pole cannot stand (a carriageway, crossing
## roads and junction areas too, or the railway; G-701). The pole then stands at the right-hand
## kerb, and is not drawn where that is shut too (the stop line is still painted).
var blocked: Callable = Callable()
var _poles := MultiMeshInstance3D.new()
var _lamps := MultiMeshInstance3D.new()
var _lines := MultiMeshInstance3D.new()
## Model mode only (G-1441): countdown boxes, lamp glows and pole bands, one instance per head.
var _counts := MultiMeshInstance3D.new()
var _halos := MultiMeshInstance3D.new()
var _bands := MultiMeshInstance3D.new()
## Lens centres in the model (red, amber, green) and the countdown box centre.
var _lens_at: Array[Vector3] = []
var _count_at := Vector3.ZERO
## Model mode only: the countdown each shown head displays (-1 blank), as written last.
var counted: PackedInt32Array = PackedInt32Array()
## Model mode only: where each shown head's lamp glow was put last (scene metres).
var glows: PackedVector3Array = PackedVector3Array()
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
		_lens_at.clear()
		for m in lens:
			_lens_at.append(m.get_aabb().get_center())
		_add_extras(body.mesh, lens)
	root.free()


## The countdown box, the lamp glow and the pole bands, placed from the model's own measurements:
## the box just under the lowest lens, the bands round the pole below the head.
func _add_extras(body: Mesh, lens: Array[Mesh]) -> void:
	var bottom := INF
	var front := -INF
	for m in lens:
		bottom = minf(bottom, m.get_aabb().position.y)
		front = maxf(front, m.get_aabb().end.z)
	var head := body.get_aabb()
	# The lowest lens sits about one lens-gap above the housing's bottom edge.
	var lens_gap := (lens[0].get_aabb().position.y - lens[1].get_aabb().end.y) if lens.size() > 1 else 0.15
	var under := bottom - maxf(lens_gap, 0.1) - COUNT_GAP
	_count_at = Vector3(lens[0].get_aabb().get_center().x, under - COUNT_SIZE.y / 2.0, front - COUNT_SIZE.z / 2.0)
	_counts.multimesh = _custom_multi(count_box(COUNT_SIZE), COUNT_SHADER)
	var halo := QuadMesh.new()
	halo.size = Vector2(HALO_SIZE, HALO_SIZE)
	_halos.multimesh = _custom_multi(halo, HALO_SHADER)
	_halos.extra_cull_margin = HALO_SIZE
	# The pole: the middle of the body's vertices low down (the foot is centred on it).
	var arrays := body.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for v in verts:
		if v.y < BANDS_FROM:
			lo = lo.min(v)
			hi = hi.max(v)
	var axis := Vector3((lo.x + hi.x) / 2.0, 0.0, (lo.z + hi.z) / 2.0) if lo.x < INF else Vector3(head.get_center().x, 0.0, head.get_center().z)
	var sleeve := CylinderMesh.new()
	sleeve.bottom_radius = 0.126
	sleeve.top_radius = 0.11
	sleeve.height = BANDS_TO - BANDS_FROM
	sleeve.radial_segments = 12
	sleeve.rings = 1
	sleeve.cap_top = false
	sleeve.cap_bottom = false
	var st := SurfaceTool.new()
	st.append_from(sleeve, 0, Transform3D(Basis.IDENTITY, axis + Vector3(0.0, (BANDS_FROM + BANDS_TO) / 2.0, 0.0)))
	var bands := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BANDS_SHADER
	bands.surface_set_material(0, mat)
	_bands.multimesh = _multi(bands, false)
	for m: MultiMeshInstance3D in [_counts, _halos, _bands]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(m)


static func _custom_multi(mesh: Mesh, code: String) -> MultiMesh:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = mat
	else:
		mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	return mm


## The countdown housing: a box (UV.x = -1) with its +Z face as a separate quad carrying UV 0..1,
## y up, a hair in front.
static func count_box(size: Vector3) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	var src := box.get_mesh_arrays()
	var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
	var uvs := PackedVector2Array()
	for _i in verts.size():
		uvs.append(Vector2(-1.0, -1.0))
	var h := size / 2.0
	var z := h.z + 0.003
	var base := verts.size()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		verts.append(Vector3(c.x * h.x * 0.94, c.y * h.y * 0.92, z))
		normals.append(Vector3.BACK)
		uvs.append(Vector2((c.x + 1.0) / 2.0, (c.y + 1.0) / 2.0))
	# Godot's front faces wind clockwise seen from the front.
	indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## What the countdown box shows for a light and the seconds it has left: -1 (blank) on amber.
static func count_for(light: int, seconds: float) -> int:
	if light == TrafficSignals.AMBER:
		return -1
	return mini(ceili(seconds - 0.001), COUNT_MAX)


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


## One-instance copies of the model-mode extras (countdown, glow, bands) for `ShaderWarmup`, so
## their three shaders compile behind the loading screen, not at the first junction in play.
func warm_copies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for m: MultiMeshInstance3D in [_counts, _halos, _bands]:
		if m.multimesh == null or m.multimesh.mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = m.multimesh.use_custom_data
		mm.use_colors = m.multimesh.use_colors
		mm.mesh = m.multimesh.mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.1), Vector3.ZERO))
		var copy := MultiMeshInstance3D.new()
		copy.multimesh = mm
		copy.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		out.append(copy)
	return out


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
			var aspect: int = LIT_INDEX[light]
			mm.set_instance_custom_data(i, Color(float(aspect), 0.0, 0.0, 0.0))
			var shown := count_for(light, signals.remaining(_shown[i].junction, _shown[i].group))
			_counts.multimesh.set_instance_custom_data(i, Color(float(maxi(shown, 0)), float(aspect), 1.0 if shown >= 0 else 0.0, 0.0))
			_halos.multimesh.set_instance_custom_data(i, Color(float(aspect), 0.0, 0.0, 0.0))
			if i < placed.size():
				var head := placed[i]
				var lens := _lens_at[aspect] + Vector3(0.0, 0.0, 0.06)
				# A head with no pole (zero scale) has no glow either.
				var none := head.basis.get_scale().is_zero_approx()
				_halos.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO) if none else Basis.IDENTITY, head * lens))
				if i < glows.size():
					glows[i] = head * lens
			if lit.size() == _shown.size():
				lit[i] = aspect
				counted[i] = shown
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
		if _model != "":
			for m: MultiMeshInstance3D in [_counts, _halos, _bands]:
				m.multimesh.instance_count = n
	placed.resize(n)
	lit.resize(n)
	counted.resize(n)
	glows.resize(n)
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
			_bands.multimesh.set_instance_transform(i, mt)
			# The countdown box is not mirrored (its digits would read backwards).
			var ct := Transform3D(Basis(Vector3.UP, facing + PI), mt * _count_at) if side != 0.0 else none
			_counts.multimesh.set_instance_transform(i, ct)
			placed[i] = mt
			continue
		_poles.multimesh.set_instance_transform(i, Transform3D(basis, at) if foot.x < INF else none)
		var toward := Vector3(-a.dir.x, 0.0, -a.dir.y) * 0.155
		for k in 3:
			var lamp := at + Vector3(0, POLE_HEIGHT + 0.5 + LAMP_SPACING * (1 - k), 0) + toward
			_lamps.multimesh.set_instance_transform(i * 3 + k, Transform3D(Basis.IDENTITY, lamp) if foot.x < INF else none)
