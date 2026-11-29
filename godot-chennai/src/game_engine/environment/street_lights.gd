class_name StreetLights
extends Node3D
## Street lights at night (decisions G-88, G-316, G-761), cheap on a phone: every lamp is one
## instance of an additive glow MultiMesh (`street_glow.gdshader`, one draw call for all of them):
## a halo at the head, a soft pool on the ground and, on a wet road, a streak of reflected light
## towards the camera; open shops add a pool of tube light on their footpath to the same MultiMesh
## (`set_shops`, G-763). Only the few lamps nearest the camera also get a real OmniLight3D (no
## shadows) that lights people and vehicles; the city's own meshes carry the lamps' light baked in
## (`LampBake`, G-760), so the real lights leave them out (G-259). The world tells it where the
## lamps are (`set_lamps`), chunk by chunk; the stand-in poles are drawn only when asked
## (`with_poles`, the test ground).

## The default lamp tint: sodium orange #ffa64d (`RoadLamps.COOL`); `RoadLamps.WARM` for residential
## streets, `RoadLamps.LED` for masts and the motorway.
const COOL := RoadLamps.COOL
const GLOW_SHADER := preload("res://src/game_engine/environment/street_glow.gdshader")
## The open shops' tube light (G-763): a warm white.
const SHOP_TINT := Color(1.0, 0.9, 0.74)
## A shop's pool: this deep (metres out from the wall), centred this far out, and this much wider
## than the shop front.
const SHOP_DEPTH := 3.4
const SHOP_OUT := 1.5
const SHOP_MARGIN := 1.2
## Height of a shop's pool above the street (over the footpath slab and kerb).
const SHOP_Y := 0.18
## Real lights at most (Mobile renderer: 8 omni lights per mesh; leave room for headlights).
const POOL := 6
const RANGE := 18.0
const HEAD_HEIGHT := 7.5
## 0.85 -> 1.1 now the lights reach the road and walls too (they did not before) and the tint is
## sodium, which does not blow out to a white disk the way the cool white did.
const LIGHT_ENERGY := 1.1
const LIGHT_FADE_SPEED := 3.0
## The glow's strength at full night; the shader's own peaks set the look (the pool's POOL_PEAK,
## G-761: about 0.13 before 28 Nov and 0.19 after; smooth to zero at the edge, so no white disc).
const GLOW_ALPHA := 1.0
const POOL_PEAK := 0.35

## Lamp points: x and z on the ground, y the height of the head above it (0: `head_height`).
var lamps: PackedVector3Array = PackedVector3Array()
## Each lamp's tint (the real lights take the tint of the lamp they stand in for).
var tints: PackedColorArray = PackedColorArray()
## Scene height of the ground under each lamp (empty or shorter: 0), for lamps that do not stand on
## the city's ground plane (road works flood lights on a footpath, G-644).
var grounds: PackedFloat32Array = PackedFloat32Array()
## Each lamp's real light strength, times LIGHT_ENERGY (empty or shorter: 1): a low work flood light
## lights its works brightly, as a street lamp does not.
var gains: PackedFloat32Array = PackedFloat32Array()
## Each lamp's real light falloff (`OmniLight3D.omni_attenuation`; empty or shorter: ATTENUATION): a
## work light's spreads further over its works than a street lamp's.
var falloffs: PackedFloat32Array = PackedFloat32Array()
const ATTENUATION := 2.2
## Height of the lamp heads above the lamp points when a point carries none (G-88's default).
var head_height: float = HEAD_HEIGHT
var night: float = 0.0
var lights: Array[OmniLight3D] = []
## Real lights in use, at most POOL (quality presets lower it, G-252).
var pool: int = POOL:
	set(value):
		pool = clampi(value, 0, POOL)
		_pick_timer = 0.0

