"""Writes ``data/places/kinds.json``: what each place model of ``assets/places`` holds for the game.

    python tools/places/build_kinds.py

The place models were built by ``tools/blender/buildings/proto_real/place_<name>.py``; this file
repeats the positions those scripts use (counters, heaps, benches, chairs, boards), so the game
knows where the goods lie, where people stand and sit and where a name goes. When a place script
moves something, move it here too; ``tests/unit/test_places.gd`` checks that every spot lies inside
its place and that seats and goods rest on the model's own geometry.

Frame of every position: the model's plan, ``[x, deep, up]`` in metres from the street-side west
corner: x across the front, ``deep`` away from the street, ``up`` above the ground (the Blender
script's x, y, z). The game turns it into the model's local space as ``(x, up, -deep)``.
``face`` is a direction in the plan, ``[dx, ddeep]``: ``[0, -1]`` looks at the street.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data" / "places" / "kinds.json"

STREET = [0, -1]
AWAY = [0, 1]
EAST = [1, 0]
WEST = [-1, 0]

# What can be bought: price in rupees for one `unit`, what it is, and how much health eating or
# drinking it gives back (produce and flowers go into the basket).
ITEMS = {
    # the market
    "tomato": (40, "kg", "produce", 0), "onion": (35, "kg", "produce", 0), "brinjal": (40, "kg", "produce", 0),
    "cabbage": (30, "piece", "produce", 0), "lemon": (5, "piece", "produce", 0), "greens": (15, "bunch", "produce", 0),
    "potato": (30, "kg", "produce", 0), "coconut": (35, "piece", "produce", 0), "banana": (5, "piece", "food", 3),
    "marigold": (20, "string", "flower", 0), "jasmine": (30, "string", "flower", 0), "rose": (10, "piece", "flower", 0),
    # the tea kadai
    "tea": (10, "glass", "drink", 4), "coffee": (15, "glass", "drink", 5), "vadai": (10, "piece", "food", 5),
    "bun": (10, "piece", "food", 4), "biscuit": (5, "piece", "food", 2),
    # the mess
    "idli": (30, "plate", "food", 12), "dosa": (40, "plate", "food", 15), "pongal": (35, "plate", "food", 14),
    "meals": (80, "plate", "food", 30), "filter_coffee": (15, "glass", "drink", 5),
    # the beach
    "bajji": (30, "plate", "food", 10), "sundal": (20, "cup", "food", 8), "peanut": (10, "cup", "food", 4),
    "raw_mango": (15, "plate", "food", 5), "tender_coconut": (40, "piece", "drink", 10), "juice": (30, "glass", "drink", 8),
    # the Marina's fish stalls (raw fish by the kilo, estimated 2026 Loop Road prices) and the fry stall
    "seer_fish": (1000, "kg", "produce", 0), "pomfret": (900, "kg", "produce", 0), "prawn": (450, "kg", "produce", 0),
    "crab": (400, "kg", "produce", 0), "sardine": (160, "kg", "produce", 0), "fish_fry": (100, "piece", "food", 20),
    # the corn stand and sundal cart, the toy seller, the balloon shooting stall (a round of shots: no health, not carried)
    "corn": (40, "piece", "food", 8), "murukku": (10, "piece", "food", 3), "kite": (50, "piece", "produce", 0),
    "balloon_game": (50, "round", "play", 0),
}


def good(item: str, x: float, deep: float, up: float, reach: float = 1.9) -> dict:
    return {"item": item, "at": [round(x, 2), round(deep, 2), round(up, 2)], "reach": reach}


def person(role: str, cast: str, pose: str, x: float, deep: float, face, up: float = 0.0, **more) -> dict:
    p = {"role": role, "cast": cast, "pose": pose, "at": [round(x, 2), round(deep, 2), round(up, 2)], "face": list(face)}
    p.update(more)
    return p


def seat(cast: str, pose: str, x: float, deep: float, top: float, face, floor: float = 0.0, **more) -> dict:
    """Someone sitting: `top` is the seat's top, `floor` where the feet rest (both above the ground)."""
    return person("customer", cast, pose, x, deep, face, up=top, floor=floor, **more)


