"""Downloads the picks in sketchfab_picks.json into a cache outside the repo, as unopened zips.

    SKETCHFAB_TOKEN=<token> python tools/assets/fetch_picks.py <cache> [--max-mb 40] [--keep-free-gb 1.5] [ids...]

Each pick lands in <cache>/<id>/ as model.zip (Sketchfab's glTF archive) and source.json (credit,
licence, link). The licence is checked again before every download: CC0 or CC BY only, nothing
tagged NoAI. Archives are not unpacked here; unpack each one into its own folder when building, and
refuse paths that leave it (see tools/blender/animals/fetch_sketchfab.py). Rerunning skips what is
already there. The token is read from the environment and never written.
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
API = "https://api.sketchfab.com/v3/models/"
AGENT = {"User-Agent": "asset-fetch/1.0"}


def open_url(url: str, token: str | None = None, timeout: int = 120):
    headers = dict(AGENT)
    if token:
        headers["Authorization"] = f"Token {token}"
    for attempt in range(6):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=timeout)
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            wait = 60 * (attempt + 1)
            print(f"rate limited, waiting {wait} s", flush=True)
            time.sleep(wait)
    raise RuntimeError("still rate limited")


def fetch(cache: Path, pick_id: str, pick: dict, token: str) -> int:
    with open_url(API + pick["uid"]) as r:
        info = json.load(r)
    licence = (info.get("license") or {}).get("label") or ""
    if not (licence == "CC Attribution" or licence.startswith("CC0")):
        raise RuntimeError(f"licence is now {licence!r}")
    if "noai" in {t["name"] for t in info.get("tags", [])}:
        raise RuntimeError("now tagged NoAI")
    with open_url(API + pick["uid"] + "/download", token) as r:
        url = (json.load(r).get("gltf") or {}).get("url")
    if not url:
        raise RuntimeError("no glTF download offered")
    dest = cache / pick_id
    dest.mkdir(parents=True, exist_ok=True)
    part = dest / "model.zip.part"
    with open_url(url, timeout=600) as r, part.open("wb") as f:
        shutil.copyfileobj(r, f, 1 << 20)
    with zipfile.ZipFile(part) as z:
        unpacked = sum(i.file_size for i in z.infolist())
    part.replace(dest / "model.zip")
    user = info.get("user") or {}
    (dest / "source.json").write_text(json.dumps({
        "id": pick_id, "uid": pick["uid"], "name": info.get("name"), "artist": user.get("displayName"),
        "artist_url": user.get("profileUrl"), "licence": licence,
        "licence_url": (info.get("license") or {}).get("url"), "url": info.get("viewerUrl"),
        "faces": info.get("faceCount"), "ai_generated": pick["ai_generated"],
        "zip_bytes": (dest / "model.zip").stat().st_size, "unpacked_bytes": unpacked,
    }, indent=1, ensure_ascii=False), encoding="utf-8")
    return unpacked


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("cache", type=Path)
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--max-mb", type=float, default=40)
    parser.add_argument("--keep-free-gb", type=float, default=1.5)
    args = parser.parse_args()
    token = os.environ.get("SKETCHFAB_TOKEN", "").strip()
    if not token:
        raise SystemExit("Set SKETCHFAB_TOKEN to your Sketchfab API token.")
    picks = json.loads((HERE / "sketchfab_picks.json").read_text(encoding="utf-8"))["picks"]
    args.cache.mkdir(parents=True, exist_ok=True)
    got, skipped, failed, unpacked = 0, [], [], 0
    for pick_id in args.ids or list(picks):
        pick = picks[pick_id]
        if (args.cache / pick_id / "source.json").exists():
            got += 1
            continue
        if pick["mb"] > args.max_mb:
            skipped.append(f"{pick_id} ({pick['mb']} MB)")
            continue
        free = shutil.disk_usage(args.cache).free / 1e9
        if free - pick["mb"] / 1000 < args.keep_free_gb:
            print(f"STOP: {free:.2f} GB free, keeping {args.keep_free_gb} GB")
            break
        try:
            unpacked += fetch(args.cache, pick_id, pick, token)
            got += 1
            print(f"got {pick_id} {pick['mb']} MB", flush=True)
        except Exception as e:  # noqa: BLE001 - report and carry on with the others
            failed.append(f"{pick_id}: {e}")
            print("FAILED", failed[-1], flush=True)
        time.sleep(1.5)
    print(f"DONE in cache: {got}; too large, not fetched: {', '.join(skipped) or 'none'}; failed: {len(failed)}")
    print(f"unpacked size of this run's archives: {unpacked / 1e9:.2f} GB; free now: {shutil.disk_usage(args.cache).free / 1e9:.2f} GB")


if __name__ == "__main__":
    main()
