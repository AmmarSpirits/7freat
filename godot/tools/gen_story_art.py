#!/usr/bin/env python3
"""HAFRIYAT Story Mode artwork, drawn from reference photographs (see HAFRIYAT_DEVELOPMENT_LOG.md):

  assets/characters/kits/ahli_2627.png    Al Ahli Saudi FC 2026-27 home shirt print (torso atlas)
  assets/characters/kits/nassr_2627.png   Al Nassr FC 2026-27 home shirt print (torso atlas)
  assets/story/shawaya_logo.png           Shwaiat Al-Khalij (شواية الخليج) round badge
  assets/story/shawaya_side.png           the delivery van's side wrap (badge, Arabic and Latin names, band)
  assets/story/shawaya_rear.png           the van's rear doors
  assets/story/shawaya_fascia.png         the restaurant's shop fascia (Latin · badge · Arabic, as on the real stores)
  assets/characters/kits/school_*.png     the schoolchildren's uniform shirts (fictional Al Rimal Schools badge);
                                          `--school` writes only these

These are recreations, not the official artwork files: crests, sponsor and manufacturer marks are redrawn
to match the published shirts; licensed originals drop in at assets/kits/<club>_crest.png (StoryActor).

Kit atlas layout: left half = shirt front, right half = shirt back, both a planar projection of the
character's rest pose (sculpt space, metres): x in [KX0, KX1], y in [KY0, KY1]; the front is seen from
+z (the wearer's left = +x = image right), the back from -z (mirrored). character.gdshader, mat 10/11.

usage: python3 tools/gen_story_art.py [reference logo image]
       python3 tools/gen_story_art.py --school
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "assets", "fonts")
F_AR_B = os.path.join(FONTS, "IBMPlexSansArabic-Bold.ttf")
F_AR_R = os.path.join(FONTS, "IBMPlexSansArabic-Regular.ttf")
F_AR_SB = os.path.join(FONTS, "IBMPlexSansArabic-SemiBold.ttf")
F_KUFI = os.path.join(FONTS, "ReemKufi.ttf")
F_SERIF = "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"

# kit atlas (keep in step with KIT_RECT in scripts/player/human_rig.gd)
KX0, KX1, KY0, KY1 = -0.22, 0.22, 0.84, 1.56
HALF = 1024
PPM = HALF / (KX1 - KX0)                    # pixels per metre
KH = int(round((KY1 - KY0) * PPM))

AHLI_G = (14, 122, 74)
AHLI_DARK = (8, 88, 56)
AHLI_LIGHT = (40, 150, 96)
WHITE = (250, 250, 247)
NASSR_Y = (244, 207, 31)
NASSR_Y_D = (226, 188, 22)
NAVY = (20, 35, 77)

SHAW_INDIGO = (44, 35, 133)
SHAW_BLACK = (24, 22, 26)
SHAW_RED = (110, 30, 24)


def font(path, px):
    return ImageFont.truetype(path, max(4, int(px)), layout_engine=ImageFont.Layout.RAQM)


def text_img(t, path, px, col, spacing=0, lang=None, direction=None):
    """a tight RGBA image of a line of text (Arabic shaped by raqm)"""
    f = font(path, px)
    kw = {}
    if direction:
        kw["direction"] = direction
    if lang:
        kw["language"] = lang
    if spacing:
        # Latin letter spacing: draw glyph by glyph
        glyphs = [text_img(ch, path, px, col) if ch != " " else Image.new("RGBA", (int(px * 0.3), 1)) for ch in t]
        w = sum(g.width for g in glyphs) + spacing * (len(glyphs) - 1)
        h = max(g.height for g in glyphs)
        im = Image.new("RGBA", (w, h))
        x = 0
        asc = f.getbbox("H")[1]
        for ch, g in zip(t, glyphs):
            if ch != " ":
                gb = f.getbbox(ch)
                im.alpha_composite(g, (x, max(0, gb[1] - asc)))
            x += g.width + spacing
        return im
    bb = f.getbbox(t, **kw)
    im = Image.new("RGBA", (bb[2] - bb[0] + 4, bb[3] - bb[1] + 4))
    ImageDraw.Draw(im).text((2 - bb[0], 2 - bb[1]), t, font=f, fill=col, **kw)
    return im


def paste_c(dst, im, cx, cy):
    dst.alpha_composite(im, (int(round(cx - im.width / 2)), int(round(cy - im.height / 2))))


def fit_h(im, h):
    return im.resize((max(1, int(im.width * h / im.height)), int(h)), Image.LANCZOS)


def fit_w(im, w):
    return im.resize((int(w), max(1, int(im.height * w / im.width))), Image.LANCZOS)


# ------------------------------------------------------------------ marks (drawn large, scaled down)

def adidas_perf(col, w=600):
    """the adidas performance mark: three bars rising left to right, cut by a common slant"""
    s = w / 600.0
    H = 560 * s
    im = Image.new("RGBA", (w, int(H) + 2))
    d = ImageDraw.Draw(im)
    bw, gap = 150 * s, 50 * s
    total = 3 * bw + 2 * gap
    lean = math.tan(math.radians(4))           # nearly upright bars, leaning a touch to the right

    def top(x):                                 # one common cut rising to the right
        return H * 0.78 - (H * 0.78) * (x / total)
    for i in range(3):
        x0 = i * (bw + gap)
        x1 = x0 + bw
        t0, t1 = top(x0), top(x1)
        d.polygon([(x0, H), (x1, H), (x1 + (H - t1) * lean, t1), (x0 + (H - t0) * lean, t0)], fill=col)
    return im


def ahli_crest(w=600):
    """Al Ahli crest: a heater shield, white outline, green field, white palm and the club name"""
    h = int(w * 1.18)
    im = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(im)

    def shield(inset):
        pts = []
        x0, x1 = inset, w - inset
        top = inset + w * 0.02
        # gently arched top
        for i in range(21):
            u = i / 20
            pts.append((x0 + (x1 - x0) * u, top + math.sin(u * math.pi) * -w * 0.0 + abs(u - 0.5) * w * 0.05))
        # sides down to the point
        mid_y = h * 0.6
        for i in range(1, 21):
            u = i / 20
            x = x1 - (x1 - w / 2) * (u ** 1.6)
            y = mid_y + (h - inset - mid_y) * u
            pts.append((x, y if u < 1 else h - inset))
        for i in range(19, 0, -1):
            u = i / 20
            x = x0 + (w / 2 - x0) * (u ** 1.6)
            y = mid_y + (h - inset - mid_y) * u
            pts.append((x, y))
        pts.append((x0, mid_y))
        pts.insert(21, (x1, mid_y))
        return pts

    d.polygon(shield(4), fill=WHITE)
    d.polygon(shield(w * 0.07), fill=(6, 96, 58))
    d.line(shield(w * 0.115) + [shield(w * 0.115)[0]], fill=WHITE, width=max(2, int(w * 0.018)))
    # palm: trunk and fronds
    cx, ty = w / 2, h * 0.36
    d.line([(cx, ty), (cx + w * 0.02, h * 0.5)], fill=WHITE, width=int(w * 0.035))
    for a, L in ((-160, 0.17), (-125, 0.16), (-90, 0.13), (-55, 0.16), (-20, 0.17), (-180, 0.12), (0, 0.12)):
        r = math.radians(a)
        pts = []
        for i in range(9):
            u = i / 8
            pts.append((cx + math.cos(r) * w * L * u, ty + math.sin(r) * w * L * u + (u * u) * w * 0.07))
        d.line(pts, fill=WHITE, width=int(w * 0.028), joint="curve")
    # swords under the palm (the club's crossed blades), and the name
    for sgn in (-1, 1):
        d.line([(cx - sgn * w * 0.16, h * 0.53), (cx + sgn * w * 0.16, h * 0.47)], fill=WHITE, width=int(w * 0.016))
    name = fit_w(text_img("النادي الأهلي السعودي", F_AR_B, 120, WHITE), w * 0.6)
    paste_c(im, name, cx, h * 0.64)
    yr = fit_h(text_img("1937", F_AR_B, 100, WHITE), h * 0.07)
    paste_c(im, yr, cx, h * 0.76)
    return im


PENINSULA = None


def nassr_crest(w=600):
    """Al Nassr crest (2025-): navy roundel, NASSR over the top, RIYADH 1955 below, a gold disc with
    the Arabian Peninsula in navy"""
    im = Image.new("RGBA", (w, w))
    d = ImageDraw.Draw(im)
    c = w / 2
    d.ellipse([2, 2, w - 2, w - 2], fill=NAVY)
    r_ring = w * 0.455
    d.ellipse([c - r_ring, c - r_ring, c + r_ring, c + r_ring], outline=NASSR_Y, width=max(2, int(w * 0.012)))
    r_in = w * 0.3
    d.ellipse([c - r_in, c - r_in, c + r_in, c + r_in], fill=NASSR_Y)
    # the peninsula: a simplified outline (Red Sea coast, Yemen, Oman, the Gulf), navy on gold
    pen = [(-0.55, -0.62), (-0.25, -0.7), (0.05, -0.55), (0.18, -0.3), (0.3, -0.18), (0.45, -0.08), (0.62, 0.02),
           (0.7, 0.2), (0.55, 0.35), (0.35, 0.5), (0.05, 0.6), (-0.15, 0.55), (-0.25, 0.38), (-0.38, 0.12),
           (-0.5, -0.15), (-0.62, -0.42)]
    sc = r_in * 0.82
    d.polygon([(c + x * sc, c + y * sc) for x, y in pen], fill=NAVY)
    # the crest's gold monogram over the map (a stylised "ال" with a bar)
    d.rectangle([c - sc * 0.32, c - sc * 0.32, c - sc * 0.2, c + sc * 0.3], fill=NASSR_Y)
    d.rectangle([c - sc * 0.32, c + sc * 0.2, c + sc * 0.34, c + sc * 0.3], fill=NASSR_Y)
    d.rectangle([c - sc * 0.02, c - sc * 0.4, c + sc * 0.08, c + sc * 0.22], fill=NASSR_Y)
    _arc_text(im, "NASSR", F_AR_B, w * 0.085, NASSR_Y, c, c, w * 0.375, top=True, spread=60)
    _arc_text(im, "RIYADH 1955", F_AR_B, w * 0.07, NASSR_Y, c, c, w * 0.375, top=False, spread=100)
    return im


def _arc_text(im, t, path, px, col, cx, cy, r, top=True, spread=60):
    """Latin letters set one by one along an arc (centred on the top or the bottom of a circle)"""
    f = font(path, px)
    widths = [f.getlength(ch) for ch in t]
    total = sum(widths)
    ang_per_px = math.radians(spread) / max(total, 1)
    a = -total / 2
    for ch, wd in zip(t, widths):
        mid = (a + wd / 2) * ang_per_px
        a += wd
        if ch == " ":
            continue
        g = text_img(ch, path, px, col)
        if top:
            ang = -math.pi / 2 + mid
            rot = -math.degrees(mid)
        else:
            ang = math.pi / 2 - mid
            rot = math.degrees(mid)
        gr = g.rotate(rot, resample=Image.BICUBIC, expand=True)
        x = cx + math.cos(ang) * r
        y = cy + math.sin(ang) * r
        paste_c(im, gr, x, y)


def amaala_sun(col, w=600):
    """AMAALA's mark: a ring of wavy rays radiating from an open centre"""
    im = Image.new("RGBA", (w, w))
    d = ImageDraw.Draw(im)
    c = w / 2
    n = 34
    for i in range(n):
        a0 = i * 2 * math.pi / n
        pts = []
        for k in range(28):
            u = k / 27
            r = w * (0.14 + 0.34 * u)
            a = a0 + 0.11 * math.sin(u * math.pi * 2.2) * (0.4 + u)
            pts.append((c + math.cos(a) * r, c + math.sin(a) * r))
        d.line(pts, fill=col, width=max(2, int(w * 0.022)), joint="curve")
    return im


