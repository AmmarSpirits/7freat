#!/usr/bin/env python3
"""HAFRIYAT Story Mode sounds (synthesized like tools/gen_audio.py, with its helpers).

  story_alarm    the office emergency alert (two-tone, three cycles)
  story_sob      the mother sobbing: a breathy voice through vowel formants, sob bursts and catches
  story_wail     the toddler crying ("waaah", rising then falling)
  story_giggle   the toddler giggling (short voiced bursts)
  story_whistle  the standoff: a lonely western whistle phrase with a canyon echo
  story_slowmo   time slowing down: a falling whoosh with a sub drop
  story_boing    the comic catch: a spring boing over a soft thump
  loop_tension   standoff music bed: low pedal, tremolo guitar plucks, a slow tom
usage: python3 tools/gen_audio_story.py [out dir]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_audio import SR, biquad, env, noise, osc, per_loop, seamless, t_axis, write  # noqa: E402

rng = np.random.default_rng(21)


def voice(f0, d, formants, breath=0.25, jitter=0.012):
    """a voiced sound: a glottal-ish pulse train at f0 (array or scalar) through vowel formants"""
    n = int(d * SR)
    f = np.full(n, float(f0)) if np.isscalar(f0) else np.asarray(f0, float)[:n]
    f = f * (1 + jitter * biquad(rng.uniform(-1, 1, n), 'lp', 12))
    src = osc('saw', f, d) * 0.6 + osc('sine', f, d) * 0.4
    src = src + biquad(noise(d), 'hp', 900) * breath
    out = np.zeros(n)
    for fr, q, g in formants:
        out += biquad(src, 'bp', fr, q) * g
    return out


def s_alarm():
    d = 1.9
    t = t_axis(d)
    hi = (np.floor(t / 0.3) % 2 == 0)
    f = np.where(hi, 980.0, 740.0)
    s = biquad(osc('square', f, d), 'lp', 3200) * 0.5 + osc('sine', f * 2, d) * 0.12
    gate = np.clip(np.sin(np.pi * (t % 0.3) / 0.3) * 3, 0, 1)
    return s * gate * env(d, 0, 0.01, 1.6, 0.25, 0.9)


def s_sob():
    d = 2.6
    t = t_axis(d)
    out = np.zeros(len(t))
    # three sob bursts, each a falling cry with a hiccup, and a sharp inhale (catch) between them
    for i, (t0, L, f_hi) in enumerate(((0.05, 0.62, 410), (0.95, 0.55, 380), (1.75, 0.75, 430))):
        f = np.interp(t, [t0, t0 + L * 0.3, t0 + L], [f_hi * 0.85, f_hi, f_hi * 0.62])
        v = voice(f, d, [(820, 5, 1.0), (1250, 6, 0.7), (2700, 8, 0.25)], breath=0.45)
        trem = 1 - 0.55 * (np.sin(2 * np.pi * 9.5 * t) > 0.2)
        out += v * env(d, t0, 0.04, L * 0.55, L * 0.45, 0.9) * trem
        gasp = biquad(noise(d), 'bp', 1700, 1.2) * env(d, t0 + L + 0.02, 0.06, 0.08, 0.1, 0.35)
        out += gasp
    return out


def s_wail():
    d = 2.2
    t = t_axis(d)
    f = np.interp(t, [0, 0.25, 1.1, 1.9], [430, 560, 540, 380]) * (1 + 0.04 * np.sin(2 * np.pi * 6.5 * t))
    v = voice(f, d, [(1050, 4, 1.0), (1700, 6, 0.8), (3100, 8, 0.3)], breath=0.3)
    return v * env(d, 0.02, 0.12, 1.3, 0.6, 1.0)


def s_giggle():
    d = 1.1
    out = np.zeros(int(d * SR))
    for i in range(6):
        t0 = 0.04 + i * 0.13
        f0 = 520 + 40 * np.sin(i * 1.7)
        v = voice(f0, d, [(900, 5, 1.0), (1800, 6, 0.6)], breath=0.55)
        out += v * env(d, t0, 0.01, 0.03, 0.07, 0.8 - i * 0.08)
    return out


def s_whistle():
    d = 5.2
    t = t_axis(d)
    # (start, length, Hz): a falling Morricone-style call answered an octave down
    notes = [(0.0, 0.55, 988), (0.55, 0.3, 880), (0.85, 1.1, 659), (2.2, 0.45, 494), (2.65, 1.3, 659)]
    f = np.full(len(t), 659.0)
    a = np.zeros(len(t))
    for t0, L, hz in notes:
        m = (t >= t0) & (t < t0 + L)
        f[m] = hz
        a += env(d, t0, 0.06, L - 0.12, 0.12, 1.0)
    f = biquad(f, 'lp', 18)                     # portamento between notes
    vib = 1 + 0.012 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t % 1.0) * 2, 0, 1)
    s = osc('sine', f * vib, d) * a + biquad(noise(d), 'bp', f.mean() * 1.0, 6) * a * 0.12
    # canyon echo
    out = s.copy()
    for k, g in ((0.33, 0.35), (0.71, 0.2), (1.15, 0.1)):
        n = int(k * SR)
        out[n:] += s[:-n] * g
    return out


def s_slowmo():
    d = 1.6
    t = t_axis(d)
    f = 1600 * (0.12 ** np.clip(t / 1.2, 0, 1))
    w = biquad(noise(d), 'bp', f, 1.4) * env(d, 0, 0.05, 0.6, 0.8, 0.8)
    sub = osc('sine', np.interp(t, [0, 1.3], [90, 32]), d) * env(d, 0, 0.02, 0.5, 0.9, 0.8)
    return w + sub


def s_boing():
    d = 0.95
    t = t_axis(d)
    f = 150 + 120 * np.exp(-t * 4) * np.sin(2 * np.pi * 9 * t) + 60 * np.exp(-t * 3)
    spring = osc('sine', f, d) * env(d, 0.0, 0.003, 0.05, 0.8, 0.9)
    thump = osc('sine', np.interp(t, [0, 0.12], [120, 45]), d) * env(d, 0, 0.002, 0.03, 0.18, 1.0)
    cloth = biquad(noise(d), 'lp', 1400) * env(d, 0, 0.002, 0.02, 0.08, 0.4)
    return spring * 0.7 + thump + cloth


def karplus(hz, d, decay=0.996, bright=0.5):
    n = int(d * SR)
    p = max(2, int(SR / hz))
    buf = rng.uniform(-1, 1, p)
    out = np.zeros(n)
    prev = 0.0
    for i in range(n):
        v = buf[i % p]
        out[i] = v
        nv = decay * (bright * v + (1 - bright) * prev)
        prev = v
        buf[i % p] = nv
    return out


def l_tension(d):
    t = t_axis(d)
    pedal = osc('sine', per_loop(55, d), d) * 0.35 + osc('tri', per_loop(110, d), d) * 0.08
    pedal = biquad(pedal, 'lp', 240) * (0.8 + 0.2 * np.sin(2 * np.pi * per_loop(0.25, d) * t))
    out = pedal
    # tremolo guitar: a low E plucked every 2 s, picked fast (tremolo) for the first half second
    for k in range(int(d / 2)):
        t0 = k * 2.0
        g = karplus(per_loop(82.4, d), 1.6, 0.997, 0.55)
        n0 = int(t0 * SR)
        trem = 0.65 + 0.35 * np.sign(np.sin(2 * np.pi * 14 * t_axis(1.6)))
        seg = g * trem
        out[n0:n0 + len(seg)] += seg[: len(out) - n0] * 0.5
    # slow tom on the off-beat
    for k in range(int(d)):
        t0 = k * 1.0 + 0.5
        tom = osc('sine', np.interp(t_axis(0.5), [0, 0.2], [95, 60]), 0.5) * env(0.5, 0, 0.002, 0.02, 0.3, 0.5)
        n0 = int(t0 * SR)
        out[n0:n0 + len(tom)] += tom[: len(out) - n0] * (0.6 if k % 2 else 0.3)
    return out


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'audio')
    shots = {'story_alarm': s_alarm(), 'story_sob': s_sob(), 'story_wail': s_wail(), 'story_giggle': s_giggle(),
             'story_whistle': s_whistle(), 'story_slowmo': s_slowmo(), 'story_boing': s_boing()}
    for k, v in shots.items():
        write(os.path.join(out, k + '.wav'), v, 0.85)
    write(os.path.join(out, 'loop_tension.wav'), seamless(l_tension, 8), 0.8)
    print('wrote', len(shots), 'one-shots and 1 loop to', out)


if __name__ == '__main__':
    main()
