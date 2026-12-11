#!/usr/bin/env python3
"""Synthesises the air traffic control radio's stand-in sounds (decision G-2207) and registers them
in manifest.json and LICENSES.md. Only their own entries and rows are written; the rest of both
files is left byte for byte.

- `radio.atc.crackle`: a transmission's squelch: key-up click, band-limited static, squelch tail.
- `radio.atc.voice`: a wordless voice behind the static (vowel-like syllables in the 300-3000 Hz
  radio band), played under a radio line while its text is on screen. No words, no real voice.

No acceptable recording was searched for: these are interface sounds that the radio panel needs
now; a recorded squelch can replace them by a manifest change.

    python3 tools/audio/add_atc_sfx.py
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
MANIFEST = os.path.join(ROOT, "assets", "audio", "manifest.json")
LICENSES = os.path.join(ROOT, "assets", "LICENSES.md")
RATE = dsp.RATE
SCRIPT = "tools/audio/add_atc_sfx.py"


def radio_band(x):
    """The narrow band of an aviation radio: 300 Hz to 3 kHz, lightly clipped."""
    y = dsp.lowpass(dsp.highpass(x, 300.0, RATE), 3000.0, RATE)
    return np.tanh(2.2 * y / max(1e-9, float(np.max(np.abs(y))))) * 0.8


def crackle():
    L = 0.62
    t = se.t_axis(L)
    rng = np.random.default_rng(2201)
    hiss = rng.standard_normal(len(t))
    # Static that flutters (amplitude modulation at a few Hz plus random pops).
    flutter = 0.55 + 0.25 * np.sin(2 * np.pi * 7.0 * t) + 0.2 * np.sin(2 * np.pi * 17.0 * t + 1.3)
    pops = (rng.random(len(t)) > 0.9975).astype(np.float64) * rng.uniform(0.6, 1.2, len(t))
    body = hiss * flutter * 0.35 + pops
    env = np.minimum(1.0, t / 0.004) * np.where(t < 0.42, 0.5, 0.5 + 0.9 * np.exp(-((t - 0.5) / 0.05) ** 2))
    # The key-up click at the start.
    click = np.zeros(len(t))
    n = int(0.006 * RATE)
    click[:n] = np.hanning(2 * n)[n:] * 1.2 * np.sign(np.sin(2 * np.pi * 900.0 * t[:n]))
    y = radio_band(body * env + click)
    return se.normalise(se.fade(y, 0.001, 0.06), target_lufs=-20.0, peak=0.6)


def voice():
    L = 1.8
    rng = np.random.default_rng(2202)
    out = np.zeros(int(L * RATE))
    pos = 0.05
    # Short syllables with pauses, a falling pitch line like a spoken instruction.
    vowels = [(700, 1200), (500, 1700), (350, 2200), (600, 1000), (450, 1900)]
    while pos < L - 0.2:
        dur = rng.uniform(0.09, 0.17)
        f1, f2 = vowels[int(rng.integers(0, len(vowels)))]
        f0 = 150.0 - 30.0 * pos / L + rng.uniform(-8.0, 8.0)
        syl = se._syllable(f0, f1, f2, dur, rng)
        i = int(pos * RATE)
        out[i:i + len(syl)] += syl[: len(out) - i]
        pos += dur + (rng.uniform(0.12, 0.22) if rng.random() < 0.25 else rng.uniform(0.01, 0.04))
    hiss = rng.standard_normal(len(out)) * 0.06
    y = radio_band(out / max(1e-9, float(np.max(np.abs(out)))) + hiss)
    return se.normalise(se.fade(y, 0.01, 0.08), target_lufs=-18.0, peak=0.6)


def entry_block(pid, row):
    body = json.dumps(row, indent=2).replace("\n", "\n    ")
    return '    "%s": %s' % (pid, body)


def update_manifest(pid, row):
    with open(MANIFEST, "r", encoding="utf-8", newline="") as fh:
        text = fh.read()
    nl = "\r\n" if "\r\n" in text else "\n"
    block = entry_block(pid, row).replace("\n", nl)
    old = re.search(r'^    "%s": \{.*?^    \}' % re.escape(pid), text, re.M | re.S)
    if old:
        text = text[:old.start()] + block + text[old.end():]
    else:
        keys = [(m.group(1), m.start()) for m in re.finditer(r'^    "([^"]+)": \{', text, re.M)]
        at = next((pos for key, pos in keys if key > pid), None)
        if at is None:
            last = list(re.finditer(r'^    \}', text, re.M))[-1]
            text = text[:last.end()] + "," + nl + block + text[last.end():]
        else:
            text = text[:at] + block + "," + nl + text[at:]
    json.loads(text)  # still valid
    with open(MANIFEST, "w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def update_licences(rel, pid, what):
    with open(LICENSES, "r", encoding="utf-8", newline="") as fh:
        text = fh.read()
    nl = "\r\n" if "\r\n" in text else "\n"
    line = "| `%s` | %s (`%s`) | Original, synthesised by `%s` (**synthetic**) | **CC0-1.0**, original work for the project |%s" % (rel, what, pid, SCRIPT, nl)
    lines = [ln for ln in text.splitlines(keepends=True) if not ln.startswith("| `%s` |" % rel)]
    begin = next(i for i, ln in enumerate(lines) if ln.startswith("<!-- audio_synthetic:begin"))
    end = next(i for i, ln in enumerate(lines) if ln.startswith("<!-- audio_synthetic:end"))
    at = next((i for i in range(begin, end) if lines[i].startswith("| `assets/") and lines[i].split("`")[1] > rel), end)
    lines.insert(at, line)
    with open(LICENSES, "w", encoding="utf-8", newline="") as fh:
        fh.write("".join(lines))


def main():
    specs = [
        ("radio.atc.crackle", "assets/audio/synthetic/radio_atc_crackle.ogg", "Aviation radio squelch: key-up click, static, squelch tail (synthetic)", crackle, "-20 LUFS"),
        ("radio.atc.voice", "assets/audio/synthetic/radio_atc_voice.ogg", "Wordless voice over an aviation radio, a stand-in under ATC text lines (synthetic)", voice, "-18 LUFS"),
    ]
    for pid, rel, what, fn, target in specs:
        y, limited = fn()
        out = os.path.join(ROOT, rel)
        dsp.write_ogg(out, y, RATE, quality=3)
        m = dsp.measure(out)
        row = {
            "category": "cue",
            "loop": False,
            "what": what,
            "source": "synth",
            "licence": "CC0-1.0",
            "author": "Chennai Open World project (synthesised by %s)" % SCRIPT,
            "url": "",
            "original": "",
            "kind": "",
            "path": "res://" + rel,
            "edits": "Synthesised by %s (radio band 300-3000 Hz), mono 22.05 kHz, OGG Vorbis q3" % SCRIPT,
            "normalised": target + (", peak limited" if limited else ""),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        update_manifest(pid, row)
        update_licences(rel, pid, what)
        print(pid, json.dumps({k: row[k] for k in ("seconds", "rms", "metrics")}))


if __name__ == "__main__":
    main()
