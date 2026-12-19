class_name Main
extends Node
## The composition root (like `apps/game/src/Game.ts`): wires the systems and runs the game
## flow, loading screen → title menu → play. No gameplay logic lives here.
##
## Loading runs the real steps in order, each on a worker thread (`BackgroundTask`) with a
## frame between steps so the loading screen is drawn; a failed step shows TRY AGAIN / CLOSE.
## The launch argument `--start=play` (after `--`) skips the title menu, for tests and the
## emulator smoke run, like `?start=play` in the Three.js game.
##
## Lines starting with "[boot]" go to stdout (logcat tag `godot` on Android): the CI smoke
## test waits for "[boot] play".

signal state_changed(state: StringName)
## Every loading step and the warm-up are done (on a phone some finish behind the title, G-1154).
signal loading_finished
## Parking, driving, combat and transit are in: with `early_play`, PLAY needs no more (G-1483).
signal essentials_ready

const CITY := "res://src/game_world/city/city_world.tscn"
const STEPS: PackedStringArray = ["Reading the map of Chennai", "Reading the streets", "Building the streets around you", "Parking the vehicles", "Running the trains"]
## Longest wait for the ground's collider, in physics frames (game time, not wall clock).
const GROUND_WAIT_FRAMES := 120
## On a phone, step 3 waits only for the streets within this of the start, metres (G-1154).
const START_RADIUS_PHONE := 40.0
## With `background_steps`, the title shows after this many steps and the rest run behind it.
const FIRST_BACKGROUND_STEP := 3

## &"loading", &"failed", &"title", &"play" or &"paused".
var state: StringName = &"loading"
## The regional world (format 2, `world/`) when it is installed, else today's files (format 1);
## `--world=v1` after `--` forces format 1 for comparison (G-56).
var source: WorldSource = _default_source()
var world: CityWorld = null
## The player on foot, placed on loaded ground at the start (Player's G-67).
var rig: PlayerRig = null
## Driving, parked vehicles, sounds, day and night round the player (`PlayWiring`).
var play_wiring: PlayWiring = null
## The pause menu and the PAUSE button (built here, shown in play).
var pause_menu: PauseMenu = null
## Homes for sale, BUY and ENTER, the interior and the furnish editor (G-233…G-237).
var homes: HomesLayer = null


## Traffic, walkers and crowds round the player (G-120…G-128).
var life: CityLife = null
## The suburban railway, the MRTS and the trains at Chennai Central (G-320…G-334).
var railway: Railway = null
## Taking over traffic cars, autos and bikes on foot (G-300); the ACTION button's TAKE OVER.
var carjacking: Carjacking = null
## The heritage journal, the temple visit, the peace zones and swimming (G-480…G-489).
var culture: CultureWiring = null
## People and traffic riders react to being hit by the player's vehicle (G-362, G-363).
var street_reactions: StreetReactions = null
## Health, fights, weapons, gangs, the wanted level and the police (G-410…G-429).
var combat: CombatWiring = null
## The live city behind the title: camera drift, chip, lightning (G-164). Made at the end of loading.
var title_wiring: TitleWiring = null
## The title camera tours a faraway spot (needs a display; headless runs stay with the player).
var title_tour: bool = DisplayServer.get_name() != "headless"
## The launch's seed for the spot (`-1`: the clock), and a spot forced by a tool or test.
var title_seed: int = -1
var title_spot: StringName = &""
## Quality, overlay, perf log, feature switches (`PerfWiring`).
var perf: PerfWiring = null
## Route buses, the passenger ride and boarding, the stations (`TransitLayer`, G-214…G-219, G-520).
var transit: TransitLayer = null
## The bus route and train side jobs, stealing a bus (`TransitJobsLayer`, G-615…G-619).
var transit_jobs: TransitJobsLayer = null
## Tea kadais, messes, markets, beach stalls, bus stands and parks with their people and goods (G-550…G-555).
var places: PlacesLayer = null
var hill: HillWiring = null
## Road works sites, their people and closed lanes (G-635…G-639).
var works: RoadWorksLayer = null
## Police stations at the map's police points, their racks and checkpoints (G-915…G-917).
var stations: PoliceStationLayer = null
## Benches, bins, cones, guard rails and water drums along the streets (G-918).
var dressing: StreetDressingLayer = null
## The monsoon flood: rising water, wading, rescue and damaged roads (G-1430…G-1433).
var flood: FloodLayer = null
## Dogs and ponies on the beaches (G-556).
var animals: BeachAnimals = null
## The SAVES screen opened for loading (`open_saves`, G-1163); made on first use.
var saves: SavesScreen = null
## The slot CONTINUE must load first (-1: none, it plays the live file), from `title_summary`.
var _continue_slot: int = -1
## Starts the game again from the live save after a LOAD (the whole scene reloads); tests replace it.
var reload_game: Callable = func() -> void: _restart_from_save(get_tree())
## Cheat codes: the console, the pause menu's CHEAT CODES row and the handlers (G-940).
var cheats: CheatsWiring = null
## Who the player is: CHARACTER from NEW GAME and the pause menu, the LOOK cheat, the save (G-1080…G-1084).
var character: CharacterWiring = null
## The beach animals are drawn only when this is on (G-675: on, with the realistic models).
const ANIMALS_ON := true
## The opening film: the dark title, the crane down the street, the settle behind the player (G-985).
var intro: IntroWiring = null
## Watches for a stalled main loop while loading (see `_watch_frames`).
var _watchdog: Thread = null
var _watching: bool = false
## Unfinished starts and the safe start, the renderer fallback (G-1021, G-1022); `BootLog` keeps the timings (G-1020).
var boot: BootGuard = null
## The guard changes this start only on phones (or with `--boot-guard`): a desktop run killed while
## loading must not turn other tools' next run into a safe one. Tests set it before `_ready`.
var boot_guard_enabled: bool = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--boot-guard")
## The later loading steps run behind the title (G-1154): on phones, or with `-- --background-steps`.
## Ignored with `--start=play`. Tests set it before `_ready`.
var background_steps: bool = phone_start() or OS.get_cmdline_user_args().has("--background-steps")
## True once every step and the warm-up are done (`loading_finished`).
var loading_done: bool = false
## Phones (G-1483): PLAY pressed behind the title waits only for the essentials (`essentials_ready`:
## parking, driving, combat, transit); places, road works, stations, the trains and the shader
## warm-up finish during play, each following the state it is made in. Tests set it before `_ready`.
var early_play: bool = phone_start()
var essentials_done: bool = false
## One fixed start (world metres) instead of a random one: `-- --start-at=X,Z`, so start-up timings
## compare run to run; tests set it before `_ready`. (INF, INF): none.
var start_at: Vector2 = start_at_arg()
## Seconds from the process start to the first title or play (0 until then), for the Settings row.
var boot_seconds: float = 0.0
## The heartbeat of the step running now (`_beat`); a new step or the end of loading stops it.
var _beat_token: int = 0

