"""Bake the wire mesh the camera turns with: 48 sets of projected vertices.

The mesh is the paving grid draped over the hills, the rim, the six towers, the stone
hut as a box, and the first turn of slabs on the pillar as short strokes. Each set holds every vertex as [x low, y low, x high | y high << 7] and
one visibility bit per line (hidden-line removal by ray-marching the same world).
The Z80 draws a set, or the average of two neighbours, with the GDC's own line
command: 96 steps per revolution.
"""
import numpy as np, subprocess, json
from PIL import Image, ImageDraw
import scene
from scene import BUILD, W, H
SETS = 48
TOL = 0.6
NRIM = 0
SPAN = 12         # outermost paving seams drawn in the mesh, metres          # metres a merged segment may leave the ground


def edge(a): return scene.MESA + .9 * np.sin(a * 3 + .6) + .55 * np.sin(a * 7 + 2.1) + .28 * np.sin(a * 17)


G = None
def top(x, z):
    global G
    if G is None: G = scene.ground()
    u, v = np.clip(x * 3.2 + 64, 0, 126.999), np.clip(z * 3.2 + 64, 0, 126.999); i, j = int(u), int(v); a, b = u - i, v - j
    return float(G[j, i] * (1 - a) * (1 - b) + G[j, i + 1] * a * (1 - b) + G[j + 1, i] * (1 - a) * b + G[j + 1, i + 1] * a * b)


def simplify(P, tol):
    """Douglas-Peucker in 3D."""
    P = np.asarray(P)
    if len(P) < 3: return [0, len(P) - 1]
    a, b = P[0], P[-1]; d = b - a; L = d @ d
    t = np.clip(((P - a) @ d) / max(L, 1e-9), 0, 1); e = np.linalg.norm(P - (a + t[:, None] * d), axis=1); i = int(e.argmax())
    if e[i] <= tol: return [0, len(P) - 1]
    l = simplify(P[:i + 1], tol); r = simplify(P[i:], tol)
    return l + [x + i for x in r[1:]]


def mesh(step=4.0, tol=None, rimtol=.4):
    tol = TOL if tol is None else tol
    """Welded vertices: a paving node kept by both of its seams is stored once."""
    verts = {}; lines = []
    def vid(p):
        k = tuple(np.round(p, 3)); return verts.setdefault(k, len(verts))
    def poly(P, closed=False, tol=tol):
        tol = TOL if tol is None else tol
        P = np.asarray(P, float); k = simplify(np.vstack([P, P[:1]]) if closed else P, tol)
        if closed: k = k[:-1]
        ids = [vid(P[i]) for i in k]; n = len(ids)
        for i in range(n - 1 + closed): lines.append((ids[i], ids[(i + 1) % n]))
    # The rim first. Seams are then cut where they meet the drawn rim, not the true one.
    a = np.linspace(0, 2 * np.pi, 97)[:-1]; r = edge(a) - .35
    R = np.array([(r[i] * np.cos(a[i]), top(r[i] * np.cos(a[i]), r[i] * np.sin(a[i])), r[i] * np.sin(a[i])) for i in range(96)])
    keep = simplify(np.vstack([R, R[:1]]), rimtol)[:-1]; ring = R[keep][:, [0, 2]]
    global NRIM; NRIM = len(keep)      # the rim's vertices come first, in order round the mesa
    poly(R[keep], True, 0)
    def inside(x, z):
        n = False
        for (x0, z0), (x1, z1) in zip(ring, np.roll(ring, -1, 0)):
            if (z0 > z) != (z1 > z) and x < x0 + (z - z0) * (x1 - x0) / (z1 - z0): n = not n
        return n
    for axis in (0, 1):
        for c in np.arange(-SPAN, SPAN + .1, scene.SEAM):
            run = []
            for s in np.arange(-20, 20.01, .125):
                x, z = (c, s) if axis == 0 else (s, c)
                if inside(x, z):
                    if not run or abs(s / step - round(s / step)) < 1e-6: run.append((x, top(x, z) + .05, z))
                    last = (x, top(x, z) + .05, z)
                elif run:
                    if run[-1] != last: run.append(last)
                    if len(run) > 1: poly(run)
                    run = []
    return np.array(list(verts)), lines


