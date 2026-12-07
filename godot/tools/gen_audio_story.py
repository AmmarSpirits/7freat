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

Mission 3 and the ending (`--final` writes only these):
  story_ping     the phone's report notification (two bright chimes)
  story_buzz     the phone vibrating on the dashboard
  story_siren    a police siren passing in the distance (the city in chaos)
  story_scream   adults screaming at a distance (citizens running from the bump)
  bus_horn       the school bus's twin air horn
  kids_scream    a bus full of children screaming (the jump)
  kids_cheer     the children cheering and clapping (safe)
  story_impact   the catch: a heroic impact boom, sub drop and a metal clang
  metal_creak    the bus body and springs groaning under the load
  story_whoosh   the leap
  story_thud     a body falling flat, stiff as a plank
  story_trombone the comic sting: a sad muted trombone, "wah wah wah waaah"
  loop_bus_engine  the bus's diesel, running
  loop_kids      children chattering and singing on the bus
  loop_story_hero  the heroic cue under the catch (brass stabs, timpani, strings)
  loop_story_end   the ending screen: a warm, slow chord progression
usage: python3 tools/gen_audio_story.py [out dir]
       python3 tools/gen_audio_story.py --final [out dir]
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


# ---------------------------------------------------------------- Mission 3 and the ending
def s_ping():
    d = 0.9
    t = t_axis(d)
    out = np.zeros(len(t))
    for t0, hz in ((0.0, 1318.5), (0.14, 1760.0)):
        tone = osc('sine', hz, d) + osc('sine', hz * 2.01, d) * 0.25 + osc('sine', hz * 3.0, d) * 0.06
        out += tone * env(d, t0, 0.004, 0.02, 0.55, 0.9)
    return out


def s_buzz():
    d = 0.9
    t = t_axis(d)
    gate = ((t % 0.42) < 0.3).astype(float)
    b = osc('square', 172, d) * 0.4 + osc('sine', 172, d)
    return biquad(b, 'lp', 900) * gate * env(d, 0, 0.01, 0.75, 0.1, 0.8)


def s_siren():
    d = 4.0
    t = t_axis(d)
    f = 760 + 340 * np.sin(2 * np.pi * 0.45 * t)
    s = osc('saw', f, d) * 0.5 + osc('sine', f, d)
    s = biquad(s, 'lp', 2400)
    dop = env(d, 0, 1.4, 1.0, 1.6, 1.0)          # passing: swells and fades
    return s * dop * 0.6


def s_scream_group(f0s, d, form, onsets):
    t = t_axis(d)
    out = np.zeros(len(t))
    for k, (f0, t0) in enumerate(zip(f0s, onsets)):
        f = f0 * (1 + 0.06 * np.sin(2 * np.pi * (5 + k) * t)) * np.interp(t, [t0, t0 + 0.2, d], [0.85, 1.05, 0.9])
        v = voice(f, d, form, breath=0.5, jitter=0.03)
        out += v * env(d, t0, 0.08, d - t0 - 0.9, 0.7, 0.8 + 0.2 * rng.random())
    return out


def s_scream():
    return s_scream_group([360, 420, 300, 470], 2.4, [(850, 4, 1.0), (1300, 5, 0.7), (2900, 7, 0.25)], [0.0, 0.15, 0.3, 0.5])


def s_kids_scream():
    f0s = [520, 600, 470, 650, 560, 700, 500]
    on = [0.0, 0.05, 0.12, 0.18, 0.25, 0.3, 0.4]
    return s_scream_group(f0s, 2.8, [(1000, 4, 1.0), (1650, 5, 0.8), (3200, 7, 0.3)], on)


def s_kids_cheer():
    d = 3.2
    t = t_axis(d)
    out = np.zeros(len(t))
    # "yaaay!": rising voices
    for k, f0 in enumerate([480, 540, 600, 520, 660, 580]):
        t0 = 0.05 + 0.07 * k
        f = np.interp(t, [t0, t0 + 0.35, d], [f0 * 0.8, f0 * 1.15, f0 * 1.05])
        v = voice(f, d, [(950, 4, 1.0), (1900, 5, 0.7), (3000, 7, 0.25)], breath=0.4, jitter=0.03)
        out += v * env(d, t0, 0.1, 1.2, 0.9, 0.7)
    # clapping
    for i in range(46):
        t0 = 0.6 + rng.random() * 2.4
        c = biquad(noise(0.05), 'bp', 1500 + rng.random() * 900, 1.5) * env(0.05, 0, 0.001, 0.004, 0.03, 0.8)
        n0 = int(t0 * SR)
        out[n0:n0 + len(c)] += c[: len(out) - n0] * 0.7
    return out