@onready var loading: LoadingScreen = $LoadingScreen
@onready var title: TitleMenu = $TitleMenu
@onready var hud: DebugHud = $DebugHud


func _ready() -> void:
	# The start's log and the unfinished-start guard before anything else (G-1020, G-1021).
	_open_boot()
	# The menus and Back keep working while the world is paused; the world itself pauses.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The saved language first: every screen below is built in it (G-441).
	LanguageSettings.shared().apply()
	Tr.bus.changed.connect(_on_language)
	_add_pause_menu()
	# The whole game on a gamepad (G-721…G-727): menus, map, phone, cab, look back, hot-plug.
	add_child(GamepadWiring.make(self))
	# Quality presets, the performance overlay, the perf log and the feature switches (G-250…).
	perf = PerfWiring.attach(self)
	add_child(perf)
	# The benchmark's Settings row and launch flag (G-400); nothing else of it runs until started.
	BenchmarkWiring.attach(self)
	if not PerfWiring.title_tour_allowed():
		title_tour = false
	# The opening film is the loading screen and ends behind the player (G-985); its Settings row.
	intro = IntroWiring.attach(self)
	_apply_safe_start()
	_add_boot_rows()
	title.visible = false
	hud.visible = false
	loading.retry_requested.connect(_load)
	loading.close_requested.connect(quit)
	# CONTINUE loads the latest slot first when the live file holds no game (G-1163); NEW GAME never does.
	title.new_game_requested.connect(func() -> void: _continue_slot = -1)
	title.play_requested.connect(_on_title_play)
	title.quit_requested.connect(quit)
	print("[boot] %s, renderer %s" % [Engine.get_version_info().string, RenderingServer.get_current_rendering_method()])
	_load.call_deferred()


## The phone's way to start (G-1154, G-1481): title after step 3, a 40 m first ring, chunks shown at
## their quick level first. On phones (`mobile` feature), or on a desktop with `-- --phone-start` to
## measure it there; desktops otherwise start as on 6 Dec (owner's rule of 7 Dec).
static func phone_start() -> bool:
	return OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--phone-start")


## The start given with `-- --start-at=X,Z` (world metres), or (INF, INF) when there is none.
static func start_at_arg() -> Vector2:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--start-at="):
			var parts := a.trim_prefix("--start-at=").split(",")
			if parts.size() == 2 and parts[0].is_valid_float() and parts[1].is_valid_float():
				return Vector2(parts[0].to_float(), parts[1].to_float())
	return Vector2(INF, INF)


static func _default_source() -> WorldSource:
	if RegionalWorldSource.available() and not OS.get_cmdline_user_args().has("--world=v1"):
		return RegionalWorldSource.new()
	return FileWorldSource.new()


## The language changed: the title's rows say the save's line in the new language.
func _on_language() -> void:
	if title != null and title.visible:
		title.set_save(title_summary())


func _set_state(next: StringName) -> void:
	state = next
	# The time of day moves only in a game (loading took ~26 game minutes of golden hour, 27 Nov).
	GameLoop.clock_running = next != &"loading" and next != &"title" and next != &"failed"
	print("[boot] %s" % next)
	BootLog.mark("state %s" % next)
	if boot != null and (next == &"failed" or loading_done):
		boot.reached(next)
	if boot_seconds == 0.0 and (next == &"title" or next == &"play"):
		boot_seconds = Time.get_ticks_msec() / 1000.0
	state_changed.emit(next)


func _load() -> void:
	_set_state(&"loading")
	loading_done = false
	Sound.set_loading_music(true, 0.44)
	loading.visible = true
	loading.set_steps(STEPS)
	var started := Time.get_ticks_msec()
	_start_watchdog()
	var to_play := OS.get_cmdline_user_args().has("--start=play")
	# On a phone the title comes after the streets, the player and the people (G-1154); parking,
	# combat, transit, places, works, stations, the trains and the shader warm-up finish behind it.
	var early := background_steps and not to_play
	var first_late := FIRST_BACKGROUND_STEP if early else STEPS.size()
	if not await _run_steps(0, first_late, started):
		return
	if early:
		_mark("title before the rest of loading (steps %d-%d in the background)" % [first_late + 1, STEPS.size()])
		await _show_first_title()
		if not await _run_steps(first_late, STEPS.size(), started):
			return
		await _warm_up()
		# Systems made behind the title follow the state they were made in.
		_set_controls(state == &"play")
		_finish_loading()
		return
	await _warm_up()
	if not to_play:
		_mark("title spot begins (tour %s)" % title_tour)
		await _prepare_title()
		_mark("title spot ready")
	_finish_loading()
	loading.visible = false
	_set_credits()
	if to_play:
		play()
	else:
		show_title()


## Runs loading steps `from` up to (not including) `to`; false when one failed (the failure screen
## is up and the state is &"failed").
func _run_steps(from: int, to: int, started: int) -> bool:
	for i in range(from, to):
		loading.begin_step(i)
		_mark("step %d/%d begins: %s" % [i + 1, STEPS.size(), STEPS[i]])
		if boot != null:
			boot.note_stage(STEPS[i])
		_beat(i)
		await get_tree().process_frame  # let the screen show the step before the work
		var error := await _run_step(i)
		_beat_token += 1
		if error != "":
			_mark("step %d failed: %s" % [i + 1, error])
			printerr("[boot] step %d failed: %s" % [i + 1, error])
			loading.visible = true
			loading.fail(i, error)
			_stop_watchdog()
			_set_state(&"failed")
			# A PLAY waiting for the essentials (G-1483) sees the failure instead of waiting for ever.
			if not essentials_done:
				essentials_ready.emit()
			return false
		loading.finish_step(i)
		_mark("step %d/%d done" % [i + 1, STEPS.size()])
		print("[boot] step %d/%d done: %s (%d ms since start)" % [i + 1, STEPS.size(), STEPS[i], Time.get_ticks_msec() - started])
		await get_tree().process_frame
	return true


## First-use shader compiles (G-346), with the heartbeat: with every segment lit, a phone that
## compiles pipelines for a minute must not look stuck (G-1020).
func _warm_up() -> void:
	_beat(STEPS.size())
	if perf != null:
		_mark("shader warm-up begins")
		await perf.warm_up()
		_mark("shader warm-up done: %s" % str(perf.warmup))