def board(text: str, x: float, deep: float, up: float, w: float, h: float, face=STREET, **more) -> dict:
    b = {"text": text, "at": [round(x, 2), round(deep, 2), round(up, 2)], "face": list(face), "w": w, "h": h}
    b.update(more)
    return b


def rot(yaw: float, v) -> list:
    c, s = math.cos(yaw), math.sin(yaw)
    return [round(v[0] * c - v[1] * s, 3), round(v[0] * s + v[1] * c, 3)]


def tea_kadai() -> dict:
    x0, y0 = 0.3, 0.6
    return {
        "model": "tea_kadai", "rect": [-0.4, -1.2, 6.4, 3.4], "name": "tea", "near": 60.0,
        "boards": [board("name", 2.1, -0.32, 2.125, 3.5, 0.3)],
        "goods": [
            good("tea", x0 + 0.5, y0 + 0.3, 1.72), good("coffee", x0 + 1.25, y0 + 0.28, 1.62),
            good("biscuit", x0 + 2.6, y0 + 0.2, 1.28), good("vadai", x0 + 2.65, y0 + 0.5, 1.45),
            good("banana", x0 + 0.4, y0 - 0.55, 1.95, 0.4),  # hangs in front of the urn: only right under it
        ],
        "people": [
            person("vendor", "tea", "stand", 2.0, 1.75, STREET, up=0.15),
            seat("any", "drink", 4.55, 0.45, 0.5, STREET),
            seat("any", "sit", 5.45, 0.45, 0.5, STREET),
            person("customer", "any", "drink", 3.95, -0.3, AWAY),  # at the east end: the player buys at the urn
        ],
    }


def coffee_mess() -> dict:
    zf = 0.45
    tables = [(2.4, 4.6), (6.0, 4.6), (2.4, 7.0), (6.0, 7.0), (2.4, 9.2), (6.0, 9.2)]
    dishes = ["dosa", "idli", "pongal", "meals", "dosa", "idli"]
    goods = [good(d, tx + 0.3, ty + 0.12, 0.8, 1.6) for (tx, ty), d in zip(tables, dishes)]
    goods += [good("filter_coffee", 6.8, 2.95, zf + 1.3, 1.7), good("vadai", 7.4, 2.95, zf + 1.45, 1.4)]
    people = [person("vendor", "tiffin", "stand", 7.05, 3.85, STREET, up=zf),
              person("vendor", "shop", "stand", 4.2, 8.1, WEST, up=zf)]
    # who eats where: (table, chair -0.3/+0.3, south or north side, pose)
    for (ti, dx, side, pose) in ((0, 0.3, -1, "eat"), (0, -0.3, 1, "eat"), (2, 0.3, -1, "eat"), (2, 0.3, 1, "talk_sit"),
                                 (3, -0.3, -1, "eat"), (5, 0.3, 1, "drink"), (5, -0.3, -1, "eat")):
        tx, ty = tables[ti]
        people.append(seat("any", pose, tx + dx, ty + side * 0.75, 0.47, AWAY if side < 0 else STREET, table=ti))
    return {
        "model": "coffee_mess", "rect": [-0.5, -1.2, 9.5, 10.75], "name": "mess", "near": 60.0,
        "boards": [board("name", 4.5, 1.86, zf + 3.52, 7.6, 0.75)],
        "goods": goods, "people": people,
        # floors the player walks on that the model's own collision boxes leave out: two steps and the plinth
        "solids": [[1.5, 0.15, 0.0, 7.5, 0.45, 0.15], [1.3, 0.45, 0.0, 7.7, 0.8, 0.3], [0.25, 0.8, 0.0, 8.75, 10.75, zf]],
        # a plate (or a tumbler) on each table, drawn by the game: the model's tables are bare
        "dishes": [{"item": d, "at": [tx + 0.3, ty + 0.12, 0.76]} for (tx, ty), d in zip(tables, dishes)],
    }


