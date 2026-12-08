#!/usr/bin/env python3
"""Cuts the police helicopter's rotor loop (`heli.rotor`, decision G-1500) from a CC0 BigSoundBank
recording and registers it in manifest.json and LICENSES.md. Only its own entry and row are
written; the rest of both files is left byte for byte.

    mkdir -p tools/audio/cache/heli
    curl -o tools/audio/cache/heli/2734.ogg https://bigsoundbank.com/UPLOAD/ogg/2734.ogg
    python3 tools/audio/add_heli_sfx.py
"""
import json
import os
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_dsp as dsp  # noqa: E402
import synth_extras as se  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOURCE = os.path.join(ROOT, "tools", "audio", "cache", "heli", "2734.ogg")
MANIFEST = os.path.join(ROOT, "assets", "audio", "manifest.json")
LICENSES = os.path.join(ROOT, "assets", "LICENSES.md")
RATE = dsp.RATE

PID = "heli.rotor"
REL = "assets/audio/rec/heli_rotor.ogg"
URL = "https://bigsoundbank.com/2-helicopters-landing-and-takeoff-1-s2734.html"
ORIGINAL = "2 helicopters, landing and takeoff #1 (2734.ogg)"
WHAT = "Helicopter rotor and turbine heard from the ground (loop)"
START = 45.0    # s: level within about 1 dB, blade slap clear, no pass-by sweep
LENGTH = 5.0    # s, rounded to whole blade passes
FADE = 0.15     # s, equal-power wrap


def blade_hz(x):
    """The blade-pass rate (15-25 Hz) from the autocorrelation of the loudness envelope."""
    seg = x[int(START * RATE):int((START + LENGTH + FADE) * RATE)]
    env = dsp.lowpass(np.abs(dsp.highpass(seg, 80.0, RATE)), 60.0, RATE)
    return dsp.autocorrelation_hz(env, 15.0, 25.0, RATE)


def wrap_length(x, hz):
    """The loop length within half a blade pass of the whole-period one at which what follows the
    end best matches the start, so the crossfade does not smear or double a blade slap."""
    s, f = int(START * RATE), int(FADE * RATE)
    base = int(round(round(LENGTH * hz) * RATE / hz))
    half = int(0.5 * RATE / hz)
    band = dsp.lowpass(x, 1200.0, RATE)
    head = band[s:s + f]

    def match(n):
        tail = band[s + n:s + n + f]
        return float(np.dot(head, tail) / max(1e-12, np.linalg.norm(head) * np.linalg.norm(tail)))

    return max(range(base - half, base + half + 1), key=match)


def entry_block(row):
    body = json.dumps(row, indent=2).replace("\n", "\n    ")
    return '    "%s": %s' % (PID, body)


def update_manifest(row):
    with open(MANIFEST, "r", encoding="utf-8", newline="") as fh:
        text = fh.read()
    nl = "\r\n" if "\r\n" in text else "\n"
    block = entry_block(row).replace("\n", nl)
    old = re.search(r'^    "%s": \{.*?^    \}' % re.escape(PID), text, re.M | re.S)
    if old:
        text = text[:old.start()] + block + text[old.end():]
    else:
        keys = [(m.group(1), m.start()) for m in re.finditer(r'^    "([^"]+)": \{', text, re.M)]
        at = next(pos for key, pos in keys if key > PID)
        text = text[:at] + block + "," + nl + text[at:]
    json.loads(text)  # still valid
    with open(MANIFEST, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def update_licences(row):
    with open(LICENSES, "r", encoding="utf-8", newline="") as fh:
        text = fh.read()
    nl = "\r\n" if "\r\n" in text else "\n"
    line = "| `%s` | %s (`%s`) | %s, by %s, from BigSoundBank (%s); edited: %s | **%s** |%s" % (
        REL, row["what"], PID, row["original"], row["author"], row["url"], row["edits"], row["licence"], nl)
    lines = [ln for ln in text.splitlines(keepends=True) if not ln.startswith("| `%s` |" % REL)]
    begin = next(i for i, ln in enumerate(lines) if ln.startswith("<!-- audio_recordings:begin"))
    end = next(i for i, ln in enumerate(lines) if ln.startswith("<!-- audio_recordings:end"))
    at = next((i for i in range(begin, end) if lines[i].startswith("| `assets/") and lines[i].split("`")[1] > REL), end)
    lines.insert(at, line)
    with open(LICENSES, "w", encoding="utf-8", newline="") as fh:
        fh.write("".join(lines))


def main():
    x = dsp.highpass(dsp.decode(SOURCE, RATE), 40.0, RATE)
    hz = blade_hz(x)
    n = wrap_length(x, hz)
    # dsp.loop takes a repeat rate: two repeats of n/2 samples give a loop of exactly n.
    y, _ = dsp.loop(x, START, n / RATE, 2.0 * RATE / n, RATE, fade=FADE)
    assert len(y) == n
    y, limited = se.normalise(y, target_lufs=-16.0, peak=0.78)
    out = os.path.join(ROOT, REL)
    dsp.write_ogg(out, y, RATE, quality=3)
    seconds = round(len(y) / RATE, 2)
    norm = "-16 LUFS, peak limited" if limited else "-16 LUFS"
    row = {
        "category": "vehicle",
        "loop": True,
        "what": WHAT,
        "source": "recording",
        "licence": "CC0-1.0",
        "author": "Joseph SARDIN",
        "url": URL,
        "original": ORIGINAL,
        "kind": "",
        "path": "res://" + REL,
        "edits": "Cut %.2f s from %.2f s, high-pass 40 Hz, crossfaded wrap on whole blade passes, mono 22.05 kHz, normalised %s, OGG Vorbis q3" % (seconds, START, norm),
        "normalised": norm,
        "rms": round(dsp.rms(y), 5),
        "seconds": seconds,
        "metrics": dsp.measure(out),
    }
    update_manifest(row)
    update_licences(row)
    print("blade pass %.2f Hz, %.3f s, %s" % (hz, len(y) / RATE, json.dumps({k: row[k] for k in ("normalised", "rms", "metrics")})))


if __name__ == "__main__":
    main()
