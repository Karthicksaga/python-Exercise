class_name ExplosionFx
extends Node3D
## What a vehicle's explosion looks like (decision G-1323, the owner's play test of 7 Dec 2026: "the
## car should blast and it should disappear"). Each blast is a bright flash (one sprite, not a
## full-screen overlay), a fireball of 3-6 sprites growing and rising, a shockwave ring on the
## ground, embers, debris chunks thrown on arcs that land and lie, a black smoke column that
## thins to a smoulder, and a scorch mark on the road; after `STAY` seconds the scorch, the
## debris and the smoke fade away in `FADE`. The vehicle itself is gone at the blast (G-1322).
##
## Cheap by construction (the phone gate: 30 FPS on Low on an Adreno 613):
## - **Three pooled multimeshes** (additive glow, alpha smoke and scorch, opaque debris) with
##   fixed instance counts, written from preallocated packed arrays: an explosion allocates
##   nothing; an idle pool is hidden (no draw call). At most three draw calls while any blast is
##   alive, whatever the count of blasts.
## - **Nothing is simulated per piece:** every sprite and chunk is a closed-form function of the
##   blast's age and a hash of its index (arcs solved for their landing), so the state is four
##   numbers a blast and the frame costs a few hundred multiply-adds.
## - **Counts by preset** (`FireBudget`: Low 3 fireball sprites, 4 smoke puffs, 6 chunks, 1 blast
##   at once, no embers; High 6, 12, 16, 3, embers). No light here: the one fire light is
##   `CrashEffects`' (none on Low).
## - **Reduced motion:** no flash and no ring (no strobing, nothing racing across the ground);
##   the fireball, smoke and debris stay plain. The sound is the wiring's.
## Positions are local to this node; the composition root puts it in `WorldOrigin.GROUP`.

const MAX_BLASTS := 3
const MAX_SPRITES := 6
const MAX_DEBRIS := 16
const MAX_PUFFS := 16
const EMBERS := 8
## Glow sprites a blast may use: fireball, flash, ring, embers.
const GLOW_PER := MAX_SPRITES + 2 + EMBERS
## Smoke sprites a blast may use: the column and the scorch.
const SMOKE_PER := MAX_PUFFS + 1
const GRAVITY := 9.8
## Seconds: the fireball, the flash, the ring, the embers, the thick smoke, the whole blast's stay
## (scorch, debris, smoulder) and its fade.
const FIREBALL_TIME := 1.4
const FLASH_TIME := 0.2
const RING_TIME := 0.55
const EMBER_TIME := 2.4
const PLUME_TIME := 7.0
const STAY := 30.0
const FADE := 3.0
## The ring's reach (the lethal radius and a bit: it reads as "this far is deadly").
const RING_REACH := 7.0
## One smoke puff's rise from birth to fade, seconds.
const PUFF_CYCLE := 4.2
## The scorch mark's size (metres across).
const SCORCH_SIZE := 5.6

enum Kind { FLAME, FIREBALL, FLASH, EMBER, RING }

var budget: FireBudget = FireBudget.new()
## No flash and no ring (the platform's reduced-motion flag by default; the wiring sets it).
var reduced_motion: bool = false

var _glow: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _debris: MultiMeshInstance3D
## One blast per slot: local centre, ground height, age (< 0: free), seed, tint, plain (no flash/ring).
var _at := PackedVector3Array()
var _ground := PackedFloat32Array()
var _age := PackedFloat32Array()
var _seed := PackedInt32Array()
var _tint := PackedColorArray()
var _plain := PackedByteArray()
var _started: int = 0
## Multimesh buffers (members: written in place each frame, uploaded in one call per pool).
var _glow_buf := PackedFloat32Array()
var _smoke_buf := PackedFloat32Array()
var _debris_buf := PackedFloat32Array()
var _shown: PackedInt32Array = [0, 0, 0]
var _warm_frames := 2


