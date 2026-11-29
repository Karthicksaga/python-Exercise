"""Unpacks the downloaded Sketchfab picks into one source folder per pick, outside the repo:

    python -I tools/assets/unpack_picks.py [--cache D:/chennai-asset-cache] [--out D:/chennai-asset-src]
                                           [--max-total-gb 20] [--max-pick-gb 4] [ids...]

Reads <cache>/<id>/model.zip (written by fetch_picks.py) and extracts it into <out>/<id>/, which
then holds the untouched originals (kept for a future desktop version) plus source.json copied
beside them. The archives are untrusted, so every member is checked before anything is written:
no absolute paths, no drive letters, no '..', no symlinks (Unix mode bits in the zip), no member
that resolves outside <out>/<id>/, no more than 20,000 members, and the declared unpacked sizes
must fit both caps (per pick and in total). Extraction streams each member with a byte counter, so
a member that lies about its size is stopped too. Rerunning skips picks whose folder already holds
.unpacked.json for the same zip size and mtime (idempotent); a half-finished folder is redone.
Missing zips (still downloading) are reported and skipped. Prints one line per pick and a JSON
summary at the end.
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import stat
import sys
import zipfile
from pathlib import Path, PurePosixPath

PICKS = Path(__file__).resolve().parent / "sketchfab_picks.json"
MAX_MEMBERS = 20000
CHUNK = 1 << 20


class Unsafe(Exception):
    pass


def check_member(info: zipfile.ZipInfo) -> PurePosixPath:
    name = info.filename.replace("\\", "/")
    if not name or name.startswith("/") or re.match(r"^[A-Za-z]:", name) or "\x00" in name:
        raise Unsafe(f"absolute or drive path: {info.filename!r}")
    parts = PurePosixPath(name).parts
    if any(p == ".." for p in parts):
        raise Unsafe(f"'..' in path: {info.filename!r}")
    if any(":" in p for p in parts):
        raise Unsafe(f"':' in path (drive or stream): {info.filename!r}")
    mode = info.external_attr >> 16
    if mode and stat.S_ISLNK(mode):
        raise Unsafe(f"symlink: {info.filename!r}")
    if info.flag_bits & 0x1:
        raise Unsafe(f"encrypted member: {info.filename!r}")
    return PurePosixPath(*parts)


def unpack(zip_path: Path, dest: Path, max_pick: int, budget_left: int) -> dict:
    with zipfile.ZipFile(zip_path) as z:
        infos = z.infolist()
        if len(infos) > MAX_MEMBERS:
            raise Unsafe(f"{len(infos)} members (cap {MAX_MEMBERS})")
        plan = []
        declared = 0
        root = dest.resolve()
        for info in infos:
            rel = check_member(info)
            target = (dest / rel).resolve()
            if target != root and root not in target.parents:
                raise Unsafe(f"escapes the folder: {info.filename!r}")
            declared += info.file_size
            plan.append((info, target))
        cap = min(max_pick, budget_left)
        if declared > cap:
            raise Unsafe(f"declared unpacked size {declared / 1e9:.2f} GB is over the cap {cap / 1e9:.2f} GB")
        tmp = dest.with_name(dest.name + ".partial")
        if tmp.exists():
            shutil.rmtree(tmp)
        tmp.mkdir(parents=True)
        written = 0
        files = 0
        try:
            for info, target in plan:
                out = tmp / target.relative_to(root) if target != root else tmp
                if info.is_dir():
                    out.mkdir(parents=True, exist_ok=True)
                    continue
                out.parent.mkdir(parents=True, exist_ok=True)
                left = info.file_size
                with z.open(info) as src, open(out, "wb") as dst:
                    while True:
                        buf = src.read(CHUNK)
                        if not buf:
                            break
                        left -= len(buf)
                        written += len(buf)
                        if left < 0 or written > cap:
                            raise Unsafe(f"{info.filename!r} is larger than it declares")
                        dst.write(buf)
                files += 1
        except BaseException:
            shutil.rmtree(tmp, ignore_errors=True)
            raise
    return {"tmp": tmp, "bytes": written, "files": files}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default="D:/chennai-asset-cache")
    ap.add_argument("--out", default="D:/chennai-asset-src")
    ap.add_argument("--max-total-gb", type=float, default=20.0)
    ap.add_argument("--max-pick-gb", type=float, default=4.0)
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    picks = json.loads(PICKS.read_text(encoding="utf-8"))["picks"]
    ids = a.ids or list(picks)
    cache, out = Path(a.cache), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    total_cap = int(a.max_total_gb * 1e9)
    pick_cap = int(a.max_pick_gb * 1e9)
    # What is already unpacked counts against the total cap.
    used = 0
    for d in out.iterdir():
        mark = d / ".unpacked.json"
        if d.is_dir() and mark.exists():
            used += int(json.loads(mark.read_text(encoding="utf-8")).get("bytes", 0))
    report: dict[str, dict] = {}
    for pid in ids:
        if pid not in picks:
            report[pid] = {"status": "unknown id"}
            print(f"{pid}: not in sketchfab_picks.json")
            continue
        zp = cache / pid / "model.zip"
        if not zp.exists():
            report[pid] = {"status": "missing"}
            print(f"{pid}: no model.zip yet (skipped)")
            continue
        dest = out / pid
        st = zp.stat()
        key = {"zip_bytes": st.st_size, "zip_mtime": int(st.st_mtime)}
        mark = dest / ".unpacked.json"
        if mark.exists():
            m = json.loads(mark.read_text(encoding="utf-8"))
            if m.get("zip_bytes") == key["zip_bytes"] and m.get("zip_mtime") == key["zip_mtime"]:
                report[pid] = {"status": "already", "bytes": m["bytes"], "files": m["files"]}
                print(f"{pid}: already unpacked ({m['bytes'] / 1e6:.1f} MB, {m['files']} files)")
                continue
            used -= int(m.get("bytes", 0))
        try:
            res = unpack(zp, dest, pick_cap, total_cap - used)
        except (Unsafe, zipfile.BadZipFile) as e:
            report[pid] = {"status": "refused", "reason": str(e)}
            print(f"{pid}: REFUSED {e}")
            continue
        # Keep anything that is not part of the archive (preview.jpg from the licence check).
        keep = {}
        if dest.exists():
            for extra in ("preview.jpg",):
                if (dest / extra).exists():
                    keep[extra] = (dest / extra).read_bytes()
            shutil.rmtree(dest)
        res["tmp"].rename(dest)
        for name, data in keep.items():
            (dest / name).write_bytes(data)
        src_json = cache / pid / "source.json"
        if src_json.exists():
            shutil.copyfile(src_json, dest / "source.json")
        used += res["bytes"]
        entry = {**key, "bytes": res["bytes"], "files": res["files"],
                 "gltf": sorted(str(p.relative_to(dest)).replace("\\", "/") for p in dest.rglob("*.gltf")) +
                         sorted(str(p.relative_to(dest)).replace("\\", "/") for p in dest.rglob("*.glb"))}
        mark.write_text(json.dumps(entry, indent=1), encoding="utf-8")
        report[pid] = {"status": "unpacked", "bytes": res["bytes"], "files": res["files"], "gltf": entry["gltf"]}
        print(f"{pid}: unpacked {res['bytes'] / 1e6:.1f} MB, {res['files']} files, {entry['gltf']}")
    counts: dict[str, int] = {}
    for r in report.values():
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    print(json.dumps({"counts": counts, "total_unpacked_gb": round(used / 1e9, 2),
                      "missing": [k for k, r in report.items() if r["status"] == "missing"],
                      "refused": {k: r["reason"] for k, r in report.items() if r["status"] == "refused"}}, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
