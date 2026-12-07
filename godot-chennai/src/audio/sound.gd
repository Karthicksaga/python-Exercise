class_name SoundSystem
extends Node
## Autoload `Sound`: everything the game hears (TD-26, decisions G-80…G-85). Gameplay calls this
## API; it never builds players itself.
##
## Vehicles (player's vehicle):  Sound.set_engine("car", speed, accelerator)  every frame driving,
##                               Sound.engine_off()  on getting out; Sound.horn("auto");
##                               Sound.door("bus"); Sound.crash(strength); Sound.set_skid(slide);
##                               Sound.set_siren(on); Sound.set_police_siren(level);
##                               Sound.set_reverse_beeper(on) (buses and lorries in reverse)
## Player on foot:               Sound.walk(dt, speed, grounded, wet) every frame; Sound.land(drop)
## World/traffic:                Sound.set_traffic([{id, position, speed, kind}], dt, hour)
## The place (ambience):         Sound.set_place(coast_m, traffic01, enclosed); Sound.active = true
##                               while playing (the beds follow GameLoop.clock and Weather)
## Interface:                    Sound.cue("cash"); Sound.enabled / Sound.set_enabled(on) (saved)
## Tests and the debug HUD:      Sound.state()
##
## The mix: Vehicles, World, Ambience and UI buses into Master (compressor, limiter), in
## `default_bus_layout.tres`. Sound off mutes Master and is saved in the save file (`SaveStore`,
## key "cow-sound-v1": "on" / "off", as the Three.js game stored it).

signal enabled_changed(on: bool)

const SOUND_KEY := "cow-sound-v1"
## Traffic engines heard at once (each is a few players; phones have little to spare).
const TRAFFIC_VOICES := 3
const TRAFFIC_HEARD := 45.0
const HONK_HEARD := 70.0
const STEP_POOL := 3
## People's voices heard at once (G-884), and the shortest time before a playing voice may be cut
## for a new one; one speaker is not heard twice within SPEAKER_GAP (game seconds).
const VOICE_PLAYERS := 6
const VOICE_GAP := 0.12
const SPEAKER_GAP := 0.6
## A voice kind with no recordings of its own borrows these (kind -> borrowed kind), played at this
## pitch (x) and level (y): a shout is a lower, full yelp; a knockout a lower, longer grunt.
const VOICE_BORROWS := {"shout": "panic", "down": "pain", "effort": "pain"}
const VOICE_FALLBACK := {"shout": Vector2(0.86, 1.0), "down": Vector2(0.84, 0.95), "effort": Vector2(1.08, 0.72)}
## Level by kind (an attacker's grunt sits under the cries of the people hit).
const VOICE_GAIN := {"effort": 0.8, "shout": 1.05}

var library: SoundLibrary
var ambience: Ambience
var rail: RailSounds
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Ambience plays while true (set by the game flow when play starts).
var active: bool = false
var enabled: bool = true
var settings_path: String = SaveStore.DEFAULT_PATH

var engine: EngineVoice = null
var listener: Vector3 = Vector3.ZERO
var listener_yaw: float = 0.0

var _counts: Dictionary = {"footstep": 0, "traffic_honk": 0, "land": 0, "door": 0}
var _traffic: Dictionary = {}
var _stood: Dictionary = {}
var _honk_wait: float = 0.0
var _step_clock: float = 0.0
var _step_side: int = 1
var _fading: Array[EngineVoice] = []
var _wind: AudioStreamPlayer
var _skid: AudioStreamPlayer
var _siren: AudioStreamPlayer
var _police: AudioStreamPlayer
var _beeper: AudioStreamPlayer
var _music: AudioStreamPlayer
var _music_gain: float = 0.0
var _music_target: float = 0.0
var _hover_msec: int = 0
var _world_pool: Array[AudioStreamPlayer] = []
var _vehicle_pool: Array[AudioStreamPlayer] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _horn_3d: Array[AudioStreamPlayer3D] = []
var _voice_3d: Array[AudioStreamPlayer3D] = []
var _fire_burst_3d: Array[AudioStreamPlayer3D] = []
var _fire_loop: AudioStreamPlayer3D = null
var _fire_target_gain: float = 0.0
var _fire_gain: float = 0.0
## Game second each voice player last started (`npc_react`), and each speaker last heard.
var _voice_started: PackedFloat64Array = PackedFloat64Array()
var _speakers: Dictionary[int, float] = {}
var _voice_cache: Dictionary[String, PackedStringArray] = {}
var _coast: float = INF
var _traffic_level: float = 0.5
var _enclosed: bool = false
var _speed: float = 0.0
var _street: StringName = &""
## 0..1: how calm the place is (a temple's compound: the city fades, the bell is heard more, G-483).
var _calm: float = 0.0
## Footsteps are this loud: 1, less barefoot (the temple's sandal stand).
var step_gain: float = 1.0


