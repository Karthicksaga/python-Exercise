class_name CharacterWiring
extends Node
## Who the player is (decisions G-1080…G-1084): joins `PlayerCast` (the adults the player can be),
## the CHARACTER screen (`CharacterScreen`), the save and the player's figure.
##
## - **Title:** NEW GAME shows CHARACTER first (START), then the new game starts with that person.
## - **Pause menu:** the CHARACTER plate; choosing swaps the figure live and play resumes. Only on
##   foot: in a vehicle, on a train, swimming, knocked down or mid-blow the screen still browses but
##   CHOOSE is off and says why.
## - **Cheat:** LOOK (next), LOOK7 (by number), LOOKMURUGAN (by name) on the phone (G-1084).
## - **Save:** the section `madras-player-v1` {cast, tint} of the save file, outside the progress
##   keys, so NEW GAME keeps it; read when the player is made (`load_player`).
## - **Swap:** the figure loads the new model (the old one stays drawn until it is ready), the
##   outfit colour goes on, a weapon in hand goes into the new hand and the hold, aim and grip solve
##   on the new rig from the next step; a carried box stays (its prop is the figure's child).
## - **Phone budget:** only the chosen model is loaded for the player; the screen's preview loads one
##   model on demand (threaded) and frees it when another is picked or the screen closes.

const SECTION := "madras-player-v1"
const TOAST_SECONDS := 2.6

var main: Main
var cast: PlayerCast
var screen: CharacterScreen
## The save file holding the section (tests use their own).
var save_path: String = SaveStore.DEFAULT_PATH
## The choice in use: cast id and outfit colour.
var current_id: String = PlayerCast.HERO
var current_tint: int = 0
var _from_title: bool = false
var _preview_token: int = 0
var _preview_figure: HumanFigure = null
var _swapping: bool = false


## Builds the wiring for `game` (title and pause menu exist; the player comes later).
static func attach(game: Main) -> CharacterWiring:
	var w := CharacterWiring.new()
	w.name = "CharacterWiring"
	w.main = game
	w.process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(w)
	return w


func _ready() -> void:
	cast = PlayerCast.load_cast()
	var saved := read_choice(save_path)
	current_id = str(saved["id"])
	current_tint = int(saved["tint"])
	screen = CharacterScreen.new()
	add_child(screen)
	var items: Array[Dictionary] = []
	for c in cast.choices:
		items.append({"id": c.id, "name_key": c.name_key, "role_key": c.role_key, "desc_key": c.desc_key, "years": c.years})
	screen.setup(items, PlayerCast.TINTS.size())
	screen.selected.connect(_show_preview)
	screen.tint_changed.connect(func(t: int) -> void:
		var m := screen.preview_model()
		if m != null:
			PlayerCast.apply_tint(m, t))
	screen.chosen.connect(_on_chosen)
	screen.closed.connect(_on_closed)
	if main != null:
		if main.title != null:
			main.title.pick_character_on_new_game = true
			main.title.character_requested.connect(open_for_new_game)
		if main.pause_menu != null:
			main.pause_menu.character_requested.connect(open_in_play)
		main.state_changed.connect(_on_state)
		if main.cheats != null:
			main.cheats.runner.handle("character", _cheat)
			# The phone listed its rows before this handler existed: show LOOK as available.
			if main.cheats.phone != null:
				main.cheats.phone._relabel()


func _process(dt: float) -> void:
	if _preview_figure != null and is_instance_valid(_preview_figure) and _preview_figure.is_inside_tree():
		_preview_figure.advance(dt, 0.0, true)


# --- Save --------------------------------------------------------------------------------------

## The saved choice {id, tint}; the hero and colour 0 when none is saved or the id is unknown or not
## an adult (a save edited by hand, a person later removed from the cast).
static func read_choice(path: String, known: PlayerCast = null) -> Dictionary:
	var store := SaveStore.new(path).read()
	var v: Variant = store.section(SECTION)
	var out := {"id": PlayerCast.HERO, "tint": 0}
	if v is Dictionary:
		var d: Dictionary = v
		var id := str(d.get("cast", PlayerCast.HERO))
		var c := known if known != null else PlayerCast.load_cast()
		if c.find(id) != null:
			out["id"] = id
			out["tint"] = PlayerCast.tint_index(int(d.get("tint", 0)))
	return out


static func write_choice(path: String, id: String, tint: int) -> Error:
	var store := SaveStore.new(path).read()
	store.set_section(SECTION, {"cast": id, "tint": PlayerCast.tint_index(tint)})
	return store.write()


