class_name HomesLayer
extends Node
## Homes in the city (composition glue, G-233…G-237): the homes for sale on their real streets,
## BUY and ENTER on the ACTION button, the door, the interior and the furnish editor. No rules
## here: they are in `src/homes/` (prices, placement, state, save) and `HomeRules`.
##
## In the game: `add_child(HomesLayer.for_main(self))` once the player is in the city, after the
## `MissionsLayer` (it pays with the missions' money and saves in the same file). Tests call
## `setup(world, rig, session)` on their own ground.
##
## Going in: ENTER opens the door leaf, the player walks to it (their own model and clips), the
## screen fades, the world is suspended (its nodes stop, physics stops, nothing is drawn: no
## traffic, no AI, no streaming), the interior scene is made and the person walks in. Going out
## is the same backwards; the interior is freed. While inside the game's clock keeps running and
## the sound is the quiet interior bed. Inside is a peace zone (`HomeRules`).
##
## The family home the game starts in (G-2500, `HomeListings.starter`) is an owned home like the
## others: GO INSIDE at the content's Home place (`MissionsLayer.enter_place`) walks the player in
## through its door, and its room offers the place's own actions too (CHANGE CLOTHES, the stories),
## besides FURNISH, SLEEP and LEAVE. It has no board on the street and no ENTER button (GO INSIDE is
## its way in).

const INTERIOR := preload("res://src/app/homes_layer/home_interior.tscn")
## Boards are made and shown within this distance of the player, hidden beyond FAR.
const NEAR := 190.0
const FAR := 240.0
## A listing's building is looked up (on a worker) once the player is this near, so far tiles'
## street layouts are not built for it at the start.
const RESOLVE_NEAR := 450.0
const WALK_TIMEOUT := 3.5
const FADE := 0.35

signal entered(home_id: String)
signal left(home_id: String)

var data: HomeData
var state: HomeState = HomeState.new()
var sites: Dictionary[String, HomeSite] = {}
var views: Dictionary[String, HomeSiteView] = {}
var world: CityWorld = null
var rig: PlayerRig = null
var session: MissionSession = null
var driving: Driving = null
var interior: HomeInterior = null
var hud: HomeHud = null
var editor: HomeEditor = null
## &"street", &"entering", &"inside", &"leaving".
var phase: StringName = &"street"
## Only offers BUY and ENTER while true (play, not the title or a menu).
var active: bool = true
## The police stars now (the combat runtime sets this; 0 until a wanted level is wired).
var wanted_stars: Callable = Callable()
var ready_to_use: bool = false
var editing: bool = false
## True while the player is only visiting a home they do not own (free, nothing saved as owned).
var visiting: bool = false
var selected: PlacedProp = null
## The missions' layer (money, the place actions, the stories), when in the game.
var missions: MissionsLayer = null
## The game's date for the calendars: () -> Vector2i(day of the month, month). Unset: the flood
## layer's monsoon calendar in the game, or the life rules' day counted from 1 November.
var date_source: Callable = Callable()
## A place action to run once the player is back on the street (a story chosen inside).
var _after_leave: String = ""

var _main: Node = null
var _source: Callable
var _site: HomeSite = null
var _visit_home: OwnedHome = null
var _timer: float = 0.0
var _since_view: float = 99.0
var _fade: ColorRect
var _fade_layer: CanvasLayer
var _world_mode: Node.ProcessMode = Node.PROCESS_MODE_PAUSABLE
## The street's 3D nodes hidden one by one while inside (`_hide_world`).
var _hidden: Array[Node3D] = []
var _busy: bool = false
var _pending: Dictionary[String, BackgroundTask] = {}
var _missing: Dictionary[String, bool] = {}
var _since_resolve: float = 99.0


func _init() -> void:
	name = "HomesLayer"
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the player and driving in each step.
	process_physics_priority = 12


static func for_main(main: Node) -> HomesLayer:
	var layer := HomesLayer.new()
	layer._main = main
	return layer


