"""Bake the stars. One sphere of stars, infinitely far away, is seen from each of the 24
camera angles. A view keeps the stars that land in open sky where nothing in the game
ever draws: outside the mesa, its towers, and everything a droid, fireball, plasma bolt,
laser or shock wave can reach. The Z80 lights them after painting a view and lets a
few of them flicker.

Per view: a count, then records [address low, address high | shape << 6, bit number].
Shape 0 is one pixel, 1 two side by side, 2 three. A large star is a three-pixel bar
with one pixel above and below: three records.
"""
import numpy as np, json
from PIL import Image
import scene, codec
from scene import BUILD, W, H
SPHERE, MOST, APART, MARGIN = 30000, 56, 6, 3
BUDGET = 4096       # bytes of common RAM for all 24 views


def hull(mask):
    """Convex hull of a cell mask, filled, by scanning each row between the hull's edges."""
    ys, xs = np.nonzero(mask); pts = sorted(set(zip(xs.tolist(), ys.tolist())))
    def half(P):
        out = []
        for p in P:
            while len(out) > 1 and (out[-1][0] - out[-2][0]) * (p[1] - out[-2][1]) - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0]) <= 0: out.pop()
            out.append(p)
        return out
    poly = np.array(half(pts)[:-1] + half(pts[::-1])[:-1], float); yy, xx = np.mgrid[0:mask.shape[0], 0:mask.shape[1]]; inside = np.ones(mask.shape, bool)
    for a, b in zip(poly, np.roll(poly, -1, 0)): inside &= (b[0] - a[0]) * (yy - a[1]) - (b[1] - a[1]) * (xx - a[0]) >= -1e-9
    return inside


def grow(m, n):
    for _ in range(n):
        p = np.pad(m, 1); m = p[1:-1, 1:-1] | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:] | p[:-2, :-2] | p[2:, 2:] | p[:-2, 2:] | p[2:, :-2]
    return m


def sky(k, shown, stand):
    """8x8 cells of view k where a star is safe."""
    x, y, z = scene.project(k, stand); u = scene.FOCAL * codec.DROID / z; reach = np.zeros((50, 80), bool)
    for X, Y, U in zip(x, y, u):
        a, b = int(max(0, X - codec.REACH[0] * U) // 8), int(min(639, X + codec.REACH[0] * U) // 8); c, d = int(max(0, Y - codec.REACH[1] * U) // 8), int(min(399, Y + codec.REACH[2] * U) // 8)
        if a <= b and c <= d: reach[c:d + 1, a:b + 1] = True
    # Reserve the whole jump arc above the spiral, including the
    # taller fixed-size sprite in the far views.
    tx,tz=scene.TOWERS[scene.CLIMB][:2]
    sx,sy,_=scene.project(k,[[tx,13.5,tz]])
    reach[max(0,int(sy[0]-90)//8):int(sy[0]+55)//8,max(0,int(sx[0]-90)//8):int(sx[0]+90)//8]=True
    lit = shown.reshape(50, 8, 80, 8).any((1, 3))
    free = ~(grow(hull(reach), MARGIN) | grow(lit, 1))
    free[:3, :9] = False; free[:3, 71:] = False      # the score and the armour are drawn there
    return free


def bake():
    rng = np.random.default_rng(1983); d = rng.normal(size=(SPHERE, 3)); d /= np.linalg.norm(d, axis=1)[:, None]
    size = rng.choice(3, SPHERE, p=[.66, .22, .12]); shown = np.load(BUILD / 'shown.npy'); stand = codec.standable(); out = bytearray(); table = []; views = []
    for k in range(scene.VIEWS):
        ok = sky(k, shown[k], stand); x, y, z = scene.project(k, d * 1e7); x, y = np.round(x).astype(int), np.round(y).astype(int)
        keep = []; recs = []
        for i in np.nonzero((z > 0) & (x >= 3) & (x <= W - 5) & (y >= 3) & (y <= H - 4))[0]:
            X, Y = int(x[i]), int(y[i])
            if not all(ok[(Y + b) >> 3, (X + a) >> 3] for a in (-2, 3) for b in (-2, 2)): continue
            if any(abs(X - x[j]) < APART and abs(Y - y[j]) < APART for j in keep): continue
            # shapes that would straddle two screen words are made smaller
            if size[i] == 2 and 1 <= X & 15 <= 14: r = [(X, Y - 1, 0), (X - 1, Y, 2), (X, Y + 1, 0)]
            elif size[i] >= 1 and X & 15 <= 14: r = [(X, Y, 1)]
            else: r = [(X, Y, 0)]
            if len(recs) + len(r) > MOST: continue
            keep.append(int(i)); recs += r
        table.append(len(out)); out.append(len(recs))
        for X, Y, shape in recs:
            a = Y * 40 + (X >> 4); out += bytes([a & 255, a >> 8 | shape << 6, X & 15])
        views.append(recs)
    assert len(out) <= BUDGET, len(out)
    (BUILD / 'stars.bin').write_bytes(out)
    (BUILD / 'stars.inc').write_text('starat:\n' + ''.join(f'    dw stardata+{t}\n' for t in table) + 'stardata:\n    incbin "build/stars.bin"\n')
    (BUILD / 'stars.json').write_text(json.dumps(views))
    return views, len(out)


def pixels(k):
    """Every pixel a star of view k can light, for verify.py."""
    return [(x + i, y) for x, y, shape in json.loads((BUILD / 'stars.json').read_text())[k] for i in range(1 + shape)]


if __name__ == '__main__':
    v, n = bake(); c = [len(p) for p in v]; print('records per view', min(c), round(sum(c) / len(c)), max(c), 'bytes', n)
    s = np.load(BUILD / 'shown.npy')
    for k in (0, 5):
        im = s[k].copy() * 255
        for x, y in pixels(k): im[y, x] = 255
        Image.fromarray(im.astype('u1')).resize((1280, 800), Image.NEAREST).save(BUILD / f'stars{k}.png')
