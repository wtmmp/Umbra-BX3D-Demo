"""World constants shared by the C++ baker, the sprite baker and the Z80 tables."""
import numpy as np, subprocess, os
from pathlib import Path
ROOT = Path(__file__).resolve().parent; BUILD = ROOT / 'build'
GXX = Path(os.environ.get('GXX', 'g++'))
W, H, VIEWS = 640, 400, 24
MESA, DAIS_R = 17.6, 3.4
# The hut: centre x, z, half length, half depth, wall thickness, floor height, wall height,
# half door width, top of the openings, window centres from the middle, half window width, sill height
HUT = (-10.3, 1.2, 3.6, 2.6, .7, .5, 3.3, 1.0, 2.25, 1.6, .85, .9, 2.85)          # (the last: the doorways' height. The figures stand 2.5 m, and walked through a lower one with their heads in the lintel)
WATER_TONE = (.27, .58)          # the darkest and the lightest the water is baked: always a middle tone, so that a ripple's lit face and its dark face both show on it
WATER_GAIN = 1.9    # mid-grey water: a ripple's lit face and its dark face both show against it
WATER = -.06        # the pond's surface; ground below it is under water (material 4)
POND = [(10.8, -1.4, 1.375, 2.3, 1.5), (8.4, -3.4, 1.25, 1.5, 1.3), (12.9, 0.5, 1.125, 1.3, 1.5), (9.6, 0.9, 0.9, 1.1, 1.0), (11.2, -4.9, 1.5, 2.0, 1.5), (13.2, -3.2, 1.125, 1.4, 1.3), (9.0, -6.4, 1.0, 1.2, 1.0)]     # bowls: x, z, depth, half-widths
ORBIT_R, ORBIT_Y, PITCH, FOCAL = 38.0, 25.0, np.radians(37.0), 600.0
# Off-axis frustum. 640 x 400 on a 4:3 monitor has 5:6 pixel aspect.
FY, CY = 500.0, 268.0
SUN = np.array([-0.56, 0.72, -0.42]); SUN /= np.linalg.norm(SUN)
SEAM = 4.0          # metres between paving seams; the wire mesh uses the same grid
LOOK = dict(GROUND_A=.80, CLIFF_A=.50, TOWER_A=1.0, ROCK_A=.9, SEAM=SEAM, SEAM_W=1.15, SEAM_A=.12, KEY=1.25, AMB=.16, AMB_UP=.10, AMB_FILL=.22)
HILLS = [(-9, -6, 2.6, 3.0), (9.5, -8, 3.0, 3.4), (4.5, 10, 2.4, 2.7), (-10, 8.5, 2.9, 3.1),
         (12.5, 4, 1.9, 2.4), (-1.5, -13, 2.0, 2.4)]
TOWERS = [(-4.4, 6.8, .62, 1.45, 8.6), (6.2, 1.8, .95, 1.6, 11.2), (-3.8, -8.2, .60, 1.4, 7.8),
          (8.2, 11.2, .66, 1.5, 8.8), (-14.6, -4.6, .58, 1.3, 7.4), (4.2, -12.8, .62, 1.4, 8.0)]
ROCKS = [(-5.6, -3.6, .75), (3.6, 6.6, .6), (12.9, -3.4, .55), (-11.6, -9.6, .7), (.8, -6.2, .65),
         (14.6, -5.6, .6), (-5.4, 12.8, .8), (.2, 14.6, .55), (14.6, 7.8, .7), (-1.0, 8.6, .45)]

# Stone slabs jut out of one tower in a spiral, each a jump above the last:
# (tower, degrees round it, height of its top above the tower's foot)
CLIMB = 1
PERTURN = 7         # slabs to one turn of the spiral: the eighth is straight above the first
STEPS = [(255 - 360 / PERTURN * k, 1.12 * (k + 1)) for k in range(9)]       # nine slabs, a turn and a quarter; the pillar's own top, at 11.2 m, is the tenth step
SHAFT = 1.7         # feet come no nearer the pillar's axis than this, except on its top
SLAB = (2.05, 1.15, .8, .22)        # centre's distance from the tower's axis, half length outward, half width, thickness


def slabs(base):
    """x, z, top, cos, sin of each slab; base is the ground height at the tower's foot."""
    tx, tz = TOWERS[CLIMB][:2]; out = []
    for a, h in STEPS:
        c, q = float(np.cos(np.radians(a))), float(np.sin(np.radians(a)))
        out.append((tx + SLAB[0] * c, tz + SLAB[0] * q, base + h, c, q))
    return out


def shore(mat):
    """The water's edge: the pixels of water that touch anything that is not water. Baked lit, a
    bright rim that makes the pond read as water; the pond's rings stop inside it."""
    w = mat == 4; inner = w.copy()
    inner[1:] &= w[:-1]; inner[:-1] &= w[1:]; inner[:, 1:] &= w[:, :-1]; inner[:, :-1] &= w[:, 1:]
    return w & ~inner


def water(bits, mat):
    """Calm water as it is baked: every other pixel column lit. A line the graphics controller
    draws across it can then be taken off again exactly, by drawing the same line with that
    pattern, so the pond's rings never have to be repaired from the bake."""
    out = bits.copy(); x = np.arange(bits.shape[1])[None, :] % 2 == 0
    out[mat == 4] = np.broadcast_to(x, bits.shape)[mat == 4]
    return out