func _ready() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 20
	_fade_layer.name = "Fade"
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	_fade_layer.add_child(_fade)
	add_child(_fade_layer)
	if _main != null:
		_attach_main()


func _attach_main() -> void:
	var w: Variant = _main.get(&"world")
	var r: Variant = _main.get(&"rig")
	var ml := _main.find_child("MissionsLayer", false, false) as MissionsLayer
	setup(w as CityWorld, r as PlayerRig, ml.session if ml != null else null)
	attach_missions(ml)
	if _main.has_signal(&"state_changed"):
		_main.connect(&"state_changed", func(s: StringName) -> void: active = (s == &"play"))
	var t: Variant = _main.get(&"title")
	if t is TitleMenu:
		(t as TitleMenu).new_game_requested.connect(new_game)
	active = str(_main.get(&"state")) == "play"


## GO INSIDE at the starting Home walks into its room (G-2500); its actions go through `ml`.
func attach_missions(ml: MissionsLayer) -> void:
	missions = ml
	if ml != null:
		ml.enter_place = enter_place


## Wires the layer to the city, the player and the missions' session (money and save file), and
## starts reading the data and finding the buildings on a worker thread.
func setup(city: CityWorld, player: PlayerRig, sess: MissionSession) -> void:
	world = city
	rig = player
	session = sess
	_source = rig.controls.action_context.add_source(_street_source)
	_prepare.call_deferred()


func _prepare() -> void:
	data = await BackgroundTask.start(HomeData.load_all).finish(get_tree())
	if data.error() != "":
		push_error("homes: %s" % data.error())
		return
	state = HomeState.from_save(session.store.section(HomeState.SAVE_KEY) if session != null else null, data)
	ready_to_use = true


## Finds a listing's building and door now (awaits the worker); null when it is not in the data.
## The game does this by itself as the player comes near; tools and tests ask for it.
func resolve_now(listing_id: String) -> HomeSite:
	if sites.has(listing_id):
		return sites[listing_id]
	var l := data.listings.get_listing(listing_id)
	if l == null:
		return null
	var task: BackgroundTask = _pending.get(listing_id)
	if task == null:
		task = _resolve_task(l)
		_pending[listing_id] = task
	await task.finish(get_tree())
	_collect()
	return sites.get(listing_id)


## Takes in the lookups that have finished; starts the next one for a listing that has come near.
func _collect() -> void:
	for id: String in _pending.keys():
		var t: BackgroundTask = _pending[id]
		if not t.is_done():
			continue
		_pending.erase(id)
		var s := t.result() as HomeSite
		if s != null:
			sites[id] = s
		else:
			_missing[id] = true
			push_warning("homes: %s is not in the world data; skipped" % id)


func _resolve_step() -> void:
	_collect()
	if not _pending.is_empty():
		return
	var at := player_world()
	for l in data.listings.all():
		if sites.has(l.id) or _missing.has(l.id):
			continue
		if at.distance_to(l.at) <= RESOLVE_NEAR and _city_kit() != null:
			_pending[l.id] = _resolve_task(l)
			return


## The city's chunk kit once streaming has started (null before): the doors go on the footprints the
## city draws (G-2480).
func _city_kit() -> ChunkBuilder.Kit:
	return world.streamer.kit if world != null and world.streamer != null else null


func _resolve_task(l: HomeListing) -> BackgroundTask:
	return BackgroundTask.start(HomeSite.resolve.bind(l, world.source, world.layouts, _city_kit()))


## NEW GAME forgets the homes too (the starting home comes back as it was at the start).
func new_game() -> void:
	state.reset(data)
	for id in views:
		var s := sites[id]
		views[id].show_state(state.owns(id), data.prices.home(s.listing.type_id), data.homes.type_of(s.listing.type_id))


## The starting home's id ("" when the data has none or it is not loaded yet).
func starter_id() -> String:
	return data.listings.starter_id() if data != null else ""


func is_starter(site: HomeSite) -> bool:
	return site != null and site.listing.starter


