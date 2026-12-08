#!/usr/bin/env python3
"""Processes downloaded CC0/CC-BY vocal & fire recordings plus crisp combat/fire bursts into mono 22050 Hz OGGs and registers them in manifest.json and LICENSES.md."""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_dsp as dsp  # noqa: E402
import synth_extras as se  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CACHE = os.path.join(ROOT, "tools", "audio", "cache", "gta_sfx")
MANIFEST = os.path.join(ROOT, "assets", "audio", "manifest.json")
LICENSES = os.path.join(ROOT, "assets", "LICENSES.md")
RATE = dsp.RATE


def _norm_label(metrics, norm_note):
    return "RMS matched" if float(metrics.get("lufs", -70.0)) <= -60.0 else norm_note


def _peak_safe_norm(y, target_lufs=-16.0, peak=0.70):
    y, flag = se.normalise(y, target_lufs=target_lufs, peak=peak)
    return y, ("-16 LUFS, peak limited" if flag else "-16 LUFS")


def _extract_grunt_segments(wav_path, count=5):
    x = dsp.highpass(dsp.decode(wav_path, RATE), 65.0, RATE)
    win = int(RATE * 0.04)
    rms = np.sqrt(np.convolve(x * x, np.ones(win) / win, mode="same"))
    thr = max(0.02, float(rms.max()) * 0.10)
    active = rms > thr
    raw_segs = []
    in_seg = False
    s0 = 0
    step = int(RATE * 0.01)
    for i in range(0, len(active), step):
        if active[i] and not in_seg:
            s0 = i
            in_seg = True
        elif not active[i] and in_seg:
            dur = (i - s0) / RATE
            if 0.22 <= dur <= 1.2:
                raw_segs.append((s0, i))
            in_seg = False
    # Pick well-separated segments with highest peak energy.
    scored = []
    for a, b in raw_segs:
        pad_a = max(0, a - int(0.03 * RATE))
        pad_b = min(len(x), b + int(0.08 * RATE))
        seg = x[pad_a:pad_b]
        scored.append((float(np.max(np.abs(seg))), seg))
    scored.sort(key=lambda item: -item[0])
    chosen = [seg for _, seg in scored[:count]]
    if len(chosen) < count:
        raise RuntimeError(f"Only found {len(chosen)} grunt segments in {wav_path}")
    return chosen


def _band_noise(seconds, lo, hi, seed):
    return se.periodic_noise(seconds, lo, hi, slope=0.3, seed=seed)


def _synth_kick():
    dur = 0.26
    t = se.t_axis(dur)
    # Fast whip air swoosh -> chest/body punch thump.
    sweep = _band_noise(dur, 350.0, 2600.0, seed=71) * np.exp(-t / 0.06) * 0.45
    thump_f = 155.0 * np.exp(-t / 0.035) + 52.0
    thump = np.sin(2.0 * np.pi * np.cumsum(thump_f) / RATE) * np.exp(-t / 0.085) * 0.9
    y = se.fade(sweep + thump, 0.002, 0.04)
    return _peak_safe_norm(y, target_lufs=-16.0, peak=0.72)


def _synth_block():
    dur = 0.18
    t = se.t_axis(dur)
    crack = _band_noise(dur, 400.0, 3200.0, seed=73) * np.exp(-t / 0.018) * 0.65
    thud = np.sin(2.0 * np.pi * (120.0 * np.exp(-t / 0.025) + 75.0) * t) * np.exp(-t / 0.045) * 0.8
    y = se.fade(crack + thud, 0.001, 0.03)
    return _peak_safe_norm(y, target_lufs=-17.0, peak=0.72)


def _synth_dodge():
    dur = 0.24
    t = se.t_axis(dur)
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 1.4
    whoosh = _band_noise(dur, 260.0, 1800.0, seed=79) * env * 0.75
    y = se.fade(whoosh, 0.006, 0.04)
    return _peak_safe_norm(y, target_lufs=-18.0, peak=0.70)


def _synth_fire_burst():
    dur = 0.95
    t = se.t_axis(dur)
    # Ignition thump -> turbulent low fireball roar -> high crackle tail.
    boom_f = 95.0 * np.exp(-t / 0.12) + 38.0
    boom = np.sin(2.0 * np.pi * np.cumsum(boom_f) / RATE) * np.exp(-t / 0.22) * 0.85
    roar = _band_noise(dur, 120.0, 1100.0, seed=83) * np.exp(-t / 0.34) * 0.80
    rng = np.random.default_rng(89)
    crackle_imp = (rng.random(len(t)) > 0.992).astype(np.float64) * rng.uniform(0.3, 1.0, len(t))
    crackle = np.convolve(crackle_imp, np.exp(-np.arange(140) / 18.0), mode="same") * 0.55
    crackle *= np.exp(-t / 0.55)
    y = se.fade(boom + roar + crackle, 0.002, 0.14)
    return _peak_safe_norm(y, target_lufs=-15.5, peak=0.74)


