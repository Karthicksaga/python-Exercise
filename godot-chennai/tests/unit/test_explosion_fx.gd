extends TestCase
## The blast's and the fire's drawing budget per preset (G-1323, G-1324; the phone gate: 30 FPS on
## Low on an Adreno 613): fixed pools that never grow, at most three draw calls for any number of
## blasts, the preset's sprite and chunk counts, nothing drawn when idle, reduced motion without
## the flash and the ring, the fire's one light (none on Low), one fire drawn on Low.

const STEP := 1.0 / 60.0


func _fx(b: FireBudget) -> ExplosionFx:
	var fx := ExplosionFx.new()
	root.add_child(fx)
	fx.set_process(false)
	fx.apply_budget(b)
	fx.step(STEP)
	fx.step(STEP)
	return fx


static func _budget(preset: int) -> FireBudget:
	return FireBudget.from_values(QualitySettings.values(preset))


func _visible_pools(fx: ExplosionFx) -> int:
	var n := 0
	for p in fx.pools():
		if p.visible:
			n += 1
	return n


func test_three_fixed_pools_and_nothing_drawn_when_idle() -> bool:
	var fx := _fx(_budget(QualitySettings.HIGH))
	assert_eq(fx.get_child_count(), 3, "three nodes: glow, smoke, debris (no light, no particles)")
	assert_eq(_visible_pools(fx), 0, "idle: no draw call")
	var counts: Array[int] = []
	for p in fx.pools():
		counts.append(p.multimesh.instance_count)
	for k in 6:
		fx.explode(Vector3(k * 3.0, 0.5, 0.0), 0.0)
		fx.step(STEP)
	assert_eq(fx.active(), ExplosionFx.MAX_BLASTS, "at most the pool's blasts")
	assert_true(_visible_pools(fx) <= 3, "at most three draw calls for any number of blasts")
	for i in fx.pools().size():
		assert_eq(fx.pools()[i].multimesh.instance_count, counts[i], "pool %d never grows" % i)
	for i in ceili((ExplosionFx.STAY + ExplosionFx.FADE + 0.5) * 60.0):
		fx.step(STEP)
	assert_eq(fx.active(), 0, "every blast is over after its stay and fade")
	assert_eq(_visible_pools(fx), 0, "hidden again")
	fx.free()
	return true


func test_each_preset_draws_its_own_counts() -> bool:
	for preset in 3:
		var b := _budget(preset)
		var fx := _fx(b)
		fx.explode(Vector3(0, 0.5, 0), 0.0)
		fx.step(0.05)
		var embers := ExplosionFx.EMBERS if b.embers else 0
		# The first frames: the flash, every fireball sprite, the ring, the embers.
		assert_eq(fx.drawn(0), 1 + b.blast_sprites + 1 + embers, "%s: flash, %d fireball sprites, ring, %d embers" % [QualitySettings.NAMES[preset], b.blast_sprites, embers])
		assert_eq(fx.drawn(2), b.debris, "%s: %d debris chunks" % [QualitySettings.NAMES[preset], b.debris])
		for i in 60 * 6:
			fx.step(STEP)
		assert_eq(fx.drawn(1), 1 + b.fire_smoke, "%s: the scorch and %d smoke puffs" % [QualitySettings.NAMES[preset], b.fire_smoke])
		assert_eq(fx.drawn(0), 0, "%s: the fireball is over in seconds" % QualitySettings.NAMES[preset])
		assert_eq(fx.drawn(2), b.debris, "%s: the debris lies there" % QualitySettings.NAMES[preset])
		for k in 4:
			fx.explode(Vector3(k * 4.0, 0.5, 0.0), 0.0)
		assert_eq(fx.active(), b.blasts, "%s: at most %d blasts at once" % [QualitySettings.NAMES[preset], b.blasts])
		fx.free()
	var low := _budget(QualitySettings.LOW)
	assert_true(1 + low.blast_sprites + 1 <= 5 and low.debris <= 6 and low.fire_smoke <= 4, "Low: 1 fireball (3 sprites + flash + ring), 6 debris, 4 puffs")
	return true


func test_reduced_motion_has_no_flash_and_no_ring() -> bool:
	var b := _budget(QualitySettings.LOW)
	var fx := _fx(b)
	fx.reduced_motion = true
	fx.explode(Vector3(0, 0.5, 0), 0.0)
	fx.step(0.05)
	assert_eq(fx.drawn(0), b.blast_sprites, "only the plain fireball")
	assert_eq(fx.drawn(2), b.debris, "the debris stays")
	fx.free()
	return true


func test_the_fire_draws_one_fire_and_no_light_on_low() -> bool:
	var e := CrashEffects.new()
	root.add_child(e)
	e.set_process(false)
	e.apply_budget(_budget(QualitySettings.LOW))
	e.step(STEP)
	e.step(STEP)
	var lights := 0
	for c in e.get_children():
		if c is OmniLight3D:
			lights += 1
	assert_eq(lights, 1, "one light node at most")
	var a := Node3D.new()
	var b := Node3D.new()
	root.add_child(a)
	root.add_child(b)
	b.position = Vector3(10, 0, 0)
	e.ignite(a, Vector3(0, 0.5, -1), 5.0)
	e.ignite(b, Vector3(0, 0.5, -1), 6.0)
	for i in 30:
		e.step(STEP)
	assert_eq(e.burning(), 1, "Low draws one fire")
	assert_true(e.alive(CrashEffects.Pool.FIRE) > 0, "and its flames")
	for c in e.get_children():
		if c is OmniLight3D:
			assert_false((c as OmniLight3D).visible, "no fire light on Low")
	var puffs := e.alive(CrashEffects.Pool.PUFF)
	assert_true(puffs <= 4 + 1, "about four smoke puffs (%d)" % puffs)
	e.apply_budget(_budget(QualitySettings.HIGH))
	e.ignite(a, Vector3(0, 0.5, -1), 6.0)
	for i in 10:
		e.step(STEP)
	assert_eq(e.burning(), 2, "High draws both")
	var lit := false
	for c in e.get_children():
		if c is OmniLight3D and (c as OmniLight3D).visible:
			lit = true
	assert_true(lit, "with its flicker light")
	a.free()
	b.free()
	e.free()
	return true


func test_the_fire_grows_as_it_burns_down() -> bool:
	var e := CrashEffects.new()
	root.add_child(e)
	e.set_process(false)
	e.step(STEP)
	e.step(STEP)
	var car := Node3D.new()
	root.add_child(car)
	e.ignite(car, Vector3(0, 0.5, -1), 10.0)
	for i in 30:
		e.step(STEP)
	var early := e.flame_size()
	for i in 60 * 8:
		e.step(STEP)
	var late := e.flame_size()
	assert_true(late > early * 1.4, "bigger flames near the end (%.2f -> %.2f)" % [early, late])
	car.free()
	e.free()
	return true
