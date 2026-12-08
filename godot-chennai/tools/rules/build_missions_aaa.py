#!/usr/bin/env python3
"""Builds src/missions/content/missions_aaa.json: the campaign of
suggestions/2026-11-28-godot-aaa-missions-proposal.md (four acts and the signature mission
"Cyclone Lifeline", G-1410) as data, from the places, routes and stations baked from the real roads
and railway by tools/rules/bake_missions_aaa.gd into anchors_aaa.json.

    python3 tools/rules/build_missions_aaa.py

Original fiction and names only: no brands, no real businesses (the hospitals, the cinema, the
studio and the people are made up); no children anywhere. Time limits come from the baked route
lengths at believable city speeds, not from the proposal's figures (its 1:45 for the 7 km coast
road would need 240 km/h); docs/handoff.md lists every change from the proposal.
"""
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
CONTENT = os.path.join(HERE, "..", "..", "src", "missions", "content")
A = json.load(open(os.path.join(CONTENT, "anchors_aaa.json")))
anchors, paths, stations = A["anchors"], A["paths"], A["stations"]

# Average speeds (m/s) a route is timed at, and the slack on top (city traffic, signals).
SPEED = {"auto": 9.0, "bike": 11.0, "car": 11.0, "ambulance": 12.0, "bus": 9.0, "foot": 4.5}


def r1(v):
    return round(v * 10) / 10


def at(name):
    a = anchors[name]
    return {"x": r1(a["x"]), "z": r1(a["z"])}


def kerb(name):
    return {"x": r1(anchors[name]["kerb"]["x"]), "z": r1(anchors[name]["kerb"]["z"])}


def station(name):
    s = stations[name]
    return {"x": r1(s["x"]), "z": r1(s["z"])}


def length(path):
    return sum(math.hypot(path[i]["x"] - path[i - 1]["x"], path[i]["z"] - path[i - 1]["z"]) for i in range(1, len(path)))


def along(path, d):
    """The point d metres along a path."""
    left = max(0.0, d)
    for i in range(1, len(path)):
        ax, az, bx, bz = path[i - 1]["x"], path[i - 1]["z"], path[i]["x"], path[i]["z"]
        seg = math.hypot(bx - ax, bz - az)
        if left <= seg or i == len(path) - 1:
            t = min(1.0, left / seg) if seg else 1.0
            return {"x": r1(ax + (bx - ax) * t), "z": r1(az + (bz - az) * t)}
        left -= seg
    return {"x": path[0]["x"], "z": path[0]["z"]}


def frac(path, f):
    return along(path, length(path) * f)


def simple(path):
    return [{"x": r1(p["x"]), "z": r1(p["z"])} for p in path]


def timed(path, mode, slack=1.35, extra=0.0):
    """Seconds allowed for a route: its length at the mode's speed, with slack, to 5 s."""
    return int(round((length(path) / SPEED[mode] * slack + extra) / 5.0) * 5)


def fare(board=0, alight=0, k=None, patient=False):
    f = {"kerb": k}
    if board:
        f["board"] = board
    if alight:
        f["alight"] = alight
    if patient:
        f["patient"] = True
    return f


def goods(action, items, k, who=None):
    g = {"action": action, "items": items, "kerb": k}
    g["who"] = who if who else ("sender" if action == "load" else "recipient")
    return g


def reach(label, name, **kw):
    o = {"type": "reach", "label": label, **at(name), "radius": kw.pop("radius", 7)}
    o.update(kw)
    return o


def rough_on(path, spots):
    out = []
    for f, kind in spots:
        out.append({**frac(path, f), "radius": 5, "kind": kind, "label": "speed breaker" if kind == "breaker" else "pothole"})
    return out


parking = []


def park(pid, kind, name, colour):
    a = anchors[name]["park"]  # a few metres back along the road from the marker, baked on the road
    parking.append({"id": pid, "kind": kind, "x": r1(a["x"]), "z": r1(a["z"]), "yaw": a["yaw"], "color": colour})


