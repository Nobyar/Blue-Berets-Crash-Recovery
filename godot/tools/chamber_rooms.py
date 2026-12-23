"""The reptilian and nordic chambers (see build_chambers.py, which runs them)."""
from build_chambers import *
from build_chambers import Room, grid, face, vtube, spline, ball
# seen from a few metres at most and in one room at a time, but on phones: round things get no more sides than show
def ring(r, t, seg=24, sides=8, axis='y'): return mk.ring(r, t, max(8, min(seg, int(14 + r * 60))), 5 if t < .02 else 6, axis)
def cyl(r, h, seg=16, axis='y', b=None, r2=None): return mk.cyl(r, h, seg if seg == 6 else max(6, min(seg, int(8 + r * 80))), axis, 0 if r < .03 and b is None else b, r2)
def tube(pts, r, seg=8, closed=False, caps=True): return mk.tube(pts, r, 5 if r < .012 else min(seg, 10), closed, caps)

def wallseg(s, a, b, y0, y1, col, c, d=0.0, step=.2, u0=0.0, cls='wall'):
    a, b = np.array(a, float), np.array(b, float); L = np.linalg.norm(b - a); e = (b - a) / L; n = np.array((-e[1], e[0])); n = n if n @ (np.array((c[0], c[2])) - a) > 0 else -n; U, Y_ = np.meshgrid(np.linspace(0, L, max(2, int(L / step) + 1)), np.linspace(y0, y1, max(2, int((y1 - y0) / step) + 1))); q = a + U[..., None] * e + n * d
    s.skin(np.stack([q[..., 0], Y_, q[..., 1]], -1), np.stack([U + u0, -Y_], -1), cls, col, c); M = np.eye(4); x = np.cross((0, 1, 0), (n[0], 0, n[1])); M[:3, 0] = x; M[:3, 2] = (n[0], 0, n[1]); m = (a + b) / 2; M[:3, 3] = (m[0], 0, m[1]); return M, L   # frame at the wall's foot, middle: x along, y up, z into the room