## The title over the streets built so far, while the later steps still run (G-1154).
func _show_first_title() -> void:
	_mark("title spot begins (tour %s)" % title_tour)
	await _prepare_title()
	_mark("title spot ready")
	loading.visible = false
	_set_credits()
	show_title()


func _set_credits() -> void:
	var roads := source.loaded_roads()
	hud.set_world_text(Tr.line("hud.world_text", [_thousands(roads.size()), _thousands(source.chunk_count())]))
	hud.set_credit(source.get_attribution())
	pause_menu.set_credit(source.get_attribution())
	title.set_credits(source.get_attribution(), source.get_data_date(), Sound.library, source.get_data_credits())


func _finish_loading() -> void:
	_beat_token += 1
	_stop_watchdog()
	loading_done = true
	if boot != null and (state == &"title" or state == &"play"):
		boot.reached(state)
	_mark("loading done")
	loading_finished.emit()


## Chooses the title's spot and (with `title_tour`) streams it in, still behind the loading screen.
func _prepare_title() -> void:
	if title_wiring == null:
		title_wiring = TitleWiring.make(world, rig, life, title)
		title_wiring.tour = title_tour and not phone_start()
		add_child(title_wiring)
	var seed_value := title_seed if title_seed >= 0 else int(Time.get_unix_time_from_system())
	await title_wiring.prepare(seed_value, title_spot)


## Runs one loading step; returns "" or what went wrong.
func _run_step(i: int) -> String:
	match i:
		0:
			return await _background(i, Callable(source, &"open_index"))
		1:
			return await _background(i, Callable(source, &"open_roads"))
		2:
			return await _add_city()
		3:
			return await _add_play()
		4:
			return await _add_railway()
	return Tr.t("err.unknown_step", [i])


## Runs a step's work on a worker thread; prints a heartbeat every 5 s while it runs (a slow
## device then shows where it is, the TD-25 lesson). The work returns "" or an error.
func _background(i: int, work: Callable) -> String:
	var task := BackgroundTask.start(work)
	while not task.is_done():
		await get_tree().process_frame
	var result: Variant = task.result()
	if typeof(result) != TYPE_STRING:
		return Tr.t("err.step_stopped", [i + 1])
	return result


## A heartbeat every 5 s while step `i` runs (the TD-25 lesson): a line in the boot log and the
## loading screen's slow line, both naming the last stage reached, so a slow phone shows where it
## is. Stops when `_beat_token` moves on (the step ended).
func _beat(i: int) -> void:
	_beat_token += 1
	var token := _beat_token
	var started := Time.get_ticks_msec()
	while true:
		await get_tree().create_timer(5.0, true, false, true).timeout
		if token != _beat_token or not is_inside_tree():
			return
		var seconds := roundi((Time.get_ticks_msec() - started) / 1000.0)
		var last := BootLog.last_stage
		var what := "step %d" % (i + 1) if i < STEPS.size() else "finishing"
		BootLog.mark("%s still running after %d s (last: %s)" % [what, seconds, last], false)
		loading.show_slow(i, seconds, last)


func _add_city() -> String:
	if world != null:
		return ""
	# The traffic and cast models are asked for now, so they load while the city is set up and its
	# first streets build (G-1482); CityLife takes them when it gets there. Desktops too since 13 Dec 2026:
	# the same models, only earlier (they loaded one after another after the streets, 4 s of step 3).
	# Headless runs (tests) keep the old order.
	if phone_start() or DisplayServer.get_name() != "headless":
		_prefetch_models()
	var scene: PackedScene = null
	if DisplayServer.get_name() == "headless":
		scene = ResourceLoader.load(CITY) as PackedScene
	else:
		if ResourceLoader.load_threaded_request(CITY) != OK:
			return Tr.t("err.start_loading", [CITY])
		while ResourceLoader.load_threaded_get_status(CITY) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		scene = ResourceLoader.load_threaded_get(CITY) as PackedScene
	if scene == null:
		return Tr.t("err.load", [CITY])
	_mark("city scene loaded")
	world = scene.instantiate() as CityWorld
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	move_child(world, 0)
	world.progress = _mark
	# A new game begins at one of the starts (owner, 10 Dec 2026); --original-start keeps the old one.
	# (Headless runs, the tests, keep the original start: their spots are placed round it.)
	var forced := start_at
	if forced.x != INF:
		# `-- --start-at=X,Z` (world metres): one fixed start, so start-up timings compare run to run.
		world.start_near = forced
		_mark("start place %d, %d (--start-at)" % [roundi(forced.x), roundi(forced.y)])
	elif DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--original-start"):
		world.start_near = StartPlaces.choose(source, CityWorld.SPAWN_NEAR)
		_mark("start place %d, %d" % [roundi(world.start_near.x), roundi(world.start_near.y)])
	# Phones show every chunk's quick level first (ground, roads, building boxes), the full build after (G-1481).
	world.streamer.quick_first = phone_start() and not OS.get_cmdline_user_args().has("--no-quick-first")
	var error := await world.setup(source)
	if error != "":
		return error
	_mark("city set up, streets round the start building")
	# The streets round the spawn are built in the background; wait in game time until they and
	# their colliders are in (the streamer's gating, G-54). On a phone only the ground within
	# START_RADIUS_PHONE (the chunk the player stands in, two to four where the start is near a chunk's
	# edge) before going on; the rest streams in behind the next steps and the title (G-1153, G-1154).
	var start_radius := minf(world.streamer.near_distance, START_RADIUS_PHONE) if phone_start() else -1.0
	if not await world.wait_ready_around(world.spawn["point"], start_radius, GROUND_WAIT_FRAMES * 60):
		return Tr.t("err.streets_start")
	_mark("streets round the start built")
	for f in GROUND_WAIT_FRAMES:
		if world.ground_ready():
			var failed := await _add_player()
			_mark("player ready")
			return failed if failed != "" else await _add_life()
		await GameLoop.wait_physics_frames(1)
	return Tr.t("err.ground", [GROUND_WAIT_FRAMES])


