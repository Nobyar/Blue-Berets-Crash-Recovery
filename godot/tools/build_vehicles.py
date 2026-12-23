"""Models the 4x4 (veh_ltv.glb) and the pulse-array truck (veh_pulse.glb) for the Godot build with tools/meshkit.py.
Same layout as the browser game's trucks (veh.json: wheel spots, half extents, seats, lamp and roof heights, DOE badges),
so driving, seating, lamps, the .50 cal mount and collisions are unchanged. Nodes: main, wheel_<i>, hl_<i>.
  python3 godot/tools/build_vehicles.py [ltv|pulse]   (then godot --headless --path godot --import)"""
import math, os, sys
import numpy as np
from meshkit import *
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, '..', 'models')
BLACK = (0.10, 0.105, 0.11); DARK = (0.16, 0.165, 0.17); STEEL = (0.42, 0.43, 0.44); IRON = (0.24, 0.24, 0.245); RUB = (0.085, 0.085, 0.085)
OLIVE = (0.27, 0.30, 0.19); SEAT = (0.23, 0.245, 0.23); AMBER = (0.85, 0.42, 0.05); RED = (0.55, 0.03, 0.02); GLASS = (0.55, 0.66, 0.70)
WR = 0.42   # tyre radius

def bolt(k, p, ax='x', r=0.012, col=STEEL, node='main'): k.add(cyl(r, 0.014, 6, ax, 0), 'steel', col, T(*p), node, split=0)
def mirror(k, sh, cls, col, **kw):
    k.add(sh, cls, col, **kw); k.add(xf(sh, S(-1, 1, 1)), cls, col, **kw)

def wheel(k, node, side):
    """Mud-terrain tyre with a two-row block tread, on a dished steel wheel; side = +1 for the right of the truck."""
    w = 0.155; add = lambda sh, cls, col, M=np.eye(4), **kw: k.add(sh, cls, col, M, node, dirt=1.3, **kw)
    add(lathe([(0.225, -0.115), (0.245, -0.14), (0.29, -w), (0.355, -w), (0.385, -0.14), (0.396, -0.11), (0.398, 0), (0.396, 0.11), (0.385, 0.14), (0.355, w), (0.29, w), (0.245, 0.14), (0.225, 0.115)], 30), 'rubber', RUB, split=0)
    n = 22
    for i in range(n):
        a = 360 / n * i
        for s in (-1, 1):
            add(rbox((0.10, 0.028, 0.07), 0), 'rubber', (0.1, 0.1, 0.1), R('x', a + s * 4) @ T(s * 0.052, WR - 0.014, 0) @ R('y', s * 18), split=0)
            add(rbox((0.05, 0.04, 0.052), 0), 'rubber', (0.1, 0.1, 0.1), R('x', a + 360 / n / 2 + s * 4) @ T(s * 0.132, WR - 0.024, 0) @ R('z', -s * 24), split=0)
    for s in (-1, 1): add(ring(0.325, 0.006, 30, 4, 'x'), 'rubber', (0.11, 0.11, 0.11), T(s * (w - 0.001), 0, 0), split=0)
    o = side   # outer face
    add(lathe([(0.0, 0.03), (0.075, 0.03), (0.085, 0.022), (0.15, 0.055), (0.185, 0.05), (0.20, 0.09), (0.222, 0.115), (0.238, 0.118), (0.232, 0.10), (0.215, 0.08), (0.205, 0.0), (0.21, -0.09), (0.235, -0.118)][::-1], 30), 'paint', (0.30, 0.31, 0.32), S(o, 1, 1), split=0)
    add(cyl(0.05, 0.07, 16, 'x', 0.01), 'steel', STEEL, T(o * 0.06, 0, 0), split=0)
    add(cyl(0.03, 0.03, 12, 'x', 0.006), 'steel', IRON, T(o * 0.105, 0, 0), split=0)
    for i in range(6):
        a = math.radians(i * 60); add(cyl(0.012, 0.03, 6, 'x', 0), 'steel', STEEL, T(o * 0.045, math.cos(a) * 0.066, math.sin(a) * 0.066), split=0)
    for i in range(8):   # dark vent slots pressed into the disc
        add(rbox((0.006, 0.032, 0.05), 0), 'plastic', (0.03, 0.03, 0.03), R('x', i * 45 + 22) @ T(o * 0.052, 0.165, 0) @ R('z', o * 6), split=0)
    add(cyl(0.16, 0.02, 20, 'x', 0.004), 'steel', IRON, T(-o * 0.03, 0, 0), split=0)   # brake disc

def side_skin(z0, z1, y0, top, arches, wy, r=0.55, cut=()):
    """Outline (z, y) of a lower body side from z0 to z1 with round wheel arches cut up into it."""
    p = sorted(tuple(q) for q in top)
    low = [(z1, y0)]
    for c in sorted(arches, reverse=True):
        a = math.degrees(math.asin((y0 - wy) / r)); low += [q for q in arc(c, wy, r, a, 180 - a, 13)]
    low.append((z0, y0))
    q = [x for x in low if z0 - 1e-6 <= x[0] <= z1 + 1e-6]
    return p + q

def lamp(k, i, x, y, z, r=0.11):
    """Round headlamp: painted bucket, steel bezel with a grille guard, domed lens (node hl_<i>, lit by vehicle.gd)."""
    k.add(lathe([(r * 1.12, -0.02), (r * 1.12, 0.0), (r * 0.9, 0.05), (0, 0.06)], 20, 'z'), 'plastic', DARK, S(1, 1, 1) @ T(x, y, z), split=0)
    k.add(ring(r * 1.06, 0.013, 24, 6, 'z'), 'steel', STEEL, T(x, y, z - 0.03), split=0)
    n = 'hl_%d' % i; k.node(n)
    V, F = lathe([(0, -0.045), (r * 0.45, -0.040), (r * 0.8, -0.025), (r * 0.98, 0.0)], 20, 'z'); F = outward(V, F, np.array([0, 0, 0.1]))[1]
    k.nodes[n]['o'] = np.array([x, y, z - 0.012]); k.add((V, F), 'raw:lens', (1, 1, 1), None, n, split=0)
    for s in (-1, 0, 1): k.add(tube([(x + s * r * 0.5, y + r * 0.98 * q, z - 0.03 - 0.035 * (1 - q ** 4)) for q in (-1, -0.8, -0.4, 0.4, 0.8, 1)], 0.0045, 5), 'steel', BLACK, split=0)