def humain_mark(col, w=1400):
    """HUMAIN wordmark: geometric capitals, the H drawn as twin bars"""
    t = text_img("HUMAIN", F_AR_SB, 300, col, spacing=40)
    return t


# ------------------------------------------------------------------ kits

def kit_px(x, y, back=False):
    u = (x - KX0) * PPM if not back else HALF + (KX1 - x) * PPM
    return u, (KY1 - y) * PPM


def scales(img, base, dark, light, x0, x1):
    """Al Ahli's scale texture: rows of arched scales with concentric ridges, each row overlapping the
    one below (about 3.4 cm across on an adult shirt)"""
    d = ImageDraw.Draw(img)
    sw = 0.034 * PPM
    sh = 0.026 * PPM
    rows = int(KH / (sh * 0.62)) + 3
    for r in range(rows, -1, -1):          # bottom rows first: the row above overlaps them
        y = r * sh * 0.62 - sh * 0.5
        off = (r % 2) * sw * 0.5
        x = x0 - sw + off
        while x < x1 + sw:
            for k, (col, s) in enumerate(((dark, 1.0), (base, 0.86), (dark, 0.7), (base, 0.6), (dark, 0.42), (base, 0.33))):
                rw, rh = sw * 0.5 * s, sh * s
                d.pieslice([x + sw / 2 - rw, y + sh - rh, x + sw / 2 + rw, y + sh + rh], 180, 360, fill=col)
            d.arc([x + sw * 0.1, y + sh * 0.12, x + sw * 0.9, y + sh * 1.9], 200, 340, fill=light, width=max(1, int(PPM * 0.0012)))
            x += sw
    return img


