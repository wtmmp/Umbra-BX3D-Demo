"""The droid, offline: one articulated SDF model, baked to every size, facing and stride.

The DMV only copies these bits. Nothing about the droid is computed at runtime
except which baked frame to show and where its feet land on the baked terrain.
"""
import numpy as np
import scene

PITCH = scene.PITCH - .04
HEIGHT = 2.45         # metres
FACINGS, STRIDES = 8, 6


def _len(v): return np.sqrt((v * v).sum(-1))


def capsule(p, a, b, r):
    a, b = np.asarray(a, float), np.asarray(b, float)
    pa, ba = p - a, b - a
    h = np.clip((pa @ ba) / (ba @ ba), 0, 1)
    return _len(pa - h[:, None] * ba) - r


def rbox(p, c, half, r):
    q = np.abs(p - np.asarray(c, float)) - (np.asarray(half, float) - r)
    return _len(np.maximum(q, 0)) + np.minimum(q.max(-1), 0) - r


def ellipsoid(p, c, rad):
    rad = np.asarray(rad, float); q = (p - np.asarray(c, float)) / rad
    k0 = _len(q); k1 = _len(q / rad)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)


def pose(stride):
    """Leg joints for one of four stride phases. Arms hold the rifle level."""
    ph = 2 * np.pi * stride / STRIDES
    legs = []
    for side, off in ((-1, 0.0), (1, np.pi)):
        sw = 0.42 * np.sin(ph + off)
        knee_bend = 0.55 * max(0.0, np.sin(ph + off + 1.2))
        hip = np.array([0.075 * side, 0.50, 0.0])
        knee = hip + 0.245 * np.array([0, -np.cos(sw), np.sin(sw)])
        a2 = sw - knee_bend
        ankle = knee + 0.25 * np.array([0, -np.cos(a2), np.sin(a2)])
        legs.append((hip, knee, ankle, a2))
    bob = 0.012 * abs(np.cos(ph))
    return legs, bob


def sdf(p, stride):
    """Return distance and material id: 0 armour, 1 joints/dark, 2 visor, 3 rifle."""
    legs, bob = pose(stride)
    p = p - np.array([0, bob, 0])
    parts = []
    add = lambda d, m: parts.append((d, m))
    add(ellipsoid(p, (0, 0.925, 0.005), (0.088, 0.085, 0.098)), 0)
    add(rbox(p, (0, 0.925, 0.082), (0.066, 0.020, 0.022), 0.008), 2)
    add(rbox(p, (0, 0.975, -0.03), (0.016, 0.05, 0.075), 0.012), 1)
    add(capsule(p, (0, 0.82, 0), (0, 0.88, 0), 0.042), 1)
    # The chest tapers into a narrow waist. A power pack marks the back.
    t = np.clip((p[:, 1] - 0.56) / 0.28, 0, 1); sx = 0.085 + 0.085 * t
    q = p.copy(); q[:, 0] = q[:, 0] / sx * 0.15
    add(rbox(q, (0, 0.71, 0), (0.15, 0.145, 0.095), 0.045) * np.minimum(1, sx / 0.15), 0)
    add(rbox(p, (0, 0.745, 0.075), (0.095, 0.06, 0.045), 0.02), 0)
    add(rbox(p, (0, 0.74, -0.12), (0.085, 0.085, 0.05), 0.02), 1)
    for s in (-1, 1): add(capsule(p, (0.05 * s, 0.70, -0.16), (0.05 * s, 0.80, -0.16), 0.022), 0)
    add(rbox(p, (0, 0.525, 0), (0.115, 0.055, 0.085), 0.03), 1)
    for s in (-1, 1):
        sh = np.array([0.205 * s, 0.805, 0.0])
        add(ellipsoid(p, sh + [0, .012, 0], (0.092, 0.075, 0.095)), 0)
        el = np.array([0.20 * s, 0.655, 0.09]); hand = np.array([0.05 * s, 0.665, 0.24])
        add(capsule(p, sh, el, 0.042), 1)
        add(capsule(p, el, hand, 0.048), 0)
    add(rbox(p, (0, 0.67, 0.27), (0.036, 0.048, 0.20), 0.012), 3)
    add(capsule(p, (0, 0.68, 0.42), (0, 0.68, 0.60), 0.022), 3)
    for hip, knee, ankle, a2 in legs:
        add(capsule(p, hip, knee, 0.058), 0)
        add(ellipsoid(p, knee + [0, 0, .012], (0.056, 0.056, 0.062)), 1)
        add(capsule(p, knee, ankle, 0.054), 0)
        add(rbox(p, ankle + np.array([0, -0.022, 0.035]), (0.058, 0.030, 0.095), 0.015), 1)
    d = np.stack([x for x, _ in parts]); m = np.array([k for _, k in parts])
    i = d.argmin(0)
    return d[i, np.arange(len(p))], m[i]


