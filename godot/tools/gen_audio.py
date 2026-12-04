#!/usr/bin/env python3
"""HAFRIYAT sound generator.

Every sound in the game is synthesized here (ported from the WebAudio recipes of the web version)
and written as 16-bit mono WAV into assets/audio. Loops are rendered seamlessly (crossfaded).
usage: python3 tools/gen_audio.py <out dir>
"""
import math
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return rng.uniform(-1, 1, int(dur * SR))


def ramp_exp(n, a, b, t_end, dur):
    """frequency that ramps exponentially from a to b over t_end seconds, then holds."""
    t = t_axis(dur)
    k = np.clip(t / max(t_end, 1e-4), 0, 1)
    return a * (b / a) ** k


def ramp_lin(a, b, t_end, dur, t0=0.0):
    t = t_axis(dur)
    k = np.clip((t - t0) / max(t_end - t0, 1e-4), 0, 1)
    return a + (b - a) * k


def osc(kind, freq, dur):
    n = int(dur * SR)
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, dtype=float)[:n]
    ph = np.cumsum(f) / SR
    ph = ph - np.floor(ph)
    if kind == 'sine':
        return np.sin(2 * np.pi * ph)
    if kind == 'square':
        return np.where(ph < 0.5, 1.0, -1.0)
    if kind == 'saw':
        return 2 * ph - 1
    if kind == 'tri':
        return 1 - 4 * np.abs(ph - 0.5)
    raise ValueError(kind)


def biquad(x, kind, freq, q=0.707):
    """RBJ biquad; freq may be a scalar or a per-sample array (coefficients updated every 32 samples)."""
    n = len(x)
    fr = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, dtype=float)
    y = np.zeros(n)
    x1 = x2 = y1 = y2 = 0.0
    blk = 32
    for s in range(0, n, blk):
        f0 = min(max(fr[s], 10.0), SR * 0.45)
        w0 = 2 * math.pi * f0 / SR
        cw, sw = math.cos(w0), math.sin(w0)
        al = sw / (2 * q)
        if kind == 'lp':
            b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
        elif kind == 'hp':
            b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
        else:  # band-pass (constant 0 dB peak)
            b0, b1, b2 = al, 0.0, -al
        a0, a1, a2 = 1 + al, -2 * cw, 1 - al
        b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
        for i in range(s, min(s + blk, n)):
            xi = x[i]
            yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, xi, y1, yi
            y[i] = yi
    return y


def env(dur, t0, a, hold, rel, peak):
    t = t_axis(dur)
    e = np.zeros_like(t)
    rise = (t >= t0) & (t < t0 + a)
    e[rise] = peak * (t[rise] - t0) / max(a, 1e-4)
    h = (t >= t0 + a) & (t < t0 + a + hold)
    e[h] = peak
    r = t >= t0 + a + hold
    e[r] = peak * np.exp(-(t[r] - (t0 + a + hold)) * (6.9 / max(rel, 1e-3)))
    return e


def mix(dur, *parts):
    out = np.zeros(int(dur * SR))
    for p in parts:
        out[: len(p)] += p[: len(out)]
    return out


def shaper(x, k):
    return np.tanh(x * k)


# ---------------------------------------------------------------- one-shots
def s_click(d=0.08, t0=0.0):
    return biquad(noise(d), 'hp', 3000) * env(d, t0, 0.001, 0.005, 0.03, 0.5)


def s_shovel(d=0.6, t0=0.0):
    n = biquad(noise(d), 'bp', ramp_exp(0, 1800, 500, 0.25, d), 1.2) * env(d, t0, 0.01, 0.06, 0.22, 0.7)
    th = osc('sine', ramp_exp(0, 110, 50, 0.33, d), d) * env(d, t0 + 0.18, 0.005, 0.02, 0.12, 0.6)
    return n + th


def s_pick():
    d = 0.7
    out = np.zeros(int(d * SR))
    for f in (1750, 2630, 3900):
        out += osc('sine', f, d) * env(d, 0, 0.002, 0, 0.35, 0.18)
    out += biquad(noise(d), 'hp', 2500) * env(d, 0, 0.001, 0.01, 0.08, 0.6)
    out += s_shovel(d, 0.02)
    return out


def s_tape():
    d = 0.4
    s = biquad(osc('square', ramp_lin(2200, 3400, 0.18, d), d), 'bp', 3000, 3) * env(d, 0, 0.01, 0.12, 0.05, 0.12)
    return s + s_click(d, 0.2)


