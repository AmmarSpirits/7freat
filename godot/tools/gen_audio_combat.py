#!/usr/bin/env python3
"""HAFRIYAT combat sound generator (AK-47, the pipe creature, the speed-bump boss, boss music).

Synthesized from layered physical components (muzzle blast, supersonic crack, bolt-carrier
mechanics, urban reflections; metal pipe partials; asphalt crunch) with the DSP helpers from
gen_audio.py. Kept in a separate script with its own random stream so the existing sounds are
not regenerated. Writes 16-bit mono WAV into assets/audio.
usage: python3 tools/gen_audio_combat.py <out dir>
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as G  # noqa: E402

SR = G.SR
rng = np.random.default_rng(4747)
G.rng = rng          # helpers draw their noise from this stream
t_axis, osc, biquad, env, shaper, noise = G.t_axis, G.osc, G.biquad, G.env, G.shaper, G.noise


def at(x, t0, d):
    """place signal x at time t0 inside a buffer of d seconds"""
    out = np.zeros(int(d * SR))
    o = int(t0 * SR)
    n = min(len(x), len(out) - o)
    if n > 0:
        out[o:o + n] += x[:n]
    return out


def fit(x, d):
    """pad with silence or crop to exactly d seconds"""
    n = int(d * SR)
    return np.pad(x, (0, max(0, n - len(x))))[:n]


def modes(freqs, decays, amps, d, t0=0.0):
    """struck-object resonance: decaying sine partials"""
    t = t_axis(d)
    out = np.zeros_like(t)
    tt = np.clip(t - t0, 0, None)
    on = t >= t0
    for f, k, a in zip(freqs, decays, amps):
        out += on * a * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * np.exp(-tt * k)
    return out


def echo(x, taps, lp=2500):
    """discrete reflections (delay s, gain) through a low-pass, as from nearby walls"""
    d = len(x) / SR + max(t for t, _ in taps) + 0.05
    out = at(x, 0, d)
    wet = biquad(np.pad(x, (0, int(d * SR) - len(x))), 'lp', lp)
    for t, g in taps:
        out += at(wet * g, t, d)
    return out


def transient(d, t0, hp=2000, dur=0.004, amp=1.0):
    return biquad(noise(d), 'hp', hp) * env(d, t0, 0.0002, dur * 0.3, dur, amp)


# ---------------------------------------------------------------- AK-47
def ak_shot(variant=0):
    d = 1.25
    r = np.random.default_rng(100 + variant)
    # supersonic crack (N-wave-ish): very short broadband snap
    crack = transient(d, 0.0, 3500, 0.0025, 0.45)
    # muzzle blast: saturated noise burst + pitch-dropping body thump
    blast = biquad(noise(d), 'lp', G.ramp_exp(0, 7000, 900, 0.05, d)) * env(d, 0.0005, 0.0008, 0.006, 0.07, 1.4)
    thump = osc('sine', G.ramp_exp(0, 150 + variant * 8, 48, 0.09, d), d) * env(d, 0.0, 0.001, 0.014, 0.2, 2.2)
    body = shaper(blast + thump, 1.8)
    # bolt carrier: unlock clack, ejection, return to battery (metal modes)
    mech = np.zeros(int(d * SR))
    for t0, amp in ((0.022, 0.35), (0.048, 0.22), (0.071, 0.3)):
        mech += biquad(noise(d), 'bp', 3200 + r.uniform(-300, 300), 3.0) * env(d, t0, 0.0005, 0.002, 0.018, amp)
        mech += modes([1720 + r.uniform(-60, 60), 2930, 4410], [90, 120, 160], [0.08, 0.05, 0.03], d, t0)
    # environment: urban slap-back and a long low tail
    tail = biquad(noise(d), 'lp', 900) * env(d, 0.01, 0.03, 0.05, 0.9, 0.45)
    tail += osc('sine', 55, d) * env(d, 0.0, 0.01, 0.03, 0.35, 0.25)
    dry = crack + body + mech + tail
    wet = echo(dry, [(0.083 + variant * 0.004, 0.32), (0.171, 0.2), (0.262, 0.12), (0.41, 0.07)], 1800)
    return np.tanh(wet * 2.2)   # soft limiter: loud, dense report instead of one spike


def ak_dry():
    d = 0.25
    return transient(d, 0, 2500, 0.006, 0.6) + modes([2400, 3900], [80, 110], [0.12, 0.06], d) + transient(d, 0.045, 3000, 0.004, 0.3)


def scrape(d, t0, dur, f0, f1, amp):
    return biquad(noise(d), 'bp', G.ramp_exp(0, f0, f1, dur, d), 2.0) * env(d, t0, 0.01, dur * 0.6, dur * 0.4, amp)


def ak_mag_out():
    d = 0.55
    return (transient(d, 0.0, 2000, 0.008, 0.5) + modes([1900, 3100], [60, 90], [0.1, 0.05], d, 0.0)
            + scrape(d, 0.03, 0.22, 2600, 1100, 0.35) + transient(d, 0.24, 1200, 0.01, 0.2))


def ak_mag_in():
    d = 0.6
    return (scrape(d, 0.0, 0.16, 1200, 2400, 0.3) + transient(d, 0.17, 1500, 0.012, 1.0)
            + osc('sine', G.ramp_exp(0, 220, 120, 0.04, d), d) * env(d, 0.17, 0.001, 0.01, 0.06, 0.5)
            + modes([1450, 2680, 4020], [45, 70, 110], [0.18, 0.1, 0.05], d, 0.17))


def ak_bolt():
    d = 0.7
    pull = scrape(d, 0.0, 0.14, 1400, 3000, 0.35) + transient(d, 0.13, 2000, 0.006, 0.4)
    slam = transient(d, 0.27, 1200, 0.014, 1.1) + modes([980, 1760, 2870, 4300], [30, 45, 70, 100], [0.22, 0.14, 0.08, 0.04], d, 0.27)
    slam += osc('sine', G.ramp_exp(0, 180, 90, 0.05, d), d) * env(d, 0.27, 0.001, 0.01, 0.08, 0.6)
    return pull + slam


def ak_equip():
    d = 0.6
    cloth = biquad(noise(d), 'bp', 1100, 0.8) * env(d, 0.0, 0.06, 0.12, 0.15, 0.35)
    clink = modes([3300, 5100], [40, 60], [0.12, 0.06], d, 0.12) + modes([2700, 4600], [45, 70], [0.1, 0.05], d, 0.2)
    grip = transient(d, 0.36, 1500, 0.01, 0.55) + modes([1300, 2200], [60, 90], [0.1, 0.06], d, 0.36)
    return cloth + clink + grip


def ak_mode():
    d = 0.25
    return transient(d, 0, 1800, 0.008, 0.7) + modes([1650, 2950], [70, 100], [0.15, 0.07], d)


def brass():
    d = 0.7
    out = np.zeros(int(d * SR))
    for i, (t0, a) in enumerate(((0.0, 0.5), (0.11, 0.3), (0.19, 0.18), (0.24, 0.1))):
        out += modes([4200 + i * 37, 6700, 9100], [55, 80, 110], [a * 0.5, a * 0.3, a * 0.15], d, t0)
    return out


def imp_concrete():
    d = 0.45
    return (transient(d, 0, 1500, 0.006, 1.0) + biquad(noise(d), 'bp', 1800, 0.7) * env(d, 0.002, 0.003, 0.02, 0.12, 0.5)
            + biquad(noise(d), 'lp', 700) * env(d, 0.01, 0.01, 0.04, 0.2, 0.3))


def imp_metal():
    d = 0.8
    ping = transient(d, 0, 2500, 0.004, 0.9) + modes([1870, 3410, 5230, 7100], [14, 22, 35, 50], [0.3, 0.2, 0.12, 0.07], d)
    whine = osc('sine', G.ramp_exp(0, 2900, 1300, 0.35, d), d) * env(d, 0.01, 0.02, 0.08, 0.25, 0.12)
    return ping + whine


def imp_body():
    d = 0.4
    return (osc('sine', G.ramp_exp(0, 160, 70, 0.06, d), d) * env(d, 0, 0.001, 0.02, 0.12, 0.9)
            + biquad(noise(d), 'lp', 1200) * env(d, 0, 0.001, 0.01, 0.08, 0.5))


def hit_tick():
    d = 0.12
    return osc('sine', 2400, d) * env(d, 0, 0.001, 0.008, 0.04, 0.5) + osc('sine', 3600, d) * env(d, 0, 0.001, 0.004, 0.03, 0.25)


def hit_kill():
    d = 0.4
    return sum(osc('sine', f, d) * env(d, i * 0.06, 0.002, 0.02, 0.15, 0.4) for i, f in enumerate((1568, 2093, 2637)))


# ---------------------------------------------------------------- pipe creature
def pipe_partials(f, d, t0=0.0, amp=1.0, k=1.0):
    # free-free tube bending modes: ratios 1, 2.76, 5.40, 8.93, 13.34
    return modes([f, f * 2.76, f * 5.40, f * 8.93, f * 13.34], [k * 2.5, k * 4, k * 7, k * 11, k * 16], [amp, amp * 0.6, amp * 0.35, amp * 0.2, amp * 0.1], d, t0)


def pipe_clang():
    d = 2.0
    return transient(d, 0, 1500, 0.01, 0.3) + pipe_partials(196, d, 0, 0.8) + pipe_partials(311, d, 0.004, 0.35, 1.3) \
        + osc('sine', G.ramp_exp(0, 120, 50, 0.1, d), d) * env(d, 0, 0.001, 0.02, 0.25, 0.7)


def pipe_step():
    d = 0.9
    return (osc('sine', G.ramp_exp(0, 95, 38, 0.12, d), d) * env(d, 0, 0.002, 0.03, 0.3, 1.0)
            + biquad(noise(d), 'lp', 500) * env(d, 0, 0.002, 0.02, 0.2, 0.5) + pipe_partials(260 + rng.uniform(-20, 20), d, 0.005, 0.18, 2.5))


def pipe_groan():
    d = 2.2
    t = t_axis(d)
    f = 150 + 40 * np.sin(2 * np.pi * 0.7 * t) + 18 * np.sin(2 * np.pi * 7.3 * t)
    bow = biquad(shaper(osc('saw', f, d), 2.5), 'bp', 900 + 500 * np.sin(2 * np.pi * 0.45 * t) ** 2, 4)
    fric = biquad(noise(d), 'bp', 2200, 3) * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t)) * 0.3
    return (bow * 0.7 + fric) * env(d, 0, 0.3, 1.2, 0.6, 1.0)


def pipe_hiss():
    d = 1.3
    t = t_axis(d)
    hiss = biquad(noise(d), 'hp', G.ramp_exp(0, 1500, 5000, 1.1, d)) * np.clip(t / 1.1, 0, 1) ** 1.6
    whistle = osc('sine', G.ramp_exp(0, 700, 2600, 1.1, d), d) * np.clip(t / 1.1, 0, 1) ** 2 * 0.25
    creak = fit(pipe_groan(), d) * 0.35
    return (hiss + whistle) * env(d, 0, 0.05, 1.05, 0.15, 1.0) + creak


def pipe_blast():
    d = 1.6
    t = t_axis(d)
    jet = biquad(noise(d), 'bp', 1400, 0.5) * env(d, 0, 0.01, 0.7, 0.6, 1.0)
    gurgle = biquad(noise(d), 'lp', 300 + 200 * np.abs(np.sin(2 * np.pi * 13 * t))) * env(d, 0, 0.01, 0.7, 0.5, 0.7)
    boom = osc('sine', G.ramp_exp(0, 90, 40, 0.2, d), d) * env(d, 0, 0.002, 0.05, 0.4, 0.9)
    return shaper(jet + gurgle + boom, 1.3)


def pipe_burst():
    d = 1.0
    return (transient(d, 0, 600, 0.02, 1.0) + osc('sine', G.ramp_exp(0, 140, 60, 0.08, d), d) * env(d, 0, 0.002, 0.02, 0.15, 0.7)
            + biquad(noise(d), 'bp', 2500, 0.7) * env(d, 0.02, 0.02, 0.4, 0.4, 0.45))


def pipe_roar():
    d = 2.8
    t = t_axis(d)
    base = np.interp(t, [0, 0.4, 2.2], [70, 95, 60])
    growl = biquad(shaper(osc('saw', base + 9 * np.sin(2 * np.pi * 21 * t), d) + osc('saw', base * 1.49, d), 3), 'lp', 900, 2)
    screech = biquad(osc('saw', np.interp(t, [0, 0.5, 2.4], [600, 1400, 520]) + 60 * np.sin(2 * np.pi * 31 * t), d), 'bp', 1700, 5) * 0.5
    water = biquad(noise(d), 'bp', 1100, 0.6) * 0.3
    return (growl + screech + water) * env(d, 0, 0.15, 1.6, 0.9, 1.0) + fit(pipe_clang(), d) * 0.5


def pipe_death():
    d = 3.6
    out = fit(pipe_roar(), d) * 0.5
    for i, t0 in enumerate((0.3, 0.75, 1.05, 1.6, 2.1, 2.4)):
        out += at(pipe_partials(150 + i * 47, 1.4, 0, 0.5) + transient(1.4, 0, 800, 0.01, 0.6), t0, d)
    out += biquad(noise(d), 'bp', 900, 0.5) * env(d, 0.4, 0.3, 1.5, 1.2, 0.5)
    return out


# ---------------------------------------------------------------- speed-bump boss
def crunch(d, t0, dur, amp, f=2200):
    """granular gravel / asphalt crunch: dense random grains"""
    out = np.zeros(int(d * SR))
    n = int(dur * 220)
    for _ in range(n):
        g0 = t0 + rng.uniform(0, dur)
        grain = biquad(noise(0.025), 'bp', f * rng.uniform(0.5, 1.5), 2.0) * np.exp(-np.arange(int(0.025 * SR)) / SR * 160)
        out += at(grain * rng.uniform(0.2, 1.0), g0, d)
    return out * amp / max(1.0, np.sqrt(n) * 0.25)


def bump_roar():
    d = 3.2
    t = t_axis(d)
    base = np.interp(t, [0, 0.5, 2.6], [34, 46, 30])
    s = osc('saw', base + 4 * np.sin(2 * np.pi * 9 * t), d) + osc('square', base * 1.5, d) * 0.5 + osc('saw', base * 2.01, d) * 0.4
    s = biquad(shaper(s, 4), 'lp', 420 + 300 * np.sin(2 * np.pi * 0.6 * t) ** 2, 3)
    return s * env(d, 0, 0.3, 1.8, 1.0, 1.0) + crunch(d, 0.1, 2.6, 0.9, 1400)


def bump_slam():
    d = 2.2
    boom = osc('sine', G.ramp_exp(0, 75, 28, 0.35, d), d) * env(d, 0, 0.002, 0.08, 0.9, 1.6)
    hit = biquad(transient(d, 0, 100, 0.03, 1.2), 'lp', 900)
    return shaper(boom + hit, 1.4) + crunch(d, 0.0, 0.9, 0.45, 900) + biquad(noise(d), 'lp', 200) * env(d, 0, 0.05, 0.3, 1.2, 0.8)


def bump_launch():
    d = 1.0
    return (transient(d, 0, 500, 0.02, 0.8) + crunch(d, 0, 0.25, 0.6)
            + biquad(noise(d), 'bp', G.ramp_exp(0, 400, 1600, 0.5, d), 1.2) * env(d, 0.05, 0.15, 0.2, 0.4, 0.5))


def bump_land():
    d = 1.2
    return (osc('sine', G.ramp_exp(0, 110, 40, 0.15, d), d) * env(d, 0, 0.002, 0.03, 0.4, 1.2)
            + crunch(d, 0.0, 0.6, 0.6, 1100) + biquad(transient(d, 0, 300, 0.015, 0.8), 'lp', 1500))


def shockwave():
    d = 1.8
    t = t_axis(d)
    sweep = biquad(noise(d), 'bp', G.ramp_exp(0, 200, 1200, 0.6, d), 0.9) * env(d, 0, 0.25, 0.3, 0.9, 1.0)
    sub = osc('sine', 38 + 10 * np.exp(-t * 3), d) * env(d, 0, 0.05, 0.4, 0.8, 1.0)
    return sweep + sub + crunch(d, 0.2, 1.0, 0.5, 1200)


def tire_screech():
    d = 1.4
    t = t_axis(d)
    tone = osc('saw', 860 + 60 * np.sin(2 * np.pi * 17 * t), d)
    s = biquad(tone, 'bp', 1900, 6) * 0.5 + biquad(noise(d), 'bp', 2300, 2) * 0.6
    return s * env(d, 0, 0.04, 0.9, 0.4, 1.0)


def telegraph():
    d = 0.6
    return sum(osc('square', f, d) * env(d, i * 0.12, 0.004, 0.05, 0.05, 0.12) for i, f in enumerate((880, 1175, 1568)))


def stagger():
    d = 1.0
    return fit(pipe_clang(), d) * 0.6 + biquad(noise(d), 'hp', 3000) * env(d, 0, 0.01, 0.3, 0.4, 0.4)


def chord_stab(d, t0, root, amp=1.0, minor=True):
    out = np.zeros(int(d * SR))
    for r in (1.0, 1.189 if minor else 1.26, 1.498, 2.0):
        f = root * r
        s = sum(osc('saw', f * (1 + dt), d) for dt in (-0.004, 0.0, 0.005))
        s = biquad(s, 'lp', G.ramp_exp(0, 3200, 700, 0.5, d), 1.2) * env(d, 0, 0.01, 0.15, 0.8, 0.22)
        out += s
    return at(out, t0, d) * amp


def boss_sting():
    d = 3.2
    timp = osc('sine', G.ramp_exp(0, 110, 70, 0.3, d), d) * env(d, 0, 0.002, 0.1, 1.4, 1.2)
    return chord_stab(d, 0, 146.8, 1.0) + chord_stab(d, 0.5, 138.6, 0.9) + timp + at(fit(bump_roar(), 2.5) * 0.6, 0.6, d)


def boss_win():
    d = 3.6
    out = np.zeros(int(d * SR))
    for i, f in enumerate((293.7, 370.0, 440.0, 587.3, 740.0, 880.0)):
        out += at(biquad(sum(osc('saw', f * (1 + dt), 1.6) for dt in (-0.003, 0.004)), 'lp', 3000) * env(1.6, 0, 0.01, 0.2, 1.0, 0.18), i * 0.12, d)
    out += chord_stab(d, 0.75, 293.7, 1.4, minor=False)
    return out


# ---------------------------------------------------------------- boss music
def render_loop(dur, events):
    """events: (t0, signal); overflow past the loop end wraps to the start -> click-free loop"""
    n = int(dur * SR)
    out = np.zeros(n)
    for t0, s in events:
        o = int(t0 * SR) % n
        k = len(s)
        first = min(k, n - o)
        out[o:o + first] += s[:first]
        rest = s[first:]
        while len(rest):
            m = min(len(rest), n)
            out[:m] += rest[:m]
            rest = rest[m:]
    return out


def dum(amp=1.0):
    d = 0.5
    return (osc('sine', G.ramp_exp(0, 120, 62, 0.08, d), d) * env(d, 0, 0.002, 0.02, 0.3, 1.0) + transient(d, 0, 200, 0.01, 0.3)) * amp


def tek(amp=1.0):
    d = 0.18
    return (biquad(noise(d), 'bp', 3500, 1.5) * env(d, 0, 0.001, 0.004, 0.05, 0.8) + modes([1100, 2300], [60, 90], [0.3, 0.15], d)) * amp


def kick(amp=1.0):
    d = 0.4
    return osc('sine', G.ramp_exp(0, 160, 45, 0.06, d), d) * env(d, 0, 0.001, 0.02, 0.25, 1.4) * amp


def snare(amp=1.0):
    d = 0.35
    return (biquad(noise(d), 'bp', 2400, 0.8) * env(d, 0, 0.001, 0.01, 0.15, 0.8) + osc('sine', 190, d) * env(d, 0, 0.001, 0.01, 0.08, 0.5)) * amp


def bass_note(f, dur, amp=1.0):
    d = dur + 0.1
    s = osc('saw', f, d) + osc('square', f * 0.5, d) * 0.6
    return biquad(s, 'lp', G.ramp_exp(0, 1400, 300, dur * 0.7, d), 2.5) * env(d, 0, 0.005, dur * 0.6, 0.08, 0.5) * amp


def lead_note(f, dur, amp=1.0):
    d = dur + 0.2
    t = t_axis(d)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.2, 0, 1)
    s = osc('saw', f * vib, d) + osc('saw', f * 1.003 * vib, d) * 0.7
    return biquad(s, 'lp', 2600, 1.0) * env(d, 0, 0.02, dur * 0.7, 0.15, 0.16) * amp


def boss_loop(rage=False):
    bpm = 132.0 if rage else 120.0
    beat = 60.0 / bpm
    bars = 4
    dur = bars * 4 * beat
    ev = []
    # D phrygian-dominant (hijaz) riff: D Eb F# G A Bb C
    D = 73.42
    riff = [D, D, D * 1.06, D, D * 1.335, D * 1.26, D * 1.06, D]
    for b in range(bars):
        t = b * 4 * beat
        # maqsum-style percussion: DUM tek tek DUM tek DUM tek tek
        for k, (o, kind) in enumerate([(0, 'D'), (0.5, 't'), (1.0, 't'), (1.5, 'D'), (2.0, 't'), (2.5, 'D'), (3.0, 't'), (3.5, 't')]):
            ev.append((t + o * beat, dum(0.9) if kind == 'D' else tek(0.55)))
        for k in range(4):
            ev.append((t + k * beat, kick(0.8)))
        for k in (1, 3):
            ev.append((t + k * beat, snare(0.55)))
        if rage:
            for k in range(8):
                ev.append((t + (k + 0.25) * beat * 0.5 * 2 / 2, tek(0.3)))
        for k, f in enumerate(riff):
            ev.append((t + k * beat * 0.5, bass_note(f * (2 if b == 3 and k >= 6 else 1), beat * 0.45, 0.9)))
        ev.append((t, chord_stab(2.0, 0, 146.8 if b % 2 == 0 else 155.6, 0.55)))
    # hijaz lead over bars 3-4
    lead = [(0, 293.7, 1), (1, 311.1, 0.5), (1.5, 370.0, 0.5), (2, 392.0, 1), (3, 440.0, 0.5), (3.5, 392.0, 0.5),
            (4, 370.0, 1.5), (5.5, 311.1, 0.5), (6, 293.7, 2)]
    for o, f, ln in lead:
        ev.append((2 * 4 * beat + o * beat, lead_note(f * (2 if rage else 1), ln * beat, 1.0 if rage else 0.8)))
    return render_loop(dur, ev)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else 'assets/audio'
    os.makedirs(out, exist_ok=True)
    shots = {
        'ak_shot1': ak_shot(0), 'ak_shot2': ak_shot(1), 'ak_shot3': ak_shot(2), 'ak_dry': ak_dry(), 'ak_mag_out': ak_mag_out(),
        'ak_mag_in': ak_mag_in(), 'ak_bolt': ak_bolt(), 'ak_equip': ak_equip(), 'ak_mode': ak_mode(), 'brass': brass(),
        'imp_concrete': imp_concrete(), 'imp_metal': imp_metal(), 'imp_body': imp_body(), 'hit_tick': hit_tick(), 'hit_kill': hit_kill(),
        'pipe_clang': pipe_clang(), 'pipe_step': pipe_step(), 'pipe_groan': pipe_groan(), 'pipe_hiss': pipe_hiss(), 'pipe_blast': pipe_blast(),
        'pipe_burst': pipe_burst(), 'pipe_roar': pipe_roar(), 'pipe_death': pipe_death(),
        'bump_roar': bump_roar(), 'bump_slam': bump_slam(), 'bump_launch': bump_launch(), 'bump_land': bump_land(),
        'shockwave': shockwave(), 'tire_screech': tire_screech(), 'telegraph': telegraph(), 'stagger': stagger(),
        'boss_sting': boss_sting(), 'boss_win': boss_win(),
    }
    vol = {'ak_shot1': 0.95, 'ak_shot2': 0.95, 'ak_shot3': 0.95, 'hit_tick': 0.5, 'brass': 0.5, 'ak_dry': 0.6, 'ak_mode': 0.6, 'telegraph': 0.6}
    for k, v in shots.items():
        G.write(os.path.join(out, k + '.wav'), v, vol.get(k, 0.85))
    G.write(os.path.join(out, 'loop_boss.wav'), boss_loop(False), 0.8)
    G.write(os.path.join(out, 'loop_boss_rage.wav'), boss_loop(True), 0.8)
    print('wrote', len(shots), 'combat one-shots and 2 music loops to', out)


if __name__ == '__main__':
    main()
