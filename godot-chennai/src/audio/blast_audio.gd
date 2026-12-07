class_name BlastAudio
extends RefCounted
## The vehicle blast's boom and the "your car is on fire" warning (decision G-1325), synthesised
## like the respawn stingers (G-1171): no asset files, rendered in memory once on a worker thread
## (`warm()` at boot), kept as `AudioStreamWAV`s and played by `VehicleSounds` on the Vehicles bus,
## so the Sound switch and the Effects slider apply.
##
## - **boom** (2.6 s): a sharp crack of high noise, a sub thump sliding 70 to 28 Hz, the body of the
##   blast as low noise sweeping down from 600 to 140 Hz, a long low rumble, and debris rattling
##   down between 0.5 and 1.5 s. Played in 3D at the blast, loud and far-reaching.
## - **fire** (1.3 s): the whoomph of the fuel catching (noise opening from 150 to 1500 Hz), two
##   falling warning chimes and a crackle. No countdown (the owner: get out, no timer).
## Deterministic: the noise is seeded.

const RATE := Synth.RATE
const IDS: PackedStringArray = ["boom", "fire"]
const LENGTHS := {"boom": 2.6, "fire": 1.3}
const PEAK := 0.92

static var _mutex: Mutex = Mutex.new()
static var _streams: Dictionary[String, AudioStreamWAV] = {}
static var _task: int = -1


## The float samples of `id` (empty for an unknown id).
static func render(id: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not LENGTHS.has(id):
		return out
	out.resize(roundi(float(LENGTHS[id]) * RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7310 + IDS.find(id)
	match id:
		"boom":
			_noise(out, rng, 0.0, 0.14, 0.85, 3200.0, 3200.0, 0.025)
			_tone(out, 0.0, 0.95, 70.0, 28.0, 1.0, 0.3)
			_noise(out, rng, 0.01, 1.9, 0.9, 600.0, 140.0, 0.5)
			_noise(out, rng, 0.05, 2.5, 0.55, 110.0, 70.0, 1.1)
			for k in 7:
				var at := 0.5 + 0.15 * float(k) + rng.randf() * 0.08
				_noise(out, rng, at, 0.05, 0.12 * (1.0 - float(k) / 9.0), 2600.0, 1800.0, 0.02)
		"fire":
			_noise(out, rng, 0.0, 0.55, 0.8, 150.0, 1500.0, 0.25)
			_tone(out, 0.12, 0.22, 880.0, 660.0, 0.22, 0.12)
			_tone(out, 0.42, 0.22, 880.0, 660.0, 0.22, 0.12)
			for k in 26:
				_noise(out, rng, 0.2 + rng.randf() * 1.05, 0.012, 0.25 + rng.randf() * 0.3, 4000.0, 4000.0, 0.006)
	_normalise(out)
	return out


## A sine sliding exponentially from `f0` to `f1` over `seconds` at `delay`, falling with time
## constant `decay` (seconds).
static func _tone(out: PackedFloat32Array, delay: float, seconds: float, f0: float, f1: float, gain: float, decay: float) -> void:
	var start := roundi(delay * RATE)
	var n := mini(out.size() - start, roundi(seconds * RATE))
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var hz := f0 * pow(f1 / f0, t / seconds)
		var attack := minf(1.0, t / 0.004)
		out[start + i] += sin(phase * TAU) * gain * attack * exp(-t / decay)
		phase = fposmod(phase + hz / RATE, 1.0)


## White noise through a one-pole low-pass sweeping from `cut0` to `cut1` Hz over `seconds` at
## `delay`, falling with time constant `decay`.
static func _noise(out: PackedFloat32Array, rng: RandomNumberGenerator, delay: float, seconds: float, gain: float, cut0: float, cut1: float, decay: float) -> void:
	var start := roundi(delay * RATE)
	var n := mini(out.size() - start, roundi(seconds * RATE))
	var y := 0.0
	var y2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var cut := cut0 * pow(cut1 / cut0, t / seconds)
		var a := 1.0 - exp(-TAU * cut / RATE)
		y += a * (rng.randf() * 2.0 - 1.0 - y)
		y2 += a * (y - y2)
		var attack := minf(1.0, t / 0.003)
		out[start + i] += y2 * 2.2 * gain * attack * exp(-t / decay)


static func _normalise(out: PackedFloat32Array) -> void:
	var peak := 0.0
	for v in out:
		peak = maxf(peak, absf(v))
	if peak > 1e-6:
		var k := PEAK / peak
		for i in out.size():
			out[i] *= k


## Renders both on a worker thread (no waiting); called once when the vehicle sounds start.
static func warm() -> void:
	_mutex.lock()
	var started := _task >= 0 or _streams.size() == IDS.size()
	if not started:
		_task = WorkerThreadPool.add_task(_render_all, false, "blast audio")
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


## The stream of `id`, rendered now if the worker has not reached it yet, or null for an unknown id.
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