func _ready() -> void:
	rng.seed = 4242
	# The volume sliders' buses (Music, Voices) exist before any player names them (G-1205).
	AudioSettings.shared().apply()
	library = SoundLibrary.new()
	if library.error != "":
		push_warning("[sound] %s Playing silently." % library.error)
	library.request_all()
	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(library)
	rail = RailSounds.new()
	rail.name = "RailSounds"
	add_child(rail)
	rail.setup(library)
	_wind = _loop_player("vehicle.wind", &"Vehicles")
	_skid = _loop_player("vehicle.skid", &"Vehicles")
	_siren = _loop_player("siren.ambulance", &"Vehicles")
	_police = _loop_player("siren.police", &"Vehicles")
	_beeper = _loop_player("vehicle.reverse_beep", &"Vehicles")
	_music = _loop_player("music.loading", &"Music")
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	for i in STEP_POOL:
		_world_pool.append(_pool_player(&"World"))
		_vehicle_pool.append(_pool_player(&"Vehicles"))
		var ui_p := _pool_player(&"UI")
		ui_p.process_mode = Node.PROCESS_MODE_ALWAYS
		_ui_pool.append(ui_p)
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Vehicles"
		p.unit_size = 6.0
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 5000.0
		add_child(p)
		_horn_3d.append(p)
		var fb := AudioStreamPlayer3D.new()
		fb.bus = &"Vehicles"
		fb.unit_size = 8.0
		fb.max_distance = 95.0
		fb.attenuation_filter_cutoff_hz = 6500.0
		add_child(fb)
		_fire_burst_3d.append(fb)
	for i in VOICE_PLAYERS:
		var vp := AudioStreamPlayer3D.new()
		vp.bus = &"Voices"
		vp.unit_size = 5.5
		vp.max_distance = 58.0
		vp.attenuation_filter_cutoff_hz = 6000.0
		add_child(vp)
		_voice_3d.append(vp)
		_voice_started.append(-INF)
	_fire_loop = AudioStreamPlayer3D.new()
	_fire_loop.name = "FireLoop3D"
	_fire_loop.bus = &"Vehicles"
	_fire_loop.unit_size = 6.5
	_fire_loop.max_distance = 65.0
	_fire_loop.attenuation_filter_cutoff_hz = 5500.0
	add_child(_fire_loop)
	_load_settings()
	# The respawn stingers (G-1171) are synthesised once, off the main thread.
	Stingers.warm()


func _exit_tree() -> void:
	Stingers.settle()
	# Tests and tools end here: collect the loads nobody asked for so they are not reported as
	# leaks at exit (G-456). On a phone the process just ends; nothing waits.
	if library != null and DisplayServer.get_name() == "headless":
		library.drain()


func _loop_player(id: String, bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.name = id.replace(".", "_")
	add_child(p)
	p.set_meta(&"id", id)
	return p


func _pool_player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


# --- settings ---------------------------------------------------------------------------

func _load_settings() -> void:
	enabled = str(SaveStore.new(settings_path).read().section(SOUND_KEY, "on")) != "off"
	_apply_enabled()


## Sound on or off (pause menu); remembered across launches.
func set_enabled(on: bool) -> void:
	enabled = on
	var store := SaveStore.new(settings_path).read()
	store.set_section(SOUND_KEY, "on" if on else "off")
	store.write()
	_apply_enabled()
	enabled_changed.emit(on)


func toggle() -> void:
	set_enabled(not enabled)


## "Sound: On" / "Sound: Off" for the menu button.
func label() -> String:
	return Tr.t("set.sound", [&"set.on" if enabled else &"set.off"])


func _apply_enabled() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), not enabled)


