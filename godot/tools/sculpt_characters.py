#!/usr/bin/env python3
"""HAFRIYAT character sculptor.

Builds every character as ONE smooth, watertight surface from a signed-distance "sculpt"
(anatomy + clothing layers with hems, folds, seams, faces, hands with fingers), meshes it with
marching cubes, decimates it with quadric error metrics, paints it per triangle, skins it to the
game's 18-bone skeleton (same bone layout as scripts/player/human_rig.gd) and writes a compact
binary that tools/bake_characters.gd turns into Godot mesh resources with LODs.

The sculpt is made in the game's relaxed idle pose (arms slightly away from the body) and then
un-posed to the skeleton's bind pose with the inverse of the blended skinning matrices, so the
mesh deforms with the exact same animations the game already uses.

Usage: PYTHONPATH=<site with numpy, scikit-image, fast-simplification> python3 tools/sculpt_characters.py [variant ...]
"""
import math
import os
import struct
import sys
import time

import numpy as np
from skimage.measure import marching_cubes
import fast_simplification

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "characters", "src")

# ----------------------------------------------------------------------------- skeleton (mirrors human_rig.gd)
BONES = [
    ("root", -1, (0, 0, 0)),
    ("hips", 0, (0, 0.95, 0)),
    ("spine", 1, (0, 0.12, 0)),
    ("chest", 2, (0, 0.22, 0)),
    ("neck", 3, (0, 0.24, 0)),
    ("head", 4, (0, 0.09, 0)),
    ("upperarm.L", 3, (0.215, 0.19, 0)),
    ("forearm.L", 6, (0, -0.29, 0)),
    ("hand.L", 7, (0, -0.26, 0)),
    ("upperarm.R", 3, (-0.215, 0.19, 0)),
    ("forearm.R", 9, (0, -0.29, 0)),
    ("hand.R", 10, (0, -0.26, 0)),
    ("thigh.L", 1, (0.105, -0.04, 0)),
    ("shin.L", 12, (0, -0.44, 0)),
    ("foot.L", 13, (0, -0.42, 0)),
    ("thigh.R", 1, (-0.105, -0.04, 0)),
    ("shin.R", 15, (0, -0.44, 0)),
    ("foot.R", 16, (0, -0.42, 0)),
]
BI = {b[0]: i for i, b in enumerate(BONES)}
# the game's idle/relaxed pose (RELAX in human_rig.gd): sculpting here keeps idle deformation minimal
SCULPT_POSE = {"upperarm.L": (0.04, 0, 0.13), "upperarm.R": (0.04, 0, 0.13), "forearm.L": (-0.18, 0, 0), "forearm.R": (-0.18, 0, 0),
               "shin.L": (0.03, 0, 0), "shin.R": (0.03, 0, 0)}