def extras():
    """The hut, a box; and the slabs of the pillar's first turn, a stroke each from the shaft to the slab's end.
    Returns the vertices, the lines, and for each line whether it is always drawn (the hut) or hidden when the pillar is in front."""
    hx, hz, W, D, T, floor, wall = scene.HUT[:7]; g = top(hx, hz); v = []; l = []
    for y in (g + .05, g + wall):
        v += [(hx - W, y, hz - D), (hx + W, y, hz - D), (hx + W, y, hz + D), (hx - W, y, hz + D)]
    l += [(i, (i + 1) % 4) for i in range(4)] + [(4 + i, 4 + (i + 1) % 4) for i in range(4)] + [(i, i + 4) for i in range(4)]; always = [True] * len(l)
    tx, tz = scene.TOWERS[scene.CLIMB][:2]
    for x, z, y, c, q in scene.slabs(scene.ground0())[:scene.PERTURN]:
        n = len(v); v += [(tx + 1.25 * c, y, tz + 1.25 * q), (x + scene.SLAB[1] * c, y, z + scene.SLAB[1] * q)]; l.append((n, n + 1)); always.append(False)
    return np.array(v), l, always


def towers(ang):
    """Silhouette sides and a three-cornered cap, turned to face the camera."""
    R = np.array([np.cos(ang), 0, np.sin(ang)]); F = np.array([np.sin(ang), 0, -np.cos(ang)]); v = []; l = []
    for x, z, r0, r1, h in scene.TOWERS:
        b = top(x, z); c = np.array([x, 0, z]); y0, y1 = b + .35, b + h - .5; rb = r0 + (r1 - r0) * .46; rt = r0 + .2; n = len(v)
        v += [c + R * rb + [0, y0, 0], c - R * rb + [0, y0, 0], c + R * rt + [0, y1, 0], c - R * rt + [0, y1, 0], c - F * rt * 1.3 + [0, y1, 0]]
        l += [(n, n + 2), (n + 1, n + 3), (n + 2, n + 4), (n + 4, n + 3)]
    return np.array(v), l


def visible(ang, P):
    exe = scene.build(); (BUILD / 'vis.in').write_bytes(np.asarray(P, '<f8').tobytes())
    subprocess.run([str(exe), 'vis', repr(float(ang)), str(BUILD / 'vis.in'), str(BUILD / 'vis.out')], check=True)
    return np.frombuffer((BUILD / 'vis.out').read_bytes(), 'u1').astype(bool)