# --- the player's vehicle ---------------------------------------------------------------

## The player's vehicle engine: call every frame while driving (kind from SoundProfiles.sound_kind).
func set_engine(kind: String, speed: float, accelerator: float, dt: float = -1.0) -> void:
	var step := get_process_delta_time() if dt < 0.0 else dt
	var k := SoundProfiles.sound_kind(kind)
	if engine != null and engine.kind != k:
		engine_off(false)
	if engine == null:
		engine = EngineVoice.new()
		engine.name = "Engine"
		add_child(engine)
		engine.setup(library, k, false, true)
	engine.drive(step, speed, accelerator)
	_speed = speed
	var p := SoundProfiles.engine(k)
	var share := clampf(absf(speed) / float(p["top_speed"]), 0.0, 1.0)
	_loop(_wind, float(p["wind"]) * share * share * 0.6, 0.8 + share * 0.8)


## Getting out or switching off: the stop sound plays and the loops fade.
func engine_off(play_sound: bool = true) -> void:
	if engine == null:
		return
	engine.stop(play_sound)
	_fading.append(engine)
	engine = null
	_loop(_wind, 0.0, 1.0)


func horn(kind: String = "car") -> void:
	var k := SoundProfiles.sound_kind(kind)
	_one_shot(_vehicle_pool, "horn.%s" % k, 1.0, 1.0)
	var key := "horn:%s" % k
	_counts[key] = int(_counts.get(key, 0)) + 1


## A door shutting: a car's thunk, a bus's air door, an auto or bike's seat.
func door(kind: String = "car") -> void:
	var k := SoundProfiles.sound_kind(kind)
	var id := "door.%s" % k
	if not library.has(id):
		id = "door.auto" if k in ["bike", "thumper", "auto"] else "door.car"
	_one_shot(_world_pool, id, 1.0, 0.96 + rng.randf() * 0.08)
	_counts["door"] = int(_counts["door"]) + 1


## A crash: strength is the change of speed in m/s.
func crash(strength: float) -> void:
	var loud := clampf(strength / 8.0, 0.25, 1.0)
	_one_shot(_vehicle_pool, "vehicle.crash.heavy" if strength > 4.0 else "vehicle.crash.light", loud, 1.0)


## A person's voice in 3D (G-884; kinds in `NpcReactions.VOICES`: "pain", "panic", "shout",
## "down", "effort"), `pitch_bias` from `NpcReactions.voice_pitch` (who they are). Several people
## can cry out at once: each of the VOICE_PLAYERS 3D players has its own cooldown (a player that started
## less than VOICE_GAP s ago is not taken over), and `speaker` (any stable id, -1 none) is not heard
## again within SPEAKER_GAP s, so one person does not stutter while a crowd still sounds like a
## crowd. Game time (`GameLoop.game_seconds`), never the wall clock. A kind with no recordings of its
## own borrows another's (`VOICE_FALLBACK`) at its own pitch and level.
func npc_react(kind: String, at: Vector3, pitch_bias: float = 1.0, speaker: int = -1) -> void:
	if not enabled or library == null or _voice_3d.is_empty():
		return
	var now := GameLoop.game_seconds
	if speaker != -1 and _speakers.has(speaker) and now - _speakers[speaker] < SPEAKER_GAP:
		_counts["npc.held"] = int(_counts.get("npc.held", 0)) + 1
		return
	var player: AudioStreamPlayer3D = null
	var oldest := INF
	for i in _voice_3d.size():
		var p := _voice_3d[i]
		if not p.playing:
			player = p
			break
		var started := _voice_started[i]
		if now - started >= VOICE_GAP and started < oldest:
			oldest = started
			player = p
	if player == null:
		_counts["npc.dropped"] = int(_counts.get("npc.dropped", 0)) + 1
		return
	var ids := _voice_ids(kind)
	var shape := Vector2(1.0, 0.88)
	if ids.is_empty():
		if VOICE_FALLBACK.has(kind):
			shape = VOICE_FALLBACK[kind] as Vector2
		ids = _voice_ids(str(VOICE_BORROWS.get(kind, NpcReactions.PAIN)))
	if ids.is_empty():
		ids = _voice_ids(NpcReactions.PAIN)
	if ids.is_empty():
		return
	var picked := ids[rng.randi() % ids.size()]
	var s := library.stream(picked)
	if s == null:
		return
	player.stream = s
	player.global_position = at
	player.volume_linear = shape.y * float(VOICE_GAIN.get(kind, 1.0))
	player.pitch_scale = clampf((0.94 + rng.randf() * 0.12) * pitch_bias * shape.x, 0.72, 1.4)
	player.play()
	_voice_started[_voice_3d.find(player)] = now
	if speaker != -1:
		_speakers[speaker] = now
		if _speakers.size() > 64:
			for k: int in _speakers.keys():
				if now - _speakers[k] >= SPEAKER_GAP:
					_speakers.erase(k)
	_counts["npc.%s" % kind] = int(_counts.get("npc.%s" % kind, 0)) + 1