def s_ratchet():
    d = 0.35
    return sum(s_click(d, i * 0.055) for i in range(4))


def s_cone():
    d = 0.3
    return osc('tri', ramp_exp(0, 260, 120, 0.12, d), d) * env(d, 0, 0.003, 0.02, 0.12, 0.6)


def s_rake():
    d = 0.55
    return biquad(noise(d), 'bp', 700, 0.8) * env(d, 0, 0.05, 0.15, 0.2, 0.45)


def s_pour():
    d = 1.2
    f = np.interp(t_axis(d), [0, 0.4, 0.9, 1.2], [300, 900, 200, 200])
    return biquad(noise(d), 'lp', f, 2) * env(d, 0, 0.08, 0.5, 0.4, 0.9)


def s_step():
    d = 0.12
    return biquad(noise(d), 'lp', 260) * env(d, 0, 0.002, 0.01, 0.06, 0.6)


def s_door():
    d = 0.35
    return osc('sine', ramp_exp(0, 90, 40, 0.15, d), d) * env(d, 0, 0.002, 0.03, 0.18, 0.9) + s_click(d)


def s_notify():
    d = 0.9
    return sum(osc('sine', f, d) * env(d, i * 0.09, 0.005, 0.05, 0.35, 0.22) for i, f in enumerate((880, 1320, 1760)))


def s_ok():
    d = 1.0
    return sum(osc('tri', f, d) * env(d, i * 0.08, 0.005, 0.05, 0.3, 0.25) for i, f in enumerate((523, 659, 784, 1047)))


def s_fail():
    d = 0.5
    return biquad(osc('saw', 140, d), 'lp', 900) * env(d, 0, 0.005, 0.25, 0.1, 0.3)


def s_radio():
    d = 0.45
    a = biquad(noise(d), 'bp', 1900, 1.5) * env(d, 0, 0.005, 0.12, 0.08, 0.35)
    b = osc('sine', 1200, d) * env(d, 0.22, 0.005, 0.07, 0.03, 0.15)
    return a + b


def s_hurt():
    d = 0.45
    a = osc('sine', ramp_exp(0, 120, 45, 0.25, d), d) * env(d, 0, 0.003, 0.05, 0.25, 1)
    b = biquad(noise(d), 'lp', 1200) * env(d, 0, 0.002, 0.03, 0.15, 0.6)
    return a + b


def s_crash():
    d = 1.1
    a = biquad(noise(d), 'lp', ramp_exp(0, 2500, 200, 0.6, d)) * env(d, 0, 0.002, 0.05, 0.7, 1)
    b = osc('sine', 70, d) * env(d, 0, 0.002, 0.05, 0.4, 1)
    return mix(d, a, b, s_pick())


def s_shock():
    d = 0.8
    a = shaper(osc('saw', 120, d), 6) * env(d, 0, 0.003, 0.4, 0.2, 0.35)
    return a + sum(s_click(d, rng.uniform(0, 0.5)) for _ in range(6))


def s_splash():
    d = 0.75
    return biquad(noise(d), 'bp', 900, 0.6) * env(d, 0, 0.01, 0.05, 0.5, 0.7)


def s_growl(base=62.0, dur=1.6):
    d = dur + 0.3
    t = t_axis(d)
    lfo = np.sin(2 * np.pi * 11 * t) * base * 0.22
    f1 = np.interp(t, [0, dur], [base, base * 0.8]) + lfo
    s = osc('saw', f1, d) + osc('saw', base * 1.51 + lfo, d)
    s = biquad(shaper(s, 3), 'lp', 650, 3) * env(d, 0, 0.25, dur * 0.5, dur * 0.4, 0.7)
    n = biquad(noise(d), 'bp', 450, 1.5) * env(d, 0, 0.3, dur * 0.4, dur * 0.4, 0.5)
    return s + n


def s_screech(k=1.0):
    d = 1.25
    t = t_axis(d)
    f = np.where(t < 0.25, 500 * k * (3.0 ** (t / 0.25)), 1500 * k * ((380 / 1500) ** np.clip((t - 0.25) / 0.75, 0, 1)))
    f = f + np.sin(2 * np.pi * 33 * t) * 90
    return biquad(osc('saw', f, d), 'bp', 1800 * k, 4) * env(d, 0, 0.04, 0.5, 0.45, 0.6)


