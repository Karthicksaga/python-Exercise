class_name PropSounds
extends RefCounted
## What each street prop sounds like when it meets someone (decision G-1600): a frying pan's ringing
## bong, a ladle's clink, a tiffin carrier's clank and rattle, a chappal's slap, an umbrella's
## thwap, a racket's twang, a plastic stool's hollow knock (and its crack when it breaks), a banana
## stem's soft wet thud, a broom's swish. Synthesised in memory like the body thud of G-1303 and
## the stingers of G-1171 (no files, nothing to licence): struck metal as a few inharmonic partials
## that ring down, soft things as filtered noise. Played over the recorded body blow
## (`Sound.melee_impact`), so a prop hit is the prop's sound and the body's. Stand-ins until
## recordings are chosen (the owner prefers real recordings, G-883); nobody has listened yet.
## Pure: `samples` renders, `stream` caches; the wiring plays them.

const RATE := Synth.RATE
## The materials (`FightProps.TABLE` "sound") plus the break crack.
const MATERIALS: Array[String] = ["bong", "clink", "clank", "slap", "thwap", "twang", "plastic", "thud", "swish", "crack", "splash", "boing"]

static var _streams: Dictionary[String, AudioStreamWAV] = {}
## Samples rendered ahead on a worker thread (`warm`), swapped in whole when done.
static var _warmed: Dictionary = {}


## Renders every material (call on a worker thread while loading: tens of milliseconds of maths in
## all, which would be a hitch at the first blow on a phone).
static func warm() -> void:
	var done := {}
	for m in MATERIALS:
		done[m] = samples(m)
	_warmed = done


## The stream for `material` (rendered once, about 10 to 40 KB; from `warm` when it has run).
static func stream(material: String) -> AudioStreamWAV:
	if not _streams.has(material):
		var ready: Dictionary = _warmed
		var data: PackedFloat32Array = ready[material] if ready.has(material) else samples(material)
		_streams[material] = Synth.to_stream(data, false)
	return _streams[material]


## Seconds each material lasts.
static func length(material: String) -> float:
	match material:
		"bong":
			return 0.9
		"clink":
			return 0.32
		"clank":
			return 0.4
		"twang":
			return 0.35
		"swish":
			return 0.24
		"crack":
			return 0.2
		"splash":
			return 0.28
		"boing":
			return 0.36
	return 0.16


## The samples of `material` in [-0.9, 0.9], silent at both ends (no click).
static func samples(material: String) -> PackedFloat32Array:
	var n := int(RATE * length(material))
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4409 + MATERIALS.find(material) * 7919
	match material:
		"bong":
			_modes(out, 410.0, [1.0, 2.32, 4.25, 6.63], [0.9, 0.5, 0.3, 0.18], [3.2, 5.0, 8.0, 12.0])
			_noise(out, rng, "bandpass", 2500.0, 1.2, 0.5, 90.0)
		"clink":
			_modes(out, 1650.0, [1.0, 2.76, 5.4], [0.7, 0.35, 0.2], [11.0, 18.0, 30.0])
			_noise(out, rng, "highpass", 3000.0, 0.8, 0.25, 160.0)
		"clank":
			_modes(out, 880.0, [1.0, 1.9, 3.1, 4.7], [0.6, 0.45, 0.3, 0.2], [9.0, 12.0, 16.0, 22.0])
			# The tiers rattle in the frame a moment after.
			for at: float in [0.035, 0.075, 0.12]:
				_burst(out, rng, at, 0.03, "bandpass", 2200.0, 0.35)
		"slap":
			_noise(out, rng, "bandpass", 1700.0, 0.9, 1.0, 55.0)
			_tone(out, 160.0, 0.5, 40.0)
		"thwap":
			_noise(out, rng, "lowpass", 1300.0, 0.9, 0.9, 40.0)
			_tone(out, 190.0, 0.45, 30.0)
		"twang":
			_modes(out, 520.0, [1.0, 2.01, 3.02], [0.55, 0.25, 0.12], [8.0, 11.0, 15.0])
			_noise(out, rng, "bandpass", 1500.0, 1.0, 0.4, 70.0)
		"plastic":
			_noise(out, rng, "bandpass", 700.0, 2.5, 1.0, 45.0)
			_tone(out, 340.0, 0.5, 35.0)
		"thud":
			_tone(out, 105.0, 0.9, 22.0)
			_noise(out, rng, "lowpass", 600.0, 0.9, 0.6, 30.0)
		"swish":
			_swish(out, rng)
		"crack":
			for at: float in [0.0, 0.025, 0.06]:
				_burst(out, rng, at, 0.04, "highpass", 1800.0, 0.8)
			_noise(out, rng, "bandpass", 900.0, 1.5, 0.5, 25.0)
		"splash":
			_noise(out, rng, "lowpass", 1600.0, 0.8, 1.0, 28.0)
			for at: float in [0.04, 0.09, 0.15]:
				_burst(out, rng, at, 0.045, "bandpass", 1100.0, 0.45)
			_tone(out, 140.0, 0.45, 32.0)
		"boing":
			_modes(out, 230.0, [1.0, 1.52, 2.38], [0.85, 0.4, 0.2], [7.0, 9.0, 13.0])
			_noise(out, rng, "bandpass", 650.0, 2.2, 0.55, 40.0)
	_finish(out)
	return out


