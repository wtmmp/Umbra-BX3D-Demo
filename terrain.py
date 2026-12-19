"""Build the collision height map and platform heights."""
import numpy as np
import scene
from scene import BUILD

U = 204.8


def heights():
    g = scene.ground(); c = (np.arange(128) - 64) * 40 / 128; X, Z = np.meshgrid(c, c)
    m = np.clip(np.round(g * U / 4), 0, 253).astype(np.uint8)
    m[g >= scene.WATER] = np.maximum(m[g >= scene.WATER], 1); m[g < scene.WATER] = 0          # a height of nothing is the pond: only there do feet move water
    assert g.max() * U / 4 < 190, g.max()
    a = np.arctan2(Z, X); edge = scene.MESA + .9 * np.sin(a * 3 + .6) + .55 * np.sin(a * 7 + 2.1) + .28 * np.sin(a * 17)
    m[np.hypot(X, Z) > edge - 1.5] = 254
    for x, z, r in scene.ROCKS: m[np.hypot(X - x, Z - z) < r + .45] = 254
    for i, (x, z, r0, r1, h) in enumerate(scene.TOWERS):
        if i == scene.CLIMB: continue          # the low pillar is climbed: its shaft is only a very high step
        m[np.hypot(X - x, Z - z) < r1 + .35] = 254
        m[np.hypot(X - x, Z - z) < r0 + .25] = 255
    # The slabs on one pillar, and its top: steps too high for a byte of height, so the map holds
    # their numbers (200 up) and game.asm their heights. A step is climbed only by jumping.
    x0, z0, r0, r1, h = scene.TOWERS[scene.CLIMB]; shaft = np.hypot(X - x0, Z - z0) < scene.SHAFT; plat = []
    for k, (x, z, top, c, q) in enumerate(scene.slabs(scene.ground0())):
        u, v = (X - x) * c + (Z - z) * q, -(X - x) * q + (Z - z) * c; plat.append(top)
        # a slab one turn up lies over the same squares as the one below it: game.asm tells them apart by the player's height
        if k < scene.PERTURN: m[(np.abs(u) < scene.SLAB[1] + .12) & (np.abs(v) < scene.SLAB[2] + .12)] = 200 + k
    m[shaft] = 200 + len(plat); plat.append(scene.ground0() + h)       # the shaft is the last step: only a jump from the highest slab reaches its top
    (BUILD / 'plat.inc').write_text('PLATS equ %d\nPERTURN equ %d\nSTACKED equ %d\nplat: dw %s\n' % (len(plat), scene.PERTURN, len(plat) - 1 - scene.PERTURN, ','.join(str(round(t * U / 4 * 64)) for t in plat)))
    # The hut: walls stop feet and shots (255), windows stop only feet (254), doorways are open.
    hx, hz, W, D, T, _, _, door, _, wc, ww, *_ = scene.HUT; dx, dz = np.abs(X - hx), np.abs(Z - hz)
    shell = (np.maximum(dx - W, dz - D) < .2) & (np.maximum(dx - (W - T), dz - (D - T)) > -.2)
    doorway = (dz < door - .25) & (dx > W - T - .4); window = (np.abs(dx - wc) < ww) & (dz > D - T - .4)
    m[shell & ~doorway] = 255; m[shell & window] = 254
    return m