def s_breath():
    d = 2.2
    return sum(biquad(noise(d), 'bp', 520 if i else 380, 2.5) * env(d, i * 1.0, 0.45, 0.1, 0.4, 0.55) for i in range(2))


def s_skitter():
    d = 0.6
    out = np.zeros(int(d * SR))
    for i in range(10):
        f = 2500 + rng.uniform(0, 2000)
        out += biquad(osc('square', f, d), 'hp', 2000) * env(d, i * 0.035 + rng.uniform(0, 0.02), 0.001, 0.003, 0.02, 0.15)
    return out


def s_heartbeat():
    d = 0.75
    return sum(osc('sine', 58, d) * env(d, o, 0.01, 0.03, 0.18, 0.9) for o in (0, 0.28))


def s_horn():
    d = 0.6
    return sum(biquad(osc('square', f, d), 'lp', 1500) * env(d, 0, 0.01, 0.35, 0.08, 0.12) for f in (392, 466))


def s_knock():
    d = 1.2
    out = np.zeros(int(d * SR))
    for i in range(3):
        t0 = i * 0.32
        f = ramp_exp(0, 75, 40, 0.1, d)
        seg = osc('sine', f, d) * env(d, 0, 0.003, 0.02, 0.15, 1)
        o = int(t0 * SR)
        out[o:] += seg[: len(out) - o]
    return out


def s_flare():
    d = 1.3
    return biquad(noise(d), 'bp', 2500, 0.7) * env(d, 0, 0.02, 0.6, 0.6, 0.5)


def s_rumble():
    d = 2.8
    return biquad(noise(d), 'lp', 120) * env(d, 0, 0.4, 1.0, 1.2, 1.5)


def s_level():
    d = 1.3
    return sum(biquad(osc('square', f, d), 'lp', 2500) * env(d, i * 0.11, 0.005, 0.08, 0.3, 0.12) for i, f in enumerate((523, 659, 784, 1047, 1319)))


def s_drip():
    d = 0.25
    return osc('sine', ramp_exp(0, 2000, 600, 0.08, d), d) * env(d, 0, 0.002, 0.01, 0.12, 0.5)


def s_swoosh():
    d = 0.35
    return biquad(noise(d), 'bp', ramp_exp(0, 600, 2400, 0.25, d), 1.0) * env(d, 0, 0.08, 0.05, 0.15, 0.45)


# ---------------------------------------------------------------- loops (seamless)
def seamless(fn, dur, fade=0.25):
    x = fn(dur + fade)
    n, f = int(dur * SR), int(fade * SR)
    head = x[:f].copy()
    w = np.linspace(0, 1, f)
    out = x[f:f + n].copy()
    out[-f:] = out[-f:] * (1 - w) + head * w
    return out


def per_loop(freq, dur):
    """round a frequency so it completes whole cycles in the loop (click-free)."""
    return round(freq * dur) / dur


def l_jack(d):
    t = t_axis(d)
    gate = 0.6 + 0.45 * np.where(np.sin(2 * np.pi * per_loop(23, 2) * t) > 0, 1, -1)
    a = biquad(noise(d), 'bp', 1100, 0.9) * gate
    b = biquad(osc('saw', per_loop(46, 2), d), 'lp', 300) * 0.35
    return a + b


def l_compactor(d):
    t = t_axis(d)
    gate = 0.6 + 0.35 * np.where(np.sin(2 * np.pi * per_loop(12, 2) * t) > 0, 1, -1)
    a = biquad(osc('saw', per_loop(32, 2), d), 'lp', 260) * gate
    b = biquad(noise(d), 'lp', 500) * 0.25
    return a + b


def l_pump(d):
    return biquad(osc('saw', per_loop(58, 2), d), 'lp', 380) * 0.4 + biquad(noise(d), 'bp', 600, 1) * 0.3


def l_weld(d):
    t = t_axis(d)
    g = 0.3 + 0.25 * np.sign(np.sin(2 * np.pi * per_loop(17.3, 2) * t)) + 0.2 * np.sign(np.sin(2 * np.pi * per_loop(6.1, 2) * t))
    return biquad(noise(d), 'hp', 2600) * g + osc('saw', per_loop(100, 2), d) * 0.05


def l_water(d):
    t = t_axis(d)
    return biquad(noise(d), 'bp', 800, 0.7) * (0.35 + 0.15 * np.sin(2 * np.pi * per_loop(3.3, 2) * t))


