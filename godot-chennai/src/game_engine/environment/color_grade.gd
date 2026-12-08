class_name ColorGrade
extends RefCounted
## Film-style colour grading by time of day and weather (decision G-966), as plain numbers like
## `Lighting`: a split tone (a tint in the shadows, another in the highlights), a black lift,
## contrast and saturation. `CityEnvironment` turns a `Grade` into a 256 x 1 per-channel curve
## (`Environment.adjustment_color_correction`, applied by the tonemap pass that already runs
## every frame, so three small texture reads a pixel) and the adjustment contrast and saturation.
##
## The looks (owner, 4 Dec 2026: "something like GTA level"): a warm golden hour with cool
## shadows, a hazy bleached noon, a teal-orange dusk, a neon night (blue-teal shadows, amber
## highlights) that turns wetter and more saturated in the rain, and a cool grey overcast day.
## Offsets are in display (sRGB) units: 0.05 is a clearly visible but not garish tint.


class Grade:
	var shadow_tint: Color = Color(0.0, 0.0, 0.0)
	var highlight_tint: Color = Color(0.0, 0.0, 0.0)
	## Black lift (display units): haze and film both raise the blacks.
	var lift: float = 0.0
	var contrast: float = 1.0
	var saturation: float = 1.0


## Curve width: 256 texels, enough for 8-bit output.
const SIZE := 256
## The curve is rebuilt only when the grade moved by more than this.
const EPSILON := 0.002

# hour, shadow tint (r, g, b), highlight tint (r, g, b), lift, contrast, saturation.
const NIGHT_KEY: Array = [-0.008, 0.01, 0.025, 0.05, 0.018, -0.03, 0.022, 1.03, 1.12]
const KEYS: Array = [
	[0.0, NIGHT_KEY],
	[4.9, NIGHT_KEY],
	# Dawn: violet shadows, pink-orange light.
	[5.85, [0.018, -0.004, 0.035, 0.05, 0.012, -0.02, 0.016, 1.02, 1.05]],
	# Morning: clean, slightly cool shadows, warm-neutral light.
	[8.5, [-0.004, 0.006, 0.022, 0.022, 0.012, -0.012, 0.008, 1.03, 1.06]],
	# Noon haze: lifted warm blacks, bleached light, a little less colour.
	[12.5, [0.012, 0.01, 0.004, 0.016, 0.012, -0.022, 0.015, 1.03, 1.0]],
	[15.5, [0.0, 0.006, 0.016, 0.03, 0.014, -0.025, 0.02, 1.02, 1.02]],
	# Golden hour (the default start): cool blue shadows, strong warm light.
	[17.75, [-0.012, 0.008, 0.032, 0.05, 0.018, -0.045, 0.012, 1.04, 1.06]],
	# Dusk: teal shadows, orange light.
	[19.0, [-0.03, 0.024, 0.045, 0.065, 0.016, -0.05, 0.016, 1.05, 1.1]],
	[20.6, NIGHT_KEY],
	[24.0, NIGHT_KEY],
]
## Rain by day: a cool grey overcast; at night it pushes the neon look instead (wet streets shine).
const RAIN_DAY: Array = [-0.01, 0.006, 0.03, -0.012, 0.0, 0.012, 0.025, 1.02, 0.84]
const RAIN_NIGHT: Array = [-0.012, 0.014, 0.035, 0.06, 0.012, -0.02, 0.02, 1.05, 1.2]


static func at(hour: float, rain: float = 0.0, night: float = -1.0) -> Grade:
	var h := Lighting.wrap_hour(hour)
	var wet := clampf(rain if not is_nan(rain) else 0.0, 0.0, 1.0)
	var a: Array = KEYS[KEYS.size() - 1][1]
	var b: Array = a
	var t := 0.0
	for i in KEYS.size() - 1:
		var ha: float = KEYS[i][0]
		var hb: float = KEYS[i + 1][0]
		if h >= ha and h <= hb:
			a = KEYS[i][1]
			b = KEYS[i + 1][1]
			var x := (h - ha) / (hb - ha) if hb > ha else 0.0
			t = x * x * (3.0 - 2.0 * x)
			break
	var row := _mix(a, b, t)
	if wet > 0.0:
		var n := night if night >= 0.0 else Lighting.at(h).night
		row = _mix(row, _mix(RAIN_DAY, RAIN_NIGHT, clampf(n, 0.0, 1.0)), wet)
	var g := Grade.new()
	g.shadow_tint = Color(row[0], row[1], row[2])
	g.highlight_tint = Color(row[3], row[4], row[5])
	g.lift = row[6]
	g.contrast = row[7]
	g.saturation = row[8]
	return g


static func _mix(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for i in a.size():
		out.append(lerpf(float(a[i]), float(b[i]), t))
	return out


## One channel of the curve at display value `v` (0..1): lift, then the split tone. Shadows take
## their tint most around v = 0.2, highlights towards white; pure black and white move least, so
## the grade never flattens the picture.
static func channel(v: float, shadow: float, highlight: float, lift: float) -> float:
	var x := clampf(v, 0.0, 1.0)
	var lifted := lift + (1.0 - lift) * x
	var ws := 4.0 * x * (1.0 - x) * (1.0 - x) * 1.7
	var wh := x * x * (1.0 - 0.35 * x) * 1.5
	return clampf(lifted + shadow * ws + highlight * wh, 0.0, 1.0)


## The grade as a SIZE x 1 RGB8 image: x = input, each channel its own curve.
static func curve_image(g: Grade) -> Image:
	var data := PackedByteArray()
	data.resize(SIZE * 3)
	for i in SIZE:
		var v := float(i) / float(SIZE - 1)
		data[i * 3] = int(roundf(channel(v, g.shadow_tint.r, g.highlight_tint.r, g.lift) * 255.0))
		data[i * 3 + 1] = int(roundf(channel(v, g.shadow_tint.g, g.highlight_tint.g, g.lift) * 255.0))
		data[i * 3 + 2] = int(roundf(channel(v, g.shadow_tint.b, g.highlight_tint.b, g.lift) * 255.0))
	return Image.create_from_data(SIZE, 1, false, Image.FORMAT_RGB8, data)


## How far two grades are apart (the largest single number).
static func distance(a: Grade, b: Grade) -> float:
	if a == null or b == null:
		return INF
	var d := 0.0
	for pair: Array in [[a.shadow_tint, b.shadow_tint], [a.highlight_tint, b.highlight_tint]]:
		var p: Color = pair[0]
		var q: Color = pair[1]
		d = maxf(d, maxf(absf(p.r - q.r), maxf(absf(p.g - q.g), absf(p.b - q.b))))
	d = maxf(d, absf(a.lift - b.lift))
	d = maxf(d, absf(a.contrast - b.contrast))
	return maxf(d, absf(a.saturation - b.saturation))