## The manifest's recordings of a voice kind (cached: the manifest does not change in play).
func _voice_ids(kind: String) -> PackedStringArray:
	if not _voice_cache.has(kind):
		_voice_cache[kind] = library.ids_with("npc.%s." % kind)
	return _voice_cache[kind]


## People's voices playing now (tests, the debug panel).
func voices_playing() -> int:
	var n := 0
	for p in _voice_3d:
		if p.playing:
			n += 1
	return n


## Dramatic fire ignition sound in 3D when a crash catches fire.
func fire_burst(at: Vector3, strength: float = 0.8) -> void:
	if not enabled or library == null or _fire_burst_3d.is_empty():
		return
	var s := library.stream("vehicle.fire.burst")
	if s == null:
		return
	var player := _fire_burst_3d[0]
	for p in _fire_burst_3d:
		if not p.playing:
			player = p
			break
	player.stream = s
	player.global_position = at
	player.volume_linear = clampf(0.45 + 0.55 * strength, 0.35, 1.0)
	player.pitch_scale = 0.94 + rng.randf() * 0.14
	player.play()
	_counts["fire_burst"] = int(_counts.get("fire_burst", 0)) + 1


## 3D crackling loop around active burning vehicles/debris.
func set_fire_loop(on: bool, at: Vector3 = Vector3.ZERO, gain: float = 0.72) -> void:
	_fire_target_gain = clampf(gain, 0.0, 1.0) if (on and enabled) else 0.0
	if _fire_loop == null:
		return
	if on:
		_fire_loop.global_position = at
		if _fire_loop.stream == null and library != null:
			_fire_loop.stream = library.stream("vehicle.fire.loop")


var _skid_level: float = 0.0


## Tyre squeal while sliding: 0 gripping … 1 a full drift (quiet below a small slide). `leans`
## (a motorcycle/bike) gets a quieter, lower scrape instead of a car's full tyre screech — a
## leaning vehicle doesn't drag its tyres sideways the same way a car does.
func set_skid(level: float, leans: bool = false) -> void:
	var a := clampf(level, 0.0, 1.0)
	_skid_level = a
	var loud := 0.0 if a < 0.08 else (a - 0.08) / 0.92
	if leans:
		_loop(_skid, loud * 0.3, 0.65 + a * 0.2)
	else:
		_loop(_skid, loud * 0.9, 0.85 + a * 0.45)


func set_siren(on: bool) -> void:
	_loop(_siren, 0.7 if on else 0.0, 1.0)


## The reversing beeper of the player's bus or lorry (owner, 28 Nov 2026): on while it backs up.
func set_reverse_beeper(on: bool) -> void:
	if on and not _beeper.playing:
		_counts["reverse_beep"] = int(_counts.get("reverse_beep", 0)) + 1
		# Each time it starts, from the start of a beep (not half-way through the gap).
		_loop(_beeper, 0.55, 1.0)
		if _beeper.playing:
			_beeper.seek(0.0)
		return
	_loop(_beeper, 0.55 if on else 0.0, 1.0)


func reverse_beeper_on() -> bool:
	return _beeper != null and _beeper.playing


## A police siren somewhere near: 0 off … 1 right beside the player.
func set_police_siren(level: float) -> void:
	_loop(_police, clampf(level, 0.0, 1.0) * 0.5, 1.0)


