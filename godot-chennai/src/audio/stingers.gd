class_name Stingers
extends RefCounted
## The respawn flow's short stingers (owner, 6 Dec 2026: a GTA-like knock-out and arrest), made
## with the `Synth` oscillators and filters from the recipes of the approved UI prototype's Web
## Audio `snd()` (Play.dc.html): `tone(f0, f1, seconds, wave, gain, delay)` slides the pitch
## exponentially from f0 to f1 while the level falls exponentially to -80 dB, and
## `noise(seconds, gain, delay, cutoff)` is white noise through a low-pass with the same fall.
##
## - **busted**: an impact thud, a two-tone siren four times, two handcuff clicks (1.62 s).
## - **knocked**: a low thump and a noise hit, a falling wail, two heartbeats, the second fainter
##   (2.29 s; the prototype plays both beats at one level, "fading" is ours).
## - **wake**: three monitor beeps, then a rising three-note chime (2.60 s).
## - **walkout**: a gate clank and a door (0.40 s), then two footsteps (Synth.footstep, 1.0 s).
## - **star**: two rising blips, the wanted level going up (0.21 s).
##
## No asset files: rendered in memory once (`warm()` on a worker thread at boot, G-1171), kept as
## `AudioStreamWAV`s, played by `Sound.stinger(id)` on the World bus so the Sound switch and the
## Effects slider (G-1205) apply. Pure data, safe off the main thread.

const RATE := Synth.RATE
const IDS: PackedStringArray = ["busted", "knocked", "wake", "walkout", "star"]
## Where each recipe's last sound ends, seconds (the test holds the renders to these).
const LENGTHS := {"busted": 1.62, "knocked": 2.29, "wake": 2.6, "walkout": 1.0, "star": 0.21}
## Release after the last note (the prototype stops each oscillator 30 ms after its ramp).
const TAIL := 0.03
## Loudest sample after mixing (head room under the Master limiter).
const PEAK := 0.85

static var _mutex: Mutex = Mutex.new()
static var _streams: Dictionary[String, AudioStreamWAV] = {}
static var _task: int = -1


