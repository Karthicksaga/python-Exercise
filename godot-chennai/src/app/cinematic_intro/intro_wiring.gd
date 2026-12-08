class_name IntroWiring
extends Node
## The opening film (decision G-985), wired into the game's flow by the composition root: ONE
## continuous real-time shot from the dark title to the first frame of play, in the real streets
## round the player's start, and it is the loading screen.
##
## 1. DARK: black, letterbox bars, the logo sting, the city waking in the sound. The bottom bar
##    shows the real loading steps (mirrored from `LoadingScreen`, which stays the one place that
##    knows them and still shows any failure with TRY AGAIN / CLOSE). It lasts until step 3 has
##    finished (`GATE_STEPS`): the streets, the player and the traffic round the start exist.
## 2. GLIDE: the picture comes up at dawn and the camera cranes down the street towards the
##    player while the last steps run; one line names the real place and the time.
## 3. HOLD: a slow drift with the player right of centre; the title menu arrives over it when
##    loading ends (the title stays at the start: no faraway tour while the film runs).
## 4. SETTLE: CONTINUE or NEW GAME eases the camera down behind the player; `Main.play` hands
##    over control on the frame the follow camera takes over.
##
## Any key, tap or button skips: in the dark the crane is left out, on the crane it cuts to the
## hold, in the settle it ends at once. Settings → "Opening film: Short" remembers it for the next
## launches (`IntroSettings`). The shader warm-up after the last step (copies of walkers and
## vehicles in front of the camera, G-346) happens under a moment of black.
##
## The film runs only in the real game on a display: not headless (unless a test forces it), not
## with `--start=play`, `--benchmark` or `--no-intro`, and not under a tool script.

## Loading steps that must have finished before the picture comes up (the third, "Building the
## streets around you", makes the city, the player and the traffic round the start).
const GATE_STEPS := 3
## Seconds the logo stays over the rising picture, then fades (full / short opening).
const LOGO_HOLD := Vector2(2.2, 0.5)
const LOGO_FADE := 1.2
## The stamp line on the crane: in at, out at (seconds after the picture comes up).
const STAMP := Vector2(3.2, 8.4)
## Bars leave when the title menu comes (seconds).
const BARS_OUT := 0.7
## Samples of the crane checked for roofs, and the physics layers that count as solid.
const ROOF_SAMPLES := 24
const ROOF_MASK := 1 | 4 | 8

## Tests and tools: 1 forces the film on (also headless), 0 off, -1 decides from the launch.
static var forced: int = -1

var main: Main
var enabled: bool = false
var settings: IntroSettings
var timeline: IntroTimeline
var overlay: IntroOverlay
var director: IntroDirector
var score: IntroScore
## The film stopped for a loading failure; the loading screen has the stage again.
var gave_way: bool = false
var reduced_motion: bool = TitleMenu.platform_reduces_motion()
## Seconds since the film began, and since the picture came up (-1 before).
var logo_time: float = 0.0
var picture_time: float = -1.0
## The player skipped while it was still dark: the crane is left out.
var skipped_dark: bool = false

var _warm_black: float = 0.0
var _bars_out_time: float = -1.0


static func attach(m: Main) -> IntroWiring:
	var w := IntroWiring.new()
	w.name = "IntroWiring"
	w.main = m
	w.settings = IntroSettings.shared()
	w.enabled = should_run()
	if w.enabled:
		# The film ends behind the player: the title stays at the start (G-985).
		m.title_tour = false
	if m.title != null:
		m.title.add_setting(&"Opening", w.settings.label, w.settings.toggle)
	# The Kerb Stripe settings (G-1202): chips and sliders for every real option on both menus;
	# here because this runs after the menus and the quality wiring (it belongs in `Main._ready`).
	SettingsWiring.attach(m, QualitySettings.shared())
	m.add_child(w)
	return w


## Whether this launch plays the film (see the class notes).
static func should_run() -> bool:
	if forced >= 0:
		return forced == 1
	if DisplayServer.get_name() == "headless":
		return false
	var args := OS.get_cmdline_user_args()
	for flag: String in ["--start=play", "--benchmark", "--no-intro"]:
		if args.has(flag):
			return false
	# A tool or test script runs its own SceneTree subclass; the game's main loop has no script.
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


func _ready() -> void:
	if not enabled:
		set_process(false)
		return
	timeline = IntroTimeline.make(settings.full, QualitySettings.shared().preset, reduced_motion)
	overlay = IntroOverlay.new()
	overlay.name = "IntroOverlay"
	overlay.reduced_motion = reduced_motion
	add_child(overlay)
	score = IntroScore.new()
	score.name = "IntroScore"
	add_child(score)
	director = IntroDirector.make(timeline)
	director.depth_of_field = timeline.preset >= QualitySettings.HIGH and QualityApplier.method() != "gl_compatibility"
	add_child(director)
	director.handed_off.connect(_on_handed_off)
	overlay.skip_requested.connect(skip)
	main.state_changed.connect(_on_state)
	main.child_entered_tree.connect(_on_main_child)
	GameLoop.clock.hour = IntroTimeline.DAWN_START
	overlay.set_bars(1.0)
	overlay.set_blackout(1.0)
	overlay.set_logo(0.0, 1.0)
	overlay.set_credit(_credit())
	overlay.accept_skip = true
	overlay.set_skip_hint(true)
	print("[intro] opening film: %s, preset %s, reduced motion %s" % ["full" if timeline.full else "short", QualitySettings.NAMES[clampi(timeline.preset, 0, 2)], reduced_motion])