def market_shed() -> dict:
    W, D = 30.0, 16.0
    kinds = ["tomato", "onion", "brinjal", "cabbage", "lemon", "greens", "potato"]
    goods, people, boards = [], [], []
    stall = 0
    for row, (yc0, yc1, north_face) in enumerate(((5.0, 5.9, True), (10.1, 11.0, False))):
        for i in range(7):
            x0 = 1.0 + i * 4.0
            for j in range(3):
                goods.append(good(kinds[(stall + j) % 7], x0 + 0.65 + j * 1.15, (yc0 + yc1) / 2, 1.21, 1.5))
            # the seller behind the counter, every stall; the game draws the nearest few
            vy = yc0 - 0.65 if north_face else yc1 + 0.65
            people.append(person("vendor", "veg" if stall % 3 else "fruit", "stand", x0 + 1.8, vy, AWAY if north_face else STREET, stall=stall))
            yb = yc1 + 0.2 if north_face else yc0 - 0.2
            boards.append(board("stall", x0 + 1.8, yb, 2.8, 3.64, 0.84, AWAY if north_face else STREET, index=stall, near=26.0, both=True))
            stall += 1
    # shoppers in the aisle (deep 6..10), some with a bag
    for (x, y, face, pose) in ((3.4, 6.6, STREET, "bag"), (8.9, 6.7, STREET, "stand"), (15.2, 9.4, AWAY, "bag"),
                               (16.1, 9.35, AWAY, "talk"), (22.8, 6.6, STREET, "stand"), (26.5, 9.4, AWAY, "bag"),
                               (11.6, 8.0, EAST, "talk"), (12.5, 8.0, WEST, "talk")):
        people.append(person("customer", "any", pose, x, y, face, up=0.02))
    # the cabbage cart at the south entrance
    goods.append(good("cabbage", 13.5, -0.4, 1.1, 1.7))
    people.append(person("vendor", "fruit", "stand", 15.1, -0.45, WEST))
    # coconuts under the tarpaulin on the west
    for py in (3.4, 5.3, 7.2):
        goods.append(good("coconut", -2.2, py, 1.0, 2.2))
    people.append(person("vendor", "fruit", "stand", -0.75, 4.35, WEST))
    # the flower corner on the east
    flowers = ["marigold", "jasmine", "rose", "marigold", "rose", "jasmine"]
    for j, kind in enumerate(flowers):
        goods.append(good(kind, W + 0.8 + (j % 2) * 1.3 + 0.55, 2.2 + (j // 2) * 1.6 + 0.55, 0.7, 1.5))
    people.append(person("vendor", "flower", "stand", 32.3, 7.15, STREET))
    boards.insert(0, board("name", 15.0, 0.08, 5.76, 14.0, 0.42))
    return {"model": "market_shed", "rect": [-5.0, -1.5, 35.0, 17.0], "name": "market", "near": 90.0,
            "boards": boards, "goods": goods, "people": people}


def beach_stalls() -> dict:
    people = [
        person("vendor", "tiffin", "stand", 2.7, 5.45, STREET),
        person("vendor", "shop", "stand", 9.65, 5.8, STREET),
        person("vendor", "fruit", "stand", 17.7, 5.5, STREET),
        person("customer", "any", "eat_stand", 10.2, 3.5, AWAY),
        person("customer", "any", "talk", 12.3, 2.2, EAST), person("customer", "any", "talk", 13.6, 2.3, WEST),
    ]
    # red chairs round the three tables of the bajji stall; the two by the coconuts
    for (tx, ty, dx, side, pose) in ((5.4, 4.0, -0.3, -1, "eat"), (5.4, 4.0, 0.3, 1, "talk_sit"), (5.4, 6.0, 0.3, -1, "eat"),
                                     (2.8, 6.2, -0.3, 1, "sit")):
        people.append(seat("any", pose, tx + dx, ty + side * 0.75, 0.45, AWAY if side < 0 else STREET))
    people.append(seat("any", "drink", 15.2, 3.3, 0.45, rot(-0.3, AWAY)))
    return {
        "model": "beach_stalls", "rect": [0.0, 0.0, 20.0, 10.0], "name": "beach", "near": 70.0, "ground": "sand",
        "boards": [board("name", 3.6, 1.36, 0.72, 0.62, 0.5, tilt=11.0, index=0),
                   board("name", 16.2, 1.26, 0.72, 0.62, 0.5, tilt=11.0, index=2)],
        "goods": [
            good("bajji", 3.0, 4.5, 1.05), good("sundal", 9.3, 4.75, 1.75, 1.7), good("peanut", 11.6, 4.0, 0.6, 1.3),
            good("raw_mango", 11.6, 5.0, 0.58, 1.3), good("tender_coconut", 15.3, 5.4, 0.85, 2.0), good("juice", 17.45, 4.55, 1.2),
        ],
        "people": people,
    }


def bus_stand() -> dict:
    sx0, sy0 = 5.0, 14.3
    people = []
    # the two bench rows under the shelter (tops at 0.6): row A faces the bays, row B away
    sitters = ((0, 1.6, "A", "sit"), (0, 3.2, "A", "talk_sit"), (1, 2.4, "A", "sit"), (2, 1.7, "B", "sit"), (3, 2.2, "A", "sit"),
               (3, 3.3, "A", "talk_sit"), (4, 2.6, "B", "sit"), (5, 1.8, "A", "sit"))
    for (bay, dx, rowname, pose) in sitters:
        y = sy0 + 2.45 if rowname == "A" else sy0 + 3.85
        people.append(seat("any", pose, sx0 + bay * 5.0 + dx, y, 0.6, STREET if rowname == "A" else AWAY, floor=0.16))
    # standing at the bays, looking for the bus; two talking; one with a bag
    for (x, y, face, pose) in ((9.5, 13.1, STREET, "stand"), (13.8, 13.2, STREET, "bag"), (19.2, 13.0, STREET, "stand"),
                               (24.4, 13.3, EAST, "talk"), (25.3, 13.3, WEST, "talk"), (31.0, 13.1, STREET, "stand"),
                               (4.0, 13.2, AWAY, "stand")):
        people.append(person("customer", "any", pose, x, y, face, up=0.02))
    return {
        "model": "bus_stand", "rect": [0.0, 0.0, 40.0, 24.0], "name": "bus_stand", "near": 90.0,
        "boards": [board("name", 12.0, 0.6, 6.1, 6.84, 1.24, both=True), board("enquiry", 4.0, 13.3, 4.1, 5.64, 1.04, both=True)],
        "goods": [], "people": people,
        # the shelter's pavement (the kerb in front of it has its own box in the model)
        "solids": [[5.5, 13.95, 0.0, 36.0, 20.5, 0.16]],
    }


def terminus(model: str, bays: int, depth: float, admin_depth: float, gate_half: float, near: float) -> dict:
    """A terminus (`place_bus_terminus.py`, `Plan`): `bays` 8 m bays along a raised platform under one canopy
    (the platform's south edge at deep `py0`, its benches at py0 + 2.6..3.1 (row A, facing the bays) and
    py0 + 4.2..4.7 (row B, facing away), tops 0.6, the pavement 0.16), the booking block behind it."""
    width = bays * 8.0 + 16.0
    bay_x0, bay_w = 8.0, 8.0
    py1 = depth - admin_depth - 4.0
    py0 = py1 - 7.0
    admin_y0 = py1 + 2.0
    people = []
    # who sits where, per bay: (x from the bay's west line, bench row, pose); the benches run 1.4..6.6 in a bay
    cycle = (((2.2, "A", "sit"),), ((3.4, "A", "talk_sit"), (4.6, "A", "sit")), ((5.2, "B", "sit"),), ((2.6, "A", "sit"),),
             ((3.6, "B", "sit"), (5.2, "A", "talk_sit")), ((2.8, "A", "sit"), (4.4, "B", "sit")))
    for bay in range(bays):
        for (dx, row, pose) in cycle[bay % len(cycle)]:
            y = py0 + (2.85 if row == "A" else 4.45)
            people.append(seat("any", pose, bay_x0 + bay * bay_w + dx, y, 0.6, STREET if row == "A" else AWAY, floor=0.16))
    # standing at the platform's edge, looking for the bus (the railings stand on the bay lines, x = 8 + 8k)
    for bay in range(bays):
        x0 = bay_x0 + bay * bay_w
        if bay % 4 == 2:
            people.append(person("customer", "any", "talk", x0 + 2.2, py0 + 0.6, EAST, up=0.16))
            people.append(person("customer", "any", "talk", x0 + 3.1, py0 + 0.6, WEST, up=0.16))
        else:
            people.append(person("customer", "any", "bag" if bay % 2 else "stand", x0 + (3.4 if bay % 2 == 0 else 5.2), py0 + 0.6, STREET, up=0.16))
    return {
        "model": model, "rect": [0.0, 0.0, width, depth], "name": "bus_terminus", "near": near,
        "boards": [board("name", width / 2, 1.0, 10.5, gate_half * 2 - 2.0, 1.4, both=True),
                   board("enquiry", width / 2, admin_y0 - 3.05, 4.725, 14.0, 1.35)],
        "goods": [], "people": people,
        # the platform's pavement (the kerb in front of it has its own box in the model)
        "solids": [[6.0, py0, 0.0, width - 6.0, py1, 0.16]],
    }


def bus_terminus() -> dict:
    return terminus("bus_terminus", 10, 60.0, 11.0, 10.0, 150.0)


def zoo() -> dict:
    """The zoo (`place_zoo.py`): a 108 x 84 m compound, a gate and ticket booths on a plaza at the street, a
    walking loop (the loop's centre line is repeated here) round lawns and shelters, six pens round it. Visitors
    are adults: they sit on the benches and in the shelters, stand at the pen walls looking in, queue
    at the booths and walk the loop. The animals themselves stand in `PlaceAnimals.SPOTS["zoo"]`."""
    x0, x1, y0, y1, r = 30.0, 78.0, 26.0, 58.0, 5.0
    loop = []
    for (cx, cy, a0) in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for k in range(5):
            a = math.radians(a0 + k * 22.5)
            loop.append([round(cx + r * math.cos(a), 2), round(cy + r * math.sin(a), 2)])
    lawn = 0.01
    people = [
        # benches on the loop's edge looking at the pens: the elephants (west), the tigers (east), deer and monkeys (north)
        seat("any", "sit", 26.65, 34.0, 0.45, WEST, floor=lawn),
        seat("any", "sit", 26.65, 45.6, 0.45, WEST, floor=lawn), seat("any", "talk_sit", 26.65, 46.4, 0.45, WEST, floor=lawn),
        seat("any", "sit", 81.35, 48.0, 0.45, EAST, floor=lawn),
        seat("any", "sit", 42.0, 61.35, 0.45, AWAY, floor=lawn),
        # in the shade shelters inside the loop
        seat("any", "sit", 38.0, 32.0, 0.45, STREET, floor=lawn), seat("any", "talk_sit", 66.0, 50.0, 0.45, STREET, floor=lawn),
        # at the pen walls, looking in
        person("customer", "any", "stand", 26.0, 40.0, WEST, up=lawn), person("customer", "any", "talk", 26.0, 42.6, WEST, up=lawn),
        person("customer", "any", "stand", 82.6, 44.0, EAST, up=lawn),
        person("customer", "any", "talk", 82.6, 17.0, EAST, up=lawn), person("customer", "any", "talk", 82.6, 18.6, EAST, up=lawn),
        person("customer", "any", "bag", 36.0, 64.6, AWAY, up=lawn), person("customer", "any", "stand", 66.0, 64.6, AWAY, up=lawn),
        person("customer", "any", "stand", 92.0, 64.6, AWAY, up=lawn),
        # walking the loop
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.05, speed=1.1),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.35, speed=1.25),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.6, speed=-1.05),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.85, speed=-1.2),
    ]
    pen = lambda text, x, deep, face: board(text, x, deep, 1.4, 2.7, 0.78, face)
    return {
        "model": "zoo", "rect": [0.0, 0.0, 108.0, 84.0], "name": "zoo", "near": 190.0,
        "boards": [board("name", 54.0, 1.3, 8.45, 15.8, 1.5, STREET, both=True),
                   board("tickets", 38.5, 5.9, 3.65, 8.4, 0.7, STREET), board("tickets", 69.5, 5.9, 3.65, 8.4, 0.7, STREET),
                   pen("elephants", 25.6, 41.0, EAST), pen("tigers", 82.9, 50.0, WEST), pen("hippos", 82.9, 21.0, WEST),
                   pen("deer", 41.0, 64.4, STREET), pen("monkeys", 67.0, 64.4, STREET), pen("crocodiles", 93.0, 64.4, STREET)],
        "goods": [], "people": people, "paths": {"loop": loop},
    }