## The saved character on `rig` (or the hero when it fails to load). Returns "" or what went wrong.
static func load_player(rig: PlayerRig, path: String = SaveStore.DEFAULT_PATH) -> String:
	var known := PlayerCast.load_cast()
	var saved := read_choice(path, known)
	var c := known.find(str(saved["id"]))
	if c != null and c.id != PlayerCast.HERO:
		var error := await swap(rig, c, int(saved["tint"]))
		if error == "":
			return ""
		push_warning("[character] %s did not load (%s): the hero instead" % [c.id, error])
	return await rig.load_figure()


# --- Swap --------------------------------------------------------------------------------------

## Why the player cannot change now (a translation key), or "" on foot and free.
static func lock_reason(rig: PlayerRig, driving: Driving = null, railway: Railway = null) -> String:
	if rig == null or rig.body == null:
		return "char.lock.busy"
	var body := rig.body
	if body.vehicle != null or (driving != null and driving.mode() != &"foot") or (railway != null and railway.state != &"foot"):
		return "char.lock.vehicle"
	if body.swimming:
		return "char.lock.swimming"
	var f := body.figure
	if f != null and (f.knockdown_state() != &"" or f.is_striking() or f.is_kicking()):
		return "char.lock.busy"
	return ""


## Puts character `c` with outfit colour `tint` on the player: the figure's model is swapped, the
## colour applied, a weapon in hand re-attached to the new hand. Returns "" or what went wrong (the
## old model and weapon stay then).
static func swap(rig: PlayerRig, c: PlayerCast.Choice, tint: int) -> String:
	var body := rig.body
	var fig := body.figure
	var weapon := WeaponModels.held(fig)
	var error := ""
	if c.id == PlayerCast.HERO:
		error = await body.load_figure()
	else:
		error = await body.load_figure(PlayerCast.MANIFEST, c.id)
	if error != "":
		return error
	PlayerCast.apply_tint(fig.model, tint)
	if weapon != &"":
		WeaponModels.attach(fig, weapon)
	return ""


func _driving() -> Driving:
	return main.play_wiring.driving if main != null and main.play_wiring != null else null


func _railway() -> Railway:
	return main.railway if main != null else null


## Applies and saves a choice; "" or the error.
func apply(id: String, tint: int) -> String:
	var c := cast.find(id)
	if c == null:
		return "char.cheat_unknown"
	var rig: PlayerRig = main.rig if main != null else null
	if rig != null and (id != current_id or tint != current_tint or _model_missing(rig)):
		_swapping = true
		var error := await swap(rig, c, tint)
		_swapping = false
		if error != "":
			push_warning("[character] %s: %s" % [id, error])
			return "char.load_failed"
	current_id = id
	current_tint = PlayerCast.tint_index(tint)
	write_choice(save_path, current_id, current_tint)
	return ""


## CHANGE CLOTHES (G-2481): the outfit's colour variant `look` goes on the model the player is
## now, at once (no model reload), and is saved with the character so the next game starts in it.
func wear_look(look: int) -> void:
	current_tint = PlayerCast.tint_index(look)
	var rig: PlayerRig = main.rig if main != null else null
	if rig != null and not _model_missing(rig):
		PlayerCast.apply_tint(rig.body.figure.model, current_tint)
	write_choice(save_path, current_id, current_tint)


static func _model_missing(rig: PlayerRig) -> bool:
	return rig.body.figure == null or rig.body.figure.model == null


# --- Screen ------------------------------------------------------------------------------------

## NEW GAME: CHARACTER first, START begins the game.
func open_for_new_game() -> void:
	_from_title = true
	screen.open(current_id, current_tint, "char.start")


## The pause menu's plate: CHARACTER over the paused game.
func open_in_play() -> void:
	_from_title = false
	if main != null and main.pause_menu != null:
		main.pause_menu.close()
	var rig: PlayerRig = main.rig if main != null else null
	screen.open(current_id, current_tint, "char.choose", lock_reason(rig, _driving(), _railway()))


## Back / Escape while the screen is open. False when it was not.
func go_back() -> bool:
	return screen != null and screen.go_back()


func _on_chosen(id: String, tint: int) -> void:
	if _swapping:
		return
	screen.set_busy(true)
	var error := await apply(id, tint)
	screen.set_busy(false)
	if error != "":
		_toast(Tr.t(error), "")
		return
	_free_preview()
	screen.hide_screen()
	if _from_title:
		if main != null and main.title != null:
			main.title.start_new_game()
	elif main != null:
		main.resume()
		var c := cast.find(current_id)
		_toast(Tr.t("char.changed", [Tr.ref(c.name_key)]), Tr.t(c.role_key))


func _on_closed() -> void:
	_free_preview()
	if main == null:
		return
	if _from_title:
		if main.title != null and main.title.visible:
			main.title.show_menu()
	elif main.state == &"paused" and main.pause_menu != null and not main.pause_menu.is_open():
		main.pause_menu.open()