def rx(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def ry(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rz(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def local_rot(bone, e):
    pitch, yaw, roll = e
    if bone.endswith(".R"):
        roll, yaw = -roll, -yaw
    return rx(pitch) @ ry(yaw) @ rz(roll)


def forward_kinematics(pose):
    G = []
    for name, parent, off in BONES:
        L = np.eye(4)
        L[:3, :3] = local_rot(name, pose.get(name, (0, 0, 0)))
        L[:3, 3] = off
        G.append(L if parent < 0 else G[parent] @ L)
    return G


G_POSE = forward_kinematics(SCULPT_POSE)
G_BIND = forward_kinematics({})
SKIN = [G_POSE[i] @ np.linalg.inv(G_BIND[i]) for i in range(len(BONES))]


def J(name):
    """posed joint position"""
    return G_POSE[BI[name]][:3, 3].copy()


def LP(bone, p):
    """bone-local point → posed model space"""
    g = G_POSE[BI[bone]]
    return g[:3, :3] @ np.asarray(p, float) + g[:3, 3]


def LR(bone):
    return G_POSE[BI[bone]][:3, :3]


# ----------------------------------------------------------------------------- SDF primitives (vectorised)
def _dot(a, b):
    return np.einsum("ij,ij->i", a, b)


def sd_sphere(P, c, r):
    return np.linalg.norm(P - np.asarray(c), axis=1) - r


def sd_ellipsoid(P, c, r, R=None):
    q = P - np.asarray(c, float)
    if R is not None:
        q = q @ R
    r = np.asarray(r, float)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def sd_round_cone(P, a, b, r1, r2):
    a = np.asarray(a, float)
    b = np.asarray(b, float)
    ba = b - a
    l2 = float(ba @ ba)
    rr = r1 - r2
    a2 = l2 - rr * rr
    il2 = 1.0 / l2
    pa = P - a
    y = pa @ ba
    z = y - l2
    w = pa * l2 - y[:, None] * ba
    x2 = _dot(w, w)
    y2 = y * y * l2
    z2 = z * z * l2
    k = math.copysign(1.0, rr) * rr * rr * x2
    d_top = np.sqrt(x2 + z2) * il2 - r2
    d_bot = np.sqrt(x2 + y2) * il2 - r1
    d_mid = (np.sqrt(np.maximum(x2 * a2 * il2, 0)) + y * rr) * il2 - r1
    return np.where(np.sign(z) * a2 * z2 > k, d_top, np.where(np.sign(y) * a2 * y2 < k, d_bot, d_mid))


def sd_capsule(P, a, b, r):
    return sd_round_cone(P, a, b, r, r)


def sd_rbox(P, c, half, r, R=None):
    q = P - np.asarray(c, float)
    if R is not None:
        q = q @ R
    q = np.abs(q) - (np.asarray(half, float) - r)
    return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(np.max(q, axis=1), 0) - r


def sd_torus(P, c, R_major, r_minor, sx=1.0, sz=1.0, Rm=None):
    q = P - np.asarray(c, float)
    if Rm is not None:
        q = q @ Rm
    xz = np.sqrt((q[:, 0] / sx) ** 2 + (q[:, 2] / sz) ** 2) - R_major
    return np.sqrt(xz * xz + q[:, 1] ** 2) - r_minor


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def sunion(ds, k):
    out = ds[0]
    for d in ds[1:]:
        out = smin(out, d, k)
    return out


def noise3(P, f, seed=0.0):
    x, y, z = P[:, 0] * f, P[:, 1] * f, P[:, 2] * f
    s = seed
    return (np.sin(x * 1.71 + np.sin(z * 1.37 + s) * 1.3 + s) + np.sin(y * 1.93 + np.sin(x * 1.13 - s) * 1.3)
            + np.sin(z * 2.29 + np.sin(y * 0.71 + s * 2) * 1.3)) / 3.0


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


# ----------------------------------------------------------------------------- the character
class Character:
    """parameters → body groups (skin), clothing layers, paint, weights"""

    def __init__(self, name, **kw):
        self.name = name
        d = dict(build=0.0, belly=0.0, shoulders=1.0, hips=1.0, female=False, head=1.0, jaw=1.0, nose=1.0,
                 skin="#b98258", hair="short", hair_col="#1d1611", beard="short", beard_col="#1d1611",
                 brow_col="#1a1410", eye_col="#4a2f1c", lip_col="#9c5a4a", age=0.0, outfit="engineer",
                 palette={}, glasses=False, lanyard=False, tris=52000, seed=1.0)
        d.update(kw)
        self.p = d
        self.layers = []           # (name, sdf, paint, weight_rule)
        self._build_groups()
        self._build_head_features()
        getattr(self, "outfit_" + d["outfit"])()

    # ---------------------------------------------------------------- anatomy
    def _build_groups(self):
        p = self.p
        b = p["build"]            # -1 slim … +1 broad
        fem = p["female"]
        sh = p["shoulders"] * (0.92 if fem else 1.0)
        hp = p["hips"] * (1.08 if fem else 1.0)
        bel = p["belly"]
        self.arm_k = 1.0 + 0.08 * b - (0.08 if fem else 0.0)
        self.leg_k = 1.0 + 0.06 * b + (0.03 if fem else 0.0)

        def torso(P):
            ds = [
                sd_ellipsoid(P, (0, 0.925, -0.008), (0.158 * hp, 0.115, 0.112)),                 # pelvis
                sd_ellipsoid(P, (0, 1.08, 0.0), (0.142 * (1 + 0.06 * b) * hp ** 0.4, 0.14, 0.106)),  # abdomen
                sd_ellipsoid(P, (0, 1.3, -0.004), (0.168 * sh * (1 + 0.05 * b), 0.17, 0.113 * (1 + 0.05 * b))),  # ribcage
                sd_ellipsoid(P, (0, 1.2, 0.0), (0.15 * (1 + 0.05 * b), 0.08, 0.104)),             # waist bridge
            ]
            for s in (-1, 1):
                ds.append(sd_ellipsoid(P, (s * 0.072, 1.355, 0.058), (0.074 * sh, 0.058, 0.05)))   # pectorals
                ds.append(sd_ellipsoid(P, (s * 0.083, 1.37, -0.062), (0.07 * sh, 0.075, 0.045)))  # shoulder blades
                ds.append(sd_ellipsoid(P, (s * 0.07, 0.885, -0.062), (0.082 * hp, 0.088, 0.072)))  # glutes
                ds.append(sd_round_cone(P, (0, 1.49, -0.012), (s * 0.168 * sh, 1.448, -0.008), 0.056, 0.048))  # trapezius
                ds.append(sd_ellipsoid(P, (s * 0.115 * hp, 0.955, 0.0), (0.06, 0.07, 0.085)))     # hip flank
            if bel > 0:
                ds.append(sd_ellipsoid(P, (0, 1.045, 0.035 + 0.02 * bel), (0.14 + 0.03 * bel, 0.13 + 0.02 * bel, 0.09 + 0.05 * bel)))
            d = sunion(ds, 0.045)
            neck = sd_round_cone(P, (0, 1.47, -0.01), (0, 1.665, 0.0), 0.07 * (1 + 0.08 * b) * (0.9 if fem else 1), 0.059 * (0.9 if fem else 1))
            return smin(d, neck, 0.04)

        def arm(P, side):
            sx = 1.0 if side == "L" else -1.0
            k = self.arm_k
            ua, fa, hd = "upperarm." + side, "forearm." + side, "hand." + side
            ds = [
                sd_ellipsoid(P, LP(ua, (sx * 0.004, -0.05, -0.002)), (0.058 * k, 0.07, 0.061 * k), LR(ua)),  # deltoid
                sd_round_cone(P, LP(ua, (0, -0.03, 0)), LP(ua, (0, -0.27, 0)), 0.05 * k, 0.04 * k),
                sd_ellipsoid(P, LP(ua, (0, -0.14, 0.012)), (0.043 * k, 0.09, 0.047 * k), LR(ua)),       # biceps
                sd_ellipsoid(P, LP(ua, (0, -0.15, -0.012)), (0.042 * k, 0.1, 0.044 * k), LR(ua)),       # triceps
                sd_sphere(P, LP(fa, (0, 0.0, -0.006)), 0.039 * k),                                     # elbow
                sd_round_cone(P, LP(fa, (0, -0.01, 0)), LP(fa, (0, -0.245, 0)), 0.043 * k, 0.029 * k),
                sd_ellipsoid(P, LP(fa, (0, -0.075, 0.004)), (0.044 * k, 0.075, 0.042 * k), LR(fa)),     # forearm muscle
            ]
            d = sunion(ds, 0.03)
            return smin(d, self._hand(P, side), 0.018)

        def leg(P, side):
            sx = 1.0 if side == "L" else -1.0
            k = self.leg_k
            th, sn, ft = "thigh." + side, "shin." + side, "foot." + side
            ds = [
                sd_round_cone(P, LP(th, (sx * -0.004, 0.0, -0.004)), LP(th, (0, -0.42, 0.006)), 0.088 * k, 0.056 * k),
                sd_ellipsoid(P, LP(th, (sx * 0.006, -0.17, 0.022)), (0.075 * k, 0.15, 0.066 * k), LR(th)),   # quads
                sd_ellipsoid(P, LP(th, (0, -0.425, 0.022)), (0.05 * k, 0.05, 0.048 * k), LR(th)),         # knee
                sd_round_cone(P, LP(sn, (0, -0.02, 0)), LP(sn, (0, -0.39, -0.004)), 0.053 * k, 0.034 * k),
                sd_ellipsoid(P, LP(sn, (sx * 0.004, -0.13, -0.026)), (0.049 * k, 0.105, 0.052 * k), LR(sn)),  # calf
            ]
            d = sunion(ds, 0.035)
            return smin(d, self._foot(P, side), 0.025)

        self._cache = {}
        self.g_torso = self._cached("torso", torso)
        self.g_armL = self._cached("armL", lambda P: arm(P, "L"))
        self.g_armR = self._cached("armR", lambda P: arm(P, "R"))
        self.g_legL = self._cached("legL", lambda P: leg(P, "L"))
        self.g_legR = self._cached("legR", lambda P: leg(P, "R"))
        raw_head = self._head
        self._head = self._cached("head", raw_head)
        self.g_head = self._head
        raw_foot = self._foot
        self._foot = lambda P, side: self._cached("foot" + side, lambda Q: raw_foot(Q, side))(P)

    def _cached(self, key, fn):
        def f(P):
            k = (key, id(P), len(P))
            v = self._cache.get(k)
            if v is None:
                v = fn(P)
                self._cache[k] = v
            return v
        return f

    def _hand(self, P, side):
        sx = 1.0 if side == "L" else -1.0
        ps = -sx          # palm faces the body
        hd = "hand." + side
        R = LR(hd)
        k = 1.04
        ds = [
            sd_ellipsoid(P, LP(hd, (0, -0.012, 0)), (0.024, 0.028, 0.031), R),                 # wrist
            sd_ellipsoid(P, LP(hd, (ps * 0.002, -0.058, 0.004)), (0.021 * k, 0.046, 0.042 * k), R),  # palm
            sd_ellipsoid(P, LP(hd, (ps * 0.012, -0.05, 0.026)), (0.015, 0.03, 0.016), R),      # thumb pad
        ]
        # four fingers, relaxed curl towards the palm
        for i, (zf, ln, rad) in enumerate([(0.026, 0.074, 0.0108), (0.009, 0.08, 0.0112), (-0.009, 0.076, 0.0108), (-0.026, 0.062, 0.0098)]):
            base = np.array([ps * 0.004, -0.094, zf * k])
            mid = base + np.array([ps * 0.014, -ln * 0.5, -zf * 0.06])
            tip = mid + np.array([ps * 0.022, -ln * 0.36, -zf * 0.08])
            ds.append(sd_round_cone(P, LP(hd, base), LP(hd, mid), rad, rad * 0.95))
            ds.append(sd_round_cone(P, LP(hd, mid), LP(hd, tip), rad * 0.95, rad * 0.86))
        # thumb
        t0 = np.array([ps * 0.012, -0.045, 0.034])
        t1 = t0 + np.array([ps * 0.016, -0.03, 0.016])
        t2 = t1 + np.array([ps * 0.018, -0.024, 0.002])
        ds.append(sd_round_cone(P, LP(hd, t0), LP(hd, t1), 0.0135, 0.0122))
        ds.append(sd_round_cone(P, LP(hd, t1), LP(hd, t2), 0.0122, 0.0108))
        return sunion(ds, 0.008)

    def _foot(self, P, side):
        ft = "foot." + side
        R = LR(ft)
        ds = [
            sd_ellipsoid(P, LP(ft, (0, 0.03, -0.006)), (0.036, 0.05, 0.04), R),        # ankle
            sd_ellipsoid(P, LP(ft, (0, -0.012, -0.022)), (0.037, 0.036, 0.045), R),    # heel
            sd_ellipsoid(P, LP(ft, (0, -0.017, 0.045)), (0.041, 0.03, 0.085), R),      # arch / instep
            sd_ellipsoid(P, LP(ft, (0, -0.03, 0.118)), (0.043, 0.02, 0.04), R),        # toes
        ]
        d = sunion(ds, 0.02)
        return smax(d, -(P[:, 1] - 0.0), 0.004)   # flat sole

    # ---------------------------------------------------------------- head & face
    def _head_frame(self):
        hs = self.p["head"]
        c = np.array([0.0, 1.745, 0.012])
        return c, hs

    def _head(self, P):
        p = self.p
        fem = p["female"]
        c, hs = self._head_frame()
        Q = (P - c) / hs + c          # sculpt in unit-head space
        jaw = p["jaw"] * (0.9 if fem else 1.0)
        nose = p["nose"] * (0.74 if fem else 0.95)
        ds = [
            sd_ellipsoid(Q, (0, 1.765, -0.008), (0.096, 0.112, 0.11)),                 # cranium
            sd_ellipsoid(Q, (0, 1.705, 0.03), (0.08 * jaw, 0.084, 0.088)),             # face mass
            sd_ellipsoid(Q, (0, 1.648, 0.068), (0.04 * jaw, 0.03, 0.032)),             # chin
            sd_round_cone(Q, (0, 1.69, -0.03), (0, 1.636, 0.07), 0.056 * jaw, 0.032),  # jaw line
        ]
        ds.append(sd_ellipsoid(Q, (0, 1.668, 0.032), (0.074 * jaw, 0.052, 0.072)))          # rounded jaw
        for s in (-1, 1):
            ds.append(sd_ellipsoid(Q, (s * 0.052, 1.726, 0.068), (0.034, 0.027, 0.031)))     # cheekbones
            ds.append(sd_ellipsoid(Q, (s * 0.046, 1.697, 0.066), (0.04, 0.036, 0.036)))      # soft cheeks
        d = sunion(ds, 0.042)
        # brow ridge and forehead
        d = smin(d, sd_ellipsoid(Q, (0, 1.781, 0.083), (0.074, 0.02, 0.026)), 0.02)
        # eye sockets
        for s in (-1, 1):
            d = smax(d, -sd_ellipsoid(Q, (s * 0.037, 1.752, 0.093), (0.025, 0.0185, 0.016)), 0.01)
        # nose: bridge, tip, wings
        nb = sd_round_cone(Q, (0, 1.77, 0.094), (0, 1.724, 0.118 + 0.006 * nose), 0.0105 * nose, 0.015 * nose)
        nt = sd_sphere(Q, (0, 1.719, 0.12 + 0.006 * nose), 0.0165 * nose)
        nw = np.minimum(sd_ellipsoid(Q, (0.016 * nose, 1.714, 0.109), (0.012, 0.01, 0.011)), sd_ellipsoid(Q, (-0.016 * nose, 1.714, 0.109), (0.012, 0.01, 0.011)))
        d = smin(d, sunion([nb, nt, nw], 0.01), 0.012)
        for s in (-1, 1):   # nostrils
            d = smax(d, -sd_ellipsoid(Q, (s * 0.009, 1.706, 0.118), (0.005, 0.003, 0.006)), 0.003)
        # mouth: lips + philtrum + corners
        up = sd_ellipsoid(Q, (0, 1.684, 0.106), (0.024, 0.0085, 0.012))
        lo = sd_ellipsoid(Q, (0, 1.6715, 0.103), (0.021, 0.0095, 0.012))
        d = smin(d, smin(up, lo, 0.004), 0.008)
        d = smax(d, -sd_ellipsoid(Q, (0, 1.678, 0.116), (0.026, 0.0018, 0.012)), 0.003)
        for s in (-1, 1):
            d = smax(d, -sd_sphere(Q, (s * 0.025, 1.678, 0.104), 0.0035), 0.004)
        # eyelids wrap the eyeballs (eyeballs are separate meshes)
        for s in (-1, 1):
            ec = np.array([s * 0.037, 1.752, 0.081])
            lid = sd_sphere(Q, ec, 0.0198)
            upper = smax(lid, 1.7565 - Q[:, 1] - 0.08 * (Q[:, 2] - 0.09), 0.002)
            lower = smax(lid, Q[:, 1] - 1.7445, 0.002)
            d = smin(d, np.minimum(upper, lower), 0.004)
        # ears
        for s in (-1, 1):
            Re = ry(s * 0.35)
            e = sd_ellipsoid(Q, (s * 0.096, 1.742, -0.008), (0.014, 0.031, 0.022), Re)
            e = smax(e, -sd_ellipsoid(Q, (s * 0.106, 1.744, -0.004), (0.008, 0.021, 0.014), Re), 0.004)
            d = smin(d, e, 0.01)
        return (d * hs)

    def _build_head_features(self):
        p = self.p
        c, hs = self._head_frame()
        Q = lambda P: (P - c) / hs + c
        # eyebrows
        def brows(P):
            q = Q(P)
            out = None
            th = 0.0042 if p["female"] else 0.0058
            for s in (-1, 1):
                a = sd_round_cone(q, (s * 0.016, 1.7805, 0.1015), (s * 0.04, 1.786, 0.099), th, th)
                b = sd_round_cone(q, (s * 0.04, 1.786, 0.099), (s * 0.063, 1.779, 0.083), th, th * 0.7)
                e = np.minimum(a, b)
                out = e if out is None else np.minimum(out, e)
            return out * hs
        bc = hexc(p["brow_col"])
        self.layers.append(("brows", brows, lambda P: (np.tile(bc, (len(P), 1)), 0.9, 4), "head"))
        self.eyes = []
        for s in (-1, 1):
            self.eyes.append((np.array([s * 0.037, 1.752, 0.081]) - c) * hs + c)
        self.eye_r = 0.0176 * hs

    # ---------------------------------------------------------------- helpers for clothing
    def body(self, P):
        t = self.g_torso(P)
        h = self.g_head(P)
        a = smin(self.g_armL(P), self.g_armR(P), 0.0)
        l = smin(self.g_legL(P), self.g_legR(P), 0.02)
        d = smin(t, h, 0.03)
        d = smin(d, a, 0.022)
        d = smin(d, l, 0.04)
        return d

    @staticmethod
    def limb_t(P, a, b):
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        u = (b - a) / np.linalg.norm(b - a)
        return (P - a) @ u

    def arm_t(self, P, side):
        """distance along the arm from the shoulder joint (elbow ≈ 0.29, wrist ≈ 0.55)"""
        s, e, w = J("upperarm." + side), J("forearm." + side), J("hand." + side)
        t1 = self.limb_t(P, s, e)
        t2 = 0.29 + self.limb_t(P, e, w)
        f = sstep(0.24, 0.34, t1)
        return t1 * (1 - f) + t2 * f

    def leg_t(self, P, side):
        """distance along the leg from the hip joint (knee ≈ 0.44, ankle ≈ 0.86)"""
        h, k, a = J("thigh." + side), J("shin." + side), J("foot." + side)
        t1 = self.limb_t(P, h, k)
        t2 = 0.44 + self.limb_t(P, k, a)
        f = sstep(0.38, 0.5, t1)
        return t1 * (1 - f) + t2 * f

    def add(self, name, sdf, paint, weights=None):
        self.layers.append((name, sdf, paint, weights))

    @staticmethod
    def solid(col, rough=0.85, flag=0):
        c = hexc(col)
        return lambda P: (np.tile(c, (len(P), 1)), rough, flag)

    # ---------------------------------------------------------------- shared garments
    def g_shirt(self, col, t=0.0055, sleeve_end=0.535, tuck=0.99, collar=True, flag=0, rough=0.85, roll=False):
        def f(P):
            nz = noise3(P, 60, self.p["seed"]) * 0.0012
            tor = smax(self.g_torso(P) - t - nz, max_(tuck - P[:, 1], P[:, 1] - 1.548), 0.003)
            outs = [tor]
            for side in ("L", "R"):
                at = self.arm_t(P, side)
                fold = 0.0016 * np.sin(at * 170 + noise3(P, 40) * 3) * np.exp(-((at - 0.29) / 0.06) ** 2)
                cuff = 0.003 * sstep(sleeve_end - 0.025, sleeve_end - 0.01, at)
                a = (self.g_armL(P) if side == "L" else self.g_armR(P)) - t - fold - cuff - nz
                outs.append(smax(a, at - sleeve_end, 0.003))
            d = sunion(outs, 0.012)
            if collar:
                col_d = smax(sd_round_cone(P, (0, 1.5, -0.012), (0, 1.565, -0.004), 0.084, 0.074), np.maximum(1.495 - P[:, 1], P[:, 1] - 1.57 + 0.025 * np.maximum(P[:, 2], 0) / 0.08), 0.004)
                col_d = smax(col_d, -sd_round_cone(P, (0, 1.48, -0.01), (0, 1.62, 0.0), 0.068, 0.061), 0.002)
                vcut = np.maximum(0.022 - np.abs(P[:, 0]) * 1.0 - (1.56 - P[:, 1]) * 0.5, 0.03 - P[:, 2])
                col_d = smax(col_d, -vcut, 0.003)
                d = smin(d, col_d, 0.006)
            return d
        self.add("shirt", f, self.solid(col, rough, flag))

    def g_trousers(self, col, t=0.0065, top=1.0, end=0.82, flag=0, pockets=True, knee=None):
        def f(P):
            nz = noise3(P, 55, self.p["seed"] + 1) * 0.0012
            hip = smax(self.g_torso(P) - t - nz, max_(P[:, 1] - top, 0.72 - P[:, 1]), 0.004)
            outs = [hip]
            for side in ("L", "R"):
                lt = self.leg_t(P, side)
                fold = 0.0022 * np.sin(lt * 150 + noise3(P, 35) * 4) * (np.exp(-((lt - 0.44) / 0.05) ** 2) + 0.8 * sstep(end - 0.12, end, lt))
                l = (self.g_legL(P) if side == "L" else self.g_legR(P)) - t - fold - nz
                outs.append(smax(l, lt - end, 0.003))
            d = sunion(outs, 0.03)
            if pockets:
                for side, sx in (("L", 1), ("R", -1)):
                    th = "thigh." + side
                    pk = sd_rbox(P, LP(th, (sx * 0.083, -0.22, 0.0)), (0.012, 0.06, 0.05), 0.008, LR(th) @ ry(sx * 0.15))
                    d = smin(d, pk, 0.006)
            if knee:
                for side in ("L", "R"):
                    th = "thigh." + side
                    kp = sd_ellipsoid(P, LP(th, (0, -0.43, 0.06)), (0.05, 0.06, 0.02), LR(th))
                    d = smin(d, kp, 0.008)
            return d

        base = hexc(col)
        kc = hexc(knee) if knee else None

        def paint(P):
            c = np.tile(base, (len(P), 1))
            if kc is not None:
                for side in ("L", "R"):
                    th = "thigh." + side
                    q = (P - LP(th, (0, -0.43, 0.06))) @ LR(th)
                    m = (np.abs(q[:, 0]) < 0.05) & (np.abs(q[:, 1]) < 0.06) & (q[:, 2] > -0.01)
                    c[m] = kc
            # side seams
            return c, 0.88, flag
        self.add("trousers", f, paint)

    def g_belt(self, col="#1f1a17", buckle="#b9b3a6", y=0.995):
        def f(P):
            d = smax(self.g_torso(P) - 0.0115, np.maximum(y - 0.019 - P[:, 1], P[:, 1] - (y + 0.019)), 0.002)
            b = sd_rbox(P, (0, y, 0.128), (0.028, 0.02, 0.008), 0.004)
            return smin(d, b, 0.003)
        bc, kc = hexc(col), hexc(buckle)

        def paint(P):
            c = np.tile(bc, (len(P), 1))
            m = (np.abs(P[:, 0]) < 0.03) & (P[:, 2] > 0.1)
            c[m] = kc
            return c, np.where(m, 0.35, 0.6), 0
        self.add("belt", f, paint)

    def g_boots(self, col="#6b4426", sole="#2a221c", top=0.72, laces="#3a2a1c"):
        def f(P):
            outs = []
            for side in ("L", "R"):
                ft = "foot." + side
                lt = self.leg_t(P, side)
                rim = 0.004 * sstep(top + 0.03, top + 0.012, lt)
                l = (self.g_legL(P) if side == "L" else self.g_legR(P)) - 0.012 - rim
                l = smax(l, top - lt, 0.003)
                toe = sd_ellipsoid(P, LP(ft, (0, -0.015, 0.105)), (0.05, 0.036, 0.062), LR(ft))
                heel = sd_ellipsoid(P, LP(ft, (0, -0.01, -0.02)), (0.047, 0.04, 0.05), LR(ft))
                sole_d = sd_rbox(P, LP(ft, (0, -0.041, 0.04)), (0.053, 0.012, 0.142), 0.01, LR(ft))
                outs.append(sunion([l, smin(toe, heel, 0.04), sole_d], 0.012))
            return np.minimum(*outs)
        bc, sc, lc = hexc(col), hexc(sole), hexc(laces)

        def paint(P):
            c = np.tile(bc, (len(P), 1))
            r = np.full(len(P), 0.55)
            for side in ("L", "R"):
                ft = "foot." + side
                q = (P - LP(ft, (0, 0, 0))) @ LR(ft)
                near = np.linalg.norm(P - LP(ft, (0, 0, 0.05)), axis=1) < 0.25
                s = near & (q[:, 1] < -0.028)
                c[s] = sc
                r[s] = 0.9
                lace = near & (q[:, 2] > 0.035) & (np.abs(q[:, 0]) < 0.016) & (q[:, 1] > 0.0) & (np.sin(q[:, 1] * 260) > 0.2)
                c[lace] = lc
            return c, r, 0
        self.add("boots", f, paint)

    def g_shoes(self, col="#1d1d1f", sole="#111111", flat=False):
        def f(P):
            outs = []
            for side in ("L", "R"):
                ft = "foot." + side
                d = self._foot(P, side) - 0.009
                d = smax(d, P[:, 1] - (0.075 if not flat else 0.06), 0.004)
                sole_d = sd_rbox(P, LP(ft, (0, -0.044, 0.04)), (0.047, 0.008, 0.132), 0.007, LR(ft))
                outs.append(smin(d, sole_d, 0.006))
            return np.minimum(*outs)
        bc, sc = hexc(col), hexc(sole)

        def paint(P):
            c = np.tile(bc, (len(P), 1))
            c[P[:, 1] < 0.012] = sc
            return c, 0.4, 0
        self.add("shoes", f, paint)

    def g_sandals(self, col="#5a3a24", sole="#3a281a"):
        def f(P):
            outs = []
            for side in ("L", "R"):
                ft = "foot." + side
                sole_d = sd_rbox(P, LP(ft, (0, -0.045, 0.045)), (0.05, 0.007, 0.135), 0.006, LR(ft))
                q = (P - LP(ft, (0, 0, 0))) @ LR(ft)
                strap = smax(self._foot(P, side) - 0.0045, np.abs(q[:, 2] - 0.065) - 0.022, 0.002)
                toe = smax(self._foot(P, side) - 0.004, np.abs(q[:, 2] - 0.118) - 0.007, 0.002)
                outs.append(sunion([sole_d, strap, toe], 0.004))
            return np.minimum(*outs)
        bc, sc = hexc(col), hexc(sole)

        def paint(P):
            c = np.tile(bc, (len(P), 1))
            c[P[:, 1] < 0.008] = sc
            return c, 0.6, 0
        self.add("sandals", f, paint)

    def g_hair(self, style, col):
        c0, hs = self._head_frame()
        hc = hexc(col)
        if style in ("none", "bald"):
            return

        def f(P):
            q = (P - c0) / hs + c0
            th = {"short": 0.0075, "crop": 0.004, "curly": 0.011, "fade": 0.006}.get(style, 0.007)
            nz = noise3(q, 260, self.p["seed"] + 3) * 0.0016 + (np.abs(noise3(q, 90, 2)) * 0.004 if style == "curly" else 0)
            cap = sd_ellipsoid(q, (0, 1.77, -0.008), (0.096 + th, 0.112 + th, 0.11 + th)) - nz
            # hairline: forehead high at the front, temples, down to the nape behind the ears
            z = q[:, 2]
            line = 1.795 + 0.3 * np.maximum(z - 0.07, 0) - 0.6 * np.minimum(z - 0.02, 0) * 0.35
            line = np.where(z < -0.02, 1.70 + (z + 0.02) * 0.8, line)
            side = np.where((np.abs(q[:, 0]) > 0.07) & (z > -0.03) & (z < 0.06), 1.765, line)
            mask = side - q[:, 1]
            return smax(cap, mask, 0.006) * hs
        self.add("hair", f, lambda P: (np.tile(hc, (len(P), 1)), 0.75, 4), "head")

    def g_beard(self, style, col):
        if style in ("none", ""):
            return
        c0, hs = self._head_frame()
        bc = hexc(col)

        def f(P):
            q = (P - c0) / hs + c0
            head = self._head(P) / hs
            z = q[:, 2]
            th = {"full": 0.0085, "short": 0.0045, "goatee": 0.006, "stubble": 0.0012, "moustache": 0.004}[style]
            nz = noise3(q, 240, self.p["seed"] + 5) * 0.0012
            d = head - th - nz
            mouth = sd_ellipsoid(q, (0, 1.6775, 0.115), (0.025, 0.0105, 0.035))
            if style == "goatee":
                region = np.maximum(np.abs(q[:, 0]) - 0.032, np.maximum(q[:, 1] - 1.70, 1.635 - q[:, 1]))
                region = np.maximum(region, 0.05 - z)
            elif style == "moustache":
                region = np.maximum(np.abs(q[:, 0]) - 0.03, np.maximum(q[:, 1] - 1.698, 1.684 - q[:, 1]))
                region = np.maximum(region, 0.09 - z)
                mouth = mouth + 10
            else:
                ax = np.abs(q[:, 0])
                top = np.where(z < 0.02, 1.728, 1.728 - (z - 0.02) * 0.44)
                top = np.where(z > 0.07, 1.706 - (z - 0.07) * 0.5, top)
                stache = (ax < 0.03) & (z > 0.085) & (q[:, 1] < 1.699)
                top = np.where(stache, 1.699, top)
                region = np.maximum(q[:, 1] - top, 1.6 - q[:, 1])
                region = np.maximum(region, -0.03 - z)
                # leave the sideburn strip in front of the ear only
                region = np.maximum(region, np.where((z < 0.01) & (q[:, 1] > 1.69), (np.abs(z - 0.0) - 0.012), -1.0))
            region = np.maximum(region, -mouth + 0.0)
            return smax(d, region, 0.004) * hs
        rough = 0.9
        self.add("beard", f, lambda P: (np.tile(bc, (len(P), 1)), rough, 4), "head")

    def g_helmet(self, col="#f4f4ef", logo="#0f7a4a"):
        c0, hs = self._head_frame()

        def f(P):
            q = (P - c0) / hs + c0
            shell = sd_ellipsoid(q, (0, 1.795, 0.0), (0.124, 0.104, 0.137))
            shell = smax(shell, 1.765 - q[:, 1], 0.006)
            ridge = sd_ellipsoid(q, (0, 1.887, -0.005), (0.019, 0.022, 0.125))
            brim = sd_ellipsoid(q, (0, 1.772, 0.07), (0.132, 0.011, 0.155))
            brim = smax(brim, 0.03 - q[:, 2], 0.01)
            rim = smax(sd_ellipsoid(q, (0, 1.772, 0.0), (0.133, 0.011, 0.146)), -q[:, 2] - 0.2, 0.004)
            return sunion([shell, ridge, brim, rim], 0.012) * hs
        hc, lc = hexc(col), hexc(logo)

        def paint(P):
            q = (P - c0) / hs + c0
            c = np.tile(hc, (len(P), 1))
            m = (q[:, 2] > 0.06) & (q[:, 0] ** 2 + (q[:, 1] - 1.848) ** 2 < 0.021 ** 2)
            c[m] = lc
            return c, np.where(m, 0.5, 0.22), 6
        self.add("helmet", f, paint, "head")

    def g_headcloth(self, kind, col_a="#f6f4ee", col_b="#c62a26", igal=True):
        """ghutra (plain white) / shemagh (red-white) / hijab (kind='hijab')"""
        c0, hs = self._head_frame()
        hijab = kind == "hijab"

        def f(P):
            q = (P - c0) / hs + c0
            nz = noise3(q, 70, self.p["seed"] + 7) * 0.002
            cap = sd_ellipsoid(q, (0, 1.765, -0.01), (0.114, 0.12, 0.124)) - nz
            if hijab:
                wrap = sd_round_cone(q, (0, 1.74, -0.015), (0, 1.47, -0.01), 0.112, 0.15)
                wrap = smax(wrap, 1.39 - q[:, 1], 0.03)
                drape = sd_ellipsoid(q, (0, 1.46, -0.01), (0.2, 0.08, 0.15))
                d = sunion([cap, wrap, drape], 0.05)
                face = sd_ellipsoid(q, (0, 1.716, 0.112), (0.071, 0.09, 0.08))
                d = smax(d, -face, 0.012)
            else:
                drape = sd_round_cone(q, (0, 1.75, -0.04), (0, 1.41, -0.095), 0.118, 0.19)
                drape = smax(drape, q[:, 2] - 0.0 - (q[:, 1] - 1.45) * 0.0, 0.06)
                d = smin(cap, drape, 0.06)
                for s in (-1, 1):   # side panels falling onto the shoulders
                    flap = sd_round_cone(q, (s * 0.09, 1.72, 0.035), (s * 0.15, 1.42, 0.04), 0.03, 0.045)
                    d = smin(d, flap, 0.05)
                face = sd_round_cone(q, (0, 1.8, 0.14), (0, 1.55, 0.15), 0.083, 0.083)
                d = smax(d, -face, 0.01)
                # front peak of the folded cloth
                d = smin(d, smax(sd_ellipsoid(q, (0, 1.838, 0.08), (0.05, 0.03, 0.05)), 1.8 - q[:, 1], 0.01), 0.025)
                # the lower back panel lies ON the shoulders: a shell ~9 mm outside the robe across the
                # shoulder blades, so the robe's shoulders can never poke through the cloth's corners
                body = np.minimum.reduce([self.g_torso(P), self.g_armL(P), self.g_armR(P)]) - 0.017
                region = np.maximum.reduce([np.abs(P[:, 0]) - 0.205, P[:, 2] + 0.01, 1.37 - P[:, 1], P[:, 1] - 1.62])
                d = smin(d, smax(body, region / hs, 0.015) / 1.0, 0.03)
                d = smax(d, 1.36 - q[:, 1], 0.02)
            # soft vertical folds
            ang = np.arctan2(q[:, 0], q[:, 2])
            d = d - 0.0025 * np.sin(ang * 9 + noise3(q, 20) * 2) * sstep(1.72, 1.55, q[:, 1])
            return d * hs
        ca, cb = hexc(col_a), hexc(col_b)

        def paint(P):
            q = (P - c0) / hs + c0
            if kind == "shemagh":
                return np.tile(cb, (len(P), 1)), 0.9, 9
            return np.tile(ca, (len(P), 1)), 0.9, 7
        weights = "hijab" if hijab else "drape"
        self.add("headcloth", f, paint, weights)
        if igal and not hijab:
            def fi(P):
                q = (P - c0) / hs + c0
                Rm = rx(-0.12)
                a = sd_torus(q, (0, 1.848, 0.0), 0.096, 0.0085, 1.0, 1.12, Rm)
                b = sd_torus(q, (0, 1.866, -0.006), 0.093, 0.0082, 1.0, 1.12, Rm)
                return smin(a, b, 0.004) * hs
            self.add("igal", fi, self.solid("#141414", 0.55), "head")

    def g_glasses(self, col="#1c1c1c"):
        c0, hs = self._head_frame()

        def f(P):
            q = (P - c0) / hs + c0
            out = None
            for s in (-1, 1):
                ring = sd_torus(q, (s * 0.037, 1.752, 0.118), 0.019, 0.0022, 1.15, 1.0, rx(math.pi / 2))
                arm = sd_capsule(q, (s * 0.06, 1.758, 0.112), (s * 0.097, 1.756, 0.0), 0.0018)
                e = np.minimum(ring, arm)
                out = e if out is None else np.minimum(out, e)
            bridge = sd_capsule(q, (-0.016, 1.758, 0.121), (0.016, 1.758, 0.121), 0.002)
            return np.minimum(out, bridge) * hs
        self.add("glasses", f, self.solid(col, 0.3, 0), "head")

    def g_lanyard(self, strap="#0f7a4a", card="#f4f4f4"):
        def f(P):
            s = sd_torus(P, (0, 1.43, 0.01), 0.085, 0.0032, 1.0, 1.25, rx(0.55))
            s = smax(s, P[:, 1] - 1.53, 0.003)
            cd = sd_rbox(P, (0, 1.27, 0.128), (0.028, 0.04, 0.003), 0.003, rx(-0.12))
            return np.minimum(s, cd)
        sc, cc = hexc(strap), hexc(card)

        def paint(P):
            c = np.tile(sc, (len(P), 1))
            m = P[:, 1] < 1.315
            c[m] = cc
            top = m & (P[:, 1] > 1.29)
            c[top] = hexc("#0f7a4a")
            return c, 0.5, 0
        self.add("lanyard", f, paint, "torso")

    def g_robe(self, col, sleeve_end=0.545, hem=0.1, flare=0.255, female=False, placket=None, folds=1.0):
        """thobe (men) / abaya (women): torso + sleeves + a flowing skirt with vertical drape folds"""
        cc = hexc(col)
        pc = hexc(placket) if placket else None

        def f(P):
            nz = noise3(P, 50, self.p["seed"] + 9) * 0.0012
            tor = smax(self.g_torso(P) - 0.008 - nz, P[:, 1] - 1.55, 0.004)
            outs = [tor]
            for side in ("L", "R"):
                at = self.arm_t(P, side)
                widen = (0.006 + (0.012 if female else 0.0)) * sstep(sleeve_end - 0.2, sleeve_end, at)
                fold = 0.0018 * np.sin(at * 150 + noise3(P, 40) * 3) * np.exp(-((at - 0.3) / 0.07) ** 2)
                a = (self.g_armL(P) if side == "L" else self.g_armR(P)) - 0.009 - widen - fold - nz
                outs.append(smax(a, at - sleeve_end, 0.003))
            d = sunion(outs, 0.014)
            # skirt: elliptical flared cone from the waist to the hem
            Ps = P.copy()
            Ps[:, 2] = (Ps[:, 2] + 0.004) / 0.8
            skirt = sd_round_cone(Ps, (0, 1.02, 0.0), (0, hem + 0.02, 0.0), 0.168 if not female else 0.17, flare)
            ang = np.arctan2(P[:, 0], P[:, 2])
            drape = sstep(0.95, 0.35, P[:, 1])
            skirt = skirt - folds * (0.0045 * np.sin(ang * 11 + noise3(P, 9, 1) * 2.5) + 0.0025 * np.sin(ang * 23 + 1)) * drape
            # the skirt must enclose the hips and thighs: a broad build pushed them up to 4 mm through the
            # sides of the cone, leaving bare-skin patches (bound to the legs) beside the hands
            legs = np.minimum(self.g_legL(P), self.g_legR(P)) - 0.012
            legs = smax(smax(legs, P[:, 1] - 1.02, 0.01), hem - P[:, 1], 0.01)
            skirt = smin(skirt, legs, 0.02)
            skirt = smax(skirt, hem - P[:, 1], 0.012)
            d = smin(d, skirt, 0.05)
            # mandarin collar
            col_d = smax(sd_round_cone(P, (0, 1.505, -0.012), (0, 1.585, -0.002), 0.083, 0.072), np.maximum(1.5 - P[:, 1], P[:, 1] - 1.592), 0.004)
            col_d = smax(col_d, -sd_round_cone(P, (0, 1.48, -0.01), (0, 1.62, 0.0), 0.068, 0.061), 0.002)
            d = smin(d, col_d, 0.006)
            if pc is not None:
                for y in (1.445, 1.395):
                    d = smin(d, sd_sphere(P, (0, y, self._front_z(y) + 0.011), 0.0045), 0.002)
            return d

        def paint(P):
            c = np.tile(cc, (len(P), 1))
            if pc is not None:
                m = (np.abs(P[:, 0]) < 0.011) & (P[:, 2] > 0.05) & (P[:, 1] > 1.3) & (P[:, 1] < 1.55)
                c[m] = pc
            return c, 0.92, 0
        self.add("robe", f, paint, "skirt")

    def _front_z(self, y):
        P = np.array([[0, y, z] for z in np.linspace(0.0, 0.2, 400)])
        d = self.g_torso(P)
        i = np.argmin(np.abs(d + 0.0))
        return float(P[i, 2]) + 0.008

    # ---------------------------------------------------------------- outfits
    def outfit_engineer(self):
        pal = self.p["palette"]
        self.g_shirt(pal.get("shirt", "#8fb3d1"))
        self.g_trousers(pal.get("trousers", "#26344d"), knee="#1c2638")
        self.g_belt()
        self.g_boots()
        vest_c, stripe_c = hexc(pal.get("vest", "#c9f230")), hexc("#d6dade")

        def vest(P):
            x, y = P[:, 0], P[:, 1]
            t = 0.0165
            nz = noise3(P, 45, 4) * 0.001
            base = self.g_torso(P) - t - nz
            straps = np.maximum(np.abs(x) - 0.165, 0.072 - np.abs(x))
            region = np.maximum(0.955 - y, np.minimum(y - 1.455, np.maximum(y - 1.545, straps)))
            d = smax(base, region, 0.004)
            # raised reflective tape
            band = np.minimum(np.abs(y - 1.065) - 0.02, np.abs(y - 1.165) - 0.02)
            vert = np.maximum(np.abs(np.abs(x) - 0.11) - 0.02, 1.2 - y)
            tape = np.minimum(band, vert)
            d = d - 0.0022 * (tape < 0)
            # chest pocket + radio clip
            pk = sd_rbox(P, (0.07, 1.31, 0.118), (0.036, 0.034, 0.012), 0.008)
            d = smin(d, smax(pk, -base - 0.004, 0.0), 0.004)
            return d

        def vest_paint(P):
            x, y, z = P[:, 0], P[:, 1], P[:, 2]
            c = np.tile(vest_c, (len(P), 1))
            flag = np.full(len(P), 2)
            band = (np.abs(y - 1.065) < 0.02) | (np.abs(y - 1.165) < 0.02) | ((np.abs(np.abs(x) - 0.11) < 0.02) & (y > 1.2))
            c[band] = stripe_c
            flag[band] = 3
            back = (z < -0.06) & (np.abs(x) < 0.085) & (y > 1.24) & (y < 1.36)
            c[back] = hexc("#0f7a4a")
            flag[back] = 0
            return c, 0.6, flag
        self.add("vest", vest, vest_paint, "torso")
        self.g_helmet()
        self.g_hair(self.p["hair"], self.p["hair_col"])
        self.g_beard(self.p["beard"], self.p["beard_col"])
        if self.p["lanyard"]:
            self.g_lanyard()

    def outfit_worker(self):
        pal = self.p["palette"]
        cov = pal.get("coverall", "#e0692a")
        self.g_shirt(cov, tuck=0.9)
        self.g_trousers(cov, top=1.02, knee=pal.get("knee", "#2f3338"))
        tape = hexc("#d6dade")
        base_c = hexc(cov)

        def tape_layer(P):
            outs = []
            for side in ("L", "R"):
                lt = self.leg_t(P, side)
                l = (self.g_legL(P) if side == "L" else self.g_legR(P)) - 0.0095
                outs.append(smax(l, np.abs(lt - 0.66) - 0.022, 0.002))
            tor = smax(self.g_torso(P) - 0.009, np.abs(P[:, 1] - 1.12) - 0.022, 0.002)
            outs.append(tor)
            return sunion(outs, 0.0)
        self.add("tape", tape_layer, lambda P: (np.tile(tape, (len(P), 1)), 0.5, 3))
        self.g_boots(col="#2b2b2b", sole="#141414")
        self.g_helmet(col=pal.get("helmet", "#f2c230"), logo="#0f7a4a")
        self.g_hair(self.p["hair"], self.p["hair_col"])
        self.g_beard(self.p["beard"], self.p["beard_col"])

    def outfit_security(self):
        pal = self.p["palette"]
        self.g_shirt(pal.get("shirt", "#2c3a52"))
        self.g_trousers(pal.get("trousers", "#1f2533"), pockets=False)
        self.g_belt(col="#111111", buckle="#c8c8c8")
        self.g_boots(col="#151515", sole="#0c0c0c", top=0.74, laces="#0c0c0c")
        c0, hs = self._head_frame()

        def beret(P):
            q = (P - c0) / hs + c0
            b = sd_ellipsoid(q, (0.012, 1.84, -0.012), (0.12, 0.04, 0.122), rz(-0.2))
            band = smax(sd_ellipsoid(q, (0, 1.8, -0.006), (0.104, 0.018, 0.118)), -0.0, 0)
            return smin(b, band, 0.02) * hs
        self.add("beret", beret, self.solid(pal.get("beret", "#3a2a2a"), 0.9), "head")
        sc = hexc("#c9a33a")

        def epaulettes(P):
            out = None
            for side in ("L", "R"):
                ua = "upperarm." + side
                e = sd_rbox(P, LP(ua, (0, 0.012, 0)), (0.05, 0.006, 0.026), 0.004, LR(ua))
                out = e if out is None else np.minimum(out, e)
            badge = sd_rbox(P, (-0.075, 1.33, 0.12), (0.025, 0.03, 0.004), 0.004)
            return np.minimum(out, badge)
        self.add("insignia", epaulettes, lambda P: (np.tile(sc, (len(P), 1)), 0.35, 0))
        self.g_hair(self.p["hair"], self.p["hair_col"])
        self.g_beard(self.p["beard"], self.p["beard_col"])

    def outfit_thobe(self):
        pal = self.p["palette"]
        self.g_robe(pal.get("robe", "#efeee8"), placket=pal.get("placket", "#e2e0d8"))
        hc = pal.get("headcloth", "ghutra")
        if hc != "none":
            self.g_headcloth("shemagh" if hc == "shemagh" else "ghutra", igal=pal.get("igal", True))
        else:
            self.g_hair(self.p["hair"], self.p["hair_col"])
        if pal.get("shoes", "sandals") == "sandals":
            self.g_sandals()
        else:
            self.g_shoes(col="#3b2a20")
        self.g_beard(self.p["beard"], self.p["beard_col"])
        if self.p["glasses"]:
            self.g_glasses()
        if self.p["lanyard"]:
            self.g_lanyard()

    def outfit_abaya(self):
        pal = self.p["palette"]
        self.g_robe(pal.get("robe", "#151517"), sleeve_end=0.55, hem=0.045, flare=0.3, female=True, folds=1.3)
        self.g_headcloth("hijab", col_a=pal.get("hijab", "#151517"))
        self.g_shoes(col=pal.get("shoes", "#1b1b1d"), flat=True)
        if self.p["glasses"]:
            self.g_glasses()
        if self.p["lanyard"]:
            self.g_lanyard(strap=pal.get("strap", "#1a5fa8"))

    def outfit_kit(self):
        """a child's football kit, modelled on a real home shirt (palette from the club's kit):
        - the whole shirt is flag 10 and keeps its rest position (x, y in UV2, z in UV.x): the shader
          draws it per pixel, the torso print from the kit atlas (pattern, crest, sponsor, maker's
          mark; tools/gen_story_art.py) and the raglan sleeves, three stripes, collar and cuffs from
          the kit colours, so every edge is crisp whatever the triangle size
        - the vertex colours painted here are the fallback without a kit texture
        - shorts with a side stripe, long socks, trainers"""
        pal = self.p["palette"]
        body, sleeve = hexc(pal.get("shirt", "#0b7a3e")), hexc(pal.get("sleeve", pal.get("shirt", "#0b7a3e")))
        stripe_c = hexc(pal.get("stripes", "#ffffff"))
        collar_c, collar_line = hexc(pal.get("collar", "#ffffff")), hexc(pal.get("collar_line", pal.get("stripes", "#ffffff")))
        cuff_c, cuff_line = hexc(pal.get("cuff", pal.get("stripes", "#ffffff"))), hexc(pal.get("cuff_line", pal.get("shirt", "#ffffff")))
        sleeve_end = 0.2
        # the shirt is worn over the shorts: thicker than their waistband so it always covers it
        self.g_shirt(pal.get("shirt", "#0b7a3e"), t=0.013, sleeve_end=sleeve_end, tuck=0.86, collar=True, rough=0.55)
        name, f, _, w = self.layers[-1]
        sh_l, el_l = J("upperarm.L"), J("forearm.L")

        def shirt_paint(P):
            x, y, z = P[:, 0], P[:, 1], P[:, 2]
            ax = np.abs(x)
            n = len(P)
            c = np.tile(body, (n, 1))
            flag = np.where(z >= 0.0, 10, 11)
            # the sleeves: the arm tube, and the raglan panel running up to the collar
            arm_x = sh_l[0] + (sh_l[1] - y) * (el_l[0] - sh_l[0]) / (sh_l[1] - el_l[1])
            sleeve_m = np.zeros(n, bool)
            at = np.zeros(n)
            ad = el_l - sh_l
            al = np.linalg.norm(ad)
            ad = ad / al
            for side in ("L", "R"):
                a = self.arm_t(P, side)
                on_side = (x > 0) if side == "L" else (x < 0)
                # the sleeve tube: close to the upper-arm bone and outboard of the ribcage (the arm hangs
                # right beside the flank, so distance alone would take the jersey's sides too)
                Q = P * np.array([1.0 if side == "L" else -1.0, 1, 1]) - sh_l
                along = Q @ ad
                perp = np.linalg.norm(Q - np.outer(along, ad), axis=1)
                tube = on_side & (along > -0.02) & (along < sleeve_end + 0.02) & (perp < 0.068) & (ax > 0.168)
                sleeve_m |= tube
                at = np.where(on_side, a, at)
            raglan = (ax - 0.075 > (1.50 - y) * 0.5) & (y > 1.28)
            sleeve_m |= raglan
            c[sleeve_m] = sleeve
            flag[sleeve_m] = 0
            # three stripes from the collar over the shoulder and down the outside of the sleeve
            outer = (y > 1.43) | (ax > arm_x + 0.004)
            for zk in (-0.022, 0.0, 0.022):
                st = sleeve_m & outer & (np.abs(z - zk) < 0.0068) & (at < sleeve_end - 0.03) & (ax > 0.08)
                c[st] = stripe_c
            # cuffs: a band with a fine line through it
            cuff = sleeve_m & (at > sleeve_end - 0.03)
            c[cuff] = cuff_c
            c[cuff & (np.abs(at - (sleeve_end - 0.015)) < 0.0035)] = cuff_line
            # the collar: its own colour with a line round it
            collar = y > 1.495
            c[collar] = collar_c
            c[collar & (np.abs(y - 1.522) < 0.005)] = collar_line
            # the whole shirt is drawn per pixel by the shader (mat 10) from the rest position: the
            # colours above are only the fallback without a kit texture
            flag[:] = 10
            return c, 0.55, flag
        self.layers[-1] = (name, f, shirt_paint, w)
        self.g_trousers(pal.get("shorts", "#ffffff"), t=0.008, top=0.92, end=0.27, pockets=False)
        name, f, _, w = self.layers[-1]
        sh_c = hexc(pal.get("shorts", "#ffffff"))
        sh_s = hexc(pal.get("shorts_stripe", pal.get("shirt", "#0b7a3e")))

        def shorts_paint(P):
            c = np.tile(sh_c, (len(P), 1))
            c[(np.abs(np.abs(P[:, 0]) - 0.17) < 0.012) & (P[:, 1] < 0.9)] = sh_s
            return c, 0.6, 0
        self.layers[-1] = (name, f, shorts_paint, w)
        sock_c = hexc(pal.get("socks", pal.get("shirt", "#0b7a3e")))
        sock_t = hexc(pal.get("sock_top", pal.get("trim", "#ffffff")))

        def socks(P):
            outs = []
            for side in ("L", "R"):
                lt = self.leg_t(P, side)
                l = (self.g_legL(P) if side == "L" else self.g_legR(P)) - 0.004
                outs.append(smax(l, np.maximum(0.6 - lt, lt - 0.9), 0.003))
            return np.minimum(*outs)

        def sock_paint(P):
            c = np.tile(sock_c, (len(P), 1))
            for side in ("L", "R"):
                lt = self.leg_t(P, side)
                near = np.linalg.norm(P - J("shin." + side), axis=1) < 0.5
                c[near & (lt < 0.64)] = sock_t
            return c, 0.8, 0
        self.add("socks", socks, sock_paint)
        self.g_shoes(col=pal.get("shoes", "#f4f4f2"), sole="#d8d8d4")
        self.g_hair(self.p["hair"], self.p["hair_col"])

    # ---------------------------------------------------------------- skin layer + full SDF
    def finalize(self):
        p = self.p
        sk = hexc(p["skin"])
        lip = hexc(p["lip_col"])
        c0, hs = self._head_frame()

        def skin_paint(P):
            c = np.tile(sk, (len(P), 1))
            flag = np.full(len(P), 1)
            q = (P - c0) / hs + c0
            lips = (sd_ellipsoid(q, (0, 1.6775, 0.106), (0.0225, 0.0125, 0.016)) < 0.0015)
            c[lips] = sk * 0.55 + lip * 0.45
            line = (np.abs(q[:, 1] - 1.678) < 0.0016) & (np.abs(q[:, 0]) < 0.021) & (q[:, 2] > 0.1)
            c[line] = sk * 0.45
            # subtle cheek warmth + darker eyelid crease
            cheek = np.exp(-((np.abs(q[:, 0]) - 0.05) ** 2 + (q[:, 1] - 1.715) ** 2 + (q[:, 2] - 0.085) ** 2) / 0.0006)
            c = c * (1 - 0.08 * cheek[:, None]) + np.array([0.75, 0.32, 0.28]) * 0.08 * cheek[:, None]
            lid = (np.abs(np.abs(q[:, 0]) - 0.037) < 0.022) & (q[:, 1] > 1.757) & (q[:, 1] < 1.768) & (q[:, 2] > 0.09)
            c[lid] *= 0.86
            if p["female"]:
                lash = (np.abs(np.abs(q[:, 0]) - 0.037) < 0.02) & (np.abs(q[:, 1] - 1.7585) < 0.0022) & (q[:, 2] > 0.095)
                c[lash] = hexc("#141010")
            for side in ("L", "R"):
                hand = self.arm_t(P, side) > 0.535
                near = np.linalg.norm(P - J("hand." + side), axis=1) < 0.16
                flag[hand & near] = 5
            return c, 0.62, flag
        self.layers.insert(0, ("skin", self.body, skin_paint, None))

    def sdf(self, P):
        self._cache = {}
        d = None
        for name, f, paint, w in self.layers:
            v = f(P)
            d = v if d is None else np.minimum(d, v)
        return d


def max_(a, b):
    return np.maximum(a, b)


# ----------------------------------------------------------------------------- meshing
def evaluate_grid(ch, h=0.003, coarse=4):
    # the grid must enclose every layer: the ghutra / shemagh drape hangs back to z ≈ -0.29 and a
    # bound of -0.26 left the back of the cloth open (a hole at the shoulder blades)
    lo = np.array([-0.46, -0.012, -0.34])
    hi = np.array([0.46, 2.0, 0.31])
    hc = h * coarse
    nc = np.ceil((hi - lo) / hc).astype(int) + 1
    gx = [lo[i] + np.arange(nc[i]) * hc for i in range(3)]
    C = np.stack(np.meshgrid(*gx, indexing="ij"), -1).reshape(-1, 3)
    dc = np.empty(len(C), np.float32)
    for s in range(0, len(C), 400000):
        dc[s:s + 400000] = ch.sdf(C[s:s + 400000])
    dc = dc.reshape(nc)
    band = np.abs(dc) < hc * 2.2
    b2 = band.copy()
    for ax in range(3):
        for sh in (-1, 1):
            b2 |= np.roll(band, sh, axis=ax)
    nf = (nc - 1) * coarse + 1
    F = np.repeat(np.repeat(np.repeat(dc, coarse, 0), coarse, 1), coarse, 2)[:nf[0], :nf[1], :nf[2]].copy()
    Bm = np.repeat(np.repeat(np.repeat(b2, coarse, 0), coarse, 1), coarse, 2)[:nf[0], :nf[1], :nf[2]]
    idx = np.argwhere(Bm)
    pts = lo + idx * h
    vals = np.empty(len(pts), np.float32)
    for s in range(0, len(pts), 400000):
        vals[s:s + 400000] = ch.sdf(pts[s:s + 400000])
    F[idx[:, 0], idx[:, 1], idx[:, 2]] = vals
    return F, lo, h


def compute_normals(V, Fc):
    n = np.cross(V[Fc[:, 1]] - V[Fc[:, 0]], V[Fc[:, 2]] - V[Fc[:, 0]])
    N = np.zeros_like(V)
    for i in range(3):
        np.add.at(N, Fc[:, i], n)
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    return N


def uv_sphere(c, r, nu=24, nv=16):
    verts, faces = [], []
    for j in range(nv + 1):
        th = math.pi * j / nv
        for i in range(nu + 1):
            ph = 2 * math.pi * i / nu
            # pole points forward (+z) so iris/pupil rings are clean
            verts.append((r * math.sin(th) * math.cos(ph), r * math.sin(th) * math.sin(ph), r * math.cos(th)))
    for j in range(nv):
        for i in range(nu):
            a = j * (nu + 1) + i
            b = a + nu + 1
            faces.append((a, b, a + 1))
            faces.append((a + 1, b, b + 1))
    return np.array(verts) + c, np.array(faces)


# ----------------------------------------------------------------------------- skin weights
TORSO_CHAIN = [("hips", 0.86, 1.07, 0.05), ("spine", 1.07, 1.29, 0.06), ("chest", 1.29, 1.53, 0.06), ("neck", 1.53, 1.635, 0.03), ("head", 1.635, 2.1, 0.022)]


def chain_axial(P, chain):
    W = np.zeros((len(P), len(BONES)))
    y = P[:, 1]
    for bone, y0, y1, eps in chain:
        d = np.maximum(np.maximum(y0 - y, y - y1), 0)
        W[:, BI[bone]] = 1.0 / (d + eps) ** 4
    return W


def segment_weights(P, segs):
    W = np.zeros((len(P), len(BONES)))
    for bone, a, b, eps in segs:
        a = np.asarray(a)
        b = np.asarray(b)
        u = b - a
        L = np.linalg.norm(u)
        u = u / L
        t = (P - a) @ u
        d = np.maximum(np.maximum(-t, t - L), 0)
        r = np.linalg.norm((P - a) - t[:, None] * u, axis=1)
        d = np.sqrt(d * d + (0.12 * r) ** 2)
        W[:, BI[bone]] = 1.0 / (d + eps) ** 4
    return W


def norm_rows(W):
    return W / np.maximum(W.sum(1, keepdims=True), 1e-12)


def body_weights(ch, P):
    groups = {
        "torso": ch.g_torso(P), "head": ch.g_head(P),
        "armL": ch.g_armL(P), "armR": ch.g_armR(P), "legL": ch.g_legL(P), "legR": ch.g_legR(P),
    }
    D = np.stack(list(groups.values()), 1)
    sig = 0.006
    H = np.exp(-(D - D.min(1, keepdims=True)) / sig)
    H /= H.sum(1, keepdims=True)
    names = list(groups.keys())
    W = np.zeros((len(P), len(BONES)))
    tor = norm_rows(chain_axial(P, TORSO_CHAIN[:4]))
    hed = norm_rows(chain_axial(P, TORSO_CHAIN[3:]))
    for gi, g in enumerate(names):
        if g == "torso":
            Wg = tor
        elif g == "head":
            Wg = hed
        elif g.startswith("arm"):
            s = g[-1]
            sh, el, wr = J("upperarm." + s), J("forearm." + s), J("hand." + s)
            tip = wr + (wr - el) / np.linalg.norm(wr - el) * 0.17
            Wg = norm_rows(segment_weights(P, [("upperarm." + s, sh, el, 0.045), ("forearm." + s, el, wr, 0.04), ("hand." + s, wr, tip, 0.02)]))
            t = ch.limb_t(P, sh, el)
            b = sstep(-0.075, 0.035, t)
            Wg = Wg * b[:, None]
            Wg[:, BI["chest"]] += 1 - b
        else:
            s = g[-1]
            hp, kn, an = J("thigh." + s), J("shin." + s), J("foot." + s)
            toe = LP("foot." + s, (0, -0.03, 0.16))
            Wg = norm_rows(segment_weights(P, [("thigh." + s, hp, kn, 0.06), ("shin." + s, kn, an, 0.045), ("foot." + s, an, toe, 0.03)]))
            t = ch.limb_t(P, hp, kn)
            b = sstep(-0.07, 0.07, t)
            Wg = Wg * b[:, None]
            Wg[:, BI["hips"]] += 1 - b
        W += Wg * H[:, gi:gi + 1]
    return W


def special_weights(kind, P, Wb):
    W = np.zeros_like(Wb)
    y = P[:, 1]
    x = P[:, 0]
    if kind == "head":
        W[:, BI["head"]] = 1
    elif kind == "torso":
        # garments that are worn on the trunk only (sleeveless vest, lanyard, badge): no arm influence,
        # otherwise their shoulder/armhole area rides up with a raised arm
        arm = [BI[b] for b in ("upperarm.L", "forearm.L", "hand.L", "upperarm.R", "forearm.R", "hand.R")]
        W = Wb.copy()
        s = W[:, arm].sum(1)
        W[:, arm] = 0
        W[:, BI["chest"]] += s
    elif kind == "drape":
        # head cloth: the crown follows the head; everything below it uses the body weights of the
        # garment underneath, so cloth and robe move together and the shoulders never pierce the cloth
        h = sstep(1.42, 1.66, y)
        W = Wb * (1 - h)[:, None]
        W[:, BI["head"]] += h * 0.85
        W[:, BI["neck"]] += h * 0.15
    elif kind == "hijab":
        h = sstep(1.5, 1.66, y)
        W = Wb * (1 - h)[:, None]
        W[:, BI["head"]] += h
    elif kind == "skirt":
        # above the waist: follow the body; the skirt is shared between the hips and the thighs/shins
        below = sstep(1.0, 0.86, y)
        a = sstep(0.95, 0.5, y) * 0.6
        side = 1 / (1 + np.exp(-x / 0.035))
        sh = sstep(0.5, 0.15, y) * 0.45
        Wk = np.zeros_like(Wb)
        Wk[:, BI["hips"]] = 1 - a
        Wk[:, BI["thigh.L"]] = a * side * (1 - sh)
        Wk[:, BI["thigh.R"]] = a * (1 - side) * (1 - sh)
        Wk[:, BI["shin.L"]] = a * side * sh
        Wk[:, BI["shin.R"]] = a * (1 - side) * sh
        # sleeves / chest keep the body weights
        armish = (Wb[:, [BI[b] for b in ("upperarm.L", "forearm.L", "hand.L", "upperarm.R", "forearm.R", "hand.R")]].sum(1) > 0.5)
        mix = below * (~armish)
        W = Wb * (1 - mix[:, None]) + Wk * mix[:, None]
    return W


def smooth_rule_borders(W, Fc, vtop, rules, rings=4, iters=14):
    """Where a weight rule changes (vest → sleeve, hair → neck, robe → sleeve…) the weights jump between
    neighbouring vertices, so the triangles across the border stretch into thin streaks when a joint
    bends. Diffuse the weights over a band a few rings wide on each side of such borders."""
    import scipy.sparse as sp
    rid = np.array([0 if r is None else hash(r) % 997 + 1 for r in rules])[vtop]
    n = len(W)
    e = np.concatenate([Fc[:, [0, 1]], Fc[:, [1, 2]], Fc[:, [2, 0]]])
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 0]]))), shape=(n, n)).tocsr()
    A.data[:] = 1.0
    diff = rid[e[:, 0]] != rid[e[:, 1]]
    band = np.zeros(n, bool)
    band[e[diff].reshape(-1)] = True
    for _ in range(rings):
        band = band | (A @ band.astype(float) > 0)
    deg = np.asarray(A.sum(1)).ravel()
    Ab = A[band]
    for _ in range(iters):
        W[band] = 0.5 * W[band] + 0.5 * (Ab @ W) / deg[band][:, None]
    return W