# --- on the street ----------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not ready_to_use or world == null or rig == null:
		return
	match phase:
		&"street":
			_since_view += dt
			_since_resolve += dt
			if active and _since_resolve >= 1.0:
				_since_resolve = 0.0
				_resolve_step()
			if active and _since_view >= 0.4:
				_since_view = 0.0
				_update_views()
		&"entering":
			_step_entering(dt)


func player_world() -> Vector2:
	return WorldOrigin.to_world(rig.body.global_position)


func _update_views() -> void:
	var at := player_world()
	for id in sites:
		var s := sites[id]
		var d := at.distance_to(s.stand)
		var view: HomeSiteView = views.get(id)
		if d <= NEAR and view == null and world.world_ready_around(s.stand, 40.0):
			view = HomeSiteView.make(s)
			world.add_child(view)
			views[id] = view
			view.show_board(not is_starter(s))
			_show_state(s)
		elif view != null:
			var want := d <= FAR
			if view.visible != want:
				view.visible = want
				view.set_process(want)


func _show_state(s: HomeSite) -> void:
	var view: HomeSiteView = views.get(s.id())
	if view == null:
		return
	var type := data.homes.type_of(s.listing.type_id)
	view.show_state(state.owns(s.id()), data.prices.home(type.id), type)


## The site whose standing spot the player is at, or null.
func site_near() -> HomeSite:
	if not ready_to_use or rig == null:
		return null
	var at := player_world()
	var best: HomeSite = null
	var best_d := INF
	for id in sites:
		var s := sites[id]
		var d := at.distance_to(s.stand)
		if d <= HomeSite.REACH and d < best_d:
			best = s
			best_d = d
	return best


## ActionContext source on the walking controls: BUY (with the price), then ENTER once it is yours.
func _street_source() -> Variant:
	if not active or phase != &"street" or _busy or session == null:
		return null
	if driving == null:
		_find_driving()
	if driving != null and driving.mode() != &"foot":
		return null
	var s := site_near()
	if s == null or is_starter(s):
		# The starting home's way in is GO INSIDE (G-2500).
		return null
	var d := player_world().distance_to(s.stand)
	var go := ActionCandidate.make("ENTER", ActionContext.P_ENTER + 1, d, enter.bind(s))
	if state.owns(s.id()):
		return go
	# Every home can be visited for free; BUY stays on offer beside it (and inside the visit).
	var out: Array[ActionCandidate] = [go, _buy_candidate(s, ActionContext.P_ENTER, d)]
	return out


func _buy_candidate(s: HomeSite, priority: int, d: float) -> ActionCandidate:
	var price := data.prices.home(s.listing.type_id)
	var c := ActionCandidate.make("BUY · ₹%s" % MissionSession.rupees(price), priority, d, buy.bind(s))
	c.enabled = session != null and session.runner.balance() >= price
	return c


func _find_driving() -> void:
	if _main != null:
		var pw: Variant = _main.get(&"play_wiring")
		if pw is PlayWiring:
			driving = (pw as PlayWiring).driving


func buy(s: HomeSite) -> HomeResult:
	var r := state.buy(s.listing, session.runner.balance(), data)
	if not r.ok:
		_notice(r.reason, r.reason_ta, "You have ₹%s." % MissionSession.rupees(session.runner.balance()))
		return r
	session.runner.charge(-r.delta)
	_show_state(s)
	save()
	if visiting and interior != null and _site == s:
		# Bought during the visit: the same room is now theirs, with the editor and the wallet.
		visiting = false
		_visit_home = null
		editor = state.editor(s.id(), data)
		interior.home = state.get_home(s.id())
		interior.editor = editor
		interior.rebuild()
		if hud != null:
			hud.set_wallet(session.runner.balance())
			_refresh_tools()
	var type := data.homes.type_of(s.listing.type_id)
	_notice("You bought the %s in %s · %s வாங்கினீர்கள்" % [type.en, s.listing.area_en, type.ta], "", "₹%s paid. Press ENTER." % MissionSession.rupees(-r.delta))
	Sound.cue("cash")
	return r


