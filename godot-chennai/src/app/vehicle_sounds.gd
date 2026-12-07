class_name VehicleSounds
extends Node
## Composition glue from `Driving` (vehicles) to the `Sound` autoload (audio), so neither knows the
## other (decision G-113, the Sound agent's "How other agents call it"): the engine every
## physics step while driving (speed and accelerator), off when the player gets out or is
## thrown; the horn (the siren on vehicles with one); a door or seat sound when a door shuts or
## the rider sits on an open seat; the crash thump by impact; tyre squeal from the sideways
## slide; the place's enclosure (a closed car or bus muffles the street); the reversing beeper of
## a bus, an ambulance or the goods carrier while it backs up in R.

## Sideways speed (m/s) that counts as a full slide for the squeal.
const FULL_SLIDE := 6.0
## Rolling back faster than this (m/s) in R sounds the beeper.
const BEEP_FROM := 0.2

var driving: Driving
## The sound system to drive (the `Sound` autoload unless a test gives its own).
var sound: SoundSystem = null


static func wire(d: Driving, system: SoundSystem = null) -> VehicleSounds:
	var s := VehicleSounds.new()
	s.name = "VehicleSounds"
	s.driving = d
	s.sound = system
	d.horn.connect(s._on_horn)
	d.boarding_event.connect(s._on_boarding)
	d.crashed.connect(s._on_crashed)
	d.bumped.connect(s._on_crashed)
	d.mode_changed.connect(s._on_mode)
	return s


func _ready() -> void:
	if sound == null:
		sound = get_node_or_null(^"/root/Sound") as SoundSystem
	process_physics_priority = 10  # after `Driving` and the vehicle step
	# The blast's boom and the fire warning (G-1325): synthesised once, off the main thread.
	BlastAudio.warm()
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.name = "Boom%d" % i
		p.bus = &"Vehicles"
		p.unit_size = 22.0
		p.max_distance = 260.0
		p.max_db = 6.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_booms.append(p)
	_warning = AudioStreamPlayer.new()
	_warning.name = "FireWarning"
	_warning.bus = &"Vehicles"
	add_child(_warning)


func _exit_tree() -> void:
	BlastAudio.settle()


var _booms: Array[AudioStreamPlayer3D] = []
var _warning: AudioStreamPlayer = null
## Booms and warnings played (tests: a headless run hears nothing).
var played: Dictionary[StringName, int] = {&"boom": 0, &"fire": 0}


## The `SoundProfiles` name of a vehicle (variant ids, with the race car's kind).
static func kind_of(v: Vehicle) -> String:
	if v.variant.id == &"race_car":
		return "race"
	return String(v.variant.id)


## Vehicles that beep when they back up: buses, ambulances and the goods carrier.
static func beeps_reversing(v: Vehicle) -> bool:
	return v.type.kind == &"bus" or v.type.kind == &"ambulance" or v.variant.id == &"goods_carrier"


func _physics_process(dt: float) -> void:
	if sound == null or not sound.active:
		return
	var v := driving.vehicle
	if driving.mode() != &"driving" or v == null:
		return
	sound.set_engine(kind_of(v), v.forward_speed(), maxf(0.0, v.throttle), dt)
	var side := v.global_basis.x.dot(v.linear_velocity)
	var speed := v.planar_velocity().length()
	var grounded := false
	for i in v.type.spec.wheels.size():
		if v.wheel_in_contact(i):
			grounded = true
			break
	var skid_level := 0.0
	if grounded and speed > 2.5:
		skid_level = maxf(v.drifting(), clampf(absf(side) / FULL_SLIDE, 0.0, 1.0))
		if v.handbrake and speed > 3.0 and not v.type.leans:
			skid_level = maxf(skid_level, clampf(speed / 12.0, 0.45, 0.85))
	sound.set_skid(skid_level, v.type.leans)
	sound.set_place(INF, 0.5, not v.type.open_seat)
	sound.set_reverse_beeper(beeps_reversing(v) and driving.gearbox.gear == "R" and v.forward_speed() < -BEEP_FROM)


func _on_mode(mode: StringName) -> void:
	if sound == null or mode == &"driving":
		return
	sound.engine_off(mode != &"thrown")
	sound.set_skid(0.0)
	sound.set_siren(false)
	sound.set_reverse_beeper(false)
	sound.set_place(INF, 0.5, false)


func _on_horn(v: Vehicle) -> void:
	if sound == null:
		return
	if v.has_siren():
		sound.set_siren(v.siren())
	else:
		sound.horn(kind_of(v))


func _on_boarding(v: Vehicle, event: StringName) -> void:
	if sound == null:
		return
	# A door shutting, or settling on an open seat (bikes and autos have no door to shut).
	if event == &"shut" or (event == &"seated" and v.type.entry.door == "none"):
		sound.door(kind_of(v))


func _on_crashed(_v: Vehicle, outcome: CrashRules.Outcome) -> void:
	if sound != null:
		sound.crash(outcome.impact_kmh / 3.6)


## Someone the player hit honks back (`DrivingWiring.reaction`): a horn of the kind hit.
func on_reaction(kind: StringName, _at: Vector3) -> void:
	if sound != null and sound.active:
		sound.horn(String(kind))


func on_fire_burst(at: Vector3, strength: float) -> void:
	if sound != null and sound.active:
		sound.fire_burst(at, strength)


## A vehicle blew up (G-990, G-1325): the synthesised boom where it was (heard far off), with the
## heavy crash recording on top of the fire's whoosh.
func on_explosion(_node: Node3D, at: Vector3) -> void:
	if sound == null or not sound.active or not sound.enabled:
		return
	sound.crash(12.0)
	var p := _booms[0]
	for b in _booms:
		if not b.playing:
			p = b
			break
	p.stream = BlastAudio.stream("boom")
	p.global_position = at
	p.pitch_scale = 0.93 + 0.1 * randf()
	p.play()
	played[&"boom"] += 1


## The driven vehicle caught fire (G-1321): a warning heard in the cabin (no countdown).
func on_fire_warning(_at: Vector3) -> void:
	if sound == null or not sound.active or not sound.enabled or _warning == null:
		return
	_warning.stream = BlastAudio.stream("fire")
	_warning.play()
	played[&"fire"] += 1


func on_fire_loop(on: bool, at: Vector3) -> void:
	if sound != null and sound.active:
		sound.set_fire_loop(on, at)


func on_npc_voice(kind: String, at: Vector3) -> void:
	if sound != null and sound.active:
		sound.npc_react(kind, at)