enemies = {}


def crew(group, centre, n, armed=0, tint=-1, health=0):
    """`n` people round a point (a kerb), the first `armed` of them with pistols."""
    spots = []
    for i in range(n):
        ang = i * 2.0 * math.pi / n
        s = {"x": r1(centre["x"] + 3.0 * math.cos(ang)), "z": r1(centre["z"] + 3.0 * math.sin(ang)), "armed": i < armed}
        if tint >= 0:
            s["tint"] = tint
        if health:
            s["health"] = health
        spots.append(s)
    enemies[group] = spots


# ==================================================================================================
# Act I: Dawn Hustle
# ==================================================================================================

# --- 1. 4 AM at Koyambedu -------------------------------------------------------------------------
park("auto-koyambedu", "auto", "kmb_farm", 0x2f7a4a)
kmb = paths["kmb_route"]
lane = frac(kmb, 0.6)
crew("kmb_bikers", lane, 3, tint=0x3a3a3a)
koyambedu = {
    "id": "koyambedu-4am", "stage": 27, "kind": "extra", "where": "Koyambedu",
    "title": "4 AM at Koyambedu", "reward": 1400, "reputation": 5,
    "brief": "Four in the morning and the flower lorries from the south have already come and gone. Kanmani's crates of jasmine are waiting in Anna Nagar and the market's best hour will not wait for them. On the way in, a syndicate that wants her stall has put men on the lane: do not stop for them.",
    "goals": [
        {"id": "early", "label": "Reach the stall with a minute to spare", "kind": "time_left", "value": 60},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
        {"id": "quiet", "label": "No police attention", "kind": "no_police"},
    ],
    "objectives": [
        {"type": "enter", "label": "Get in Kanmani's goods auto in Anna Nagar", "vehicle": "auto", "checkpoint": True},
        reach("Load the jasmine crates on 2nd Avenue", "kmb_farm", mode="auto", stop=True, radius=7,
              goods=goods("load", ["flowers", "flowers", "flowers"], kerb("kmb_farm")), checkpoint=True),
        {**reach("Bring the crates to Kanmani's stall before the market opens", "kmb_market", mode="auto", stop=True, radius=8,
                 timeLimit=timed(kmb, "auto"), goods=goods("unload", ["flowers", "flowers", "flowers"], kerb("kmb_market")), hostiles="kmb_bikers")},
    ],
}

# --- 2. First Day, First Show ---------------------------------------------------------------------
park("bike-reel", "bike", "reel_studio", 0x8a2f2f)
reel = paths["reel_route"]
first_show = {
    "id": "master-reel", "stage": 28, "kind": "extra", "where": "Vadapalani",
    "title": "First Day, First Show", "reward": 1600, "reputation": 6, "rain": 0.0,
    "brief": "Someone has spoiled the cinema's copy of the new film and the first show is at dawn. The studio in Vadapalani has the master reel, and only a motorbike gets through Kodambakkam in time. The reel is old and the can is loose: every breaker and pothole shakes it.",
    "goals": [
        {"id": "intact", "label": "Arrive with the reel over 90% intact", "kind": "cargo", "value": 90},
        {"id": "early", "label": "Reach the cinema with 45 seconds to spare", "kind": "time_left", "value": 45},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        {"type": "enter", "label": "Get on the motorbike outside the studio", "vehicle": "bike", "checkpoint": True},
        reach("Collect the master reel at the studio gate, Arcot Road", "reel_studio", mode="bike", stop=True, radius=7,
              goods=goods("load", ["reel"], kerb("reel_studio"), "shopkeeper"), checkpoint=True),
        {**reach("Take the reel to Minnal Cinemas before the curtain", "reel_cinema", mode="bike", stop=True, radius=8,
                 timeLimit=timed(reel, "bike", 1.4), goods=goods("unload", ["reel"], kerb("reel_cinema"))),
         "type": "fragile", "ruin": "cargo_ruined",
         "rough": rough_on(reel, [(0.12, "breaker"), (0.27, "pothole"), (0.41, "breaker"), (0.55, "pothole"), (0.7, "breaker"), (0.86, "pothole")])},
    ],
}