func _notice(title: String, title_ta: String, detail: String) -> void:
	if session != null:
		session.notice.emit(title if title_ta == "" else "%s · %s" % [title, title_ta], detail, 4.0)


## Writes the homes' section and the game's progress (the safe save point).
func save() -> void:
	if session == null:
		return
	session.store.set_section(HomeState.SAVE_KEY, state.to_save())
	session.save(GameLoop.clock.hour)


# --- going in -----------------------------------------------------------------------------------

## GO INSIDE at a content place (`MissionsLayer.enter_place`): the starting Home is its room
## (G-2500). False (the place's dialog opens instead) for any other place, before the data is read,
## while the home's building is not found yet, or when the save is from a newer game.
func enter_place(place_id: String) -> bool:
	if not ready_to_use or place_id != starter_id() or not state.owns(place_id):
		return false
	var s: HomeSite = sites.get(place_id)
	if s == null:
		return false
	if phase == &"street" and not _busy:
		enter(s)
	return true


func enter(s: HomeSite) -> void:
	if phase != &"street" or _busy:
		return
	var on_foot := driving == null or driving.mode() == &"foot"
	var stars: float = float(wanted_stars.call()) if wanted_stars.is_valid() else 0.0
	var problem := HomeRules.entry_problem(stars, on_foot)
	if problem != "":
		_notice(problem, HomeRules.entry_problem_ta(stars, on_foot), "")
		return
	_site = s
	visiting = not state.owns(s.id())
	_visit_home = null
	if visiting:
		# A plain, unfurnished room of the home's type: nothing of it is kept or saved.
		_visit_home = OwnedHome.new()
		_visit_home.listing_id = s.id()
		_visit_home.type_id = s.listing.type_id
		_visit_home.wall = data.homes.type_of(s.listing.type_id).wall
	phase = &"entering"
	_timer = 0.0
	rig.reads_devices = false
	rig.controls.release_all()
	var view: HomeSiteView = views.get(s.id())
	if view != null:
		view.open_door(true)


func _step_entering(dt: float) -> void:
	_timer += dt
	var at := player_world()
	var to := _site.door - at
	var yaw := atan2(-to.x, -to.y)
	rig.body.input = PlayerInput.make(Vector2(0.0, 0.5), yaw, false, false)
	rig.camera.yaw = lerp_angle(rig.camera.yaw, yaw, minf(1.0, 3.0 * dt))
	# The door's leaf needs a moment to swing before anyone walks through it.
	if _timer < 0.7:
		rig.body.input = PlayerInput.new()
		return
	if to.length() < 0.5 or _timer > WALK_TIMEOUT:
		phase = &"inside"
		rig.body.input = PlayerInput.new()
		_go_inside.call_deferred()


func _go_inside() -> void:
	_busy = true
	await _fade_to(1.0)
	if not visiting:
		state.current = _site.id()
	_suspend_world()
	var home := _home()
	editor = _editor_for(home)
	interior = INTERIOR.instantiate() as HomeInterior
	add_child(interior)
	interior.hour = GameLoop.clock.hour
	interior.setup(data, home, editor)
	var day := date_now()
	interior.set_date(day.x, day.y)
	interior.attach_figure(rig.body.figure)
	interior.door_open = 1.0
	interior.door_want = 1.0
	interior.floor_tapped.connect(_on_floor_tapped)
	interior.camera.make_current()
	_make_hud()
	if _main != null and _main.has_method(&"set_home"):
		_main.call(&"set_home", true)
		# The state change re-applies the performance switches, which show the parked vehicles again.
		_hide_world()
	Sound.suspend()
	Sound.active = true
	Sound.set_place(INF, 0.08, true)
	editing = false
	selected = null
	interior.walk_in()
	await _fade_to(0.0)
	_busy = false
	entered.emit(_site.id())


