#!/usr/bin/env python3
"""Fetches the real-world reference terrain for Kurinji Hill (G-890): SRTM 1-arc-second heights of
the south face of the Kolli Hills (Namakkal district), where a famous ghat road climbs about 1,000 m
through 70 hairpin bends. Source: the AWS Terrain Tiles open dataset ("skadi" SRTM tiles), public
domain SRTM data from NASA/USGS. Writes a 96 x 96 patch (about 2.9 km square, ~30 m spacing) to
`reference/kolli_south_face.json`; `build_hill.py` uses only its ridge-and-gully detail, scaled, on an
invented hill outside Chennai. Run: python3 tools/hill/fetch_reference.py [--cache DIR]
"""
import argparse
import gzip
import json
import os
import urllib.request

import numpy as np

URL = "https://s3.amazonaws.com/elevation-tiles-prod/skadi/N11/N11E078.hgt.gz"
CENTRE = (11.215, 78.300)  # lat, lng: the steepest 1.5 km of the Kolli Hills' south face
N = 96


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=os.path.join(os.path.dirname(__file__), ".cache"))
    args = ap.parse_args()
    os.makedirs(args.cache, exist_ok=True)
    raw = os.path.join(args.cache, "N11E078.hgt")
    if not os.path.exists(raw):
        with urllib.request.urlopen(URL) as r:
            data = gzip.decompress(r.read())
        with open(raw, "wb") as f:
            f.write(data)
    a = np.fromfile(raw, ">i2").reshape(3601, 3601)
    r0 = int((12 - CENTRE[0]) * 3600) - N // 2
    c0 = int((CENTRE[1] - 78) * 3600) - N // 2
    patch = a[r0:r0 + N, c0:c0 + N].astype(int)
    out = {
        "source": "SRTM 1 arc-second via AWS Terrain Tiles (skadi N11E078), public domain (NASA/USGS)",
        "place": "Kolli Hills, south face (reference only; the game's hill is invented)",
        "centre": {"lat": CENTRE[0], "lng": CENTRE[1]},
        "spacing_m": [30.3, 30.9],
        "size": N,
        "rows_north_to_south": patch.tolist(),
    }
    dst = os.path.join(os.path.dirname(__file__), "reference", "kolli_south_face.json")
    with open(dst, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print(f"wrote {dst}: relief {patch.max() - patch.min()} m ({patch.min()}..{patch.max()})")


if __name__ == "__main__":
    main()