def park() -> dict:
    cx0, cx1, cy0, cy1, r = 6.0, 30.0, 5.0, 25.0, 4.0
    # the walking loop's centre line, as the park script sweeps it
    loop = []
    for (cx, cy, a0) in ((cx1, cy0, -90), (cx1, cy1, 0), (cx0, cy1, 90), (cx0, cy0, 180)):
        for k in range(5):
            a = math.radians(a0 + k * 22.5)
            loop.append([round(cx + r * math.cos(a), 2), round(cy + r * math.sin(a), 2)])
    people = []
    # benches: (x, deep, yaw of the park script); the seat faces rot(yaw) of the street direction
    for (bx, by, yaw, offs) in ((6.6, 20.4, 0.0, ((-0.4, "sit"), (0.4, "talk_sit"))), (9.4, 20.4, 0.0, ((0.0, "sit"),)),
                                (18.0, 3.1, 0.0, ((0.35, "sit"),)), (34.7, 15.0, math.pi / 2, ((0.0, "sit"),)),
                                (18.0, 29.7, math.pi, ((-0.4, "sit"), (0.4, "talk_sit")))):
        face = rot(yaw, STREET)
        along = rot(yaw, EAST)
        for (o, pose) in offs:
            people.append(seat("any", pose, bx + along[0] * o, by + along[1] * o, 0.47, face))
    people += [
        person("customer", "any", "talk", 17.2, 17.2, EAST), person("customer", "any", "talk", 18.1, 17.3, WEST),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.08, speed=1.15),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.55, speed=1.3),
        person("customer", "any", "walk", 0, 0, AWAY, path="loop", phase=0.8, speed=-1.05),
    ]
    return {
        "model": "park", "rect": [0.0, 0.0, 36.0, 30.0], "name": "park", "near": 90.0,
        "boards": [board("name", 17.5, 0.12, 2.7, 3.04, 0.74, both=True)],
        "goods": [], "people": people, "paths": {"loop": loop},
    }