def top4(W):
    idx = np.argsort(-W, axis=1)[:, :4]
    w = np.take_along_axis(W, idx, 1)
    w[w < 0.01] = 0
    w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
    return idx.astype(np.int32), w.astype(np.float32)


# ----------------------------------------------------------------------------- build one character
def _layer_top(ch, P):
    ch._cache = {}
    D = np.stack([f(P) for _, f, _, _ in ch.layers], 1)
    ch._cache = {}
    return np.argmin(D, 1)


def refine_borders(ch, V, Fc, levels=2):
    """Subdivide (1→4) the triangles where the paint layer changes, so colour borders (beard, hairline,
    hijab edge, logos, cuffs) are 4× finer than the decimated mesh. Neighbours of refined triangles are
    bisected (red-green refinement): no T-junctions, so the skinned mesh stays watertight."""
    for _ in range(levels):
        nV = len(V)
        tv = _layer_top(ch, V)[Fc]
        tf = _layer_top(ch, V[Fc].mean(1))
        red = (tv[:, 0] != tv[:, 1]) | (tv[:, 1] != tv[:, 2]) | (tv[:, 0] != tf)
        if not red.any():
            break
        E = np.stack([np.sort(Fc[:, [0, 1]], 1), np.sort(Fc[:, [1, 2]], 1), np.sort(Fc[:, [2, 0]], 1)], 1)  # (F,3,2)
        ekey = E[:, :, 0].astype(np.int64) * nV + E[:, :, 1]
        while True:
            marked = np.zeros(0, np.int64) if not red.any() else np.unique(ekey[red].reshape(-1))
            cnt = np.isin(ekey, marked).sum(1)
            grow = (~red) & (cnt >= 2)
            if not grow.any():
                break
            red |= grow
        green = (~red) & (cnt == 1)
        uk = marked
        mid_of = lambda k: nV + np.searchsorted(uk, k)
        a = uk // nV
        b = uk % nV
        V = np.concatenate([V, (V[a] + V[b]) * 0.5])
        R = Fc[red]
        Rk = ekey[red]
        m01, m12, m20 = mid_of(Rk[:, 0]), mid_of(Rk[:, 1]), mid_of(Rk[:, 2])
        f0, f1, f2 = R[:, 0], R[:, 1], R[:, 2]
        newR = np.concatenate([np.stack([f0, m01, m20], 1), np.stack([m01, f1, m12], 1),
                               np.stack([m20, m12, f2], 1), np.stack([m01, m12, m20], 1)])
        G = Fc[green]
        Gk = ekey[green]
        hit = np.isin(Gk, uk)                      # which edge (exactly one) is split
        j = np.argmax(hit, 1)
        # rotate so the split edge is (v0, v1)
        idx = np.stack([j, (j + 1) % 3, (j + 2) % 3], 1)
        Gr = np.take_along_axis(G, idx, 1)
        mg = mid_of(Gk[np.arange(len(G)), j])
        newG = np.concatenate([np.stack([Gr[:, 0], mg, Gr[:, 2]], 1), np.stack([mg, Gr[:, 1], Gr[:, 2]], 1)])
        Fc = np.concatenate([Fc[~(red | green)], newR, newG]).astype(np.int64)
    return V, Fc