def ground0():
    """Ground height at the foot of the tower with the slabs (the pad and dais do not reach it)."""
    x, z = TOWERS[CLIMB][:2]; r = np.hypot(x, z); sm = lambda a, b, v: (lambda u: u * u * (3 - 2 * u))(np.clip((v - a) / (b - a), 0, 1))
    h = sum(k[2] * np.exp(-((x - k[0]) ** 2 + (z - k[1]) ** 2) / (2 * k[3] ** 2)) for k in HILLS)
    return round(float(h * sm(DAIS_R * .8, DAIS_R + 4, r)), 3)


def header():
    arr = lambda n, a, w: f'static double {n}[][{w}]={{' + ','.join('{' + ','.join(map(str, t)) + '}' for t in a) + '};\n'
    t = f'static const double MESA={MESA},DAIS_R={DAIS_R},WATER={WATER},ORBIT_R={ORBIT_R},ORBIT_Y={ORBIT_Y},PITCH={PITCH},FOCAL={FOCAL},FY={FY},CY={CY};\n'
    t += 'static const double ' + ','.join(f'{k}={v}' for k, v in LOOK.items()) + ';\n'
    t += 'static const V SUN{%r,%r,%r};\n' % tuple(float(v) for v in SUN)
    t += 'static const double HUT[]={' + ','.join(map(str, HUT)) + '};\n'
    g0 = ground0(); t += arr('SLABS', slabs(g0), 5) + f'static const double SLAB[]={{{SLAB[1]},{SLAB[2]},{SLAB[3]}}};\n'
    t += arr('POND', POND, 5) + arr('HILLS', HILLS, 4) + arr('TOWERS', TOWERS, 5) + arr('ROCKS', ROCKS, 3)
    return t


def build():
    BUILD.mkdir(exist_ok=True)
    t = header(); inc = BUILD / 'world.inc'
    if not inc.exists() or inc.read_text() != t: inc.write_text(t)
    exe = BUILD / 'world.exe'
    if not exe.exists() or exe.stat().st_mtime < max(inc.stat().st_mtime, (ROOT / 'world.cpp').stat().st_mtime):
        env = dict(os.environ, PATH=str(GXX.parent) + os.pathsep + os.environ['PATH'])
        subprocess.run([str(GXX), '-O3', '-ffast-math', '-march=native', '-static', '-I', str(BUILD), '-o', str(exe), str(ROOT / 'world.cpp')], check=True, env=env)
    return exe


def view(k, ss=3):
    exe = build(); out = BUILD / 'views' / f'v{k:02d}s{ss}.bin'; out.parent.mkdir(exist_ok=True)
    if not out.exists() or out.stat().st_mtime < exe.stat().st_mtime:
        subprocess.run([str(exe), 'view', str(k), str(VIEWS), str(ss), str(out)], check=True)
    a = np.fromfile(out, '<f4').reshape(3, H, W)
    l = a[0].copy(); w = a[2] == 4; l[w] = WATER_TONE[0] + (WATER_TONE[1] - WATER_TONE[0]) * np.clip(l[w] * WATER_GAIN, 0, 1)         # the water's tone is set here, so changing it needs no new render
    return l, a[1]


def material(k, ss=3):
    """What the nearest thing at each pixel is: 0 ground, 1 cliff, 2 tower, 3 rock, 4 water, -1 sky."""
    view(k, ss); return np.fromfile(BUILD / 'views' / f'v{k:02d}s{ss}.bin', '<f4').reshape(3, H, W)[2].astype(int)


def ground():
    exe = build(); out = BUILD / 'ground.bin'
    subprocess.run([str(exe), 'ground', str(out)], check=True)
    return np.fromfile(out, '<f4').reshape(128, 128)


def project(k, pts):
    """World points (N,3) -> screen x, y and depth. The Z80 tables follow this exactly."""
    a = 2 * np.pi * k / VIEWS; pts = np.atleast_2d(pts)
    side = pts[:, 0] * np.cos(a) + pts[:, 2] * np.sin(a)
    along = ORBIT_R - pts[:, 0] * np.sin(a) + pts[:, 2] * np.cos(a)
    dy = pts[:, 1] - ORBIT_Y
    z = along * np.cos(PITCH) - dy * np.sin(PITCH); v = along * np.sin(PITCH) + dy * np.cos(PITCH)
    return W / 2 + FOCAL * side / z, CY - FY * v / z, z


BAYER = np.array([[0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26],
                  [12, 44, 4, 36, 14, 46, 6, 38], [60, 28, 52, 20, 62, 30, 54, 22],
                  [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25],
                  [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]]) + 0.5


def tone(l):
    x = np.clip(l, 0, 1)
    y = .45 * x + .55 * x * x * (3 - 2 * x)
    return np.clip((y - .025) * 1.06, 0, 1)


def dither(l, levels=64):
    h, w = l.shape
    g = tone(l)
    if levels < 64: g = np.round(g * levels) / levels
    return (g > np.tile(BAYER, (h // 8 + 1, w // 8 + 1))[:h, :w] / 64).astype(np.uint8)


def ink(l, d):
    """A dark line on the far side of every depth step: towers, rocks and crests get outlines."""
    l = l.copy(); far = np.zeros(l.shape, bool)
    for ax in (0, 1):
        for s in (1, -1):
            n = np.roll(d, s, ax)
            far |= (d - n > .9) & (d < 5000)
    l[far] *= .1
    return l