func cue(name: String) -> void:
	if name == "hover":
		var now := Time.get_ticks_msec()
		if now - _hover_msec < 45:
			return
		_hover_msec = now
	_counts["cue.%s" % name] = int(_counts.get("cue.%s" % name, 0)) + 1
	var is_ui := name in ["cash", "chime", "fanfare", "fail", "hover", "select", "back", "reveal", "click"]
	var gain := 0.55 if name == "hover" else (0.78 if name == "reveal" else 1.0)
	var pitch := (0.98 + rng.randf() * 0.05) if name == "hover" else 1.0
	_one_shot(_ui_pool if is_ui else _world_pool, "cue.%s" % name, gain, pitch)


## A blow meeting a body (G-1303, `MeleeSounds`): the recorded punch or kick (`kind` "punch",
## "kick") at a pitch and gain by the blow's `weight` 0..1 with a small random spread, and a
## synthesised body thud under the heavier ones. Counted as the cue (`cue.<kind>`) and the thud.
func melee_impact(kind: String, weight: float) -> void:
	var plan := MeleeSounds.plan(weight, rng.randf(), rng.randf())
	_counts["cue.%s" % kind] = int(_counts.get("cue.%s" % kind, 0)) + 1
	_one_shot(_world_pool, "cue.%s" % kind, float(plan["gain"]), float(plan["pitch"]))
	var thud := int(plan["thud"])
	if thud < 0 or _world_pool.is_empty():
		return
	_counts["melee_thud"] = int(_counts.get("melee_thud", 0)) + 1
	var player := _world_pool[0]
	for p in _world_pool:
		if not p.playing:
			player = p
			break
	player.stream = MeleeSounds.thud(thud)
	player.volume_linear = float(plan["thud_gain"])
	player.pitch_scale = float(plan["thud_pitch"])
	player.play()


## A respawn stinger (G-1171, `Stingers.IDS`: busted, knocked, wake, walkout, star) on the World
## bus (the Effects slider, G-1205), heard while the game is paused behind a panel. A new stinger
## cuts the one playing.
func stinger(id: String) -> void:
	var s := Stingers.stream(id)
	if s == null:
		return
	if _stinger == null:
		_stinger = _pool_player(&"World")
		_stinger.name = "Stinger"
		_stinger.process_mode = Node.PROCESS_MODE_ALWAYS
	_counts["stinger.%s" % id] = int(_counts.get("stinger.%s" % id, 0)) + 1
	_stinger.stream = s
	_stinger.volume_linear = 1.0
	_stinger.play()


var _stinger: AudioStreamPlayer = null


## Loading & title theme music: fades smoothly in or out on the UI bus.
func set_loading_music(on: bool, target_gain: float = 0.44) -> void:
	_music_target = clampf(target_gain, 0.0, 1.0) if on else 0.0
	if _music == null:
		return
	if on and _music_gain <= 0.001:
		_music_gain = minf(0.05, _music_target)
		_loop(_music, _music_gain, 1.0)


# --- on foot ----------------------------------------------------------------------------

## Walking and running: call every frame on foot. Footsteps fall at the stride's cadence
## (`SoundProfiles.step_interval`), alternating feet, splashing when the ground is wet.
func walk(dt: float, speed: float, grounded: bool, wet: bool) -> void:
	if not grounded or speed < 0.6:
		_step_clock = SoundProfiles.step_interval(speed) * 0.6
		return
	_step_clock += dt
	var interval := SoundProfiles.step_interval(speed)
	if _step_clock < interval:
		return
	_step_clock -= interval
	_step_side = -_step_side
	var ids := library.ids_with("step.wet." if wet else "step.dry.")
	if ids.is_empty():
		return
	var run := clampf((speed - 2.0) / 3.0, 0.0, 1.0)
	_one_shot(_world_pool, ids[rng.randi_range(0, ids.size() - 1)], (0.75 + 0.5 * run) * step_gain, 0.92 + rng.randf() * 0.16)
	_counts["footstep"] = int(_counts["footstep"]) + 1
	_counts["wet_footstep" if wet else "dry_footstep"] = int(_counts.get("wet_footstep" if wet else "dry_footstep", 0)) + 1


