class_name AudioMeasure
extends RefCounted
## Measuring rendered sound in tests (the Three.js `sound.spec` approach): RMS, the strongest
## frequency in a band by a plain DFT scan (after low-passing and decimating, so it stays fast in
## GDScript), and click detection.


static func rms(samples: PackedFloat32Array, from: int = 0, to: int = -1) -> float:
	var end := samples.size() if to < 0 else mini(to, samples.size())
	var sum := 0.0
	for i in range(from, end):
		sum += samples[i] * samples[i]
	return sqrt(sum / maxi(1, end - from))


## Low-pass at rate / (2.5 × factor) twice, then keep every factor-th sample.
static func decimate(samples: PackedFloat32Array, factor: int, rate: int = Synth.RATE) -> PackedFloat32Array:
	if factor <= 1:
		return samples
	var a := Synth.Biquad.new("lowpass", rate / (2.5 * factor), 0.707, rate)
	var b := Synth.Biquad.new("lowpass", rate / (2.5 * factor), 0.707, rate)
	var out := PackedFloat32Array()
	out.resize(samples.size() / factor)
	for i in out.size() * factor:
		var y := b.run(a.run(samples[i]))
		if i % factor == 0:
			out[i / factor] = y
	return out


## The strongest frequency between lo and hi Hz, scanning in `step` Hz (Hann window).
static func peak(samples: PackedFloat32Array, lo: float, hi: float, step: float, rate: int = Synth.RATE) -> float:
	var factor := maxi(1, floori(rate / (hi * 2.6)))
	var x := decimate(samples, factor, rate)
	var r := float(rate) / factor
	var n := x.size()
	var w := PackedFloat32Array()
	w.resize(n)
	for i in n:
		w[i] = x[i] * (0.5 - 0.5 * cos(TAU * i / maxi(1, n - 1)))
	var best := -1.0
	var at := lo
	var f := lo
	while f <= hi:
		# Rotate a phasor instead of calling sin/cos per sample.
		var c := cos(TAU * f / r)
		var s := sin(TAU * f / r)
		var pr := 1.0
		var pi := 0.0
		var re := 0.0
		var im := 0.0
		for i in n:
			re += w[i] * pr
			im += w[i] * pi
			var t := pr * c - pi * s
			pi = pr * s + pi * c
			pr = t
		var power := re * re + im * im
		if power > best:
			best = power
			at = f
		f += step
	return at


## The fundamental (the firing note) between lo and hi Hz.
## `firings_per_repeat` 1 (stand-ins, and recordings whose cylinders all sound alike): by normalised
## autocorrelation, the shortest period whose correlation is within 10 % of the best (so a strong
## second harmonic, or an engine's half-order beat, does not move it an octave), parabolic
## refinement. More than 1 (a recording whose sound repeats only every few firings, its manifest
## `firings_per_repeat`: a bus whose six cylinders differ repeats once an engine cycle): the
## spacing of its comb of lines (`line_spacing`, the frequency it repeats at) times that count.
## Autocorrelation cannot find the note there: the strongest periodicity of a recorded bus idle
## is two firings, and its strongest line is 2.5-3 x the note.
## `by_envelope` (manifest `note_measure: "envelope"`: a recorded single-cylinder engine such as a
## rickshaw or a thumper, whose waveform correlates best at its 60-120 Hz resonances, not at its
## 8-13 Hz firing): the same autocorrelation rule on the sound's loudness contour (`envelope`),
## where the exhaust pulses show.
static func fundamental(samples: PackedFloat32Array, lo: float, hi: float, rate: int = Synth.RATE, firings_per_repeat: int = 1, by_envelope: bool = false) -> float:
	if firings_per_repeat > 1:
		return line_spacing(samples, lo / firings_per_repeat, hi / firings_per_repeat, rate) * firings_per_repeat
	var factor := maxi(1, floori(rate / (hi * 8.0)))
	var x := decimate(envelope(samples, rate) if by_envelope else samples, factor, rate)
	var r := float(rate) / factor
	var n := x.size()
	var min_lag := maxi(2, floori(r / hi))
	var max_lag := mini(n / 2, ceili(r / lo))
	var corr := PackedFloat32Array()
	corr.resize(max_lag + 2)
	var best := -1.0
	for lag in range(min_lag - 1, max_lag + 2):
		var sxy := 0.0
		var sxx := 0.0
		var syy := 0.0
		for i in n - lag:
			sxy += x[i] * x[i + lag]
			sxx += x[i] * x[i]
			syy += x[i + lag] * x[i + lag]
		corr[lag] = sxy / sqrt(maxf(1e-12, sxx * syy))
		if lag >= min_lag and lag <= max_lag:
			best = maxf(best, corr[lag])
	for lag in range(min_lag, max_lag + 1):
		if corr[lag] >= best * 0.9 and corr[lag] >= corr[lag - 1] and corr[lag] >= corr[lag + 1]:
			var a := corr[lag - 1]
			var b := corr[lag]
			var c := corr[lag + 1]
			var den := a - 2.0 * b + c
			var d := 0.5 * (a - c) / den if den != 0.0 else 0.0
			return r / (lag + d)
	return 0.0


