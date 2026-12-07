## The game's content tables (G-41): the 21 stages, the city jobs, enemy groups, parking, the
## gangs, their crews and the weapon pickups, loaded from the JSON baked from the Three.js game
## (`tools/rules/export_content.ts`) into typed rules objects. Parking, gangs, crews and pickups
## stay plain Dictionaries in the TS shapes (they are placement data for the world and AI).
class_name GameContent
extends RefCounted

const DEFAULT_PATH := "res://src/missions/content/content.json"
const V2_PATH := "res://src/missions/content/missions_v2.json"
const ANCHORS_PATH := "res://src/missions/content/anchors.json"
## G-917: the weapon pickups and the police-station rack rule (Godot-only data, never baked; its
## spots replace any `pickups` a re-bake of content.json brings back).
const PICKUPS_PATH := "res://src/missions/content/weapon_pickups.json"
const PICKUPS_FORMAT := "chennai-weapon-pickups"
## G-1410: the campaign (four acts and Cyclone Lifeline) and the places it was baked from.
const AAA_PATH := "res://src/missions/content/missions_aaa.json"
const AAA_ANCHORS_PATH := "res://src/missions/content/anchors_aaa.json"
const AAA_FORMAT := "chennai-missions-aaa"
## G-590: the open-world order over the missions (Godot-only overlay, never baked).
const WORLD_PATH := MissionGraph.DEFAULT_PATH
const FORMAT := "chennai-rules-content"
const VERSION := 1

## {x, z, yaw}
var spawn: Dictionary = {}
var parking: Array[Dictionary] = []
var missions: Array[MissionData.Mission] = []
## group name -> Array of EnemySpot
var enemies: Dictionary = {}
var jobs: Array[JobData.Job] = []
var gangs: Array[Dictionary] = []
var crews: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
## The rack at every police station (G-917): {id_prefix, weapon, ammo, crime}, or {} when the
## pickups file has none.
var police_rack: Dictionary = {}
## The life places {id, kind, name, x, z, radius} (home, hospital, gym, mall, cinema) and the
## short stories offered at them (`places.ts`, baked with the rest; G-131).
var places: Array[Dictionary] = []
var stories: Array[StoryRunner.Story] = []
## G-145: the extra missions (docs/mission-design.md §4) and the places and routes they were
## built from: {anchors: {name: {x, z, road, district, kerb}}, paths: {name: [{x, z}]}}.
var extras: Array[MissionData.Mission] = []
var anchors: Dictionary = {}
## G-1410: the campaign's missions (played like extras, from their act's contact) and its baked
## places, routes and stations {anchors, paths, stations}. Nothing in play reads the places (they are
## what the missions were baked from), so the 74 KB file is parsed on first use, not while loading.
var campaign: Array[MissionData.Mission] = []
var campaign_anchors: Dictionary:
	get:
		if _campaign_anchors.is_empty() and _campaign_anchors_path != "":
			var a: Variant = JSON.parse_string(FileAccess.get_file_as_string(_campaign_anchors_path))
			_campaign_anchors_path = ""
			if a is Dictionary:
				_campaign_anchors = a
		return _campaign_anchors
var _campaign_anchors: Dictionary = {}
var _campaign_anchors_path := ""
## G-590: strands, contacts and order (`MissionGraph`), or null for a content file other than the
## game's (tests that load a fixture keep the old linear stages).
var graph: MissionGraph = null
## Why loading failed, or "".
var error := ""


static func load_file(path: String = DEFAULT_PATH) -> GameContent:
	var c := GameContent.new()
	var text := FileAccess.get_file_as_string(path)
	if text == "":
		c.error = "cannot read %s" % path
		return c
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary):
		c.error = "%s is not a JSON object" % path
		return c
	c._fill(data)
	if path == DEFAULT_PATH:
		c._fill_pickups(PICKUPS_PATH)
		c._fill_v2(V2_PATH, ANCHORS_PATH)
		c._fill_campaign(AAA_PATH, AAA_ANCHORS_PATH)
		c.graph = MissionGraph.load_file(WORLD_PATH)
		if not c.graph.ok() and c.error == "":
			c.error = c.graph.error
	return c


