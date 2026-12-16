"""Generates the game's sound effects into assets/audio as 16-bit WAV files.

All sounds are synthesised from scratch (no samples), so they are free to use
for anything. Re-run after changing a recipe:

    python tools/generate_sfx.py

Requires numpy.
"""

from pathlib import Path
import wave

import numpy as np

RATE = 44100
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = np.random.default_rng(42)


# --- Building blocks ----------------------------------------------------------

def timeline(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(RATE * seconds))


def envelope(seconds, attack, decay_rate):
    """Fast linear attack, then exponential decay."""
    t = timeline(seconds)
    env = np.exp(-decay_rate * np.maximum(t - attack, 0.0))
    if attack > 0:
        env *= np.clip(t / attack, 0.0, 1.0)
    return env


def bandpass(signal, centre, q):
    """Two-pole resonant band-pass filter. `centre` may be an array (sweep)."""
    centre = np.broadcast_to(np.asarray(centre, dtype=float), signal.shape)
    out = np.zeros_like(signal)
    y1 = y2 = x1 = x2 = 0.0
    for i, x in enumerate(signal):
        w0 = 2.0 * np.pi * centre[i] / RATE
        alpha = np.sin(w0) / (2.0 * q)
        cos_w0 = np.cos(w0)
        a0 = 1.0 + alpha
        y = (alpha * x - alpha * x2 + 2.0 * cos_w0 * y1 - (1.0 - alpha) * y2) / a0
        x2, x1 = x1, x
        y2, y1 = y1, y
        out[i] = y
    return out


def lowpass(signal, cutoff):
    """Simple one-pole low-pass filter."""
    a = np.exp(-2.0 * np.pi * cutoff / RATE)
    out = np.zeros_like(signal)
    y = 0.0
    for i, x in enumerate(signal):
        y = (1.0 - a) * x + a * y
        out[i] = y
    return out


def highpass(signal, cutoff):
    """Simple one-pole high-pass filter (the signal minus its low end)."""
    return signal - lowpass(signal, cutoff)


def delayed(signal, seconds):
    """Starts `signal` later, keeping its length."""
    n = int(RATE * seconds)
    return np.concatenate([np.zeros(n), signal[: len(signal) - n]])


def metal(seconds, base, ratios, decays, amps):
    """Inharmonic ringing partials, like struck steel."""
    t = timeline(seconds)
    out = np.zeros_like(t)
    for ratio, decay, amp in zip(ratios, decays, amps):
        phase = rng.uniform(0, 2 * np.pi)
        out += amp * np.sin(2 * np.pi * base * ratio * t + phase) * np.exp(-decay * t)
    return out


def thump(seconds, start_hz, end_hz, decay):
    """A pitched-down sine: punches, body hits, drums."""
    t = timeline(seconds)
    freq = end_hz + (start_hz - end_hz) * np.exp(-t * 30.0)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase) * np.exp(-decay * t)


def pad(signal, seconds):
    out = np.zeros(int(RATE * seconds))
    out[: min(len(signal), len(out))] = signal[: len(out)]
    return out


def normalise(signal, peak=0.9):
    signal = signal - np.mean(signal)
    m = np.max(np.abs(signal))
    return signal if m == 0 else signal * (peak / m)


def fade_out(signal, seconds=0.02):
    n = min(len(signal), int(RATE * seconds))
    signal[-n:] *= np.linspace(1.0, 0.0, n)
    return signal