def knit(img, strength=10, period=0.0045, hexa=True):
    """the fabric: a fine dimpled knit (darker dots on a hex grid)"""
    a = np.asarray(img).astype(np.float32)
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    p = period * PPM
    row = np.floor(yy / (p * 0.866))
    xo = xx + (row % 2) * p * 0.5 if hexa else xx
    fx = (xo / p) % 1.0 - 0.5
    fy = (yy / (p * 0.866)) % 1.0 - 0.5
    dot = np.clip(1.0 - np.sqrt(fx * fx + fy * fy) / 0.32, 0, 1)
    a[..., :3] *= (1.0 - dot[..., None] * strength / 255.0)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), img.mode)


def kit_ahli():
    im = Image.new("RGBA", (HALF * 2, KH), AHLI_G + (255,))
    scales(im, AHLI_G, AHLI_DARK, AHLI_LIGHT, 0, HALF * 2)
    im = knit(im, 14)
    # front: adidas (wearer's right = image left), crest (wearer's left), AMAALA in the middle
    def put(mark, x, y, size, by="w"):
        m = fit_w(mark, size * PPM) if by == "w" else fit_h(mark, size * PPM)
        u, v = kit_px(x, y)
        paste_c(im, m, u, v)
    put(adidas_perf(WHITE), -0.078, 1.405, 0.046)
    put(ahli_crest(), 0.078, 1.398, 0.064, by="h")
    put(amaala_sun(WHITE), 0.0, 1.255, 0.118)
    put(text_img("أمالا", F_AR_SB, 220, WHITE), 0.0, 1.163, 0.036, by="h")
    put(text_img("AMAALA", F_AR_R, 160, WHITE, spacing=36), 0.0, 1.128, 0.08)
    # back: a small club crest under the collar
    m = fit_h(ahli_crest(), 0.034 * PPM)
    u, v = kit_px(0.0, 1.47, back=True)
    paste_c(im, m, u, v)
    return im