func _init() -> void:
	name = "ExplosionFx"
	_glow = _pool("Glow", _sprite_mesh(preload("res://src/vehicles/explosion/fire_glow.gdshader")), MAX_BLASTS * GLOW_PER, true)
	_smoke = _pool("Smoke", _sprite_mesh(preload("res://src/vehicles/explosion/smoke_sprite.gdshader")), MAX_BLASTS * SMOKE_PER, true)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE
	chunk.material = mat
	_debris = _pool("Debris", chunk, MAX_BLASTS * MAX_DEBRIS, false)
	_at.resize(MAX_BLASTS)
	_ground.resize(MAX_BLASTS)
	_age.resize(MAX_BLASTS)
	_seed.resize(MAX_BLASTS)
	_tint.resize(MAX_BLASTS)
	_plain.resize(MAX_BLASTS)
	for b in MAX_BLASTS:
		_age[b] = -1.0
	_glow_buf.resize(MAX_BLASTS * GLOW_PER * 20)
	_smoke_buf.resize(MAX_BLASTS * SMOKE_PER * 20)
	_debris_buf.resize(MAX_BLASTS * MAX_DEBRIS * 16)


func _pool(pool_name: String, mesh: Mesh, count: int, custom: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = pool_name
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 100, 400))
	node.visible = false
	add_child(node)
	return node


static func _sprite_mesh(shader: Shader) -> Mesh:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	return quad


func _ready() -> void:
	# Warm the three materials (Compatibility compiles on the first draw: a hitch at the first blast
	# otherwise): one tiny piece each, far below the ground, for the first two frames.
	for node: MultiMeshInstance3D in [_glow, _smoke, _debris]:
		var mm := node.multimesh
		mm.visible_instance_count = 1
		mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.01), Vector3(0, -40, 0)))
		mm.set_instance_color(0, Color(0, 0, 0, 0))
		if mm.use_custom_data:
			mm.set_instance_custom_data(0, Color(1, 0, 0, 0))
		node.visible = true


func apply_budget(b: FireBudget) -> void:
	budget = b


## A blast at `point` (scene space) on ground at scene height `ground_y`, its debris partly
## `tint` (the vehicle's paint). A newer blast takes the oldest's place when `budget.blasts` are
## alive. Returns the slot.
func explode(point: Vector3, ground_y: float, tint: Color = Color(0.3, 0.3, 0.32), strength: float = 1.0) -> int:
	var slot := -1
	var oldest := -1.0
	var limit := clampi(budget.blasts, 1, MAX_BLASTS)
	for b in limit:
		if _age[b] < 0.0:
			slot = b
			break
		if _age[b] > oldest:
			oldest = _age[b]
			slot = b
	var at := to_local(point)
	_at[slot] = at
	_ground[slot] = to_local(Vector3(point.x, ground_y, point.z)).y
	_age[slot] = 0.0
	_started += 1
	_seed[slot] = _started * 977 + int(absf(point.x) * 13.0) % 1000
	_tint[slot] = tint
	_plain[slot] = 1 if reduced_motion else 0
	return slot


## Blasts alive now (fireball, smoke, scorch or debris still showing).
func active() -> int:
	var n := 0
	for b in MAX_BLASTS:
		if _age[b] >= 0.0:
			n += 1
	return n


## Sprites drawn now: 0 glow (fireball, flash, ring, embers), 1 smoke (column and scorch), 2 debris.
func drawn(pool: int) -> int:
	return _shown[pool]


## The three pool nodes (budget tests count draws and instances).
func pools() -> Array[MultiMeshInstance3D]:
	return [_glow, _smoke, _debris]


func _process(dt: float) -> void:
	step(dt)