def seat(k, x, y, z):
    """Bucket seat facing -z: ribbed cushion and back with side bolsters on a tube frame, headrest, belts."""
    for i in range(5): k.add(rbox((0.36, 0.09, 0.094), 0.025), 'canvas', SEAT, T(x, y + 0.075, z + (i - 2) * 0.094) @ R('x', -4), split=0)
    for i in range(6): k.add(rbox((0.34, 0.094, 0.09), 0.025), 'canvas', SEAT, T(x, y + 0.17 + i * 0.094, z + 0.27 + i * 0.016) @ R('x', 10), split=0)
    for s in (-1, 1):
        k.add(rbox((0.075, 0.12, 0.46), 0.03), 'canvas', DARK, T(x + s * 0.205, y + 0.09, z) @ R('x', -4), split=0)
        k.add(rbox((0.07, 0.54, 0.12), 0.03), 'canvas', DARK, T(x + s * 0.195, y + 0.42, z + 0.285) @ R('x', 10), split=0)
        k.add(tube([(x + s * 0.18, y - 0.09, z - 0.18), (x + s * 0.18, y + 0.02, z - 0.18), (x + s * 0.18, y + 0.02, z + 0.2), (x + s * 0.18, y - 0.09, z + 0.2)], 0.013, 6), 'steel', IRON, split=0)
        k.add(rbox((0.04, 0.5, 0.008), 0), 'canvas', (0.33, 0.33, 0.27), T(x + s * 0.09, y + 0.43, z + 0.232) @ R('x', 10) @ R('z', s * 6), split=0)
        k.add(cyl(0.008, 0.12, 6), 'steel', STEEL, T(x + s * 0.07, y + 0.74, z + 0.37), split=0)
    k.add(rbox((0.24, 0.14, 0.09), 0.035), 'canvas', DARK, T(x, y + 0.83, z + 0.38) @ R('x', 8), split=0)
    k.add(rbox((0.05, 0.07, 0.02), 0.006), 'steel', STEEL, T(x, y + 0.2, z + 0.225), split=0)

def cabin(k, W, F0, z, dash_y, col, wheel_x=-0.45):
    """Seats, dash, wheel, console and controls; z = the seats' z, F0 = floor height, W = cabin half width."""
    for x in (-0.45, 0.45): seat(k, x, F0 + 0.10, z)
    dz = z - 0.86
    k.add(plate([(dz - 0.16, dash_y), (dz + 0.10, dash_y + 0.02), (dz + 0.14, dash_y - 0.05), (dz + 0.11, dash_y - 0.20), (dz - 0.05, dash_y - 0.26), (dz - 0.16, dash_y - 0.26)], -W + 0.08, W - 0.08, 0.015), 'plastic', BLACK)
    k.add(plate([(dz - 0.02, dash_y), (dz + 0.13, dash_y + 0.015), (dz + 0.16, dash_y + 0.06), (dz, dash_y + 0.10)], wheel_x - 0.2, wheel_x + 0.2, 0.012), 'plastic', DARK)   # instrument hood
    for i, x in enumerate((-0.12, 0.0, 0.12)): k.add(cyl(0.035, 0.02, 14, 'z'), 'steel', IRON, T(0.45 + x, dash_y - 0.07, dz + 0.135), split=0)
    k.add(rbox((0.36, 0.13, 0.02), 0.006), 'plastic', DARK, T(0.45, dash_y - 0.17, dz + 0.115) @ R('x', 8))
    k.add(tube([(0.28, dash_y + 0.0, dz + 0.17), (0.62, dash_y + 0.0, dz + 0.17)], 0.012, 8), 'steel', IRON, split=0)
    # radio stack and shifters on the tunnel
    k.add(plate([(z - 0.42, F0), (z + 0.38, F0), (z + 0.38, F0 + 0.26), (z + 0.02, F0 + 0.30), (z - 0.42, F0 + 0.24)], -0.13, 0.13, 0.012), 'plastic', DARK)
    k.add(rbox((0.24, 0.10, 0.24), 0.008), 'paint', OLIVE, T(0, F0 + 0.34, z + 0.2)); k.add(rbox((0.22, 0.08, 0.012), 0), 'plastic', BLACK, T(0, F0 + 0.34, z + 0.08) , split=0)
    for i in range(4): k.add(cyl(0.011, 0.02, 8, 'z'), 'steel', STEEL, T(-0.075 + i * 0.05, F0 + 0.325, z + 0.068), split=0)
    for x, h, a in ((0.03, 0.3, -8), (-0.05, 0.2, -4)):
        k.add(cyl(0.05, 0.05, 12, r2=0.02), 'rubber', RUB, T(x, F0 + 0.28, z - 0.2), split=0)
        k.add(cyl(0.008, h, 6), 'steel', STEEL, T(x, F0 + 0.28 + h / 2, z - 0.2) @ R('x', a), split=0); k.add(trimesh_ball(0.026), 'plastic', BLACK, T(x, F0 + 0.29 + h, z - 0.2 - math.sin(math.radians(a)) * -h / 2), split=0)
    # steering wheel: rim, three spokes, boss, column
    M = T(wheel_x, dash_y + 0.10, dz + 0.27) @ R('x', 62)
    k.add(ring(0.185, 0.015, 28, 8), 'plastic', BLACK, M, split=0); k.add(cyl(0.045, 0.04, 14), 'plastic', BLACK, M, split=0)
    for a in (0, 130, 230): k.add(rbox((0.14, 0.012, 0.03), 0), 'steel', IRON, M @ R('y', a + 90) @ T(0.11, 0, 0), split=0)
    k.add(tube([(wheel_x, dash_y + 0.09, dz + 0.26), (wheel_x, dash_y - 0.08, dz + 0.02)], 0.022, 8), 'steel', IRON, split=0)
    for x in (-0.12, 0.0, 0.1): k.add(rbox((0.06, 0.09, 0.012), 0), 'rubber', RUB, T(wheel_x + x, F0 + 0.12, dz + 0.06) @ R('x', -35), split=0)
    k.add(rbox((W - 0.05, F0 + 0.005, z + 0.62), 0.01, (-W + 0.05, F0 - 0.035, dz - 0.1)), 'rubber', (0.13, 0.13, 0.13))   # rubber floor mat
    for i in range(12): k.add(rbox((2 * W - 0.2, 0.008, 0.012), 0.003), 'rubber', (0.13, 0.13, 0.13), T(0, F0 + 0.008, dz + 0.1 + i * 0.1), split=0)

def trimesh_ball(r):
    m = trimesh.creation.icosphere(1, r); return m.vertices, m.faces