def build(ch, out_path, h=0.003):
    t0 = time.time()
    ch.finalize()
    F, lo, h = evaluate_grid(ch, h)
    t1 = time.time()
    V, Fc, _, _ = marching_cubes(F, 0.0, spacing=(h, h, h))
    V = V + lo
    Fc = Fc[:, ::-1].copy()   # outward-facing, Godot (clockwise front) winding fixed below
    t2 = time.time()
    target = ch.p["tris"]
    red = 1.0 - target / len(Fc)
    V, Fc = fast_simplification.simplify(V.astype(np.float32), Fc.astype(np.int32), target_reduction=max(red, 0.0), agg=6)
    V = V.astype(np.float64)
    t3 = time.time()

    # winding check: outward normals should point away from the body axis on average
    N = compute_normals(V, Fc)
    outward = V - np.array([0, 1.0, 0])
    if (N * outward).sum() < 0:
        Fc = Fc[:, ::-1].copy()
    nf0 = len(Fc)
    V, Fc = refine_borders(ch, V, Fc, 2)
    print(f"  border refinement: {nf0} → {len(Fc)} tris")

    # paint per face from the top-most layer at the centroid
    cen = V[Fc].mean(1)
    ch._cache = {}
    names = []
    Ds = []
    for name, f, paint, w in ch.layers:
        names.append(name)
        Ds.append(f(cen))
    Ds = np.stack(Ds, 1)
    top = np.argmin(Ds, 1)
    fcol = np.zeros((len(Fc), 3))
    frough = np.zeros(len(Fc))
    fflag = np.zeros(len(Fc))
    ch._cache = {}
    for li, (name, f, paint, w) in enumerate(ch.layers):
        m = top == li
        if not m.any():
            continue
        c, r, fl = paint(cen[m])
        fcol[m] = c
        frough[m] = r
        fflag[m] = fl

    # vertex weights: body weights, then per-layer special rules (vertex's own top layer)
    ch._cache = {}
    Wb = body_weights(ch, V)
    Dv = np.stack([f(V) for _, f, _, _ in ch.layers], 1)
    vtop = np.argmin(Dv, 1)
    W = Wb.copy()
    for li, (name, f, paint, rule) in enumerate(ch.layers):
        if rule is None:
            continue
        m = vtop == li
        if not m.any():
            continue
        Wsrc = Wb[m]
        if rule in ("drape", "hijab") and "robe" in names:
            # weight transfer: cloth lying on the robe takes the body weights of the robe surface right
            # under it (projected along the robe SDF gradient), so both deform identically
            rf = ch.layers[names.index("robe")][1]
            Pm = V[m]
            ch._cache = {}
            d0 = rf(Pm)
            g = np.zeros_like(Pm)
            for ax in range(3):
                e = np.zeros(3)
                e[ax] = 0.002
                ch._cache = {}
                a = rf(Pm + e)
                ch._cache = {}
                b = rf(Pm - e)
                g[:, ax] = (a - b) / 0.004
            g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)
            Pp = Pm - g * np.clip(d0, 0, 0.08)[:, None]
            ch._cache = {}
            Wsrc = body_weights(ch, Pp)
            ch._cache = {}
        W[m] = special_weights(rule, V[m], Wsrc)
    W = smooth_rule_borders(W, Fc, vtop, [l[3] for l in ch.layers])
    bones, weights = top4(W)

    # eyeballs: separate, finely tessellated, rigid on the head
    eye_V, eye_F, eye_col, eye_flag = [], [], [], []
    base = len(V)
    iris = hexc(ch.p["eye_col"])
    for e in ch.eyes:
        ev, ef = uv_sphere(e, ch.eye_r)
        nrm = (ev - e) / ch.eye_r
        cosf = nrm[:, 2]
        eye_V.append(ev)
        eye_F.append(ef + base)
        base += len(ev)
    EV = np.concatenate(eye_V)
    EF = np.concatenate(eye_F)
    ecen = EV[EF - len(V)].mean(1)
    ecol = np.zeros((len(EF), 3))
    for e in ch.eyes:
        m = np.linalg.norm(ecen - e, axis=1) < ch.eye_r * 1.5
        cz = (ecen[m] - e)[:, 2] / ch.eye_r
        c = np.tile(hexc("#f3efe6"), (m.sum(), 1))
        c[cz > 0.8] = iris
        c[cz > 0.94] = hexc("#0d0a08")
        ecol[m] = c
    # eyeballs counter-clockwise seen from outside, like the body
    en = np.cross(EV[EF[:, 1] - len(V)] - EV[EF[:, 0] - len(V)], EV[EF[:, 2] - len(V)] - EV[EF[:, 0] - len(V)])
    eo = ecen - np.array([ch.eyes[0] if c[0] > 0 else ch.eyes[1] for c in ecen]) if False else None
    out_dir = np.zeros_like(ecen)
    for e in ch.eyes:
        m = np.linalg.norm(ecen - e, axis=1) < ch.eye_r * 1.5
        out_dir[m] = ecen[m] - e
    if (en * out_dir).sum() < 0:
        EF = EF[:, ::-1].copy()
    V = np.concatenate([V, EV])
    Fc = np.concatenate([Fc, EF])
    fcol = np.concatenate([fcol, ecol])
    frough = np.concatenate([frough, np.full(len(EF), 0.12)])
    fflag = np.concatenate([fflag, np.full(len(EF), 8)])
    eb = np.zeros((len(EV), 4), np.int32)
    eb[:, 0] = BI["head"]
    ew = np.zeros((len(EV), 4), np.float32)
    ew[:, 0] = 1
    bones = np.concatenate([bones, eb])
    weights = np.concatenate([weights, ew])

    # un-pose to the bind pose: v_bind = (Σ w_i S_i)^-1 v_pose
    S = np.stack(SKIN)                       # (B,4,4)
    M = np.einsum("vk,vkij->vij", weights, S[bones])
    Minv = np.linalg.inv(M)
    Vh = np.concatenate([V, np.ones((len(V), 1))], 1)
    Vb = np.einsum("vij,vj->vi", Minv, Vh)[:, :3]

    # make sure every eye winding faces outward too (per-part check)
    Nb = compute_normals(Vb, Fc)

    # split vertices where the paint changes (crisp colour borders, smooth shading)
    q = np.concatenate([np.round(fcol * 255), np.round(frough[:, None] * 100), fflag[:, None]], 1).astype(np.int64)
    key_face = q[:, 0] * 1_000_000_000 + q[:, 1] * 1_000_000 + q[:, 2] * 1000 + q[:, 3] * 10 + q[:, 4]
    _, cid = np.unique(key_face, return_inverse=True)
    corner_v = Fc.reshape(-1)
    corner_c = np.repeat(cid, 3)
    ck = corner_v.astype(np.int64) * 100000 + corner_c
    uk, newidx = np.unique(ck, return_inverse=True)
    src_v = (uk // 100000).astype(np.int64)
    src_f = np.zeros(len(uk), np.int64)
    src_f[newidx] = np.repeat(np.arange(len(Fc)), 3)
    out_pos = Vb[src_v].astype(np.float32)
    out_nrm = Nb[src_v].astype(np.float32)
    out_col = np.concatenate([fcol[src_f], np.ones((len(uk), 1))], 1).astype(np.float32)
    out_uv = np.stack([frough[src_f], fflag[src_f] / 10.0], 1).astype(np.float32)
    hc = np.array([0.0, 1.745, 0.012])
    rel = Vb[src_v] - hc
    out_uv2 = np.stack([np.arctan2(-rel[:, 0], -rel[:, 2]) * 0.12, Vb[src_v][:, 1]], 1).astype(np.float32)
    # football shirt: its sculpted position (x, y in UV2, z in UV.x), the space its paint and the
    # shader's joint constants live in (not Vb: un-skinning by blended inverse matrices jitters from
    # vertex to vertex and would break the print's edges into teeth)
    kit = fflag[src_f] == 10
    out_uv2[kit] = V[src_v][kit][:, :2]
    out_uv[kit, 0] = V[src_v][kit][:, 2]
    out_b = bones[src_v].astype(np.int32)
    out_w = weights[src_v].astype(np.float32)
    # Godot treats clockwise triangles as front faces
    out_i = newidx.astype(np.int32).reshape(-1, 3)[:, ::-1].reshape(-1).copy()

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "wb") as fh:
        fh.write(b"HCH2")
        fh.write(struct.pack("<ii", len(out_pos), len(out_i)))
        for arr in (out_pos, out_nrm, out_col, out_uv, out_uv2, out_b, out_w, out_i):
            fh.write(np.ascontiguousarray(arr).tobytes())
    print(f"{ch.name}: grid {time.time() - t0:.1f}s (sdf {t1 - t0:.1f}s, mc {t2 - t1:.1f}s, decimate {t3 - t2:.1f}s) → "
          f"{len(Fc)} tris, {len(out_pos)} verts → {os.path.relpath(out_path, ROOT)}", flush=True)


