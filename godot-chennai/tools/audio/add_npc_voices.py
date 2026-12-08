#!/usr/bin/env python3
"""People's voices for the reactions (decision G-884): knockout groans, wordless shouts and
attackers' effort grunts, cut from the two CC0 packs `add_gta_sfx.py` already uses for the pain
and panic voices (no new source). Adds only the new ids to manifest.json and their rows to
LICENSES.md; the existing npc.pain.* and npc.panic.* files are left as they are.

  python3 tools/audio/add_npc_voices.py

Needs the packs in tools/audio/cache/gta_sfx/ (fetched for add_gta_sfx.py; not committed).
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_dsp as dsp  # noqa: E402
import synth_extras as se  # noqa: E402
from add_gta_sfx import CACHE, MANIFEST, ROOT, _norm_label, _peak_safe_norm, _update_licenses  # noqa: E402

RATE = dsp.RATE
GRUNTS = os.path.join(CACHE, "dl", "grunts-male-death-and-pain_death_pain_grunts.wav")
GRUNTS_URL = "https://opengameart.org/content/grunts-male-death-and-pain"
SCREAMS_DIR = os.path.join(CACHE, "slightscreams")
SCREAMS_URL = "https://opengameart.org/content/15-vocal-male-strainhurtpainjump-sounds"

# The long groans of the grunts file (start, end in seconds, found by the same level gate as
# add_gta_sfx's segments): the pain voices took its five loudest segments under 1.2 s; these four
# longer ones are the "death" groans, used for a person knocked out.
DOWN_SEGMENTS = [(0.54, 1.76), (4.03, 6.02), (14.49, 15.93), (23.91, 25.60)]
DOWN_MAX = 1.6
# The slightscreams the panic voices did not take (they took 01, 03, 06, 10 and 14): the longer
# ones as wordless shouts, the shortest, lowest as an attacker's effort grunt.
SHOUT_PICKS = ["slightscream-05.flac", "slightscream-15.flac", "slightscream-09.flac"]
EFFORT_PICKS = ["slightscream-11.flac", "slightscream-08.flac", "slightscream-13.flac", "slightscream-12.flac"]


def _trimmed(path, hp):
    x = dsp.highpass(dsp.decode(path, RATE), hp, RATE)
    thr = max(0.015, float(np.max(np.abs(x))) * 0.05)
    nz = np.where(np.abs(x) > thr)[0]
    if len(nz):
        x = x[max(0, nz[0] - int(0.02 * RATE)):min(len(x), nz[-1] + int(0.06 * RATE))]
    return x


def _write(files, rec_rows, pid, rel, y, norm_note, what, author, url, original, edits, row_what):
    abs_p = os.path.join(ROOT, rel)
    dsp.write_ogg(abs_p, y, RATE, quality=3)
    m = dsp.measure(abs_p)
    files[pid] = {
        "category": "npc",
        "loop": False,
        "what": what,
        "source": "recording",
        "licence": "CC0-1.0",
        "author": author,
        "url": url,
        "original": original,
        "kind": "",
        "path": "res://" + rel,
        "edits": edits,
        "normalised": _norm_label(m, norm_note),
        "rms": round(dsp.rms(y), 5),
        "seconds": round(len(y) / RATE, 2),
        "metrics": m,
    }
    rec_rows.append((rel, f"{row_what} (`{pid}`)", f"{original}, by {author.split(' (')[0]} ({url})", "**CC0-1.0**"))


def main():
    manifest = json.load(open(MANIFEST, encoding="utf-8"))
    files = manifest["files"]
    rec_rows = []

    grunts = dsp.highpass(dsp.decode(GRUNTS, RATE), 65.0, RATE)
    for idx, (a, b) in enumerate(DOWN_SEGMENTS):
        seg = grunts[max(0, int((a - 0.03) * RATE)):min(len(grunts), int(min(b + 0.08, a + DOWN_MAX) * RATE))]
        y = se.fade(seg, 0.004, 0.12)
        y, note = _peak_safe_norm(y, target_lufs=-16.0, peak=0.70)
        _write(files, rec_rows, f"npc.down.{idx}", f"assets/audio/rec/npc_down_{idx}.ogg", y, note,
               f"NPC knocked-out groan {idx}", "thebardofblasphemy (OpenGameArt)", GRUNTS_URL, "death pain grunts.wav",
               f"Extracted the groan at {a:.2f}-{b:.2f} s (at most {DOWN_MAX} s), high-pass 65 Hz, fades, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q3",
               "NPC knockout groan")

    for kind, picks, what, row in (("shout", SHOUT_PICKS, "NPC wordless shout", "NPC shout"),
                                   ("effort", EFFORT_PICKS, "NPC attacker's effort grunt", "NPC effort grunt")):
        for idx, fname in enumerate(picks):
            x = _trimmed(os.path.join(SCREAMS_DIR, fname), 80.0)
            y = se.fade(x, 0.004, 0.04)
            y, note = _peak_safe_norm(y, target_lufs=-16.0, peak=0.70)
            _write(files, rec_rows, f"npc.{kind}.{idx}", f"assets/audio/rec/npc_{kind}_{idx}.ogg", y, note,
                   f"{what} {idx}", "qubodup (OpenGameArt)", SCREAMS_URL, fname,
                   "Trimmed silence, high-pass 80 Hz, fades, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q3", row)

    with open(MANIFEST, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    _update_licenses(rec_rows, [])
    print(f"Added/updated {len(rec_rows)} recorded voices.")


if __name__ == "__main__":
    main()
