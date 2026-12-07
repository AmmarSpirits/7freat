#!/usr/bin/env python3
"""HAFRIYAT texture generator: tileable surface textures (+ normal maps) for the Al Rimal city.
usage: python3 tools/gen_textures.py <out dir>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

rng = np.random.default_rng(11)



def make_glass_n(out):
    # curtain-wall normal map matching glass.png (2x2 panes per tile, mullions at x 0..6, transoms at y 0..10):
    # every pane is slightly tilted and pillowed, as real glazing is, so sky reflections break up pane by pane
    rng = np.random.default_rng(71)
    H = W = 256
    n = np.zeros((H, W, 3)); n[..., 2] = 1.0
    yy, xx = np.mgrid[0:H, 0:W]
    for qx in (0, 128):
        for qy in (0, 128):
            x0, x1, y0, y1 = qx + 6, qx + 128, qy + 10, qy + 128
            tx, ty = rng.uniform(-0.07, 0.07, 2)
            u = (xx[y0:y1, x0:x1] - (x0 + x1) / 2) / ((x1 - x0) / 2)
            v = (yy[y0:y1, x0:x1] - (y0 + y1) / 2) / ((y1 - y0) / 2)
            n[y0:y1, x0:x1, 0] = tx + u * 0.035
            n[y0:y1, x0:x1, 1] = ty - v * 0.035
    # bevelled mullion edges
    for x in (0, 128):
        n[:, x, 0] = -0.5; n[:, x + 5, 0] = 0.5
    for y in (0, 128):
        n[y, :, 1] = 0.5; n[y + 9, :, 1] = -0.5
    l = np.linalg.norm(n, axis=2, keepdims=True); n /= l
    img = ((n * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(out, 'glass_n.png'))

def hexc(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=float)


def tile_noise(n, scale, octaves=4, seed=0):
    """tileable value noise in [0,1]"""
    r = np.random.default_rng(seed)
    out = np.zeros((n, n))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        g = max(2, int(scale * 2 ** o))
        grid = r.random((g, g))
        img = Image.fromarray((grid * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
        # make tileable: wrap by building from a tiled grid
        big = np.tile(grid, (3, 3))
        img = Image.fromarray((big * 255).astype(np.uint8)).resize((n * 3, n * 3), Image.BICUBIC)
        a = np.asarray(img, dtype=float)[n:2 * n, n:2 * n] / 255
        out += a * amp
        tot += amp
        amp *= 0.5
    return out / tot


def speckle(arr, count, cols, smin, smax, alpha=1.0):
    h, w = arr.shape[:2]
    for i in range(count):
        c = cols[i % len(cols)]
        s = int(rng.uniform(smin, smax))
        x, y = rng.integers(0, w), rng.integers(0, h)
        xs = (np.arange(x, x + s) % w)
        ys = (np.arange(y, y + s) % h)
        arr[np.ix_(ys, xs)] = arr[np.ix_(ys, xs)] * (1 - alpha) + c * alpha


def normal_from_height(hm, strength=2.0):
    dx = (np.roll(hm, -1, 1) - np.roll(hm, 1, 1)) * strength
    dy = (np.roll(hm, -1, 0) - np.roll(hm, 1, 0)) * strength
    nz = np.ones_like(hm)
    l = np.sqrt(dx * dx + dy * dy + nz * nz)
    n = np.stack([-dx / l, dy / l, nz / l], -1)
    return ((n * 0.5 + 0.5) * 255).astype(np.uint8)


def save(out, name, arr, normal_h=None, strength=2.0):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(out, name + '.png'))
    if normal_h is not None:
        Image.fromarray(normal_from_height(normal_h, strength)).save(os.path.join(out, name + '_n.png'))


def base(n, col, var=18, scale=6, seed=1):
    nz = tile_noise(n, scale, 5, seed)
    a = np.zeros((n, n, 3)) + hexc(col)
    a += (nz[..., None] - 0.5) * var * 2
    return a, nz


def pebbles(arr, hm, r, count, cols, rmin, rmax):
    """round, soft-edged stones (tileable): lit from above, shadowed below, raised in the height map.
    Replaces square speckles for close-up surfaces (excavation walls), which read as pixel blocks."""
    h, w = arr.shape[:2]
    for i in range(count):
        c = cols[i % len(cols)] * r.uniform(0.85, 1.15)
        rad = r.uniform(rmin, rmax)
        cx, cy = r.uniform(0, w), r.uniform(0, h)
        ex = r.uniform(0.7, 1.3)                       # slightly oval
        R = int(np.ceil(rad * 1.6)) + 2
        xs = np.arange(int(cx) - R, int(cx) + R + 1)
        ys = np.arange(int(cy) - R, int(cy) + R + 1)
        X, Y = np.meshgrid(xs, ys)
        d = np.sqrt(((X - cx) / ex) ** 2 + ((Y - cy) * ex) ** 2) / rad
        m = np.clip(1.6 - d * 1.6, 0, 1) ** 1.5          # soft edge
        if m.max() <= 0:
            continue
        shade = 1.0 + 0.22 * np.clip(-(Y - cy) / rad, -1, 1)   # top lighter, bottom darker
        yi, xi = Y % h, X % w
        arr[yi, xi] = arr[yi, xi] * (1 - m[..., None]) + (c * shade[..., None]) * m[..., None]
        hm[yi, xi] = np.maximum(hm[yi, xi], m * 0.9)


def make_dirt(out, N=512):
    # excavation dirt: horizontal soil strata (wall texture is mapped with v = depth), fine grain and round
    # pebbles of a few sizes (soft-edged; the earlier square speckles looked like pixel blocks up close)
    r = np.random.default_rng(606)
    a, nz = base(N, '#7a5a3c', 22, 6, 6)
    grad = np.linspace(0, 1, N)[:, None]
    strata = np.interp(grad, [0, 0.3, 0.7, 1], [0, -18, -34, -52])
    a += strata[..., None]
    for i in range(7):
        y = int(i * N / 7 + r.uniform(0, 30))
        th = int(r.uniform(3, 9))
        ramp = np.sin(np.linspace(0, np.pi, th))[:, None, None]
        a[y:y + th] *= 1 - 0.14 * ramp[: a[y:y + th].shape[0]]
    grain = tile_noise(N, 96, 2, 66)
    a += (grain[..., None] - 0.5) * 26
    hm = nz * 0.35 + grain * 0.25
    stones = [hexc('#4b3a2a'), hexc('#9a7a58'), hexc('#7d6448'), hexc('#a08f7a'), hexc('#b8a48a')]
    pebbles(a, hm, r, 2600, stones, 0.8, 2.0)
    pebbles(a, hm, r, 420, stones, 2.2, 4.5)
    pebbles(a, hm, r, 40, stones, 5.0, 8.0)
    a = np.asarray(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.4)), dtype=float)
    save(out, 'dirt', a, hm, 3)


def main():
    if len(sys.argv) > 2 and sys.argv[2] == 'dirt':
        make_dirt(sys.argv[1])
        return
    out = sys.argv[1] if len(sys.argv) > 1 else 'assets/textures'
    os.makedirs(out, exist_ok=True)
    N = 512

    # asphalt: dark grey with aggregate speckle, slight tar patches
    a, nz = base(N, '#45464a', 14, 5, 2)
    stones = np.zeros((N, N))
    for i in range(26000):
        x, y = rng.integers(0, N, 2)
        v = rng.uniform(-38, 34)
        a[y, x] += v
        stones[y, x] = rng.uniform(0.3, 1)
    stones = np.asarray(Image.fromarray((stones * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8)), float) / 255
    save(out, 'asphalt', a, nz * 0.6 + stones * 1.2, 3)

    a, nz = base(N, '#2b2c30', 10, 5, 3)
    speckle(a, 9000, [hexc('#222327'), hexc('#36373b'), hexc('#1d1e21')], 1, 3)
    save(out, 'patch', a, nz, 2)

    # interlocking concrete pavers (very common on Al Rimal sidewalks)
    n = 256
    a = np.zeros((n, n, 3)) + hexc('#cbbfa9')
    hm = np.zeros((n, n))
    pal = [hexc('#c9bca5'), hexc('#bba98d'), hexc('#d6cab5'), hexc('#b39f84')]
    bw, bh = 64, 32
    for row in range(n // bh):
        off = (bw // 2) if row % 2 else 0
        for col in range(-1, n // bw + 1):
            x0 = col * bw + off
            c = pal[(row * 3 + col * 7) % 4] + rng.uniform(-6, 6)
            xs = np.arange(x0 + 2, x0 + bw - 2) % n
            ys = np.arange(row * bh + 2, row * bh + bh - 2)
            a[np.ix_(ys, xs)] = c
            hm[np.ix_(ys, xs)] = 1
    hm = np.asarray(Image.fromarray((hm * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255
    a += (tile_noise(n, 8, 4, 4)[..., None] - 0.5) * 20
    save(out, 'sidewalk', a, hm, 4)

    # desert sand with wind ripples
    a, nz = base(N, '#d9b98a', 20, 4, 5)
    yy, xx = np.mgrid[0:N, 0:N]
    rip = np.sin((yy + nz * 60) / N * 2 * np.pi * 22) * 0.5 + 0.5
    a += (rip[..., None] - 0.5) * 10
    speckle(a, 12000, [hexc('#cfae7e'), hexc('#e2c597'), hexc('#c9a473'), hexc('#e8cfa5')], 1, 3, 0.7)
    save(out, 'sand', a, nz * 0.5 + rip * 0.35, 2)

    make_dirt(out, N)

    a, nz = base(256, '#8d8a84', 16, 8, 7)
    hm = np.zeros((256, 256))
    for i in range(5000):
        x, y = rng.integers(0, 256, 2)
        r = rng.integers(1, 4)
        c = hexc(['#6f6c66', '#a7a49d', '#5d5a55', '#b9b5ad'][i % 4])
        a[max(0, y - r):y + r, max(0, x - r):x + r] = c
        hm[max(0, y - r):y + r, max(0, x - r):x + r] = rng.uniform(0.4, 1)
    save(out, 'gravel', a, hm, 4)

    a, nz = base(256, '#5f8f3a', 22, 10, 8)
    speckle(a, 9000, [hexc('#4f7f2b'), hexc('#7faa4a'), hexc('#86a457'), hexc('#466f24')], 1, 2)
    save(out, 'grass', a, nz, 2)

    a, nz = base(256, '#aaa7a1', 12, 6, 9)
    speckle(a, 4000, [hexc('#9b9892'), hexc('#b6b3ad'), hexc('#8f8c86')], 1, 2)
    save(out, 'concrete', a, nz, 1.5)

    # villa facade bay: 4 m x 3.5 m; limestone-beige render with a framed window + geometric screen
    W, H = 256, 224
    img = Image.new('RGB', (W, H), '#ece2cf')
    d = ImageDraw.Draw(img)
    nzf = tile_noise(256, 6, 4, 10)[:H, :W]
    arr = np.asarray(img, float) + (nzf[..., None] - 0.5) * 14
    img = Image.fromarray(arr.clip(0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    d.rectangle([0, H - 12, W, H], fill='#d6c5a6')
    d.rectangle([72, 46, 184, 172], fill='#8a6a45')
    d.rectangle([78, 52, 178, 166], fill='#33414c')
    for i in range(-120, 120, 14):
        d.line([(78 + i, 52), (78 + i + 100, 166)], fill='#b08a5a', width=3)
        d.line([(178 - i, 52), (178 - i - 100, 166)], fill='#b08a5a', width=3)
    d.rectangle([0, 0, 72, H], fill=None)
    arr = np.asarray(img, float)
    mask = np.zeros((H, W), bool)
    mask[52:166, 78:178] = True
    base_arr = np.asarray(Image.fromarray((np.zeros((H, W, 3)) + hexc('#ece2cf') + (nzf[..., None] - 0.5) * 14).clip(0, 255).astype(np.uint8)), float)
    frame = np.zeros((H, W), bool)
    frame[46:172, 72:184] = True
    arr = np.where(frame[..., None], arr, base_arr)
    img = Image.fromarray(arr.astype(np.uint8))
    d = ImageDraw.Draw(img)
    d.rectangle([66, 172, 190, 180], fill='#d6c5a6')
    d.rectangle([0, H - 12, W, H], fill='#d6c5a6')
    img.save(os.path.join(out, 'facade.png'))
    em = Image.new('RGB', (W, H), 'black')
    d = ImageDraw.Draw(em)
    d.rectangle([80, 54, 176, 164], fill='#ffcf7a')
    for i in range(-120, 120, 14):
        d.line([(78 + i, 52), (78 + i + 100, 166)], fill='black', width=3)
        d.line([(178 - i, 52), (178 - i - 100, 166)], fill='black', width=3)
    em.save(os.path.join(out, 'facade_em.png'))

    # glass curtain wall (office towers on Al-Yaqoot St / Al-Waha Rd)
    W = H = 256
    g = np.zeros((H, W, 3)) + hexc('#2c4a60')
    yy, xx = np.mgrid[0:H, 0:W]
    g += ((xx + yy) / (W + H))[..., None] * np.array([70, 90, 100]) - 30
    g[:, :, :] += (tile_noise(256, 3, 3, 12)[..., None] - 0.5) * 30
    for x in (0, 128):
        g[:, x:x + 6] = hexc('#c8d2d8')
    for y in (0, 128):
        g[y:y + 10] = hexc('#aab4ba')
    Image.fromarray(g.clip(0, 255).astype(np.uint8)).save(os.path.join(out, 'glass.png'))
    em = np.zeros((H, W, 3))
    for qx in (0, 128):
        for qy in (0, 128):
            if rng.random() < 0.7:
                em[qy + 12:qy + 126, qx + 8:qx + 126] = hexc(['#ffe2a8', '#fff1d0', '#d8ecff'][rng.integers(0, 3)])
    Image.fromarray(em.astype(np.uint8)).save(os.path.join(out, 'glass_em.png'))
    make_glass_n(out)

    # sandstone (Najdi-modern style trims / mosque)
    a, nz = base(256, '#e6d6b8', 16, 5, 13)
    save(out, 'stone', a, nz, 1.5)

    a, nz = base(256, '#d3ad77', 18, 3, 14)
    save(out, 'dune', a, None)

    # hi-vis vest with reflective stripes
    v = Image.new('RGB', (128, 128), '#c9f23a')
    d = ImageDraw.Draw(v)
    for y in (44, 88):
        d.rectangle([0, y, 128, y + 12], fill='#e4e9ec')
    for x in (28, 90):
        d.rectangle([x, 0, x + 10, 44], fill='#e4e9ec')
    d.rectangle([52, 12, 76, 32], fill='#0f7a4a')
    v.save(os.path.join(out, 'vest.png'))

    # red/white chevron barrier
    b = Image.new('RGB', (128, 32), 'white')
    d = ImageDraw.Draw(b)
    for i in range(-2, 10):
        d.polygon([(i * 20 - 20, 32), (i * 20, 0), (i * 20 + 20, 0), (i * 20, 32)], fill='#d62020' if i % 2 else 'white')
    b.save(os.path.join(out, 'barrier.png'))

    # radial glow / light pool sprite
    s = 128
    yy, xx = np.mgrid[0:s, 0:s]
    r = np.sqrt((xx - s / 2) ** 2 + (yy - s / 2) ** 2) / (s / 2)
    al = np.clip(1 - r, 0, 1) ** 2
    rgba = np.zeros((s, s, 4))
    rgba[..., :3] = 255
    rgba[..., 3] = al * 255
    Image.fromarray(rgba.astype(np.uint8), 'RGBA').save(os.path.join(out, 'glow.png'))

    # road crack decal (alpha)
    s = 256
    im = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for bnum in range(6):
        ang = bnum / 6 * 2 * np.pi + rng.uniform(-0.3, 0.3)
        px, py = s / 2, s / 2
        for i in range(7):
            nx = px + np.cos(ang) * 18 + rng.uniform(-12, 12)
            ny = py + np.sin(ang) * 18 + rng.uniform(-12, 12)
            d.line([(px, py), (nx, ny)], fill=(10, 8, 6, 240), width=int(rng.uniform(3, 8)))
            px, py = nx, ny
    d.ellipse([s / 2 - 18, s / 2 - 18, s / 2 + 18, s / 2 + 18], fill=(0, 0, 0, 170))
    im.save(os.path.join(out, 'crack.png'))
    # wall crack (vertical)
    im = Image.new('RGBA', (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    px, py = 64, 0
    while py < 128:
        nx, ny = px + rng.uniform(-18, 18), py + rng.uniform(10, 22)
        d.line([(px, py), (nx, ny)], fill=(18, 12, 8, 255), width=5)
        px, py = nx, ny
    d.line([(64, 40), (98, 66), (112, 100)], fill=(18, 12, 8, 255), width=3)
    im.save(os.path.join(out, 'wallcrack.png'))
    # thobe-red shemagh pattern
    sh = Image.new('RGB', (64, 64), 'white')
    d = ImageDraw.Draw(sh)
    for i in range(0, 64, 16):
        for j in range(0, 64, 16):
            if (i + j) % 32 == 0:
                d.rectangle([i, j, i + 8, j + 8], fill='#c0242a')
    sh.save(os.path.join(out, 'shemagh.png'))
    print('textures written to', out)


if __name__ == '__main__':
    main()