def save(name, signal, peak=0.9):
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    data = (fade_out(normalise(signal, peak)) * 32767).astype(np.int16)
    with wave.open(str(OUT_DIR / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())
    print(f"wrote {name}.wav ({len(data) / RATE:.2f}s)")


# --- Recipes ------------------------------------------------------------------

BAR_RATIOS = [1.0, 2.76, 5.40, 8.93, 13.34]


def whoosh(seconds, low, high, q):
    t = timeline(seconds)
    sweep = low + (high - low) * np.sin(np.pi * t / seconds) ** 2
    shape = np.sin(np.pi * t / seconds) ** 1.5
    return bandpass(noise(seconds), sweep, q) * shape


def clang(seconds, base, decay_scale, brightness):
    ring = metal(seconds, base, BAR_RATIOS,
                 [d * decay_scale for d in (6, 9, 13, 18, 24)],
                 [1.0, 0.7 * brightness, 0.5 * brightness, 0.3 * brightness, 0.2 * brightness])
    click = bandpass(noise(seconds), 4000, 1.5) * envelope(seconds, 0.0005, 90)
    return ring + 0.8 * click


def flesh_hit(seconds, weight):
    """A blade striking a body: a short cut, a wet slap, a deep thud and a
    squelchy tail. No ringing metal, so it can't be mistaken for a block.
    `weight` 0..1 goes from a quick cut to a heavy, crunching blow."""
    t = timeline(seconds)
    # The cut: a bright hiss that drops in pitch as the blade goes in.
    cut_centre = 2200 + (5500 - 1500 * weight) * np.exp(-t * 60.0)
    cut = bandpass(noise(seconds), cut_centre, 1.4) * envelope(seconds, 0.001, 55 - 20 * weight)
    # The slap of the impact on skin and cloth.
    slap = bandpass(noise(seconds), 650 - 150 * weight, 0.8) * envelope(seconds, 0.0008, 45 - 15 * weight)
    # The body taking the blow.
    body = thump(seconds, 170 - 40 * weight, 70 - 30 * weight, 18 - 9 * weight)
    # The wet tail: a resonant "vowel" sweeping down, with a lumpy texture.
    vowel = 300 + (1150 - 150 * weight) * np.exp(-t * 18.0)
    lumps = 0.5 + np.abs(lowpass(noise(seconds), 45)) * 6.0
    squelch = bandpass(noise(seconds), vowel, 4.5) * lumps
    squelch = delayed(squelch * envelope(seconds, 0.006, 14 - 6 * weight), 0.008)
    out = 0.5 * cut + 1.3 * slap + 0.75 * body + (1.0 + 0.3 * weight) * squelch
    # Heavy blows crunch: a few bone-like cracks in the first moment.
    for _ in range(int(weight * 9)):
        at = rng.uniform(0.0, 0.05)
        crack = bandpass(noise(0.02), rng.uniform(1400, 3200), 2.0) * envelope(0.02, 0.0005, 260)
        start = int(RATE * at)
        out[start:start + len(crack)] += 0.5 * weight * crack[: len(out) - start]
    return np.tanh(out * (1.4 + 1.2 * weight))


def make_all():
    # Sword swings.
    save("whoosh", whoosh(0.28, 500, 2200, 2.0), 0.6)
    save("whoosh_heavy", whoosh(0.45, 250, 1300, 2.5), 0.7)
    save("dodge", lowpass(noise(0.22), 900) * np.sin(np.pi * timeline(0.22) / 0.22), 0.5)
    save("feint", bandpass(noise(0.14), 5000, 3.0) * envelope(0.14, 0.01, 30), 0.45)

    # Steel on steel.
    save("block", clang(0.55, 520, 1.0, 0.8) + 0.6 * thump(0.55, 180, 90, 25), 0.85)
    parry = clang(1.1, 740, 0.45, 1.2) + 0.5 * clang(1.1, 1110, 0.6, 0.8)
    parry += 0.9 * thump(1.1, 220, 70, 14)
    parry += 0.25 * bandpass(noise(1.1), 7000, 2.0) * envelope(1.1, 0.002, 6)
    save("parry", parry, 0.95)

    # Blades hitting the body: fleshy, never metallic like a block.
    save("hit_light", flesh_hit(0.32, 0.0), 0.9)
    save("hit_heavy", flesh_hit(0.55, 1.0), 0.95)

    # Grabs and throws.
    grab = thump(0.3, 120, 70, 20) + 0.7 * lowpass(noise(0.3), 2500) * envelope(0.3, 0.005, 20)
    save("guard_break", grab, 0.8)
    t = 0.6
    throw = pad(whoosh(0.25, 300, 900, 2.0) * 0.5, t)
    landing = thump(0.35, 110, 40, 10) + 0.8 * lowpass(noise(0.35), 600) * envelope(0.35, 0.002, 12)
    start = int(RATE * 0.22)
    length = min(len(landing), len(throw) - start)
    throw[start:start + length] += landing[:length]
    save("throw", throw, 0.9)

    # Breathing hard when out of stamina.
    t = 0.7
    breath = bandpass(noise(t), 1200, 1.2) * np.sin(np.pi * timeline(t) / t) ** 2
    save("exhausted", breath, 0.4)

    # Round flow.
    gong = metal(3.0, 98, [1.0, 2.0, 2.76, 4.1, 5.4, 6.8],
                 [0.8, 1.2, 1.6, 2.2, 3.0, 4.0], [1.0, 0.6, 0.5, 0.35, 0.25, 0.15])
    gong += 0.6 * thump(3.0, 120, 60, 3)
    save("gong", gong * envelope(3.0, 0.004, 0.2), 0.8)
    drum = thump(1.0, 120, 50, 5) + 0.5 * lowpass(noise(1.0), 400) * envelope(1.0, 0.002, 8)
    save("round_end", drum, 0.85)

    # Menu ticks.
    save("ui_click", metal(0.08, 1800, [1.0, 2.4], [60, 90], [1.0, 0.4]), 0.5)
    save("ui_move", metal(0.05, 2600, [1.0], [120], [1.0]), 0.3)


if __name__ == "__main__":
    make_all()
