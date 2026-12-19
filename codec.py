"""Turn the baked views into what the Z80 streams: tile cells plus occlusion records.

Four 64 KiB expansion banks hold six neighbouring camera angles each. A bank is
  0000 atlas: 1728 shared 8x8 tiles
  3600 occlusion records, three pages per view: depth, left mask, right mask
  4800 masks: 256 shared 8x8 silhouettes (entry 0 empty, 1 solid)
  5000 view pointers and the resident paint code
  5400 the views
A view is 40 column pointers and its columns. A column is first row, count,
count x [left tile address, right tile address], then runs of occlusion
records [row, n, nearest depth, n numbers], ended by 255.
"""
import numpy as np, json, struct
from PIL import Image
import scene
from scene import BUILD, W, H, VIEWS
BANKS, PER = 4, 6
assert BANKS * PER == VIEWS
TILES, MASKS = 1728, 256
RECS, MASKAT, PTRS, VIEWS0 = 0x3600, 0x4800, 0x5000, 0x5400
BIT = (1 << np.arange(8)).astype(np.uint8)
SS = 3
BIAS = 0.9          # metres an actor is pulled toward the camera before the depth test
CLEAR = 1.6         # metres nearer than the farthest actor a pixel must be before it may hide anything.
                    # More than BIAS, and more than a cell or a shadow spans: the ground an actor stands on never qualifies.
DROID = 2.5         # metres tall
STEP = 1            # hard surfaces use quarter-metre precision
LOOSE = 4           # and terrain depths to this many
DEPTHCOST = 2.0     # pixels of silhouette a quarter metre of extra depth is worth
GAP = 0.6           # metres: a jump in depth this large inside a cell separates two surfaces
EXTRA = 3.0         # on a tower or rock, a pixel hidden that should show is this many times worse than the reverse
SOFT = 1.5          # and on terrain this many
OBJECT = 4          # towers and rocks weigh this much more than terrain when shapes are chosen
REACH = (.72, 1.30, .10)   # of that height: half width, up and down that an actor or its fireball covers


def tiles(bits): return (bits.reshape(50, 8, 80, 8) * BIT).sum(-1).astype(np.uint8).transpose(0, 2, 1)


def bitsof(t): return np.unpackbits(np.ascontiguousarray(t).reshape(-1, 8, 1), axis=2, bitorder='little').reshape(-1, 8, 8)


def feature(b):
    """Local tone matters most, then exact pixels. Both see the tile's borders."""
    b = b.astype(np.float32)
    k = np.array([1, 2, 1], np.float32) / 4
    p = np.pad(b, ((0, 0), (1, 1), (1, 1)), mode='edge')
    f = sum(k[i] * k[j] * p[:, i:i + 8, j:j + 8] for i in range(3) for j in range(3))
    q = b.reshape(-1, 4, 2, 4, 2).mean((2, 4)).reshape(-1, 16)
    return np.concatenate([f.reshape(-1, 64), .35 * b.reshape(-1, 64), 1.6 * q], 1)


def nearest(F, C):
    out = np.empty(len(F), int); err = np.empty(len(F), np.float32); cc = (C * C).sum(1)
    for i in range(0, len(F), 2048):
        d = cc[None] - 2 * F[i:i + 2048] @ C.T; j = d.argmin(1); out[i:i + 2048] = j
        err[i:i + 2048] = d[np.arange(len(j)), j] + (F[i:i + 2048] ** 2).sum(1)
    return out, np.maximum(err, 0)


def plain(b): return b.reshape(len(b), 64).astype(np.float32)


