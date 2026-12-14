#!/usr/bin/env python3
"""Measures the shipped sound files again, from scratch, and compares them with the manifest
(decision G-371): the stored `metrics` are what the GDScript tests hold to their limits, so they
must be what the files really are. Needs ffmpeg and numpy.

    python3 godot-chennai/tools/audio/test_audio_files.py
"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import audio_dsp as dsp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MANIFEST = json.load(open(os.path.join(ROOT, "assets", "audio", "manifest.json"), encoding="utf-8"))["files"]


class AudioFiles(unittest.TestCase):
    def rows(self):
        for pid, row in MANIFEST.items():
            if "metrics" in row:
                yield pid, row

    def test_stored_measurements_are_what_the_files_measure(self):
        n = 0
        for pid, row in self.rows():
            now = dsp.measure(os.path.join(ROOT, row["path"].replace("res://", "")))
            m = row["metrics"]
            self.assertEqual(now["sha256"], m["sha256"], pid + ": file changed since measured (run measure_manifest.py)")
            for k, tol in (("rms_db", 0.1), ("peak_db", 0.1), ("lufs", 0.2), ("loop_jump", 0.1)):
                self.assertAlmostEqual(now[k], m[k], delta=tol, msg="%s %s" % (pid, k))
            n += 1
        self.assertGreater(n, 25)

    def test_limits(self):
        for pid, row in self.rows():
            m = row["metrics"]
            self.assertEqual(m["channels"], 1, pid + " is mono")
            self.assertLessEqual(m["peak_db"], -1.0, pid + " clips")
            if row.get("loop"):
                self.assertLessEqual(m["loop_jump"], 5.0, pid + " clicks at the loop point")
            if row.get("normalised", "").startswith("-16 LUFS") and "peak limited" not in row["normalised"]:
                self.assertAlmostEqual(m["lufs"], -16.0, delta=3.0, msg=pid)

    def test_every_phase6_file_is_listed_in_the_licence_table(self):
        with open(os.path.join(ROOT, "assets", "LICENSES.md"), encoding="utf-8") as fh:
            text = fh.read()
        for pid, row in MANIFEST.items():
            rel = row["path"].replace("res://", "")
            if "/rec/" in rel or "/synthetic/" in rel:
                self.assertIn("`%s`" % rel, text, pid)
            self.assertTrue(row["licence"].startswith(("CC0", "CC-BY", "Public domain")), pid)
            for bad in ("-SA", "-NC", "-ND"):
                self.assertNotIn(bad, row["licence"], pid)


def engine(cycle_hz, firings, amps, ring_hz, seconds=2.0, seed=1, rate=dsp.RATE):
    """A synthetic engine: `firings` exhaust pulses per cycle, each a decaying ring at ring_hz, the
    cylinders' strengths `amps` (alike: lines only on firing harmonics; unalike: on every cycle
    order), a little noise."""
    import numpy as np
    n = int(seconds * rate)
    t = np.arange(int(0.08 * rate)) / rate
    out = np.zeros(n + len(t))
    period = rate / (cycle_hz * firings)
    j = 0
    while j * period < n:
        a = int(round(j * period))
        out[a:a + len(t)] += amps[j % len(amps)] * np.exp(-t * 45.0) * np.sin(2 * np.pi * ring_hz[j % len(ring_hz)] * t)
        j += 1
    rng = np.random.default_rng(seed)
    return (out[:n] + 0.01 * rng.standard_normal(n)).astype(np.float32)


# Six cylinders that all sound a little different (strength and ring), as a real engine's do.
UNEVEN = [1.0, 0.55, 0.8, 0.6, 0.9, 0.5]
RINGS = [72.0, 64.0, 70.0, 66.0, 75.0, 62.0]


class EngineNote(unittest.TestCase):
    """The firing-note estimator the recordings are cut with (decision G-85, re-measured)."""

    def test_even_engine_repeats_every_firing(self):
        # A four-cylinder whose cylinders sound alike at 700 rpm: firing 23.33 Hz, lines on its multiples.
        x = engine(700 / 120, 4, [1.0], [180.0])
        hz, repeat, firings = dsp.engine_note(x, 15, 40, 4)
        self.assertAlmostEqual(hz, 23.333, delta=0.25)
        self.assertEqual(firings, 1)

    def test_uneven_six_repeats_every_cycle_and_its_strong_high_lines_do_not_fool_it(self):
        # A bus-like six at 526 rpm whose cylinders differ, so every cycle order has a line and the
        # strongest sit at 2.5-3 x the 26.3 Hz firing note (as the MAN SG 220's idle).
        x = engine(526 / 120, 6, UNEVEN, RINGS, seconds=3.0)
        hz, repeat, firings = dsp.engine_note(x, 20, 40, 6)
        self.assertAlmostEqual(hz, 26.3, delta=0.26)
        self.assertAlmostEqual(repeat, 4.383, delta=0.05)
        self.assertEqual(firings, 6)
        # The comb is not fooled an octave either way over a wide search.
        self.assertAlmostEqual(dsp.line_spacing(x, 2.0, 30.0), 4.383, delta=0.05)

    def test_cylinders_alike_in_pairs_repeat_every_two_firings(self):
        x = engine(526 / 120, 6, [1.0, 0.55], [72.0, 64.0], seconds=3.0)
        hz, repeat, firings = dsp.engine_note(x, 20, 35, 6)
        self.assertAlmostEqual(hz, 26.3, delta=0.26)
        self.assertEqual(firings, 2)

    def test_a_band_that_fits_two_notes_is_refused(self):
        x = engine(526 / 120, 6, UNEVEN, RINGS, seconds=3.0)
        with self.assertRaises(ValueError):
            dsp.engine_note(x, 10, 40, 6)  # 13.15 and 26.3 Hz both fit

    def test_retime_raises_the_firing_rate_not_the_resonances(self):
        import numpy as np
        x = engine(526 / 120, 6, UNEVEN, RINGS, seconds=3.0)
        hz, repeat, firings = dsp.engine_note(x, 20, 40, 6)
        y, repeat = dsp.loop(x, 0.5, 1.2, repeat)
        z, repeat2 = dsp.retime(y, repeat, firings, 2.0, 1.0)
        self.assertAlmostEqual(repeat2, 2 * repeat, delta=0.01 * repeat)
        tiled = np.tile(z, 3)
        hz2, _, firings2 = dsp.engine_note(tiled, 2 * 20, 2 * 40, 6)
        self.assertAlmostEqual(hz2, 2 * hz, delta=0.01 * hz)
        self.assertEqual(firings2, 6)
        self.assertLess(dsp.loop_jump(z), 5.0)

        def centroid(s):
            s = np.tile(np.asarray(s, dtype=np.float64), 3)
            spec = np.abs(np.fft.rfft(s * np.hanning(len(s)))) ** 2
            f = np.fft.rfftfreq(len(s), 1 / dsp.RATE)
            keep = (f > 20) & (f < 2000)
            return float((spec[keep] * f[keep]).sum() / spec[keep].sum())
        # Re-timed: the rings stay where they were; played twice as fast: they go up an octave.
        self.assertLess(abs(centroid(z) / centroid(y) - 1.0), 0.25)
        self.assertGreater(centroid(dsp.resample(np.tile(y, 2), 2.0)) / centroid(y), 1.6)


if __name__ == "__main__":
    unittest.main()