# ----------------------------------------------------------------------------- the cast
CAST = {
    # player
    "engineer": dict(outfit="engineer", skin="#b57e55", hair="short", beard="short", build=0.25, tris=70000, seed=1.0),
    # municipal staff
    "worker": dict(outfit="worker", skin="#8d5a3a", hair="crop", beard="stubble", build=0.6, belly=0.3, seed=2.0),
    "security": dict(outfit="security", skin="#a06a45", hair="fade", beard="moustache", build=0.8, shoulders=1.06, seed=3.0),
    "receptionist": dict(outfit="thobe", skin="#c48d64", beard="goatee", build=-0.2, lanyard=True, seed=4.0,
                         palette={"robe": "#f1f0ea", "headcloth": "ghutra"}),
    "clerk_glasses": dict(outfit="thobe", skin="#a87350", hair="short", hair_col="#2a221c", beard="moustache", glasses=True, lanyard=True,
                          belly=0.5, build=0.2, seed=5.0, palette={"robe": "#d9d9d4", "headcloth": "none", "shoes": "shoes", "placket": "#cfcfca"}),
    "clerk_shemagh": dict(outfit="thobe", skin="#9b6643", beard="full", beard_col="#17120e", lanyard=True, build=0.4, seed=6.0,
                          palette={"robe": "#efeee7", "headcloth": "shemagh", "shoes": "shoes"}),
    "officer_woman": dict(outfit="abaya", female=True, skin="#c49270", beard="none", hair="none", lanyard=True, glasses=False, seed=7.0,
                          lip_col="#a8605a", palette={"robe": "#141416", "hijab": "#5b4d45", "strap": "#0f7a4a"}),
    "manager": dict(outfit="thobe", skin="#b07850", beard="full", beard_col="#4b4640", age=0.6, belly=0.8, build=0.5, seed=8.0, lanyard=True,
                    palette={"robe": "#f0efe9", "headcloth": "shemagh", "shoes": "shoes"}),
    # citizens
    "citizen_elder": dict(outfit="thobe", skin="#a46c45", beard="full", beard_col="#c9c5bd", brow_col="#8c877f", belly=0.6, build=0.3, seed=9.0,
                          palette={"robe": "#eceae2", "headcloth": "shemagh"}),
    "citizen_young": dict(outfit="thobe", skin="#c08a5f", beard="goatee", build=-0.5, seed=10.0, palette={"robe": "#f1f1ec", "headcloth": "ghutra"}),
    "citizen_casual": dict(outfit="thobe", skin="#8a5636", hair="curly", beard="stubble", build=0.0, seed=11.0,
                           palette={"robe": "#b9a688", "headcloth": "none", "placket": "#a8977b"}),
    # Story Mode: the toddler in his club's kit (Al Ahli green and white), and the same child in the
    # rival club's kit (Al Nassr yellow and blue) for the swap on the catch. Big head and soft, round build;
    # the game scales the rig down and shortens the limbs (scripts/story/toddler.gd).
    # Al Ahli 2026-27 home: green scale-print body, white raglan sleeves with green Three Stripes, green
    # cuffs, white collar (print atlas: assets/characters/kits/ahli_2627.png)
    "toddler_ahli": dict(outfit="kit", skin="#c99068", hair="curly", hair_col="#1c1410", beard="none", head=1.42, jaw=0.82, nose=0.7,
                         build=0.9, belly=0.9, tris=60000, seed=13.0, lip_col="#b8645c",
                         palette={"shirt": "#0e7a4a", "sleeve": "#f7f7f4", "stripes": "#0e7a4a", "collar": "#f7f7f4",
                                  "collar_line": "#0b5e3a", "cuff": "#0e7a4a", "cuff_line": "#f7f7f4",
                                  "shorts": "#f7f7f4", "shorts_stripe": "#0e7a4a", "socks": "#0e7a4a", "sock_top": "#f7f7f4"}),
    # Al Nassr 2026-27 home: yellow knit body, navy Three Stripes on the shoulders, navy collar and cuff
    # bands with gold ornament (simplified to a gold line), navy shorts, yellow socks
    "toddler_nassr": dict(outfit="kit", skin="#c99068", hair="curly", hair_col="#1c1410", beard="none", head=1.42, jaw=0.82, nose=0.7,
                          build=0.9, belly=0.9, tris=60000, seed=13.0, lip_col="#b8645c",
                          palette={"shirt": "#f4cf1f", "sleeve": "#f4cf1f", "stripes": "#14234d", "collar": "#14234d",
                                   "collar_line": "#d9b21c", "cuff": "#14234d", "cuff_line": "#d9b21c",
                                   "shorts": "#14234d", "shorts_stripe": "#f4cf1f", "socks": "#f4cf1f", "sock_top": "#14234d"}),
    "citizen_woman": dict(outfit="abaya", female=True, skin="#b98564", beard="none", hair="none", seed=12.0, lip_col="#9a5650",
                          palette={"robe": "#121214", "hijab": "#121214"}),
}


def main():
    names = sys.argv[1:] or list(CAST.keys())
    for n in names:
        kw = dict(CAST[n])
        ch = Character(n, **kw)
        build(ch, os.path.join(OUT, n + ".bin"))


if __name__ == "__main__":
    main()