def l_buzz(d):
    t = t_axis(d)
    a = biquad(osc('saw', 120, d), 'bp', 240, 2) * 0.25
    b = biquad(noise(d), 'hp', 4000) * 0.12 * (np.sign(np.sin(2 * np.pi * per_loop(7.7, 2) * t)) > 0)
    return a + b


def l_engine(d):
    # fundamental 40 Hz: played with pitch_scale for rpm
    f = 40.0
    a = osc('saw', f, d) + osc('square', f / 2, d) * 0.5 + osc('saw', f * 2.0, d) * 0.25
    t = t_axis(d)
    a = a * (1 + 0.15 * np.sin(2 * np.pi * f / 2 * t))  # firing irregularity
    return biquad(a, 'lp', 520, 2) * 0.6 + biquad(noise(d), 'bp', 300, 0.7) * 0.05


def l_city(d):
    t = t_axis(d)
    base = biquad(noise(d), 'lp', 380) * 0.55
    hiss = biquad(noise(d), 'bp', 1400, 0.4) * 0.04 * (1 + 0.5 * np.sin(2 * np.pi * per_loop(0.25, 8) * t))
    return base + hiss


def l_wind(d):
    t = t_axis(d)
    f = 500 + 250 * np.sin(2 * np.pi * per_loop(0.13, 8) * t)
    return biquad(noise(d), 'bp', f, 0.5) * 0.6


def l_drone(d):
    t = t_axis(d)
    a = (osc('sine', per_loop(43, 8), d) + osc('sine', per_loop(45.75, 8), d) + osc('tri', per_loop(87, 8), d)) * 0.3
    a = biquad(a, 'lp', 200)
    f = 220 + 120 * np.sin(2 * np.pi * per_loop(0.21, 8) * t)
    b = biquad(noise(d), 'bp', f, 3) * 0.4
    return a + b


def l_crickets(d):
    t = t_axis(d)
    out = np.zeros(len(t))
    for k in range(5):
        f = 4200 + k * 330
        rate = per_loop(rng.uniform(1.4, 2.6), 8)
        ph = rng.uniform(0, 1)
        chirp = (np.sin(2 * np.pi * (rate * t + ph)) > 0.6).astype(float)
        trill = 0.5 + 0.5 * np.sin(2 * np.pi * per_loop(48, 8) * t)
        out += osc('sine', per_loop(f, 8), d) * chirp * trill * 0.05
    return biquad(out, 'lp', 7000)


# ---------------------------------------------------------------- write
def write(path, x, norm=0.85):
    x = np.asarray(x, dtype=float)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * norm
    data = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else 'assets/audio'
    os.makedirs(out, exist_ok=True)
    shots = {
        'shovel': s_shovel(), 'pick': s_pick(), 'tape': s_tape(), 'click': s_click(), 'ratchet': s_ratchet(), 'cone': s_cone(),
        'rake': s_rake(), 'pour': s_pour(), 'step': s_step(), 'door': s_door(), 'notify': s_notify(), 'ok': s_ok(), 'fail': s_fail(),
        'radio': s_radio(), 'hurt': s_hurt(), 'crash': s_crash(), 'shock': s_shock(), 'splash': s_splash(),
        'growl': s_growl(), 'growl_boss': s_growl(42, 1.4), 'screech': s_screech(), 'breath': s_breath(), 'skitter': s_skitter(),
        'heartbeat': s_heartbeat(), 'horn': s_horn(), 'knock': s_knock(), 'flare': s_flare(), 'rumble': s_rumble(), 'level': s_level(),
        'drip': s_drip(), 'swoosh': s_swoosh(),
    }
    vol = {'click': 0.6, 'step': 0.7, 'drip': 0.5}
    for k, v in shots.items():
        write(os.path.join(out, k + '.wav'), v, vol.get(k, 0.85))
    loops = {'jack': (l_jack, 2), 'compactor': (l_compactor, 2), 'pump': (l_pump, 2), 'weld': (l_weld, 2), 'water': (l_water, 2),
             'buzz': (l_buzz, 2), 'engine': (l_engine, 2), 'city': (l_city, 8), 'wind': (l_wind, 8), 'drone': (l_drone, 8),
             'crickets': (l_crickets, 8)}
    for k, (fn, d) in loops.items():
        write(os.path.join(out, 'loop_' + k + '.wav'), seamless(fn, d), 0.8)
    print('wrote', len(shots), 'one-shots and', len(loops), 'loops to', out)


if __name__ == '__main__':
    main()
