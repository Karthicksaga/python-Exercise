class_name PhoneTones
extends RefCounted
## The dialer's sounds, made in code (original, no recordings): the ringing tone while a number is
## called and the three rising tones of "number not in service". Mono 16-bit streams.

const RATE := 22050


## A stream of tones: each `[hertz_a, hertz_b, seconds]` (hertz_b 0 for a single tone, seconds
## less than zero for a gap of that length). Tones fade in and out so they do not click.
static func make(parts: Array, gain: float = 0.35) -> AudioStreamWAV:
	var data := PackedByteArray()
	for part: Array in parts:
		var a := float(part[0])
		var b := float(part[1])
		var seconds := float(part[2])
		var n := int(absf(seconds) * RATE)
		for i in n:
			var v := 0.0
			if seconds > 0.0:
				var t := float(i) / RATE
				var edge := minf(1.0, minf(float(i), float(n - i)) / (0.01 * RATE))
				v = sin(TAU * a * t) * (0.5 if b > 0.0 else 1.0)
				if b > 0.0:
					v += sin(TAU * b * t) * 0.5
				v *= edge * gain
			data.append_array(_sample(v))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


static func _sample(v: float) -> PackedByteArray:
	var s := clampi(int(v * 32767.0), -32768, 32767)
	return PackedByteArray([s & 0xFF, (s >> 8) & 0xFF])


## Two bursts of the ringing tone.
static func ring() -> AudioStreamWAV:
	return make([[440.0, 480.0, 0.4], [0.0, 0.0, -0.2], [440.0, 480.0, 0.4]])


## The three rising tones before "the number you dialled is not in service".
static func not_in_service() -> AudioStreamWAV:
	return make([[950.0, 0.0, 0.33], [1400.0, 0.0, 0.33], [1800.0, 0.0, 0.33]])


## A short pair of beeps for a keypad press.
static func key() -> AudioStreamWAV:
	return make([[1209.0, 697.0, 0.07]], 0.2)


## The call is answered: two quick rising beeps.
static func answered() -> AudioStreamWAV:
	return make([[880.0, 0.0, 0.09], [0.0, 0.0, -0.04], [1320.0, 0.0, 0.14]], 0.3)