def shore_shrine() -> dict:
    people = [
        person("customer", "temple", "stand", 21.0, 6.0, AWAY), person("customer", "any", "talk", 15.2, 6.4, EAST),
        person("customer", "any", "talk", 16.1, 6.4, WEST), person("customer", "temple", "stand", 30.6, 16.0, WEST, up=0.05),
        person("customer", "any", "stand", 11.2, 16.0, EAST, up=0.05),
    ]
    return {"model": "shore_shrine", "rect": [0.0, 0.0, 40.0, 36.0], "name": "shrine", "near": 140.0, "ground": "sand",
            "boards": [], "goods": [], "people": people}


# ---- the Marina (place_marina_*.py): rides, fun stalls, fish stalls, the boat landing, the corn stand.
# Boards on these carry `index` 10..13 of the "beach" pool (and 0 of the new "fish" pool): names.json
# needs those entries, or the beach pool's default ("… Bajji Stall") would be painted on a ride.


def _f(v) -> list:
    return [round(float(x), 3) for x in v]


def marina_wheel() -> dict:
    # mirrors place_marina_wheel.py
    hub, r, count = (5.0, 4.6, 4.05), 2.75, 8
    bench_top, bench_y = -0.76, 0.25
    seats = []
    for i in range(count):
        for dx in (-0.22, 0.22):
            seats.append({"part": f"HANG_cradle_{i}", "seat": _f([dx, bench_y, bench_top]), "face": STREET})
    people = [
        person("vendor", "shop", "stand", 7.1, 1.05, STREET),                 # tickets, behind the table
        person("vendor", "shop", "stand", 7.9, 4.6, WEST),                    # minds the motor
        person("customer", "any", "stand", 4.75, 0.6, AWAY),                 # the queue at the gap in the rope
        person("customer", "any", "talk", 5.45, 0.35, WEST), person("customer", "any", "talk", 4.1, 0.45, EAST),
        person("customer", "any", "stand", 2.3, 3.2, EAST),                  # watching from outside the rope
    ]
    return {
        "model": "marina_wheel", "rect": [0.0, 0.0, 10.0, 9.0], "name": "raatinam", "near": 110.0, "ground": "sand",
        "boards": [board("name", 7.1, 0.33, 0.53, 0.84, 0.3, index=0)],
        "goods": [], "people": people,
        "ride": {"spin": "SPIN_wheel", "axis": "x", "rpm": 4, "price": 30, "seconds": 60,
                 "pivot": _f(hub), "entry": [5.0, 0.8, 0.0], "face": AWAY, "seats": seats},
    }


