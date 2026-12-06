class_name PlayerCast
extends RefCounted
## Who the player can be (decision G-1080): the game's own hero (the Three.js player model) and
## every **adult** of the cast manifest (`assets/people/people.json`). Children (`child: true` or
## `age: child`) and teens (`age: teen`, under 18) are never offered: the player fights, is shot
## at and drives (AGENTS.md, brief §6; teens stay out of combat casting too, docs/characters.md).
##
## Order: the hero first, then men and women of the manifest taken in turn (manifest order within
## each), so the first screen of the grid shows both. The number a character has here (1 = the
## hero) is the one the LOOK cheat takes.
##
## Heights: a character is drawn at its manifest height kept within PLAYER_MIN..PLAYER_MAX (G-1081),
## so seats, grips, the aim and the camera, tuned on a 1.75 m body, hold for everyone; the
## collision cylinder stays `PlayerController.HEIGHT`.
##
## Colours (G-1082): `apply_tint` swaps the `Outfit` material of the loaded model for a shader that
## turns the hue of saturated cloth only (hair, white and khaki cloth, and the separate `Skin`
## material keep their colour), so shirts, lungis, sarees and kurtas get variants without new
## textures. Tint 0 is the model as built.

const MANIFEST := "res://assets/people/people.json"
## The game's own hero: the Three.js player (`PeopleManifest.DEFAULT_PLAYER`).
const HERO := "hero"
const HERO_YEARS := 30
const ADULT_AGES: PackedStringArray = ["young", "middle", "elderly"]
const ADULT_YEARS := 18
const PLAYER_MIN := 1.6
const PLAYER_MAX := 1.86
## The outfit colour variants: Vector3(hue turn, saturation scale, value scale). 0 is as built.
const TINTS: Array[Vector3] = [
	Vector3(0.0, 1.0, 1.0),
	Vector3(0.5, 1.0, 1.0),
	Vector3(0.17, 1.05, 1.0),
	Vector3(-0.2, 1.05, 0.95),
	Vector3(0.0, 0.5, 0.78),
]
const TINT_SHADER := preload("res://src/player/player_cast/outfit_tint.gdshader")
## Meta on a MeshInstance3D: the surface override materials it had before the first tint.
const UNTINTED := &"cast_untinted"


## One character the player can be.
class Choice:
	extends RefCounted
	var id: String = ""
	## res:// path of the model.
	var path: String = ""
	var sex: String = "male"
	var years: int = 0
	## Drawn height, metres (manifest height within PLAYER_MIN..PLAYER_MAX).
	var height: float = 1.75
	## Jogs instead of sprinting (a saree, G-627).
	var gentle: bool = false
	## Translation keys of the name, the role and the one-line description.
	var name_key: String = ""
	var role_key: String = ""
	var desc_key: String = ""


var choices: Array[Choice] = []


## The selectable characters of `manifest_path` (the hero first).
static func load_cast(manifest_path: String = MANIFEST) -> PlayerCast:
	var cast := PlayerCast.new()
	var hero := Choice.new()
	hero.id = HERO
	hero.path = PeopleManifest.DEFAULT_PLAYER
	hero.years = HERO_YEARS
	hero.height = PlayerController.HEIGHT
	_keys(hero)
	cast.choices.append(hero)
	var m := PeopleManifest.open(manifest_path)
	var men: Array[Choice] = []
	var women: Array[Choice] = []
	for e in m.entries:
		if not is_adult(e):
			continue
		var c := Choice.new()
		c.id = str(e["id"])
		c.path = m.model_path(c.id)
		if c.path == "":
			continue
		c.sex = str(e.get("sex", "male"))
		c.years = int(e.get("years", 0))
		c.height = player_height(float(e.get("heightM", 0.0)))
		c.gentle = PlayerController.runs_gently(m, c.id)
		_keys(c)
		if c.sex == "female":
			women.append(c)
		else:
			men.append(c)
	for i in maxi(men.size(), women.size()):
		if i < men.size():
			cast.choices.append(men[i])
		if i < women.size():
			cast.choices.append(women[i])
	return cast


