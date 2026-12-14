"""Downloads the approved Sketchfab animals (G-576) into a local cache, outside the repo:

    SKETCHFAB_TOKEN=<your API token> python tools/blender/animals/fetch_sketchfab.py <cache folder> [ids...]

The token is read from the environment and never written anywhere. Each model lands in
<cache>/<id>/ as the glTF archive Sketchfab offers (scene.gltf + scene.bin + textures/), unpacked,
with source.json (name, artist, licence, link) beside it for assets/LICENSES.md. Already-downloaded
models are skipped. Only models whose licence is CC0 or CC BY are fetched; anything else stops.
"""
from __future__ import annotations

import io
import json
import os
import sys
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCES = json.loads((HERE / "real_animals.json").read_text(encoding="utf-8"))["animals"]
API = "https://api.sketchfab.com/v3/models/"
ALLOWED = ("CC0", "CC Attribution")


def get_json(url: str, token: str) -> dict:
    req = urllib.request.Request(url, headers={"Authorization": f"Token {token}", "User-Agent": "chennai-assets/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def fetch(cache: Path, animal_id: str, token: str) -> None:
    uid = SOURCES[animal_id]["uid"]
    dest = cache / animal_id
    if (dest / "source.json").exists():
        print("have", animal_id)
        return
    info = get_json(API + uid, token)
    lic = (info.get("license") or {}).get("label") or ""
    if not lic.startswith(ALLOWED) or "NonCommercial" in lic or "NoDerivs" in lic:
        raise SystemExit(f"{animal_id}: licence {lic!r} is not CC0 or CC BY; not downloading")
    dl = get_json(API + uid + "/download", token)
    url = (dl.get("gltf") or {}).get("url")
    if not url:
        raise SystemExit(f"{animal_id}: no glTF download offered")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "chennai-assets/1.0"}), timeout=600) as r:
        data = r.read()
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for member in z.infolist():
            target = (dest / member.filename).resolve()
            if not str(target).startswith(str(dest.resolve())):
                raise SystemExit(f"{animal_id}: unsafe path in archive: {member.filename}")
        z.extractall(dest)
    user = info.get("user") or {}
    (dest / "source.json").write_text(json.dumps({
        "id": animal_id, "uid": uid, "name": info.get("name"), "artist": user.get("displayName"),
        "artist_url": user.get("profileUrl"), "licence": lic, "licence_url": (info.get("license") or {}).get("url"),
        "url": info.get("viewerUrl"), "faces": info.get("faceCount"), "animations": info.get("animationCount"),
        "bytes": len(data)}, indent=1, ensure_ascii=False), encoding="utf-8")
    print("got", animal_id, round(len(data) / 1e6, 1), "MB", lic)


def main() -> None:
    token = os.environ.get("SKETCHFAB_TOKEN", "").strip()
    if not token:
        raise SystemExit("Set SKETCHFAB_TOKEN to your Sketchfab API token.")
    cache = Path(sys.argv[1])
    ids = sys.argv[2:] or list(SOURCES)
    for animal_id in ids:
        try:
            fetch(cache, animal_id, token)
        except SystemExit:
            raise
        except Exception as e:  # noqa: BLE001 - report and carry on with the others
            print("FAILED", animal_id, e)


if __name__ == "__main__":
    main()