## The player at the start, on the road the Three.js game starts on; streaming and the floating
## origin then follow the player's body.
func _add_player() -> String:
	if rig != null:
		return ""
	rig = PlayerRig.new()
	rig.name = "Player"
	rig.add_to_group(WorldOrigin.GROUP)
	rig.reads_devices = false
	world.add_child(rig)
	rig.controls.visible = false
	# The saved character (G-1080), else the hero.
	var error := await CharacterWiring.load_player(rig)
	if error != "":
		return error
	_mark("player: figure loaded")
	var start: Vector2 = world.spawn["point"]
	HeliPadSites.spawn_hint = start
	rig.place(WorldOrigin.to_scene(start, 0.05), world.spawn["heading"])
	rig.body.ground_lift = world.drawn_ground_y
	world.focus_node = rig.body
	world.manage_origin = true
	WorldOrigin.shifted.connect(func(_offset: Vector3) -> void: rig.camera.snap())
	# The missions, jobs, fares and their HUD (G-130): they follow `state_changed` and NEW GAME.
	var missions_layer := MissionsLayer.for_main(self)
	add_child(missions_layer)
	# CHANGE CLOTHES at home dresses the player's own model (G-2481).
	missions_layer.outfit_worn.connect(func(look: int) -> void:
		if character != null:
			character.wear_look(look))
	_mark("player: missions layer")
	homes = HomesLayer.for_main(self)
	add_child(homes)
	_mark("player: homes")
	# Climb the tall landmarks to see the city (owner request, 10 Dec 2026).
	add_child(ViewpointLayer.for_main(self))
	# The full map's Homes for sale and Jams chips (G-611).
	MapLayerMarkers.wire(find_child("MissionsLayer", false, false) as MissionsLayer, func() -> HomesLayer: return homes,
		func() -> AgentSystem: return life.population.traffic if life != null and life.population != null else null)
	return ""


## Driving, parked vehicles, sounds and the environment (`PlayWiring`), the vehicles round the
## start parked before play.
func _add_play() -> String:
	if play_wiring != null:
		return ""
	var content := GameContent.load_file()
	if content.error != "":
		push_warning("[boot] content: %s (only the extra parking spots)" % content.error)
	play_wiring = PlayWiring.make(world, rig, content)
	world.add_child(play_wiring)
	var error := await play_wiring.prepare(world.spawn["point"])
	_mark("vehicles parked, driving ready")
	if error == "":
		_add_carjacking()
		_add_culture()
		_add_hill()
		error = await _add_combat()
		_mark("combat ready")
	if error == "":
		error = await _add_transit()
		_mark("transit ready")
		if error == "":
			essentials_done = true
			essentials_ready.emit()
	if error == "":
		error = await _add_places()
		_mark("places and animals ready")
	if error == "":
		# Open shop fronts, petrol bunks and the fuel gauge (G-1700, G-1711).
		error = await ShopsWiring.add(self)
		_mark("shops and petrol ready")
	if error == "":
		# The helicopter the player can fly, on a pad near the start (G-1502).
		error = await FlightWiring.add(self)
	if error == "":
		# The aeroplane on a stand of Chennai Airport (G-2310).
		error = await PlaneWiring.add(self)
	if error == "":
		# The tower and the AI aeroplanes of Chennai Airport (G-2301).
		error = await AirTrafficWiring.add(self)
	if error == "":
		error = await _add_works()
		_mark("road works ready")
	if error == "":
		error = await _add_stations()
	if error == "":
		_add_flood()
		# A boat to drive on the monsoon flood (owner, 19 Dec 2026).
		error = BoatWiring.add(self)
	return error


## Road works on the streets (`RoadWorksLayer`, G-635…G-639): kept out of the peace zones; the closed
## lanes and pavements go to the traffic and walkers.
func _add_works() -> String:
	if works != null or life == null:
		return ""
	works = RoadWorksLayer.make(world, life, life.pool)
	if culture != null:
		works.keep_out = RoadWorksLayer.zones_of(culture.peace)
	# The sites' work flood lights glow with the street lights at night (G-644).
	if play_wiring != null:
		works.lamps_to = play_wiring.environment
		# No parked vehicle stands in a closed lane or footpath.
		works.parked = play_wiring.parked
	world.add_child(works)
	return await works.prepare()


## Police stations (`PoliceStationLayer`, G-915…G-917) and the street dressing (G-918). The racks'
## pickups go to the arms wiring; taking one is reported to the police there.
func _add_stations() -> String:
	if stations != null or life == null:
		return ""
	var rule: Dictionary = combat.content.police_rack if combat != null and combat.content != null else {}
	stations = PoliceStationLayer.make(world, PoliceStations.points(world.source), rule)
	if combat != null and combat.arms != null:
		stations.add_pickup = combat.arms.add_spot
	world.add_child(stations)
	var error := await stations.prepare()
	if error != "":
		return error
	dressing = StreetDressingLayer.make(world)
	world.add_child(dressing)
	return await dressing.prepare()


## The places of the street (`PlacesLayer`): the purse is the mission session's, the health the
## fight rules', the toasts the mission HUD's.
func _add_places() -> String:
	if places != null or life == null:
		return ""
	places = PlacesLayer.make(world, rig.body, life.pool, life.cast.walkers)
	var body := rig.body
	var drive := play_wiring.driving
	places.on_foot = func() -> bool: return body.is_on_foot() and not body.swimming and (drive == null or drive.mode() == &"foot")
	rig.controls.action_context.add_source(places.offer)
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		places.money_of = func() -> int: return layer.session.runner.balance() if layer.session != null else 0
		places.charge = func(rupees: int) -> void:
			if layer.session != null:
				layer.session.runner.charge(rupees)
				layer.session.save()
		places.toast = func(title: String, detail: String, seconds: float) -> void:
			if layer.hud != null:
				layer.hud.toast(title, detail, seconds)
	if combat != null and combat.combat != null:
		var fight := combat.combat
		places.heal = func(amount: float) -> void: fight.health = minf(Combat.PLAYER_MAX_HEALTH, fight.health + amount)
	world.add_child(places)
	places.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: places.active = s == &"play")
	title.new_game_requested.connect(places.new_game)
	var error := await places.prepare()
	if error != "":
		return error
	_mark("places ready, animals loading")
	# Street dogs and led ponies on the sand (G-556), with the realistic models since G-675.
	if not ANIMALS_ON:
		return ""
	animals = BeachAnimals.make(world, rig.body, life.pool, life.cast.walkers, places.catalog)
	world.add_child(animals)
	animals.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: animals.active = s == &"play")
	return await animals.prepare()


## Route buses, the passenger ride and boarding, the stations (`TransitLayer`, G-210…G-219, G-520).
func _add_transit() -> String:
	if transit != null or life == null:
		return ""
	transit = TransitLayer.make(world, life, rig)
	transit.driving = play_wiring.driving
	world.add_child(transit)
	return await transit.prepare()