def kit_nassr():
    im = Image.new("RGBA", (HALF * 2, KH), NASSR_Y + (255,))
    # the honeycomb knit, plus a soft engineered-mesh tonal band down the flanks
    im = knit(im, 22, 0.005)
    d = ImageDraw.Draw(im)

    def put(mark, x, y, size, by="w"):
        m = fit_w(mark, size * PPM) if by == "w" else fit_h(mark, size * PPM)
        u, v = kit_px(x, y)
        paste_c(im, m, u, v)
    put(adidas_perf(NAVY), -0.078, 1.405, 0.046)
    put(nassr_crest(), 0.078, 1.4, 0.06, by="h")
    put(humain_mark(NAVY), 0.0, 1.245, 0.2)
    u, v = kit_px(0.0, 1.47, back=True)
    paste_c(im, fit_h(nassr_crest(), 0.03 * PPM), u, v)
    return im


# ------------------------------------------------------------------ Shwaiat Al-Khalij

def _polar_warp(strip, size, r_out, r_in, a_mid, a_span):
    """bend a flat text strip onto the annulus r_in..r_out, centred on angle a_mid (radians, y down),
    spanning a_span; the strip's top edge goes on the outside"""
    s = np.asarray(strip).astype(np.float32)
    sh, sw = s.shape[:2]
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    c = size / 2
    dx, dy = xx - c, yy - c
    r = np.sqrt(dx * dx + dy * dy)
    a = np.arctan2(dy, dx)
    da = (a - a_mid + np.pi) % (2 * np.pi) - np.pi
    u = (da / a_span + 0.5) * (sw - 1)
    v = (r_out - r) / (r_out - r_in) * (sh - 1)
    ok = (u >= 0) & (u <= sw - 1) & (v >= 0) & (v <= sh - 1)
    ui = np.clip(u, 0, sw - 1).astype(int)
    vi = np.clip(v, 0, sh - 1).astype(int)
    out = np.zeros((size, size, 4), np.float32)
    out[ok] = s[vi[ok], ui[ok]]
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def gulf_shape(ref_path, size):
    """the badge's indigo Gulf silhouette, traced from the reference image (indigo pixels inside the ring),
    upscaled and smoothed to a clean vector-like edge"""
    ref = Image.open(ref_path).convert("RGB")
    a = np.asarray(ref).astype(np.int32)
    # the badge in the menu header photo: find it as the indigo ring's bounding box
    ind = (a[..., 2] - a[..., 0] > 40) & (a[..., 2] > 60) & (a[..., 0] < 90)
    ys, xs = np.nonzero(ind[: a.shape[0] // 4])
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    cx, cy, R = (x0 + x1) / 2, (y0 + y1) / 2, max(x1 - x0, y1 - y0) / 2
    crop = ref.crop((int(cx - R), int(cy - R), int(cx + R), int(cy + R))).resize((size, size), Image.LANCZOS)
    b = np.asarray(crop).astype(np.int32)
    yy, xx = np.mgrid[0:size, 0:size]
    rr = np.sqrt((xx - size / 2) ** 2 + (yy - size / 2) ** 2) / (size / 2)
    m = (b[..., 2] - b[..., 0] > 30) & (rr < 0.74)
    mask = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(size * 0.006))
    mask = mask.point(lambda p: 255 if p > 110 else 0).filter(ImageFilter.GaussianBlur(1.2))
    return mask


def shawaya_logo(ref_path, size=1024):
    im = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(im)
    c = size / 2
    R = size / 2 - 2
    d.ellipse([c - R, c - R, c + R, c + R], fill=SHAW_INDIGO)
    ri = R * 0.86
    d.ellipse([c - ri, c - ri, c + ri, c + ri], fill=(255, 255, 255))
    # the inner black arc, open across the top where the name runs
    rb = R * 0.79
    d.arc([c - rb, c - rb, c + rb, c + rb], 8, 172, fill=SHAW_BLACK, width=int(size * 0.014))
    # the name, arched along the top inside the ring
    name = text_img("شواية الخليج", F_AR_B, 260, SHAW_BLACK)
    strip = Image.new("RGBA", (name.width + 20, name.height + 10))
    strip.alpha_composite(name, (10, 5))
    arc = _polar_warp(strip, size, R * 0.835, R * 0.835 - (R * 0.835 - R * 0.62) * 0.8, -math.pi / 2, math.radians(158))
    im.alpha_composite(arc)
    # "since 1990" between two hairlines
    since = fit_h(text_img("منذ 1990", F_AR_B, 160, SHAW_BLACK), size * 0.058)
    paste_c(im, since, c, c - R * 0.33)
    for dy in (-0.43, -0.23):
        d.line([(c - R * 0.13, c + R * dy), (c + R * 0.13, c + R * dy)], fill=(150, 150, 150), width=max(2, int(size * 0.004)))
    # the Gulf silhouette (traced) in indigo
    saved = os.path.join(ROOT, "tools", "data", "shawaya_gulf_mask.png")
    mask = None
    if ref_path and os.path.exists(ref_path):
        mask = gulf_shape(ref_path, size)
        os.makedirs(os.path.dirname(saved), exist_ok=True)
        mask.save(saved)
    elif os.path.exists(saved):
        mask = Image.open(saved).convert("L").resize((size, size), Image.LANCZOS)
    if mask is not None:
        layer = Image.new("RGBA", (size, size), SHAW_INDIGO + (255,))
        layer.putalpha(mask)
        im.alpha_composite(layer)
    # the kettle grill: a red-brown bowl rim over a black bowl on three legs
    gy = c + R * 0.33
    gw = R * 0.36
    d.ellipse([c - gw, gy - R * 0.045, c + gw, gy + R * 0.045], fill=SHAW_RED)
    d.chord([c - gw, gy - R * 0.2, c + gw, gy + R * 0.2], 0, 180, fill=SHAW_BLACK)
    lw = int(size * 0.02)
    d.line([(c - gw * 0.35, gy + R * 0.16), (c - gw * 0.7, gy + R * 0.46)], fill=SHAW_BLACK, width=lw)
    d.line([(c + gw * 0.35, gy + R * 0.16), (c + gw * 0.7, gy + R * 0.46)], fill=SHAW_BLACK, width=lw)
    d.line([(c, gy + R * 0.18), (c, gy + R * 0.48)], fill=SHAW_BLACK, width=lw)
    # clip to the disc
    alpha = Image.new("L", (size, size))
    ImageDraw.Draw(alpha).ellipse([c - R, c - R, c + R, c + R], fill=255)
    im.putalpha(Image.fromarray(np.minimum(np.asarray(im.split()[3]), np.asarray(alpha))))
    return im


def shawaya_side(logo):
    """the van's side wrap (3.6 m x 1.1 m, transparent where the white paint shows): the badge, the
    Arabic name very large, the Latin name, and the brand's indigo band along the sill"""
    W, H = 2560, 782
    im = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(im)
    band_h = int(H * 0.2)
    d.rectangle([0, H - band_h, W, H], fill=SHAW_INDIGO)
    d.rectangle([0, H - band_h - 18, W, H - band_h - 8], fill=SHAW_RED)
    bl = fit_h(logo, H * 0.74)
    paste_c(im, bl, W * 0.17, H * 0.42)
    ar = fit_h(text_img("شواية الخليج", F_KUFI, 400, SHAW_INDIGO), H * 0.42)
    if ar.width > W * 0.58:
        ar = fit_w(ar, W * 0.58)
    paste_c(im, ar, W * 0.64, H * 0.3)
    en = fit_h(text_img("Shwaiat Al-Khalij", F_SERIF, 240, SHAW_INDIGO), H * 0.15)
    paste_c(im, en, W * 0.64, H * 0.6)
    tag = fit_h(text_img("مشويات على الفحم · منذ 1990", F_AR_SB, 200, (255, 255, 255)), band_h * 0.52)
    paste_c(im, tag, W * 0.64, H - band_h / 2)
    return im


def shawaya_rear(logo):
    W, H = 1024, 1024
    im = Image.new("RGBA", (W, H))
    paste_c(im, fit_h(logo, H * 0.5), W / 2, H * 0.32)
    ar = fit_w(text_img("شواية الخليج", F_KUFI, 300, SHAW_INDIGO), W * 0.84)
    paste_c(im, ar, W / 2, H * 0.7)
    en = fit_w(text_img("Shwaiat Al-Khalij", F_SERIF, 200, SHAW_INDIGO), W * 0.6)
    paste_c(im, en, W / 2, H * 0.87)
    return im


def shawaya_fascia(logo):
    """the shopfront: a pale aluminium panel, the Latin name left, the badge, the Arabic name right"""
    W, H = 3072, 560
    im = Image.new("RGBA", (W, H), (226, 226, 230, 255))
    d = ImageDraw.Draw(im)
    for y in range(0, H, 140):                       # the panel joints
        d.line([(0, y), (W, y)], fill=(205, 205, 210), width=3)
    paste_c(im, fit_h(logo, H * 0.84), W * 0.44, H / 2)
    en = fit_h(text_img("Shwaiat Al-Khalij", F_SERIF, 300, SHAW_INDIGO), H * 0.3)
    if en.width > W * 0.3:
        en = fit_w(en, W * 0.3)
    paste_c(im, en, W * 0.2, H / 2)
    ar = fit_h(text_img("شواية الخليج", F_KUFI, 400, SHAW_INDIGO), H * 0.6)
    if ar.width > W * 0.34:
        ar = fit_w(ar, W * 0.34)
    paste_c(im, ar, W * 0.75, H * 0.47)
    return im


# ------------------------------------------------------------------ school uniforms (Cinematic Three)
SCHOOL_NAVY = (22, 42, 86)


def school_badge(w=400):
    """the (fictional) Al Rimal Schools badge: a navy shield, a gold rim, an open book and the initials"""
    h = int(w * 1.2)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    shield = [(w * 0.08, h * 0.06), (w * 0.92, h * 0.06), (w * 0.92, h * 0.55), (w * 0.5, h * 0.96), (w * 0.08, h * 0.55)]
    d.polygon(shield, fill=(212, 170, 48))
    inner = [(w * 0.16, h * 0.12), (w * 0.84, h * 0.12), (w * 0.84, h * 0.52), (w * 0.5, h * 0.86), (w * 0.16, h * 0.52)]
    d.polygon(inner, fill=SCHOOL_NAVY)
    # an open book
    d.polygon([(w * 0.27, h * 0.5), (w * 0.5, h * 0.56), (w * 0.73, h * 0.5), (w * 0.73, h * 0.66), (w * 0.5, h * 0.72), (w * 0.27, h * 0.66)], fill=(245, 245, 240))
    d.line([(w * 0.5, h * 0.56), (w * 0.5, h * 0.72)], fill=SCHOOL_NAVY, width=max(2, w // 60))
    t = fit_w(text_img("مدارس الرمال", F_AR_B, 160, (245, 245, 240)), w * 0.6)
    paste_c(im, t, w * 0.5, h * 0.3)
    return im


def school_kit(base):
    im = Image.new("RGBA", (HALF * 2, KH), base + (255,))
    im = knit(im, 8, 0.004)
    d = ImageDraw.Draw(im)
    # chest pocket outline and the badge over it (wearer's left = +x = image right)
    u0, v0 = kit_px(0.03, 1.425)
    u1, v1 = kit_px(0.125, 1.33)
    seam = tuple(max(0, c - 40) for c in base)
    d.rectangle([u0, v0, u1, v1], outline=seam, width=max(2, int(PPM * 0.0025)))
    m = fit_h(school_badge(), 0.07 * PPM)
    u, v = kit_px(0.078, 1.385)
    paste_c(im, m, u, v)
    # a button placket down the front
    pu0, pv0 = kit_px(-0.012, 1.5)
    pu1, pv1 = kit_px(0.012, 1.3)
    d.rectangle([pu0, pv0, pu1, pv1], outline=seam, width=max(2, int(PPM * 0.002)))
    for k in range(3):
        bu, bv = kit_px(0.0, 1.47 - k * 0.06)
        r = PPM * 0.0055
        d.ellipse([bu - r, bv - r, bu + r, bv + r], fill=(235, 235, 230), outline=seam)
    return im


def school_kits():
    kits = os.path.join(ROOT, "assets", "characters", "kits")
    os.makedirs(kits, exist_ok=True)
    school_kit((246, 246, 242)).save(os.path.join(kits, "school_white.png"))
    school_kit((168, 204, 236)).save(os.path.join(kits, "school_blue.png"))
    print("wrote school uniforms (kit atlas %dx%d)" % (HALF * 2, KH))


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--school":
        school_kits()
        return
    ref = sys.argv[1] if len(sys.argv) > 1 else None
    kits = os.path.join(ROOT, "assets", "characters", "kits")
    story = os.path.join(ROOT, "assets", "story")
    os.makedirs(kits, exist_ok=True)
    os.makedirs(story, exist_ok=True)
    kit_ahli().save(os.path.join(kits, "ahli_2627.png"))
    kit_nassr().save(os.path.join(kits, "nassr_2627.png"))
    logo = shawaya_logo(ref)
    logo.save(os.path.join(story, "shawaya_logo.png"))
    shawaya_side(logo).save(os.path.join(story, "shawaya_side.png"))
    shawaya_rear(logo).save(os.path.join(story, "shawaya_rear.png"))
    shawaya_fascia(logo).save(os.path.join(story, "shawaya_fascia.png"))
    print("kit atlas %dx%d (%.0f px/m); wrote kits and Shwaiat Al-Khalij art" % (HALF * 2, KH, PPM))


if __name__ == "__main__":
    main()