def s_horn():
    d = 1.5
    s = np.zeros(int(d * SR))
    for hz in (220.0, 277.2):
        s += osc('saw', hz, d) + osc('square', hz, d) * 0.3
    s = biquad(s, 'bp', 700, 0.9) + biquad(s, 'lp', 400) * 0.6
    return s * env(d, 0, 0.03, 1.0, 0.35, 1.0)


def s_impact():
    d = 2.4
    t = t_axis(d)
    sub = osc('sine', np.interp(t, [0, 0.6], [70, 28]), d) * env(d, 0, 0.002, 0.15, 1.2, 1.0)
    crack = biquad(noise(d), 'lp', 3800) * env(d, 0, 0.001, 0.03, 0.25, 0.9)
    clang = np.zeros(len(t))
    for hz, g in ((185, 1.0), (412, 0.6), (733, 0.45), (1290, 0.3)):
        clang += osc('sine', hz, d) * g
    clang *= env(d, 0, 0.001, 0.01, 1.4, 0.45)
    boom_tail = biquad(noise(d), 'lp', 220) * env(d, 0.02, 0.05, 0.2, 1.6, 0.6)
    return sub * 1.2 + crack + clang + boom_tail


def s_creak():
    d = 1.6
    t = t_axis(d)
    f = np.interp(t, [0, 0.5, 1.1, 1.6], [190, 260, 210, 240])
    stick = (np.sin(2 * np.pi * 23 * t) > 0.3).astype(float) * 0.6 + 0.4
    s = osc('saw', f, d) * stick
    s = biquad(s, 'bp', 900, 3.0) + biquad(s, 'bp', 1700, 4.0) * 0.6
    return s * env(d, 0, 0.15, 1.0, 0.4, 0.8)


def s_whoosh():
    d = 0.9
    t = t_axis(d)
    f = np.interp(t, [0, 0.45, 0.9], [300, 1900, 700])
    return biquad(noise(d), 'bp', f, 1.2) * env(d, 0, 0.25, 0.15, 0.4, 1.0)


def s_thud():
    d = 0.8
    t = t_axis(d)
    body = osc('sine', np.interp(t, [0, 0.1], [110, 48]), d) * env(d, 0, 0.002, 0.03, 0.3, 1.0)
    cloth = biquad(noise(d), 'lp', 1100) * env(d, 0, 0.002, 0.02, 0.12, 0.6)
    gear = biquad(noise(d), 'bp', 2600, 3) * env(d, 0.02, 0.002, 0.01, 0.1, 0.25)
    return body + cloth + gear


def s_trombone():
    d = 3.4
    t = t_axis(d)
    notes = [(0.0, 0.42, 233.1), (0.5, 0.42, 220.0), (1.0, 0.42, 207.7), (1.5, 1.6, 196.0)]
    f = np.full(len(t), 196.0)
    a = np.zeros(len(t))
    wah = np.zeros(len(t))
    for i, (t0, L, hz) in enumerate(notes):
        m = (t >= t0) & (t < t0 + L)
        f[m] = hz
        a += env(d, t0, 0.04, L - 0.1, 0.12 if i < 3 else 0.5, 1.0)
        # the plunger mute opening on each note: a lowpass sweep up and down
        k = np.clip((t - t0) / L, 0, 1) * m
        wah += m * np.sin(np.pi * k)
    f = biquad(f, 'lp', 25)
    last = t > 1.6
    f = f * (1 + last * 0.03 * np.sin(2 * np.pi * 6.0 * t) * np.clip((t - 1.6) * 2, 0, 1))
    src = osc('saw', f, d) * 0.8 + osc('square', f, d) * 0.2
    out = biquad(src, 'lp', 350 + 1500 * wah, 1.6)
    return out * a


def l_bus_engine(d):
    t = t_axis(d)
    fire = per_loop(29.0, d)
    pulses = (np.sin(2 * np.pi * fire * t) > 0.6).astype(float)
    rumble = osc('saw', per_loop(58.0, d), d) * 0.5 + osc('sine', per_loop(29.0, d), d)
    s = biquad(rumble * (0.6 + 0.4 * pulses), 'lp', 260)
    clatter = biquad(noise(d), 'bp', 1400, 2) * pulses * 0.12
    return s + clatter