## An adult of the cast: not a child, not a teen, at least ADULT_YEARS old.
static func is_adult(e: Dictionary) -> bool:
	if bool(e.get("child", true)):
		return false
	if not ADULT_AGES.has(str(e.get("age", ""))):
		return false
	return int(e.get("years", 0)) >= ADULT_YEARS


## The drawn height for a manifest height (0: the standard body).
static func player_height(manifest_height: float) -> float:
	if manifest_height <= 0.0:
		return PlayerController.HEIGHT
	return clampf(manifest_height, PLAYER_MIN, PLAYER_MAX)


static func _keys(c: Choice) -> void:
	var k := "char.%s" % c.id.replace("-", "_")
	c.name_key = k + ".name"
	c.role_key = k + ".role"
	c.desc_key = k + ".desc"


func ids() -> PackedStringArray:
	var out := PackedStringArray()
	for c in choices:
		out.append(c.id)
	return out


## The character `id`, or null.
func find(id: String) -> Choice:
	for c in choices:
		if c.id == id:
			return c
	return null


## 0-based place of `id` in the order (the hero when unknown).
func index_of(id: String) -> int:
	for i in choices.size():
		if choices[i].id == id:
			return i
	return 0


## The character after `id` (wraps round).
func next_after(id: String) -> Choice:
	return choices[(index_of(id) + 1) % choices.size()]


## A known tint index (0 when out of range).
static func tint_index(tint: int) -> int:
	return tint if tint >= 0 and tint < TINTS.size() else 0


## True for the material of the cloth atlas (`Outfit`: hair cards and clothes, alpha-scissored),
## false for `Skin`.
static func is_outfit(m: Material) -> bool:
	var base := m as BaseMaterial3D
	if base == null:
		return m is ShaderMaterial and (m as ShaderMaterial).shader == TINT_SHADER
	return base.resource_name.begins_with("Outfit") or base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR


## Gives the outfit of every mesh under `root` colour variant `tint` (0: as built). Returns how many
## surfaces were changed. Each tint is a new ShaderMaterial made from that surface's own material
## (texture, colour, roughness, alpha cut), so only this model changes.
static func apply_tint(root: Node, tint: int) -> int:
	var t := tint_index(tint)
	var changed := 0
	if root == null:
		return 0
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var n := mi.mesh.get_surface_count()
		if not mi.has_meta(UNTINTED):
			var kept: Array[Material] = []
			for s in n:
				kept.append(mi.get_surface_override_material(s))
			mi.set_meta(UNTINTED, kept)
		var untinted: Array[Material] = []
		untinted.assign(mi.get_meta(UNTINTED) as Array)
		for s in n:
			var base: Material = untinted[s] if s < untinted.size() and untinted[s] != null else mi.mesh.surface_get_material(s)
			if base == null or not is_outfit(base):
				continue
			if t == 0:
				mi.set_surface_override_material(s, untinted[s] if s < untinted.size() else null)
			else:
				mi.set_surface_override_material(s, tinted(base as BaseMaterial3D, t))
			changed += 1
	return changed


## The tint shader carrying `base`'s look, at variant `tint`.
static func tinted(base: BaseMaterial3D, tint: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TINT_SHADER
	if base != null:
		m.set_shader_parameter(&"albedo_tex", base.albedo_texture)
		m.set_shader_parameter(&"albedo_color", base.albedo_color)
		m.set_shader_parameter(&"roughness", base.roughness)
		m.set_shader_parameter(&"metallic", base.metallic)
		var cut := base.alpha_scissor_threshold if base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.0
		m.set_shader_parameter(&"alpha_cut", cut)
	var v := TINTS[tint_index(tint)]
	m.set_shader_parameter(&"hue_shift", v.x)
	m.set_shader_parameter(&"sat_scale", v.y)
	m.set_shader_parameter(&"val_scale", v.z)
	return m


## The tint shown on the outfit of `root` now (0 when untinted; tests).
static func tint_of(root: Node) -> float:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(s) as ShaderMaterial
			if m != null and m.shader == TINT_SHADER:
				return float(m.get_shader_parameter(&"hue_shift"))
	return 0.0