## The loudness contour of a sound: rectified, smoothed over 4 ms, its mean removed.
static func envelope(samples: PackedFloat32Array, rate: int = Synth.RATE) -> PackedFloat32Array:
	var win := maxi(1, roundi(rate * 0.004))
	var out := PackedFloat32Array()
	out.resize(samples.size())
	var sum := 0.0
	for i in samples.size():
		sum += absf(samples[i])
		if i >= win:
			sum -= absf(samples[i - win])
		out[i] = sum / win
	var mean := 0.0
	for v: float in out:
		mean += v
	mean /= maxi(1, out.size())
	for i in out.size():
		out[i] -= mean
	return out


## The spacing (Hz, between lo and hi) of the comb of spectral lines that best explains the sound:
## the frequency it repeats at. Same method as `tools/audio/audio_dsp.py::line_spacing`: the
## log-magnitude spectrum (Hann, zero-padded FFT) with its slow trend (the resonances) removed,
## scored against cos(2 pi f / s) for each candidate s (+1 on every multiple of s, -1 half-way
## between: half the true spacing puts +1s on the gaps, twice it puts -1s on the odd lines). Log
## magnitude so many middling lines outvote one strong one. Coarse 0.5 % steps, then 0.05 %.
static func line_spacing(samples: PackedFloat32Array, lo: float, hi: float, rate: int = Synth.RATE) -> float:
	var fmax := minf(rate * 0.45, maxf(300.0, hi * 12.0))
	var fmin := lo * 0.5
	var factor := maxi(1, floori(rate / (fmax * 2.6)))
	var x := decimate(samples, factor, rate)
	var r := float(rate) / factor
	var n := x.size()
	var size := 1
	while size < 2 * n:
		size *= 2
	var re := PackedFloat64Array()
	var im := PackedFloat64Array()
	re.resize(size)
	im.resize(size)
	var mean := 0.0
	for i in n:
		mean += x[i]
	mean /= maxi(1, n)
	for i in n:
		re[i] = (x[i] - mean) * (0.5 - 0.5 * cos(TAU * i / maxi(1, n - 1)))
	_fft(re, im)
	var df := r / size
	var b0 := ceili(fmin / df)
	var b1 := mini(size / 2, floori(fmax / df))
	var count := b1 - b0 + 1
	if count < 8:
		return 0.0
	var level := PackedFloat64Array()
	level.resize(count)
	for i in count:
		var b := b0 + i
		level[i] = 20.0 * log(sqrt(re[b] * re[b] + im[b] * im[b]) + 1e-12) / log(10.0)
	# Moving-average trend, edges held (prefix sums).
	var width := maxi(3, floori(maxf(3.0 * hi, 30.0) / df) | 1)
	var half := width / 2
	var sums := PackedFloat64Array()
	sums.resize(count + 2 * half + 1)
	for i in count + 2 * half:
		sums[i + 1] = sums[i] + level[clampi(i - half, 0, count - 1)]
	var d := PackedFloat64Array()
	d.resize(count)
	for i in count:
		d[i] = clampf(level[i] - (sums[i + width] - sums[i]) / width, -20.0, 40.0)
	var best := lo
	var top := -INF
	var step := 0.005
	var c := lo
	while c <= hi * (1.0 + step):
		var s := _comb_score(d, b0, df, c)
		if s > top:
			top = s
			best = c
		c *= exp(step)
	var around := best
	for j in range(-10, 11):
		var cand := around * exp(j * 0.0005)
		var s := _comb_score(d, b0, df, cand)
		if s > top:
			top = s
			best = cand
	return best


## Mean of d[i] cos(2 pi f_i / spacing), f_i = (b0 + i) df; the cosine by a rotating phasor.
static func _comb_score(d: PackedFloat64Array, b0: int, df: float, spacing: float) -> float:
	var step := TAU * df / spacing
	var cr := cos(step)
	var ci := sin(step)
	var pr := cos(step * b0)
	var pi := sin(step * b0)
	var sum := 0.0
	for i in d.size():
		sum += d[i] * pr
		var t := pr * cr - pi * ci
		pi = pr * ci + pi * cr
		pr = t
	return sum / d.size()


## In-place iterative radix-2 FFT (size a power of two).
static func _fft(re: PackedFloat64Array, im: PackedFloat64Array) -> void:
	var n := re.size()
	var j := 0
	for i in range(1, n):
		var bit := n >> 1
		while (j & bit) != 0:
			j ^= bit
			bit >>= 1
		j |= bit
		if i < j:
			var tr := re[i]
			re[i] = re[j]
			re[j] = tr
			var ti := im[i]
			im[i] = im[j]
			im[j] = ti
	var length := 2
	while length <= n:
		var angle := -TAU / length
		var wr := cos(angle)
		var wi := sin(angle)
		var i := 0
		while i < n:
			var ur := 1.0
			var ui := 0.0
			for k in length / 2:
				var a := i + k
				var b := a + length / 2
				var vr := re[b] * ur - im[b] * ui
				var vi := re[b] * ui + im[b] * ur
				re[b] = re[a] - vr
				im[b] = im[a] - vi
				re[a] += vr
				im[a] += vi
				var t := ur * wr - ui * wi
				ui = ur * wi + ui * wr
				ur = t
			i += length
		length <<= 1


## Largest |second difference| (a click shows as a spike far above the signal's own curvature).
static func max_curvature(samples: PackedFloat32Array, from: int = 2) -> float:
	var worst := 0.0
	for i in range(maxi(2, from), samples.size()):
		worst = maxf(worst, absf(samples[i] - 2.0 * samples[i - 1] + samples[i - 2]))
	return worst


static func near(value: float, target: float, share: float) -> bool:
	return absf(value - target) <= target * share