## Play resumed or the title came back while the screen was open (a pad's Start): it goes.
func _on_state(s: StringName) -> void:
	if screen.is_open() and not _swapping and ((s == &"play") or (s == &"title" and not _from_title)):
		_free_preview()
		screen.hide_screen()


func _toast(title: String, detail: String) -> void:
	var layer: MissionsLayer = (main.find_child("MissionsLayer", false, false) as MissionsLayer) if main != null else null
	if layer != null and layer.hud != null:
		layer.hud.toast(title, detail, TOAST_SECONDS)


# --- Preview -----------------------------------------------------------------------------------

## Loads character `id` into the screen's turntable: the cast model with its own idle clip, or the
## hero (no clips in its file) as a HumanFigure on the gaits' idle. One at a time; a pick made while
## one loads wins.
func _show_preview(id: String) -> void:
	_preview_token += 1
	var token := _preview_token
	var c := cast.find(id)
	if c == null:
		return
	screen.set_loading(true)
	var model: Node3D = null
	if c.id == PlayerCast.HERO:
		model = await _hero_preview(c, token)
	else:
		model = await _cast_preview(c, token)
	if model == null:
		return
	if token != _preview_token or not screen.is_open():
		model.queue_free()
		return
	if model is HumanFigure:
		PlayerCast.apply_tint((model as HumanFigure).model, screen.current_tint())
	else:
		PlayerCast.apply_tint(model, screen.current_tint())
	_free_preview()
	if model.get_parent() != null:
		model.get_parent().remove_child(model)
	model.visible = true
	screen.show_model(model)
	_preview_figure = model as HumanFigure


func _hero_preview(c: PlayerCast.Choice, token: int) -> Node3D:
	var f := HumanFigure.new()
	f.name = "HeroPreview"
	f.wants_actions = false
	f.plants_feet = false
	f.visible = false
	add_child(f)
	var error := await f.load_model(c.path, c.height)
	if error != "" or token != _preview_token:
		f.queue_free()
		return null
	# HumanFigure faces -Z; the preview camera looks from +Z.
	f.rotation.y = PI
	return f


func _cast_preview(c: PlayerCast.Choice, token: int) -> Node3D:
	if ThreadedLoads.request(c.path) != OK:
		return null
	while ThreadedLoads.status(c.path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var scene := ThreadedLoads.take(c.path) as PackedScene
	if scene == null or token != _preview_token:
		return null
	return preview_instance(scene, c.height)


## A cast model for the preview: near mesh only, no black vertex colour, `height` metres tall with its
## soles at the origin, playing its own idle. Static so the tests can measure it.
static func preview_instance(scene: PackedScene, height: float) -> Node3D:
	var model := scene.instantiate() as Node3D
	var near: Array[MeshInstance3D] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if String(mi.name).ends_with("_LOD1"):
			mi.get_parent().remove_child(mi)
			mi.free()
		else:
			near.append(mi)
	HumanFigure._strip_vertex_colour(near)
	var box := AABB()
	for i in near.size():
		box = near[i].get_aabb() if i == 0 else box.merge(near[i].get_aabb())
	var s := height / box.size.y if box.size.y > 0.01 else 1.0
	var holder := Node3D.new()
	holder.name = "Preview"
	model.scale = Vector3.ONE * s
	model.position.y = -box.position.y * s
	holder.add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var ap := players[0] as AnimationPlayer
		if ap.has_animation(&"idle"):
			ap.play(&"idle")
	return holder


func _free_preview() -> void:
	_preview_token += 1
	_preview_figure = null
	if screen != null:
		screen.show_model(null)


# --- Cheat (G-1084) ----------------------------------------------------------------------------

## The character LOOK picks: `rest` "" the next after `current`; a number of one or two digits the
## character with that number (1 the hero); otherwise a first name typed or dialled on the keypad.
## Null when nothing matches.
static func cheat_pick(known: PlayerCast, rest: String, current: String) -> PlayerCast.Choice:
	if rest == "":
		return known.next_after(current)
	if rest.is_valid_int() and rest.length() <= 2:
		var n := rest.to_int()
		return known.choices[n - 1] if n >= 1 and n <= known.choices.size() else null
	var want := CheatMatcher.keypad_digits(rest)
	for c in known.choices:
		var name := CheatMatcher.keypad_digits(Tr.lang(c.name_key, "en"))
		if name != "" and name == want:
			return c
	return null


func _cheat(e: CheatEntry) -> String:
	if main == null or main.rig == null:
		return CheatRunner.UNAVAILABLE
	var why := lock_reason(main.rig, _driving(), _railway())
	if why != "":
		return why
	if _swapping:
		return "char.lock.busy"
	var c := cheat_pick(cast, str(e.args.get("rest", "")), current_id)
	if c == null:
		return "char.cheat_unknown"
	main.cheats.runner.detail = Tr.t(c.name_key)
	apply(c.id, current_tint)
	return ""