## The home being used: the owned one, or the visit's plain room.
func _home() -> OwnedHome:
	return _visit_home if visiting else state.get_home(_site.id())


func _editor_for(h: OwnedHome) -> HomeEditor:
	if not visiting:
		return state.editor(_site.id(), data)
	return HomeEditor.make(HomeRoom.make(data.homes.type_of(h.type_id), h.extensions), data.props, data.prices, h.items)


func _make_hud() -> void:
	hud = HomeHud.new()
	add_child(hud)
	hud.bind(data)
	var type := data.homes.type_of(state.get_home(_site.id()).type_id)
	if is_starter(_site):
		hud.set_home(_site.listing.area_en, _site.listing.area_ta)
	else:
		hud.set_home(type.en, type.ta)
	for key: String in ["home.clothes", "home.stories", "home.tv_on", "home.tv_off"]:
		hud.set_tamil(Tr.lang(key, "en"), Tr.lang(key, "ta"))
	hud.choice_picked.connect(_on_choice)
	hud.set_wallet(session.runner.balance() if session != null else 0)
	hud.set_clock(GameLoop.clock.text())
	hud.leave_pressed.connect(leave)
	hud.furnish_toggled.connect(set_editing)
	hud.prop_armed.connect(_on_armed)
	hud.rotate_pressed.connect(rotate_selected)
	hud.remove_pressed.connect(remove_selected)
	hud.clear_pressed.connect(clear_room)
	hud.extend_pressed.connect(extend_room)
	hud.wall_chosen.connect(set_wall)
	hud.kolam_pressed.connect(toggle_kolam)
	hud.context.add_source(_inside_source)
	_refresh_tools()


func _suspend_world() -> void:
	# `_process` already disables the world once the phase is "inside", during the fade before this
	# runs: keep the mode it had before, or leaving would restore DISABLED and the street stays off.
	if world.process_mode != Node.PROCESS_MODE_DISABLED:
		_world_mode = world.process_mode
	world.process_mode = Node.PROCESS_MODE_DISABLED
	_hide_world()
	PhysicsServer3D.set_active(false)


func _resume_world() -> void:
	PhysicsServer3D.set_active(true)
	world.process_mode = _world_mode
	world.visible = true
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()


## Hides the street. `world.visible = false` alone is not enough: the streamed chunks hang under
## `ChunkStreamer`, a plain Node, and Node3D visibility does not pass through a Node that is not a
## Node3D, so every chunk near the player stayed drawn around the room (the street seen through the
## starting home, G-2503). Each Node3D under such a Node is hidden itself and shown again on leaving.
func _hide_world() -> void:
	world.visible = false
	_hide_under_plain(world)
	# The homes' street doors and boards are this layer's own, not the city's.
	for id in views:
		if views[id].visible:
			views[id].visible = false
			_hidden.append(views[id])


func _hide_under_plain(node: Node) -> void:
	for child in node.get_children():
		if node is not Node3D and child is Node3D:
			var n := child as Node3D
			if n.visible:
				n.visible = false
				_hidden.append(n)
		_hide_under_plain(child)


func in_home() -> bool:
	return interior != null


# --- inside -------------------------------------------------------------------------------------

## SLEEP and FURNISH always, LEAVE at the door (the interior's ActionContext).
func _inside_source() -> Variant:
	if phase != &"inside" or _busy or interior == null:
		return null
	var out: Array[ActionCandidate] = []
	if visiting:
		out.append(_buy_candidate(_site, 12, 0.0))
	else:
		var cot_near := _near_prop("cot")
		out.append(ActionCandidate.make("FURNISH", 12, 0.0, set_editing.bind(true)))
		out.append(ActionCandidate.make("SLEEP", 30 if cot_near else 11, 0.0, sleep))
		if is_starter(_site) and missions != null:
			# The Home's own actions (G-2500), as its dialog had them.
			out.append(ActionCandidate.make(Tr.lang("home.clothes", "en"), 10, 0.0, change_clothes))
			if not story_rows().is_empty():
				out.append(ActionCandidate.make(Tr.lang("home.stories", "en"), 9, 0.0, open_stories))
		if interior.has_tv():
			out.append(ActionCandidate.make(Tr.lang("home.tv_off" if interior.tv_on else "home.tv_on", "en"), 8, 0.0, toggle_tv))
	if interior.near_door():
		out.append(ActionCandidate.make("LEAVE", ActionContext.P_ENTER + 20, 0.0, leave))
	return out