def library(cells, limit, fixed=(), feature=feature, weight=None):
    """Lossy dictionary whose entries are all real tiles from the bake."""
    u, inv, n = np.unique(np.ascontiguousarray(cells).view('<u8').ravel(), return_inverse=True, return_counts=True)
    if weight is not None: n = np.bincount(inv, weight)
    T = u.view(np.uint8).reshape(-1, 8); F = feature(bitsof(T))
    keep = [int(np.where((T == f).all(1))[0][0]) for f in fixed if (T == f).all(1).any()]
    extra = len(fixed) - len(keep)
    limit -= extra
    if len(T) <= limit: ids = list(range(len(T)))
    else:
        ids = list(dict.fromkeys(keep + list(np.argsort(-n)[:limit // 3])))
        while len(ids) < limit:
            _, e = nearest(F, F[ids]); e = e * np.sqrt(n); e[ids] = 0
            ids += [int(i) for i in np.argsort(-e)[:max(1, min(96, (limit - len(ids) + 1) // 2 + 1))]]
            ids = ids[:limit]
    a, e = nearest(F, F[ids])
    L = T[ids]; gone = [np.asarray(f, np.uint8) for f in fixed if not (T == f).all(1).any()]
    if gone: L = np.concatenate([L, np.array(gone)])
    return L, a[inv], float((e * n).sum() / n.sum())


def standable():
    g = np.arange(-17, 17.1, .4); X, Z = np.meshgrid(g, g); p = np.stack([X.ravel(), Z.ravel()], 1)
    p = p[np.hypot(*p.T) < scene.MESA - 1.6]
    for t in scene.TOWERS: p = p[np.hypot(p[:, 0] - t[0], p[:, 1] - t[1]) > t[3] + .2]
    G = scene.ground(); i = np.clip((p / 40 * 128 + 64).round().astype(int), 0, 127)
    out = np.stack([p[:, 0], G[i[:, 1], i[:, 0]], p[:, 1]], 1)
    # and on the slabs that jut out of one tower
    up = [(x + du * c - dv * q, top, z + du * q + dv * c) for x, z, top, c, q in scene.slabs(scene.ground0()) for du in (-.8, -.3, .3, .8) for dv in (-.6, 0, .6)]
    x, z, r0, r1, h = scene.TOWERS[scene.CLIMB]; up += [(x + a, scene.ground0() + h, z + b) for a in (-.6, 0, .6) for b in (-.6, 0, .6)]
    return np.concatenate([out, np.array(up)])


def occlusion(k, dep, stand, mat, least=3):
    """Which pixels can hide an actor, and from what depth."""
    x, y, z = scene.project(k, stand); u = scene.FOCAL * DROID / z
    far = np.zeros((50, 80))
    for X, Y, Z, U in zip(x, y, z, u):
        # Wide and tall enough for a fireball, not just a droid.
        a, b = int(max(0, X - REACH[0] * U) // 8), int(min(639, X + REACH[0] * U) // 8); c, d = int(max(0, Y - REACH[1] * U) // 8), int(min(399, Y + REACH[2] * U) // 8)
        if a <= b and c <= d: far[c:d + 1, a:b + 1] = np.maximum(far[c:d + 1, a:b + 1], Z)
    cell = dep.reshape(50, 8, 80, 8).transpose(0, 2, 1, 3)
    cand = cell < far[..., None, None] - CLEAR
    # Terrain uses the far edge of the nearest continuous surface in each half.
    # A second pass below handles objects with more than one hard surface.
    near = np.zeros_like(cand); top = np.zeros((50, 80)); solid = np.zeros((50, 80), bool); mc = mat.reshape(50, 8, 80, 8).transpose(0, 2, 1, 3)
    # The hut's walls are thin and nobody stands inside one: whoever is level with a wall is in a doorway, under its
    # lintel, and belongs behind it. So a cell of the hut's wall hides from near its front, not from its back.
    hx, hz, W, D = scene.HUT[:4]; hy = scene.HUT[6] + 1
    cx, cy, _ = scene.project(k, np.array([(hx + a * (W + .3), y, hz + b * (D + .3)) for a in (-1, 1) for b in (-1, 1) for y in (-.5, hy)]))
    hut = np.zeros((50, 80), bool); hut[max(0, int(cy.min()) // 8):int(cy.max()) // 8 + 1, max(0, int(cx.min()) // 8):int(cx.max()) // 8 + 1] = True
    for r, c in zip(*np.nonzero(cand.any((2, 3)))):
        d = np.sort(cell[r, c][cand[r, c]]); gap = np.nonzero(np.diff(d) > GAP)[0]; edge = d[gap[0]] if len(gap) else d[-1]
        m = cand[r, c] & (cell[r, c] <= edge)
        if m.sum() >= least:
            near[r, c] = m; top[r, c] = edge; solid[r, c] = np.isin(mc[r, c][m], (2, 3)).mean() > .5     # a tower or a rock, not terrain
            if hut[r, c] and solid[r, c]: top[r, c] = d[0] + .25 * (edge - d[0])
    # Fit both halves to a common hard surface. A gap in depth between
    # two steps does not mean the rear step is open sky. Keep every
    # solid pixel up to the fitted depth, including separated surfaces.
    rigid = ((mc==2)|(mc==3)) & cand
    for r,w in zip(*np.nonzero(rigid.reshape(50,40,-1).sum(2)>=least)):
        ix = (r,slice(w*2,w*2+2))
        z = cell[ix]; mask = rigid[ix]; d = z[mask]
        # Aim at the back of the nearer cluster. Ignore a tiny sliver
        # crossing a much larger silhouette.
        depths=np.sort(d)
        anchor = depths[len(d)//5]
        group = depths[depths<=anchor+3.5]
        edge = group[int(.60*len(group))]
        target = edge
        mask = mask & (z<=target+1.65)
        near[ix] = mask | (near[ix] & ~solid[ix][:,None,None] & (z<=target+.1))
        top[ix] = target
        solid[ix] = True
    return near, top, solid


def bake():
    stand = standable(); banks = []; shown = []; report = []
    B = 0; least = 3
    while B < BANKS:
        V = range(B * PER, B * PER + PER); bits = []; occ = []; kept = len(shown), len(report)
        for k in V:
            l, d = scene.view(k, SS); pic = scene.dither(scene.ink(l, d)); mk = scene.material(k, SS); pic[scene.shore(mk)] = 1          # the water's edge catches the light
            bits.append(pic); occ.append(occlusion(k, d, stand, mk, least))
        T = np.concatenate([tiles(b).reshape(-1, 8) for b in bits])
        lib, idx, err = library(T, TILES, [np.zeros(8, np.uint8)])
        blank = int(np.where((lib == 0).all(1))[0][0]); order = np.arange(len(lib)); order[[0, blank]] = order[[blank, 0]]
        lib = lib[order]; back = np.argsort(order); idx = back[idx].reshape(PER, 50, 80)
        M = np.concatenate([np.packbits(o[0].reshape(-1, 8, 8), axis=2, bitorder='little').reshape(-1, 8) for o in occ])
        solid = np.full(8, 255, np.uint8)
        thing = np.concatenate([o[2].reshape(-1) for o in occ])      # towers and rocks get the exact shapes first
        ml, mi, merr = library(M, MASKS, [np.zeros(8, np.uint8), solid], plain, np.where(thing, OBJECT, 1.0))
        # Each true silhouette takes the library shape that adds fewest pixels of its own.
        um, minv = np.unique(M.view('<u8').ravel(), return_inverse=True); U = bitsof(um.view(np.uint8).reshape(-1, 8)).reshape(len(um), 64).astype(np.float32); Lp = bitsof(ml).reshape(len(ml), 64).astype(np.float32)
        # A pixel added outside the true outline costs more than one left out, most of all on towers and rocks.
        tight = (EXTRA * (1 - U) @ Lp.T + U @ (1 - Lp).T).argmin(1)[minv]; easy = (SOFT * (1 - U) @ Lp.T + U @ (1 - Lp).T).argmin(1)[minv]
        mi = np.where(thing, tight, easy)
        zero = int(np.where((ml == 0).all(1))[0][0]); ml[[0, zero]] = ml[[zero, 0]]; mi = np.where(mi == zero, 0, np.where(mi == 0, zero, mi))
        one = int(np.where((ml == 255).all(1))[0][0]); ml[[1, one]] = ml[[one, 1]]; mi = np.where(mi == one, 1, np.where(mi == 1, one, mi))
        mi = mi.reshape(PER, 50, 80)
        out = bytearray(lib.tobytes().ljust(RECS, b'\0')) + bytes(MASKAT - RECS) + np.pad(ml, ((0, MASKS - len(ml)), (0, 0))).tobytes() + bytes(VIEWS0 - PTRS)
        assert len(out) == VIEWS0
        for v in range(PER):
            out[RECS + v * 0x300] = 255
            near, mean, hard = occ[v]; recs = {}; cells = {}
            for c in range(40):
                for r in range(50):
                    a, b = mi[v, r, 2 * c], mi[v, r, 2 * c + 1]
                    if a or b:
                        z = [mean[r, 2 * c + i] for i, m in enumerate((a, b)) if m]
                        solid_ = int(hard[r, 2 * c] or hard[r, 2 * c + 1]); step = STEP if solid_ else LOOSE
                        cells[r, c] = (int(round(max(z) * 4)) if solid_ else int(np.ceil(max(z) * 4 / step) * step), int(a), int(b), solid_)
            # 255 records per view: a depth and two silhouettes.
            keys, cnt = np.unique(np.array(list(cells.values())), axis=0, return_counts=True)
            full = len(keys); pix = bitsof(ml).reshape(len(ml), -1).astype(np.float32)
            # Start with the 64 highest weighted counts. Fill the remaining slots
            # from the worst fits. Penalise added pixels and allow one quarter metre
            # of forward depth error for hard surfaces. Terrain gets no allowance.
            P = np.concatenate([pix[keys[:, 1]], pix[keys[:, 2]]], 1); X = np.where(keys[:, 3:4] > 0, EXTRA, SOFT)
            cost = X * ((1 - P) @ P.T) + P @ (1 - P).T + DEPTHCOST * np.abs(keys[None, :, 0] - keys[:, :1]) + 1e6 * (keys[None, :, 0] < keys[:, :1] - keys[:,3:4])
            need = np.sqrt(cnt) * np.where(keys[:, 3] > 0, OBJECT, 1.0)
            ids = [int(i) for i in np.argsort(-need)[:64]]
            while len(ids) < min(255, full):
                e = cost[:, ids].min(1) * need; e[ids] = -1
                ids += [int(i) for i in np.argsort(-e)[:max(1, min(16, (255 - len(ids) + 1) // 3))]]; ids = ids[:255]
            table = [tuple(int(q) for q in keys[i][:3]) for i in ids]
            index = {tuple(int(q) for q in k): int(j) + 1 for k, j in zip(keys, cost[:, ids].argmin(1))}
            def pick(q): return index[q]
            wrong = total = bad = extra = nearer = 0; ow = ot = ob = ox = oc = 0
            for (r, c), q in cells.items():
                t = table[pick(q) - 1]; true = near[r, 2 * c:2 * c + 2].reshape(2, 64); got = np.stack([pix[t[1]], pix[t[2]]]) > 0
                e = int((true != got).sum()); wrong += e; total += 128; bad += e > 16; nearer += t[0] < q[0]
                if q[3]: ow += e; ot += 128; ob += e > 16; ox += int((got & ~true).sum()); oc += int((got & ~true).sum() > 4)
                else: extra += int((got & ~true).sum())
            at = len(out); struct.pack_into('<H', out, PTRS + 2 * v, at & 65535)
            out += bytes(80)
            for i, q in enumerate(table):
                for p in range(3): out[RECS + v * 0x300 + p * 256 + i + 1] = q[p]
            for c in range(40):
                I = idx[v, :, 2 * c:2 * c + 2]; R = np.nonzero(I.any(1))[0]
                if not len(R): continue
                struct.pack_into('<H', out, at + 2 * c, len(out) & 65535)
                out += bytes([R[0], R[-1] - R[0] + 1]) + (I[R[0]:R[-1] + 1].astype('<u2') * 8).tobytes()
                # Record zero has an empty mask. Bridge one- and two-row
                # gaps when that is cheaper than another three-byte header.
                rows = [r for r in range(R[0],R[-1]+1) if (r,c) in cells]
                ids = {r:pick(cells[r,c]) for r in rows}
                for lo,hi in zip(rows,rows[1:]):
                    if hi-lo <= 3: ids.update({r:0 for r in range(lo+1,hi)})
                r = R[0]
                while r <= R[-1]:
                    n = 0
                    while r + n <= R[-1] and r+n in ids: n += 1
                    if n:
                        run = [ids[r+i] for i in range(n)]
                        out += bytes([r, n, min(table[i - 1][0] for i in run if i)] + run)
                    r += n + 1
                out.append(255)
            dec = bitsof(lib[idx[v].reshape(-1)]).reshape(50, 80, 8, 8).transpose(0, 2, 1, 3).reshape(H, W)
            shown.append(dec)
            report.append(dict(view=B * PER + v, bytes=len(out) - at, records=full, silhouette_pixels_wrong=round(wrong / max(total, 1), 4), cells=len(cells), cells_over_16_wrong=bad, tower_and_rock_pixels_wrong=round(ow / max(ot, 1), 4), tower_and_rock_cells_over_16_wrong=ob, tower_and_rock_pixels_added=round(ox / max(ot, 1), 5), tower_and_rock_cells_adding_over_4=oc, terrain_pixels_hidden_that_should_show=round(extra / max(total - ot, 1), 5), records_nearer_than_truth=int(nearer), flipped=int((dec != bits[v]).sum())))
        if len(out) > 65536:
            # A bank holds 64K. One that is over gives up its smallest slivers of silhouette, a pixel more at a time, until it fits.
            least += 1; del shown[kept[0]:], report[kept[1]:]; print('bank', B + 1, 'is', len(out) - 65536, 'bytes over: slivers under', least, 'pixels go', flush=True); continue
        banks.append(bytes(out)); print('bank', B + 1, len(out), 'tiles', len(lib), 'tile error', round(err, 3), 'mask err', round(merr, 3), 'least sliver', least, flush=True)
        (BUILD / f'bank{B + 1}.bin').write_bytes(out)
        B += 1; least = 3
    np.save(BUILD / 'shown.npy', np.array(shown, np.uint8))
    (BUILD / 'codec.json').write_text(json.dumps(report, indent=1))
    for r in report: print(r)
    return banks


if __name__ == '__main__':
    bake()
    s = np.load(BUILD / 'shown.npy')
    for k in (0, 5, 14): Image.fromarray(s[k] * 255).save(BUILD / f'shown{k}.png')