# --- 3. The Rigged Meter --------------------------------------------------------------------------
park("auto-meter", "auto", "meter_stand", 0xd9a21b)
mt = paths["meter_tail"]
ml = length(mt)
rigged = {
    "id": "rigged-meter", "stage": 29, "kind": "extra", "where": "Egmore",
    "title": "The Rigged Meter", "reward": 900, "reputation": 2,
    "brief": "Drivers at the Egmore stand are paying a dispatcher for fares that never come, and his meters run fast. Kanmani's cousin is one of them. Take an auto, follow the dispatcher to Perambur without him noticing, and then decide: tell the reporter Nirmala, or take the cut he offers.",
    "briefIf": {},
    "goals": [
        {"id": "unseen", "label": "Never more than 40% suspicion", "kind": "no_suspicion", "value": 40},
        {"id": "signals", "label": "No red lights run", "kind": "no_red_light"},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        reach("Walk to the auto stand by Egmore station", "meter_stand", mode="foot", radius=10),
        {"type": "enter", "label": "Get in the auto at the stand", "vehicle": "auto", "checkpoint": True},
        {"type": "tail", "label": "Follow the dispatcher's scooter to Perambur, unseen", "near": 25, "far": 95, "notice": 12, "grace": 2.5,
         "radius": 95, "speed": 11, "quarry": "bike", "path": simple(mt), "checkpoint": True,
         "pauses": [{"at": r1(ml * f), "seconds": s, "label": t} for f, s, t in
                    ((0.3, 5, "He stops for tea"), (0.62, 4, "He takes a call at the signal"))]},
        {"type": "choice", "label": "He counts the drivers' money at the depot. What now?", "options": [
            {"id": "expose", "label": "Tell Nirmala everything", "detail": "Reputation up, a small reward. He will remember you.", "reward": 300, "reputation": 8, "flag": "meter_exposed", "next": "press"},
            {"id": "deal", "label": "Take the cut he offers", "detail": "Money now. His people will come for it later.", "reward": 1500, "flag": "meter_deal", "next": "end"},
        ]},
        reach("Meet Nirmala at the newspaper office, Anna Salai", "press_office", id="press", mode="auto", stop=True, radius=9),
    ],
}

# ==================================================================================================
# Act II: Harbour and Rail
# ==================================================================================================

# --- 4. Kasimedu Dawn -----------------------------------------------------------------------------
park("car-kasimedu", "car", "kas_harbour", 0x29506e)
crew("kas_crew", kerb("kas_harbour"), 3, tint=0x6b4a2b)
kasimedu = {
    "id": "kasimedu-dawn", "stage": 30, "kind": "extra", "where": "Kasimedu",
    "title": "Kasimedu Dawn", "reward": 1900, "reputation": 4,
    "brief": "At sunrise the fishing harbour is all boats, ice and shouting, and nobody looks twice at a van loading crates that are not fish. Anthony's boat brought them in without knowing. Stop the men loading them, take their car, and lose the coastal patrol before the Marina.",
    "goals": [
        {"id": "quick", "label": "Finish in 9 minutes", "kind": "par_time", "value": 540},
        {"id": "first", "label": "No retries", "kind": "no_retry"},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        reach("Walk along the harbour to the van", "kas_harbour", mode="foot", radius=12),
        {"type": "defeat", "label": "Stop the men loading the crates", "group": "kas_crew", **kerb("kas_harbour"), "radius": 14, "checkpoint": True},
        {"type": "enter", "label": "Take their car", "vehicle": "car"},
        {"type": "evade", "label": "Lose the coastal patrol", "stars": 2, "checkpoint": True},
        reach("Leave the car by the Marina and walk away", "kas_marina", mode="car", stop=True, radius=10),
    ],
}