def l_kids(d):
    t = t_axis(d)
    out = np.zeros(len(t))
    # chatter: many short syllables at children's pitches
    for i in range(int(d * 9)):
        t0 = rng.random() * (d - 0.3)
        f0 = 380 + rng.random() * 320
        L = 0.08 + rng.random() * 0.14
        seg_d = L + 0.1
        form = [(700 + rng.random() * 600, 4, 1.0), (1500 + rng.random() * 900, 5, 0.6)]
        v = voice(f0 * np.interp(t_axis(seg_d), [0, L], [1.0, 0.9 + rng.random() * 0.25]), seg_d, form, breath=0.4, jitter=0.03)
        v = v * env(seg_d, 0, 0.015, L * 0.5, L * 0.5, 0.25 + rng.random() * 0.4)
        n0 = int(t0 * SR)
        out[n0:n0 + len(v)] += v[: len(out) - n0]
    return out


def l_hero(d):
    t = t_axis(d)
    out = np.zeros(len(t))
    # strings: a sustained D major chord, slow swells
    for hz in (146.8, 220.0, 293.7, 370.0, 440.0):
        s = osc('saw', per_loop(hz, d), d) + osc('saw', per_loop(hz * 1.004, d), d)
        out += s * 0.08
    out = biquad(out, 'lp', 1800) * (0.7 + 0.3 * np.sin(2 * np.pi * per_loop(0.25, d) * t))
    # brass stabs on the beat pattern (1 . . 1 . 1 . .), timpani under them
    beat = 0.5
    for k in range(int(d / beat)):
        if k % 8 in (0, 3, 5):
            t0 = k * beat
            L = 0.35
            st = np.zeros(int(L * SR))
            for hz in (146.8, 185.0, 220.0, 293.7):
                st += osc('saw', hz, L)
            st = biquad(st, 'lp', 1600) * env(L, 0, 0.02, 0.12, 0.18, 0.35)
            n0 = int(t0 * SR)
            out[n0:n0 + len(st)] += st[: len(out) - n0]
            tim = osc('sine', np.interp(t_axis(0.7), [0, 0.3], [98, 72]), 0.7) * env(0.7, 0, 0.003, 0.05, 0.5, 0.9)
            out[n0:n0 + len(tim)] += tim[: len(out) - n0]
    return out


def l_end(d):
    t = t_axis(d)
    out = np.zeros(len(t))
    # I - V - vi - IV in G, four seconds a chord, a soft pad and a plucked arpeggio
    chords = [(196.0, 246.9, 293.7), (146.8, 185.0, 220.0), (164.8, 196.0, 246.9), (130.8, 164.8, 196.0)]
    span = d / len(chords)
    for i, ch in enumerate(chords):
        t0 = i * span
        m = env(d, t0, 0.8, span - 0.8, 0.9, 1.0)
        for hz in ch:
            out += (osc('tri', hz, d) * 0.5 + osc('sine', hz * 2, d) * 0.15) * m * 0.3
        for k in range(8):
            hz = ch[k % 3] * (2 if k >= 3 else 1)
            pl = karplus(hz * 2, 0.9, 0.994, 0.45) * 0.25
            n0 = int((t0 + k * span / 8) * SR)
            out[n0:n0 + len(pl)] += pl[: len(out) - n0]
    return biquad(out, 'lp', 3000)


def main_final(out):
    shots = {'story_ping': s_ping(), 'story_buzz': s_buzz(), 'story_siren': s_siren(), 'story_scream': s_scream(),
             'bus_horn': s_horn(), 'kids_scream': s_kids_scream(), 'kids_cheer': s_kids_cheer(), 'story_impact': s_impact(),
             'metal_creak': s_creak(), 'story_whoosh': s_whoosh(), 'story_thud': s_thud(), 'story_trombone': s_trombone()}
    for k, v in shots.items():
        write(os.path.join(out, k + '.wav'), v, 0.85)
    loops = {'loop_bus_engine': seamless(l_bus_engine, 4), 'loop_kids': seamless(l_kids, 6),
             'loop_story_hero': seamless(l_hero, 8), 'loop_story_end': seamless(l_end, 16)}
    for k, v in loops.items():
        write(os.path.join(out, k + '.wav'), v, 0.8)
    print('wrote', len(shots), 'one-shots and', len(loops), 'loops to', out)


def main():
    if len(sys.argv) > 1 and sys.argv[1] == '--final':
        main_final(sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'audio'))
        return
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'audio')
    shots = {'story_alarm': s_alarm(), 'story_sob': s_sob(), 'story_wail': s_wail(), 'story_giggle': s_giggle(),
             'story_whistle': s_whistle(), 'story_slowmo': s_slowmo(), 'story_boing': s_boing()}
    for k, v in shots.items():
        write(os.path.join(out, k + '.wav'), v, 0.85)
    write(os.path.join(out, 'loop_tension.wav'), seamless(l_tension, 8), 0.8)
    print('wrote', len(shots), 'one-shots and 1 loop to', out)


if __name__ == '__main__':
    main()
