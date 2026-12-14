"""Prototype "real Chennai" places with photo materials: the things a player meets between the
buildings. Companion to ``build_proto_real.py`` (house and shop block); helpers in ``proto_lib``,
one module per place (``place_<name>.py`` with NAME, SIZE, COLLISIONS, paint(sheet), build(sheet, mat)).

    blender -b --factory-startup --python tools/blender/buildings/proto_real/build_proto_places.py [-- name ...]

Without names every place is built; with names only those. Each writes
``assets/buildings/proto_real/<name>.glb`` and ``<name>_atlas.png`` (one 1024 px RGBA atlas).
Review with ``tests/tools/proto_place_shot.gd``; nothing here is in the game.

Everything is estimated from how these places look in photographs and from memory of the city;
nothing is a real shop, stall, station or monument, and no board carries a name (colour blocks
stand where letters go). Materials are CC0 photographs from Poly Haven
(``assets/buildings/proto_real/textures_src``) with grime, boards, produce and cut-outs painted
over them in numpy.
"""
from __future__ import annotations

import importlib
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import proto_lib as L  # noqa: E402


def modules() -> dict:
    found = {}
    for f in sorted(HERE.glob("place_*.py")):
        m = importlib.import_module(f.stem)
        found[m.NAME] = m
    return found


def main() -> None:
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    mods = modules()
    for name in wanted or list(mods):
        m = mods[name]
        L.build(name, m.paint, m.build, getattr(m, "COLLISIONS", ()))


if __name__ == "__main__":
    main()