## Landing after a jump or drop: strength 0..1.
func land(strength: float) -> void:
	_one_shot(_world_pool, "step.land", 0.4 + 0.6 * clampf(strength, 0.0, 1.0), 1.0)
	_counts["land"] = int(_counts["land"]) + 1


# --- traffic and the place --------------------------------------------------------------

## Where the player hears from (the camera): traffic is picked by distance from here.
func set_listener(position: Vector3, yaw: float) -> void:
	listener = position
	listener_yaw = yaw
	ambience.listener = position


## The traffic round the player: [{id: int, position: Vector3, speed: float, kind: String}].
## The nearest few are heard as their own engines in 3D; vehicles that have stood a while may
## honk, more in the rushes (`SoundProfiles.honk_chance`).
func set_traffic(traffic: Array[Dictionary], dt: float, hour: float) -> void:
	var near: Array[Dictionary] = []
	for t in traffic:
		var d := (t["position"] as Vector3).distance_to(listener)
		if d < TRAFFIC_HEARD:
			near.append({"t": t, "d": d})
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	near = near.slice(0, TRAFFIC_VOICES)
	var keep := {}
	for n in near:
		keep[int((n["t"] as Dictionary)["id"])] = true
	for id: int in _traffic.keys():
		if not keep.has(id):
			var gone: EngineVoice = _traffic[id]
			gone.stop(false)
			_fading.append(gone)
			_traffic.erase(id)
	for n in near:
		var t: Dictionary = n["t"]
		var id: int = t["id"]
		var kind := SoundProfiles.sound_kind(str(t.get("kind", "car")))
		var voice: EngineVoice = _traffic.get(id, null)
		if voice != null and voice.kind != kind:
			voice.stop(false)
			_fading.append(voice)
			voice = null
		if voice == null:
			voice = EngineVoice.new()
			add_child(voice)
			voice.setup(library, kind, true, false)
			_traffic[id] = voice
		voice.global_position = t["position"]
		var d: float = n["d"]
		var edge := clampf((TRAFFIC_HEARD - d) / (TRAFFIC_HEARD * 0.25), 0.0, 1.0)
		var speed: float = t.get("speed", 0.0)
		voice.drive(maxf(dt, 0.0001), speed, 0.35 if speed > 0.5 else 0.0, 0.6 * edge)
	_honks(traffic, dt, hour)


func _honks(traffic: Array[Dictionary], dt: float, hour: float) -> void:
	if dt <= 0.0:
		return
	_honk_wait = maxf(0.0, _honk_wait - dt)
	var seen := {}
	for t in traffic:
		var pos: Vector3 = t["position"]
		if pos.distance_to(listener) > HONK_HEARD:
			continue
		var id: int = t["id"]
		seen[id] = true
		var stood := float(_stood.get(id, 0.0)) + dt if float(t.get("speed", 0.0)) < 0.3 else 0.0
		_stood[id] = stood
		if _honk_wait > 0.0 or rng.randf() >= SoundProfiles.honk_chance(hour, stood) * dt:
			continue
		var player: AudioStreamPlayer3D = _horn_3d[0] if not _horn_3d[0].playing else _horn_3d[1]
		var s := library.stream("horn.%s" % SoundProfiles.sound_kind(str(t.get("kind", "car"))))
		if s != null:
			player.stream = s
			player.global_position = pos
			player.volume_linear = 0.8
			player.play()
		_counts["traffic_honk"] = int(_counts["traffic_honk"]) + 1
		_stood[id] = 0.0
		_honk_wait = 1.2 + rng.randf() * 1.5
	for id: int in _stood.keys():
		if not seen.has(id):
			_stood.erase(id)


## The kind of street round the player (`PlaceMap.KINDS`, "" unknown): the market murmur, the tea
## stall and the far temple bell follow it.
func set_street(kind: StringName) -> void:
	_street = kind


## A calm place (0..1): the street and the city beds fade, the temple bell is heard more often.
func set_calm(level: float) -> void:
	_calm = clampf(level, 0.0, 1.0)


## A temple bell close by (its own recording, not the far ambience one), for the lamp and the walk round.
func bell(gain: float = 0.7) -> void:
	ambience.ring("bell.temple", 5.0, 12.0, gain)


