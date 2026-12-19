"""Bake the droids, plasma and explosions into three sprite banks.

The directory holds address, bank, copy length, anchor, rows and bytes per row.
A frame is column-major: for each byte column, spans of [first row, rows, rows x
(NOT mask, data)], ended by 255. Long vertical runs are what a Z80 unrolls well.
Facings 5-7 mirror 3-1, half a stride out of phase. The model is symmetric, so
the mirror is exact. The same span loop draws everything.
"""
import numpy as np, json, pickle
from PIL import Image
from concurrent.futures import ProcessPoolExecutor
import scene, droid
from scene import BUILD
SIZES = 9
ZNEAR, ZFAR = 31.5, 57.0
Z = [ZFAR * (ZNEAR / ZFAR) ** (i / (SIZES - 1)) for i in range(SIZES)]
PPU = [scene.FOCAL * droid.HEIGHT / z for z in Z]
FACE = 5
TABLES = 0xA00     # shift tables at the start of each sprite bank
BANK = 0x10000
G = 72              # working grid, anchor at (G, 2G-24)


def cut(mask, bits):
    ys, xs = np.nonzero(mask); ax, ay = G, 2 * G - 24
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    x0 -= (x0 - ax) & 3         # the DMV places sprites on multiples of 4 pixels
    w = (x1 - x0 + 7) // 8
    out = bytearray(); head = bytes([ax - x0 & 255, ay - y0 & 255, y1 - y0, w])
    k = 1 << np.arange(8); pad = lambda a, i: np.pad(a[y0:y1, x0 + 8 * i:x0 + 8 * i + 8], ((0, 0), (0, 8)))[:, :8] @ k
    for i in range(w):
        m, d = pad(mask, i), pad(bits & mask, i); r = 0; h = y1 - y0
        while r < h:
            if not m[r]: r += 1; continue
            e = r + 1                          # bridge short gaps: a new span costs more
            while e < h and m[e:e + 6].any(): e += 1
            out += bytes([r, e - r])
            for j in range(r, e): out += bytes([~int(m[j]) & 255, int(d[j])])
            r = e
        out.append(255)
    return head, bytes(out)


def pose(a):
    f, s = a; r, L = droid.master(f, s); A = r['alpha'].reshape(r['hpx'], r['wpx']); res = {}
    for i, ppu in enumerate(PPU):
        q = droid.MASTER / ppu; w, h = 2 * G, 2 * G
        al = droid.reduce(A, r['ax'], r['ay'], q, w, h, G, 2 * G - 24)
        body = al > .42
        rim = body.copy(); rim[1:] |= body[:-1]; rim[:-1] |= body[1:]; rim[:, 1:] |= body[:, :-1]; rim[:, :-1] |= body[:, 1:]
        yy, xx = np.mgrid[0:h, 0:w]
        rx = .24 * ppu; sh = ((xx - G) / rx) ** 2 + ((yy - (2 * G - 24)) / (rx * .58)) ** 2 < 1
        # The paving is bright, so the player's bright armour gets a second pixel of black outline.
        wide = rim.copy(); wide[1:] |= rim[:-1]; wide[:-1] |= rim[1:]; wide[:, 1:] |= rim[:, :-1]; wide[:, :-1] |= rim[:, 1:]
        # The player jumps, so its shadow is a sprite of its own that stays on the ground.
        # A compact opaque contact and a broken penumbra. A full checkerboard
        # against the baked Bayer texture strobed with every other scanline.
        radius=.195*ppu
        dist=((xx-G)/radius)**2+((yy-(2*G-24))/(.41*radius))**2
        falloff=np.clip((1.08-dist)*1.28,0,1)
        grain=((xx*17+yy*43+xx*yy*7+xx*xx*13+yy*yy*3)%101+.5)/101
        res['shade', i] = (falloff>grain,np.zeros((h,w),bool))
        for dark in (0, 1):
            mask = rim | (sh & ((xx + yy) % 2 == 0)) if dark else wide
            lum = droid.reduce(L[dark], r['ax'], r['ay'], q, w, h, G, 2 * G - 24) / np.maximum(al, 1e-6)
            res[dark, i, f, s] = (mask, (scene.dither(np.clip(lum, 0, 1)) > 0) & body)
    return res