def running_gear(k, zs, wx, L, y=-0.2):
    """Ladder frame, axles with differentials, leaf springs, dampers, driveshafts, exhaust, tanks (all under the tub)."""
    for s in (-1, 1): k.add(rbox((0.07, 0.13, 2 * L - 0.25), 0.01), 'steel', BLACK, T(s * 0.42, 0.0, 0), dirt=1.4)
    for z in np.linspace(-L + 0.35, L - 0.35, 5): k.add(rbox((0.84, 0.08, 0.06), 0.01), 'steel', BLACK, T(0, 0.0, z), dirt=1.4, split=0)
    for zc in zs:
        k.add(cyl(0.045, 2 * wx - 0.2, 10, 'x'), 'steel', IRON, T(0, y, zc), dirt=1.5, split=0)
        k.add(xf(trimesh_ball(0.15), S(1.0, 0.95, 1.15)), 'steel', IRON, T(0.12, y, zc), dirt=1.5, split=0); k.add(cyl(0.12, 0.03, 12, 'z'), 'steel', STEEL, T(0.12, y, zc + 0.15), dirt=1.5, split=0)
        for s in (-1, 1):
            for i in range(4): k.add(tube([(s * 0.56, 0.0 - i * 0.004, zc - 0.55 + i * 0.09), (s * 0.56, y + 0.075 + i * 0.016 - 0.03, zc), (s * 0.56, 0.0 - i * 0.004, zc + 0.55 - i * 0.09)], 0.013, 5), 'steel', IRON, dirt=1.4, split=0)
            k.add(cyl(0.028, 0.36, 8), 'paint', (0.55, 0.42, 0.06), T(s * 0.60, y + 0.24, zc + 0.12) @ R('x', 14), split=0); k.add(cyl(0.014, 0.2, 8), 'steel', STEEL, T(s * 0.60, y + 0.06, zc + 0.08) @ R('x', 14), split=0)
            k.add(cyl(0.11, 0.05, 14, 'x'), 'steel', IRON, T(s * (wx - 0.13), y, zc), dirt=1.3, split=0)
    k.add(tube([(0.12, y, zs[0] + 0.1), (0.05, -0.04, -0.1), (0.12, y, zs[1] - 0.1)], 0.03, 8), 'steel', IRON, dirt=1.4, split=0)
    k.add(rbox((0.34, 0.2, 0.42), 0.04), 'steel', IRON, T(0.03, -0.03, -0.1), dirt=1.4)
    k.add(tube(bend([(-0.25, -0.06, zs[0] + 0.3), (-0.28, -0.08, 0.3), (-0.28, -0.08, zs[1] - 0.45), (-0.62, -0.05, zs[1] + 0.5), (-0.62, -0.05, L - 0.06)], 0.15), 0.028, 8), 'steel', (0.35, 0.27, 0.2), split=0)
    k.add(cyl(0.085, 0.45, 12, 'z'), 'steel', (0.35, 0.28, 0.22), T(-0.28, -0.08, 0.5), split=0)
    k.add(rbox((0.3, 0.22, 0.6), 0.04), 'paint', BLACK, T(0.68, 0.02, 0.0), dirt=1.4)

def front(k, W, L, wy, col, hy, w_in):
    """Bumper, winch, recovery hooks, brush guard, indicators; hy = lamp height."""
    z = -L
    k.add(plate([(-W, 0.13), (-W + 0.14, 0.06), (W - 0.14, 0.06), (W, 0.13), (W, 0.30), (-W, 0.30)], z - 0.12, z + 0.02, 0.014, axis='z'), 'steel', DARK)
    for s in (-1, 1):
        for x in (0.42, 0.78): bolt(k, (s * x, 0.24, z - 0.125), 'z')
        k.add(tube(bend([(s * 0.6, 0.09, z - 0.10), (s * 0.6, 0.09, z - 0.21), (s * 0.6, 0.19, z - 0.21), (s * 0.6, 0.19, z - 0.10)], 0.05), 0.016, 7), 'paint', (0.5, 0.06, 0.04), split=0)
        k.add(rbox((0.13, 0.06, 0.02), 0.008), 'plastic', AMBER, T(s * (W - 0.12), 0.38, z - 0.012), dirt=0.3, split=0)
        k.add(tube(bend([(s * 0.52, 0.28, z - 0.09), (s * 0.52, hy + 0.12, z - 0.12), (s * 0.40, hy + 0.17, z - 0.10)], 0.1) + [(0, hy + 0.17, z - 0.10)], 0.021, 8), 'paint', BLACK, split=0)
        k.add(tube(bend([(s * 0.52, 0.36, z - 0.10), (s * (W - 0.03), 0.40, z - 0.12), (s * (W - 0.03), hy + 0.12, z - 0.09), (s * 0.52, hy + 0.12, z - 0.12)], 0.09), 0.017, 8), 'paint', BLACK, split=0)
        k.add(tube([(s * 0.18, 0.28, z - 0.10), (s * 0.18, hy + 0.17, z - 0.10)], 0.014, 7), 'paint', BLACK, split=0)
    k.add(cyl(0.055, 0.34, 14, 'x'), 'steel', (0.45, 0.45, 0.44), T(0, 0.345, z - 0.02), split=0)
    for i in range(9): k.add(ring(0.057, 0.007, 14, 4, 'x'), 'steel', STEEL, T(-0.14 + i * 0.035, 0.345, z - 0.02), split=0)
    for s in (-1, 1): k.add(rbox((0.10, 0.13, 0.14), 0.015), 'paint', BLACK, T(s * 0.23, 0.35, z - 0.02), split=0)
    k.add(rbox((0.24, 0.06, 0.03), 0.01), 'steel', STEEL, T(0, 0.18, z - 0.13), split=0)
    k.add(ring(0.035, 0.010, 12, 6, 'x'), 'steel', (0.5, 0.1, 0.05), T(0.0, 0.15, z - 0.16), split=0)

def grille(k, w, y0, y1, z, col):
    k.add(rbox((w * 2, y1 - y0, 0.02), 0.004), 'plastic', (0.03, 0.03, 0.03), T(0, (y0 + y1) / 2, z + 0.05), dirt=0.2)
    n = 9
    for i in range(n): k.add(rbox((w * 2 / n * 0.42, y1 - y0 - 0.02, 0.05), 0.01), 'paint', col, T(-w + (i + 0.5) * 2 * w / n, (y0 + y1) / 2, z + 0.02), split=0)

def cage_tubes(k, W, col, zf, zr, y_belt, y_top, z_base):
    r = 0.034; w = W - 0.10
    for s in (-1, 1):
        k.add(tube(bend([(s * (W - 0.08), y_belt - 0.05, zf - 0.34), (s * w, y_top, zf), (s * w, y_top, zr), (s * (W - 0.07), y_belt - 0.32, zr + 0.12)], 0.12), r, 8), 'paint', col, split=0.3)
    for z in (zf + 0.02, zr - 0.02): k.add(tube([(-w, y_top, z), (w, y_top, z)], r * 0.95, 8), 'paint', col, split=0.3)