func _fill(d: Dictionary) -> void:
	if d.get("format") != FORMAT or int(d.get("version", 0)) != VERSION:
		error = "unknown content format %s v%s" % [d.get("format"), d.get("version")]
		return
	spawn = d.get("spawn", {})
	for p: Dictionary in d.get("parking", []):
		parking.append(p)
	for m: Dictionary in d.get("missions", []):
		missions.append(MissionData.Mission.from_dict(m))
	var groups: Dictionary = d.get("enemies", {})
	for g: String in groups:
		var spots: Array[EnemySpot] = []
		for s: Dictionary in groups[g]:
			spots.append(EnemySpot.from_dict(s))
		enemies[g] = spots
	for j: Dictionary in d.get("jobs", []):
		jobs.append(JobData.Job.from_dict(j))
	for g: Dictionary in d.get("gangs", []):
		gangs.append(g)
	for c: Dictionary in d.get("crews", []):
		crews.append(c)
	for p: Dictionary in d.get("pickups", []):
		pickups.append(p)
	for p: Dictionary in d.get("places", []):
		places.append(p)
	for s: Dictionary in d.get("stories", []):
		stories.append(_story(s))


## The pickups file (G-917): its spots replace the content file's; the police rack rule.
func _fill_pickups(pickups_path: String) -> void:
	if not FileAccess.file_exists(pickups_path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(pickups_path))
	if not (data is Dictionary) or (data as Dictionary).get("format") != PICKUPS_FORMAT:
		error = "%s is not a %s file" % [pickups_path, PICKUPS_FORMAT]
		return
	var d: Dictionary = data
	pickups.clear()
	for p: Dictionary in d.get("spots", []):
		pickups.append(p)
	var rack: Variant = d.get("police_rack", {})
	police_rack = rack if rack is Dictionary else {}


func _fill_v2(missions_path: String, anchors_path: String) -> void:
	var v2: Variant = JSON.parse_string(FileAccess.get_file_as_string(missions_path))
	if not (v2 is Dictionary):
		error = "cannot read %s" % missions_path
		return
	var d2: Dictionary = v2
	for p: Dictionary in d2.get("parking", []):
		parking.append(p)
	for m: Dictionary in d2.get("missions", []):
		extras.append(MissionData.Mission.from_dict(m))
	var a: Variant = JSON.parse_string(FileAccess.get_file_as_string(anchors_path))
	if a is Dictionary:
		anchors = a


## G-1410: the campaign file: its parking spots and enemy groups join the rest.
func _fill_campaign(missions_path: String, anchors_path: String) -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(missions_path))
	if not (data is Dictionary) or (data as Dictionary).get("format") != AAA_FORMAT:
		if error == "":
			error = "cannot read %s" % missions_path
		return
	var d: Dictionary = data
	for p: Dictionary in d.get("parking", []):
		parking.append(p)
	var groups: Dictionary = d.get("enemies", {})
	for g: String in groups:
		var spots: Array[EnemySpot] = []
		for s: Dictionary in groups[g]:
			spots.append(EnemySpot.from_dict(s))
		enemies[g] = spots
	for m: Dictionary in d.get("missions", []):
		campaign.append(MissionData.Mission.from_dict(m))
	_campaign_anchors_path = anchors_path


## The extras and the campaign: every mission played from a contact rather than as a stage.
func all_extras() -> Array[MissionData.Mission]:
	var out: Array[MissionData.Mission] = extras.duplicate()
	out.append_array(campaign)
	return out


static func _story(d: Dictionary) -> StoryRunner.Story:
	var steps: Array = []
	for st: Dictionary in d.get("steps", []):
		if str(st.get("type", "")) == "activity":
			steps.append(StoryRunner.Step.make_activity(str(st.get("label", "")), str(st.get("place", "")), str(st.get("activity", "")), float(st.get("x", 0.0)), float(st.get("z", 0.0)), float(st.get("radius", 0.0))))
		else:
			steps.append(MissionData.Objective.from_dict(st))
	var story := StoryRunner.Story.make(str(d.get("id", "")), int(d.get("reward", 0)), str(d.get("offeredAt", "")), steps)
	story.title = str(d.get("title", ""))
	story.brief = str(d.get("brief", ""))
	story.ending = str(d.get("ending", ""))
	return story


func ok() -> bool:
	return error == ""


func mission(id: String) -> MissionData.Mission:
	for m in missions:
		if m.id == id:
			return m
	return null


func job(id: String) -> JobData.Job:
	for j in jobs:
		if j.id == id:
			return j
	return null


func place(id: String) -> Dictionary:
	for p in places:
		if p["id"] == id:
			return p
	return {}


func parked(id: String) -> Dictionary:
	for p in parking:
		if p["id"] == id:
			return p
	return {}


## Any stage or extra by id.
func any_mission(id: String) -> MissionData.Mission:
	var m := mission(id)
	if m != null:
		return m
	for e in extras:
		if e.id == id:
			return e
	for e in campaign:
		if e.id == id:
			return e
	return null