# --- 5. Beach-Tambaram Express --------------------------------------------------------------------
park("bike-express", "bike", "exp_egmore", 0x4a4a8a)
chase = paths["exp_chase"]
express = {
    "id": "beach-tambaram-express", "stage": 31, "kind": "extra", "where": "Park",
    "title": "Beach-Tambaram Express", "reward": 1700, "reputation": 5,
    "brief": "A thief snatched a sabha's only recording of a concert from Anthony's sister at Park station and jumped on the Tambaram train. Get on the next one, get off at Egmore where a friend has left a motorbike, and catch him on the road before he crosses at Kodambakkam.",
    "goals": [
        {"id": "quick", "label": "Finish in 12 minutes", "kind": "par_time", "value": 720},
        {"id": "signals", "label": "No red lights run on the chase", "kind": "no_red_light"},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        reach("Run to Park station", "exp_park", mode="foot", radius=12),
        {"type": "reach", "label": "Take a Tambaram train to Chennai Egmore", **station("egmore"), "radius": 70, "byTrain": True, "checkpoint": True},
        {"type": "enter", "label": "Get on the motorbike outside Egmore station", "vehicle": "bike", "checkpoint": True},
        {"type": "chase", "label": "Catch the thief before Kodambakkam", "path": simple(chase), "speed": 10.5, "radius": 9, "quarry": "bike", "strict": True},
    ],
}

# --- 6. Mylapore Ther Thiruvizha ------------------------------------------------------------------
park("auto-ther", "auto", "ther_singer", 0xc0392b)
ther = paths["ther_route"]
procession = [
    {"kind": "procession", "label": "The procession fills the street", **frac(ther, 0.45), "radius": 14, "vx": 0.6, "vz": -0.2, "start": 20, "insideScale": 0.35},
    {"kind": "procession", "label": "Drums and dancers ahead", **frac(ther, 0.8), "radius": 12, "vx": -0.4, "vz": 0.3, "start": 60, "insideScale": 0.35},
]
festival = {
    "id": "ther-thiruvizha", "stage": 32, "kind": "extra", "where": "Mylapore",
    "title": "Mylapore Ther Thiruvizha", "reward": 1300, "reputation": 9,
    "brief": "The temple car festival has closed half of Mylapore with barricades, drums and thousands of people. An old singer must reach the temple tank with the brass lamps for the evening's music, and the lamps must not be dented. The streets round the temple are a quiet zone: no horn, no fights, no hurry.",
    "quietZones": [{**at("ther_temple"), "radius": 120, "label": "Temple streets: no horns"}],
    "goals": [
        {"id": "quiet", "label": "No horn in the temple streets", "kind": "quiet_zone"},
        {"id": "intact", "label": "The lamps over 85% intact", "kind": "cargo", "value": 85},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        {"type": "enter", "label": "Get in the auto on Mandaveli Road", "vehicle": "auto", "checkpoint": True},
        reach("Pick up the singer and her brass lamps", "ther_singer", mode="auto", stop=True, radius=7,
              fare=fare(board=1, k=kerb("ther_singer")), checkpoint=True),
        {**reach("Take her through the festival to the temple tank", "ther_temple", mode="auto", stop=True, radius=8,
                 fare=fare(alight=1, k=kerb("ther_temple")), hazards=procession),
         "type": "fragile", "ruin": "cargo_ruined", "rough": rough_on(ther, [(0.3, "breaker"), (0.65, "breaker")])},
    ],
}

# ==================================================================================================
# Act III: Northeast Monsoon
# ==================================================================================================

