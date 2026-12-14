"""Fallback for the MPV (batch vehicles): an original Innova-type seven-seat MPV built by script with the
game's own vehicle kit (cars.py car_body, vkit/tnkit; rules G-90..G-93), for when no clean Sketchfab
MPV can be used.

    blender -b --factory-startup --python tools/blender/real/mpv_scripted.py

Writes assets/real/vehicles/mpv_scripted.glb, mpv_scripted_lod1.glb and mpv_scripted.json (the same
manifest schema as assets/vehicles/sedan.json). Proportions of the class (estimated from published
figures of Indian seven-seat MPVs): 4.58 m long, 1.83 m wide, 1.80 m high, 2.75 m wheelbase, 16-inch
wheels. No make's shapes, grille or badges; the driver sits on the right.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROAD = os.path.join(HERE, "..", "vehicles", "road")
sys.path.insert(0, ROAD)
sys.path.insert(0, os.path.join(HERE, "..", "vehicles"))
import tnkit as T  # noqa: E402
import cars_in as CI  # noqa: E402
from tnkit import K  # noqa: E402

T.OUT = os.path.join(K.ROOT, "assets", "real", "vehicles")
CI.SOURCE = "tools/blender/real/mpv_scripted.py"

MPV = dict(
    name="mpv_scripted", label="Seven-seat MPV", mass=1700,
    wheelbase=2.75, track=0.77, tyre=0.33, tyre_w=0.205, arch_x=0.90,
    belt=1.03, b_pillar=0.25, roof_z=1.79, glass_top=1.68,
    doors=[("door_fr", 1, 1.30, 0.28, 65), ("door_fl", -1, 1.30, 0.28, -65),
           ("door_rr", 1, 0.22, -0.80, 65), ("door_rl", -1, 0.22, -0.80, -65)],
    door_z=(0.32, 1.68),
    # (y, lower half width, sill z, shoulder z, roof z, roof half width, lower round, roof round); front at +y
    sections=[
        (-2.29, 0.80, 0.45, 0.95, 1.08, 0.70, 0.10, 0.06),
        (-2.25, 0.88, 0.33, 1.00, 1.52, 0.74, 0.09, 0.08),
        (-2.15, 0.90, 0.30, 1.02, 1.71, 0.75, 0.08, 0.10),
        (-1.90, 0.91, 0.28, 1.02, 1.785, 0.76, 0.08, 0.12),
        (-0.50, 0.915, 0.27, 1.01, 1.80, 0.77, 0.08, 0.12),
        (0.50, 0.915, 0.27, 1.00, 1.79, 0.77, 0.08, 0.12),
        (0.95, 0.91, 0.27, 0.99, 1.63, 0.78, 0.08, 0.10),
        (1.38, 0.90, 0.27, 0.97, 1.20, 0.82, 0.08, 0.08),
        (1.80, 0.89, 0.28, 0.94, 1.07, 0.82, 0.08, 0.08),
        (2.15, 0.86, 0.30, 0.88, 0.98, 0.76, 0.09, 0.08),
        (2.29, 0.76, 0.38, 0.80, 0.86, 0.64, 0.10, 0.06),
    ],
    hip=(0.38, 0.55, 0.62),
    seats=[("seat_driver", 0.38, 0.55), ("seat_front_left", -0.38, 0.55), ("seat_mid_right", 0.40, -0.35),
           ("seat_mid_left", -0.40, -0.35), ("seat_rear_right", 0.35, -1.30), ("seat_rear_left", -0.35, -1.30)],
    seat_z=0.52, cargo=(0, -1.95, 0.62), boot=False, rim="alloy",
    paints=[("pearl white", (0.8, 0.8, 0.78)), ("silky silver", (0.45, 0.46, 0.47)), ("granite grey", (0.11, 0.115, 0.12)),
            ("bronze", (0.25, 0.16, 0.08))],
    physics=dict(engineForce=9000, maxSpeed=30, maxSteer=0.55, brakeForce=170, drift=0.45, gears=5),
    ride=0.85,
)

if __name__ == "__main__":
    CI.manifest(MPV, [CI.build(MPV, 0), CI.build(MPV, 1)])
    # light anchors like the rest of the batch (plain-Python step of vehicles.py, idempotent)
    import subprocess
    subprocess.run([os.environ.get("CHENNAI_PYTHON", "python"), "-I", os.path.join(HERE, "vehicles.py"), "mpvfix", T.OUT], check=True)