## One MultiMesh draws every lamp's glow (G-316, G-761): a halo (two crossed upright quads), the pool
## of light on the ground under it (a flat quad) and a streak on wet roads, all additive and unshaded,
## tinted per lamp; then one pool per open shop. One draw call however many.
var _glow: MultiMeshInstance3D
var _poles: MultiMeshInstance3D = null
var _glow_material: ShaderMaterial
## Open shop fronts (G-763): scene x, scene z, outward yaw, width (`set_shops`).
var shops: PackedVector4Array = PackedVector4Array()
## 1 while the shops are open, fading to 0 by 22:00 (`CityEnvironment`).
var shop_open: float = 1.0
## 0 dry, 1 soaked (the streaks).
var wet: float = 0.0
var _pick_timer: float = 0.0
var _slot_fade: PackedFloat32Array = PackedFloat32Array()
## Each real light's gain: that of the lamp it stands in for.
var _slot_gain: PackedFloat32Array = PackedFloat32Array()
## The pool quad's height below the head in the shared mesh (instances scale it to their own).
const GLOW_REF := 8.0
## 10.5 m across under a 9 m pole (G-259: soft light pool without blowing out adjacent poles).
const POOL_SIZE := 10.5
const HALO_SIZE := 1.35


func _init(with_poles: bool = false) -> void:
	name = "StreetLights"
	_glow_material = ShaderMaterial.new()
	_glow_material.shader = GLOW_SHADER
	_glow_material.set_shader_parameter(&"pool_peak", POOL_PEAK)
	_glow_material.set_shader_parameter(&"glow", 0.0)
	_glow = _multimesh(_glow_mesh(), true, true)
	_glow.name = "Glow"
	_glow.visible = false
	add_child(_glow)
	if with_poles:
		var pole_material := StandardMaterial3D.new()
		pole_material.albedo_color = Color(0.42, 0.43, 0.42)
		pole_material.roughness = 0.85
		pole_material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		var pole := CylinderMesh.new()
		pole.top_radius = 0.07
		pole.bottom_radius = 0.1
		pole.height = HEAD_HEIGHT
		pole.radial_segments = 6
		pole.material = pole_material
		_poles = _multimesh(pole, false)
		add_child(_poles)
	for i in POOL:
		var light := OmniLight3D.new()
		light.light_color = COOL
		light.omni_range = RANGE
		## Increased attenuation 1.5→2.2: steeper falloff avoids blown-out bright core on the road.
		light.omni_attenuation = 2.2
		light.shadow_enabled = false
		# Not the merged chunk meshes (G-259, again since G-760): their light is baked in at build, and
		# a real light on a 250 m chunk mesh is evaluated for every pixel of it on the Mobile renderer.
		light.light_cull_mask = 0xFFFFF & ~ChunkBuilder.RENDER_LAYER
		light.light_energy = 0.0
		light.visible = false
		add_child(light)
		lights.append(light)
		_slot_fade.append(1.0)
		_slot_gain.append(1.0)


## The glow mesh: UV2.x says the part (0 halo, 1 pool, 2 streak; `street_glow.gdshader`).
func _glow_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	var h := HALO_SIZE / 2.0
	var white := Color.WHITE
	b.uv2 = Vector2(0.0, 0.0)
	for plane in 2:
		var a := Vector3(h, 0, 0) if plane == 0 else Vector3(0, 0, h)
		var i0 := b.vertex(-a + Vector3(0, -h, 0), Vector3.UP, Vector2(0, 1), white)
		var i1 := b.vertex(a + Vector3(0, -h, 0), Vector3.UP, Vector2(1, 1), white)
		var i2 := b.vertex(a + Vector3(0, h, 0), Vector3.UP, Vector2(1, 0), white)
		var i3 := b.vertex(-a + Vector3(0, h, 0), Vector3.UP, Vector2(0, 0), white)
		b.quad(i0, i1, i2, i3)
	var p := POOL_SIZE / 2.0
	# Above a 0.15 m footpath or kerb under the lamp (0.22 m at a 9 m head; additive, no depth write).
	var y := -GLOW_REF + 0.2
	b.uv2 = Vector2(1.0, 0.0)
	var j0 := b.vertex(Vector3(-p, y, -p), Vector3.UP, Vector2(0, 0), white)
	var j1 := b.vertex(Vector3(p, y, -p), Vector3.UP, Vector2(1, 0), white)
	var j2 := b.vertex(Vector3(p, y, p), Vector3.UP, Vector2(1, 1), white)
	var j3 := b.vertex(Vector3(-p, y, p), Vector3.UP, Vector2(0, 1), white)
	b.quad(j0, j1, j2, j3)
	# The wet streak (laid out in the vertex shader towards the camera; a little above the pool).
	b.uv2 = Vector2(2.0, 0.0)
	var k0 := b.vertex(Vector3(-1, y + 0.01, 0), Vector3.UP, Vector2(0, 0), white)
	var k1 := b.vertex(Vector3(1, y + 0.01, 0), Vector3.UP, Vector2(1, 0), white)
	var k2 := b.vertex(Vector3(1, y + 0.01, 1), Vector3.UP, Vector2(1, 1), white)
	var k3 := b.vertex(Vector3(-1, y + 0.01, 1), Vector3.UP, Vector2(0, 1), white)
	b.quad(k0, k1, k2, k3)
	var mesh := b.commit(_glow_material, true)
	# The streak moves in the vertex shader: keep the culling box round everything it can reach.
	mesh.custom_aabb = AABB(Vector3(-20, -GLOW_REF - 1.0, -20), Vector3(40, GLOW_REF + 3.0, 40))
	return mesh