## Advance every blast by `dt` seconds (the frame; tests call it in game time).
func step(dt: float) -> void:
	if _warm_frames > 0:
		_warm_frames -= 1
		if _warm_frames == 0:
			for node: MultiMeshInstance3D in [_glow, _smoke, _debris]:
				node.multimesh.visible_instance_count = 0
				node.visible = false
		return
	var g := 0
	var s := 0
	var d := 0
	for b in MAX_BLASTS:
		if _age[b] < 0.0:
			continue
		_age[b] += dt
		if _age[b] >= STAY + FADE:
			_age[b] = -1.0
			continue
		g = _glow_of(b, g)
		s = _smoke_of(b, s)
		d = _debris_of(b, d)
	_upload(_glow, _glow_buf, g, 0)
	_upload(_smoke, _smoke_buf, s, 1)
	_upload(_debris, _debris_buf, d, 2)


func _upload(node: MultiMeshInstance3D, buf: PackedFloat32Array, count: int, pool: int) -> void:
	var mm := node.multimesh
	if count > 0:
		RenderingServer.multimesh_set_buffer(mm.get_rid(), buf)
	elif _shown[pool] == 0:
		return
	mm.visible_instance_count = count
	node.visible = count > 0
	_shown[pool] = count


## A number 0..1 from the blast's seed, a piece and a salt (deterministic, no state).
static func _h(seed: int, i: int, salt: int) -> float:
	var x := sin(float(seed) * 0.0131 + float(i) * 12.9898 + float(salt) * 78.233) * 43758.5453
	return x - floorf(x)


## The life left as a factor 1..0 over the final fade.
func _fade_k(b: int) -> float:
	return clampf((STAY + FADE - _age[b]) / FADE, 0.0, 1.0)


func _glow_of(b: int, start: int) -> int:
	var n := start
	var age := _age[b]
	var at := _at[b]
	var seed := _seed[b]
	var plain := _plain[b] == 1
	if not plain and age < FLASH_TIME:
		var k := 1.0 - age / FLASH_TIME
		var size := lerpf(6.5, 9.0, age / FLASH_TIME)
		n = _write_glow(n, Basis.IDENTITY.scaled(Vector3(size, size, size)), at + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.72, k * k), Kind.FLASH)
	if age < FIREBALL_TIME * 1.3:
		for i in clampi(budget.blast_sprites, 3, MAX_SPRITES):
			var life := FIREBALL_TIME * (0.75 + 0.5 * _h(seed, i, 6))
			var t := age / life
			if t >= 1.0:
				continue
			var e := 1.0 - exp(-age * 5.0)
			var dir := Vector3(_h(seed, i, 1) * 2.0 - 1.0, 0.35 + 0.8 * _h(seed, i, 2), _h(seed, i, 3) * 2.0 - 1.0).normalized()
			var offset := dir * (0.4 + 1.7 * _h(seed, i, 4)) * e + Vector3(0, 0.8 + age * 1.6, 0)
			var size := (1.7 + 1.5 * _h(seed, i, 5)) * (0.35 + 0.65 * e) * (1.0 + 0.35 * age)
			var c: Color
			if t < 0.18:
				c = Color(1.0, 0.92, 0.7)
			elif t < 0.55:
				c = Color(1.0, 0.92, 0.7).lerp(Color(1.0, 0.5, 0.1), (t - 0.18) / 0.37)
			else:
				c = Color(1.0, 0.5, 0.1).lerp(Color(0.55, 0.1, 0.03), (t - 0.55) / 0.45)
			c.a = 0.95 * (1.0 - smoothstep(0.55, 1.0, t))
			n = _write_glow(n, Basis.IDENTITY.scaled(Vector3(size, size, size)), at + offset, c, Kind.FIREBALL)
	if not plain and age < RING_TIME:
		var t := age / RING_TIME
		var r := lerpf(1.0, RING_REACH, 1.0 - (1.0 - t) * (1.0 - t))
		var flat := Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(r * 2.0, r * 2.0, 1.0))
		n = _write_glow(n, flat, Vector3(at.x, _ground[b] + 0.08, at.z), Color(1.0, 0.72, 0.42, 0.75 * (1.0 - t)), Kind.RING)
	if budget.embers and age < EMBER_TIME:
		for i in EMBERS:
			var life := EMBER_TIME * (0.55 + 0.45 * _h(seed, i, 11))
			var t := age / life
			if t >= 1.0:
				continue
			var v := Vector3(_h(seed, i, 12) * 2.0 - 1.0, 0.0, _h(seed, i, 13) * 2.0 - 1.0) * (2.0 + 3.0 * _h(seed, i, 14))
			# Thrown out and up, slowed by the air, drifting up on the heat.
			var out := v * (1.0 - exp(-age * 1.5)) / 1.5
			var p := at + Vector3(out.x, 0.8 + age * (2.5 + 2.0 * _h(seed, i, 15)) - 0.6 * age * age, out.z)
			var c := Color(1.0, lerpf(0.75, 0.25, t), 0.1, 1.0 - t)
			n = _write_glow(n, Basis.IDENTITY.scaled(Vector3.ONE * 0.16), p, c, Kind.EMBER)
	return n