# ------------------------------------------------------------------ reptilian: a riveted drive hall, the warp drive broken at its end
def reptilian():
    s = Room('reptilian', 1.5); r = s.r; W, D, H, CH = 2.8, 6.4, 3.2, .9; IRON = (.40, .42, .44); STEEL = (.60, .62, .64); DARK = (.17, .18, .19); RUST = (.42, .27, .18); BRASS = (.66, .50, .28); RED = (.46, .13, .08); ctr = (0, 1.5, 3.2)
    a = lambda sh, cls, col=(1, 1, 1), M=None, split=.8, **k: s.add(sh, cls, col, M, split=split, **k); b = lambda size, cls, col, M, bv=.008, split=.8: a(rbox(size, bv), cls, col, M, split)
    rivet = lathe([(.017, 0), (.011, .009), (.0, .010)], 5, 'z'); bolt = lathe([(.026, 0), (.024, .017), (0, .019)], 6, 'z')
    out = [(-W + CH, 0), (W - CH, 0), (W, CH), (W, D - CH), (W - CH, D), (-W + CH, D), (-W, D - CH), (-W, CH)]
    s.flat(out, 0, 'floor', (.42, .43, .45), True, .2); s.flat(out, H, 'wall', DARK, False, .25); u0 = 0
    for i in range(1, 8): M, L = wallseg(s, out[i], out[(i + 1) % 8], 0, H, IRON, ctr, u0=u0); u0 += L
    # skirting, a mid rail and a cornice round everything but the front
    for i in range(1, 8):
        A, B = np.array(out[i], float), np.array(out[(i + 1) % 8], float); M, L = frame(A, B, ctr)
        b((L, .20, .06), 'paint', DARK, M @ T(0, .10, .03), .012); b((L, .05, .10), 'steel', IRON, M @ T(0, .22, .05), .010); b((L, .14, .08), 'steel', IRON, M @ T(0, H - .07, .04), .012)
        if i in (1, 3, 5, 7):   # the slanted corners: a stiffened plate with a stencilled hatch
            b((L * .72, 1.5, .035), 'paint', IRON, M @ T(0, 1.55, .018), .010); b((L * .50, .75, .03), 'paint', DARK, M @ T(0, 1.65, .045), .010)
            for q in (-1, 1):
                for y in np.linspace(.88, 2.22, 8): a(rivet, 'steel', STEEL, M @ T(q * L * .33, y, .035), 0)
                a(bolt, 'steel', STEEL, M @ T(q * L * .20, 1.35, .06), 0); a(bolt, 'steel', STEEL, M @ T(q * L * .20, 1.95, .06), 0)
            for j in range(3): b((L * .34, .05, .008), 'paint', (.72, .33, .08), M @ T(0, 1.50 + j * .12, .062) @ R('z', 0), .002, 0)
    # ribs up the walls and beams over the ceiling, every 1.3 m
    zs = [1.2, 2.5, 3.8, 5.1]
    for z in zs:
        for q in (-1, 1):
            M, _ = frame(np.array((q * W, z - .5)), np.array((q * W, z + .5)), ctr)
            b((.035, H, .20), 'paint', IRON, M @ T(0, H / 2, .10), .006); b((.20, H, .03), 'paint', IRON, M @ T(0, H / 2, .205), .010); b((.20, .30, .30), 'paint', DARK, M @ T(0, .15, .14), .02)
            for e in (-1, 1): a(plate([(0, 0), (.42, 0), (0, .42)], -.012, .012, .004, axis='x'), 'paint', IRON, M @ T(e * .05, H - .16, .19) @ S(1, -1, 1), 0); [a(rivet, 'steel', STEEL, M @ T(e * .072, y, .219), 0) for y in np.arange(.45, 2.95, .24)]
        b((W * 2 - .40, .03, .20), 'paint', IRON, T(0, H - .24, z), .010); b((W * 2 - .40, .26, .03), 'paint', IRON, T(0, H - .12, z), .006)
        for x in np.arange(-2.0, 2.1, .5): a(cyl(.075, .036, 18, 'z'), 'plastic', (.05, .05, .055), T(x, H - .12, z), 0); [a(lathe([(.074, 0), (.088, .014), (.092, 0)], 16, 'z'), 'steel', IRON, T(x, H - .12, z) @ S(1, 1, q) @ T(0, 0, .015), 0) for q in (-1, 1)]
    # hard white strip lights in cages along both ceiling edges, the ship's amber band at the waist
    for q in (-1, 1):
        for z0, z1 in zip([.55] + zs, zs + [5.9]):
            L = z1 - z0 - .34; zm = (z0 + z1) / 2; x = q * (W - .62)
            if q < 0 and z0 == 3.8: b((.16, .05, L), 'paint', DARK, T(x, H - .22, zm) @ R('x', 9), .01); a(tube([(x, H - .27, zm - L / 2 + .06), (x, H - .16, zm + L / 2 - .06)], .018, 8), 'plastic', (.5, .5, .5), split=0); continue   # this one died in the crash
            b((.16, .05, L), 'paint', DARK, T(x, H - .13, zm), .01); a(tube([(x, H - .175, zm - L / 2 + .05), (x, H - .175, zm + L / 2 - .05)], .020, 8), 'raw:glow_a', split=0); s.lamp(0, [(x, H - .19, zm + d * L) for d in (-.35, 0, .35)], 1.75, .04, (0, -1, 0))
            for zc in np.linspace(zm - L / 2 + .06, zm + L / 2 - .06, 7): a(tube([(x - .065, H - .15, zc), (x - .05, H - .215, zc), (x + .05, H - .215, zc), (x + .065, H - .15, zc)], .005, 5), 'steel', STEEL, split=0)
        for z0, z1 in zip(zs, zs[1:]): b((.012, .035, z1 - z0 - .24), 'raw:glow_c', (1, 1, 1), T(q * (W - .012), 1.05, (z0 + z1) / 2), 0, 0); b((.035, .11, z1 - z0 - .22), 'paint', DARK, T(q * (W - .004), 1.05, (z0 + z1) / 2), .006)
        for k, (rr, col) in enumerate(((.065, IRON), (.045, BRASS), (.055, RUST))):   # conduits with flanges and brackets
            x, y = q * (W - .30 + .02 * k), H - .50 - k * .16; a(tube([(x, y, .85), (x, y, D - .95)], rr, 14), 'steel', col, split=.6)
            for z in np.arange(1.85, 5.2, 1.3): a(cyl(rr + .022, .05, 18, 'z', b=.006), 'steel', col, T(x, y, z), 0); [a(cyl(.008, .07, 6, 'z', b=0), 'steel', STEEL, T(x, y, z) @ R('z', w) @ T(rr + .010, 0, 0), 0) for w in range(30, 360, 90)]
            for z in zs: b((.10, .03, .07), 'steel', DARK, T(q * (W - .24), y - rr - .015, z + .12), .004, 0)
    # what stands in the bays between the ribs
    def bay(q, z): return frame(np.array((q * W, z - .5)), np.array((q * W, z + .5)), ctr)[0]
    M = bay(-1, 1.85)   # capacitor bank
    b((1.0, .10, .28), 'paint', DARK, M @ T(0, .30, .16), .012); b((1.0, .08, .26), 'paint', DARK, M @ T(0, 1.55, .15), .012)
    for j in range(4):
        Q = M @ T(-.36 + j * .24, 0, .16); a(cyl(.095, 1.08, 20, 'y', b=.02), 'steel', STEEL, Q @ T(0, .92, 0), .5); [a(ring(.098, .009, 24, 6), 'steel', BRASS, Q @ T(0, y, 0), 0) for y in (.48, .62, 1.22, 1.36)]; a(cyl(.035, .07, 14), 'steel', BRASS, Q @ T(0, 1.63, 0), 0); a(tube(bend([(0, 1.66, 0), (0, 1.86, 0), (0, 1.86, -.12), (0, 2.1, -.12)], .06), .016, 8), 'rubber', DARK, Q, 0); b((.05, .10, .01), 'raw:glow_c' if j != 2 else 'plastic', (.2, .05, .03), Q @ T(0, .92, .095), 0, 0)
    M = bay(-1, 3.15)   # control desk: sloped, with screens and rows of keys
    a(plate([(0, .72), (.30, .72), (.30, .86), (.05, 1.20), (0, 1.20)], -.50, .50, .012, axis='x'), 'paint', IRON, M); b((.98, .62, .22), 'paint', DARK, M @ T(0, .41, .11), .012); [b((.40, .46, .012), 'paint', IRON, M @ T(q * .24, .42, .225), .004) for q in (-1, 1)]; [b((.10, .015, .02), 'steel', STEEL, M @ T(q * .10, .58, .24), .004, 0) for q in (-1, 1)]
    Q = M @ T(0, 1.03, .175) @ R('x', -36.3)
    for j in range(3): b((.26, .19, .014), 'plastic', (.04, .04, .045), Q @ T(-.32 + j * .32, .06, .004), .006, 0); [b((r.uniform(.03, .20), .008, .003), 'raw:glow_c', (1, 1, 1), Q @ T(-.32 + j * .32 + r.uniform(-.015, .015), .13 - k_ * .022, .0125), 0, 0) for k_ in range(7)]
    for j in range(3):
        for i in range(16): b((.040, .026, .016), 'plastic', (.30, .30, .29) if r.random() > .12 else RED, Q @ T(-.42 + i * .056, -.08 - j * .040, .006), .005, 0)
    b((.98, .62, .05), 'paint', DARK, M @ T(0, 1.62, .04), .012); b((.86, .50, .012), 'plastic', (.035, .035, .04), M @ T(0, 1.62, .068), .004)
    t = np.linspace(-.38, .38, 60); a(tube(np.column_stack([t, 1.60 + .09 * np.sin(t * 28) * np.exp(-(t * 3.2) ** 2) + .012 * np.sin(t * 90), np.full(60, .078)]), .0045, 5), 'raw:glow_c', (1, 1, 1), M, 0); [b((r.uniform(.04, .16), .008, .003), 'raw:glow_c', (1, 1, 1), M @ T(-.30 + .01 * j, 1.82 - j * .026, .076), 0, 0) for j in range(4)]; [b((.76, .002, .002), 'raw:glow_c', (1, 1, 1), M @ T(0, y, .0755), 0, 0) for y in (1.44, 1.52, 1.68)]
    M = bay(-1, 4.45)   # valves and gauges
    for j, x in enumerate((-.34, -.12, .12, .34)):
        rr = (.05, .035, .06, .035)[j]; a(tube(bend([(x, .24, .12), (x, 1.9, .12), (x, 2.05, .12), (x, 2.35, .28)], .10), rr, 14), 'steel', (IRON, BRASS, RUST, STEEL)[j], M, .4); [a(cyl(rr + .02, .045, 16, 'y', b=.006), 'steel', (IRON, BRASS, RUST, STEEL)[j], M @ T(x, y, .12), 0) for y in (.50, 1.15, 1.80)]
        if j in (0, 2): Q = M @ T(x, 1.32 - .3 * (j == 2), .12); a(cyl(.045, .16, 14, 'z'), 'steel', BRASS, Q @ T(0, 0, .06), 0); a(ring(.10, .012, 28, 8, 'z'), 'steel', RED, Q @ T(0, 0, .15), 0); [a(tube([(-.10, 0, .15), (.10, 0, .15)], .008, 6), 'steel', RED, Q @ R('z', 60 * w), 0) for w in range(3)]
        else: Q = M @ T(x, 1.50, .17); a(lathe([(.0, 0), (.062, 0), (.066, .035), (.058, .04), (.055, .034), (0, .034)], 24, 'z'), 'steel', BRASS, Q, 0); a(cyl(.054, .004, 24, 'z', b=0), 'paint', (.80, .78, .70), Q @ T(0, 0, .034), 0); a(tube([(0, 0, .040), (.028, .030, .040)], .0025, 5), 'plastic', DARK, Q, 0)
    M = bay(1, 1.85)   # racked pole arms and blades, held in clamps
    b((.92, .06, .10), 'paint', DARK, M @ T(0, .72, .05), .01); b((.92, .06, .10), 'paint', DARK, M @ T(0, 1.72, .05), .01)
    for j in range(5):
        x = -.36 + j * .18; a(tube([(x, .32, .13), (x, 2.0, .13)], .016, 10), 'steel', (.24, .22, .21), M, 0); [a(ring(.022, .006, 12, 6), 'steel', BRASS, M @ T(x, y, .13), 0) for y in (.42, .95, 1.0, 1.5)]; bl = [(-.018, 0), (.030, .03), (.052, .16), (.030, .32), (-.005, .46), (.006, .30), (-.012, .16)] if j % 2 else [(-.03, 0), (.03, 0), (.045, .12), (.015, .20), (.0, .42), (-.015, .20), (-.045, .12)]; a(plate(bl, .124, .136, .004, axis='z'), 'steel', STEEL, M @ T(x, 1.98, 0), 0); [b((.05, .05, .07), 'paint', IRON, M @ T(x, y, .12), .008, 0) for y in (.72, 1.72)]
    M = bay(1, 3.15)   # power cells in a honeycomb rack
    b((1.0, 1.42, .06), 'paint', DARK, M @ T(0, 1.02, .03), .01)
    for j in range(5):
        for i in range(4 - j % 2):
            x = -.345 + i * .23 + .115 * (j % 2); y = .52 + j * .25; Q = M @ T(x, y, .06); a(lathe([(.125, 0), (.125, .13), (.108, .15), (.098, .15), (.092, .13), (.092, .06), (0, .06)], 6, 'z'), 'steel', IRON, Q, 0, angle=20)
            if r.random() < .84: a(cyl(.074, .09, 24, 'z', b=.012), 'steel', STEEL, Q @ T(0, 0, .10), 0); a(ring(.045, .008, 24, 6, 'z'), 'raw:glow_c' if r.random() < .6 else 'plastic', (.15, .05, .03), Q @ T(0, 0, .147), 0); b((.012, .06, .02), 'steel', BRASS, Q @ T(0, 0, .15), .003, 0)
    M = bay(1, 4.45)   # breaker cabinet hanging open, its loom spilled
    b((.84, 1.35, .20), 'paint', IRON, M @ T(0, 1.12, .10), .014); b((.74, 1.22, .02), 'plastic', (.05, .05, .05), M @ T(0, 1.12, .198), .004); b((.82, 1.33, .03), 'paint', IRON, M @ T(-.42, 1.12, .20) @ R('y', -68) @ T(.41, 0, .01), .010)
    for j in range(4):
        for i in range(6): b((.075, .13, .06), 'plastic', (.22, .22, .22) if r.random() > .2 else RED, M @ T(-.27 + i * .108, 1.52 - j * .20, .23), .008, 0); b((.03, .045, .03), 'plastic', (.60, .58, .52), M @ T(-.27 + i * .108, 1.53 - j * .20 + r.choice((-.025, .02)), .27), .005, 0)
    for j in range(9): x = r.uniform(-.28, .28); L = r.uniform(.3, .55); e = r.uniform(-.18, .18); a(vtube(spline([(x, .66, .22), (x, .56, .34), (x + e, .62 - L, .34 + r.uniform(0, .1)), (x + e * 1.8, .05, .40 + r.uniform(0, .12))], 14), r.choice((.008, .011, .014)), 6), 'rubber', [RED, DARK, (.60, .45, .12), DARK][j % 4], M, 0)
    # deck: a raised walkway of tread plate down the middle and a dim gutter light under its lips
    for z0, z1 in ((.06, 1.55), (1.57, 3.06)):
        b((1.50, .022, z1 - z0), 'steel', IRON, T(0, .012, (z0 + z1) / 2), .008, .2); [a(xf(rivet, R('x', -90)), 'steel', STEEL, T(q * .70, .022, z), 0) for q in (-1, 1) for z in np.linspace(z0 + .08, z1 - .08, 6)]
        for i in range(9): [b((.055, .006, .012), 'steel', STEEL, T(-.56 + i * .14, .025, z) @ R('y', 45 if (i + k_) % 2 else -45), 0, 0) for k_, z in enumerate(np.arange(z0 + .10, z1 - .06, .14))]
    # the warp drive: cradle, pylons, a segmented field ring torn open, and the core in its cage
    dz, rr, ry = D - 1.35, 1.05, 1.50; C = T(0, 0, dz)
    b((3.0, .22, 1.5), 'paint', DARK, C @ T(0, .11, 0), .03, .35); b((2.7, .10, 1.34), 'paint', IRON, C @ T(0, .27, 0), .02, .35); b((2.2, .03, 1.0), 'steel', IRON, C @ T(0, .335, 0), .008, .35)
    for q in (-1, 1):   # hazard edge, bolts, feed hoses
        for i in range(20): a(plate([(0, 0), (.075, 0), (.135, .10), (.06, .10)], 0, .006, .001, axis='z'), 'paint', (.72, .42, .06) if i % 2 == 0 else (.05, .05, .05), C @ T(-1.42 + i * .1425, .06, q * .752) @ S(1, 1, q), 0)
        for z in (-.55, .55): a(xf(bolt, R('x', -90)), 'steel', STEEL, C @ T(q * 1.22, .32, z) @ S(1.6), 0)
        Py = C @ T(q * (rr + .32), 0, 0); a(plate([(-.30, .30), (.30, .30), (.22, .9), (.16, ry + .32), (-.16, ry + .32), (-.22, .9)], -.13, .13, .02, axis='x'), 'paint', IRON, Py, .25); a(plate([(-.17, .5), (.17, .5), (.10, 1.4), (-.10, 1.4)], -.145, .145, .01, axis='x'), 'paint', DARK, Py, .3); [a(rivet, 'steel', STEEL, Py @ T(-q * 0 + sx * .146, y, z) @ R('y', 90 * sx), 0) for sx in (-1, 1) for y in (.42, .8, 1.2, 1.6) for z in (-.15, .15)]
        a(cyl(.11, .34, 24, 'x'), 'steel', STEEL, C @ T(q * (rr + .20), ry, 0), 0); a(cyl(.15, .06, 6, 'x', b=.008), 'steel', BRASS, C @ T(q * (rr + .28), ry, 0), 0, angle=20)
        for j in range(3): a(vtube(spline([(q * 1.30, .34, -.25 + j * .22), (q * 1.52, .46, -.25 + j * .22), (q * 1.72, .20, -.20 + j * .2), (q * 1.95, .05, -.1 + j * .16), (q * 2.35, .06, .15 + j * .1)], 20), .034, 10), 'rubber', DARK, C, 0); a(cyl(.045, .05, 14, 'y'), 'steel', BRASS, C @ T(q * 1.30, .34, -.25 + j * .22), 0)
    def segment(M, bent=False):   # one 20 degree block of the ring, centred on the origin, radial = +x
        w = 18.6; o = arc_(rr + .16, -w / 2, w / 2, 5); i = arc_(rr - .13, w / 2, -w / 2, 5); a(plate([(x - rr, y) for x, y in o + i], -.21, .21, .016, axis='z'), 'steel', IRON, M, 0); o = arc_(rr + .19, -w * .30, w * .30, 4); i = arc_(rr + .10, w * .30, -w * .30, 4); a(plate([(x - rr, y) for x, y in o + i], -.17, .17, .010, axis='z'), 'paint', DARK, M, 0)
        for z in (-.12, 0, .12): a(vtube([(-.145, .125 * k, z) for k in (-1, 0, 1)], .020, 8), 'raw:glow_b' if not bent else 'steel', RUST, M, 0)
        for q in (-1, 1): [a(rivet, 'steel', STEEL, M @ T(x, y, q * .21) @ R('y', 0 if q > 0 else 180), 0) for x in (-.07, .10) for y in (-.11, .11)]; a(cyl(.05, .02, 16, 'z'), 'steel', BRASS, M @ T(.01, 0, q * .215), 0)
    for i in range(18):
        if 3 <= i <= 5: continue
        an = 20 * i; segment(C @ T(rr * cos(rad(an)), ry + rr * sin(rad(an)), 0) @ R('z', an + (12 if i in (2, 6) else 0)))
        if i not in (2,): p = an + 10; a(cyl(.035, .36, 12, 'z'), 'steel', BRASS, C @ T((rr + .02) * cos(rad(p)), ry + (rr + .02) * sin(rad(p)), 0), 0)
    for i in (2.55, 5.45):   # torn cables at the wound
        an = rad(20 * i); p = np.array((rr * cos(an), ry + rr * sin(an), 0)); s_ = 1 if i < 4 else -1
        for j in range(6): e = r.uniform(-.12, .12, 3); a(vtube(spline([p + (0, 0, e[2]), p + (-s_ * .08 + e[0] * .5, .06, e[2]), p + (-s_ * .20 + e[0], -.06 + e[1], e[2] * 1.4), p + (-s_ * .24 + e[0], -.26 + e[1], e[2] * 1.6)], 12), r.choice((.007, .012)), 6), 'rubber', [DARK, RUST, RED][j % 3], C, 0)
    segment(T(1.3, .15, dz - 1.0) @ R('y', 46) @ R('x', 80) @ R('z', 17), True); segment(T(1.7, .17, dz - .4) @ R('y', 120) @ R('z', 80) @ R('x', 8), True)
    b((1.2, .035, .8), 'paint', IRON, T(-1.5, .45, dz - .9) @ R('y', 23) @ R('x', 28) @ R('z', 63), .008, .2); [a(rivet, 'steel', STEEL, T(-1.5, .45, dz - .9) @ R('y', 23) @ R('x', 28) @ R('z', 63) @ T(x, -.02, z) @ R('x', 90), 0) for x in np.linspace(-.54, .54, 7) for z in (-.34, .34)]
    # the core
    K = C @ T(0, ry, 0); a(ball(.25, seg=36, n=18), 'raw:glow_b', M=K, split=0); a(ring(.40, .035, 56, 10, 'z'), 'steel', STEEL, K, 0); a(ring(.40, .028, 56, 10, 'y'), 'steel', IRON, K, 0); a(ring(.40, .028, 56, 10, 'x'), 'steel', IRON, K @ R('y', 0), 0)
    for j in range(10):   # what is left of its shell
        q, p = r.uniform(0, 360), r.uniform(-55, 55); n = 6; u = np.linspace(-1, 1, n); w, h = r.uniform(10, 20), r.uniform(9, 18); g = lambda R_: np.stack([np.stack([R_ * np.cos(np.radians(v * h)) * np.cos(np.radians(u * w * (1 - .25 * abs(v)))), R_ * np.sin(np.radians(v * h)) * np.ones(n), R_ * np.cos(np.radians(v * h)) * np.sin(np.radians(u * w * (1 - .25 * abs(v))))], -1) for v in np.linspace(-1, 1, 5)]); Q = K @ R('y', q) @ R('z', p); a(face(grid(g(.335)), (9, 0, 0)), 'steel', RUST, Q, 0); a(face(grid(g(.32)), (0, 0, 0)), 'steel', DARK, Q, 0)
    for k_ in range(5): an = 72 * k_ + 23; Q = K @ R('z', an); a(tube([(.42, 0, 0), (rr - .13, 0, 0)], .028, 10), 'steel', IRON, Q, 0); a(cyl(.05, .08, 14, 'x'), 'steel', BRASS, Q @ T(.47, 0, 0), 0); a(cyl(.05, .08, 14, 'x'), 'steel', BRASS, Q @ T(rr - .17, 0, 0), 0)
    s.lamp(1, [(K @ (x * .30, y * .30, z * .30, 1))[:3] for x, y, z in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, -1), (0, 0, 1))], 5.2, .16)
    for z in (1.5, 2.8, 4.1): s.lamp(0, [(q * (W - .1), 1.05, z) for q in (-1, 1)], .10, .06)
    s.write(.16)