## The float samples of stinger `id` (empty for an unknown id). Deterministic: the noise is seeded.
static func render(id: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not LENGTHS.has(id):
		return out
	out.resize(roundi((float(LENGTHS[id]) + TAIL) * RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 6120 + IDS.find(id)
	match id:
		"busted":
			_noise(out, rng, 0.15, 0.4, 0.0, 2000.0)
			_tone(out, 90.0, 40.0, 0.4, "sine", 0.6, 0.0)
			for i in 4:
				var hz := 950.0 if i % 2 == 1 else 700.0
				_tone(out, hz, hz, 0.26, "square", 0.2, 0.15 + i * 0.28)
			_tone(out, 300.0, 200.0, 0.1, "square", 0.2, 1.4)
			_tone(out, 300.0, 200.0, 0.1, "square", 0.2, 1.52)
		"knocked":
			_tone(out, 110.0, 40.0, 0.5, "sine", 0.7, 0.0)
			_noise(out, rng, 0.2, 0.5, 0.0, 600.0)
			_tone(out, 520.0, 90.0, 1.1, "saw", 0.16, 0.1)
			var beats: Array[float] = [1.0, 1.9]
			for k in beats.size():
				var fade := 1.0 if k == 0 else 0.6
				_tone(out, 60.0, 45.0, 0.14, "sine", 0.6 * fade, beats[k])
				_tone(out, 55.0, 40.0, 0.14, "sine", 0.5 * fade, beats[k] + 0.25)
		"wake":
			for i in 3:
				_tone(out, 880.0, 880.0, 0.09, "sine", 0.25, i * 0.5)
			_tone(out, 523.0, 523.0, 0.3, "triangle", 0.25, 1.7)
			_tone(out, 659.0, 659.0, 0.3, "triangle", 0.25, 1.9)
			_tone(out, 784.0, 784.0, 0.5, "triangle", 0.25, 2.1)
		"walkout":
			_tone(out, 300.0, 300.0, 0.1, "square", 0.2, 0.0)
			_noise(out, rng, 0.25, 0.4, 0.08, 900.0)
			_tone(out, 180.0, 120.0, 0.2, "square", 0.12, 0.2)
			_mix(out, Synth.footstep(41, 0.0, false), 0.55, 0.8)
			_mix(out, Synth.footstep(42, 0.0, false), 0.84, 0.7)
		"star":
			_tone(out, 660.0, 660.0, 0.09, "square", 0.15, 0.0)
			_tone(out, 880.0, 880.0, 0.12, "square", 0.15, 0.09)
	_normalise(out)
	return out


## The prototype's `tone()`: exponential pitch slide and an exponential fall to 0.0001 of `gain`.
static func _tone(out: PackedFloat32Array, f0: float, f1: float, seconds: float, wave: String, gain: float, delay: float) -> void:
	var start := roundi(delay * RATE)
	var n := mini(out.size() - start, roundi((seconds + TAIL) * RATE))
	var fall := log(0.0001) / seconds
	var end_hz := maxf(20.0, f1)
	var phase := 0.0
	for i in n:
		var s := float(i) / RATE
		var t := minf(s, seconds)
		var hz := f0 * pow(end_hz / f0, t / seconds)
		var env := exp(fall * t) if s <= seconds else 0.0
		out[start + i] += Synth.osc(wave, phase, hz / RATE) * gain * env
		phase = fposmod(phase + hz / RATE, 1.0)


## The prototype's `noise()`: white noise, low-passed at `cutoff`, falling like a tone.
static func _noise(out: PackedFloat32Array, rng: RandomNumberGenerator, seconds: float, gain: float, delay: float, cutoff: float) -> void:
	var f := Synth.Biquad.new("lowpass", cutoff, 0.707)
	var start := roundi(delay * RATE)
	var n := mini(out.size() - start, roundi(seconds * RATE))
	var fall := log(0.0001) / seconds
	for i in n:
		var s := float(i) / RATE
		out[start + i] += f.run(rng.randf() * 2.0 - 1.0) * gain * exp(fall * s)


static func _mix(out: PackedFloat32Array, part: PackedFloat32Array, at: float, gain: float) -> void:
	var start := roundi(at * RATE)
	for i in mini(part.size(), out.size() - start):
		out[start + i] += part[i] * gain


static func _normalise(out: PackedFloat32Array) -> void:
	var peak := 0.0
	for v in out:
		peak = maxf(peak, absf(v))
	if peak > PEAK:
		var k := PEAK / peak
		for i in out.size():
			out[i] *= k


## Renders every stinger on a worker thread (no waiting); called once at boot.
static func warm() -> void:
	_mutex.lock()
	var started := _task >= 0 or _streams.size() == IDS.size()
	if not started:
		_task = WorkerThreadPool.add_task(_render_all, false, "stingers")
	_mutex.unlock()


static func _render_all() -> void:
	for id in IDS:
		_mutex.lock()
		var have := _streams.has(id)
		_mutex.unlock()
		if have:
			continue
		var s := Synth.to_stream(render(id), false)
		_mutex.lock()
		_streams[id] = s
		_mutex.unlock()


## The stream of `id`, rendered now if the worker has not reached it yet (one short hitch), or null
## for an unknown id.
static func stream(id: String) -> AudioStreamWAV:
	if not LENGTHS.has(id):
		return null
	_mutex.lock()
	var s: AudioStreamWAV = _streams.get(id, null)
	_mutex.unlock()
	if s != null:
		return s
	s = Synth.to_stream(render(id), false)
	_mutex.lock()
	if not _streams.has(id):
		_streams[id] = s
	_mutex.unlock()
	return s


## Collects the boot task (tests and tools at exit; the game never waits for it).
static func settle() -> void:
	_mutex.lock()
	var t := _task
	_mutex.unlock()
	if t >= 0:
		WorkerThreadPool.wait_for_task_completion(t)
		_mutex.lock()
		_task = -1
		_mutex.unlock()
