class_name BonnetView
extends RefCounted
## Where the bonnet view's eyes are on a vehicle (chassis frame), measured on the drawn model so some
## of the vehicle is always in the picture. The old place (1.1 m ahead of the driver, at eye height) was in
## front of the windscreen of everything, so the view showed the bare road and nothing of the vehicle: no
## bonnet, no wheel, no sense of size (the owner, of a lorry since removed: "the bonnet view is not good, the steering does
## not turn at all").
##
## - With a bonnet (cars): at the foot of the windscreen, `OVER` above the bonnet, which fills the bottom
##   of the picture.
## - Without one (vans, buses: the driver sits over the front wheels): a dash camera, at the
##   driver's eyes but nearer the middle of the cab, with the dashboard, the wheel and both hands in the
##   picture (`dash` true: `DrivingWiring` fits the cabin's glass cut and the cockpit as in the driver's view).
## - Two-wheelers and autos keep the camera's own place (`found` false).

const OVER := 0.3
## The bonnet's height is read this far ahead of the driver's hips at least (metres).
const AHEAD := 0.45
## A nose shorter than this ahead of the hips is no bonnet (cab over the wheels), metres.
const NOSE := 1.55
## The dash camera's place across the cab, as a share of the driver's eyes'.
const ACROSS := 0.45
const BIN := 0.08

static var _cache: Dictionary[int, BonnetView] = {}

var found := false
var dash := false
var eye := Vector3.ZERO
## The near plane at the eye.
var near := 0.12


## The view of a vehicle (cached per type). `model` is its drawn model.
static func of(t: VehicleType, model: VehicleModel) -> BonnetView:
	var id := t.get_instance_id()
	if not _cache.has(id):
		_cache[id] = _make(t, model)
	return _cache[id]


static func _make(t: VehicleType, model: VehicleModel) -> BonnetView:
	var v := BonnetView.new()
	if t.leans or t.kind == &"auto" or t.kind == &"race":
		return v
	var dv := DriverView.of(t)
	var front := t.spec.extent().position.z
	v.found = true
	if t.driver.z - front < NOSE:
		v.dash = true
		v.near = dv.near
		v.eye = Vector3(dv.eye.x * ACROSS, dv.eye.y, dv.eye.z)
		return v
	# The bonnet's top along the middle of the car, from the nose to a little ahead of the driver.
	var tops := PackedFloat32Array()
	var last := t.driver.z - AHEAD
	var bins := maxi(2, ceili((last - front) / BIN))
	tops.resize(bins)
	tops.fill(-INF)
	for mi in CabinCut.near_meshes(model):
		if mi.mesh == null:
			continue
		var xf := model.relative(mi)
		var f := mi.mesh.get_faces()
		var i := 0
		while i + 2 < f.size():
			var a := xf * f[i]
			var b := xf * f[i + 1]
			var c := xf * f[i + 2]
			i += 3
			for k in 7:
				var p := a if k == 0 else (b if k == 1 else (c if k == 2 else (a.lerp(b, 0.5) if k == 3 else (b.lerp(c, 0.5) if k == 4 else (c.lerp(a, 0.5) if k == 5 else (a + b + c) / 3.0)))))
				if absf(p.x) > 0.5:
					continue
				var n := floori((p.z - front) / BIN)
				if n >= 0 and n < bins:
					tops[n] = maxf(tops[n], p.y + model.position.y)
	# The bonnet is the front half of that; the windscreen starts where the body rises above it.
	var top := -INF
	for n in ceili(bins * 0.55):
		top = maxf(top, tops[n])
	if is_inf(top):
		v.found = false
		return v
	var at := bins - 1
	for n in bins:
		if n > 2 and tops[n] > top + 0.1:
			at = n - 1
			break
	v.eye = Vector3(0.0, top + OVER, front + at * BIN)
	return v