## Struck metal: partials at `f0` times `ratios`, each ringing down at its own rate (per second).
static func _modes(out: PackedFloat32Array, f0: float, ratios: Array, gains: Array, decays: Array) -> void:
	for k in ratios.size():
		var hz := f0 * float(ratios[k])
		var g := float(gains[k])
		var d := float(decays[k])
		for i in out.size():
			var t := float(i) / RATE
			out[i] += sin(TAU * hz * t) * g * exp(-t * d)


## A low knock: a sine falling a little in pitch, dying at `decay` per second.
static func _tone(out: PackedFloat32Array, hz: float, gain: float, decay: float) -> void:
	var phase := 0.0
	for i in out.size():
		var t := float(i) / RATE
		phase += TAU * hz * (1.0 - minf(0.35, t * 2.0)) / RATE
		out[i] += sin(phase) * gain * exp(-t * decay)


## Filtered noise from the start, dying at `decay` per second.
static func _noise(out: PackedFloat32Array, rng: RandomNumberGenerator, type: String, hz: float, q: float, gain: float, decay: float) -> void:
	var f := Synth.Biquad.new(type, hz, q)
	for i in out.size():
		var t := float(i) / RATE
		out[i] += f.run(rng.randf_range(-1.0, 1.0)) * gain * exp(-t * decay)


## A short filtered noise burst at `at` seconds lasting `seconds`.
static func _burst(out: PackedFloat32Array, rng: RandomNumberGenerator, at: float, seconds: float, type: String, hz: float, gain: float) -> void:
	var f := Synth.Biquad.new(type, hz, 1.0)
	var start := int(at * RATE)
	var n := int(seconds * RATE)
	for j in n:
		var i := start + j
		if i >= out.size():
			break
		var k := float(j) / float(n)
		out[i] += f.run(rng.randf_range(-1.0, 1.0)) * gain * sin(PI * k)


## The broom: a band of noise sweeping down through the swing, then the bristles' crackle.
static func _swish(out: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var f := Synth.Biquad.new("bandpass", 3000.0, 1.4)
	var n := out.size()
	for i in n:
		var k := float(i) / float(n)
		if i % 64 == 0:
			f.set_params("bandpass", lerpf(3200.0, 1100.0, k), 1.4)
		out[i] += f.run(rng.randf_range(-1.0, 1.0)) * sin(PI * minf(1.0, k * 1.15)) * 0.9
		if rng.randf() < 0.004:
			out[i] += rng.randf_range(-0.5, 0.5)


## A 2 ms fade in and a 10 ms fade out, and never above 0.9 of full scale.
static func _finish(out: PackedFloat32Array) -> void:
	var n := out.size()
	var fade_in := int(RATE * 0.002)
	var fade_out := int(RATE * 0.01)
	for i in mini(fade_in, n):
		out[i] *= float(i) / float(fade_in)
	for i in mini(fade_out, n):
		out[n - 1 - i] *= float(i) / float(fade_out)
	var peak := 0.0
	for x: float in out:
		peak = maxf(peak, absf(x))
	if peak > 0.9:
		for i in n:
			out[i] *= 0.9 / peak