def bake():
    V0, L0 = mesh(tol=.7, rimtol=.5); E, LE, always = extras(); nt = len(towers(0)[0]); ntl = len(towers(0)[1])          # (a little coarser than it was: the hut and the slabs took its vertices)
    lines = L0 + [(a + len(V0), b + len(V0)) for a, b in LE] + [(a + len(V0) + len(E), b + len(V0) + len(E)) for a, b in towers(0)[1]]
    NV, NL = len(V0) + len(E) + nt, len(lines); sets = []; shots = []; assert NV <= 127 and NL <= 128, (NV, NL)
    for j in range(SETS):
        ang = 2 * np.pi * j / SETS; P = np.vstack([V0, E, towers(ang)[0]])
        x, y, z = scene.project(j * scene.VIEWS / SETS, P); x, y = np.round(x).astype(int), np.round(y).astype(int)
        ok = (x >= 1) & (x <= W - 2) & (y >= 1) & (y <= H - 2)
        A, B = P[[a for a, b in L0]], P[[b for a, b in L0]]; up = np.array([0, .15, 0])
        # Only towers hide mesh lines. Hills are low, and a mesh with gaps reads as broken.
        see = np.stack([visible(ang, A + (B - A) * f + up * 8) for f in (.25, .5, .75)]).sum(0) >= 2
        # A tower that leaves the top of the screen keeps its sides, clamped, and loses its cap.
        EA, EB = E[[a for a, b in LE]], E[[b for a, b in LE]]
        seen = np.stack([visible(ang, EA + (EB - EA) * f + up) for f in (.5, .75, 1.)]).sum(0) >= 2          # a slab on the far side is behind the shaft
        fits = np.array([ok[a] and ok[b] for a, b in lines]); fits[len(L0) + len(LE):] |= (np.arange(ntl) % 4 < 2)
        vis = np.concatenate([see, seen | np.array(always), np.ones(ntl, bool)]) & fits
        x, y = np.clip(x, 0, W - 1), np.clip(y, 0, H - 1)
        raw = np.stack([x & 255, y & 255, (x >> 8) | (y >> 8) << 7], 1).astype('u1').tobytes() + np.packbits(vis, bitorder='little').tobytes()
        sets.append(raw); shots.append((x, y, vis))
    size = len(sets[0]); assert all(len(s) == size for s in sets)
    (BUILD / 'wire.bin').write_bytes(b''.join(sets))
    x0, y0, _ = shots[0]; i = np.arange(NRIM); j = (i + 1) % NRIM; turn = float((x0[i] * y0[j] - x0[j] * y0[i]).sum())
    (BUILD / 'wire.inc').write_text(f'NV equ {NV}\nNL equ {NL}\nSETLEN equ {size}\nVB equ {size - 3 * NV}\nWSETS equ {SETS}\nNRIM equ {NRIM}\nDOWNRIGHT equ {int(turn > 0)}\n')
    (BUILD / 'wire.json').write_text(json.dumps(dict(verts=NV, lines=NL, set=size, sets=SETS, lines_list=lines, drawn=[int(s[2].sum()) for s in shots])))
    print('verts', NV, 'lines', NL, 'bytes per set', size, 'total', size * SETS, 'drawn', min(int(s[2].sum()) for s in shots), max(int(s[2].sum()) for s in shots))
    return shots, lines


def picture(shot, lines, under=None):
    im = Image.fromarray(under * 110 if under is not None else np.zeros((H, W), 'u1')).convert('L'); d = ImageDraw.Draw(im); x, y, vis = shot
    for (a, b), v in zip(lines, vis):
        if v: d.line([(int(x[a]), int(y[a])), (int(x[b]), int(y[b]))], fill=255)
    return im


def disc(radius=16.0):
    """The flat-shaded turn fills the mesa top first: a circle on the ground is the same
    ellipse on screen from every angle. One byte per scanline: half its width, halved."""
    t = np.linspace(0, 2 * np.pi, 4000); x, y, z = scene.project(0, np.stack([radius * np.cos(t), 0 * t, radius * np.sin(t)], 1))
    y0, y1 = int(np.ceil(y.min())), int(np.floor(y.max())); rows = []
    for yy in range(y0, y1 + 1, 2):        # one entry serves two lines
        near = np.abs(y - yy - .5) < 1.1; rows.append(int(np.clip(np.abs(x[near] - W / 2).max() / 2, 0, 159)))
    (BUILD / 'disc.inc').write_text(f'DISCY equ {y0}\nDISCN equ {len(rows)}\ndisc:\n' + ''.join('    db ' + ','.join(map(str, rows[i:i + 24])) + '\n' for i in range(0, len(rows), 24)))
    return y0, rows


if __name__ == '__main__':
    print('disc', disc()[0], len(disc()[1]))

    shots, lines = bake()
    l, dd = scene.view(5, 2); under = scene.dither(scene.ink(l, dd))
    picture(shots[10], lines, under).save(BUILD / 'wire-over.png'); picture(shots[10], lines).save(BUILD / 'wire10.png')
    f = [picture(s, lines) for s in shots[:16]]; f[0].save(BUILD / 'wire.gif', save_all=True, append_images=f[1:], duration=45, loop=0)