## Fights, weapons, gangs, Wanted and the police (G-410…G-429), on the missions layer's session.
func _add_combat() -> String:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if combat != null or layer == null:
		return ""
	combat = CombatWiring.make(world, rig, play_wiring.driving, layer, life)
	combat.railway = railway
	world.add_child(combat)
	var error := await combat.prepare(street_reactions, carjacking)
	title.new_game_requested.connect(combat.new_game)
	# Every vehicle blast reaches the player, the fight, the police and the street (G-1320).
	play_wiring.wiring.exploded.connect(combat.blast)
	# A swimmer who drowns dies the way anyone does: the knock-out, the hospital (G-2453).
	if culture != null:
		culture.die = combat.player_died
	# G-1453: the Kaipesi phone's home screen asks for the heritage journal.
	layer.journal_wanted.connect(_open_journal)
	if perf != null:
		perf.apply()
	return error


## The monsoon flood (`FloodLayer`, G-1430): water rises with the rain; its alerts use the mission HUD's
## toasts and its setting sits on the pause menu.
func _add_flood() -> void:
	if flood != null or world == null:
		return
	flood = FloodLayer.make(world)
	flood.toast = func(title: String, detail: String, seconds: float) -> void:
		var layer := find_child("MissionsLayer", false, false) as MissionsLayer
		if layer != null and layer.hud != null:
			layer.hud.toast(title, detail, seconds)
	# Rescue pay and the flood's phone messages (G-1432).
	flood.earn = func(rupees: float) -> void:
		var layer := find_child("MissionsLayer", false, false) as MissionsLayer
		if layer != null and layer.session != null:
			layer.session.runner.earn(rupees)
	var missions := find_child("MissionsLayer", false, false) as MissionsLayer
	if missions != null:
		missions.extra_rows_source = flood.phone_rows
		missions.extra_unread_source = flood.phone_unread
		missions.extra_read = flood.mark_phone_read
		# G-1450: a flood alert slides the Kaipesi phone in.
		flood.notify = func(title: String, detail: String) -> void:
			missions.notify("alert", Tr.t("flood.phone.from"), title, detail, {"colour": FloodLayer.PHONE_COLOUR, "icon": "!"})
	world.add_child(flood)
	flood.attach(play_wiring.driving if play_wiring != null else null, rig.body if rig != null else null)
	# Deep flood water can be swum (G-2457).
	if culture != null:
		culture.water.flood = flood.street_depth_at
	# The street's traffic wades and stops in deep water too.
	flood.follow_traffic(life)
	flood.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: flood.active = s == &"play")
	if pause_menu != null:
		pause_menu.add_setting(&"Flood", flood.setting_label, flood.next_setting)


## The heritage journal, the temple visit, peace zones and swimming (`CultureWiring`); its toasts use the
## mission HUD's, the peace zones go to the systems that keep their rules.
func _add_culture() -> void:
	if culture != null:
		return
	culture = CultureWiring.make(world, rig, play_wiring.driving)
	culture.toast = func(title: String, detail: String, seconds: float) -> void:
		var layer := find_child("MissionsLayer", false, false) as MissionsLayer
		if layer != null and layer.hud != null:
			layer.hud.toast(title, detail, seconds)
	world.add_child(culture)
	culture.share_peace([play_wiring.wiring, carjacking, street_reactions])
	culture.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: culture.active = s == &"play")
	title.new_game_requested.connect(culture.new_game)


## Kurinji Hill and its ghat road (`HillWiring`, G-890…G-892): shown when the player comes near.
func _add_hill() -> void:
	if hill != null:
		return
	hill = HillWiring.make(world, rig.body)
	hill.register_on_maps()
	hill.driving = play_wiring.driving if play_wiring != null else null
	hill.toast = func(title: String, detail: String, seconds: float) -> void:
		var layer := find_child("MissionsLayer", false, false) as MissionsLayer
		if layer != null and layer.hud != null:
			layer.hud.toast(title, detail, seconds)
	world.add_child(hill)
	hill.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: hill.active = s == &"play")


## The railway (G-320…G-334): tracks, stations, trains, riding and driving, its HUD.
func _add_railway() -> String:
	if railway != null:
		return ""
	railway = Railway.new()
	world.add_child(railway)
	var error := await railway.prepare(world, rig)
	if error == "":
		RailwayWiring.wire(self, railway)
		if combat != null:
			combat.railway = railway
		# The railway runs the trains and owns the station panel; buses wait while it has the player.
		if transit != null:
			var rail := railway
			transit.stations_by_railway = true
			transit.railway_busy = func() -> bool: return rail.state != &"foot"
		_add_transit_jobs()
		# Standing scenery (G-686): the stabled train, the airport's aircraft, parked buses, boats.
		world.add_child(TransportScenery.make(world))
	return error


## The bus and train side jobs and taking a bus by force (G-615…G-619), once the railway is in.
func _add_transit_jobs() -> void:
	if transit_jobs != null or transit == null:
		return
	transit_jobs = TransitJobsLayer.attach(self)
	world.add_child(transit_jobs)
	transit_jobs.active = state == &"play"
	state_changed.connect(func(s: StringName) -> void: transit_jobs.active = s == &"play")


## TAKE OVER on the ACTION button: a traffic car, auto or bike beside the player on foot.
func _add_carjacking() -> void:
	if carjacking != null or life == null:
		return
	carjacking = Carjacking.make(life, play_wiring.driving)
	world.add_child(carjacking)
	rig.controls.action_context.add_source(carjacking.offer)
	street_reactions = StreetReactions.make(life, play_wiring.driving)
	# People make way at the car door the player is using (Driving.keep_clear_spots).
	life.clear_spots = play_wiring.driving.keep_clear_spots
	street_reactions.effects = play_wiring.wiring.effects
	world.add_child(street_reactions)
	street_reactions.honk.connect(play_wiring.vehicle_sounds.on_reaction)
	# People's voices (G-884): pitched for who they are, one speaker not repeating (`Sound.npc_react`).
	street_reactions.npc_voice.connect(func(kind: String, at: Vector3, pitch: float, speaker: int) -> void:
		if Sound.active:
			Sound.npc_react(kind, at, pitch, speaker))
	street_reactions.fire_hit.connect(play_wiring.vehicle_sounds.on_fire_burst)
	# AI traffic set on fire stops, and its wreck is handed back once it has faded (G-990).
	world.add_child(TrafficDamage.make(life))