# --- 7. Blackout on Anna Salai --------------------------------------------------------------------
park("ambulance-blackout", "ambulance", "bo_start", 0xeeeeee)
bo = paths["bo_route"]
bo_floods = [
    {"kind": "flood", "label": "Flooded subway", **frac(bo, 0.3), "radius": 22, "growth": 0.1, "maxRadius": 38, "start": 20, "maxDepth": 0.9, "rise": 0.012},
    {"kind": "flood", "label": "Water over the road", **frac(bo, 0.62), "radius": 20, "growth": 0.08, "maxRadius": 32, "start": 120, "maxDepth": 0.7, "rise": 0.01},
]
blackout = {
    "id": "anna-salai-blackout", "stage": 33, "kind": "extra", "where": "Thousand Lights", "rain": 0.9,
    "title": "Blackout on Anna Salai", "reward": 2100, "reputation": 8,
    "brief": "The cyclone has knocked out the power and every signal on Mount Road is dark. Sugam Hospital is running out of oxygen. Take the ambulance to the supplier in Royapettah, load the cylinders, and get them across the city without dropping one: the subways are filling with water.",
    "goals": [
        {"id": "intact", "label": "The cylinders over 70% safe", "kind": "cargo", "value": 70},
        {"id": "early", "label": "Arrive with 30 seconds to spare", "kind": "time_left", "value": 30},
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
    ],
    "objectives": [
        {"type": "enter", "label": "Get in the ambulance on Anna Salai", "vehicle": "ambulance", "checkpoint": True},
        reach("Load the oxygen cylinders at the supplier, Royapettah High Road", "bo_supply", mode="ambulance", stop=True, radius=8,
              goods=goods("load", ["oxygen", "oxygen"], kerb("bo_supply"), "shopkeeper"), checkpoint=True),
        {**reach("Get the oxygen to Sugam Hospital", "bo_hospital", mode="ambulance", stop=True, radius=9, strict=True,
                 timeLimit=timed(bo, "ambulance", 1.4), goods=goods("unload", ["oxygen", "oxygen"], kerb("bo_hospital")), hazards=bo_floods),
         "type": "fragile", "ruin": "cargo_ruined", "rough": rough_on(bo, [(0.18, "pothole"), (0.45, "breaker"), (0.78, "pothole")])},
    ],
}

# --- 8. Emergency Cab -----------------------------------------------------------------------------
cab = {
    "id": "emergency-cab", "stage": 34, "kind": "extra", "where": "Chennai Egmore", "rain": 1.0,
    "title": "Emergency Cab", "reward": 1800, "reputation": 7,
    "brief": "The rain has stopped the roads and the regular driver of the Tambaram train has not reached Egmore. Ilango from the control room needs someone in the cab now. Stop at Kodambakkam for the stranded people, then bring the train into Guindy and stand it at the mark: the signals are working, and every red one counts.",
    "goals": [
        {"id": "signals", "label": "No signals passed at danger", "kind": "no_red_light"},
        {"id": "first", "label": "No retries", "kind": "no_retry"},
        {"id": "quick", "label": "Finish in 15 minutes", "kind": "par_time", "value": 900},
    ],
    "objectives": [
        reach("Go to Chennai Egmore station", "cab_road", mode="foot", radius=12),
        {"type": "enter", "label": "Take the cab of the Tambaram train at the platform", "vehicle": "cab", **station("egmore"), "radius": 60, "checkpoint": True},
        {"type": "cab_stop", "label": "Stop at Kodambakkam for the stranded passengers", "station": "Kodambakkam", "precision": 20, **station("kodambakkam"), "radius": 60},
        {"type": "cab_stop", "label": "Stand the train at the Guindy mark, within 8 m", "station": "Guindy", "precision": 8, **station("guindy"), "radius": 60},
    ],
}