func _near_prop(prop_id: String) -> bool:
	for it in _home().items:
		if it.k == prop_id and Vector2(float(it.x) + 1.0, float(it.z) + 1.0).distance_to(interior.walker.position) <= 2.2:
			return true
	return false


## CHANGE CLOTHES in the starting home: the place's own action (the next outfit, on the model).
func change_clothes() -> void:
	if _busy or phase != &"inside" or missions == null:
		return
	var out := missions.do_place_action(starter_id(), "clothes")
	hud.toast(str(out.get("message", "")), "", 3.5)


## The stories the starting home offers now: [{id, en, ta}] (the place's story and activity rows).
func story_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if session == null:
		return out
	for r in session.place_actions(starter_id(), GameLoop.clock.hour):
		var id := str(r["id"])
		if id.begins_with("story:") or id.begins_with("activity:"):
			out.append({"id": id, "en": str(r.get("label", "")), "ta": str(r.get("detail", ""))})
	return out


func open_stories() -> void:
	if _busy or phase != &"inside":
		return
	hud.show_choices(Tr.line("home.stories_title"), story_rows())


## A story chosen inside: the player goes out to play it (it starts on the street, as it did from
## the Home's dialog).
func _on_choice(id: String) -> void:
	if phase != &"inside" or _busy:
		return
	_after_leave = id
	leave()


func toggle_tv() -> void:
	if interior != null:
		interior.set_tv(not interior.tv_on)


## The game's date: (day of the month, month 1 to 12).
func date_now() -> Vector2i:
	if date_source.is_valid():
		return date_source.call() as Vector2i
	var cal: MonsoonCalendar = null
	if _main != null:
		var f: Variant = _main.get(&"flood")
		if f is FloodLayer:
			cal = (f as FloodLayer).calendar
	if cal == null:
		cal = MonsoonCalendar.new()
		cal.days = session.life.day() if session != null else 0
	return Vector2i(cal.day_of_month(), cal.month())


func _process(_dt: float) -> void:
	# Belt and braces (owner, 30 Nov 2026: footage showing the street through the room): whatever
	# else might show or re-enable the world while the player is inside, put it back every frame,
	# not only once when going in.
	if phase == &"inside" and world != null:
		if world.visible:
			_hide_world()
		if world.process_mode != Node.PROCESS_MODE_DISABLED:
			world.process_mode = Node.PROCESS_MODE_DISABLED
	if interior == null or hud == null:
		return
	hud.set_clock(GameLoop.clock.text())
	var day := date_now()
	interior.set_date(day.x, day.y)
	if not _busy and phase == &"inside" and Input.is_action_just_pressed(&"player_action"):
		hud.context.trigger()


func set_editing(on: bool) -> void:
	if interior == null or _busy or (visiting and on):
		return
	editing = on
	selected = null
	interior.show_selection(null)
	interior.view_shift = 1.0 if on else 0.0
	hud.set_editing(on)
	hud.set_kolam(_home().kolam)
	_refresh_tools()
	if on:
		hud.show_hint("Pick a piece, then tap the floor · ஒரு பொருளைத் தேர்ந்து தரையைத் தொடவும்")