def marina_carousel() -> dict:
    # mirrors place_marina_carousel.py
    cx, cy, pt = 4.5, 5.0, 0.35
    r_bench, bench_top = 1.35, 0.42
    seats = []
    for i in range(8):
        t = i * math.tau / 8
        seats.append({"part": f"BOB_horse_{i}", "seat": [0.0, 0.0, 0.0], "face": _f([-math.sin(t), math.cos(t)])})
    for t in (math.radians(112.5), math.radians(292.5)):
        tx, ty = -math.sin(t), math.cos(t)
        for o in (-0.22, 0.22):
            seats.append({"part": "SPIN_carousel", "seat": _f([r_bench * math.cos(t) + tx * o, r_bench * math.sin(t) + ty * o, bench_top]),
                          "face": _f([-math.cos(t), -math.sin(t)])})
    people = [
        person("vendor", "shop", "sit", 1.2, 1.85, STREET, up=0.45, floor=0.0),   # tickets, on a stool behind the table
        person("vendor", "shop", "stand", 7.55, 6.55, [-0.89, -0.45]),  # by the motor, looking at the platform
        person("customer", "any", "stand", 4.3, 0.45, AWAY), person("customer", "any", "talk", 5.0, 0.4, WEST),
        person("customer", "any", "stand", 2.7, 0.55, AWAY),
    ]
    return {
        "model": "marina_carousel", "rect": [0.0, 0.0, 9.0, 9.5], "name": "carousel", "near": 100.0, "ground": "sand",
        "boards": [board("name", 1.2, 0.88, 0.53, 0.84, 0.3, index=0)],
        "goods": [], "people": people,
        "ride": {"spin": "SPIN_carousel", "axis": "y", "rpm": 8, "price": 20, "seconds": 45, "bob": 0.18,
                 "pivot": [cx, cy, pt], "entry": [4.5, 0.55, 0.0], "face": AWAY, "seats": seats},
    }