## The pause menu's real settings: time of day, weather, sound (G-115).
func _add_pause_menu() -> void:
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	# The same three settings on the pause menu and on the title's SETTINGS page (G-162).
	var time_label := func() -> String: return Tr.t("set.time", [Tr.ref(GameLoop.clock.label_key()), GameLoop.clock.text()])
	var time_next := func() -> void: GameLoop.clock.next()
	var language := LanguageSettings.shared()
	for host: Object in [pause_menu, title]:
		host.call(&"add_setting", &"Time", time_label, time_next)
		host.call(&"add_setting", &"Weather", Weather.label, Weather.toggle)
		host.call(&"add_setting", &"Sound", Sound.label, Sound.toggle)
		host.call(&"add_setting", &"Language", language.label, language.next)
	ControlSettingsRows.add_to(pause_menu, ControlSettings.shared())
	# The HUD's map credit sits bottom-right and met the panel's corner on a wide phone: the menu has its own (G-455).
	pause_menu.opened.connect(func() -> void:
		hud.set_credit_shown(false)
		Sound.cue("click"))
	pause_menu.closed.connect(func() -> void: hud.set_credit_shown(true))
	pause_menu.pause_requested.connect(pause)
	pause_menu.resume_requested.connect(func() -> void:
		Sound.cue("click")
		resume())
	pause_menu.title_requested.connect(show_title)
	pause_menu.map_requested.connect(func() -> void:
		Sound.cue("click")
		_open_map())
	pause_menu.phone_requested.connect(func() -> void:
		Sound.cue("click")
		_open_phone())
	pause_menu.journal_requested.connect(_open_journal)
	# SAVES on the pause menu (UI-3, G-1163): the saves screen over the paused game.
	pause_menu.saves_requested.connect(func() -> void:
		pause_menu.close()
		open_saves())
	# The map's one option, on the pause menu and on the title's SETTINGS page like the others (G-281).
	var map_settings := MapSettings.shared()
	for host: Object in [pause_menu, title]:
		host.call(&"add_setting", &"MinimapMode", map_settings.label, func() -> void: map_settings.set_rotating(not map_settings.rotating))
	# Cheat codes (G-940): the console row and the master switch join the same menus.
	cheats = CheatsWiring.attach(self)
	character = CharacterWiring.attach(self)


## The streets' traffic, walkers and crowds round the start, made during loading.
func _add_life() -> String:
	if life != null:
		return ""
	life = CityLife.make(world, rig.body)
	life.progress = _mark
	world.add_child(life)
	if flood != null:
		flood.follow_traffic(life)
	var error := await life.prepare(world.spawn["point"])
	_mark("traffic and people ready")
	_release_prefetched()
	return error


## Models asked for early (`_prefetch_models`), each taken once more after CityLife took its own.
var _prefetched: PackedStringArray = []


## Requests `CityLife.start_model_files()` through `ThreadedLoads` (still a few at a time, G-1153)
## and polls them once a frame (the throttle lets the next ones in only when polled) until all ran.
func _prefetch_models() -> void:
	for f in CityLife.start_model_files():
		if ThreadedLoads.request(f) == OK:
			_prefetched.append(f)
	_mark("models asked for early: %d" % _prefetched.size())
	var waiting := _prefetched.duplicate()
	while not waiting.is_empty() and is_inside_tree():
		for i in range(waiting.size() - 1, -1, -1):
			if ThreadedLoads.is_done(waiting[i]):
				waiting.remove_at(i)
		await get_tree().process_frame


## Lets go of the early requests once their loads finished (never blocks on one still loading).
func _release_prefetched() -> void:
	var left := _prefetched
	_prefetched = PackedStringArray()
	while not left.is_empty() and is_inside_tree():
		for i in range(left.size() - 1, -1, -1):
			if ThreadedLoads.is_done(left[i]):
				ThreadedLoads.take(left[i])
				left.remove_at(i)
		if not left.is_empty():
			await get_tree().process_frame


## A stage of loading in the boot log (G-1020).
func _mark(what: String) -> void:
	BootLog.mark(what)


## The boot log of this start, the device line and the guard (G-1020, G-1021).
func _open_boot() -> void:
	var previous := BootLog.last_line_of(BootLog.PATH)
	BootLog.begin()
	var mem := OS.get_memory_info()
	var screen := DisplayServer.screen_get_size()
	BootLog.mark("start: %s | %s %s | %s | %s x%d | memory %s | GPU %s | %s %s API %s | screen %dx%d | args %s" % [
		Engine.get_version_info().string, OS.get_name(), OS.get_version(), OS.get_model_name(),
		OS.get_processor_name(), OS.get_processor_count(), BootLog.mb(int(mem.get("physical", -1))),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_api_version(),
		screen.x, screen.y, " ".join(OS.get_cmdline_user_args())])
	# The renderer file cannot change a renderer given on the command line (the GL APK's extra
	# arguments, G-255): there the guard neither writes it nor offers the Settings row.
	var forced := OS.get_cmdline_args().has("--rendering-method") or OS.get_cmdline_args().has("--rendering-driver")
	boot = BootGuard.open(RenderingServer.get_current_rendering_method(), boot_guard_enabled and OS.has_feature("android") and not forced, previous)
	BootLog.mark("guard: unfinished starts before this one %d%s%s" % [boot.unfinished,
		(", last stage: " + boot.previous_stage) if boot.previous_stage != "" else "",
		", renderer fallback armed for the next start" if boot.armed else ""])


## A start after one that did not finish loads the lightest way (G-1021): Low held for this run (a
## level the player chose comes back on the next start), the title at the player, a still loading film.
func _apply_safe_start() -> void:
	if boot == null or not boot_guard_enabled:
		return
	if boot.fell_back():
		loading.show_note("loading.gl_start")
	if not boot.safe_start():
		return
	if perf != null and perf.settings.preset > QualitySettings.LOW:
		perf.settings.hold_preset(QualitySettings.LOW)
	title_tour = false
	loading.reduced_motion = true
	if not boot.fell_back():
		loading.show_note("loading.safe_start", [boot.previous_stage if boot.previous_stage != "" else STEPS[0]])
	BootLog.mark("safe start: graphics %s, title tour off, still loading film" % (perf.settings.preset_name() if perf != null else "?"))


## The title's SETTINGS rows of the start (G-1020, G-1022): the start log, copied on a tap (with the
## previous start's log, what the owner sends back), and on Android the renderer for the next start.
func _add_boot_rows() -> void:
	title.add_setting(&"BootLog", func() -> String: return Tr.t("set.boot_log", ["%.1f" % boot_seconds if boot_seconds > 0.0 else "…"]),
		func() -> void:
			var prev := FileAccess.get_file_as_string(BootLog.PREV_PATH) if FileAccess.file_exists(BootLog.PREV_PATH) else ""
			DisplayServer.clipboard_set(BootLog.text() + "\n--- previous start ---\n" + prev))
	if boot != null and boot.can_switch:
		title.add_setting(&"Renderer", func() -> String:
			return Tr.t("set.renderer", [Tr.ref("set.renderer.gl" if boot.gl_chosen() else "set.renderer.vulkan")]),
			func() -> void: boot.choose_gl(not boot.gl_chosen()))