def _update_licenses(new_rec_rows, new_synth_rows):
    with open(LICENSES, "r", encoding="utf-8") as fh:
        text = fh.read()
    for rows, end_marker in ((new_rec_rows, "<!-- audio_recordings:end -->"), (new_synth_rows, "<!-- audio_synthetic:end -->")):
        if not rows:
            continue
        lines = text.splitlines()
        out = []
        # Replace any prior rows for these exact files so re-running is idempotent.
        paths = {r[0] for r in rows}
        for ln in lines:
            if any(ln.startswith(f"| `{p}` |") for p in paths):
                continue
            if ln.strip() == end_marker:
                for path, what, src, lic in rows:
                    out.append(f"| `{path}` | {what} | {src} | {lic} |")
            out.append(ln)
        text = "\n".join(out) + ("\n" if text.endswith("\n") else "")
    with open(LICENSES, "w", encoding="utf-8") as fh:
        fh.write(text)


def main():
    manifest = json.load(open(MANIFEST, encoding="utf-8"))
    files = manifest["files"]
    rec_rows = []
    synth_rows = []

    # 1. NPC vocal pain grunts (CC0-1.0)
    grunt_wav = os.path.join(CACHE, "dl", "grunts-male-death-and-pain_death_pain_grunts.wav")
    grunts = _extract_grunt_segments(grunt_wav, count=5)
    for idx, seg in enumerate(grunts):
        rel = f"assets/audio/rec/npc_pain_{idx}.ogg"
        abs_p = os.path.join(ROOT, rel)
        y = se.fade(seg, 0.004, 0.04)
        y, norm_note = _peak_safe_norm(y, target_lufs=-16.0, peak=0.70)
        dsp.write_ogg(abs_p, y, RATE, quality=3)
        m = dsp.measure(abs_p)
        files[f"npc.pain.{idx}"] = {
            "category": "npc",
            "loop": False,
            "what": f"NPC melee/collision pain grunt {idx}",
            "source": "recording",
            "licence": "CC0-1.0",
            "author": "thebardofblasphemy (OpenGameArt)",
            "url": "https://opengameart.org/content/grunts-male-death-and-pain",
            "original": "death pain grunts.wav",
            "kind": "",
            "path": "res://" + rel,
            "edits": "Extracted vocal segment, high-pass 65 Hz, fades, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q3",
            "normalised": _norm_label(m, norm_note),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        rec_rows.append((rel, f"NPC pain grunt (`npc.pain.{idx}`)", "death pain grunts.wav, by thebardofblasphemy (https://opengameart.org/content/grunts-male-death-and-pain)", "**CC0-1.0**"))

    # 2. NPC panic shouts/screams (CC0-1.0)
    screams_dir = os.path.join(CACHE, "slightscreams")
    scream_picks = ["slightscream-01.flac", "slightscream-03.flac", "slightscream-06.flac", "slightscream-10.flac", "slightscream-14.flac"]
    for idx, fname in enumerate(scream_picks):
        fpath = os.path.join(screams_dir, fname)
        x = dsp.highpass(dsp.decode(fpath, RATE), 80.0, RATE)
        # Trim silence head/tail.
        thr = max(0.015, float(np.max(np.abs(x))) * 0.05)
        nz = np.where(np.abs(x) > thr)[0]
        if len(nz):
            x = x[max(0, nz[0] - int(0.02 * RATE)):min(len(x), nz[-1] + int(0.06 * RATE))]
        y = se.fade(x, 0.004, 0.04)
        y, norm_note = _peak_safe_norm(y, target_lufs=-16.0, peak=0.70)
        rel = f"assets/audio/rec/npc_panic_{idx}.ogg"
        abs_p = os.path.join(ROOT, rel)
        dsp.write_ogg(abs_p, y, RATE, quality=3)
        m = dsp.measure(abs_p)
        files[f"npc.panic.{idx}"] = {
            "category": "npc",
            "loop": False,
            "what": f"NPC pedestrian panic/hit shout {idx}",
            "source": "recording",
            "licence": "CC0-1.0",
            "author": "qubodup (OpenGameArt)",
            "url": "https://opengameart.org/content/15-vocal-male-strainhurtpainjump-sounds",
            "original": fname,
            "kind": "",
            "path": "res://" + rel,
            "edits": "Trimmed silence, high-pass 80 Hz, fades, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q3",
            "normalised": _norm_label(m, norm_note),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        rec_rows.append((rel, f"NPC panic shout (`npc.panic.{idx}`)", f"{fname}, by qubodup (https://opengameart.org/content/15-vocal-male-strainhurtpainjump-sounds)", "**CC0-1.0**"))

    # 3. Vehicle fire loop (CC-BY-3.0)
    fire_src = os.path.join(CACHE, "dl", "fire-loop_qubodupFireLoop.ogg")
    fx = dsp.highpass(dsp.decode(fire_src, RATE), 60.0, RATE)
    # Crossfade-wrap cleanly for seamless looping.
    fade_n = int(0.15 * RATE)
    if len(fx) > fade_n * 3:
        w = np.linspace(0.0, 1.0, fade_n)
        body = fx[:-fade_n].copy()
        body[:fade_n] = body[:fade_n] * w + fx[-fade_n:] * (1.0 - w)
        fx = body
    fy, norm_note = _peak_safe_norm(fx, target_lufs=-16.0, peak=0.68)
    rel = "assets/audio/rec/vehicle_fire_loop.ogg"
    abs_p = os.path.join(ROOT, rel)
    dsp.write_ogg(abs_p, fy, RATE, quality=3)
    m = dsp.measure(abs_p)
    files["vehicle.fire.loop"] = {
        "category": "vehicle",
        "loop": True,
        "what": "Crackling vehicle collision fire loop",
        "source": "recording",
        "licence": "CC-BY-3.0",
        "author": "qubodup (OpenGameArt)",
        "url": "https://opengameart.org/content/fire-loop",
        "original": "qubodupFireLoop.ogg",
        "kind": "",
        "path": "res://" + rel,
        "edits": "Crossfaded wrap, high-pass 60 Hz, mono 22.05 kHz, normalised -16 LUFS, OGG Vorbis q3",
        "normalised": norm_note,
        "rms": round(dsp.rms(fy), 5),
        "seconds": round(len(fy) / RATE, 2),
        "metrics": m,
    }
    rec_rows.append((rel, "Vehicle fire crackle loop (`vehicle.fire.loop`)", "qubodupFireLoop.ogg, by qubodup (https://opengameart.org/content/fire-loop)", "**CC-BY-3.0**"))

    # 4. Synthetic combat & fire-burst cues (CC0-1.0)
    synths = [
        ("cue.kick", "assets/audio/synthetic/cue_kick.ogg", "combat", "Martial-arts kick impact and swoosh", _synth_kick),
        ("cue.block", "assets/audio/synthetic/cue_block.ogg", "combat", "Melee block/parry forearm deflect", _synth_block),
        ("cue.dodge", "assets/audio/synthetic/cue_dodge.ogg", "combat", "Combat dodge air slip whoosh", _synth_dodge),
        ("vehicle.fire.burst", "assets/audio/synthetic/vehicle_fire_burst.ogg", "vehicle", "Vehicle crash fire ignition whoosh and pop", _synth_fire_burst),
    ]
    for pid, rel, cat, what, fn in synths:
        y, norm_note = fn()
        abs_p = os.path.join(ROOT, rel)
        dsp.write_ogg(abs_p, y, RATE, quality=3)
        m = dsp.measure(abs_p)
        files[pid] = {
            "category": cat,
            "loop": False,
            "what": what,
            "source": "synth",
            "licence": "CC0-1.0",
            "author": "Chennai Open World project (tools/audio/add_gta_sfx.py)",
            "kind": "",
            "path": "res://" + rel,
            "edits": "Synthesised at 22.05 kHz mono, normalised -16 LUFS, OGG Vorbis q3",
            "normalised": _norm_label(m, norm_note),
            "rms": round(dsp.rms(y), 5),
            "seconds": round(len(y) / RATE, 2),
            "metrics": m,
        }
        synth_rows.append((rel, f"{what} (`{pid}`)", "Original, synthesised by `tools/audio/add_gta_sfx.py` (**synthetic**)", "**CC0-1.0**, original work for the project"))

    with open(MANIFEST, "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=2)
        fh.write("\n")
    _update_licenses(rec_rows, synth_rows)
    print(f"Added/updated {len(rec_rows)} recorded and {len(synth_rows)} synthetic audio assets.")


if __name__ == "__main__":
    main()
