"""Re-encodes the images inside GLBs so Godot can decode them (G-576):

    python tools/blender/animals/repack_glb_images.py assets/animals/real/*.glb

Godot 4.7's JPEG decoder rejects the JPEGs Blender 5.3 writes (OIIO, with an ICC profile), which
leaves the model untextured on import. Every embedded image is decoded with Pillow and written again
as a plain baseline JPEG (quality 85, no profile) or, when it has real transparency, as PNG. The
GLB's binary chunk is rebuilt with the new sizes; nothing else in the file changes.
"""
from __future__ import annotations

import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image


def pad4(b: bytes, fill: bytes = b"\x00") -> bytes:
    return b + fill * ((4 - len(b) % 4) % 4)


def encode(data: bytes) -> tuple[bytes, str]:
    im = Image.open(io.BytesIO(data))
    im.load()
    if im.mode in ("RGBA", "LA", "PA") or (im.mode == "P" and "transparency" in im.info):
        rgba = im.convert("RGBA")
        if rgba.getchannel("A").getextrema()[0] < 250:
            out = io.BytesIO(); rgba.save(out, "PNG", optimize=True)
            return out.getvalue(), "image/png"
        im = rgba.convert("RGB")
    if im.mode not in ("RGB", "L"):
        im = im.convert("RGB")
    out = io.BytesIO(); im.save(out, "JPEG", quality=85, optimize=True, progressive=False)
    return out.getvalue(), "image/jpeg"


def repack(path: Path) -> None:
    raw = path.read_bytes()
    magic, version, _ = struct.unpack("<4sII", raw[:12])
    assert magic == b"glTF" and version == 2, path
    jlen, jtype = struct.unpack("<II", raw[12:20])
    doc = json.loads(raw[20:20 + jlen])
    pos = 20 + jlen
    blen, btype = struct.unpack("<II", raw[pos:pos + 8])
    binary = raw[pos + 8:pos + 8 + blen]
    views = doc.get("bufferViews", [])
    image_views = {im["bufferView"]: i for i, im in enumerate(doc.get("images", [])) if "bufferView" in im}
    before = len(raw)
    new_bin = bytearray()
    for vi, v in enumerate(views):
        data = binary[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if vi in image_views:
            data, mime = encode(data)
            doc["images"][image_views[vi]]["mimeType"] = mime
        while len(new_bin) % 4:
            new_bin.append(0)
        v["byteOffset"] = len(new_bin)
        v["byteLength"] = len(data)
        new_bin += data
    doc["buffers"][0]["byteLength"] = len(new_bin)
    jbytes = pad4(json.dumps(doc, separators=(",", ":")).encode("utf-8"), b" ")
    bbytes = pad4(bytes(new_bin))
    total = 12 + 8 + len(jbytes) + 8 + len(bbytes)
    out = struct.pack("<4sII", b"glTF", 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes \
        + struct.pack("<II", len(bbytes), 0x004E4942) + bbytes
    path.write_bytes(out)
    print(f"{path.name}: {len(image_views)} images, {before // 1024} KB -> {len(out) // 1024} KB")


if __name__ == "__main__":
    for arg in sys.argv[1:]:
        repack(Path(arg))
