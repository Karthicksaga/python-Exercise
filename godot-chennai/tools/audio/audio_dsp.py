"""Small DSP helpers for the recording pipeline (decision G-85): decode with ffmpeg, measure an
engine's firing frequency over time, cut loops on whole firing periods with a crossfaded wrap,
and match loudness. numpy only."""
import os
import subprocess

import numpy as np

RATE = 22050


def decode(path, rate=RATE):
    """Mono float32 samples of any file ffmpeg reads (opus, ogg, wav, mp3)."""
    raw = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(rate),
                          "-f", "f32le", "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def lowpass(x, hz, rate=RATE):
    """Brick-wall low-pass by FFT (for pitch analysis only)."""
    spec = np.fft.rfft(np.asarray(x, dtype=np.float64))
    spec[int(len(spec) * hz / (rate / 2)):] = 0
    return np.fft.irfft(spec, len(x))


def line_spacing(x, lo, hi, rate=RATE, step=0.001):
    """The spacing (Hz) between lo and hi of the comb of spectral lines that best explains `x`: the
    frequency at which the whole sound repeats. An engine's lines sit on whole multiples of its cycle
    (one cycle = two turns of a four-stroke) and, when every cylinder sounds alike, only on multiples
    of the firing note. Real recordings often have their strongest line at a high order (a city bus at
    idle: 2.5 and 3 x the firing note, the firing note itself 30 dB down), which a plain
    autocorrelation mistakes for the note; the comb counts every line.

    Method: log-magnitude spectrum (Hann, zero-padded), its slow trend (the exhaust's resonances)
    removed, then for each candidate spacing s the mean of that over frequency weighted by
    cos(2 pi f / s): +1 on every whole multiple of s, -1 half-way between. Half the true spacing puts
    half its +1s on the gaps between lines (noise, below the trend), and twice the spacing puts -1s on
    the odd lines, so the true spacing scores highest. Log magnitude (not power) so many middling
    lines outvote one strong one."""
    x = np.asarray(x, dtype=np.float64)
    n = len(x)
    nfft = 1 << int(np.ceil(np.log2(n * 4)))
    mag = np.abs(np.fft.rfft((x - x.mean()) * np.hanning(n), nfft))
    f = np.fft.rfftfreq(nfft, 1 / rate)
    fmin, fmax = lo * 0.5, min(rate * 0.45, max(300.0, hi * 12.0))
    keep = (f >= fmin) & (f <= fmax)
    f, level = f[keep], 20 * np.log10(mag[keep] + 1e-12)
    # Remove the trend with a moving average a few spacings wide (wider than the largest candidate).
    width = max(3, int(max(3.0 * hi, 30.0) / (f[1] - f[0])) | 1)
    trend = np.convolve(np.pad(level, width // 2, mode="edge"), np.ones(width) / width, mode="valid")
    d = np.clip(level - trend, -20.0, 40.0)
    cands = lo * np.exp(np.arange(0.0, np.log(hi / lo) + step, step))
    scores = np.array([np.mean(d * np.cos(2 * np.pi * f / c)) for c in cands])
    i = int(np.argmax(scores))
    if 0 < i < len(scores) - 1:
        a, b, c = scores[i - 1], scores[i], scores[i + 1]
        den = a - 2 * b + c
        return float(cands[i] * np.exp(step * (0.5 * (a - c) / den if den != 0 else 0.0)))
    return float(cands[i])


def divisors(n):
    return [k for k in range(1, n + 1) if n % k == 0]


def engine_note(x, lo, hi, firings_per_cycle=1, rate=RATE):
    """The firing note between lo and hi Hz and how the sound repeats: (firing_hz, repeat_hz,
    firings_per_repeat). The sound repeats at its line spacing (`line_spacing`); that is the firing
    note itself when every cylinder sounds alike, or a whole fraction of it (a cycle repeats every
    `firings_per_cycle` firings: the cylinder count for a four-stroke). Exactly one of those must
    lie in [lo, hi], else the band is too wide to tell them apart and this raises."""
    k = int(firings_per_cycle)
    s = line_spacing(x, lo / k, hi, rate)
    fits = [(s * m, m) for m in divisors(k) if lo <= s * m <= hi]
    if len(fits) != 1:
        raise ValueError("lines %.2f Hz apart: firing note %s in %.1f-%.1f Hz; narrow the band" % (s, [round(s * m, 2) for m in divisors(k)], lo, hi))
    return fits[0][0], s, fits[0][1]


def firing_hz(x, lo, hi, rate=RATE, firings_per_cycle=1):
    """The engine's firing note between lo and hi Hz (see `engine_note`)."""
    return engine_note(x, lo, hi, firings_per_cycle, rate)[0]


def autocorrelation_hz(x, lo, hi, rate=RATE):
    """The strongest periodicity between lo and hi Hz by autocorrelation (the shortest period within
    10 % of the best). Fooled by an engine whose strongest line is a high order; kept for comparison."""
    x = x - x.mean()
    n = len(x)
    spec = np.fft.rfft(x, 2 * n)
    ac = np.fft.irfft(spec * np.conj(spec))[:n]
    lags = np.arange(int(rate / hi), min(n - 1, int(rate / lo)) + 1)
    if len(lags) == 0:
        return 0.0
    # Normalised, and the shortest period within 10 % of the best (no octave slips on a strong
    # second harmonic or an engine's half-order beat).
    ac = ac / max(1e-12, ac[0])
    peak = ac[lags].max()
    best = lags[np.argmax(ac[lags])]
    for lag in lags[1:-1]:
        if ac[lag] >= 0.9 * peak and ac[lag] >= ac[lag - 1] and ac[lag] >= ac[lag + 1]:
            best = lag
            break
    # Parabolic refinement.
    if 1 <= best < n - 1:
        a, b, c = ac[best - 1], ac[best], ac[best + 1]
        d = (a - c) / (2 * (a - 2 * b + c)) if (a - 2 * b + c) != 0 else 0.0
        return rate / (best + d)
    return rate / best


def track(x, lo, hi, window=1.0, hop=0.5, rate=RATE):
    """[(time, line spacing Hz, rms)] through a recording, to find steady stretches: the spacing
    holds within a percent or so window after window where the engine is steady and wanders at
    random where it is not (a one-second window resolves lines a few hertz apart)."""
    out = []
    w, h = int(window * rate), int(hop * rate)
    for s in range(0, max(1, len(x) - w), h):
        seg = x[s:s + w]
        out.append((s / rate, line_spacing(seg, lo, hi, rate), float(np.sqrt(np.mean(seg ** 2)))))
    return out


def loop(x, start, length, hz, rate=RATE, fade=0.03):
    """A loop of a whole number of firing periods from `start` s, about `length` s long, its first
    `fade` s crossfaded (equal power) with what follows the end so the wrap is seamless.
    Returns (samples, exact_hz)."""
    periods = max(2, round(length * hz))
    n = int(round(periods * rate / hz))
    f = min(n // 4, int(fade * rate))
    s = int(start * rate)
    seg = x[s:s + n + f].astype(np.float64)
    if len(seg) < n + f:
        raise ValueError("segment runs past the end of the recording")
    out = seg[:n].copy()
    t = np.arange(f) / f
    out[:f] = seg[:f] * np.sin(t * np.pi / 2) + seg[n:n + f] * np.cos(t * np.pi / 2)
    return out.astype(np.float32), periods * rate / n


def firing_phase(y, firing_period):
    """Where in a firing period the exhaust pulses of a loop land (samples from 0): the loop's
    rectified, high-passed sound folded on the firing period, its peak."""
    n = len(y)
    spec = np.fft.rfft(np.asarray(y, dtype=np.float64))
    f = np.fft.rfftfreq(n, 1 / RATE)
    env = np.abs(np.fft.irfft(spec * np.clip((f - 100.0) / 100.0, 0.0, 1.0), n))
    bins = max(8, int(firing_period))
    phase = (np.arange(n) % firing_period) / firing_period
    folded = np.bincount((phase * bins).astype(int) % bins, weights=env, minlength=bins)
    k = max(1, bins // 16)
    folded = np.convolve(np.concatenate([folded[-k:], folded, folded[:k]]), np.ones(2 * k + 1), mode="valid")
    return float(np.argmax(folded)) / bins * firing_period


def retime(y, repeat_hz, firings, factor, seconds=None, rate=RATE):
    """A loop's engine run `factor` times faster without raising its resonances: each firing of the
    loop (`y` repeats every `firings` firings at `repeat_hz`) is cut out with a Hann window two new
    firing periods long, centred on its exhaust pulse, and laid down at the new spacing
    (pitch-synchronous overlap-add), in the same cylinder order, into a circular buffer (so the
    wrap is exact). Playing a recording faster raises its pitch and its resonances together (a bus
    at 3x sounds like a scooter); this raises only the firing rate, as a real engine does.
    Returns (samples, exact repeat_hz). `seconds`: about how long the new loop is (default the old
    length)."""
    y = np.asarray(y, dtype=np.float64)
    n = len(y)
    period = rate / (repeat_hz * firings)
    m_src = int(round(n / period))
    new_period = period / factor
    reps = max(1, int(round((seconds or n / rate) * repeat_hz * factor)))
    m_out = reps * firings
    length = int(round(m_out * new_period))
    new_period = length / m_out
    phase = firing_phase(y, period)
    half = new_period
    t = np.arange(-int(np.ceil(half)), int(np.ceil(half)) + 1)
    out = np.zeros(length)
    for j in range(m_out):
        src = phase + (j % m_src) * period
        dst = phase / factor + j * new_period
        # Grain from the source (circular, sub-sample) and its window, both centred on the pulse.
        frac_dst = dst - np.floor(dst)
        pos = t - frac_dst
        w = np.where(np.abs(pos) < half, 0.5 + 0.5 * np.cos(np.pi * pos / half), 0.0)
        grain = np.interp((src + pos) % n, np.arange(n + 1), np.append(y, y[0])) * w
        idx = (int(np.floor(dst)) + t) % length
        np.add.at(out, idx, grain)
    return out.astype(np.float32), rate / (length / reps)


def one_shot(x, start, length, rate=RATE, fade_in=0.005, fade_out=0.05):
    s = int(start * rate)
    out = x[s:s + int(length * rate)].astype(np.float64).copy()
    a, b = int(fade_in * rate), int(fade_out * rate)
    if a:
        out[:a] *= np.linspace(0, 1, a)
    if b:
        out[-b:] *= np.linspace(1, 0, b)
    return out.astype(np.float32)


def rms(x):
    return float(np.sqrt(np.mean(np.asarray(x, dtype=np.float64) ** 2))) if len(x) else 0.0


def match_rms(x, target, peak=0.89):
    """Scale to the target RMS, but never past `peak` (-1 dBFS)."""
    r = rms(x)
    if r <= 0:
        return x
    g = min(target / r, peak / max(1e-9, float(np.max(np.abs(x)))))
    return (x * g).astype(np.float32)


def write_wav(path, x, rate=RATE):
    import wave
    pcm = np.clip(np.round(np.asarray(x) * 32767), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm.tobytes())


def write_ogg(path, x, rate=RATE, quality=3):
    pcm = np.asarray(x, dtype="<f4").tobytes()
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(quality), path], input=pcm, check=True)


def resample(x, factor):
    """Plays `x` at `factor` x speed (factor < 1: slower and lower), linear interpolation."""
    n = int(len(x) / factor)
    pos = np.arange(n) * factor
    return np.interp(pos, np.arange(len(x)), x).astype(np.float32)


def lufs(path):
    """Integrated loudness (ITU BS.1770, ffmpeg's ebur128) of a file, LUFS; -70 for silence."""
    r = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", "ebur128", "-f", "null", "-"], capture_output=True, text=True)
    last = [ln for ln in r.stderr.splitlines() if ln.strip().startswith("I:")]
    return float(last[-1].split()[1]) if last else -70.0


def loop_jump(x):
    """How big the step across the loop point is against an ordinary step: |x[0] - x[-1]| over the
    RMS of the sample-to-sample differences (about 1 for a clean wrap, tens for a click)."""
    d = np.diff(np.asarray(x, dtype=np.float64))
    typical = float(np.sqrt(np.mean(d ** 2)))
    return float(abs(x[0] - x[-1]) / max(1e-9, typical))


def measure(path):
    """What the tests and the manifest record about a shipped file, measured on the decoded file:
    {rms_db, peak_db, lufs, loop_jump}."""
    import hashlib
    x = decode(path)
    peak = float(np.max(np.abs(x))) if len(x) else 0.0
    ch = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=channels", "-of", "csv=p=0", path],
                        capture_output=True, text=True).stdout.strip()
    with open(path, "rb") as fh:
        sha = hashlib.sha256(fh.read()).hexdigest()
    return {"channels": int(ch or 0), "sha256": sha, "bytes": os.path.getsize(path), "rms_db": round(20 * float(np.log10(max(1e-9, rms(x)))), 2), "peak_db": round(20 * float(np.log10(max(1e-9, peak))), 2),
            "lufs": round(lufs(path), 2), "loop_jump": round(loop_jump(x), 2)}


def highpass(x, hz, rate=RATE):
    """Removes everything under `hz` (a DC offset and rumble) by FFT, with a short ramp up."""
    spec = np.fft.rfft(np.asarray(x, dtype=np.float64))
    bins = np.fft.rfftfreq(len(x), 1 / rate)
    gain = np.clip((bins - hz * 0.5) / (hz * 0.5), 0.0, 1.0)
    return np.fft.irfft(spec * gain, len(x)).astype(np.float32)