def effects():
    """Plasma bolt (2 phases) and a six-frame explosion, shaded as spheres."""
    res = {}; w = h = 2 * G; yy, xx = np.mgrid[0:h, 0:w] + .5; X0, Y0 = G, 2 * G - 24
    rng = np.random.default_rng(7)
    puffs = [(np.cos(a) * r, np.sin(a) * r * .9, s) for a, r, s in zip(rng.uniform(0, 6.283, 16), rng.uniform(.35, 1, 16), rng.uniform(.7, 1.2, 16))]
    shards = [(np.cos(a), np.sin(a) - .5, rng.uniform(.7, 1.3)) for a in np.linspace(0, 6.283, 14, endpoint=False) + rng.uniform(-.2, .2, 14)]
    for i, ppu in enumerate(PPU):
        for p in (0, 1):
            R = .15 * ppu; d = np.hypot(xx - X0, yy - Y0); halo = R * (1.9 + .35 * p)
            mask = d < halo; spoke = np.abs(np.sin(np.arctan2(yy - Y0, xx - X0) * 4 + p * 1.57)) > .75
            res['orb', i, p] = (mask, (d < R) | ((d > R * 1.35) & (d < halo) & spoke))
        for t in range(6 if i % 2 == 0 else 0):
            u = (t + .5) / 6; mask = np.zeros((h, w), bool); lum = np.zeros((h, w)); top = np.full((h, w), -1e9)
            cy = Y0 - .48 * ppu - .22 * ppu * u
            for px, py, s in puffs:
                grow = .42 * ppu * (1 - (1 - u) ** 2.2); r = s * ppu * (.10 + .18 * np.sin(np.pi * min(1, u * 1.05 + .12)))
                dx = (xx - X0 - px * grow) / r; dy = (yy - cy - py * grow) / r; q = dx * dx + dy * dy
                zed = np.sqrt(np.maximum(0, 1 - q)); z = zed * r; on = (q < 1) & (z > top)
                heat = 1.45 * (1 - u) ** .8
                # Fire glows from within, smoke is lit from above.
                c = np.where(zed > .25, heat * (.35 + .75 * zed) + u * (.10 + .55 * np.clip(-dy * .8 + zed * .35, 0, 1)), .05)
                lum[on] = c[on]; top[on] = z[on]; mask |= q < 1
            bits = scene.dither(np.clip(lum, 0, 1)) > 0
            for sx, sy, s in shards:
                dist = ppu * s * (.2 + .48 * u); x = X0 + sx * dist; y = cy + sy * dist * .8 + .75 * ppu * u * u
                rr = max(1.1, .05 * ppu * (1 - u * .5)); on = np.abs(xx - x) + np.abs(yy - y) < rr * 1.5; mask |= on
                bits = np.where(on, np.abs(xx - x) + np.abs(yy - y) < rr, bits)
            # Pillars can only hide what stays inside the reach their cut-outs were baked for.
            import codec
            keep = (np.abs(xx - X0) < codec.REACH[0] * ppu - 1) & (yy > Y0 - codec.REACH[1] * ppu + 1) & (yy < Y0 + codec.REACH[2] * ppu)
            res['boom', i, t] = (mask & keep, bits & keep)
    return res


def order():
    keys = [(m, i, f, s) for m in (0, 1) for i in range(SIZES) for f in range(FACE) for s in range(droid.STRIDES)]
    return keys + [('orb', i, p) for i in range(SIZES) for p in (0, 1)] + [('boom', i, t) for i in range(0, SIZES, 2) for t in range(6)] + [('shade', i) for i in range(SIZES)]


def shifts():
    """Pairs of pages (NOT mask, data): half-byte left and right parts, then the same
    for mirrored bytes, then mirrored without a shift."""
    v = np.arange(256); rev = np.array([int(f'{i:08b}'[::-1], 2) for i in v]); out = b''
    for src in (v, rev):
        for f in (lambda x: (x << 4) & 255, lambda x: x >> 4):
            out += bytes((~f(src[~v & 255]) & 255).astype('u1')) + bytes(f(src).astype('u1'))
    out += bytes(rev.astype('u1')) * 2
    assert len(out) == TABLES
    return out


if __name__ == '__main__':
    frames = {}
    with ProcessPoolExecutor(12) as pool:
        for r in pool.map(pose, [(f, s) for f in range(FACE) for s in range(droid.STRIDES)]): frames |= r
    frames |= effects()
    pickle.dump(frames, open(BUILD / 'frames.pkl', 'wb'))
    data = {k: cut(*frames[k]) for k in order()}
    tot = {}
    for k, (hd, v) in data.items(): tot[k[0]] = tot.get(k[0], 0) + len(v)
    print('bytes', tot, sum(tot.values()), 'ppu', [round(p) for p in PPU], 'tallest', max(h[2] for h, v in data.values()), 'widest', max(h[3] for h, v in data.values()), 'longest', max(len(v) for h, v in data.values()))
    # Shift tables, then 0x640 bytes for the resident blitter and its scratch frame.
    # The K233 window hides C000-FFFF, so frames reaching past C000 are copied down
    # before use and must fit the scratch. Big and busy frames are placed low.
    banks = [bytearray(shifts() + bytes(0x640)) for _ in range(3)]; place = {}
    want = lambda k: (0 if k[0] in ('boom', 'orb', 'flash', 'shade') else 1, abs(k[1] - 4.4), k[0] if isinstance(k[0], int) else 0)
    for k in sorted(order(), key=want):
        v = data[k][1]; b = min((i for i in range(3) if len(banks[i]) + len(v) <= BANK), key=lambda i: len(banks[i]))
        at = len(banks[b]); high = at + len(v) > 0xC000
        assert not high or len(v) <= 0x200
        place[k] = (at, b, (len(v) + 3) // 4 if high else 0); banks[b] += v
    directory = bytearray()
    for k in order(): at, b, n = place[k]; directory += bytes([at & 255, at >> 8, 0xE5 + b, n]) + data[k][0]
    for i, b in enumerate(banks): (BUILD / f'bank{5 + i}.bin').write_bytes(b)
    (BUILD / 'frames.dir').write_bytes(directory); print('banks', [len(b) for b in banks], 'directory', len(directory))
    # Contact sheet
    rows = []
    for m, i in ((0, 8), (1, 8), (1, 3)): rows.append([frames[m, i, f, s] for f in range(5) for s in (0, 2)])
    rows.append([frames['boom', 8, t] for t in range(6)] + [frames['orb', 2, 0]] + [frames['orb', 8, 1], frames['orb', 4, 0]] + [frames['orb', 8, 0]])
    sheet = np.concatenate([np.concatenate([np.where(M, D * 255, np.where((np.indices(M.shape).sum(0) % 2) > 0, 150, 60)) for M, D in r], 1) for r in rows], 0).astype('u1')
    Image.fromarray(sheet).save(BUILD / 'sheet.png')