def screen(k, W, zf, y0, y1, slope):
    """Framed split windscreen: gasket, centre bar, wipers; glass and road grime as their own see-through surfaces."""
    w = W - 0.115; z0 = zf - slope; p = lambda x, t, d=0.0: (x, y0 + (y1 - y0) * t, z0 + slope * t + d)
    for a, b in ((p(-w, 0), p(w, 0)), (p(-w, 1), p(w, 1)), (p(-w, 0), p(-w, 1)), (p(w, 0), p(w, 1)), (p(0, 0), p(0, 1))): k.add(tube([a, b], 0.021, 6), 'rubber', RUB, split=0, dirt=0.3)
    k.add(quad(p(-w, 0), p(w, 0), p(w, 1), p(-w, 1)), 'tex:glass', (1, 1, 1), uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    k.add(quad(p(-w, 0, -0.004), p(w, 0, -0.004), p(w, 1, -0.004), p(-w, 1, -0.004)), 'tex:grime', (1, 1, 1), uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    for x in (-0.55, 0.32):
        k.add(tube([p(x, 0.02, -0.03), p(x + 0.34, 0.40, -0.028)], 0.007, 5), 'steel', BLACK, split=0, dirt=0); k.add(tube([p(x + 0.16, 0.52, -0.02), p(x + 0.50, 0.24, -0.02)], 0.008, 5), 'rubber', RUB, split=0, dirt=0)

def side_mirror(k, W, y, z):
    for s in (-1, 1):
        k.add(tube(bend([(s * (W - 0.05), y - 0.12, z), (s * (W + 0.14), y - 0.04, z - 0.03), (s * (W + 0.14), y + 0.12, z - 0.03), (s * (W - 0.05), y + 0.13, z + 0.04)], 0.05), 0.010, 6), 'paint', BLACK, split=0)
        k.add(rbox((0.15, 0.22, 0.05), 0.018), 'plastic', BLACK, T(s * (W + 0.15), y + 0.04, z - 0.045) @ R('y', s * 8), split=0); k.add(rbox((0.125, 0.19, 0.008), 0), 'steel', (0.62, 0.66, 0.70), T(s * (W + 0.147), y + 0.04, z - 0.017) @ R('y', s * 8), split=0, dirt=0)

def tail(k, W, z, y, col):
    for s in (-1, 1):
        k.add(rbox((0.10, 0.19, 0.04), 0.01), 'plastic', BLACK, T(s * (W - 0.09), y, z + 0.012), split=0)
        k.add(rbox((0.075, 0.085, 0.02), 0.008), 'plastic', RED, T(s * (W - 0.09), y + 0.04, z + 0.035), split=0, dirt=0.4); k.add(rbox((0.075, 0.05, 0.02), 0.008), 'plastic', AMBER, T(s * (W - 0.09), y - 0.045, z + 0.035), split=0, dirt=0.4)
        k.add(tube(bend([(s * 0.62, 0.02, z - 0.02), (s * 0.62, 0.02, z + 0.10), (s * 0.62, 0.12, z + 0.10), (s * 0.62, 0.12, z - 0.02)], 0.05), 0.015, 7), 'paint', (0.5, 0.06, 0.04), split=0)
        k.add(rbox((0.32, 0.34, 0.016), 0.004), 'rubber', RUB, T(s * (W - 0.08), -0.18, z - 0.14), dirt=1.5)
    k.add(rbox((2 * W - 0.3, 0.12, 0.10), 0.012), 'steel', DARK, T(0, 0.10, z + 0.02)); k.add(rbox((0.1, 0.1, 0.16), 0.012), 'steel', IRON, T(0, 0.08, z + 0.1), split=0)
    k.add(rbox((0.32, 0.14, 0.008), 0), 'paint', (0.72, 0.72, 0.66), T(0.32, 0.12, z + 0.074), split=0)

def badges(k, W, z0, L):
    """The DOE seal and lettering on both flanks and the tailgate (the browser game's decals, same places)."""
    y0, y1, x = 0.12, 0.48, W + 0.012
    uv = [(0, 1), (1, 1), (1, 0), (0, 0)]
    k.add(quad((-x, y0, z0), (-x, y0, z0 + 1.5), (-x, y1, z0 + 1.5), (-x, y1, z0)), 'tex:badge', (1, 1, 1), uv=uv)
    k.add(quad((x, y0, z0 + 1.5), (x, y0, z0), (x, y1, z0), (x, y1, z0 + 1.5)), 'tex:badge', (1, 1, 1), uv=uv)
    k.add(quad((-0.45, 0.19, L), (0.45, 0.19, L), (0.45, 0.41, L), (-0.45, 0.41, L)), 'tex:badge', (1, 1, 1), uv=uv)

def jerry(k, x, y, z, ry=0):
    M = T(x, y, z) @ R('y', ry)
    k.add(rbox((0.33, 0.42, 0.15), 0.03), 'paint', OLIVE, M, split=0)
    for s in (-1, 1):
        for a in (45, -45): k.add(rbox((0.30, 0.02, 0.012), 0), 'paint', OLIVE, M @ T(0, -0.02, s * 0.075) @ R('z', a), split=0)
    for dx in (-0.09, 0.0, 0.09): k.add(rbox((0.022, 0.022, 0.13), 0.008), 'paint', OLIVE, M @ T(dx * 0.6, 0.245, 0), split=0)
    k.add(cyl(0.03, 0.05, 10), 'steel', IRON, M @ T(0.12, 0.23, 0), split=0)

def lightbar(k, y, z):
    k.add(rbox((0.92, 0.075, 0.075), 0.012), 'plastic', BLACK, T(0, y, z), split=0)
    for i in range(7): k.add(rbox((0.93, 0.006, 0.006), 0), 'plastic', BLACK, T(0, y - 0.03 + i * 0.01, z + 0.04), split=0)
    for s in (-1, 1): k.add(rbox((0.03, 0.09, 0.05), 0.006), 'steel', IRON, T(s * 0.46, y - 0.03, z + 0.01), split=0)
    k.node('hl_2', (0, y, z - 0.04)); k.add(rbox((0.84, 0.045, 0.012), 0), 'raw:lens', (1, 1, 1), None, 'hl_2', split=0)

def whip(k, x, y, z, top):
    k.node('whip')   # (its own node: the .50 cal mount measures the roof from the widest part, gun50.gd)
    k.add(cyl(0.035, 0.07, 10), 'rubber', RUB, T(x, y + 0.03, z), node='whip', split=0); k.add(cyl(0.018, 0.16, 8, r2=0.010), 'steel', IRON, T(x, y + 0.14, z), node='whip', split=0)
    k.add(tube([(x, y + 0.2, z), (x, (y + top) / 2, z + 0.01), (x, top, z + 0.05)], 0.0055, 5), 'steel', BLACK, node='whip', split=0, dirt=0)

def ltv():
    k = Kit(); k.node('main'); col = (0.17, 0.185, 0.21); W, L, wy = 1.0, 2.2, -0.21; zs = (-1.45, 1.45); F0 = 0.46
    running_gear(k, zs, 0.92, L)
    # flanks: front wing, door, rear quarter, each its own panel with a real gap over a dark inner skin
    fw = side_skin(-2.17, -0.70, 0.07, [(-0.70, 0.86), (-0.76, 0.80), (-0.95, 0.74), (-2.05, 0.70), (-2.17, 0.62)], (-1.45,), wy)
    dr = [(-0.685, 0.07), (-0.685, 0.875), (0.795, 0.875), (0.795, 0.30), (0.76, 0.07)]
    rq = side_skin(0.81, 2.17, 0.07, [(2.17, 0.79), (0.81, 0.79)], (1.45,), wy)
    for s in (-1, 1):
        for poly in (fw, dr, rq): k.add(plate(checked(poly), *sorted((s * 0.955, s * W)), 0.010), 'paint', col)
        k.add(rbox((0.012, 0.6, 1.6), 0.002), 'plastic', (0.03, 0.03, 0.03), T(s * 0.948, 0.42, 0.05), dirt=0)
        for zc in zs:
            # wheel well liner and a flared arch bolted on over the panel edge
            a = arc(0, 0, 0.56, 12, 168, 15); k.add(loft([[(s * x, wy + q[1], zc + q[0]) for x in (0.56, 0.96)] for q in a], two_sided=True), 'plastic', (0.05, 0.05, 0.05), dirt=1.2)
            fl = arc(0, 0, 0.555, 10, 170, 17); o2 = arc(0, 0, 0.62, 10, 170, 17); o3 = arc(0, 0, 0.60, 10, 170, 17)
            rows = [[(s * 0.99, wy + c[1], zc + c[0]), (s * 1.02, wy + c[1], zc + c[0]), (s * 1.12, wy + b[1], zc + b[0]), (s * 1.125, wy + b[1] - 0.012, zc + b[0]), (s * 1.10, wy + a_[1], zc + a_[0]), (s * 0.95, wy + a_[1], zc + a_[0])] for a_, b, c in zip(fl, o3, o2)]
            k.add(loft(rows, two_sided=True), 'plastic', DARK, dirt=1.2)
            for i in range(2, 15, 3): bolt(k, (s * 1.03, wy + o2[i][1] * 1.0, zc + o2[i][0]), 'x', 0.009)
        # door furniture: handle in its cup, hinges, stiffening swage, sill, rock slider step
        k.add(rbox((0.02, 0.075, 0.17), 0.008), 'plastic', BLACK, T(s * 1.002, 0.77, 0.62), split=0); k.add(rbox((0.022, 0.022, 0.13), 0.008), 'steel', STEEL, T(s * 1.018, 0.78, 0.62), split=0)
        for y in (0.66, 0.20): k.add(cyl(0.016, 0.10, 8), 'steel', IRON, T(s * 1.008, y, -0.69), split=0)
        for y in (0.585, 0.565): k.add(rbox((0.012, 0.012, 1.38), 0), 'paint', col, T(s * 1.003, y, 0.05))
        k.add(rbox((0.05, 0.035, 1.46), 0.015), 'rubber', RUB, T(s * 0.965, 0.885, 0.055), dirt=0.4)
        k.add(tube(bend([(s * 0.9, 0.02, -0.72), (s * 1.06, -0.02, -0.62), (s * 1.06, -0.02, 0.62), (s * 0.9, 0.02, 0.72)], 0.1), 0.032, 8), 'steel', DARK, dirt=1.4)
        k.add(rbox((0.13, 0.014, 1.15), 0), 'steel', IRON, T(s * 1.0, 0.012, 0), dirt=1.4)
        for z in (-0.4, 0, 0.4): k.add(rbox((0.4, 0.04, 0.04), 0.006), 'steel', BLACK, T(s * 0.8, 0.0, z), split=0)
        # rear quarter: tool lashing on one side, vent on the other, rub rail
        k.add(rbox((0.02, 0.03, 1.25), 0.008), 'steel', IRON, T(s * 1.005, 0.70, 1.49))
        for z in np.arange(0.95, 2.1, 0.2): bolt(k, (s * 1.016, 0.70, z), 'x', 0.008)
        for i in range(5): k.add(rbox((0.012, 0.014, 0.24), 0), 'plastic', (0.05, 0.05, 0.05), T(s * 1.002, 0.655 - i * 0.03, -1.02) @ R('x', 0), split=0)
    k.add(rbox((0.93, F0, 2.14), 0.01, (-0.93, F0 - 0.05, -0.8)), 'paint', DARK)
    # nose: grille panel, lamps, crowned bonnet with raised centre, louvres, latches, cowl
    k.add(plate([(-0.95, 0.31), (0.95, 0.31), (0.95, 0.63), (0.90, 0.70), (-0.90, 0.70), (-0.95, 0.63)], -2.19, -2.13, 0.012, holes=([(-0.46, 0.40), (0.46, 0.40), (0.46, 0.66), (-0.46, 0.66)],), axis='z'), 'paint', col)
    grille(k, 0.46, 0.40, 0.66, -2.19, col); lamp(k, 0, -0.70, 0.535, -2.20); lamp(k, 1, 0.70, 0.535, -2.20)
    xs = [-0.94, -0.90, -0.62, -0.56, -0.50, -0.25, 0, 0.25, 0.50, 0.56, 0.62, 0.90, 0.94]
    def hood_y(x, t): return 0.705 + 0.085 * t + 0.018 * (1 - (x / 0.94) ** 2) + (0.028 if abs(x) < 0.52 else 0) - (0.03 if abs(x) > 0.92 else 0)
    rows = [[(x, 0.66, -2.185) for x in xs], [(x, hood_y(x, 0) - 0.02, -2.18) for x in xs]] + [[(x, hood_y(x, t), -2.15 + 1.38 * t) for x in xs] for t in np.linspace(0, 1, 6)]
    k.add(loft(rows), 'paint', col, angle=32)
    for s in (-1, 1):
        for i in range(6): k.add(rbox((0.20, 0.016, 0.022), 0.006), 'paint', col, T(s * 0.26, hood_y(0.26, 0.55) + 0.006, -1.62 + i * 0.05) @ R('x', 24), split=0)
        k.add(rbox((0.03, 0.05, 0.09), 0.008), 'rubber', RUB, T(s * 0.80, hood_y(0.8, 0.12) + 0.012, -1.98), split=0); k.add(cyl(0.02, 0.03, 10), 'steel', STEEL, T(s * 0.72, hood_y(0.7, 0.9) + 0.01, -0.90), split=0)
    k.add(rbox((1.86, 0.05, 0.13), 0.015), 'plastic', BLACK, T(0, 0.80, -0.73))
    for i in range(14): k.add(rbox((0.07, 0.01, 0.09), 0), 'plastic', (0.04, 0.04, 0.04), T(-0.72 + i * 0.11, 0.828, -0.74), split=0)
    front(k, W, L, wy, col, 0.535, 0.46)
    # cage, roof, screen
    cage_tubes(k, W, col, -0.43, 0.85, 0.86, 1.79, 0); screen(k, W, -0.45, 0.85, 1.75, 0.29); side_mirror(k, W - 0.03, 1.02, -0.62)
    k.add(rbox((0.93, 1.845, 0.87), 0.012, (-0.93, 1.815, -0.45)), 'paint', col)
    for x in (-0.62, -0.38, 0.38, 0.62): k.add(rbox((0.05, 0.014, 1.18), 0), 'paint', col, T(x, 1.848, 0.21))
    k.add(rbox((0.90, 1.814, 0.84), 0.006, (-0.90, 1.795, -0.42)), 'canvas', DARK, dirt=0)
    for s in (-1, 1):
        for z in (-0.38, 0.8): bolt(k, (s * 0.87, 1.848, z), 'y')
        k.add(tube([(s * 0.9, 1.79, 0.84), (s * 0.92, 0.80, 2.08)], 0.034, 8), 'paint', col, split=0.3); k.add(tube(bend([(s * 0.89, 1.62, -0.2), (s * 0.85, 1.62, -0.18), (s * 0.85, 1.62, 0.02), (s * 0.89, 1.62, 0.04)], 0.03), 0.010, 6), 'plastic', BLACK, split=0)
        k.add(cyl(0.05, 0.02, 12, 'x'), 'steel', IRON, T(s * 0.93, 0.80, 2.07), split=0)
    lightbar(k, 1.922, -0.51); cabin(k, W, F0, 0.22, 0.86, col)
    # load bed: ribbed floor, bulkhead, tailgate, cases, cans, spare
    k.add(rbox((0.92, 0.80, 0.86), 0.01, (-0.92, F0, 0.82)), 'paint', DARK)
    for i in range(9): k.add(rbox((0.05, 0.014, 1.24), 0), 'steel', IRON, T(-0.8 + i * 0.2, F0 + 0.005, 1.5), split=0)
    for s in (-1, 1): k.add(rbox((s * 0.945 + 0.02, 0.80, 2.17), 0.01, (s * 0.945 - 0.02, F0 - 0.03, 0.84)), 'paint', col)
    k.add(rbox((0.93, 0.80, 2.205), 0.012, (-0.93, 0.15, 2.16)), 'paint', col)
    for s in (-1, 1):
        k.add(rbox((0.38, 0.22, 0.012), 0.006), 'paint', col, T(s * 0.62, 0.62, 2.207)); k.add(rbox((0.06, 0.05, 0.03), 0.008), 'steel', STEEL, T(s * 0.84, 0.76, 2.21), split=0)
        jerry(k, s * 0.72, F0 + 0.25, 1.98)
    k.add(rbox((0.86, 0.34, 0.72), 0.02), 'plastic', OLIVE, T(-0.12, F0 + 0.19, 1.36)); k.add(rbox((0.89, 0.05, 0.75), 0.02), 'plastic', OLIVE, T(-0.12, F0 + 0.36, 1.36))
    for x in (-0.38, -0.12, 0.14):
        k.add(rbox((0.05, 0.42, 0.79), 0.012), 'canvas', (0.36, 0.35, 0.28), T(x, F0 + 0.20, 1.36)) if x == -0.12 else k.add(rbox((0.06, 0.09, 0.02), 0.006), 'steel', STEEL, T(x, F0 + 0.34, 1.745), split=0)
    k.add(rbox((0.30, 0.22, 0.5), 0.05), 'canvas', (0.42, 0.38, 0.27), T(0.62, F0 + 0.12, 1.30)); k.add(rbox((0.30, 0.20, 0.44), 0.06), 'canvas', OLIVE, T(0.61, F0 + 0.31, 1.32) @ R('y', 6))
    k.add(tube(bend([(-0.2, 0.30, 2.2), (-0.2, 0.30, 2.31), (0.2, 0.30, 2.31), (0.2, 0.30, 2.2)], 0.05), 0.02, 7), 'steel', IRON, split=0); k.add(cyl(0.10, 0.10, 14, 'z'), 'steel', IRON, T(0, 0.82, 2.25), split=0)
    sp = Kit(); wheel(sp, 'w', -1)
    for V, F, cls, c, an, d, uv, _ in sp.nodes['w']['parts']: k.add((V, F), cls, c, T(0, 0.82, 2.37) @ R('y', 90), angle=an, dirt=0.5, split=0)
    tail(k, W, 2.21, 0.42, col); badges(k, W, -0.25, 2.222); whip(k, 0.85, 0.80, 1.10, 2.9)
    # pioneer tools strapped along the left bed side
    k.add(cyl(0.017, 0.95, 8, 'z'), 'canvas', (0.52, 0.38, 0.22), T(-1.035, 0.755, 1.55), split=0); k.add(rbox((0.02, 0.18, 0.24), 0.008), 'steel', IRON, T(-1.035, 0.74, 2.08), split=0)
    for z in (1.2, 1.85): k.add(rbox((0.05, 0.06, 0.03), 0.01), 'rubber', RUB, T(-1.03, 0.755, z), split=0)
    for i, (x, z) in enumerate(((-0.92, zs[0]), (0.92, zs[0]), (-0.92, zs[1]), (0.92, zs[1]))): add_wheel(k, i, x, wy, z)
    save(k, 'veh_ltv')

def checked(p):
    if not Polygon(p).is_valid: raise ValueError('outline crosses itself: %s' % p)
    return p

def add_wheel(k, i, x, y, z):
    s = 1 if x > 0 else -1; first = i < 2
    if first: k.node('wheel_%d' % i, (x, y, z)); wheel(k, 'wheel_%d' % i, s)
    else: k.share('wheel_%d' % i, 'wheel_%d' % (0 if s < 0 else 1), (x, y, z))

def pulse():
    k = Kit(); k.node('main'); col = (0.205, 0.225, 0.20); box = (0.19, 0.21, 0.19); W, L, wy = 1.1, 2.8, -0.21; zs = (-1.9, 1.9); F0 = 0.50
    running_gear(k, zs, 1.0, L)
    fw = side_skin(-2.79, -2.33, 0.07, [(-2.33, 1.10), (-2.45, 1.08), (-2.72, 1.00), (-2.79, 0.94)], (-1.9,), wy)
    dr = side_skin(-2.31, -0.80, 0.07, [(-0.80, 1.17), (-2.31, 1.17)], (-1.9,), wy)
    rq = side_skin(-0.785, 2.77, 0.07, [(2.77, 0.47), (-0.785, 0.47)], (1.9,), wy)
    for s in (-1, 1):
        for poly in (fw, dr, rq): k.add(plate(checked(poly), *sorted((s * 1.05, s * W)), 0.010), 'paint', col)
        k.add(rbox((0.012, 0.6, 1.0), 0.002), 'plastic', (0.03, 0.03, 0.03), T(s * 1.045, 0.75, -1.9), dirt=0)
        for zc in zs:
            a = arc(0, 0, 0.56, 12, 168, 15); k.add(loft([[(s * x, wy + q[1], zc + q[0]) for x in (0.62, 1.06)] for q in a], two_sided=True), 'plastic', (0.05, 0.05, 0.05), dirt=1.2)
            fl = arc(0, 0, 0.555, 10, 170, 17); o2 = arc(0, 0, 0.62, 10, 170, 17); o3 = arc(0, 0, 0.60, 10, 170, 17)
            rows = [[(s * 1.09, wy + c[1], zc + c[0]), (s * 1.12, wy + c[1], zc + c[0]), (s * 1.20, wy + b[1], zc + b[0]), (s * 1.205, wy + b[1] - 0.012, zc + b[0]), (s * 1.18, wy + a_[1], zc + a_[0]), (s * 1.05, wy + a_[1], zc + a_[0])] for a_, b, c in zip(fl, o3, o2)]
            k.add(loft(rows, two_sided=True), 'plastic', DARK, dirt=1.2)
        k.add(rbox((0.02, 0.075, 0.17), 0.008), 'plastic', BLACK, T(s * 1.102, 1.06, -0.98), split=0); k.add(rbox((0.022, 0.022, 0.13), 0.008), 'steel', STEEL, T(s * 1.118, 1.07, -0.98), split=0)
        for y in (1.0, 0.55): k.add(cyl(0.016, 0.10, 8), 'steel', IRON, T(s * 1.108, y, -2.32), split=0)
        for y in (0.88, 0.86): k.add(rbox((0.012, 0.012, 1.42), 0), 'paint', col, T(s * 1.103, y, -1.555))
        k.add(rbox((0.05, 0.035, 1.5), 0.015), 'rubber', RUB, T(s * 1.065, 1.182, -1.555), dirt=0.4)
        k.add(rbox((0.16, 0.03, 0.5), 0.008), 'steel', IRON, T(s * 1.08, 0.0, -1.0), dirt=1.4); k.add(rbox((0.03, 0.16, 0.05), 0.008), 'steel', BLACK, T(s * 1.04, 0.05, -1.0), split=0)
        k.add(rbox((0.05, 0.30, 0.62), 0.02), 'paint', col, T(s * 1.085, 0.27, -0.45))
    k.add(rbox((1.03, F0, 2.7), 0.01, (-1.03, F0 - 0.05, -2.4)), 'paint', DARK)
    k.add(plate([(-1.05, 0.31), (1.05, 0.31), (1.05, 0.98), (0.98, 1.06), (-0.98, 1.06), (-1.05, 0.98)], -2.82, -2.76, 0.012, holes=([(-0.52, 0.42), (0.52, 0.42), (0.52, 0.94), (-0.52, 0.94)],), axis='z'), 'paint', col)
    grille(k, 0.52, 0.42, 0.94, -2.82, col); lamp(k, 0, -0.80, 0.76, -2.83); lamp(k, 1, 0.80, 0.76, -2.83)
    xs = [-1.04, -0.98, -0.5, 0, 0.5, 0.98, 1.04]
    k.add(loft([[(x, 1.0, -2.815) for x in xs]] + [[(x, 1.055 + 0.05 * t + 0.02 * (1 - (x / 1.04) ** 2) - (0.03 if abs(x) > 1 else 0), -2.79 + 0.4 * t) for x in xs] for t in (0, 0.5, 1)]), 'paint', col, angle=32)
    k.add(rbox((2.04, 0.05, 0.12), 0.015), 'plastic', BLACK, T(0, 1.10, -2.42)); front(k, W, L, wy, col, 0.76, 0.52)
    cage_tubes(k, W, col, -2.13, -0.80, 1.19, 2.15, 0); screen(k, W, -2.15, 1.12, 2.12, 0.29); side_mirror(k, W - 0.03, 1.32, -2.32)
    k.add(rbox((1.03, 2.215, -0.76), 0.02, (-1.03, 2.18, -2.16)), 'paint', col); k.add(rbox((1.0, 2.178, -0.8), 0.006, (-1.0, 2.16, -2.12)), 'canvas', DARK, dirt=0)
    for x in (-0.7, -0.35, 0, 0.35, 0.7): k.add(rbox((0.05, 0.014, 1.2), 0), 'paint', col, T(x, 2.217, -1.46))
    lightbar(k, 2.29, -2.21); cabin(k, W, F0, -1.48, 1.10, col); whip(k, 0.95, 1.20, -0.55, 2.9)
    k.add(rbox((1.02, 2.15, -0.72), 0.01, (-1.02, F0, -0.77)), 'paint', col)
    # the equipment shelter: skinned box with corner posts, ribs, rear doors, side hatch, cooling unit, vents
    x0, y0, y1, z0, z1 = 1.0, 0.50, 1.77, -0.20, 2.70
    k.add(rbox((x0 - 0.015, y1 - 0.01, z1 - 0.015), 0.01, (-x0 + 0.015, y0, z0 + 0.015)), 'paint', box, split=0.2)
    for sx in (-1, 1):
        for z in (z0 + 0.03, z1 - 0.03): k.add(rbox((0.07, y1 - y0 + 0.02, 0.07), 0.012), 'steel', DARK, T(sx * (x0 - 0.03), (y0 + y1) / 2, z))
        for y in (y0 + 0.02, y1 - 0.02): k.add(rbox((0.07, 0.07, z1 - z0), 0.012), 'steel', DARK, T(sx * (x0 - 0.03), y, (z0 + z1) / 2))
        for z in np.linspace(z0 + 0.34, z1 - 0.34, 7):
            if sx < 0 or not 0.7 < z < 1.7: k.add(rbox((0.02, y1 - y0 - 0.1, 0.05), 0.008), 'paint', box, T(sx * (x0 - 0.008), (y0 + y1) / 2, z))
        for z in np.linspace(z0 + 0.1, z1 - 0.1, 12): bolt(k, (sx * (x0 + 0.006), y1 - 0.02, z), 'x', 0.008); bolt(k, (sx * (x0 + 0.006), y0 + 0.02, z), 'x', 0.008)
    k.add(rbox((0.03, 0.62, 0.86), 0.012), 'paint', box, T(1.0, 1.2, 1.2)); k.add(rbox((0.02, 0.48, 0.72), 0.01), 'plastic', BLACK, T(1.012, 1.2, 1.2))
    for i in range(12): k.add(rbox((0.03, 0.012, 0.68), 0), 'steel', IRON, T(1.02, 0.99 + i * 0.038, 1.2) @ R('z', 25), split=0)
    for sx in (-1, 1):
        k.add(rbox((0.93, 1.12, 0.03), 0.012), 'paint', box, T(sx * 0.475, 1.13, z1 + 0.004)); k.add(cyl(0.013, 1.1, 8), 'steel', STEEL, T(sx * 0.10, 1.13, z1 + 0.04), split=0); k.add(rbox((0.13, 0.022, 0.03), 0.006), 'steel', STEEL, T(sx * 0.16, 1.05, z1 + 0.05), split=0)
        for y in (0.7, 1.13, 1.55): k.add(cyl(0.014, 0.10, 8), 'steel', IRON, T(sx * 0.945, y, z1 + 0.02), split=0)
    k.add(rbox((0.9, 0.26, 0.6), 0.03), 'paint', box, T(0, 1.89, 2.2)); k.add(cyl(0.2, 0.03, 20), 'plastic', BLACK, T(0, 2.025, 2.2), split=0); k.add(ring(0.2, 0.01, 20, 6), 'steel', IRON, T(0, 2.04, 2.2), split=0)
    for a in range(0, 180, 30): k.add(rbox((0.39, 0.006, 0.008), 0), 'steel', IRON, T(0, 2.044, 2.2) @ R('y', a), split=0)
    for x in (-0.55, 0.55): k.add(tube(bend([(x, 1.76, 0.05), (x, 1.86, 0.05), (x, 1.86, 2.55), (x, 1.76, 2.55)], 0.06), 0.016, 7), 'steel', IRON, split=0)
    # mast with guys and conduit, and the 4 x 3 emitter array on its yoke
    k.add(cyl(0.17, 0.08, 16), 'steel', IRON, T(0, 1.80, 1.3), split=0); k.add(cyl(0.09, 1.2, 14), 'steel', STEEL, T(0, 2.4, 1.3), split=0.4); k.add(cyl(0.068, 1.2, 14), 'steel', STEEL, T(0, 3.45, 1.3), split=0.4); k.add(cyl(0.105, 0.09, 14), 'steel', IRON, T(0, 2.98, 1.3), split=0)
    for sx in (-1, 1): k.add(tube([(sx * 0.9, 1.77, 0.2), (0, 3.38, 1.28)], 0.028, 8), 'steel', IRON, split=0.5); k.add(tube(bend([(sx * 0.06, 1.8, 1.42), (sx * 0.10, 2.4, 1.44), (sx * 0.09, 3.2, 1.42), (sx * 0.2, 3.8, 1.38)], 0.3), 0.014, 6), 'rubber', RUB, split=0)
    A = T(0, 4.3, 1.3) @ R('y', 34.6)
    for x in (-0.62, 0.62): k.add(rbox((0.05, 1.62, 0.06), 0.008), 'steel', IRON, A @ T(x, 0, 0.09))
    for y in (-0.56, 0, 0.56): k.add(rbox((2.2, 0.05, 0.05), 0.008), 'steel', IRON, A @ T(0, y, 0.06))
    k.add(rbox((0.5, 0.32, 0.12), 0.02), 'paint', box, A @ T(0, 0, 0.16)); k.add(rbox((0.16, 0.5, 0.10), 0.02), 'steel', IRON, A @ T(0, -0.45, 0.14))
    for i in range(4):
        for j in range(3):
            M = A @ T(-0.84 + i * 0.56, -0.56 + j * 0.56, 0)
            k.add(rbox((0.53, 0.53, 0.05), 0.012), 'paint', (0.17, 0.20, 0.24), M, split=0); k.add(rbox((0.46, 0.46, 0.012), 0.004), 'steel', (0.13, 0.17, 0.23), M @ T(0, 0, -0.026), split=0, dirt=0)
            for a in range(4):
                for b in range(4): k.add(rbox((0.085, 0.085, 0.014), 0), 'steel', (0.42, 0.33, 0.16), M @ T(-0.165 + a * 0.11, -0.165 + b * 0.11, -0.036), split=0, dirt=0)
    tail(k, W, 2.79, 0.27, col); badges(k, W, 0.15, 2.822)
    for i, (x, z) in enumerate(((-1.0, zs[0]), (1.0, zs[0]), (-1.0, zs[1]), (1.0, zs[1]))): add_wheel(k, i, x, wy, z)
    save(k, 'veh_pulse')

def save(k, name):
    D = os.path.join(HERE, 'decals')
    k.write(os.path.join(OUT, name + '.glb'), ground=-0.62, images={'tex:badge': D + '/doe_side.png', 'tex:grime': D + '/screen_grime.png'}, mats={
        'tex:badge': {'alphaMode': 'BLEND'}, 'tex:grime': {'alphaMode': 'BLEND', 'doubleSided': True},
        'tex:glass': {'alphaMode': 'BLEND', 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [0.35, 0.46, 0.53, 0.16], 'metallicFactor': 0.0, 'roughnessFactor': 0.05}},
        'raw:lens': {'pbrMetallicRoughness': {'baseColorFactor': [0.72, 0.74, 0.74, 1], 'metallicFactor': 0.35, 'roughnessFactor': 0.12}}})

if __name__ == '__main__':
    for n in (sys.argv[1:] or ['ltv', 'pulse']): {'ltv': ltv, 'pulse': pulse}[n]()
