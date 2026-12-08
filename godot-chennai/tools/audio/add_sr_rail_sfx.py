#!/usr/bin/env python3
"""Generates South Indian Railway (Southern Railway / Chennai EMU) horns, 4-note PA chime, and separate spoken route destination announcements as mono 22.05 kHz OGG Vorbis."""
import json
import os
import subprocess
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_dsp as dsp  # noqa: E402
import synth_extras as se  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = os.path.join(ROOT, "assets", "audio", "manifest.json")
LICENSES = os.path.join(ROOT, "assets", "LICENSES.md")
RATE = dsp.RATE


def _norm_label(metrics, norm_note):
    return "RMS matched" if float(metrics.get("lufs", -70.0)) <= -60.0 else norm_note


def _synth_sr_chime():
    # Classic Indian Railways / Southern Railway 4-note ascending/octave PA chime (E5 - G#5 - B5 - E5)
    notes = [(0.0, 659.25), (0.26, 830.61), (0.52, 987.77), (0.78, 659.25)]
    dur = 1.55
    out = np.zeros(int(dur * RATE), dtype=np.float64)
    for start, hz in notes:
        t = np.arange(int(0.85 * RATE)) / RATE
        sig = (
            1.0 * np.sin(2 * np.pi * hz * t) * np.exp(-t / 0.34)
            + 0.42 * np.sin(2 * np.pi * hz * 2.0 * t) * np.exp(-t / 0.19)
            + 0.16 * np.sin(2 * np.pi * hz * 3.0 * t) * np.exp(-t / 0.10)
            + 0.08 * np.sin(2 * np.pi * hz * 4.2 * t) * np.exp(-t / 0.05)
        )
        sig *= np.minimum(1.0, t / 0.004)
        idx = int(start * RATE)
        seg = sig[: len(out) - idx]
        out[idx : idx + len(seg)] += seg
    # Light station concourse PA reflection (+65 ms).
    delay = int(0.065 * RATE)
    echo = np.zeros_like(out)
    echo[delay:] = out[:-delay] * 0.22
    out = dsp.highpass(out + echo, 220.0, RATE)
    y, note = se.normalise(se.fade(out, 0.003, 0.22), target_lufs=-16.0, peak=0.72)
    return y, note


def _synth_sr_horn():
    # Authentic Southern Railway dual-tone EMU / WAP-7 horn: F#4 (369.99 Hz) + B4 (493.88 Hz) brass blast.
    dur = 1.15
    t = se.t_axis(dur)
    env = np.minimum(1.0, t / 0.035) * np.minimum(1.0, (dur - t) / 0.12)
    vibrato = 1.0 + 0.0025 * np.sin(2 * np.pi * 6.5 * t)
    sig = np.zeros_like(t)
    for f0, w in ((369.99, 1.0), (493.88, 0.88)):
        for k, amp in ((1, 1.0), (2, 0.62), (3, 0.38), (4, 0.22), (5, 0.11)):
            sig += w * amp * np.sin(2 * np.pi * (f0 * k * vibrato) * t)
    # Add light compressed-air reed breath.
    air = se.periodic_noise(dur, 400.0, 2600.0, slope=0.4, seed=91) * 0.14
    raw = np.tanh((sig * 0.28 + air) * env * 1.4)
    y, note = se.normalise(se.fade(raw, 0.005, 0.10), target_lufs=-16.0, peak=0.72)
    return y, note


def _tts_pa_ogg(text, out_ogg):
    # Synthesise clean English station PA speech via Windows SAPI5 -> station horn EQ -> mono 22.05 kHz OGG.
    with tempfile.TemporaryDirectory() as tmp:
        wav_path = os.path.join(tmp, "speech.wav")
        ps = (
            "Add-Type -AssemblyName System.Speech; "
            "$s = New-Object System.Speech.Synthesis.SpeechSynthesizer; "
            "try { $s.SelectVoice('Microsoft Zira Desktop') } catch {}; "
            "$s.Rate = -1; "
            f"$s.SetOutputToWaveFile('{wav_path}'); "
            f"$s.Speak('{text.replace(chr(39), chr(39)*2)}'); "
            "$s.Dispose()"
        )
        subprocess.run(["powershell", "-NoProfile", "-Command", ps], check=True)
        x = dsp.decode(wav_path, RATE)
        # Trim leading/trailing silence cleanly.
        thr = max(0.01, float(np.max(np.abs(x))) * 0.035)
        nz = np.where(np.abs(x) > thr)[0]
        if len(nz):
            x = x[max(0, nz[0] - int(0.02 * RATE)) : min(len(x), nz[-1] + int(0.06 * RATE))]
        # Authentic Indian railway station PA loudspeaker filtering: high-pass 260 Hz, gentle rolloff 4 kHz, subtle 55 ms hall reflection.
        x = dsp.highpass(x, 260.0, RATE)
        spec = np.fft.rfft(x.astype(np.float64))
        bins = np.fft.rfftfreq(len(x), 1 / RATE)
        lp = np.clip(1.0 - (bins - 3400.0) / 1400.0, 0.12, 1.0)
        x = np.fft.irfft(spec * lp, len(x))
        delay = int(0.055 * RATE)
        if len(x) > delay * 2:
            tail = np.zeros(len(x) + delay, dtype=np.float64)
            tail[: len(x)] += x
            tail[delay:] += x * 0.18
            x = tail
        y, note = se.normalise(se.fade(x, 0.008, 0.08), target_lufs=-16.0, peak=0.72)
        dsp.write_ogg(out_ogg, y, RATE, quality=2)
        return y, note