func _on_armed(prop_id: String) -> void:
	selected = null
	interior.show_selection(null)
	_refresh_tools()
	if prop_id == "":
		hud.show_hint("Pick a piece, then tap the floor · ஒரு பொருளைத் தேர்ந்து தரையைத் தொடவும்")
		return
	var def := data.props.get_prop(prop_id)
	var how := "tap the floor" if def.kind == PropDef.FLOOR else ("tap the floor near a wall; it hangs on the nearest wall" if def.kind == PropDef.WALL else "tap the floor; it hangs from the ceiling above")
	hud.show_hint("%s · %s · ₹%d: %s" % [def.en, def.ta, data.prices.prop(prop_id), how])


func _on_floor_tapped(point: Vector2) -> void:
	if _busy or phase != &"inside":
		return
	var cell := editor.room.cell_at(point)
	if not editing:
		interior.walk_to(point)
		return
	if hud.armed != "":
		var r := editor.place(hud.armed, cell, session.runner.balance())
		if r.ok:
			_pay(r.delta)
			selected = r.item
			interior.rebuild_furniture()
			interior.show_selection(selected)
			save()
			Sound.cue("chime")
		else:
			hud.toast(r.reason, r.reason_ta)
		_refresh_tools()
		return
	var hit := editor.item_at(cell)
	if hit == null and selected != null:
		# A tap on an empty spot moves the selected piece there, free (G-2501).
		var moved := editor.move(selected, cell)
		if moved.ok:
			interior.rebuild_furniture()
			interior.show_selection(selected)
			save()
		else:
			hud.toast(moved.reason, moved.reason_ta)
		_refresh_tools()
		return
	if hit != null and hit == selected:
		hit = null
	selected = hit
	interior.show_selection(hit)
	_refresh_tools()
	if hit != null:
		hud.show_hint(Tr.line("home.move_hint"))
	elif editing:
		interior.walk_to(point)


func _pay(delta: int) -> void:
	if session == null:
		return
	if delta < 0:
		session.runner.charge(-delta)
	elif delta > 0:
		session.runner.earn(delta)
	hud.set_wallet(session.runner.balance())


func _refresh_tools() -> void:
	if hud == null:
		return
	var def: PropDef = null if selected == null else data.props.get_prop(selected.k)
	hud.set_selection(selected != null, def != null and def.kind == PropDef.FLOOR)
	var cost := -1 if visiting else state.extension_cost(_site.id(), data)
	if cost < 0:
		hud.set_extension("FULL", "முழுமை", false)
	else:
		hud.set_extension("ROOM +₹%s" % MissionSession.rupees(cost), "அறை +", true)


func rotate_selected() -> void:
	if selected == null or editor == null:
		return
	var r := editor.rotate(selected)
	if r.ok:
		interior.rebuild_furniture()
		interior.show_selection(selected)
		save()
	else:
		hud.toast(r.reason, r.reason_ta)


func remove_selected() -> void:
	if selected == null or editor == null:
		return
	var r := editor.remove(selected)
	if r.ok:
		_pay(r.delta)
		selected = null
		interior.show_selection(null)
		interior.rebuild_furniture()
		save()
		if r.delta > 0:
			hud.toast("Removed. You got ₹%d back." % r.delta, "அகற்றப்பட்டது. ₹%d திரும்பக் கிடைத்தது." % r.delta)
		else:
			hud.toast(Tr.lang("home.removed_gift", "en"), Tr.lang("home.removed_gift", "ta"))
	_refresh_tools()


func clear_room() -> void:
	if editor == null or editor.items.is_empty():
		return
	var r := editor.clear()
	_pay(r.delta)
	selected = null
	interior.show_selection(null)
	interior.rebuild_furniture()
	save()
	hud.toast("Cleared. You got ₹%d back." % r.delta, "அனைத்தும் அகற்றப்பட்டது. ₹%d திரும்பக் கிடைத்தது." % r.delta)
	_refresh_tools()


func extend_room() -> void:
	if visiting:
		return
	var id := _site.id()
	var r := state.extend(id, session.runner.balance(), data)
	if not r.ok:
		hud.toast(r.reason, r.reason_ta)
		return
	_pay(r.delta)
	editor = state.editor(id, data)
	interior.editor = editor
	interior.rebuild()
	selected = null
	interior.show_selection(null)
	save()
	hud.toast("You built a new room for ₹%d." % -r.delta, "புதிய அறை கட்டப்பட்டது: ₹%d." % -r.delta)
	_refresh_tools()