# --- 9. The Bandh Betrayal ------------------------------------------------------------------------
park("auto-bandh", "auto", "bandh_store", 0x556b2f)
bd = paths["bandh_route"]
ambush = frac(bd, 0.55)
crew("bandh_gang", ambush, 4, armed=1, tint=0x222222)
bandh_strikes = [
    {"kind": "strike", "label": "Bandh: road shut", **frac(bd, 0.3), "radius": 40, "blocks": True, "start": 0},
    {"kind": "strike", "label": "Bandh: road shut", **frac(bd, 0.75), "radius": 40, "blocks": True, "start": 0},
]
betrayal = {
    "id": "bandh-betrayal", "stage": 35, "kind": "extra", "where": "Egmore",
    "title": "The Bandh Betrayal", "reward": 2000, "reputation": 6,
    "brief": "A citywide strike has shut every shop, and the relief camp in T. Nagar has run out of rice. Load the rations in Egmore and get them through. Checkpoints and gangs both own the roads today, and what you did about the dispatcher decides who is waiting for you.",
    "briefIf": {"meter_deal": "The dispatcher's men want their cut back. They know the auto.",
                "meter_exposed": "The dispatcher has friends at the checkpoints. Expect the police to stop you."},
    "goals": [
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
        {"id": "first", "label": "No retries", "kind": "no_retry"},
        {"id": "quick", "label": "Finish in 14 minutes", "kind": "par_time", "value": 840},
    ],
    "objectives": [
        {"type": "enter", "label": "Get in the goods auto behind the store", "vehicle": "auto", "checkpoint": True},
        reach("Load the rations at the store's back door, Pantheon Road", "bandh_store", mode="auto", stop=True, radius=7,
              goods=goods("load", ["rations", "rations"], kerb("bandh_store")), checkpoint=True, hazards=bandh_strikes),
        {"type": "defeat", "label": "The dispatcher's men block the road: fight them off", "group": "bandh_gang", **ambush, "radius": 16,
         "ifFlag": "meter_deal", "checkpoint": True},
        {"type": "evade", "label": "A checkpoint wants to search you: lose the police", "stars": 2, "unlessFlag": "meter_deal", "checkpoint": True},
        reach("Deliver the rations to the relief camp, Venkatanarayana Road", "bandh_camp", mode="auto", stop=True, radius=8,
              timeLimit=timed(bd, "auto", 1.6), goods=goods("unload", ["rations"], kerb("bandh_camp")), hazards=bandh_strikes),
        reach("Take the last sack to the school shelter in Chintadripet", "bandh_school", mode="auto", stop=True, radius=7,
              goods=goods("unload", ["rations"], kerb("bandh_school"))),
    ],
}

