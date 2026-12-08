class_name HeliModel
extends Node3D
## The helicopter's look (decision G-1502): the original light utility helicopter of
## `assets/aircraft/helicopter.json` (Blender by script, `tools/blender/vehicles/aircraft.py`),
## its LOD GLBs one above the other with visibility ranges, the paint, and the rotors turning.
## Frame: metres, +Y up, nose towards -Z, skids on y = 0, origin under the main rotor mast.
##
## Phones use the lower LODs (the owner's rule of 8 Dec 2026): `near_lod` picks the GLB drawn
## nearest (1 on Low, so the 5.6k-triangle model is never drawn on a phone), the next beyond
## `LOD_FAR`. Scenes are loaded on worker threads through `ThreadedLoads` (G-1153) by `load_scenes`
## before a model is made; nothing loads in play.

const DIR := "res://assets/aircraft/"
const FILES: Array[String] = ["helicopter.glb", "helicopter_lod1.glb", "helicopter_lod2.glb"]
## The near GLB is drawn up to this far (the manifest's 40 m for LOD 0); LOD 1 up to `LOD_FAR`.
const LOD_NEAR := 40.0
const LOD_FAR := 250.0
const DRAW_FAR := 2000.0
## Paint colours from the manifest's list (sRGB).
const POLICE_BLUE := Color(0.0999, 0.2209, 0.4366)
const WHITE_RED := Color(0.9063, 0.9063, 0.8962)
const RESCUE_YELLOW := Color(0.8808, 0.7014, 0.0999)
## Rotor speeds at full power (rad/s; the manifest's 400 and 2100 rpm are far too fast for a 30 fps
## frame: they would strobe, so the eye gets a slower, steady turn).
const MAIN_SPIN := 26.0
const TAIL_SPIN := 60.0

static var _scenes: Dictionary[String, PackedScene] = {}

var _rotors: Array[Node3D] = []
var _rotor_axes: Array[Vector3] = []
var _rotor_rates: PackedFloat32Array = PackedFloat32Array()
## 0..1: the rotors' power (spooling up on the pad, full in flight).
var power: float = 1.0


## Loads the LOD scenes on worker threads (awaitable during loading); `from_lod` skips the nearer
## ones nobody will draw. "" or the error.
static func load_scenes(tree: SceneTree, from_lod: int = 0) -> String:
	var wanted: Array[String] = []
	for i in range(clampi(from_lod, 0, FILES.size() - 1), FILES.size()):
		var p := DIR + FILES[i]
		if _scenes.has(p):
			continue
		if ThreadedLoads.request(p) != OK:
			return "Could not start loading %s." % p
		wanted.append(p)
	for p in wanted:
		while ThreadedLoads.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var s := ThreadedLoads.take(p) as PackedScene
		if s == null:
			return "Could not load %s." % p
		_scenes[p] = s
	return ""


static func loaded(lod: int) -> bool:
	return _scenes.has(DIR + FILES[clampi(lod, 0, FILES.size() - 1)])


## A model drawn with `near_lod` up close, the coarser ones farther; `paint` on the `paint`
## material. Null when the scenes are not loaded.
static func make(near_lod: int, paint: Color) -> HeliModel:
	var first := clampi(near_lod, 0, FILES.size() - 1)
	if not loaded(first):
		return null
	var m := HeliModel.new()
	m.name = "HeliModel"
	var begin := 0.0
	for i in range(first, FILES.size()):
		var p := DIR + FILES[i]
		if not _scenes.has(p):
			continue
		var end := LOD_NEAR if i == 0 else (LOD_FAR if i == 1 else DRAW_FAR)
		if i == FILES.size() - 1:
			end = DRAW_FAR
		var inst := _scenes[p].instantiate() as Node3D
		inst.name = "Lod%d" % i
		m.add_child(inst)
		m._style(inst, paint, begin, end, i == first)
		m._find_rotors(inst)
		begin = end
	return m


func _style(root: Node, paint: Color, begin: float, end: float, nearest: bool) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.visibility_range_begin = begin
		mi.visibility_range_end = end
		if not nearest:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.resource_name == "paint":
				mi.set_surface_override_material(s, _painted(mat, paint))


static var _paint_cache: Dictionary[String, StandardMaterial3D] = {}


static func _painted(base: StandardMaterial3D, paint: Color) -> StandardMaterial3D:
	var key := "%d:%s" % [base.get_instance_id(), paint.to_html()]
	if not _paint_cache.has(key):
		var m := base.duplicate() as StandardMaterial3D
		m.albedo_color = paint
		_paint_cache[key] = m
	return _paint_cache[key]


func _find_rotors(root: Node) -> void:
	for pair: Array in [["rotor_main", Vector3.UP, MAIN_SPIN], ["rotor_tail", Vector3.RIGHT, TAIL_SPIN]]:
		var r := root.find_child(String(pair[0]), true, false) as Node3D
		if r != null:
			_rotors.append(r)
			_rotor_axes.append(pair[1] as Vector3)
			_rotor_rates.append(float(pair[2]))


## Rotors this model turns (tests).
func rotor_count() -> int:
	return _rotors.size()


## Turns the rotors by `power` (0..1) for `dt` seconds; only the visible LOD's matter, all are cheap.
func spin(dt: float) -> void:
	if power <= 0.001:
		return
	for i in _rotors.size():
		_rotors[i].rotate_object_local(_rotor_axes[i], _rotor_rates[i] * power * dt)