func set_wall(colour: String) -> void:
	if not visiting and state.set_wall(_site.id(), colour):
		interior.rebuild()
		save()


func toggle_kolam() -> void:
	if visiting:
		return
	var h := state.get_home(_site.id())
	state.set_kolam(_site.id(), not h.kolam)
	interior.rebuild()
	hud.set_kolam(h.kolam)
	save()


## SLEEP: the night passes until morning, health is restored and the game is saved (the life
## rules' own sleep, the same as the family home's).
func sleep() -> void:
	if _busy or phase != &"inside" or visiting:
		return
	_busy = true
	await _fade_to(1.0, 0.6)
	session.store.set_section(HomeState.SAVE_KEY, state.to_save())
	var out := session.do_place("home", "sleep", GameLoop.clock.hour)
	GameLoop.clock.hour = GameLoop.clock.hour + float(out.get("hours", 0.0))
	save()
	interior.set_hour(GameLoop.clock.hour)
	await _fade_to(0.0, 0.6)
	hud.toast("You sleep until morning and wake rested. Game saved.", "காலை வரை நன்றாகத் தூங்கினீர்கள். விளையாட்டு சேமிக்கப்பட்டது.", 4.0)
	_busy = false


# --- going out ----------------------------------------------------------------------------------

## The way back: the back button closes the editor first, then leaves.
func back() -> void:
	if editing:
		set_editing(false)
	else:
		leave()


func leave() -> void:
	if phase != &"inside" or _busy or interior == null:
		return
	phase = &"leaving"
	_leave_async()


func _leave_async() -> void:
	_busy = true
	if editing:
		set_editing(false)
	interior.input_enabled = false
	interior.walk_out()
	var waited := 0.0
	while not interior.walker.arrived() and waited < 8.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await _fade_to(1.0)
	save()
	var id := _site.id()
	var figure := interior.detach_figure()
	figure.reparent(rig.body, false)
	figure.position = Vector3.ZERO
	figure.rotation.y = 0.0
	interior.queue_free()
	interior = null
	visiting = false
	_visit_home = null
	hud.queue_free()
	hud = null
	_resume_world()
	rig.camera.camera.make_current()
	rig.place(WorldOrigin.to_scene(_site.stand, _site.ground_y + 0.05), _site.yaw_out)
	# The view looks at the house, the player coming out of the door towards it: behind a player
	# facing the street the camera would sit in the building (G-2503), where the drawn wall can be in
	# front of the city's collider (the starting home's is 0.4 m) and the camera's sweep never meets it.
	rig.camera.yaw = _site.yaw_in
	rig.camera.snap()
	rig.reads_devices = true
	var view: HomeSiteView = views.get(id)
	if view != null:
		view.open_door(true)
	if _main != null and _main.has_method(&"set_home"):
		_main.call(&"set_home", false)
	Sound.suspend()
	Sound.active = true
	Sound.set_place(INF, 0.5, false)
	phase = &"street"
	_since_view = 99.0
	await _fade_to(0.0)
	_busy = false
	left.emit(id)
	if _after_leave != "" and missions != null:
		# The story chosen inside starts now, on the street (G-2500).
		var action := _after_leave
		_after_leave = ""
		missions.do_place_action(id, action)
	# The door swings shut behind the player.
	await get_tree().create_timer(1.2).timeout
	if view != null and is_instance_valid(view) and phase == &"street":
		view.open_door(false)


func _fade_to(alpha: float, seconds: float = FADE) -> void:
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_fade, "modulate:a", alpha, seconds)
	await tween.finished


func _exit_tree() -> void:
	# Never leave the physics server off if the layer goes while the player is inside.
	if interior != null:
		PhysicsServer3D.set_active(true)