def marina_games() -> dict:
    # mirrors place_marina_games.py
    people = [
        person("vendor", "shop", "stand", 3.3, 4.5, STREET),          # behind the shooting counter
        person("customer", "any", "stand", 1.75, 3.05, AWAY),        # aiming at the balloons
        person("customer", "any", "talk", 3.35, 3.0, WEST),
        person("vendor", "shop", "stand", 9.05, 5.0, WEST),          # the ring-toss man
        person("customer", "any", "stand", 7.4, 2.45, AWAY),         # throwing from the rope line
        person("vendor", "fruit", "stand", 12.45, 3.7, STREET),      # the kite and balloon seller
        person("customer", "any", "talk", 12.4, 2.6, AWAY),
        seat("any", "sit", 5.4, 1.4, 0.45, AWAY),
        seat("any", "talk_sit", 9.8, 1.4, 0.45, EAST), seat("any", "talk_sit", 10.4, 1.9, 0.45, WEST),
    ]
    return {
        "model": "marina_games", "rect": [0.0, 0.0, 14.0, 8.0], "name": "games", "near": 80.0, "ground": "sand",
        "boards": [board("name", 2.5, 3.38, 0.655, 2.7, 0.36, index=0)],
        "goods": [good("balloon_game", 2.5, 3.65, 0.95), good("kite", 11.8, 4.5, 1.6, 2.0)],
        "people": people,
    }