# --- 10. Cyclone Lifeline (the signature mission) -------------------------------------------------
park("bike-cyclone", "bike", "kas_harbour", 0x1f6f8b)
park("auto-cyclone", "auto", "cyc_napier", 0xd9a21b)
park("ambulance-cyclone", "ambulance", "cyc_guindy", 0xeeeeee)
coast, alleys, flood_rd = paths["cyc_coast"], paths["cyc_alleys"], paths["cyc_flood"]
gate = at("cyc_hospital")
# The last 180 m on foot: the ambulance stops where fallen trees block the road.
carry_from = along(flood_rd, max(0.0, length(flood_rd) - 180.0))
lifeline_floods = [
    {"kind": "flood", "label": "Flooded underpass: the engine will stall", **frac(flood_rd, 0.22), "radius": 26, "growth": 0.05, "maxRadius": 34, "start": 0, "maxDepth": 1.2, "rise": 0.05},
    {"kind": "flood", "label": "Water rising at the junction", **frac(flood_rd, 0.55), "radius": 20, "growth": 0.08, "maxRadius": 32, "start": 60, "maxDepth": 0.8, "rise": 0.012},
    {"kind": "flood", "label": "Chest-deep water by the gate", **carry_from, "radius": 30, "start": 0, "maxDepth": 1.3, "rise": 0.05},
]
lifeline = {
    "id": "cyclone-lifeline", "stage": 36, "kind": "extra", "where": "Kasimedu", "rain": 1.0,
    "title": "Cyclone Lifeline", "reward": 5000, "reputation": 15,
    "brief": "The cyclone has made landfall. A cold-chain canister of antivenom and insulin has come in on the last boat to Kasimedu, and the hospital in Adyar has hours of generator left. Motorbike down the coast, auto through blacked-out Triplicane with no map, the train to Guindy because the road bridge is gone, the ambulance over the flooded junctions, and the last stretch on foot through the water.",
    "quietZones": [{**frac(alleys, 0.35), "radius": 80, "label": "Hospital zone: no horns"},
                   {**frac(alleys, 0.75), "radius": 80, "label": "Hospital zone: no horns"}],
    "goals": [
        {"id": "clean", "label": "No crashes", "kind": "no_damage"},
        {"id": "quiet", "label": "No horn in the hospital zones", "kind": "quiet_zone"},
        {"id": "signals", "label": "No red signals, on the road or the railway", "kind": "no_red_light"},
    ],
    "objectives": [
        # Phase 1: the cold-chain dash down the coast.
        {"type": "enter", "label": "Get on the motorbike at the harbour", "vehicle": "bike"},
        reach("Collect the canister from the last boat", "kas_harbour", mode="bike", stop=True, radius=8,
              goods=goods("load", ["canister"], kerb("kas_harbour"))),
        {**reach("Phase 1: ride the coast road to Napier Bridge", "cyc_napier", mode="bike", stop=True, radius=10,
                 timeLimit=timed(coast, "bike", 1.3)),
         "type": "fragile", "ruin": "cargo_ruined", "rough": rough_on(coast, [(0.2, "pothole"), (0.4, "pothole"), (0.6, "breaker"), (0.8, "pothole")])},
        # Phase 2: no map through the blacked-out lanes.
        {"type": "enter", "label": "Phase 2: switch to the auto waiting at the bridge", "vehicle": "auto"},
        {**reach("Find Egmore station by the street boards: the map is dark", "cab_road", mode="auto", stop=True, radius=12,
                 timeLimit=timed(alleys, "auto", 1.6)),
         "type": "fragile", "ruin": "cargo_ruined", "noGps": True},
        reach("Run to the platform", "cab_road", mode="foot", radius=14, checkpoint=True),
        # Phase 3: the emergency train.
        {"type": "enter", "label": "Phase 3: take the cab of the Tambaram train", "vehicle": "cab", **station("egmore"), "radius": 60},
        {"type": "cab_stop", "label": "Stop the train at the Guindy mark, within 4 m", "station": "Guindy", "precision": 4, **station("guindy"), "radius": 60},
        # Phase 4: the ambulance over the flooded junctions.
        {"type": "enter", "label": "Phase 4: get in the ambulance outside Guindy station", "vehicle": "ambulance"},
        {"type": "fragile", "label": "Drive to the hospital in Adyar: the underpass is flooded, take the high road", **carry_from, "radius": 12,
         "mode": "ambulance", "stop": True, "strict": True, "timeLimit": timed(flood_rd, "ambulance", 1.4), "ruin": "cargo_ruined",
         "hazards": lifeline_floods, "rough": rough_on(flood_rd, [(0.35, "breaker"), (0.45, "breaker"), (0.7, "breaker")])},
        # Phase 5: the chest-deep carry.
        {"type": "reach", "label": "Phase 5: fallen trees block the road. Carry the canister through the water to the gate",
         **gate, "radius": 7, "mode": "foot", "timeLimit": 75},
    ],
}

# ==================================================================================================
# Act IV: Southern Gateway
# ==================================================================================================

