extends TestCase
## Low and Medium step physics at 30 Hz (G-1266): driving must feel the same as at the game's 60 Hz
## (owner: the auto must not be slow; coordinator: steering response, braking, top speed). The auto
## and a car are measured on the flat plane at 60 Hz and at 30 Hz with the same controls in game
## time: speed after 2 s and 6 s of full throttle, the distance to stop from 12 m/s, and the heading
## turned in 1.5 s of full lock at 8 m/s. 30 Hz must stay within 8 % (2 m for the stop) of 60 Hz.

const KINDS: Array[StringName] = [&"auto", &"car"]
const SHARE := 0.08


func _steps(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _measure(kind: StringName) -> Dictionary:
	var rig := await HandlingRig.create(tree, root, kind, 1.0)
	var out := {}
	for i in _steps(2.0):
		await rig.step(1.0, 0.0, 0.0)
	out["v2"] = rig.car.forward_speed()
	for i in _steps(4.0):
		await rig.step(1.0, 0.0, 0.0)
	out["v6"] = rig.car.forward_speed()
	# Stop from 12 m/s: coast down to it first (no throttle), then full brake.
	for i in _steps(10.0):
		if rig.car.forward_speed() <= 12.0:
			break
		await rig.step(0.0, 0.0, 0.3)
	var from := rig.car.global_position
	for i in _steps(10.0):
		if rig.car.forward_speed() <= 0.2:
			break
		await rig.step(0.0, 0.0, 1.0)
	out["stop"] = from.distance_to(rig.car.global_position)
	# Steering: up to 8 m/s, then full lock for 1.5 s holding the speed.
	for i in _steps(6.0):
		if rig.car.forward_speed() >= 8.0:
			break
		await rig.step(1.0, 0.0, 0.0)
	var yaw0 := rig.car.yaw()
	var turned := 0.0
	var last := yaw0
	for i in _steps(1.5):
		await rig.step(0.6 if rig.car.forward_speed() < 8.0 else 0.0, 1.0, 0.0)
		turned += wrapf(rig.car.yaw() - last, -PI, PI)
		last = rig.car.yaw()
	out["turn"] = absf(turned)
	rig.holder.queue_free()
	await tree.physics_frame
	return out


func test_driving_at_30hz_matches_60hz() -> bool:
	var was := Engine.physics_ticks_per_second
	var at60 := {}
	var at30 := {}
	Engine.physics_ticks_per_second = 60
	for k in KINDS:
		at60[k] = await _measure(k)
	Engine.physics_ticks_per_second = 30
	for k in KINDS:
		at30[k] = await _measure(k)
	Engine.physics_ticks_per_second = was
	for k in KINDS:
		var a: Dictionary = at60[k]
		var b: Dictionary = at30[k]
		print("[handling] %s 60 Hz %s | 30 Hz %s" % [k, a, b])
		for key: String in ["v2", "v6", "turn"]:
			var x := float(a[key])
			var y := float(b[key])
			check(absf(y - x) <= absf(x) * SHARE, "%s %s: 60 Hz %.2f, 30 Hz %.2f (%+.1f %%)" % [k, key, x, y, (y - x) / maxf(absf(x), 0.001) * 100.0])
		check(absf(float(b["stop"]) - float(a["stop"])) <= 2.0, "%s stop from 12 m/s: 60 Hz %.1f m, 30 Hz %.1f m" % [k, float(a["stop"]), float(b["stop"])])
	return true