def marina_fish_stalls() -> dict:
    # mirrors place_marina_fish_stalls.py: four stalls 2.5 m apart, tables at deep 2.0..2.9 (top 0.55)
    stalls = [("seer_fish", "pomfret", "crab"), ("prawn", "sardine", "prawn"), ("seer_fish", "crab", "sardine"), ("pomfret", "prawn", "crab")]
    goods, people = [], []
    for i, (left, right, tub) in enumerate(stalls):
        x0 = 0.4 + i * 2.5
        goods += [good(left, x0 + 0.62, 2.45, 0.63, 1.5), good(right, x0 + 1.42, 2.45, 0.63, 1.5), good(tub, x0 + 0.35, 1.45, 0.3, 1.3)]
        if i % 2 == 0:   # the seller sits on her low stool behind the table
            people.append(person("vendor", "fish", "sit", x0 + 0.8, 3.45, STREET, up=0.3, floor=0.0, stall=i))
        else:
            people.append(person("vendor", "fish", "stand", x0 + 1.25, 3.3, STREET, stall=i))
    goods.append(good("fish_fry", 11.4, 2.4, 0.94))
    people += [
        person("vendor", "tiffin", "stand", 11.4, 3.3, STREET), person("vendor", "tiffin", "stand", 13.05, 3.4, STREET),
        person("customer", "any", "stand", 1.5, 1.2, AWAY), person("customer", "any", "bag", 4.2, 1.1, AWAY),
        person("customer", "any", "talk", 6.7, 1.2, EAST), person("customer", "any", "talk", 7.4, 1.2, WEST),
        person("customer", "any", "eat_stand", 13.55, 2.0, WEST),
        seat("any", "eat", 10.9, 1.1, 0.45, AWAY), seat("any", "eat", 11.6, 0.95, 0.45, AWAY), seat("any", "talk_sit", 12.3, 1.15, 0.45, AWAY),
    ]
    return {
        "model": "marina_fish_stalls", "rect": [0.0, 0.0, 14.0, 6.0], "name": "fish", "near": 80.0, "ground": "sand",
        "boards": [board("name", 11.6, 1.98, 0.64, 1.8, 0.34, index=0)],
        "goods": goods, "people": people,
    }


def marina_boats() -> dict:
    # mirrors place_marina_boats.py: the shed's bench (top 0.42) at deep 3.5..3.9
    people = [
        seat("fish", "sit", 12.2, 3.7, 0.42, STREET), seat("fish", "talk_sit", 13.2, 3.7, 0.42, STREET),
        person("customer", "fish", "stand", 1.9, 4.5, EAST),                                         # by the first boat
        person("customer", "fish", "talk", 10.25, 3.4, WEST), person("customer", "fish", "talk", 10.3, 4.3, WEST),
        person("customer", "fish", "stand", 11.0, 8.7, AWAY),                                        # by the nets
    ]
    return {"model": "marina_boats", "rect": [0.0, 0.0, 16.0, 10.0], "name": "boats", "near": 110.0, "ground": "sand",
            "boards": [], "goods": [], "people": people}


def marina_corn() -> dict:
    # mirrors place_marina_corn.py: stand at x 1.0..2.4, cart at x 5.0..6.9, stools (tops 0.45)
    people = [
        person("vendor", "tiffin", "stand", 1.7, 3.35, STREET), person("vendor", "tiffin", "stand", 6.0, 4.35, STREET),
        person("customer", "any", "eat_stand", 2.0, 2.0, AWAY), person("customer", "any", "stand", 5.6, 2.4, AWAY),
        seat("any", "eat", 1.2, 1.3, 0.45, AWAY), seat("any", "talk_sit", 1.9, 1.15, 0.45, AWAY),
        seat("any", "eat", 6.4, 1.5, 0.45, AWAY), seat("any", "sit", 7.3, 1.2, 0.45, WEST), seat("any", "eat", 3.3, 2.2, 0.45, WEST),
    ]
    return {
        "model": "marina_corn", "rect": [0.0, 0.0, 10.0, 7.0], "name": "corn", "near": 80.0, "ground": "sand",
        "boards": [board("name", 5.95, 2.98, 1.02, 1.71, 0.23, index=0)],
        "goods": [good("corn", 1.45, 2.85, 1.15), good("murukku", 5.5, 3.45, 1.4, 1.7), good("sundal", 6.4, 3.45, 1.4, 1.7)],
        "people": people,
    }


def main() -> None:
    kinds = {f.__name__: f() for f in (tea_kadai, coffee_mess, market_shed, beach_stalls, bus_stand, bus_terminus, zoo, park, shore_shrine,
                                       marina_wheel, marina_carousel, marina_games, marina_fish_stalls, marina_boats, marina_corn)}
    items = {k: {"price": v[0], "unit": v[1], "type": v[2], "health": v[3]} for k, v in ITEMS.items()}
    used = {g["item"] for k in kinds.values() for g in k["goods"]}
    missing = used - set(items)
    assert not missing, missing
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({"version": 1, "items": items, "kinds": kinds}, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print("kinds.json:", {k: (len(v["goods"]), len(v["people"])) for k, v in kinds.items()})


if __name__ == "__main__":
    main()