def render(facing, stride, px_per_unit, pad=6):
    """Orthographic render at the scene's pitch. Returns lum, alpha, anchor (x, y) in pixels.
    Supersampled 4x and box-filtered. Facing 0 = walking away from the camera."""
    ss = 1
    yaw = 2 * np.pi * facing / FACINGS
    # Camera basis in model space: model turned by yaw, camera pitched down.
    cy, sy_ = np.cos(yaw), np.sin(yaw)
    cp, sp = np.cos(PITCH), np.sin(PITCH)
    fwd = np.array([0, -sp, cp])            # camera looks along +z, down
    right = np.array([1.0, 0, 0]); up = np.cross(fwd, right)
    R = np.array([[cy, 0, -sy_], [0, 1, 0], [sy_, 0, cy]])
    fwd, right, up = R @ fwd, R @ right, R @ up
    wpx = int(np.ceil(1.35 * px_per_unit)) + 2 * pad
    hpx = int(np.ceil(1.40 * px_per_unit)) + 2 * pad
    ax, ay = wpx / 2, hpx - pad - 0.26 * px_per_unit   # foot point on screen
    xs = ((np.arange(wpx * ss) + 0.5) / ss - ax) / px_per_unit
    ys = (ay - (np.arange(hpx * ss) + 0.5) / ss) / px_per_unit
    X, Y = np.meshgrid(xs, ys)
    o = X.reshape(-1, 1) * right + Y.reshape(-1, 1) * up - 3 * fwd
    n = o.shape[0]; t = np.zeros(n); hit = np.zeros(n, bool); live = np.ones(n, bool)
    for _ in range(90):
        idx = np.nonzero(live)[0]
        if not len(idx): break
        d, _ = sdf(o[idx] + fwd * t[idx, None], stride)
        h = d < 0.0015
        hit[idx[h]] = True
        t[idx] += d
        live[idx[h | (t[idx] > 6)]] = False
    idx = np.nonzero(hit)[0]
    p = o[idx] + fwd * t[idx, None]
    _, mat = sdf(p, stride)
    e = 0.002; nrm = np.zeros_like(p)
    for k in range(3):
        dd = np.zeros(3); dd[k] = e
        nrm[:, k] = sdf(p + dd, stride)[0] - sdf(p - dd, stride)[0]
    nrm /= _len(nrm)[:, None]
    # Lights live in camera space so every orbit view reads the same way.
    key = 0.75 * up - 0.66 * fwd; key /= _len(key)
    lam = np.clip(nrm @ key, 0, 1)
    side = np.abs(nrm @ right)
    h = key - fwd; h /= _len(h)
    spec = np.clip(nrm @ h, 0, 1) ** 24
    rl = np.clip(side - 0.55, 0, 1) * 2.2 * np.clip(0.4 + nrm @ up, 0, 1)
    alpha = hit.astype(float)
    return dict(lam=lam, spec=spec, rl=rl, mat=mat, idx=idx, n=n, alpha=alpha, wpx=wpx, hpx=hpx, ax=ax, ay=ay)


def shade(r, dark):
    lam, spec, rl, mat, idx = r['lam'], r['spec'], r['rl'], r['mat'], r['idx']
    if dark:
        alb = np.choose(mat, [0.16, 0.05, 0.0, 0.14])
        c = alb * (0.15 + 0.9 * lam) + 0.65 * spec + 0.60 * rl
        c = np.where(mat == 2, 1.0, c)          # glowing visor
    else:
        alb = np.choose(mat, [1.0, 0.34, 0.0, 0.62])
        c = alb * (0.42 + 0.95 * lam) + 0.5 * spec + 0.30 * rl
    out = np.zeros(r['n']); out[idx] = c
    return out


MASTER = 240


def master(facing, stride):
    """One large render per pose. Every screen size is a box reduction of it."""
    r = render(facing, stride, MASTER)
    return r, [shade(r, d).reshape(r['hpx'], r['wpx']) for d in (0, 1)]


def reduce(img, ax, ay, scale, w, h, x0, y0):
    """Area-average master pixels into a w x h grid whose pixel (x0, y0) holds the anchor."""
    I = np.pad(img, 1).cumsum(0).cumsum(1)
    def at(y, x):
        y = np.clip(y, 0, I.shape[0] - 1.001); x = np.clip(x, 0, I.shape[1] - 1.001)
        a, b = y.astype(int), x.astype(int); u, v = (y - a)[:, None], (x - b)[None]
        g = lambda i, j: I[i][:, j]
        return (g(a, b) * (1 - v) + g(a, b + 1) * v) * (1 - u) + (g(a + 1, b) * (1 - v) + g(a + 1, b + 1) * v) * u
    xs = (np.arange(w + 1) - x0) * scale + ax + .5; ys = (np.arange(h + 1) - y0) * scale + ay + .5
    S = at(ys, xs); return (S[1:, 1:] - S[:-1, 1:] - S[1:, :-1] + S[:-1, :-1]) / scale ** 2
