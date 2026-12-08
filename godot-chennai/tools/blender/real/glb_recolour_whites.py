"""Recolour near-white texels of the base-colour atlas inside GLBs (plain Python, needs Pillow).

    python -I tools/blender/real/glb_recolour_whites.py <r,g,b> file.glb [file.glb ...]

Used on a livery car whose sponsor lettering stayed white in the packed atlas: the lettering is repainted a dark grey.
Rewrites each GLB in place (images re-encoded as PNG, buffer views repacked)."""
import io
import json
import struct
import sys

import numpy as np
from PIL import Image


def recolour(path: str, rgb: tuple[int, int, int]) -> int:
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl + 8
    blob = b[off:off + struct.unpack("<I", b[20 + jl:24 + jl])[0]]
    changed = 0
    views = j["bufferViews"]
    pieces = []
    img_views = {im["bufferView"]: i for i, im in enumerate(j["images"])}
    for i, bv in enumerate(views):
        s = bv.get("byteOffset", 0)
        d = blob[s:s + bv["byteLength"]]
        if i in img_views and j["images"][img_views[i]].get("name", "").startswith("atlas_base"):
            a = np.array(Image.open(io.BytesIO(d)).convert("RGB"))
            m = (a.min(axis=2) >= 225)
            changed += int(m.sum())
            a[m] = rgb
            o = io.BytesIO()
            Image.fromarray(a).save(o, "PNG", optimize=True)
            d = o.getvalue()
        pieces.append(d)
    out = bytearray()
    for i, d in enumerate(pieces):
        views[i]["byteOffset"] = len(out)
        views[i]["byteLength"] = len(d)
        out += d
        out += b"\0" * (-len(out) % 4)
    j["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(b"glTF" + struct.pack("<II", 2, total))
        f.write(struct.pack("<I", len(js)) + b"JSON" + js)
        f.write(struct.pack("<I", len(out)) + b"BIN\0" + bytes(out))
    return changed


if __name__ == "__main__":
    col = tuple(int(x) for x in sys.argv[1].split(","))
    for p in sys.argv[2:]:
        print(p, recolour(p, col))