## The title's live-city wiring is made at the end of loading: while the film runs, the camera is
## the film's (the title neither moves nor takes it).
func _on_main_child(node: Node) -> void:
	var tw := node as TitleWiring
	if tw != null and running():
		tw.hold_camera = true


## True from the first frame to the hand-over (false when off or after a loading failure).
func running() -> bool:
	return enabled and not gave_way and director != null and not director.is_done()


## True while `Main.play` should wait for the settle before giving the player control.
func wants_handoff() -> bool:
	return running() and director.phase != IntroTimeline.Phase.DARK


## CONTINUE or NEW GAME: eases the camera down behind the player; returns on the hand-over frame.
func settle() -> void:
	if not wants_handoff():
		return
	if not director.is_settling():
		_settle_start()
	await director.handed_off


func _settle_start() -> void:
	var follow := main.rig.camera.camera if main.rig != null and main.rig.camera != null else null
	director.begin_settle(follow)
	overlay.accept_skip = true
	overlay.set_skip_hint(false)
	overlay.set_logo(0.0, 0.0)
	overlay.set_stamp_alpha(0.0)


## Android Back or Escape while the film has the screen: the settle ends at once (Back never quits
## the game from inside the film). True when the press was used.
func consume_back() -> bool:
	if not running() or not director.is_settling():
		return false
	director.skip()
	return true


## The player asked to skip (any key, tap or button). See the class notes.
func skip() -> void:
	if not running():
		return
	match director.phase:
		IntroTimeline.Phase.DARK:
			skipped_dark = true
			timeline.glide = 0.0
			logo_time = maxf(logo_time, overlay.logo_lit_at())
			overlay.set_skip_hint(false)
			overlay.accept_skip = false
		IntroTimeline.Phase.GLIDE:
			director.skip()
			overlay.set_skip_hint(false)
			overlay.accept_skip = false
		IntroTimeline.Phase.SETTLE:
			director.skip()


func _on_state(state: StringName) -> void:
	if state == &"failed" and running():
		# The loading screen shows what failed with TRY AGAIN and CLOSE; the film steps aside.
		gave_way = true
		overlay.visible = false
		director.set_process(false)
		score.finish()
		main.loading.visible = true
		if main.title_wiring != null:
			main.title_wiring.hold_camera = false
	elif state == &"title" and running() and _bars_out_time < 0.0:
		_bars_out_time = 0.0
		overlay.accept_skip = false
		overlay.set_skip_hint(false)


func _on_handed_off() -> void:
	if main.title_wiring != null:
		main.title_wiring.hold_camera = false
	overlay.set_bars(0.0)
	overlay.set_blackout(0.0)
	overlay.accept_skip = false
	overlay.visible = false
	score.finish()
	print("[intro] control handed over after %.1f s of film" % director.film_time)


func _process(frame_dt: float) -> void:
	var dt := minf(frame_dt, 1.0 / 15.0)
	if gave_way or director.is_done():
		score.step(dt, &"done", 1.0, logo_time)
		if score.bed_gain <= 0.0:
			set_process(false)
		return
	logo_time += dt
	_mirror_loading()
	if director.phase == IntroTimeline.Phase.DARK:
		if _gate_open() and (logo_time >= timeline.dark_min or skipped_dark):
			_begin_picture()
	elif picture_time >= 0.0:
		picture_time += dt
	if director.phase == IntroTimeline.Phase.HOLD and overlay.accept_skip:
		# Nothing left to skip until the settle (the title menu takes the presses).
		overlay.accept_skip = false
		overlay.set_skip_hint(false)
	if director.phase == IntroTimeline.Phase.GLIDE or director.phase == IntroTimeline.Phase.HOLD:
		GameLoop.clock.hour = director.hour()
		if not director.camera.current:
			director.camera.make_current()
	_draw_overlay(dt)
	score.step(dt, director.phase_name(), director.glide_progress(), logo_time)


## The honest part: the real steps, lit as they finish (the loading screen itself stays hidden
## behind the film while nothing has failed).
func _mirror_loading() -> void:
	var loading := main.loading
	var total := Main.STEPS.size()
	var loading_now := main.state == &"loading"
	if loading_now and loading.visible:
		loading.visible = false
	overlay.set_progress_shown(loading_now)
	if loading_now:
		overlay.set_progress(loading.lit_segments(), total, loading.step_text(), loading.slow_text())
	# The last step has finished: the shader warm-up puts copies in front of the camera next frame.
	if loading_now and loading.lit_segments() >= total:
		_warm_black = 1.0