def frame(A, B, c):
    L = np.linalg.norm(B - A); e = (B - A) / L; n = np.array((-e[1], e[0])); n = n if n @ (np.array((c[0], c[2])) - A) > 0 else -n; M = np.eye(4); M[:3, 0] = np.cross((0, 1, 0), (n[0], 0, n[1])); M[:3, 2] = (n[0], 0, n[1]); m = (A + B) / 2; M[:3, 3] = (m[0], 0, m[1]); return M, L
def arc_(R_, a0, a1, n): return [(R_ * cos(rad(t)), R_ * sin(rad(t))) for t in np.linspace(a0, a1, n)]

# ------------------------------------------------------------------ nordic: a quiet vaulted room of porcelain and gold, and the egg behind it
def nordic():
    s = Room('nordic', .21); r = s.r; W, D, H, CH = 2.2, 3.8, 2.7, .9; RX, RY, RZ, CY, CZ = 1.35, 1.55, 1.9, 1.0, .75; PEARL = (.93, .915, .88); GOLD = (.88, .66, .30); STONE = (.62, .58, .53); ctr = (0, 1.3, 1.9)
    a = lambda sh, cls, col=(1, 1, 1), M=None, split=.8, **k: s.add(sh, cls, col, M, split=split, **k)
    out = [(-W + CH, 0), (W - CH, 0), (W, CH), (W, D - CH), (W - CH, D), (-W + CH, D), (-W, D - CH), (-W, CH)]; s.flat(out, 0, 'floor', STONE, True, .16)
    # ceiling: a shallow vault rising to the middle, with ribs from every column
    C0 = np.array((0, D / 2)); per = []
    for i in range(8):
        A, B = np.array(out[i]), np.array(out[(i + 1) % 8]); per += [A + (B - A) * t for t in np.arange(8) / 8]
    per = np.array(per + [per[0]]); rr = np.linspace(1, 0, 14); P = np.stack([C0[0] + rr[:, None] * per[None, :, 0], np.repeat((H - .20 + .17 * np.sin((1 - rr) * math.pi / 2))[:, None], len(per), 1), C0[1] + rr[:, None] * (per[None, :, 1] - C0[1])], -1); s.skin(P, P[..., [0, 2]], 'wall', PEARL, (0, 0, D / 2), 60)
    hv = lambda t: H - .20 + .17 * sin(t * math.pi / 2)   # t = 0 at the wall, 1 in the middle
    for i, p in enumerate(out):
        p = np.array(p); q = [(p[0] + (C0[0] - p[0]) * t, hv(t) - .015, p[1] + (C0[1] - p[1]) * t) for t in np.linspace(.04, .78, 18)]; a(vtube(q, np.linspace(.045, .026, 18), 10), 'plastic', PEARL, split=0); a(vtube([(x, y - .045 + .018 * k / 17, z) for k, (x, y, z) in enumerate(q)], .010, 6), 'steel', GOLD, split=0)
    s.add(ring(.40, .035, 64, 10), 'steel', GOLD, T(0, H - .055, D / 2), split=0); s.add(ring(.30, .012, 64, 8), 'steel', GOLD, T(0, H - .06, D / 2), split=0)
    n = 16; t = np.arange(n) * TAU / n; star = [((.26 if j % 2 == 0 else .13) * cos(q), (.26 if j % 2 == 0 else .13) * sin(q)) for j, q in enumerate(t)]; a(plate(star, -.02, .015, .01, axis='y'), 'raw:glow_a', M=T(0, H - .075, D / 2), split=0); s.lamp(0, [(cos(q) * .16, H - .14, D / 2 + sin(q) * .16) for q in np.arange(5) * TAU / 5], 2.9, .06, (0, -1, 0))
    # walls: panels between slender columns, each with a blind arch framed in gold and threads of light behind it
    def arch(w, h, n=16):   # pointed arch, open at the foot, springing at half its height
        sp = h * .52; q = []
        for k in range(n + 1):
            u = k / n; x = -w / 2 * (1 - u); q.append((x, sp + (h - sp) * math.sqrt(max(0, 1 - (1 - u) ** 1.0 * (1 - u))) ** 1.15))
        L = [(-w / 2, 0)] + q; return L + [(-x, y) for x, y in reversed(L[:-1])]
    from shapely.geometry import Polygon
    for i in range(1, 8):
        if i == 4: continue   # the back wall is the egg's opening
        A, B = np.array(out[i], float), np.array(out[(i + 1) % 8], float); M, L = frame(A, B, ctr); m = 1 if L < 1.5 else 2
        for j in range(m):
            w = L / m; Q = M @ T(-L / 2 + (j + .5) * w, 0, 0); ha, wa = 2.05, w - .34; ar = arch(wa, ha); V = np.array(ar)
            o = Polygon([(-w / 2, 0), (w / 2, 0), (w / 2, H - .16), (-w / 2, H - .16)]); hole = Polygon([(x, y + .22) for x, y in ar]); g = o.difference(hole.buffer(0)); v2, f2 = tri_(g, .12); v3 = np.column_stack([v2, np.full(len(v2), .045)]); s.add(face((v3, f2), (0, 1, 9)), 'wall', PEARL, Q, uv=np.column_stack([v2[:, 0] + i * 1.3 + j, -v2[:, 1]]) / TILE)
            v2, f2 = tri_(hole.buffer(.004), .11); s.add(face((np.column_stack([v2, np.full(len(v2), -.018)]), f2), (0, 1, 9)), 'wall', (.86, .83, .78), Q, uv=np.column_stack([v2[:, 0] + i, -v2[:, 1]]) / TILE)
            rim = [(x, y + .22) for x, y in ar]; P = np.stack([np.array([(x, y, z) for x, y in rim + rim[:1]]) for z in (-.018, .045)]); s.add(face(grid(P), (0, 1.2, .0)), 'plastic', PEARL, Q, split=0); a(vtube([(x, y, .047) for x, y in rim], .016, 6), 'steel', GOLD, Q, 0)
            inn = [(x * .86, y * .955 + .22 + .03, -.005) for x, y in ar[1:-1]]; a(vtube(inn, .0065, 5), 'raw:glow_a', M=Q, split=0); a(tube([(-wa * .43, .25, -.005), (wa * .43, .25, -.005)], .0065, 6), 'raw:glow_a', M=Q, split=0); s.lamp(0, [(Q @ (x, y, .10, 1))[:3] for x, y in ((-wa * .3, .6), (wa * .3, .6), (-wa * .3, 1.3), (wa * .3, 1.3), (0, 1.95))], .52, .06)
            c = (0, 1.42); a(ring(.155, .007, 48, 6, 'z'), 'steel', GOLD, Q @ T(*c, -.010), 0); a(ring(.10, .005, 40, 6, 'z'), 'steel', GOLD, Q @ T(*c, -.010), 0)   # a sun for each house
            for k in range(12): a(plate([(-.008, .165), (.008, .165), (0, .165 + (.09 if k % 2 == 0 else .05))], -.016, -.006, .002, axis='z'), 'steel', GOLD, Q @ T(*c, 0) @ R('z', k * 30), 0)
            a(ball(.035, .035, .018, 20, 8), 'raw:glow_c', M=Q @ T(*c, -.010), split=0)
            for q in (-1, 1): a(vtube(spline([(0, .34, -.010), (q * .05, .62, -.010), (-q * .045, .86, -.010), (q * .03, 1.06, -.010), (0, 1.22, -.010)], 17), .0045, 5), 'steel', GOLD, Q, 0); [a(xf(ball(.040, .013, .006, 8, 4), Q @ T(q * (.05 + .012 * k), .50 + k * .19, -.010) @ R('z', q * 38)), 'steel', GOLD, split=0) for k in range(4)]
            if j: s_col(s, Q @ T(-w / 2, 0, .02), H, PEARL, GOLD)
        # plinth and cornice mouldings
        for prof, col in (([(0, .0), (.085, .0), (.085, .13), (.07, .15), (.075, .165), (.05, .19), (.045, .20)], PEARL), ([(.045, H - .33), (.06, H - .30), (.055, H - .28), (.09, H - .24), (.11, H - .20), (.11, H - .16)], PEARL)):
            pr = np.array(prof); u = np.linspace(-L / 2 - .03, L / 2 + .03, max(2, int(L / .15))); P = np.stack([np.repeat(u[None], len(pr), 0), np.repeat(pr[:, 1:], len(u), 1), np.repeat(pr[:, :1], len(u), 1)], -1); s.add(face(grid(P), (0, 1.3, 5)), 'plastic', col, M, split=0)
        a(tube([(-L / 2, .198, .055), (L / 2, .198, .055)], .010, 8), 'steel', GOLD, M, .3); a(tube([(-L / 2, H - .335, .055), (L / 2, H - .335, .055)], .010, 8), 'steel', GOLD, M, .3)
        z = .095; a(tube([(-L / 2 + .03, H - .255, z), (L / 2 - .03, H - .255, z)], .010, 8), 'raw:glow_a', M=M, split=0); s.lamp(0, [(M @ (x, H - .26, .16, 1))[:3] for x in np.linspace(-L * .35, L * .35, 3)], .55, .05)
    for i, p in enumerate(out):   # a column in every corner
        if i in (0, 1): continue
        d = C0 - p; d = d / np.linalg.norm(d); M = T(p[0] + d[0] * .05, 0, p[1] + d[1] * .05) @ R('y', math.degrees(math.atan2(d[0], d[1]))); s_col(s, M, H, PEARL, GOLD)
    # floor: gold rings and an eight-pointed star let into the stone
    for q, w in ((.95, .022), (1.06, .008), (.30, .012)): a(lathe([(q + w, .0005), (q + w - .003, .004), (q + .003, .004), (q, .0005)], 80, 'y'), 'steel', GOLD, T(0, 0, D / 2), 0)
    for k in range(8): L = .90 if k % 2 == 0 else .62; a(plate([(0, .31), (.075, .40), (0, L), (-.075, .40)], .0005, .0045, .001, axis='y'), 'steel', GOLD, T(0, 0, D / 2) @ R('y', k * 45), 0); a(plate([(0, .33), (0, L - .06), (-.055, .40)], .001, .0055, .0005, axis='y'), 'plastic', PEARL, T(0, 0, D / 2) @ R('y', k * 45), 0)
    # the egg: its shell, open to the room, with gold meridians, and the ring round the opening
    zc = D + CZ; t0 = math.acos(CZ / RZ) + .02; tt = np.linspace(t0, math.pi, 26); ff = np.linspace(0, TAU, 73); g = lambda k, d=0.0: np.stack([np.sin(tt)[:, None] * np.cos(ff) * (RX - d), np.maximum(np.sin(tt)[:, None] * np.sin(ff) * (RY - d) + CY, 0.0), zc - np.cos(tt)[:, None] * np.ones(73) * (RZ - d)], -1)
    P = g(0, .012); keep = ~((P[:-1, :-1, 1] <= .001) & (P[1:, :-1, 1] <= .001) & (P[:-1, 1:, 1] <= .001) & (P[1:, 1:, 1] <= .001)); V, F = face(grid(P), (0, CY, zc)); F = F[np.concatenate([keep.ravel(), keep.ravel()])]; uv = np.stack([np.repeat(ff[None] * 1.25, 26, 0), np.repeat(tt[:, None] * 1.5, 73, 1)], -1).reshape(-1, 2) / TILE; s.add((V, F), 'wall', PEARL, uv=uv, angle=60)
    k = math.sqrt(1 - (CY / RY) ** 2); s.flat([(x, z) for x, z in [(cos(q) * RX * k, max(D, zc + sin(q) * RZ * k)) for q in np.arange(48) * TAU / 48]], 0, 'floor', STONE, True, .14)
    from shapely.geometry import MultiPoint
    wa = Polygon([(-W + CH, 0), (W - CH, 0), (W - CH, H - .16), (-W + CH, H - .16)]); e = Polygon([(sin(t0) * cos(q) * RX, CY + sin(t0) * sin(q) * RY) for q in np.linspace(0, TAU, 73)[:-1]]); v2, f2 = tri_(wa.difference(e.buffer(.002)), .13); s.add(face((np.column_stack([v2[:, 0], v2[:, 1], np.full(len(v2), D - .005)]), f2), (0, 1, 0)), 'wall', PEARL, uv=v2 * (1, -1) / TILE)
    for d, w, cls, col, dz in ((.055, .030, 'steel', GOLD, -.03), (.0, .020, 'raw:glow_a', GOLD, -.035), (.115, .012, 'steel', GOLD, -.012), (.15, .006, 'steel', GOLD, -.008)):
        q = [(sin(t0) * cos(f) * RX * (1 + d), CY + sin(t0) * sin(f) * RY * (1 + d), D + dz) for f in np.linspace(-1.35, math.pi + 1.35, 64)]; q = [p for p in q if .0 <= p[1] <= H - .2]; a(vtube(q, w, 7), cls, col, split=0)
    s.lamp(0, [(sin(t0) * cos(f) * RX * .97, CY + sin(t0) * sin(f) * RY * .97, D - .08) for f in np.linspace(-.6, math.pi + .6, 10)], 1.25, .05)
    for f in np.arange(8) * TAU / 8 + TAU / 16:
        q = [(sin(t) * cos(f) * (RX - .02), CY + sin(t) * sin(f) * (RY - .02), zc - cos(t) * (RZ - .02)) for t in np.linspace(t0 + .02, math.pi - .03, 30)]; q = [p for p in q if p[1] > .01]
        if len(q) > 4: a(vtube(q, np.linspace(.013, .006, len(q)), 7), 'steel', GOLD, split=0)
    for t in (1.55, 2.15, 2.65): q = [(sin(t) * cos(f) * (RX - .015), CY + sin(t) * sin(f) * (RY - .015), zc - cos(t) * (RZ - .015)) for f in np.linspace(-1.5, math.pi + 1.5, 70)]; q = [p for p in q if p[1] > .01]; a(vtube(q, .0055, 6), 'steel', GOLD, split=0)
    a(ball(.09, .09, .03, 28, 10), 'raw:glow_b', M=T(0, CY, zc + RZ - .05), split=0)
    # the pedestal: three soft steps, a crown of petals round a pool of light
    M = T(0, 0, zc + .2); a(lathe([(0, 0), (.62, 0), (.625, .012), (.61, .03), (.56, .036), (.555, .055), (.54, .07), (.49, .075), (.47, .10), (.45, .105), (.44, .085), (0, .085)], 72, 'y'), 'plastic', PEARL, M, .12); a(ring(.555, .007, 72, 6), 'steel', GOLD, M @ T(0, .037, 0), 0); a(ring(.455, .010, 72, 8), 'steel', GOLD, M @ T(0, .106, 0), 0); a(lathe([(.435, .088), (0, .092)], 48, 'y'), 'raw:glow_b', M=M, split=0)
    for k in range(16):
        u = np.linspace(-1, 1, 7); rows = [[(x * w_ + 0, y, z + .02 * (x * x)) for x in u] for w_, y, z in ((.045, .0, .49), (.085, .05, .535), (.090, .10, .565), (.060, .155, .575), (.004, .20, .57))]; P = np.array(rows); Q = M @ R('y', k * 22.5) @ T(0, .06, 0); a(face(grid(P), (0, .1, 9)), 'plastic', PEARL, Q, 0, angle=80); a(face(grid(P - (0, 0, .006)), (0, .1, 0)), 'steel', GOLD, Q, 0, angle=80)
    s.lamp(1, [(M @ (cos(q) * .25, .16, sin(q) * .25, 1))[:3] for q in np.arange(6) * TAU / 6], 1.2, .06); s.lamp(1, [(M @ (0, y, 0, 1))[:3] for y in (.5, .9, 1.3)], .5, .08)
    # hanging drops of crystal light in the four corners
    for q in (-1, 1):
        for z in (CH + .05, D - CH - .05):
            x = q * (W - .50); a(tube([(x, H - .14, z), (x, 1.98, z)], .003, 5), 'steel', GOLD, split=0); a(lathe([(0, .16), (.008, .15), (.030, .05), (.034, .02), (.024, -.03), (0, -.10)], 8, 'y'), 'raw:glow_a', M=T(x, 1.86, z), angle=20, split=0); a(lathe([(.012, .13), (.036, .055), (.040, .055), (.016, .14)], 16, 'y'), 'steel', GOLD, T(x, 1.86, z), 0); s.lamp(0, [(x, 1.80, z)], .16, .05)
    s.write(.03)
