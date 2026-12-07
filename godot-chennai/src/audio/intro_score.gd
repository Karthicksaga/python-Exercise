class_name IntroScore
extends Node
## The opening film's sound (decision G-985), from the game's own library only (no new files, so
## no new licence rows): before the picture, the city waking in the dark (a far traffic bed, the
## koel, a crow) and the logo's sting (`cue.reveal`); then, as the picture comes up, the loading
## theme swells in and the bed comes closer, a bus sounds its horn down the street and an EMU horn
## answers far off; at the hold the theme settles under the title; during the settle it all hands
## over to the game's own ambience (`Sound`, which starts at play).
##
## Everything loads on the loader's threads (`Sound.library` asks for every file at start): a
## sound plays only once its file has arrived, so the main thread never waits for a decode.

## Bed level (of the bed's player, 0..1) per phase, and the loading theme's level.
const BED := {"dark": 0.035, "glide": 0.1, "hold": 0.085}
const MUSIC := {"dark": 0.0, "glide": 0.42, "hold": 0.3}
## One-shots on the glide, by its progress: [u, id or prefix, gain, pitch].
const GLIDE_CUES: Array[Array] = [
	[0.08, "bird.koel.", 0.55, 1.0],
	[0.5, "horn.bus", 0.22, 0.97],
	[0.82, "rail.horn.sr", 0.16, 1.0],
]
## Seconds between birds in the dark and at the hold.
const BIRD_GAP := Vector2(7.0, 14.0)

var bed_gain: float = 0.0
var music_target: float = 0.0
## What was played, for tests: id → count.
var played: Dictionary = {}

var _bed: AudioStreamPlayer
var _shots: Array[AudioStreamPlayer] = []
var _bed_target: float = 0.0
var _next_bird: float = 3.0
var _glide_done: int = 0
var _rng := RandomNumberGenerator.new()
var _revealed: bool = false


func _ready() -> void:
	_rng.seed = 2477
	_bed = AudioStreamPlayer.new()
	_bed.name = "Bed"
	_bed.bus = &"Music"  # the opening's score follows the Music slider (G-1205)
	add_child(_bed)
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = &"World"
		add_child(p)
		_shots.append(p)


## One frame: `phase` the director's phase name, `glide_u` its progress, `logo_t` seconds into the
## logo's sting. Music is left to the game from the settle on.
func step(dt: float, phase: StringName, glide_u: float, logo_t: float) -> void:
	if not _revealed and logo_t >= 0.3:
		_revealed = true
		Sound.cue("reveal")
		_count("cue.reveal")
	_bed_target = float(BED.get(phase, 0.0))
	if phase in [&"dark", &"glide", &"hold"]:
		# Every frame: the composition root sets its own levels when loading starts and when the
		# title shows; the film's build-up wins (setting a target costs nothing).
		music_target = float(MUSIC[phase])
		force_music()
	bed_gain = move_toward(bed_gain, _bed_target, dt * (0.05 if _bed_target > bed_gain else 0.08))
	_set_bed(bed_gain)
	if phase == &"glide":
		while _glide_done < GLIDE_CUES.size() and glide_u >= float(GLIDE_CUES[_glide_done][0]):
			var cue := GLIDE_CUES[_glide_done]
			_play(str(cue[1]), float(cue[2]), float(cue[3]))
			_glide_done += 1
	elif phase == &"dark" or phase == &"hold":
		_next_bird -= dt
		if _next_bird <= 0.0:
			_next_bird = _rng.randf_range(BIRD_GAP.x, BIRD_GAP.y)
			_play("bird.koel." if _rng.randf() < 0.7 else "bird.crow.", 0.45, 1.0)


## The film is over: the bed fades (the game's ambience has taken over).
func finish() -> void:
	_bed_target = 0.0
	music_target = 0.0


## Sets the loading theme's target level (`Sound` fades to it).
func force_music() -> void:
	Sound.set_loading_music(music_target > 0.0, music_target)


func _set_bed(gain: float) -> void:
	if _bed.stream == null:
		if gain <= 0.0005:
			return
		_bed.stream = _ready_stream("bed.city")
		if _bed.stream == null:
			return
	_bed.volume_linear = maxf(gain, 0.00001)
	if gain > 0.0005 and not _bed.playing:
		_bed.play()
	elif gain <= 0.0005 and _bed.playing:
		_bed.stop()


## A one-shot by id, or a random one of the ids starting with `id_or_prefix` (ending in a dot).
func _play(id_or_prefix: String, gain: float, pitch: float) -> void:
	var id := id_or_prefix
	if id_or_prefix.ends_with("."):
		var ids := Sound.library.ids_with(id_or_prefix)
		if ids.is_empty():
			return
		id = ids[_rng.randi_range(0, ids.size() - 1)]
	var s := _ready_stream(id)
	if s == null:
		return
	var player := _shots[0]
	for p in _shots:
		if not p.playing:
			player = p
			break
	player.stream = s
	player.volume_linear = gain
	player.pitch_scale = pitch
	player.play()
	_count(id)


func _count(id: String) -> void:
	played[id] = int(played.get(id, 0)) + 1


## The stream for an id if its file has arrived; null while it is still loading (never waits).
static func _ready_stream(id: String) -> AudioStream:
	var library := Sound.library
	if library == null or not library.has(id):
		return null
	var path := library.path_of(id)
	if path == "":
		return null
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return null
	return library.stream(id)
