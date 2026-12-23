"""Models the Antarctic snowmobile (veh_sled.glb) with tools/meshkit.py, on the browser game's layout (veh.json): the
rider's seat, running boards, handlebar and ski pivots are where vehicle.gd's RIDER constants expect them.
Nodes: body (leans) with bar, tail and hl_0 on it; belt; ski_0, ski_1.   python3 godot/tools/build_sled.py"""
import os
from build_vehicles import *
ORANGE = (0.82, 0.30, 0.07); CREAM = (0.78, 0.76, 0.70); BY = -0.53   # BY: the body node's height; parts are given in the model's frame and shifted into the node's

def sled():
    k = Kit(); k.node('body', (0, BY, 0)); k.node('belt'); B = dict(node='body')
    a = lambda sh, cls, col, M=None, **kw: k.add(sh, cls, col, T(0, -BY, 0) @ (np.eye(4) if M is None else M), **{**B, **kw})
    # tunnel: folded sheet with rolled edges, running boards with cleats and edge bars, heat-exchanger ribs
    prof = [(-0.31, -0.34), (-0.31, -0.13), (-0.27, -0.10), (0.27, -0.10), (0.31, -0.13), (0.31, -0.34), (0.285, -0.34), (0.285, -0.145), (0.26, -0.125), (-0.26, -0.125), (-0.285, -0.145), (-0.285, -0.34)]
    a(plate(prof, -0.45, 1.56, 0.004, axis='z'), 'paint', DARK, split=0.3)
    for s in (-1, 1):
        a(rbox((0.24, 0.018, 1.16), 0.005), 'steel', IRON, T(s * 0.41, -0.215, 0.45)); a(tube([(s * 0.53, -0.20, -0.14), (s * 0.53, -0.20, 1.03)], 0.017, 7), 'steel', STEEL, split=0.3)
        for i in range(14): a(rbox((0.19, 0.012, 0.012), 0), 'steel', STEEL, T(s * 0.41, -0.201, -0.08 + i * 0.08), split=0)
        a(rbox((0.012, 0.06, 1.5), 0.004), 'paint', ORANGE, T(s * 0.314, -0.20, 0.75)); a(rbox((0.20, 0.16, 0.012), 0.004), 'plastic', BLACK, T(s * 0.41, -0.14, -0.14) @ R('x', -28))
        for z in np.arange(-0.2, 1.5, 0.21): bolt(k, (s * 0.322, -0.27 - BY, z), 'x', 0.008, STEEL, 'body')
        # rear grab hoop, side bag
        a(tube(bend([(s * 0.24, -0.10, 1.12), (s * 0.24, 0.10, 1.22), (s * 0.24, 0.10, 1.48), (s * 0.24, -0.10, 1.53)], 0.08), 0.013, 7), 'steel', BLACK, split=0)
    a(tube([(-0.24, 0.10, 1.47), (0.24, 0.10, 1.47)], 0.013, 7), 'steel', BLACK, split=0)
    a(rbox((0.40, 0.15, 0.30), 0.04), 'canvas', DARK, T(0, -0.02, 1.33)); a(rbox((0.42, 0.03, 0.32), 0.015), 'canvas', BLACK, T(0, 0.055, 1.33))
    for x in (-0.12, 0.12): a(rbox((0.03, 0.17, 0.33), 0.006), 'canvas', (0.36, 0.34, 0.26), T(x, -0.02, 1.33), split=0)
    # belly pan and one-piece cowl: cross-sections from nose to dash, with a raised hood spine
    def sec(z, w, y0, y1, crown, n=17):   # half-width, belt-line height, top height
        out = []
        for t in np.linspace(-1, 1, n):
            x = w * math.copysign(abs(math.sin(t * math.pi / 2)) ** 0.8, t); u = abs(math.cos(t * math.pi / 2)) ** 0.62
            out.append((x, y0 + (y1 - y0) * u + (crown if abs(t) < 0.3 else 0), z))
        return out
    S0 = [(-1.97, 0.08, -0.17, -0.13, 0), (-1.93, 0.24, -0.16, -0.075, 0), (-1.82, 0.35, -0.14, -0.005, 0), (-1.62, 0.42, -0.12, 0.075, 0.012), (-1.35, 0.465, -0.10, 0.135, 0.018), (-1.05, 0.485, -0.085, 0.185, 0.02), (-0.78, 0.475, -0.075, 0.225, 0.02), (-0.55, 0.43, -0.065, 0.245, 0.015), (-0.40, 0.37, -0.06, 0.235, 0), (-0.30, 0.31, -0.07, 0.17, 0)]
    a(loft([sec(*q) for q in S0]), 'paint', ORANGE, angle=38, split=0.3)
    pan = []
    for z, w, y0, *_ in S0:
        d = min(1.0, (z + 1.99) / 0.35); pan.append([(x, y, z) for x, y in ((w, y0), (w * 1.005, y0 - 0.03), (w * 0.96, y0 - 0.10 * d - 0.02), (w * 0.72, y0 - 0.19 * d - 0.02), (0, y0 - 0.21 * d - 0.02), (-w * 0.72, y0 - 0.19 * d - 0.02), (-w * 0.96, y0 - 0.10 * d - 0.02), (-w * 1.005, y0 - 0.03), (-w, y0))])
    a(loft(pan), 'plastic', BLACK, angle=40, split=0.3)
    for s in (-1, 1):   # cream flash, side louvres, hood latches, badge panel
        a(tube([(s * (q[1] + 0.004), q[2] - 0.012, q[0]) for q in S0[1:-1]], 0.012, 6), 'plastic', CREAM, split=0)
        for i in range(6): a(rbox((0.02, 0.016, 0.19), 0), 'plastic', (0.04, 0.04, 0.04), T(s * 0.447, 0.045 - i * 0.02 + (0 if i else 0), -1.30 + i * 0.012) @ R('z', s * 38), split=0)
        a(rbox((0.035, 0.03, 0.09), 0.01), 'rubber', RUB, T(s * 0.482, -0.095, -0.70), split=0)
        for i in range(5): a(rbox((0.10, 0.008, 0.02), 0), 'plastic', (0.04, 0.04, 0.04), T(s * 0.17, 0.205 + i * 0.008, -1.02 + i * 0.045) @ R('x', 20), split=0)
        y0, y1, x = -0.20, -0.06, 0.505
        a(rbox((0.012, 0.17, 0.64), 0.005), 'paint', ORANGE, T(s * 0.494, -0.13, -0.66))
        P = [(s * x, y0, -0.96), (s * x, y0, -0.36), (s * x, y1, -0.36), (s * x, y1, -0.96)]; P = P if s < 0 else [P[1], P[0], P[3], P[2]]
        a(quad(*P), 'tex:badge', (1, 1, 1), uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    # nose bumper hoop, lamp in a moulded pod
    a(tube(bend([(-0.36, -0.16, -1.68), (-0.30, -0.10, -1.98), (0.30, -0.10, -1.98), (0.36, -0.16, -1.68)], 0.14), 0.016, 8), 'steel', BLACK, split=0)
    a(rbox((0.30, 0.15, 0.14), 0.045), 'plastic', BLACK, T(0, 0.005, -1.80) @ R('x', -14), split=0); a(rbox((0.25, 0.105, 0.02), 0.012), 'steel', STEEL, T(0, 0.0, -1.875) @ R('x', -14), split=0, dirt=0)
    k.node('hl_0', (0, -BY, -1.89), 'body'); k.add(rbox((0.21, 0.08, 0.016), 0.012), 'raw:lens', (1, 1, 1), R('x', -14), 'hl_0', split=0)
    # dash, gauges, kill switch; raked wrap-round screen
    a(plate([(-0.44, 0.20), (-0.34, 0.27), (-0.20, 0.20), (-0.16, 0.05), (-0.30, 0.02)], -0.24, 0.24, 0.02), 'plastic', BLACK)
    for x in (-0.09, 0.09): a(cyl(0.045, 0.02, 16), 'steel', STEEL, T(x, 0.25, -0.265) @ R('x', 28), split=0, dirt=0); a(cyl(0.037, 0.022, 16), 'plastic', (0.03, 0.03, 0.03), T(x, 0.253, -0.265) @ R('x', 28), split=0, dirt=0); a(rbox((0.004, 0.024, 0.03), 0), 'plastic', (0.8, 0.25, 0.08), T(x + 0.008, 0.255, -0.27) @ R('x', 28) @ R('y', 35), split=0, dirt=0)
    a(cyl(0.014, 0.03, 10), 'plastic', RED, T(0.18, 0.225, -0.24) @ R('x', 28), split=0)
    W0 = [(x, 0.235 - 0.05 * (x / 0.33) ** 2, -0.60 + 0.16 * (x / 0.33) ** 2) for x in np.linspace(-0.33, 0.33, 9)]; W1 = [(x * 0.94, 0.53 - 0.03 * (x / 0.33) ** 2, -0.44 + 0.13 * (x / 0.33) ** 2) for x in np.linspace(-0.33, 0.33, 9)]
    for i in range(8):
        a(quad(W0[i], W0[i + 1], W1[i + 1], W1[i]), 'tex:glass', (1, 1, 1), uv=[(0, 1), (1, 1), (1, 0), (0, 0)])
    a(tube([W0[0]] + W1 + [W0[-1]], 0.007, 5), 'rubber', RUB, split=0, dirt=0); a(tube(W0, 0.010, 5), 'rubber', RUB, split=0, dirt=0)
    # steering post and bar with hooked ends, grips, levers and brake reservoir (turns about its centre)
    a(tube([(0, 0.12, -0.46), (0, 0.47, -0.20)], 0.022, 8), 'steel', IRON, split=0)
    k.node('bar', (0, 0.49 - BY, -0.19), 'body'); c = lambda sh, cls, col, M=None: k.add(sh, cls, col, M, 'bar', split=0, dirt=0)
    c(tube(bend([(-0.39, 0, 0.03), (-0.20, 0, 0.0), (-0.08, 0.02, 0.0), (0.08, 0.02, 0.0), (0.20, 0, 0.0), (0.39, 0, 0.03)], 0.08), 0.011, 8), 'steel', STEEL); c(rbox((0.13, 0.05, 0.06), 0.018), 'canvas', BLACK, T(0, 0.025, 0))
    for s in (-1, 1):
        c(tube([(s * 0.265, 0, 0.012), (s * 0.385, 0, 0.03)], 0.019, 10), 'rubber', RUB); c(cyl(0.024, 0.008, 12, 'x'), 'rubber', RUB, T(s * 0.39, 0, 0.03))
        c(rbox((0.05, 0.045, 0.05), 0.012), 'plastic', BLACK, T(s * 0.23, 0.005, 0.002)); c(tube(bend([(s * 0.23, 0, -0.03), (s * 0.27, -0.005, -0.055), (s * 0.375, -0.01, -0.045)], 0.03), 0.006, 6), 'steel', STEEL)
        c(plate([(-0.09, -0.05), (0.09, -0.06), (0.09, 0.05), (0.0, 0.075), (-0.09, 0.06)], -0.088, -0.074, 0.005, axis='z'), 'plastic', ORANGE, T(s * 0.32, 0, 0))
    # seat: two-step ribbed saddle with piping
    def seat_sec(z, w, h): return [(x * w, -0.09 + h * y, z) for x, y in ((-1.0, 0), (-1.02, 0.35), (-0.96, 0.75), (-0.72, 0.97), (0, 1.0), (0.72, 0.97), (0.96, 0.75), (1.02, 0.35), (1.0, 0))]
    zs = np.linspace(-0.05, 1.08, 24); rows = [seat_sec(-0.06, 0.12, 0.03)] + [seat_sec(z, 0.15 + 0.06 * min(1, (z + 0.05) / 0.35), 0.155 + 0.005 * math.sin(max(z, 0) * 26) + 0.05 * float(np.clip((z - 0.72) / 0.12, 0, 1))) for z in zs] + [seat_sec(1.10, 0.17, 0.06)]
    a(loft(rows), 'canvas', (0.13, 0.135, 0.14), angle=60, split=0)
    for s in (-1, 1): a(tube([(s * (0.155 + 0.06 * min(1, (z + 0.05) / 0.35)), -0.045, z) for z in zs[::2]], 0.007, 5), 'plastic', ORANGE, split=0)
    # tail: lamp, snow flap, whip flag, recoil handle, fuel cap
    k.node('tail', (0, -0.02 - BY, 1.565), 'body'); k.add(rbox((0.24, 0.05, 0.025), 0.01), 'plastic', RED, None, 'tail', split=0, dirt=0)
    a(rbox((0.52, 0.32, 0.016), 0.004), 'rubber', RUB, T(0, -0.33, 1.58) @ R('x', 6)); a(tube([(0.27, -0.08, 1.50), (0.275, 0.42, 1.55), (0.27, 0.92, 1.66)], 0.006, 5), 'plastic', CREAM, split=0)
    a(loft([[(0.272, 0.92 - 0.09 * j, 1.66 + 0.02 * j + i * 0.045) for i in range(6)] if j else [(0.272 + 0.012 * math.sin(i * 1.3), 0.92, 1.66 + i * 0.045) for i in range(6)] for j in range(3)], two_sided=True), 'canvas', (0.95, 0.42, 0.08), split=0, dirt=0)
    a(cyl(0.04, 0.03, 12), 'plastic', BLACK, T(0.0, 0.085, 0.0), split=0); a(rbox((0.07, 0.03, 0.02), 0.008), 'plastic', BLACK, T(0.3, 0.09, -0.36), split=0)
    a(cyl(0.05, 0.32, 12, 'x'), 'steel', (0.35, 0.28, 0.22), T(0.30, -0.27, -1.25), split=0)
    # suspension A-arms, springs (body side)
    for s in (-1, 1):
        for z in (-1.22, -0.90): a(tube([(s * 0.30, -0.24, z), (s * 0.49, -0.20, -1.05)], 0.013, 6), 'steel', IRON, split=0); a(tube([(s * 0.30, -0.13, z), (s * 0.49, -0.12, -1.05)], 0.012, 6), 'steel', IRON, split=0)
        a(cyl(0.03, 0.22, 10), 'steel', (0.55, 0.45, 0.10), T(s * 0.44, -0.10, -1.05) @ R('z', s * 28), split=0)
        for i in range(6): a(ring(0.038, 0.006, 12, 4), 'steel', ORANGE, T(s * (0.415 + i * 0.010), -0.155 + i * 0.02, -1.05) @ R('z', s * 28), split=0)
    # belt: lugged track round its slide rails and idlers, open sides
    zf, zb, yt, yb = -0.36, 1.40, -0.235, -0.50; r = (yt - yb) / 2; cy = (yt + yb) / 2
    path = [(z, yb) for z in np.linspace(zf, zb, 30)] + arc(zb, cy, r, -90, 90, 9)[1:-1] + [(z, yt) for z in np.linspace(zb, zf, 30)] + arc(zf, cy, r, 90, 270, 9)[1:-1]
    P = np.array(path); n = len(P); d = np.roll(P, -1, 0) - np.roll(P, 1, 0); d /= np.linalg.norm(d, axis=1)[:, None]; nm = np.stack([d[:, 1], -d[:, 0]], -1)
    outer = [[(x, p[1] + q[1] * 0.012, p[0] + q[0] * 0.012) for x in (-0.23, -0.08, 0.08, 0.23)] for p, q in zip(P, nm)]; inner = [[(x, p[1], p[0]) for x in (-0.23, 0.23)] for p in P]
    k.add(loft(outer, close=True, two_sided=True), 'rubber', RUB, node='belt', split=0, dirt=0); k.add(loft(inner, close=True, two_sided=True), 'rubber', RUB, node='belt', split=0, dirt=0)
    for i in range(0, n, 2):
        ang = math.degrees(math.atan2(nm[i][0], nm[i][1]))
        for x in (-0.15, 0.0, 0.15): k.add(rbox((0.13, 0.03, 0.014), 0), 'rubber', (0.11, 0.11, 0.11), T(x, P[i][1] + nm[i][1] * 0.026, P[i][0] + nm[i][0] * 0.026) @ R('x', ang) @ R('y', 8 if x else 0), 'belt', split=0, dirt=0)
    for s in (-1, 1):
        k.add(rbox((0.025, 0.045, 1.55), 0.008), 'plastic', DARK, T(s * 0.12, yb + 0.035, 0.52), 'belt')
        for z, rr in ((-0.20, 0.095), (0.20, 0.07), (0.62, 0.07), (1.02, 0.07), (1.38, 0.12)):
            y = cy if rr > 0.09 else yb + rr + 0.008
            k.add(cyl(rr, 0.03, 18, 'x', 0.006), 'rubber', RUB, T(s * 0.255, y, z), 'belt', split=0); k.add(cyl(rr * 0.72, 0.034, 14, 'x', 0.004), 'steel', STEEL, T(s * 0.255, y, z), 'belt', split=0); k.add(cyl(rr * 0.3, 0.04, 10, 'x', 0.004), 'steel', IRON, T(s * 0.256, y, z), 'belt', split=0)
        k.add(tube([(s * 0.2, yb + 0.05, 0.05), (s * 0.2, yt - 0.02, 0.40)], 0.013, 6), 'steel', IRON, node='belt', split=0); k.add(tube([(s * 0.2, yb + 0.05, 0.85), (s * 0.2, yt - 0.02, 1.15)], 0.013, 6), 'steel', IRON, node='belt', split=0)
    # skis: keeled plastic with upturned tips, handle loop, carbide runner, spindle and leg
    for i, s in enumerate((-1, 1)):
        nd = 'ski_%d' % i; k.node(nd, (s * 0.52, -0.50, -1.05)); e = lambda sh, cls, col, M=None, sp=0: k.add(sh, cls, col, M, nd, split=sp, dirt=0.2)
        zz = [-0.72, -0.68, -0.60, -0.50, -0.38, -0.2, 0.1, 0.4, 0.55, 0.57]; yy = [0.215, 0.20, 0.115, 0.045, 0.008, 0, 0, 0, 0.012, 0.016]; ww = [0.035, 0.055, 0.07, 0.075, 0.078, 0.078, 0.075, 0.07, 0.062, 0.05]
        rows = [[(-w, y + 0.018, z), (-w * 0.9, y + 0.014, z), (-w * 0.35, y + 0.012, z), (0, y + 0.026, z), (w * 0.35, y + 0.012, z), (w * 0.9, y + 0.014, z), (w, y + 0.018, z), (w, y - 0.002, z), (0.015, y - 0.004, z), (0, y - 0.018, z), (-0.015, y - 0.004, z), (-w, y - 0.002, z), (-w, y + 0.018, z)] for z, y, w in zip(zz, yy, ww)]
        e(loft(rows), 'plastic', ORANGE); e(tube([(0, -0.022, -0.36), (0, -0.026, 0.3)], 0.006, 5), 'steel', STEEL)
        e(tube(bend([(-0.045, 0.20, -0.70), (-0.045, 0.30, -0.66), (0.045, 0.30, -0.66), (0.045, 0.20, -0.70)], 0.04), 0.008, 6), 'steel', BLACK)
        for x in (-0.03, 0.03): e(plate([(-0.16, 0.015), (0.16, 0.015), (0.05, 0.10), (-0.05, 0.10)], x - 0.005, x + 0.005, 0.002), 'steel', IRON)
        e(cyl(0.012, 0.09, 8, 'x'), 'steel', STEEL, T(0, 0.075, 0)); e(rbox((0.045, 0.32, 0.055), 0.012), 'steel', IRON, T(0, 0.22, 0.0) @ R('x', 8))
    D = os.path.join(HERE, 'decals')
    k.write(os.path.join(OUT, 'veh_sled.glb'), ground=-0.54, dust=(0.80, 0.84, 0.88), dust_k=0.16, dust_h=0.35, ao_dist=0.4, images={'tex:badge': D + '/doe_side.png'}, mats={
        'tex:badge': {'alphaMode': 'BLEND'}, 'tex:glass': {'alphaMode': 'BLEND', 'doubleSided': True, 'pbrMetallicRoughness': {'baseColorFactor': [0.10, 0.13, 0.16, 0.35], 'metallicFactor': 0.0, 'roughnessFactor': 0.05}},
        'raw:lens': {'pbrMetallicRoughness': {'baseColorFactor': [0.72, 0.74, 0.74, 1], 'metallicFactor': 0.35, 'roughnessFactor': 0.12}}})

if __name__ == '__main__': sled()