## The place round the player, for the ambience: metres to the sea (INF inland), how busy the
## roads are (0..1), and whether the player sits inside a closed vehicle.
func set_place(coast_metres: float, traffic_level: float, enclosed: bool) -> void:
	_coast = coast_metres
	_traffic_level = traffic_level
	_enclosed = enclosed
	if engine == null:
		var sea_air := 0.0 if is_inf(coast_metres) else maxf(0.0, 1.0 - coast_metres / 450.0)
		var air_gain := (0.04 + 0.14 * sea_air) * (0.25 if enclosed else 1.0)
		_loop(_wind, air_gain if active else 0.0, 0.85 + 0.15 * sea_air)


## Silence everything sustained (pause, menus): engines, sirens, skids, traffic, beds.
func suspend() -> void:
	engine_off(false)
	_loop(_wind, 0.0, 1.0)
	set_siren(false)
	set_police_siren(0.0)
	set_reverse_beeper(false)
	set_skid(0.0)
	set_traffic([], 0.0, 12.0)
	ambience.stop_all()
	rail.stop_all()
	set_loading_music(false)
	set_fire_loop(false)
	if _fire_loop != null and _fire_loop.playing:
		_fire_loop.stop()
	_fire_gain = 0.0
	active = false


func _process(dt: float) -> void:
	if _music != null and (_music.playing or _music_target > 0.0):
		var rate := 0.65 if _music_target > _music_gain else 0.45
		_music_gain = move_toward(_music_gain, _music_target, dt * rate)
		_loop(_music, _music_gain, 1.0)
	if _fire_loop != null and (_fire_loop.playing or _fire_target_gain > 0.0):
		_fire_gain = move_toward(_fire_gain, _fire_target_gain, dt * (2.2 if _fire_target_gain > _fire_gain else 0.8))
		if _fire_loop.stream != null:
			_fire_loop.volume_linear = maxf(_fire_gain, 0.00001)
			if _fire_gain > 0.001 and not _fire_loop.playing:
				_fire_loop.play()
			elif _fire_gain <= 0.001 and _fire_loop.playing:
				_fire_loop.stop()
	for v: EngineVoice in _fading.duplicate():
		if v.done():
			_fading.erase(v)
			v.queue_free()
		else:
			v.drive(dt, 0.0, 0.0)
	rail.update(dt)
	if active:
		var clock: GameClock = GameLoop.clock
		ambience.update(dt, {"hour": clock.hour, "rain": Weather.rain_level(), "coast": _coast, "traffic": _traffic_level, "enclosed": _enclosed, "street": _street, "calm": _calm})


# --- players ----------------------------------------------------------------------------

## Sets a looped player's level and pitch; starts it when heard, stops it when silent.
func _loop(player: AudioStreamPlayer, gain: float, pitch: float) -> void:
	if player.stream == null and gain > 0.0:
		player.stream = library.stream(str(player.get_meta(&"id")))
	if player.stream == null:
		return
	player.pitch_scale = pitch
	player.volume_linear = maxf(gain, 0.00001)
	if gain > 0.0005 and not player.playing:
		player.play()
	elif gain <= 0.0005 and player.playing:
		player.stop()


func _one_shot(pool: Array[AudioStreamPlayer], id: String, gain: float, pitch: float) -> void:
	var s := library.stream(id)
	if s == null:
		return
	var player := pool[0]
	for p in pool:
		if not p.playing:
			player = p
			break
	player.stream = s
	player.volume_linear = gain
	player.pitch_scale = pitch
	player.play()


## What the sound system is doing, for tests and the debug snapshot.
func state() -> Dictionary:
	var traffic := []
	for id: int in _traffic:
		traffic.append({"id": id, "kind": (_traffic[id] as EngineVoice).kind})
	return {
		"enabled": enabled,
		"engine": null if engine == null else {"kind": engine.kind, "rpm": roundi(engine.rpm), "gear": engine.gear},
		"skid": _skid_level,
		"traffic": traffic,
		"ambience": ambience.active(),
		"rail": rail.playing(),
		"played": _counts.merged(ambience.played).merged(rail.played),
		"synth_engines": library.synth_engine_kinds(),
	}