func _multimesh(m: Mesh, coloured: bool, custom: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = coloured
	mm.use_custom_data = custom
	mm.mesh = m
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return node


## Head height of lamp i.
func _head(i: int) -> float:
	return lamps[i].y if lamps[i].y > 0.5 else head_height


## Scene height of the ground under lamp i.
func _ground(i: int) -> float:
	return grounds[i] if i < grounds.size() else 0.0


## Real light gain of lamp i.
func _gain(i: int) -> float:
	return gains[i] if i < gains.size() else 1.0


## Real light falloff of lamp i.
func _falloff(i: int) -> float:
	return falloffs[i] if i < falloffs.size() else ATTENUATION


## Scene position of lamp i's head.
func head_position(i: int) -> Vector3:
	return Vector3(lamps[i].x, _ground(i) + _head(i), lamps[i].z)


## Lamp i's instance of the glow mesh: at its head, the pool quad's height scaled to its ground.
func glow_transform(i: int) -> Transform3D:
	var h := _head(i)
	var wide := clampf(h / 9.0, 0.8, 2.6)
	return Transform3D(Basis.from_scale(Vector3(wide, h / GLOW_REF, wide)), head_position(i))


## Lamps (G-316): x and z the ground point, y the head's height above it (a point with y 0 uses
## `head_height`); `tints` colour each lamp's glow (cool white-blue, warmer on residential streets);
## `lamp_grounds` the ground's scene height under each (empty: 0): the head and its pool of light
## stand on it; `lamp_gains` each one's real light strength (empty: 1) and `lamp_falloffs` its
## attenuation (empty: ATTENUATION).
func set_lamps(points: PackedVector3Array, lamp_tints: PackedColorArray = PackedColorArray(), lamp_grounds: PackedFloat32Array = PackedFloat32Array(), lamp_gains: PackedFloat32Array = PackedFloat32Array(), lamp_falloffs: PackedFloat32Array = PackedFloat32Array()) -> void:
	falloffs = lamp_falloffs
	lamps = points
	tints = lamp_tints
	grounds = lamp_grounds
	gains = lamp_gains
	if _poles != null:
		_poles.multimesh.instance_count = points.size()
		for i in points.size():
			_poles.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(points[i].x, 0.0, points[i].z) + Vector3(0, HEAD_HEIGHT * 0.5, 0)))
	_fill_glow()
	_pick_timer = 0.0


## Open shop fronts for their tube-light pools (G-763): scene x, scene z, the wall's outward yaw
## (`atan2(n.x, n.y)`), the front's width. Replaces what was there.
func set_shops(fronts: PackedVector4Array) -> void:
	shops = fronts
	_fill_glow()


## A shop's pool: the shared pool quad (POOL_SIZE square, GLOW_REF under the instance) turned to
## the wall and stretched to the front, SHOP_OUT in front of it at SHOP_Y.
func shop_transform(i: int) -> Transform3D:
	var s := shops[i]
	var n := Vector2(sin(s.z), cos(s.z))
	var at := Vector2(s.x, s.y) + n * SHOP_OUT
	var basis := Basis(Vector3.UP, s.z) * Basis.from_scale(Vector3((s.w + SHOP_MARGIN) / POOL_SIZE, 1.0, SHOP_DEPTH / POOL_SIZE))
	return Transform3D(basis, Vector3(at.x, SHOP_Y + GLOW_REF - 0.2, at.y))


