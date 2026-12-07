extends "res://tools/rules/bake_missions_v2.gd"
## Bakes the places, routes and stations of the campaign (the four acts and Cyclone Lifeline of
## `suggestions/2026-11-28-godot-aaa-missions-proposal.md`, G-1410) from the real road and rail data
## into `src/missions/content/anchors_aaa.json`, the same way as the v2 missions are baked:
##
##   godot --headless --audio-driver Dummy --path . --script res://tools/rules/bake_missions_aaa.gd
##
## Places outside the city's own roads (the fishing harbour, Perambur, GST Road) are snapped onto
## the regional roads; a route marked `regional` searches the regional roads along its corridor.
## `tools/rules/build_missions_aaa.py` turns this file into the missions.

const CITY: Array[String] = ["trunk", "primary", "secondary", "tertiary", "residential"]
const MAIN_ROADS: Array[String] = ["trunk", "primary", "secondary", "tertiary"]

const AAA_ANCHORS := {
	# Act I: Dawn Hustle
	"kmb_farm": {"district": "Anna Nagar", "road": "2nd Avenue"},
	"kmb_market": {"district": "Koyambedu", "road": "Kaliamman Koil Street"},
	"reel_studio": {"district": "Vadapalani", "road": "Arcot Road"},
	"reel_cinema": {"district": "Thiyagaraya Nagar", "road": "Sir Thyagaraya Road"},
	"meter_stand": {"station": "Chennai Egmore", "road": "Gandhi Irwin Road"},
	"meter_drop": {"at": [3340.0, -3020.0]},
	# Act II: Harbour and Rail
	"kas_harbour": {"at": [9150.0, -4300.0]},
	"kas_marina": {"landmark": "marina-beach", "road": "Kamarajar Salai"},
	"exp_park": {"station": "Park"},
	"exp_egmore": {"station": "Chennai Egmore", "offset": [0.0, 60.0]},
	"exp_block": {"station": "Kodambakkam"},
	"ther_singer": {"district": "Mandaveli", "road": "Mandaveli Road"},
	"ther_temple": {"district": "Mylapore", "road": "East Mada Street"},
	# Act III: Northeast Monsoon
	"bo_start": {"district": "Thousand Lights", "road": "Anna Salai"},
	"bo_supply": {"district": "Royapettah", "road": "Royapettah High Road"},
	"bo_hospital": {"at": [3583.2, 196.6]},
	"cab_road": {"station": "Chennai Egmore", "road": "Gandhi Irwin Road", "offset": [40.0, 0.0]},
	"bandh_store": {"district": "Egmore", "road": "Pantheon Road"},
	"bandh_camp": {"district": "Thiyagaraya Nagar", "road": "Venkatanarayana Road"},
	"bandh_school": {"district": "Chintadripet"},
	"cyc_napier": {"district": "Chepauk", "road": "Kamarajar Salai"},
	"cyc_guindy": {"station": "Guindy"},
	"cyc_hospital": {"district": "Adyar", "road": "Dr Muthulakshmi Salai"},
	# Act IV: Southern Gateway
	"gst_depot": {"station": "Guindy", "road": "Anna Salai"},
	"gst_block": {"station": "Pallavaram"},
	"thinnai_house": {"district": "Mylapore", "road": "Appu Street"},
	"union_stand": {"at": [3481.9, -3152.9]},
	"press_office": {"at": [5097.9, 3072.0], "road": "Anna Salai"},
}

const AAA_PATHS := {
	"kmb_route": {"from": "kmb_farm", "to": "kmb_market", "kinds": CITY},
	"reel_route": {"from": "reel_studio", "to": "reel_cinema", "kinds": CITY},
	"meter_tail": {"from": "meter_stand", "to": "meter_drop", "kinds": CITY, "regional": true},
	"exp_chase": {"from": "exp_egmore", "to": "exp_block", "kinds": MAIN_ROADS},
	"ther_route": {"from": "ther_singer", "to": "ther_temple", "kinds": CITY},
	"bo_route": {"from": "bo_supply", "to": "bo_hospital", "kinds": MAIN_ROADS},
	"bandh_route": {"from": "bandh_store", "to": "bandh_camp", "kinds": CITY},
	"cyc_coast": {"from": "kas_harbour", "to": "cyc_napier", "kinds": MAIN_ROADS, "regional": true},
	"cyc_alleys": {"from": "cyc_napier", "to": "cab_road", "kinds": CITY},
	"cyc_flood": {"from": "cyc_guindy", "to": "cyc_hospital", "kinds": MAIN_ROADS},
	"gst_route": {"from": "gst_depot", "to": "gst_block", "kinds": MAIN_ROADS, "regional": true},
}

const AAA_STATIONS := {
	"park": "Park",
	"egmore": "Chennai Egmore",
	"kodambakkam": "Kodambakkam",
	"guindy": "Guindy",
}


func _anchor_specs() -> Dictionary:
	return AAA_ANCHORS


func _path_specs() -> Dictionary:
	# Every campaign route starts and ends on its anchors' own road segment.
	var out := {}
	for name: String in AAA_PATHS:
		var spec: Dictionary = (AAA_PATHS[name] as Dictionary).duplicate()
		spec["split"] = true
		out[name] = spec
	return out


func _station_specs() -> Dictionary:
	return AAA_STATIONS


func _out_path() -> String:
	return "res://src/missions/content/anchors_aaa.json"