# --- 11. GST Road Convoy --------------------------------------------------------------------------
park("bus-convoy", "bus", "gst_depot", 0x2fb3a6)
gst = paths["gst_route"]
crew("convoy_crew", kerb("gst_block"), 4, armed=2, tint=0x111111, health=140)
convoy = {
    "id": "gst-convoy", "stage": 37, "kind": "extra", "where": "Guindy",
    "title": "GST Road Convoy", "reward": 3500, "reputation": 6,
    "brief": "Everything Nirmala has written leads to one armoured van leaving Guindy for the south tonight. Thangaraj, who drove this road for thirty years, has a city bus and a plan: keep the van in sight down GST Road past the airport, get ahead of it at Pallavaram, and block the road with the bus.",
    "goals": [
        {"id": "first", "label": "No retries", "kind": "no_retry"},
        {"id": "quick", "label": "Finish in 16 minutes", "kind": "par_time", "value": 960},
        {"id": "quiet", "label": "No police attention", "kind": "no_police"},
    ],
    "objectives": [
        reach("Meet Thangaraj at the bus depot, Guindy", "gst_depot", mode="foot", radius=10),
        {"type": "enter", "label": "Take the city bus", "vehicle": "bus", "checkpoint": True},
        {"type": "chase", "label": "Keep up with the armoured van down GST Road", "path": simple(gst), "speed": 10.0, "radius": 18, "quarry": "car", "checkpoint": True},
        {"type": "defeat", "label": "The van is boxed in: take down its crew", "group": "convoy_crew", **kerb("gst_block"), "radius": 18},
    ],
}

# --- 12. Dawn on the Thinnai ----------------------------------------------------------------------
thinnai = {
    "id": "thinnai-dawn", "stage": 38, "kind": "extra", "where": "Mylapore",
    "title": "Dawn on the Thinnai", "reward": 0, "reputation": 5,
    "brief": "Morning after the storm. Sitting on the thinnai of the old family house in Mylapore, with the dossier in your bag and the money from a year of fares, there is one thing left to decide: what all of it was for.",
    "briefIf": {"meter_exposed": "Nirmala has kept your name out of every story so far.",
                "meter_deal": "The dispatcher's money is still in the bag. It feels heavier than it is."},
    "goals": [],
    "objectives": [
        reach("Walk to the old family house in Mylapore", "thinnai_house", mode="foot", radius=8),
        {"type": "choice", "label": "What was it all for?", "options": [
            {"id": "house", "label": "Buy back the family house", "detail": "The thinnai stays in the family.", "reward": 0, "reputation": 4, "flag": "ending_house", "next": "door"},
            {"id": "union", "label": "Fund the Perambur auto union", "detail": "Every driver at the stand gets a fair meter.", "reward": 0, "reputation": 10, "flag": "ending_union", "next": "stand"},
            {"id": "dossier", "label": "Give Nirmala the dossier", "detail": "The whole story goes to print, your name with it.", "reward": 2500, "reputation": 8, "flag": "ending_dossier", "next": "press"},
        ]},
        reach("Open the door of the house", "thinnai_house", id="door", mode="foot", radius=5, next="end"),
        reach("Tell Raja anna at the Perambur stand", "union_stand", id="stand", radius=10, next="end"),
        reach("Hand the dossier to Nirmala at the office", "press_office", id="press", radius=9, next="end"),
    ],
}

missions = [koyambedu, first_show, rigged, kasimedu, express, festival, blackout, cab, betrayal, lifeline, convoy, thinnai]
for m in missions:
    for o in m["objectives"]:
        if "goods" in o and o["goods"]["action"] == "unload":
            o["goods"].pop("who", None)
out = {"format": "chennai-missions-aaa", "version": 1, "source": "tools/rules/build_missions_aaa.py on anchors_aaa.json (G-1410)",
       "parking": parking, "enemies": enemies, "missions": missions}
open(os.path.join(CONTENT, "missions_aaa.json"), "w").write(json.dumps(out, indent=1, ensure_ascii=False) + "\n")
print("missions_aaa.json:", len(missions), "missions,", len(parking), "parking spots,", len(enemies), "enemy groups")
for name in ("kmb_market", "kas_harbour", "cab_road", "gst_depot"):
    print("contact place", name, kerb(name))