func _start_watchdog() -> void:
	_stop_watchdog()
	_watching = true
	_watchdog = Thread.new()
	_watchdog.start(_watch_frames)


func _stop_watchdog() -> void:
	_watching = false
	if _watchdog != null:
		_watchdog.wait_to_finish()
		_watchdog = null


func _watch_frames() -> void:
	var last_frame := Engine.get_process_frames()
	var since := Time.get_ticks_msec()
	while _watching:
		OS.delay_msec(250)
		var frame := Engine.get_process_frames()
		if frame != last_frame:
			last_frame = frame
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since >= 5000:
			# Written to the boot log too (thread-safe, flushed): a start that never recovers leaves it.
			BootLog.mark("no frame for %d s (frame %d): the main loop is stalled (last: %s)" % [roundi((Time.get_ticks_msec() - since) / 1000.0), frame, BootLog.last_stage], false)
			since = Time.get_ticks_msec()


func _exit_tree() -> void:
	_stop_watchdog()
	GameLoop.clock_running = true
	if get_tree() != null:
		get_tree().paused = false


## What the title's rows say, from the live mission session and the save file (G-161): CONTINUE
## exists only when a save does, and shows the real stage, money and stages done.
func title_summary() -> Dictionary:
	var out := {"has_save": false}
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer == null or layer.session == null:
		return out
	var session := layer.session
	if not session.content.missions.is_empty():
		out["new_game_line"] = Tr.line("title.sub.new_game_named", [Tr.srcref(session.content.missions[0].title)])
	# The live game, or the latest slot when the live file holds none (UI-3, G-1163).
	var c := SaveStore.continue_summary(session.content, session.store.path)
	out["has_save"] = c["has_save"]
	out["continue_line"] = c["continue_line"]
	_continue_slot = int(c["load_slot"])
	return out


## Starts the game again from the live save: the scene reloads. Where Main is not the tree's current
## scene (a test or a tool added it by hand) there is nothing to reload, so it just plays.
func _restart_from_save(tree: SceneTree) -> void:
	tree.paused = false
	if tree.current_scene == null:
		push_warning("Main is not the current scene: playing without a reload")
		play()
		return
	tree.reload_current_scene()


## CONTINUE (or NEW GAME's play): a slot to load first goes into the live file and the game starts
## again from it, as after LOAD; otherwise play.
func _on_title_play() -> void:
	if _continue_slot >= 0:
		var slot := _continue_slot
		_continue_slot = -1
		if SaveSlots.new().load_into_live(slot) == OK:
			reload_game.call()
			return
	play()


func show_title() -> void:
	_unpause()
	hud.visible = false
	_set_controls(false)
	title.set_save(title_summary())
	title.visible = true
	title.show_menu()
	title.enter()
	if title_wiring != null:
		title_wiring.activate()
	Sound.suspend()
	Sound.set_loading_music(true, 0.26)
	_set_state(&"title")


func play() -> void:
	_unpause()
	title.visible = false
	# PLAY before the later steps have finished behind the title (G-1154): their segments on the
	# loading screen until they are done.
	if early_play and not loading_done and state != &"loading":
		# Phones: the essentials only; the rest of loading goes on in play (G-1483).
		if not essentials_done:
			loading.visible = true
			await essentials_ready
			if state == &"failed":
				return
			loading.visible = false
		_mark("play before the rest of loading")
	elif not loading_done and state != &"loading":
		loading.visible = true
		await loading_finished
		if state == &"failed":
			return
		loading.visible = false
	Sound.set_loading_music(false)
	if title_wiring != null and title_wiring.release():
		_wait_for_ground()
	# The opening film eases the camera down behind the player; control comes on its last frame (G-985).
	if intro != null and intro.wants_handoff():
		await intro.settle()
	hud.visible = true
	Sound.active = true
	_set_controls(true)
	_set_state(&"play")


## After the title toured a faraway spot: the loading screen, one honest step, until the streets
## round the player are in (game time; `TitleWiring.released`).
func _wait_for_ground() -> void:
	loading.set_steps(PackedStringArray([STEPS[2]]))
	loading.begin_step(0)
	loading.visible = true
	await title_wiring.released
	loading.finish_step(0)
	loading.visible = false


## Pauses play: game time, physics and the world stop (the tree pauses), sound goes quiet.
func pause() -> void:
	if state != &"play" or _has_modal_open():
		return
	get_tree().paused = true
	_set_controls(false)
	Sound.suspend()
	pause_menu.open()
	_set_state(&"paused")


func _has_modal_open() -> bool:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		if layer.full_map != null and layer.full_map.is_open():
			return true
		if layer.phone != null and layer.phone.is_open():
			return true
		if layer.briefing != null and layer.briefing.is_open():
			return true
		if layer.hud != null and layer.hud.dialog_open():
			return true
	if transit_jobs != null and transit_jobs.card != null and transit_jobs.card.visible:
		return true
	if railway != null and railway.hud != null and railway.hud.sheet != null and railway.hud.sheet.visible:
		return true
	return false


func _is_map_open() -> bool:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	return layer != null and layer.full_map != null and layer.full_map.is_open()


## The full-screen map, from the pause menu (G-281): the missions layer owns its data.
func _open_map() -> void:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer == null:
		return
	pause_menu.close()
	layer.open_map()
	if layer.full_map != null and not layer.full_map.closed.is_connected(_on_map_closed):
		layer.full_map.closed.connect(_on_map_closed)


## The phone (G-596) from the pause menu; the menu comes back when it closes, as after the map.
func _open_phone() -> void:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer == null or layer.phone == null:
		return
	pause_menu.close()
	if not layer.phone.closed.is_connected(_on_map_closed):
		layer.phone.closed.connect(_on_map_closed)
	layer.open_phone()


func _on_map_closed() -> void:
	if state == &"paused" and not pause_menu.is_open():
		pause_menu.open()


## The heritage journal, from the pause menu (G-482).
func _open_journal() -> void:
	if culture != null:
		culture.open_journal()


func resume() -> void:
	if state != &"paused":
		return
	_unpause()
	Sound.active = true
	_set_controls(true)
	_set_state(&"play")


## Inside a home (G-235): `HomesLayer` suspends the world; the street's HUD, controls and PAUSE
## button give way to the home's own. Back leaves the home (`go_back`).
func set_home(on: bool) -> void:
	if on == (state == &"home") or (on and state != &"play"):
		return
	hud.visible = not on
	_set_controls(not on)
	_set_state(&"home" if on else &"play")


func _unpause() -> void:
	pause_menu.close()
	get_tree().paused = false


