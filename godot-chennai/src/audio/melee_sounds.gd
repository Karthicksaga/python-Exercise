class_name MeleeSounds
extends RefCounted
## The sound of a blow meeting a body (decision G-1303): the recorded punch or kick (`cue.punch`, a
## CC0 recording; `cue.kick`, synthesised) played at a pitch and loudness that follow the blow's
## weight with a small random spread, so no two jabs sound the same and a hook sounds heavier than
## a jab; under the heavy ones a short low body thud synthesised in memory (no new files: G-81's
## recipes, like the respawn stingers of G-1171). Pure: `plan` decides, `Sound.melee_impact` plays.

## Seeds of the body-thud variations (each rendered once, on first use, about 4 KB).
const THUD_VARIANTS := 4
## The thud joins from this weight (a cross and up), louder with weight.
const THUD_FROM := 0.4
const RATE := 22050

static var _thuds: Array[AudioStreamWAV] = []


## How a blow of `weight` 0 (a light jab) … 1 (a finisher) sounds, given two rolls in [0, 1):
## {pitch, gain, thud (-1 none, else the variation), thud_gain, thud_pitch}. Heavier blows are lower
## and louder; the spread keeps repeats apart.
static func plan(weight: float, roll: float, roll2: float) -> Dictionary:
	var w := clampf(weight, 0.0, 1.0)
	var pitch := lerpf(1.08, 0.86, w) + (roll - 0.5) * 0.1
	var gain := lerpf(0.72, 1.0, w)
	var thud := -1
	var thud_gain := 0.0
	if w >= THUD_FROM:
		thud = clampi(int(roll2 * THUD_VARIANTS), 0, THUD_VARIANTS - 1)
		thud_gain = lerpf(0.45, 0.9, (w - THUD_FROM) / (1.0 - THUD_FROM))
	return {"pitch": pitch, "gain": gain, "thud": thud, "thud_gain": thud_gain, "thud_pitch": lerpf(1.05, 0.9, w) + (roll2 - 0.5) * 0.06}


## A low, short body thud (variation `seed`): a falling sine 95 to 48 Hz under a burst of low-passed
## noise, 0.16 s, no click at either end.
static func thud_samples(seed: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + seed * 104729
	var n := int(RATE * 0.16)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := Synth.Biquad.new("lowpass", 380.0 + seed * 45.0, 0.9)
	var phase := 0.0
	var start_hz := 95.0 + seed * 6.0
	for i in n:
		var t := float(i) / RATE
		var k := t / 0.16
		var hz := lerpf(start_hz, 48.0, minf(1.0, k * 1.6))
		phase += TAU * hz / RATE
		var body := sin(phase) * exp(-t * 26.0)
		var grit := lp.run(rng.randf_range(-1.0, 1.0)) * exp(-t * 60.0)
		var attack := minf(1.0, t / 0.002)
		out[i] = (body * 0.8 + grit * 0.5) * attack
	# Never louder than 0.9 of full scale (the 16-bit stream would clip).
	var peak := 0.0
	for x: float in out:
		peak = maxf(peak, absf(x))
	if peak > 0.9:
		for i in n:
			out[i] *= 0.9 / peak
	return out


## The thud stream for variation `i`, rendered once.
static func thud(i: int) -> AudioStreamWAV:
	if _thuds.is_empty():
		for v in THUD_VARIANTS:
			_thuds.append(Synth.to_stream(thud_samples(v), false))
	return _thuds[clampi(i, 0, THUD_VARIANTS - 1)]