def s_col(s, M, H, PEARL, GOLD):
    """A slender fluted half column with a gold foot and a flared head."""
    n = 24; t = np.arange(n) * TAU / n; fl = 1 - .07 * (np.cos(t * 12) * .5 + .5) ** 2; prof = [(.075, .17), (.056, .22), (.050, .26), (.044, 1.2), (.042, 2.10), (.050, 2.16), (.072, 2.26), (.105, 2.36), (.125, 2.42), (.125, 2.47)]; P = np.stack([np.stack([np.cos(t) * r_ * (fl if .2 < y < 2.12 else 1), np.full(n, y), np.sin(t) * r_ * (fl if .2 < y < 2.12 else 1)], -1) for r_, y in prof]); P = np.concatenate([P, P[:, :1]], 1); V, F = grid(P); t_ = V[F]; nn = np.cross(t_[:, 1] - t_[:, 0], t_[:, 2] - t_[:, 0]); F = F if (nn * (t_.mean(1) * (1, 0, 1))).sum() > 0 else F[:, ::-1]; s.add((V, F), 'plastic', PEARL, M, split=0, angle=40)
    s.add(lathe([(.0, 0), (.115, 0), (.115, .10), (.10, .13), (.085, .14), (.08, .17), (0, .17)], 18, 'y'), 'plastic', PEARL, M, split=0)
    for r_, y, w in ((.080, .178, .010), (.054, .235, .007), (.047, 2.12, .008), (.054, 2.165, .006), (.122, 2.445, .009)): s.add(ring(r_, w, 32, 8), 'steel', GOLD, M @ T(0, y, 0), split=0)
def tri_(pg, size):
    """Triangles over a flat outline (holes allowed), cut to about size."""
    from shapely.geometry import box; from shapely.ops import triangulate
    x0, y0, x1, y1 = pg.bounds; V = []; F = []; m = 0; parts = []
    for x in np.arange(x0, x1, size):
        for y in np.arange(y0, y1, size):
            q = pg.intersection(box(x, y, x + size, y + size)); parts += [p for p in getattr(q, 'geoms', [q]) if p.geom_type == 'Polygon' and p.area > 1e-7]
    for p in parts: v, f = trimesh.creation.triangulate_polygon(p, engine='earcut'); V.append(v); F.append(f + m); m += len(v)
    return np.concatenate(V), np.concatenate(F)