func _set_controls(on: bool) -> void:
	if play_wiring != null:
		play_wiring.set_active(on)
	elif rig != null:
		rig.controls.visible = on
		rig.reads_devices = on
	if railway != null:
		RailwayWiring.set_active(railway, rig, on)
	pause_menu.show_pause_button(on)


func quit() -> void:
	print("[boot] quit")
	get_tree().quit()


## G-606 (the Windows test build): Escape on a desktop resumes from the pause menu instead of
## leaving for the title; phones keep Back = up a level. Tests set it.
var desktop_keys: bool = OS.has_feature("pc")
## Set only while an Escape key press is being handled (Android Back never sets it).
var escape_resumes: bool = false
## Set only while a pad B press is being handled: Back never quits the game from the title (G-722).
var pad_back: bool = false


## Android Back and Escape: one level up (chennai-game-design §3): play → pause menu → title,
## ABOUT → menu, then quit.
## The SAVES screen for loading a game (G-1163), asked for by the KNOCKED OUT panel's LOAD SAVE
## (`RespawnFlow.open_saves`). LOAD writes the slot into the live save; the game then starts again
## from it (the whole scene reloads: a full load, minutes on a slow phone). BACK closes it.
func open_saves() -> void:
	if saves == null:
		saves = SavesScreen.new()
		saves.name = "SavesScreen"
		saves.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(saves)
		saves.game_loaded.connect(func(_slot: int) -> void:
			saves.close()
			reload_game.call())
		# Closing the screen opened from the pause menu goes back to the pause menu (UI-3).
		saves.closed.connect(func() -> void:
			if state == &"paused":
				pause_menu.open())
		saves.new_game_requested.connect(func(_slot: int) -> void:
			saves.close()
			title.start_new_game())
	saves.open(SavesScreen.MODE_PAUSE if state == &"paused" else SavesScreen.MODE_TITLE)


func go_back() -> void:
	# The SAVES screen is the top level while it is open (G-1163).
	if saves != null and saves.go_back():
		return
	# During the opening film's settle Back ends the settle; it never quits from inside it (G-985).
	if intro != null and intro.consume_back():
		return
	# The cheat console is the top level: Back closes it first (G-940).
	if cheats != null and cheats.close_console():
		return
	# CHARACTER is a level above the title and the pause menu (G-1083).
	if character != null and character.go_back():
		return
	# The full map, phone, briefing, mission dialogs, transit job card and station sheet close before pause/quit (G-281).
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer != null:
		if layer.phone != null and layer.phone.is_open():
			layer.phone.close()
			return
		if (layer.briefing != null and layer.briefing.is_open()) or (layer.hud != null and layer.hud.dialog_open()):
			layer.close_dialog()
			return
		if layer.close_map():
			return
	if transit_jobs != null and transit_jobs.card != null and transit_jobs.card.visible:
		transit_jobs.close_card()
		return
	if railway != null and railway.hud != null and railway.hud.sheet != null and railway.hud.sheet.visible:
		railway.hud.sheet.visible = false
		return
	if culture != null and culture.close_journal():
		return
	match state:
		&"play":
			pause()
		&"paused":
			# The settings page is a level above the plates (G-608); on a desktop a second Esc
			# resumes (G-606); a phone's Back still goes up to the title.
			if pause_menu.close_settings():
				return
			if escape_resumes:
				resume()
			else:
				show_title()
		&"home":
			if homes != null:
				homes.back()
		&"title":
			if not title.go_back() and not pad_back:
				quit()
		&"failed":
			quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_input(event: InputEvent) -> void:
	# The gamepad's Start pauses and resumes (G-178).
	if InputMap.has_action(&"pad_pause") and event.is_action_pressed(&"pad_pause"):
		get_viewport().set_input_as_handled()
		if state == &"play":
			pause()
		elif state == &"paused":
			resume()
		return
	if event.is_action_pressed(&"ui_cancel"):
		# G-606: pad B is HIT on foot and GET OUT in a car, and the default ui_cancel includes it:
		# in play only Start pauses.
		var kind := cancel_kind(state, event, desktop_keys)
		if kind == &"ignore":
			return
		get_viewport().set_input_as_handled()
		escape_resumes = kind == &"resume"
		pad_back = event is InputEventJoypadButton
		go_back()
		escape_resumes = false
		pad_back = false
		return
	if desktop_keys and _desktop_key(event):
		get_viewport().set_input_as_handled()


## What ui_cancel does (G-606): `ignore` (pad B in play: HIT or GET OUT, Start pauses), `resume`
## (a second Esc on a desktop) or `back` (one level up, as Android Back).
## G-722: pad B closes the pause menu (`resume`, never back to the title) and never quits: at the
## title's top and on the failed screen it does nothing (`ignore`).
static func cancel_kind(st: StringName, event: InputEvent, desktop: bool) -> StringName:
	if st == &"play" and event is InputEventJoypadButton:
		return &"ignore"
	if st == &"paused" and (event is InputEventJoypadButton or (desktop and event is InputEventKey)):
		return &"resume"
	if st == &"failed" and event is InputEventJoypadButton:
		return &"ignore"
	return &"back"


## M opens or closes the city map, J the phone's jobs, both from play (G-610, desktop keys).
func _desktop_key(event: InputEvent) -> bool:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer == null or not InputMap.has_action(&"open_map"):
		return false
	if event.is_action_pressed(&"open_map"):
		if _is_map_open():
			layer.close_map()
			return true
		if state == &"play":
			layer.open_map()
			return true
	elif event.is_action_pressed(&"phone_home"):
		# G-1453: P brings up the phone on its home screen (the dialer's HOME page).
		if state in [&"play", &"paused"] and cheats != null:
			cheats.toggle_home()
			return true
	elif event.is_action_pressed(&"open_phone"):
		if layer.phone != null and layer.phone.is_open():
			layer.phone.close()
			return true
		if state == &"play" and layer.hud != null and layer.hud.jobs_button.visible:
			layer.hud.jobs_button.pressed.emit()
			return true
	return false


## The phone or a job dialog is up: the wheel scrolls it, not the camera.
func _is_list_open() -> bool:
	var layer := find_child("MissionsLayer", false, false) as MissionsLayer
	if layer == null:
		return false
	return (layer.phone != null and layer.phone.is_open()) or (layer.hud != null and layer.hud.dialog_open())


## The mouse wheel zooms the follow camera in play (G-610, desktop only).
func _input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if not desktop_keys or wheel == null or not wheel.pressed or state != &"play" or rig == null or _is_map_open() or _is_list_open():
		return
	if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
		rig.camera.zoom_by(1.0)
	elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		rig.camera.zoom_by(-1.0)


static func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
