class_name TrafficDamage
extends Node
## AI traffic the player has set on fire (decision G-990). Hits are judged by `Driving` (each view
## keeps its own `VehicleHealth`) and the fire is drawn by `DrivingWiring`; this node does what
## only the life layer can, between the AI's steps:
## - a vehicle whose bonnet is in flames stops where it is: its agent is held, it is no longer
##   drawn by the AI (`CityLife.taken`, so nobody sits in it) and walkers near by run off;
## - once the wreck has faded it is handed back: hidden, repaired and the agent let go to a new
##   place out of sight (the AI's respawn);
## - a view whose agent was respawned while it was only dented is a new vehicle: clean again.

## Walkers within this many metres of a vehicle catching fire run off for this long.
const SCARE_REACH := 14.0
const SCARE_SECONDS := 8.0

var life: CityLife
## Agents stopped by fire (agent id -> true).
var burning: Dictionary[int, bool] = {}


static func make(city_life: CityLife) -> TrafficDamage:
	var t := TrafficDamage.new()
	t.name = "TrafficDamage"
	t.life = city_life
	return t


func _ready() -> void:
	life.between_steps.connect(_step)


func _step(_dt: float) -> void:
	if life.population == null:
		return
	var traffic := life.population.traffic
	for i in mini(life.views.size(), traffic.agents.size()):
		var view := life.views[i]
		if view.body == null:
			continue
		var a := traffic.agents[i]
		if view.body_generation < 0:
			view.body_generation = a.generation
		if burning.has(i):
			if view.body.fade() >= 1.0:
				_hand_back(i, view, a)
			continue
		if view.disabled():
			if life.taken.has(i):
				continue  # carjacked: the player's now
			traffic.hold(a)
			life.taken[i] = true
			burning[i] = true
			life.population.walkers.scare(a.pos, SCARE_REACH, SCARE_SECONDS)
			life.report_incident(&"fire", a.pos)
		elif view.body_generation >= 0 and view.body_generation != a.generation:
			view.repair()


func _hand_back(i: int, view: TrafficVehicleView, a: AgentSystem.Agent) -> void:
	burning.erase(i)
	life.taken.erase(i)
	view.set_shown(false)
	view.repair()
	view.model.position.y = float(view.model.get_meta(&"rest_y", view.model.position.y))
	life.population.traffic.let_go(a, true, life.focus_world())
