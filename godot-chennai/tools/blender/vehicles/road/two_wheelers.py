"""
Chennai two-wheelers, by script in Blender 5.2 LTS (or the `bpy` module of the same version).

    blender -b --factory-startup --python godot-chennai/tools/blender/vehicles/road/two_wheelers.py -- [--only scooter,moped,commuter_bike]

Writes `assets/vehicles/<name>.glb`, `<name>_lod1.glb` and `<name>.json` for:

* `scooter`: a step-through commuter scooter of the 110-125 cc class, the most common vehicle on
  Chennai's roads: front apron and leg shield, flat floorboard, enclosed rear body with the engine
  and swing arm on the left, handlebar cover with the headlamp, a long seat for two, a grab rail.
* `moped`: a light moped of the kind traders, milk sellers and delivery riders use: an open
  step-through tube frame, a single seat, a large steel carrier over the rear wheel with a tied
  sack on it, pedal-like footrests, a small fuel tank under the seat.
* `commuter_bike`: a 100-125 cc commuter motorcycle: tank, long flat seat for two, round
  headlamp in a small cowl, telescopic fork, spoked-look wheels, the engine and a long silencer on
  the right, chain cover and the sari guard on the left of the rear wheel, a rear grab carrier.

Original designs at real proportions of the class (wheelbase, wheel sizes, seat height), no make,
badge, maker's name, tank or panel shape copied from a make, lettering or real registration
(G-90, G-91). Plates are blank white (private); the game draws invented numbers.

Frame as `vkit.py`: Blender Z up, front +Y, ground z = 0, origin between the axles. Nodes: `body`,
`steering` (handlebar, column, fork, front mudguard and headlamp turn together about the manifest's
axis), `wheel_front`, `wheel_rear`; anchors `seat_driver`, `seat_pillion`, `grip_l`, `grip_r`,
`footpeg_l`, `footpeg_r`, `cargo_carrier`, `exit_driver` (no `marker_front`: the front wheel, which steers, marks the front). The body colour is the
`paint` material (recoloured from the manifest's `paints`); every other colour is a palette cell.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tnkit as T  # noqa: E402
from tnkit import K, Matrix, Vector, role  # noqa: E402

SOURCE = "tools/blender/vehicles/road/two_wheelers.py"

# Paints in linear RGB (Blender); the manifest stores sRGB.
PAINTS_SCOOTER = [("pearl white", (0.78, 0.78, 0.76)), ("metro red", (0.45, 0.02, 0.02)), ("sky grey", (0.3, 0.33, 0.36)),
                  ("matte black", (0.02, 0.02, 0.022)), ("teal blue", (0.02, 0.2, 0.3)), ("sun yellow", (0.75, 0.5, 0.02))]
PAINTS_MOPED = [("maroon", (0.2, 0.01, 0.015)), ("royal blue", (0.02, 0.06, 0.35)), ("black", (0.02, 0.02, 0.022)),
                ("silver grey", (0.4, 0.41, 0.42))]
PAINTS_BIKE = [("black", (0.02, 0.02, 0.022)), ("deep red", (0.35, 0.015, 0.015)), ("ocean blue", (0.02, 0.09, 0.4)),
               ("graphite", (0.12, 0.12, 0.13)), ("silver", (0.45, 0.46, 0.47))]

SCOOTER = dict(name="scooter", label="Commuter scooter", mass=108, axle=0.64, tyre=0.255, tyre_w=0.095, rim=0.17,
               seat=(0.0, -0.12, 0.96), pillion=(0.0, -0.62, 0.96), grips=0.34, bar=(0.5, 1.135), peg=(0.17, 0.12, 0.33),
               paints=PAINTS_SCOOTER,
               physics=dict(engineForce=1100, maxSpeed=22, maxSteer=0.62, brakeForce=24, gears=1), ride=0.58)
MOPED = dict(name="moped", label="Moped with carrier", mass=80, axle=0.6, tyre=0.27, tyre_w=0.075, rim=0.21,
             seat=(0.0, -0.12, 0.925), pillion=None, grips=0.3, bar=(0.5, 1.1), peg=(0.17, 0.08, 0.3),
             paints=PAINTS_MOPED,
             physics=dict(engineForce=750, maxSpeed=16, maxSteer=0.62, brakeForce=20, gears=1), ride=0.56)
BIKE = dict(name="commuter_bike", label="Commuter motorcycle", mass=118, axle=0.64, tyre=0.305, tyre_w=0.085, rim=0.23,
            seat=(0.0, -0.12, 0.965), pillion=(0.0, -0.55, 0.965), grips=0.36, bar=(0.5, 1.14), peg=(0.21, -0.02, 0.33),
            paints=PAINTS_BIKE,
            physics=dict(engineForce=1500, maxSpeed=25, maxSteer=0.55, brakeForce=28, gears=4), ride=0.62)


# ----------------------------------------------------------------------------- shared parts


def export(name, lod):
    """T.export, after making each mesh's one UV set its render set: a join whose first part was a
    loft (no UVs of its own) otherwise leaves the atlas unbound in the glTF (texCoord -1)."""
    for o in K.bpy.context.scene.objects:
        if o.type == "MESH":
            if o.modifiers:
                K.apply_all(o)
            K.to_atlas(o)
            o.data.uv_layers[0].active_render = True
    return T.export(name, lod)


def bike_wheel(name, y, r, width, rim_r, rim_role="dark_alloy", spokes=False):
    """A two-wheeler wheel: tyre, a rim faced on both sides, a hub (and wire spokes on the
    commuter bike at LOD0). Origin on the axle, spinning about X."""
    # One tyre (G-1916: a round-crowned bike tyre); the second half only faces the rim on the left.
    halves = [T.steel_wheel(name + "_r", (0, 0, 0), r, width, rim_r, rim_role=rim_role, studs=0, face_sign=1, tread="bike"),
              T.steel_wheel(name + "_l", (0, 0, 0), r, width, rim_r, rim_role=rim_role, studs=0, face_sign=-1, with_tyre=False)]
    if spokes and K.LOD == 0:
        for i in range(18):
            a = 2 * math.pi * i / 18
            side = 1 if i % 2 else -1
            a0 = Vector((side * 0.035, math.cos(a + 0.3) * 0.045, math.sin(a + 0.3) * 0.045))
            a1 = Vector((side * 0.012, math.cos(a) * rim_r * 0.97, math.sin(a) * rim_r * 0.97))
            halves.append(K.tube("spoke", a0, a1, 0.0028, role("chrome"), verts=3))
    w = K.join(halves, name)
    w.location = (0, y, r)
    return w


def tilt(ring, k, z0):
    """Lean a cross-section ring forwards: y += k (z - z0) (leg shields, fork covers)."""
    return [Vector((p.x, p.y + k * (p.z - z0), p.z)) for p in ring]


def headlamp(centre, radius, normal):
    return T.lamp_disc(centre, radius, normal, "headlamp", "chrome")


def grips_and_bar(d, half, y, z, bar_role="black", riser_from=None):
    parts = [K.tube("handlebar", (-half + 0.08, y, z), (half - 0.08, y, z), 0.011, role(bar_role), verts=K.seg(8, 6))]
    if riser_from is not None:
        # Raised bar: two short risers from the top clamp up to it (the rider's hands come within reach).
        for sx in (1, -1):
            parts.append(K.tube("riser", (sx * 0.05, riser_from[0], riser_from[1]), (sx * 0.05, y, z), 0.012, role(bar_role), verts=K.seg(6, 4)))
    for sx in (1, -1):
        parts.append(K.tube("grip", (sx * (half - 0.11), y, z), (sx * (half + 0.01), y, z), 0.017, role("rubber"), verts=K.seg(8, 6)))
        parts.append(K.box("lever", (0.13, 0.02, 0.012), (sx * (half - 0.16), y + 0.06, z + 0.005), role("alloy")))
        parts += T.mirror_on_stalk((sx * (half - 0.14), y - 0.02, z + 0.02), sx, reach=0.06, up=0.15, size=(0.08, 0.02, 0.055))
    return parts


def anchors(d, front_y, entry_x=-0.65):
    a, r = d["axle"], d["tyre"]
    K.empty("seat_driver", d["seat"])
    if d["pillion"]:
        K.empty("seat_pillion", d["pillion"])
    K.empty("grip_l", (-d["grips"], d["bar"][0], d["bar"][1]))
    K.empty("grip_r", (d["grips"], d["bar"][0], d["bar"][1]))
    px, py, pz = d["peg"]
    K.empty("footpeg_l", (-px, py, pz))
    K.empty("footpeg_r", (px, py, pz))
    K.empty("cargo_carrier", (0, -a - 0.05, r * 2 + 0.28))
    K.empty("exit_driver", (entry_x, d["seat"][1], 0))


def steering_node(parts, d, base, top):
    """Join the parts that turn with the handlebar; the origin sits on the steering axis."""
    st = K.join(parts, "steering")
    K.set_origin(st, base)
    axis = (Vector(top) - Vector(base)).normalized()
    return st, axis


# ----------------------------------------------------------------------------- scooter


def scooter_build(d, lod):
    K.LOD = lod
    K.reset()
    paint = K.paint_material(d["paints"][0][1], rough=0.3, metal=0.15)
    a, r = d["axle"], d["tyre"]
    n_arc = 3 if lod == 0 else 1
    body = []
    # Front apron and leg shield: one leaning shell from the floor to the handlebar.
    secs = [(a - 0.24, 0.12, 0.34, 0.98, 0.04, 0.08), (a - 0.17, 0.2, 0.3, 0.96, 0.05, 0.1), (a - 0.05, 0.22, 0.34, 0.92, 0.06, 0.1),
            (a + 0.04, 0.17, 0.44, 0.86, 0.06, 0.08), (a + 0.08, 0.08, 0.52, 0.8, 0.03, 0.03)]
    rings = [tilt(T.rounded_rect(y, hw, zb, zt, rb, rt, n_arc), -0.22, 0.6) for y, hw, zb, zt, rb, rt in secs]
    body.append(K.loft("apron", rings, paint, caps=(True, True)))
    # Floorboard with ribbed rubber mat, and the tunnel under it.
    body.append(K.box("floor", (0.3, 0.62, 0.06), (0, 0.06, 0.3), paint, bevel=0.02))
    body.append(K.box("floor_mat", (0.26, 0.56, 0.01), (0, 0.06, 0.335), role("rubber")))
    if lod == 0:
        for k in range(6):
            body.append(K.box("mat_rib", (0.24, 0.012, 0.008), (0, -0.18 + k * 0.09, 0.343), role("black")))
    body.append(K.box("floor_under", (0.2, 0.7, 0.12), (0, 0.05, 0.22), role("underframe")))
    # Rear body: rises from the floor's back edge to the tail, wraps the engine.
    rsec = [(-0.2, 0.15, 0.28, 0.62, 0.05, 0.07), (-0.34, 0.2, 0.3, 0.74, 0.06, 0.1), (-0.62, 0.21, 0.44, 0.79, 0.07, 0.1),
            (-0.86, 0.18, 0.56, 0.8, 0.06, 0.08), (-0.98, 0.1, 0.62, 0.78, 0.03, 0.04)]
    rings = [T.rounded_rect(y, hw, zb, zt, rb, rt, n_arc) for y, hw, zb, zt, rb, rt in rsec]
    rear = K.loft("rear_body", K.inset_ends(rings, (0.7,)) if lod == 0 else rings, paint, caps=(True, True))
    K.boolean_cut(rear, [K.cutter_cyl("arch_r", r + 0.05, 0.6, (0, -a, r), verts=K.seg(28, 14))])
    body.append(rear)
    # Seat (two-up, stitched step) and the grab rail behind it.
    sx_, sy, sz = d["seat"]
    body.append(K.box("seat", (0.3, 0.8, 0.1), (0, -0.46, 0.83), role("seat_dark"), bevel=0.04, segments=2))
    body.append(K.box("seat_base", (0.32, 0.82, 0.03), (0, -0.46, 0.775), role("black")))
    body.append(K.path_tube("grab_rail", [(-0.16, -0.82, 0.83), (-0.17, -0.96, 0.86), (0, -1.02, 0.87), (0.17, -0.96, 0.86), (0.16, -0.82, 0.83)],
                            0.013, role("black" if lod else "alloy"), verts=K.seg(6, 4)))
    # Tail lamp, indicators, plate.
    body.append(K.box("tail_lamp", (0.16, 0.05, 0.06), (0, -1.0, 0.72), role("taillamp"), bevel=0.015))
    for sx in (1, -1):
        body.append(K.box("indicator_rear", (0.05, 0.04, 0.03), (sx * 0.13, -0.99, 0.66), role("indicator")))
    body.append(T.plate((0, -1.04, 0.58), -1, width=0.24, height=0.13, commercial=False))
    body.append(K.box("plate_bracket", (0.06, 0.08, 0.1), (0, -0.98, 0.62), role("black")))
    # Rear mudguard, engine and swing arm on the left, silencer on the right.
    body.append(K.box("rear_hugger", (0.12, 0.42, 0.03), (0, -a - 0.12, r * 2 + 0.04), role("black")))
    body.append(K.box("engine", (0.14, 0.42, 0.2), (-0.1, -0.5, 0.3), role("dark_alloy"), bevel=0.03))
    body.append(K.box("cvt_cover", (0.04, 0.5, 0.16), (-0.17, -0.5, 0.3), role("mid_grey"), bevel=0.03))
    body.append(K.tube("silencer", (0.14, -0.38, 0.3), (0.16, -0.92, 0.38), 0.045, role("dark_grey"), verts=K.seg(12, 6)))
    if lod == 0:
        body.append(K.box("silencer_guard", (0.02, 0.32, 0.07), (0.205, -0.7, 0.36), role("chrome"), bevel=0.01))
        body.append(K.cylinder("main_stand", 0.012, 0.24, (0.1, -0.2, 0.2), role("steel"), rot=(1.3, 0, 0), verts=6))
        body.append(K.box("side_stand", (0.02, 0.02, 0.24), (-0.16, -0.12, 0.2), role("steel"), rot=(1.25, 0, 0)))
    for sx in (1, -1):
        body.append(K.box("pillion_peg", (0.07, 0.03, 0.02), (sx * 0.2, -0.55, 0.36), role("black")))
    K.join(body, "body")
    # Steering: front fork (single-sided look), front mudguard, handlebar cover with the headlamp.
    base, top = Vector((0, a - 0.06, r)), Vector((0, a - 0.2, d["bar"][1] - 0.06))
    st = []
    st.append(K.tube("fork", (0.07, a, r), base + (top - base) * 0.55 + Vector((0.07, 0, 0)), 0.024, role("dark_alloy"), verts=K.seg(8, 6)))
    st.append(K.tube("column", base + (top - base) * 0.5, top, 0.03, role("black"), verts=K.seg(8, 6)))
    st.append(K.box("front_guard", (0.13, 0.34, 0.03), (0, a + 0.02, r * 2 + 0.06), paint, bevel=0.012, rot=(-0.12, 0, 0)))
    st.append(K.box("handle_cover", (0.42, 0.2, 0.14), (0, d["bar"][0] - 0.02, d["bar"][1] + 0.02), paint, bevel=0.05, segments=2 if lod == 0 else 1))
    st.append(K.box("dash", (0.22, 0.1, 0.02), (0, d["bar"][0] - 0.08, d["bar"][1] + 0.095), role("black")))
    st += headlamp((0, d["bar"][0] + 0.1, d["bar"][1] + 0.01), 0.055, (0, 1, 0.08))
    for sx in (1, -1):
        st.append(K.box("indicator_front", (0.05, 0.035, 0.03), (sx * 0.18, d["bar"][0] + 0.08, d["bar"][1] + 0.0), role("indicator")))
    st += grips_and_bar(d, d["grips"], d["bar"][0], d["bar"][1])
    steer, axis = steering_node(st, d, base, top)
    bike_wheel("wheel_front", a, r, d["tyre_w"], d["rim"])
    bike_wheel("wheel_rear", -a, r, d["tyre_w"], d["rim"])
    anchors(d, a + r + 0.08)
    res = export(d["name"], lod)
    res.update(steer=dict(node="steering", hub=K.g(base), axis=K.g_axis(axis), kind="handlebar",
                          notes="handlebar, column, fork, front mudguard and headlamp turn together about `axis`; also turn wheel_front about it"))
    return res


# ----------------------------------------------------------------------------- moped


def moped_build(d, lod):
    K.LOD = lod
    K.reset()
    paint = K.paint_material(d["paints"][0][1], rough=0.35, metal=0.2)
    a, r = d["axle"], d["tyre"]
    body = []
    # Open step-through frame: down tube from the head, along the bottom, up to the seat.
    head = Vector((0, a - 0.16, 0.86))
    frame = [head, (0, a - 0.3, 0.6), (0, a - 0.48, 0.38), (0, 0.0, 0.34), (0, -0.2, 0.4), (0, -0.32, 0.62), (0, -0.4, 0.74)]
    body.append(K.path_tube("frame", frame, 0.032, paint, verts=K.seg(10, 6)))
    # Rear subframe and the big flat steel carrier over the rear wheel.
    for sx in (1, -1):
        body.append(K.path_tube("stay", [(sx * 0.08, -0.32, 0.62), (sx * 0.1, -a, r * 2 + 0.16), (sx * 0.1, -a - 0.28, r * 2 + 0.2)], 0.012,
                                role("black"), verts=K.seg(6, 4)))
        body.append(K.tube("shock", (sx * 0.08, -a, r), (sx * 0.08, -a + 0.12, r * 2 + 0.14), 0.02, role("chrome"), verts=K.seg(8, 4)))
    body.append(K.box("carrier", (0.36, 0.52, 0.02), (0, -a - 0.05, r * 2 + 0.2), role("steel")))
    if lod == 0:
        for k in range(5):
            body.append(K.box("carrier_bar", (0.38, 0.016, 0.03), (0, -a - 0.27 + k * 0.11, r * 2 + 0.21), role("black")))
    # The load on the carrier: a tied sack (rice or vegetables).
    body.append(K.box("sack", (0.34, 0.4, 0.2), (0, -a - 0.05, r * 2 + 0.32), role("cream"), bevel=0.07, segments=2 if lod == 0 else 1))
    if lod == 0:
        for yy in (-a - 0.15, -a + 0.05):
            body.append(K.box("rope", (0.3, 0.015, 0.205), (0, yy, r * 2 + 0.32), role("brown")))
    # Seat, fuel tank under it, small engine, chain, footrests.
    body.append(K.box("seat", (0.26, 0.36, 0.09), (0, -0.25, 0.8), role("seat_dark"), bevel=0.04, segments=2 if lod == 0 else 1))
    body.append(K.box("tank", (0.18, 0.24, 0.14), (0, -0.25, 0.66), paint, bevel=0.04))
    body.append(K.box("engine", (0.18, 0.26, 0.2), (0, -0.02, 0.28), role("dark_alloy"), bevel=0.03))
    body.append(K.tube("silencer", (0.08, -0.05, 0.22), (0.12, -a - 0.12, 0.28), 0.032, role("dark_grey"), verts=K.seg(10, 6)))
    body.append(K.box("chain_cover", (0.03, a + 0.05, 0.08), (-0.1, -a / 2 - 0.05, r), role("black")))
    for sx in (1, -1):
        body.append(K.box("footrest", (0.1, 0.05, 0.025), (sx * 0.17, d["peg"][1], 0.3), role("rubber")))
    body.append(K.box("leg_guard", (0.3, 0.06, 0.32), (0, a - 0.36, 0.56), paint, bevel=0.03, rot=(0.35, 0, 0)))
    body.append(K.box("rear_guard", (0.1, 0.5, 0.02), (0, -a - 0.04, r * 2 + 0.06), paint, bevel=0.008))
    body.append(K.box("tail_lamp", (0.1, 0.04, 0.05), (0, -a - 0.32, r * 2 + 0.17), role("taillamp"), bevel=0.012))
    body.append(T.plate((0, -a - 0.33, r * 2 + 0.06), -1, width=0.2, height=0.1, commercial=False))
    if lod == 0:
        body.append(K.box("side_stand", (0.02, 0.02, 0.24), (-0.12, -0.08, 0.2), role("steel"), rot=(1.25, 0, 0)))
    K.join(body, "body")
    # Steering: plain fork, mudguard, small headlamp, basket-less bar.
    base, top = Vector((0, a, r)), Vector((0, a - 0.12, 0.92))
    st = []
    for sx in (1, -1):
        st.append(K.tube("fork", (sx * 0.06, a, r), (sx * 0.05, a - 0.13, 0.86), 0.017, role("chrome"), verts=K.seg(8, 4)))
    st.append(K.tube("column", (0, a - 0.13, 0.84), (0, a - 0.17, 1.0), 0.022, role("black"), verts=K.seg(8, 4)))
    st.append(K.box("front_guard", (0.09, 0.36, 0.02), (0, a + 0.02, r * 2 + 0.05), paint, bevel=0.008, rot=(-0.1, 0, 0)))
    st.append(K.box("lamp_shell", (0.16, 0.12, 0.12), (0, a - 0.08, 0.96), paint, bevel=0.04))
    st += headlamp((0, a - 0.01, 0.96), 0.048, (0, 1, 0))
    st += grips_and_bar(d, d["grips"], d["bar"][0], d["bar"][1], "chrome", riser_from=(a - 0.17, 1.0))
    steering_node(st, d, base, top)
    bike_wheel("wheel_front", a, r, d["tyre_w"], d["rim"], rim_role="steel", spokes=True)
    bike_wheel("wheel_rear", -a, r, d["tyre_w"], d["rim"], rim_role="steel", spokes=True)
    anchors(d, a + r + 0.04)
    res = export(d["name"], lod)
    axis = (top - base).normalized()
    res.update(steer=dict(node="steering", hub=K.g(base), axis=K.g_axis(axis), kind="handlebar",
                          notes="handlebar, fork, front mudguard and headlamp turn together about `axis`; also turn wheel_front about it"))
    return res


# ----------------------------------------------------------------------------- commuter motorcycle


def bike_build(d, lod):
    K.LOD = lod
    K.reset()
    paint = K.paint_material(d["paints"][0][1], rough=0.25, metal=0.35)
    a, r = d["axle"], d["tyre"]
    n_arc = 3 if lod == 0 else 1
    body = []
    # Tank: a rounded loft over the frame, knee dents at LOD0.
    secs = [(0.42, 0.09, 0.82, 0.96, 0.04, 0.06), (0.3, 0.15, 0.76, 1.0, 0.06, 0.08), (0.12, 0.16, 0.74, 0.98, 0.06, 0.08),
            (-0.02, 0.12, 0.76, 0.9, 0.05, 0.06)]
    body.append(K.loft("tank", [T.rounded_rect(y, hw, zb, zt, rb, rt, n_arc) for y, hw, zb, zt, rb, rt in secs], paint, caps=(True, True)))
    body.append(K.cylinder("tank_cap", 0.04, 0.02, (0, 0.24, 1.0), role("chrome"), verts=K.seg(12, 6)))
    # Frame spine, down tube, rear frame.
    body.append(K.path_tube("frame", [(0, a - 0.12, 0.92), (0, 0.2, 0.78), (0, -0.1, 0.7), (0, -0.22, 0.5)], 0.03, role("black"), verts=K.seg(8, 5)))
    body.append(K.path_tube("down_tube", [(0, a - 0.14, 0.86), (0, a - 0.34, 0.52), (0, 0.22, 0.3)], 0.026, role("black"), verts=K.seg(8, 5)))
    # Seat, side panels, tail.
    body.append(K.box("seat", (0.27, 0.78, 0.09), (0, -0.4, 0.84), role("seat_dark"), bevel=0.04, segments=2 if lod == 0 else 1))
    for sx in (1, -1):
        body.append(K.box("side_panel", (0.03, 0.3, 0.17), (sx * 0.13, -0.26, 0.66), paint, bevel=0.02))
    body.append(K.box("tail", (0.18, 0.32, 0.1), (0, -0.82, 0.8), paint, bevel=0.04))
    body.append(K.box("tail_lamp", (0.14, 0.05, 0.06), (0, -0.98, 0.79), role("taillamp"), bevel=0.015))
    body.append(K.path_tube("carrier", [(-0.13, -0.6, 0.88), (-0.14, -0.92, 0.88), (0.14, -0.92, 0.88), (0.13, -0.6, 0.88)], 0.012,
                            role("black"), verts=K.seg(6, 4)))
    body.append(T.plate((0, -1.0, 0.64), -1, width=0.24, height=0.13, commercial=False))
    for sx in (1, -1):
        body.append(K.box("indicator_rear", (0.05, 0.04, 0.03), (sx * 0.14, -0.98, 0.71), role("indicator")))
    # Engine, cylinder, exhaust on the right, chain cover and sari guard on the left.
    body.append(K.box("crankcase", (0.26, 0.34, 0.22), (0, 0.05, 0.34), role("dark_alloy"), bevel=0.04))
    body.append(K.box("cylinder", (0.14, 0.16, 0.2), (0, 0.24, 0.5), role("alloy"), bevel=0.02, rot=(-0.5, 0, 0)))
    if lod == 0:
        for k in range(4):
            body.append(K.box("fin", (0.18, 0.2, 0.012), (0, 0.24 + k * 0.012, 0.44 + k * 0.035), role("alloy"), rot=(-0.5, 0, 0)))
    body.append(K.path_tube("exhaust", [(0.04, 0.3, 0.42), (0.12, 0.28, 0.24), (0.15, 0.0, 0.24), (0.16, -0.5, 0.34)], 0.022,
                            role("chrome"), verts=K.seg(8, 5)))
    body.append(K.tube("silencer", (0.16, -0.38, 0.32), (0.17, -0.86, 0.44), 0.05, role("chrome"), verts=K.seg(14, 7)))
    body.append(K.box("chain_cover", (0.03, a + 0.12, 0.09), (-0.11, -a / 2, r + 0.02), role("black"), bevel=0.02))
    if lod == 0:
        body.append(K.path_tube("sari_guard", [(-0.16, -a + 0.15, r + 0.18), (-0.2, -a - 0.12, r + 0.2), (-0.2, -a - 0.2, r - 0.05)], 0.008,
                                role("chrome"), verts=4))
        body.append(K.box("side_stand", (0.02, 0.02, 0.26), (-0.15, -0.12, 0.2), role("steel"), rot=(1.25, 0, 0)))
    for sx in (1, -1):
        body.append(K.tube("shock", (sx * 0.13, -a + 0.02, r + 0.02), (sx * 0.12, -0.55, 0.82), 0.022, role("chrome"), verts=K.seg(8, 4)))
        body.append(K.box("swing_arm", (0.03, a - 0.1, 0.05), (sx * 0.12, -a / 2 - 0.05, r + 0.02), role("black")))
        body.append(K.box("footpeg", (0.1, 0.04, 0.025), (sx * d["peg"][0], d["peg"][1], d["peg"][2]), role("rubber")))
    body.append(K.box("rear_guard", (0.13, 0.42, 0.025), (0, -a - 0.1, r * 2 + 0.05), paint, bevel=0.01, rot=(0.1, 0, 0)))
    K.join(body, "body")
    # Steering: telescopic fork, mudguard, round headlamp in a small cowl, speedo, handlebar.
    base, top = Vector((0, a, r)), Vector((0, a - 0.2, 0.98))
    st = []
    for sx in (1, -1):
        st.append(K.tube("fork_leg", (sx * 0.08, a, r), (sx * 0.08, a - 0.12, 0.62), 0.024, role("alloy"), verts=K.seg(8, 5)))
        st.append(K.tube("fork_tube", (sx * 0.08, a - 0.12, 0.62), (sx * 0.075, a - 0.2, 0.97), 0.017, role("chrome"), verts=K.seg(8, 5)))
    st.append(K.box("front_guard", (0.11, 0.42, 0.025), (0, a + 0.02, r * 2 + 0.05), paint, bevel=0.01, rot=(-0.12, 0, 0)))
    st.append(K.box("cowl", (0.24, 0.16, 0.2), (0, a - 0.08, 0.95), paint, bevel=0.06, segments=2 if lod == 0 else 1))
    st += headlamp((0, a + 0.0, 0.93), 0.07, (0, 1, 0.05))
    st.append(K.cylinder("speedo", 0.05, 0.04, (0, a - 0.17, 1.05), role("black"), rot=(-0.5, 0, 0), verts=K.seg(12, 6)))
    for sx in (1, -1):
        st.append(K.box("indicator_front", (0.05, 0.035, 0.03), (sx * 0.15, a - 0.06, 0.93), role("indicator")))
    st += grips_and_bar(d, d["grips"], d["bar"][0], d["bar"][1], riser_from=(a - 0.2, 0.98))
    steering_node(st, d, base, top)
    bike_wheel("wheel_front", a, r, d["tyre_w"], d["rim"], rim_role="steel", spokes=True)
    bike_wheel("wheel_rear", -a, r, d["tyre_w"] * 1.1, d["rim"], rim_role="steel", spokes=True)
    anchors(d, a + r + 0.06)
    res = export(d["name"], lod)
    axis = (top - base).normalized()
    res.update(steer=dict(node="steering", hub=K.g(base), axis=K.g_axis(axis), kind="handlebar",
                          notes="handlebar, fork, front mudguard and headlamp turn together about `axis`; also turn wheel_front about it"))
    return res


# ----------------------------------------------------------------------------- manifest


def manifest(d, results):
    a, r = d["axle"], d["tyre"]
    wheels = [("wheel_front", 0.0, a, r, True, False), ("wheel_rear", 0.0, -a, r, False, True)]
    m = T.base_manifest(d["name"], d["label"], "bike", SOURCE, results, wheels, d["mass"], [(None, 28), (28, 250)])
    lo, hi = results[0]["lo"], results[0]["hi"]
    half = [round((hi.x - lo.x) / 2, 3), round((hi.z - lo.z) / 2, 3), round((hi.y - lo.y) / 2, 3)]
    centre = K.g(((hi.x + lo.x) / 2, (hi.y + lo.y) / 2, (hi.z + lo.z) / 2))
    seats = [dict(node="seat_driver", name="seat_driver", hip=K.g(d["seat"]), role="driver")]
    if d["pillion"]:
        seats.append(dict(node="seat_pillion", name="seat_pillion", hip=K.g(d["pillion"]), role="passenger"))
    hip = Vector(d["seat"])
    grip_r = Vector((d["grips"], d["bar"][0], d["bar"][1]))
    peg = Vector(d["peg"])
    physics = T.physics_block(d["mass"], d["ride"], wheels, d["physics"])
    physics["halfExtents"] = half
    m.update(
        steering=results[0]["steer"], doors=[], seats=seats,
        grips=[dict(node="grip_l", name="grip_l", position=K.g((-d["grips"], d["bar"][0], d["bar"][1])), hand="left"),
               dict(node="grip_r", name="grip_r", position=K.g(grip_r), hand="right")],
        pose=dict(lean=0.5, hand=K.g(grip_r - hip), foot=K.g(peg - hip), knees=1),
        entry=dict(side=-1, point=K.g((-0.65, d["seat"][1], 0)), door="none", style="swing", aisle=[]),
        exits=[dict(node="exit_driver", what="rider steps off to the left")],
        cargo=[dict(node="cargo_carrier", what="rear carrier" if d["name"] != "scooter" else "grab rail and rear rack",
                    position=K.g((0, -a - 0.05, r * 2 + 0.28)))],
        collision=[dict(shape="box", centre=centre, half_extents=half)],
        paints=[dict(name=n, srgb=[round(K._srgb(c), 4) for c in rgb]) for n, rgb in d["paints"]],
        paint_surface="material named `paint`: set albedo_color = Color(srgb); seat, rubber, metal and lamps are atlas cells",
        physics=physics, chassis_to_model_y=d["ride"],
        footpegs=[K.g((-peg.x, peg.y, peg.z)), K.g(tuple(peg))], leans=True, open_seat=True,
        required_nodes=["body", "steering", "wheel_front", "wheel_rear", "seat_driver", "grip_l", "grip_r"],
        notes="New vehicle (no Three.js counterpart): handling estimated from the motorbike's (specs.ts `bike`) for the class; starting values for tuning.",
    )
    T.write(d["name"], m)


if __name__ == "__main__":
    for d, build in ((SCOOTER, scooter_build), (MOPED, moped_build), (BIKE, bike_build)):
        if not K.ONLY or d["name"] in K.ONLY:
            manifest(d, [build(d, lod) for lod in range(2)])
    K.save_palette(os.path.join(K.ROOT, "assets", "vehicles", "shared"))
