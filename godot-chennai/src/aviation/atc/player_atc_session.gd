class_name PlayerAtcSession
extends RefCounted
## What the player hears and may ask the tower (airport contract Part C; decision G-2206): a short
## list of requests that make sense where the player is (`options`: TAXI at the gate, TAKEOFF at
## the holding point, LAND in the air, GO AROUND on the approach, VACATE on the runway, SAY AGAIN
## always), what they say when they press one, the tower's answer and the next step to show under
## it (`choose`, `next_step`). A HUD draws these; nothing here touches the scene. The player's own
## lines go into the tower's `messages` too, so the radio log reads in order.

var tower: Tower
var id: StringName = &""
var callsign: String = ""
## The player's last line, and the tower's answers to it (messages as `AtcPhrases.message`).
var last_said: Dictionary = {}
var last_replies: Array[Dictionary] = []


func _init(p_tower: Tower, p_id: StringName, p_callsign: String) -> void:
	tower = p_tower
	id = p_id
	callsign = p_callsign


## The requests to offer now: `[{request: StringName, label: String}]`, SAY AGAIN last.
func options(a: AtcAircraft) -> Array[Dictionary]:
	var reqs: Array[StringName] = []
	var state := tower.state_of(id)
	var on_runway := tower.occupants().has(id)
	if a.on_ground:
		if on_runway and state not in [&"lined_up", &"takeoff", &"crossing"]:
			reqs.append(&"vacate")
		elif state in [&"", &"idle", &"parked", &"departed", &"gone"]:
			if state in [&"", &"idle", &"parked"]:
				reqs.append(&"pushback")
			reqs.append(&"taxi")
		elif state in [&"holding", &"lined_up"]:
			reqs.append(&"takeoff")
		elif state in [&"taxi_out", &"cross_wait"] and a.flat().distance_to(tower.holding_point()) <= Tower.ARRIVE_REACH * 2.0:
			reqs.append(&"takeoff")
	else:
		if state in [&"queued", &"cleared"]:
			reqs.append(&"go_around")
		elif state != &"takeoff":
			reqs.append(&"landing")
	reqs.append(&"say_again")
	var out: Array[Dictionary] = []
	for r in reqs:
		out.append({"request": r, "label": Tr.t(AtcPhrases.button_key(r))})
	return out


## The player presses a request: says it, asks the tower, and returns
## `{said: String, reply: String, next: String, clearance: Dictionary}`.
func choose(req: StringName, a: AtcAircraft) -> Dictionary:
	var args := {"tower": tower.tower_name(), "callsign": callsign, "runway": tower.active_runway}
	last_said = AtcPhrases.message(callsign, id, AtcPhrases.request_key(req), args, &"request")
	tower.messages.append(last_said)
	var before := tower.messages.size()
	tower.request(id, req)
	last_replies = []
	for i in range(before, tower.messages.size()):
		var m := tower.messages[i]
		if m["to"] == id and str(m["from"]) == "tower":
			last_replies.append(m)
	var reply := ""
	for m in last_replies:
		reply = str(m["text"]) if reply == "" else reply + "\n" + str(m["text"])
	return {"said": str(last_said["text"]), "reply": reply, "next": str(next_step(a)["text"]), "clearance": tower.clearance_for(id)}


## What the player should do now: `{step: StringName, key: String, text: String}`.
func next_step(a: AtcAircraft) -> Dictionary:
	var step := _step(a)
	var key := AtcPhrases.next_key(step)
	return {"step": step, "key": key, "text": Tr.t(key, {"runway": tower.active_runway})}


func _step(a: AtcAircraft) -> StringName:
	var state := tower.state_of(id)
	var c := tower.clearance_for(id)
	var kind: StringName = c.get("kind", &"") as StringName
	match state:
		&"taxi_out", &"taxi_in":
			if kind == &"hold_position":
				return &"hold"
			return &"taxi" if state == &"taxi_out" else &"taxi_gate"
		&"cross_wait":
			return &"hold"
		&"crossing":
			return &"cross"
		&"holding":
			return &"hold" if kind == &"hold_short" and tower.last_message_for(id).get("phrase", &"") in [&"hold_short_landing", &"hold_short_spacing"] else &"request_takeoff"
		&"lined_up":
			return &"hold" if kind == &"hold_position" else &"line_up"
		&"takeoff":
			return &"takeoff"
		&"departed", &"gone":
			return &"climb_away" if not a.on_ground else &"request_taxi"
		&"queued":
			return &"approach"
		&"cleared":
			return &"land"
		&"go_around":
			return &"go_around"
		&"rollout", &"vacating":
			return &"vacate"
		&"parked":
			if tower.last_message_for(id).get("phrase", &"") == &"parked":
				return &"parked"
	if a.on_ground and tower.occupants().has(id):
		return &"leave_runway"
	if kind == &"pushback":
		return &"pushback"
	return &"request_taxi" if a.on_ground else &"request_landing"