## Lamps first, then shops, in the one glow MultiMesh.
func _fill_glow() -> void:
	var mm := _glow.multimesh
	mm.instance_count = lamps.size() + shops.size()
	for i in lamps.size():
		mm.set_instance_transform(i, glow_transform(i))
		mm.set_instance_color(i, tints[i] if i < tints.size() else COOL)
		mm.set_instance_custom_data(i, Color(0, 0, 0, 0))
	for j in shops.size():
		var k := lamps.size() + j
		mm.set_instance_transform(k, shop_transform(j))
		mm.set_instance_color(k, SHOP_TINT)
		mm.set_instance_custom_data(k, Color(1, 0, 0, 0))


## night 0..1 from `Lighting`; the real lights follow the lamps nearest `camera_position`.
func step(dt: float, camera_position: Vector3, night_amount: float) -> void:
	night = night_amount
	var glow := clampf((night - 0.15) / 0.85, 0.0, 1.0)
	_glow.visible = glow > 0.01 and (not lamps.is_empty() or not shops.is_empty())
	_glow_material.set_shader_parameter(&"glow", GLOW_ALPHA * glow)
	_glow_material.set_shader_parameter(&"wet", wet)
	_glow_material.set_shader_parameter(&"shops", shop_open)
	_pick_timer -= dt
	if _pick_timer <= 0.0:
		_pick_timer = 0.25
		_pick(camera_position)
	for k in lights.size():
		var light := lights[k]
		var active := glow > 0.01 and light.has_meta(&"lamp") and k < pool
		light.visible = active
		if active:
			_slot_fade[k] = minf(1.0, _slot_fade[k] + maxf(dt, 0.0) * LIGHT_FADE_SPEED)
		else:
			_slot_fade[k] = 1.0
		light.light_energy = LIGHT_ENERGY * glow * _slot_fade[k] * _slot_gain[k]


func _pick(from: Vector3) -> void:
	# The nearest few by one scan (no sort of every lamp; G-257): keep active slots pinned to the
	# same lamp position so OmniLight3Ds never shuffle slots and new lamps fade in smoothly.
	var best: Array[int] = []
	var best_d := PackedFloat32Array()
	for i in lamps.size():
		var d := lamps[i].distance_squared_to(from)
		if best.size() == lights.size() and d >= best_d[best.size() - 1]:
			continue
		var at := best.size()
		while at > 0 and best_d[at - 1] > d:
			at -= 1
		best.insert(at, i)
		best_d.insert(at, d)
		if best.size() > lights.size():
			best.resize(lights.size())
			best_d.resize(lights.size())
	var slot_used := PackedByteArray()
	slot_used.resize(lights.size())
	var lamp_used := PackedByteArray()
	lamp_used.resize(best.size())
	for k in lights.size():
		var light := lights[k]
		if not light.has_meta(&"lamp"):
			continue
		var cur := Vector2(light.position.x, light.position.z)
		for j in best.size():
			if lamp_used[j] != 0:
				continue
			var li := best[j]
			if cur.distance_squared_to(Vector2(lamps[li].x, lamps[li].z)) < 0.04:
				light.position = head_position(li) - Vector3(0, 0.3, 0)
				light.set_meta(&"lamp", li)
				_slot_gain[k] = _gain(li)
				light.omni_attenuation = _falloff(li)
				slot_used[k] = 1
				lamp_used[j] = 1
				break
	var next_j := 0
	for k in lights.size():
		if slot_used[k] != 0:
			continue
		while next_j < best.size() and lamp_used[next_j] != 0:
			next_j += 1
		var light := lights[k]
		if next_j < best.size():
			var li := best[next_j]
			lamp_used[next_j] = 1
			var was_lit := light.visible
			light.position = head_position(li) - Vector3(0, 0.3, 0)
			light.light_color = tints[li] if li < tints.size() else COOL
			light.set_meta(&"lamp", li)
			_slot_gain[k] = _gain(li)
			light.omni_attenuation = _falloff(li)
			_slot_fade[k] = 0.0 if was_lit else 1.0
		elif light.has_meta(&"lamp"):
			light.remove_meta(&"lamp")
			_slot_fade[k] = 1.0


## The glow's material (the shader warm-up draws it once during loading).
func glow_material() -> ShaderMaterial:
	return _glow_material


## The glow's strength now (0 by day; tests).
func glow_level() -> float:
	return float(_glow_material.get_shader_parameter(&"glow"))


## Glow instances drawn (lamps and shops; tests).
func glow_instances() -> int:
	return _glow.multimesh.instance_count


## Real lights lit now (tests: the budget).
func lit_lights() -> int:
	var n := 0
	for light in lights:
		if light.visible:
			n += 1
	return n