func _smoke_of(b: int, start: int) -> int:
	var n := start
	var age := _age[b]
	var at := _at[b]
	var seed := _seed[b]
	var fade := _fade_k(b)
	# The scorch on the road: darkening in over the first half second.
	var scorch := Basis(Vector3.UP, _h(seed, 0, 21) * TAU) * Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(SCORCH_SIZE, SCORCH_SIZE * 0.8, 1.0))
	n = _write_smoke(n, scorch, Vector3(at.x, _ground[b] + 0.04, at.z), Color(0.035, 0.03, 0.028, 0.9 * clampf(age / 0.5, 0.0, 1.0) * fade), 1)
	# The column: puffs born in turn, each rising and growing for a cycle, then born again; thick
	# and black for the plume, then a thin grey smoulder to the end.
	var puffs := clampi(budget.fire_smoke, 2, MAX_PUFFS)
	var thick := 1.0 - smoothstep(PLUME_TIME * 0.5, PLUME_TIME, age)
	for i in puffs:
		var local := age - 0.12 - float(i) * PUFF_CYCLE / float(puffs)
		if local < 0.0:
			continue
		var phase := fmod(local, PUFF_CYCLE) / PUFF_CYCLE
		var lane := Vector3(_h(seed, i, 31) * 2.0 - 1.0, 0.0, _h(seed, i, 32) * 2.0 - 1.0) * 0.7
		var rise := phase * PUFF_CYCLE * lerpf(1.3, 2.4, thick)
		var p := at + lane * (0.4 + phase) + Vector3(phase * 1.2, 0.9 + rise, 0.0)
		var size := lerpf(1.1, lerpf(2.6, 4.2, thick), phase)
		var dark := lerpf(0.2, 0.045, thick)
		var alpha := sin(phase * PI) * lerpf(0.42, 0.9, thick) * fade
		n = _write_smoke(n, Basis.IDENTITY.scaled(Vector3(size, size, size)), p, Color(dark, dark, dark * 1.05, alpha), 0)
	return n


func _debris_of(b: int, start: int) -> int:
	var n := start
	var age := _age[b]
	var at := _at[b]
	var seed := _seed[b]
	var ground := _ground[b]
	var shrink := _fade_k(b)
	for i in clampi(budget.debris, 0, MAX_DEBRIS):
		var a := _h(seed, i, 41) * TAU
		# Thrown 3-8 m, a few higher pieces up to about 4 m (a car's panels and glass, not shrapnel).
		var out := lerpf(1.5, 4.5, _h(seed, i, 42))
		var up := lerpf(3.0, 8.0, _h(seed, i, 43))
		var size := Vector3(lerpf(0.2, 0.55, _h(seed, i, 44)), lerpf(0.06, 0.16, _h(seed, i, 45)), lerpf(0.18, 0.45, _h(seed, i, 46)))
		var p0 := at + Vector3(cos(a) * 0.6, 0.5, sin(a) * 0.6)
		var floor_y := ground + size.y * 0.5
		var t_land := (up + sqrt(up * up + 2.0 * GRAVITY * maxf(0.0, p0.y - floor_y))) / GRAVITY
		var t := minf(age, t_land)
		var p := p0 + Vector3(cos(a) * out * t, up * t - 0.5 * GRAVITY * t * t, sin(a) * out * t)
		var basis: Basis
		if age < t_land:
			var spin := age * lerpf(6.0, 14.0, _h(seed, i, 47))
			basis = Basis(Vector3(_h(seed, i, 48), 1.0, _h(seed, i, 49)).normalized(), spin)
		else:
			p.y = floor_y
			basis = Basis(Vector3.UP, a + float(i))
		var c := Color(0.07, 0.065, 0.06)
		if i % 3 == 0:
			c = _tint[b].darkened(0.45)
		n = _write_debris(n, basis * Basis.from_scale(size * maxf(shrink, 0.001)), p, c, -1)
	return n