## The streets, the player and the traffic round the start are in (a real loading step finished).
func _gate_open() -> bool:
	if main.world == null or main.rig == null or main.rig.body == null or main.world.spawn.is_empty():
		return false
	return main.state != &"loading" or main.loading.lit_segments() >= GATE_STEPS


func _begin_picture() -> void:
	var spawn: Dictionary = main.world.spawn
	var point: Vector2 = spawn["point"]
	var yaw := float(spawn["heading"])
	var feet := main.rig.body.global_position.y
	_fit_roofs(point, yaw, feet)
	director.begin_glide(point, yaw, feet)
	GameLoop.clock.hour = director.hour()
	picture_time = 0.0
	var place := TitlePlace.name_at(main.world.source, point)
	overlay.set_stamp(place if place != "" else Tr.t("intro.city"), GameLoop.clock.text())
	overlay.set_credit(_credit())
	if timeline.glide <= 0.0:
		overlay.accept_skip = false
		overlay.set_skip_hint(false)
	print("[intro] picture up after %.1f s (%s)" % [logo_time, director.phase_name()])


## Roofs under the crane: a ray straight down at each sample; the timeline lifts the camera over
## anything within 2.5 m. Runs once, on the frame the picture comes up (24 rays).
func _fit_roofs(point: Vector2, yaw: float, feet: float) -> void:
	if timeline.glide <= 0.0:
		var hold := timeline.hold_pose(0.0)
		var at := IntroTimeline.world_point(point, yaw, float(hold["back"]), float(hold["side"]), 0.0)
		var roof := roof_at(Vector2(at.x, at.z), feet)
		timeline.lifts = PackedFloat32Array([maxf(0.0, roof + 2.5 - float(hold["up"]))])
		return
	var roofs := PackedFloat32Array()
	for s in timeline.glide_samples(ROOF_SAMPLES):
		var at := IntroTimeline.world_point(point, yaw, float(s["back"]), float(s["side"]), 0.0)
		roofs.append(roof_at(Vector2(at.x, at.z), feet))
	timeline.fit_lifts(roofs)


## Height (metres above the player's feet) of the highest solid surface at a world point.
func roof_at(at: Vector2, feet: float) -> float:
	var world3d := main.get_viewport().world_3d if main.is_inside_tree() else null
	if world3d == null:
		return 0.0
	var top := WorldOrigin.to_scene(at, feet + 200.0)
	var bottom := WorldOrigin.to_scene(at, feet - 20.0)
	var query := PhysicsRayQueryParameters3D.create(top, bottom, ROOF_MASK)
	var hit := world3d.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	return (hit["position"] as Vector3).y - feet


func _draw_overlay(dt: float) -> void:
	var black := 1.0
	var logo_alpha := 1.0
	var stamp := 0.0
	if picture_time >= 0.0:
		black = 0.0 if timeline.rise <= 0.0 else 1.0 - IntroTimeline.ease(picture_time / timeline.rise)
		var hold := LOGO_HOLD.x if timeline.full else LOGO_HOLD.y
		logo_alpha = 1.0 - IntroTimeline.ease((picture_time - hold) / LOGO_FADE)
		if timeline.full and not skipped_dark:
			stamp = minf(_ramp(picture_time, STAMP.x, STAMP.x + 0.8), 1.0 - _ramp(picture_time, STAMP.y - 1.0, STAMP.y))
	if _bars_out_time >= 0.0:
		# The title menu arrived (its credit sits where the stamp is): the stamp leaves with the bars.
		var leaving := 1.0 - clampf(_bars_out_time / 0.4, 0.0, 1.0)
		stamp = minf(stamp, leaving)
		# On a fast load the menu's own name replaces the centred logo.
		logo_alpha = minf(logo_alpha, leaving)
	if director.is_settling():
		logo_alpha = 0.0
		stamp = 0.0
	if main.state != &"loading":
		_warm_black = move_toward(_warm_black, 0.0, dt * 2.5)
	black =maxf(black, maxf(director.dip, _warm_black))
	overlay.set_blackout(black)
	overlay.set_logo(logo_time, logo_alpha)
	overlay.set_stamp_alpha(stamp)
	overlay.set_bars(_bars_level(dt))


## The bars: full while the film is the loading screen; they leave as the title menu comes; in the
## settle they come halfway back and are gone on the hand-over frame.
func _bars_level(dt: float) -> float:
	if director.is_settling():
		var u := clampf(director.phase_time / maxf(timeline.settle, 0.001), 0.0, 1.0)
		return 0.6 * sin(PI * u)
	if _bars_out_time >= 0.0:
		_bars_out_time += dt
		return 1.0 - clampf(_bars_out_time / BARS_OUT, 0.0, 1.0)
	return 1.0


func _credit() -> String:
	var credit := main.source.get_attribution() if main.source != null else ""
	return credit if credit != "" else "© OpenStreetMap contributors"


static func _ramp(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)