def _update_licenses(new_synth_rows):
    with open(LICENSES, "r", encoding="utf-8") as fh:
        text = fh.read()
    end_marker = "<!-- audio_synthetic:end -->"
    paths = {r[0] for r in new_synth_rows}
    out = []
    for ln in text.splitlines():
        if any(ln.startswith(f"| `{p}` |") for p in paths):
            continue
        if ln.strip() == end_marker:
            for path, what, src, lic in new_synth_rows:
                out.append(f"| `{path}` | {what} | {src} | {lic} |")
        out.append(ln)
    with open(LICENSES, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out) + ("\n" if text.endswith("\n") else ""))


def main():
    manifest = json.load(open(MANIFEST, encoding="utf-8"))
    files = manifest["files"]
    synth_rows = []

    specs = [
        ("rail.announce.sr", "assets/audio/synthetic/rail_announce_sr.ogg", "Southern Railway 4-note station PA chime", _synth_sr_chime),
        ("rail.horn.sr", "assets/audio/synthetic/rail_horn_sr.ogg", "South Indian EMU dual-tone railway horn", _synth_sr_horn),
    ]
    for pid, rel, what, fn in specs:
        abs_p = os.path.join(ROOT, rel)
        y, norm_note = fn()
        dsp.write_ogg(abs_p, y, RATE, quality=3)
        m = dsp.measure(abs_p)
        files[pid] = {
            "category": "rail",
            "loop": False,
            "what": what,
            "source": "synth",
            "licence": "CC0-1.0",
            "author": "Chennai Open World project (tools/audio/add_sr_rail_sfx.py)",
            "kind": "",
            "path": "res://" + rel,
            "edits": "Synthesised at 22.05 kHz mono, normalised -16 LUFS, OGG Vorbis q3",
            "normalised": _norm_label(m, norm_note),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        synth_rows.append((rel, f"{what} (`{pid}`)", "Original, synthesised by `tools/audio/add_sr_rail_sfx.py` (**synthetic**)", "**CC0-1.0**, original work for the project"))

    announcements = [
        ("rail.dest.beach", "assets/audio/synthetic/rail_dest_beach.ogg", "Station PA announcement: train to Chennai Beach", "Attention passengers. The suburban local train to Chennai Beach is arriving shortly."),
        ("rail.dest.tambaram", "assets/audio/synthetic/rail_dest_tambaram.ogg", "Station PA announcement: train to Tambaram", "May I have your attention please. The E M U local train to Tambaram is arriving on the platform."),
        ("rail.dest.central", "assets/audio/synthetic/rail_dest_central.ogg", "Station PA announcement: train to Chennai Central", "May I have your attention please. The train to Chennai Central is arriving shortly."),
        ("rail.dest.chengalpattu", "assets/audio/synthetic/rail_dest_chengalpattu.ogg", "Station PA announcement: train to Chengalpattu", "Attention passengers. The suburban train to Chengalpattu Junction is arriving shortly."),
        ("rail.dest.arakkonam", "assets/audio/synthetic/rail_dest_arakkonam.ogg", "Station PA announcement: train to Arakkonam", "Attention passengers. The suburban train to Arakkonam is arriving shortly."),
        ("rail.dest.gummidipoondi", "assets/audio/synthetic/rail_dest_gummidipoondi.ogg", "Station PA announcement: train to Gummidipoondi", "Attention passengers. The suburban train to Gummidipoondi is arriving shortly."),
        ("rail.dest.mrts", "assets/audio/synthetic/rail_dest_mrts.ogg", "Station PA announcement: MRTS Velachery / St. Thomas Mount", "Attention passengers. The M R T S train towards Velachery and Saint Thomas Mount is arriving."),
        ("rail.dest.metro", "assets/audio/synthetic/rail_dest_metro.ogg", "Chennai Metro platform arrival announcement", "Welcome to Chennai Metro. The train towards Airport and Central Metro is arriving."),
        ("rail.dest.express", "assets/audio/synthetic/rail_dest_express.ogg", "Station PA announcement: Southern Railway express train", "May I have your attention please. The Southern Railway express train is arriving at the platform."),
        ("rail.dest.depart", "assets/audio/synthetic/rail_dest_depart.ogg", "Train departure announcement: doors closing, next station", "Doors closing. Please stand clear of the doors. Next station ahead."),
    ]
    for pid, rel, what, spoken in announcements:
        abs_p = os.path.join(ROOT, rel)
        y, norm_note = _tts_pa_ogg(spoken, abs_p)
        m = dsp.measure(abs_p)
        files[pid] = {
            "category": "rail",
            "loop": False,
            "what": what,
            "source": "synth",
            "licence": "CC0-1.0",
            "author": "Chennai Open World project (tools/audio/add_sr_rail_sfx.py)",
            "kind": "",
            "path": "res://" + rel,
            "edits": "Generated PA speech, 260-3800 Hz station bandpass, hall echo, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q2",
            "normalised": _norm_label(m, norm_note),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        synth_rows.append((rel, f"{what} (`{pid}`)", "Original, generated by `tools/audio/add_sr_rail_sfx.py` (**synthetic**)", "**CC0-1.0**, original work for the project"))

    with open(MANIFEST, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    _update_licenses(synth_rows)
    print(f"Generated {len(synth_rows)} South Indian Railway SFX & destination announcements.")


if __name__ == "__main__":
    main()