## Writers of one instance at index `n` (transform, colour; the sprite kind as custom data). One
## per pool on purpose: a packed array passed as an argument is copied on its first write, so each
## writes its own member buffer in place.
func _write_glow(n: int, basis: Basis, origin: Vector3, c: Color, kind: int) -> int:
	var o := n * 20
	_glow_buf[o] = basis.x.x
	_glow_buf[o + 1] = basis.y.x
	_glow_buf[o + 2] = basis.z.x
	_glow_buf[o + 3] = origin.x
	_glow_buf[o + 4] = basis.x.y
	_glow_buf[o + 5] = basis.y.y
	_glow_buf[o + 6] = basis.z.y
	_glow_buf[o + 7] = origin.y
	_glow_buf[o + 8] = basis.x.z
	_glow_buf[o + 9] = basis.y.z
	_glow_buf[o + 10] = basis.z.z
	_glow_buf[o + 11] = origin.z
	_glow_buf[o + 12] = c.r
	_glow_buf[o + 13] = c.g
	_glow_buf[o + 14] = c.b
	_glow_buf[o + 15] = c.a
	_glow_buf[o + 16] = float(kind)
	return n + 1


func _write_smoke(n: int, basis: Basis, origin: Vector3, c: Color, kind: int) -> int:
	var o := n * 20
	_smoke_buf[o] = basis.x.x
	_smoke_buf[o + 1] = basis.y.x
	_smoke_buf[o + 2] = basis.z.x
	_smoke_buf[o + 3] = origin.x
	_smoke_buf[o + 4] = basis.x.y
	_smoke_buf[o + 5] = basis.y.y
	_smoke_buf[o + 6] = basis.z.y
	_smoke_buf[o + 7] = origin.y
	_smoke_buf[o + 8] = basis.x.z
	_smoke_buf[o + 9] = basis.y.z
	_smoke_buf[o + 10] = basis.z.z
	_smoke_buf[o + 11] = origin.z
	_smoke_buf[o + 12] = c.r
	_smoke_buf[o + 13] = c.g
	_smoke_buf[o + 14] = c.b
	_smoke_buf[o + 15] = c.a
	_smoke_buf[o + 16] = float(kind)
	return n + 1


func _write_debris(n: int, basis: Basis, origin: Vector3, c: Color, _kind: int) -> int:
	var o := n * 16
	_debris_buf[o] = basis.x.x
	_debris_buf[o + 1] = basis.y.x
	_debris_buf[o + 2] = basis.z.x
	_debris_buf[o + 3] = origin.x
	_debris_buf[o + 4] = basis.x.y
	_debris_buf[o + 5] = basis.y.y
	_debris_buf[o + 6] = basis.z.y
	_debris_buf[o + 7] = origin.y
	_debris_buf[o + 8] = basis.x.z
	_debris_buf[o + 9] = basis.y.z
	_debris_buf[o + 10] = basis.z.z
	_debris_buf[o + 11] = origin.z
	_debris_buf[o + 12] = c.r
	_debris_buf[o + 13] = c.g
	_debris_buf[o + 14] = c.b
	_debris_buf[o + 15] = c.a
	return n + 1
