"""Every piece of equipment a gym can have, drawn alone: a picture for each `typeId` in contracts/firestore/gym_equipment_catalogue.json.
Nothing is traced. Whoever uses it would face +y with their right hand at +x; z is up; metres. K(id, camera, draw) adds one.
A machine that comes with a stack and with plates is one drawing with two ways to load it: `pin` says which."""
import numpy as np, bpy
from scene import Kit
from rig import U, D
A = lambda *a: np.array(a, float)
ITEMS = {}
k = None  # the kit being drawn into, set by draw()
def K(id, cam, f): assert id not in ITEMS, id; ITEMS[id] = (cam, f)
def draw(id, M): global k; k = Kit(M); ITEMS[id][1]()
FRONT, BACK, SIDE = (50, 15), (138, 15), (68, 14)

# ---- shapes
def R(a, b, r=.032, m='frame'): return k.rod(a, b, r, m)
def M2(f): f(1); f(-1)
def X(a, b, r=.032, m='frame'): M2(lambda s: R(A(*a) * A(s, 1, 1), A(*b) * A(s, 1, 1), r, m))
def box(c, size, m='pad', rx=0, ry=0, rz=0, bev=.02):
    from rig import rotx, roty, rotz
    return k.box(c, size, m, rotz(rz * D) @ roty(ry * D) @ rotx(rx * D), min(bev, min(size) * .45))
def mesh(v, f, m, smooth=True, bev=0):
    me = bpy.data.meshes.new('m'); me.from_pydata([tuple(map(float, p)) for p in v], [], f); me.update(calc_edges=True)
    import bmesh; b = bmesh.new(); b.from_mesh(me); bmesh.ops.recalc_face_normals(b, faces=b.faces); b.to_mesh(me); b.free()
    o = bpy.data.objects.new('m', me); bpy.context.scene.collection.objects.link(o); k.add(o, m, smooth, bev); me.set_sharp_from_angle(angle=.7); return o
def rounded(pts, rad, closed=False, n=8):
    """The line through pts, each corner turned into a curve."""
    P = [A(*p) for p in pts]; N = len(P); out = []
    for i, p in enumerate(P):
        if not closed and i in (0, N - 1): out.append(p); continue
        a, b = P[i - 1], P[(i + 1) % N]; da, db = a - p, b - p; r = min(rad, .48 * np.linalg.norm(da), .48 * np.linalg.norm(db)); s, e = p + U(da) * r, p + U(db) * r
        out += [(1 - t)**2 * s + 2 * t * (1 - t) * p + t * t * e for t in np.linspace(0, 1, n)]
    return np.array(out)
def sweep(P, section, m, closed=False, up=None):
    """A section [(side, up)] carried along P. With `up` it keeps that way up; without, it turns as little as it can."""
    n = len(P); T = [U((P[(i + 1) % n] - P[i - 1]) if closed or 0 < i < n - 1 else (P[1] - P[0] if i == 0 else P[-1] - P[-2])) for i in range(n)]
    V, c = [], len(section); u = A(*up) if up is not None else U(np.cross(T[0], A(1, 0, 0) if abs(T[0][0]) < .9 else A(0, 1, 0)))
    for p, t in zip(P, T):
        if up is None: u = U(u - np.dot(u, t) * t); s = np.cross(t, u); w = u
        else: w = A(*up); s = U(np.cross(t, w))
        V += [p + s * x + w * y for x, y in section]
    F = [(i * c + j, i * c + (j + 1) % c, ((i + 1) % n) * c + (j + 1) % c, ((i + 1) % n) * c + j) for i in range(n if closed else n - 1) for j in range(c)]
    if not closed: F += [tuple(range(c)), tuple(range((n - 1) * c, n * c))]
    return V, F
def T(pts, r=.032, m='frame', rad=.09, closed=False):  # a bent tube
    a = np.linspace(0, 2 * np.pi, 21)[:-1]; return mesh(*sweep(rounded(pts, rad, closed), [(r * np.cos(x), r * np.sin(x)) for x in a], m, closed), m)
def TX(pts, r=.032, m='frame', rad=.09): M2(lambda s: T([A(*p) * A(s, 1, 1) for p in pts], r, m, rad))
def ribbon(P, w, t, m, closed=True, up=(0, 0, 1)): return mesh(*sweep(np.array(P, float), [(-t / 2, -w / 2), (t / 2, -w / 2), (t / 2, w / 2), (-t / 2, w / 2)], m, closed, up), m, True, t * .3)
def ellipse(c, a, b, n=72, z=lambda x: 0, lo=0, hi=2 * np.pi): return [A(*c) + A(a * np.cos(x), b * np.sin(x), z(x)) for x in np.linspace(lo, hi, n, endpoint=hi - lo < 6)]
def prism(prof, x0, x1, m, bev=.01):  # a side view (y, z) as wide as x0 to x1
    n = len(prof); v = [(x, y, z) for x in (x0, x1) for y, z in prof]; return mesh(v, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m, False, bev)
def ring(c, ax, r, t, m): 
    u = U(np.cross(ax, A(0, 0, 1) if abs(ax[2]) < .9 else A(1, 0, 0))); w = np.cross(U(A(*ax)), u); return T([A(*c) + r * (np.cos(x) * u + np.sin(x) * w) for x in np.linspace(0, 2 * np.pi, 49)[:-1]], t, m, .001, True)
def chain(a, b, n, r=.016, t=.005):
    a, b = A(*a), A(*b); d = U(b - a); s = U(np.cross(d, A(0, 0, 1) if abs(d[2]) < .9 else A(1, 0, 0)))
    for i in range(n):
        c = a + (b - a) * (i + .5) / n; u = s if i % 2 else np.cross(d, s); l = np.linalg.norm(b - a) / n * .72
        T([c + d * l + u * r * .7, c + d * l - u * r * .7, c - d * l - u * r * .7, c - d * l + u * r * .7], t, 'metal', r, True)

# ---- parts of a machine
def base(y0, y1, w=.30, x=0): R((x, y0, .035), (x, y1, .035), .035); [R((x - w, y, .03), (x + w, y, .03), .032) for y in (y0, y1)]
def seat(y=.02, z=.48, w=.38, d=.36, post=True, rx=0):
    box((0, y, z - .04), (w, d, .08), 'pad', rx=rx, bev=.035)
    if post: R((0, y, .03), (0, y, z - .07), .036)
def back(y, z, ang, L=.62, w=.30):  # its foot at (y, z), leaning back to `ang` degrees
    a = ang * D; d = A(0, -np.cos(a), np.sin(a)); n = A(0, np.sin(a), np.cos(a)); c = A(0, y, z) + d * L / 2; k.box(c - n * .04, (w, L, .08), 'pad', np.stack([A(1, 0, 0), d, n], 1), .035); return c - n * .09, d
def stack(y, h=1.5, x=0, w=.30, n=10, pin=6, turn=False):
    """A weight stack in its frame, with the pin in."""
    W, Dp = (w, .15) if not turn else (.15, w); sx, sy = (w / 2 + .05, 0) if not turn else (0, w / 2 + .05)
    for i in range(n): box((x, y, .13 + i * .072), (W, Dp, .060), 'plate', bev=.007)
    top = .13 + n * .072; R((x, y, top - .04), (x, y, h), .009, 'metal')
    for s in (1, -1): R((x + s * sx, y + s * sy, .03), (x + s * sx, y + s * sy, h), .030)
    R((x - sx, y - sy, h), (x + sx, y + sy, h), .030); R((x - sx, y - sy, .035), (x + sx, y + sy, .035), .032); z = .13 + pin * .072
    f = .09 if not turn else .09
    if turn: M2(lambda s: R((x + s * .06, y, z), (x + s * (f + .03), y, z), .014, 'hub'))
    else: M2(lambda s: R((x, y + s * .06, z), (x, y + s * (f + .03), z), .014, 'hub'))
def horn(p, s=1, n=1, r=.20, t=.05, ax=(1, 0, 0), stub=.05):  # a sleeve with plates on it
    a = A(*ax) * s; p = A(*p); R(p, p + a * (stub + n * (t + .006) + .07), .024, 'metal'); [k.plate(p + a * (stub + (i + .5) * (t + .006)), ax, r, t) for i in range(n)]
def HX(p, **kw): M2(lambda s: horn(A(*p) * A(s, 1, 1), s, **kw))
def grip(a, b, r=.021): R(a, b, r, 'plate')
def GX(a, b, r=.021): X(a, b, r, 'plate')
def roller(c, w=.24, r=.06, ax=(1, 0, 0)): c = A(*c); a = A(*ax); R(c - a * (w + .03), c + a * (w + .03), .018, 'metal'); k.rod(c - a * w, c + a * w, r, 'pad', .025)
def pivot(p, w=.05, r=.055): R(A(*p) - A(w, 0, 0), A(*p) + A(w, 0, 0), r, 'hub')
def PX(p): M2(lambda s: pivot(A(*p) * A(s, 1, 1)))
def wire(a, b): R(a, b, .010, 'hub')
def footplate(c, size=(.56, .04, .44), rx=0): box(c, size, 'frame', rx=rx, bev=.012); 
def pulley(c, ax=(1, 0, 0), r=.055): c = A(*c); a = A(*ax); k.rod(c - a * .018, c + a * .018, r, 'plate', .006); k.rod(c - a * .022, c + a * .022, r * .35, 'hub', .002)
def chair(ang=84, L=.66, y=-.14, z=.50, seaty=.06, front=.45, rear=-.60):
    c, d = back(y, z, ang, L); seat(seaty, z); base(rear, front)
    if ang > 70: R(c, (0, rear, c[2]), .030); R((0, rear, .03), (0, rear, c[2] + .03), .034)  # what holds the back up
    return c, d

# ---- presses
def press(pin, kind):
    ang, gz, gy, ztop = dict(flat=(84, .98, .44, 1.72), incline=(62, 1.20, .34, 1.80), decline=(80, .76, .44, 1.66), dip=(86, .66, .22, 1.66))[kind]
    chair(ang, .70); yb = -.60; stack(yb, 1.72) if pin else None
    if not pin: TX([(.46, yb, .03), (.46, yb, ztop), (.0, yb, ztop)], .036); R((-.46, yb, .035), (.46, yb, .035))
    py = -.30; R((-.46, py, ztop), (.46, py, ztop), .036); R((0, yb, ztop if not pin else 1.72), (0, py, ztop), .034); PX((.46, py, ztop))
    TX([(.46, py, ztop), (.46, gy - .10, gz + .30), (.46, gy, gz)], .030); GX((.46, gy, gz), (.24, gy, gz)); GX((.46, gy, gz), (.46, gy + .10, gz - .05))
    if not pin: HX((.47, py + .17, ztop - .22 if kind != 'incline' else ztop - .16), n=2)
def shoulder(pin):
    chair(86, .72); yb = -.60; zt = 1.20; stack(yb, 1.55) if pin else None
    if not pin: TX([(.48, yb, .03), (.48, yb, zt)], .036); R((-.48, yb, .035), (.48, yb, .035)); R((0, yb, .03), (0, yb, zt), .036)
    R((-.48, yb, zt), (.48, yb, zt), .036); PX((.48, yb, zt)); TX([(.48, yb, zt), (.48, -.06, 1.42), (.48, .10, 1.36)], .030); GX((.48, .10, 1.36), (.25, .10, 1.36)); GX((.48, .0, 1.40), (.48, .12, 1.52))
    if not pin: HX((.49, -.30, 1.32), n=2)
for p, n in ((1, 'pin'), (0, 'plate')):
    K(f'seated_{n}-loaded_chest_press_machine', FRONT, lambda p=p: press(p, 'flat')); K(f'seated_{n}-loaded_incline_press_machine', FRONT, lambda p=p: press(p, 'incline')); K(f'{n}-loaded_shoulder_press_machine', FRONT, lambda p=p: shoulder(p))
K('seated_decline_press_machine', FRONT, lambda: press(0, 'decline'))
K('seated_plate-loaded_dip_machine', FRONT, lambda: press(0, 'dip'))
def reclined(pin):
    chair(38, .84, y=.0, seaty=.20, front=.60, rear=-.95); T([(0, -.62, .96), (0, -.70, .04)], .034); yb = -.95; zt = 1.45
    stack(yb, 1.45) if pin else None
    if not pin: TX([(.48, yb, .03), (.48, yb, zt)], .036); R((-.48, yb, .035), (.48, yb, .035))
    R((-.48, yb, zt), (.48, yb, zt), .036); PX((.48, yb, zt)); TX([(.48, yb, zt), (.48, -.45, 1.50), (.48, -.16, 1.28)], .030); GX((.48, -.16, 1.28), (.24, -.16, 1.28))
    if not pin: HX((.49, -.62, 1.50), n=2)
def lying(pin, rx=0):
    z = .46; box((0, -.10, z - .04), (.30, 1.20, .08), 'pad', rx=rx, bev=.035); base(-.80, .50); [R((0, y, .03), (0, y, z - .07 + np.tan(rx * D) * (y + .1)), .034) for y in (-.45, .30)]; yb = -1.0; zt = 1.05
    if rx: roller((0, .60, .46 + .18), .2, .05); R((0, .48, .03), (0, .60, .62), .028)
    stack(yb, 1.40) if pin else None
    if not pin: TX([(.50, yb, .03), (.50, yb, zt)], .036); R((-.50, yb, .035), (.50, yb, .035))
    R((0, yb, .035), (0, -.8, .035), .035); R((-.50, yb, zt), (.50, yb, zt), .036); PX((.50, yb, zt)); g = -.30 if not rx else -.18; TX([(.50, yb, zt), (.50, g - .16, .90), (.50, g, .82)], .030); GX((.50, g, .82), (.24, g, .82))
    if not pin: HX((.51, -.66, .97), n=2)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'reclined_{n}-loaded_incline_press_machine', FRONT, lambda p=p: reclined(p)); K(f'lying_{n}-loaded_chest_press_machine', (58, 20), lambda p=p: lying(p))
K('lying_decline_press_machine', (58, 20), lambda: lying(0, 14))
def standpress():
    base(-.55, .75, .42); X((.42, -.55, .03), (.42, -.35, 1.90), .038); R((-.42, -.35, 1.90), (.42, -.35, 1.90), .038); R((0, -.55, .035), (0, -.48, .9), .034); R((-.42, -.49, .70), (.42, -.49, .70)); box((0, -.40, 1.02), (.30, .08, .62), 'pad', rx=5); R((0, -.42, 1.3), (0, -.37, 1.88), .03)
    PX((.42, -.35, 1.90)); TX([(.42, -.35, 1.90), (.42, .18, 1.55), (.42, .24, 1.28)], .030); GX((.42, .24, 1.28), (.20, .24, 1.28)); HX((.43, -.02, 1.69), n=2); footplate((0, .18, .07), (.62, .60, .03))
K('standing_plate-loaded_chest_press_machine', FRONT, standpress)

# ---- chest flies, side raises
def fly(kind):
    chair(86, .74); stack(-.60, 1.90); R((0, -.60, 1.90), (0, -.12, 1.90), .036); R((-.20, -.12, 1.90), (.20, -.12, 1.90), .034); PX((.20, -.12, 1.90))
    if kind == 'deck': TX([(.20, -.12, 1.90), (.62, .06, 1.86), (.66, .10, 1.50), (.66, .10, 1.22)], .030); GX((.66, .10, 1.34), (.66, .10, .96), .026)
    else: TX([(.20, -.12, 1.90), (.52, .06, 1.86), (.55, .09, 1.40)], .030); M2(lambda s: box((s * .52, .13, 1.16), (.16, .08, .50), 'pad', rz=-s * 20, bev=.035)); GX((.55, .05, 1.42), (.55, .25, 1.46))
K('pec_deck', (30, 14), lambda: fly('deck')); K('pin-loaded_chest_fly_machine_with_arm_pads', (30, 14), lambda: fly('pads'))
def lateral(pin, stand=False):
    z = .48; y = -.50; up = .38 if stand else 0
    if stand: base(-.50, .45); box((0, -.24, 1.25), (.28, .08, .56)); R((0, -.5, 1.2), (0, -.27, 1.2)); footplate((0, .16, .07), (.50, .46, .03))
    else: seat(.06, z); box((0, -.17, .92), (.28, .08, .56)); base(y, .45); R((0, y, .92), (0, -.20, .92))
    sz = 1.28 + up * .5
    if pin: stack(y, sz + .30)
    else: R((0, y, .03), (0, y, sz + .10), .038)
    R((-.22, y, sz), (.22, y, sz), .034); R((-.22, -.36, sz), (.22, -.36, sz), .030); X((.22, y, sz), (.22, -.30, sz), .034); M2(lambda s: R((s * .22, -.32, sz), (s * .22, -.24, sz), .055, 'hub'))
    def arm(s): e = A(s * .62, -.20, sz - .24); T([(s * .22, -.24, sz), (s * .44, -.20, sz - .06), e], .028); box((s * .50, -.03, sz - .20), (.11, .32, .10), 'pad', ry=s * 30, bev=.045); R(e, (s * .62, .15, sz - .28), .024); grip((s * .62, .15, sz - .40), (s * .62, .15, sz - .18))
    M2(arm)
    if not pin: M2(lambda s: (R((s * .22, -.36, sz), (s * .50, -.44, sz + .05), .028), horn((s * .46, -.44, sz + .05), s, 1, .17)))
for p, n in ((1, 'pin'), (0, 'plate')): K(f'seated_{n}-loaded_lateral_raise_machine', (26, 14), lambda p=p: lateral(p)); K(f'standing_{n}-loaded_lateral_raise_machine', (26, 14), lambda p=p: lateral(p, True))

# ---- pulls (the seat faces the machine)
def pulldown(pin):
    base(-.25, .85); seat(.0, .50); R((0, .26, .03), (0, .26, .72), .032); roller((0, .22, .74), .20, .062); zt = 2.0; yb = .85
    stack(yb, zt) if pin else None
    if not pin: TX([(.46, yb, .03), (.46, yb, zt)], .038); R((-.46, yb, .035), (.46, yb, .035))
    R((-.46, yb, zt), (.46, yb, zt), .038); PX((.46, yb, zt)); TX([(.46, yb, zt), (.46, .12, 1.88), (.46, .02, 1.74)], .030); GX((.46, .02, 1.74), (.22, .02, 1.74))
    if not pin: HX((.47, .48, 1.95), n=2)
def row(pin, chest=True, low=False):
    base(-.30, .95); seat(-.02, .50); yb = .95; zt = 1.65
    if chest: box((0, .24, .96), (.28, .08, .46)); R((0, .28, .94), (0, yb, .94) if pin else (0, .80, .04), .032)
    else: footplate((0, .52, .24), (.50, .04, .26), 30)
    stack(yb, 1.70) if pin else None
    if low:
        TX([(.46, yb, .03), (.46, yb, .62)], .038); R((-.46, yb, .035), (.46, yb, .035)); R((-.46, yb, .62), (.46, yb, .62), .034); PX((.46, yb, .62)); TX([(.46, yb, .62), (.46, .66, 1.16), (.46, .40, 1.20)], .030); GX((.46, .44, 1.20), (.46, .24, 1.17)); HX((.47, .80, .88), n=2); return
    if not pin: TX([(.46, yb, .03), (.46, .68, zt)], .038); R((-.46, yb, .035), (.46, yb, .035))
    py = .68; R((-.46, py, zt), (.46, py, zt), .036); PX((.46, py, zt)); TX([(.46, py, zt), (.46, .52, 1.10), (.46, .40, 1.02)], .030); GX((.46, .44, 1.02), (.46, .24, 1.02)); GX((.46, .44, 1.02), (.25, .44, 1.02))
    if pin: R((0, yb, zt), (0, py, zt), .034)
    else: HX((.47, .60, 1.38), n=2)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_pulldown_machine', BACK, lambda p=p: pulldown(p)); K(f'chest-supported_{n}-loaded_row_machine', BACK, lambda p=p: row(p))
K('pin-loaded_row_machine_without_chest_support', BACK, lambda: row(1, False)); K('plate-loaded_low_row_machine', BACK, lambda: row(0, True, True))
def pullover(pin):
    chair(82, .72); y = -.60; stack(y, 1.60) if pin else None
    if not pin: R((0, y, .03), (0, y, 1.15), .038)
    X((.0, y, 1.08), (.36, y, 1.08), .034); X((.36, y, 1.08), (.36, -.16, 1.08), .034); PX((.40, -.16, 1.08))
    TX([(.40, -.16, 1.08), (.40, .02, 1.62), (.30, .16, 1.78)], .030); R((-.30, .16, 1.78), (.30, .16, 1.78), .022, 'plate'); M2(lambda s: box((s * .32, -.02, 1.50), (.13, .24, .08), 'pad', rx=-28, bev=.035))
    if not pin: TX([(.40, -.16, 1.08), (.40, -.42, .86)], .028); HX((.40, -.42, .86), n=1)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_pullover_machine', (58, 14), lambda p=p: pullover(p))
def tbar(chest):
    base(-.30, 1.45, .32); p = A(0, 1.45, .14); pivot(p); g = A(0, .10, .72 if chest else .62); u = U(g - p); e = g - u * .30
    R(p, g + u * .12, .034); R(p * A(1, 1, 0), p, .034); horn(e - u * .10 + A(0, 0, .02), 1, 2, .20, .05, (1, 0, 0), .03); horn(e - u * .10 + A(0, 0, .02), -1, 2, .20, .05, (1, 0, 0), .03)
    GX(g, g + A(.30, -.02, .0)); M2(lambda s: grip(g + A(s * .12, -.03, 0), g + A(s * .12, -.20, .07)))
    footplate((0, -.02, .08), (.72, .36, .03), 8)
    if chest: box((0, .12, 1.10), (.28, .56, .08), 'pad', rx=38, bev=.035); R((0, .16, 1.04), (0, .62, .05), .034); 
K('chest-supported_t-bar_row_machine', (118, 16), lambda: tbar(True)); K('standing_t-bar_row_machine_without_chest_support', (118, 20), lambda: tbar(False))
def lowpulley(c, out): pulley(c)
def cabletower(x, y, pin=True, h=2.1, z=1.35, out=(0, 1), handle=True):
    """A cable column with its handle on a moving pulley."""
    o = A(*out, 0); t = A(out[1], -out[0], 0); c = A(x, y, 0)
    if pin: stack(y, h, x, turn=out[1] == 0)
    else: [R(c + t * s * .17 + A(0, 0, .03), c + t * s * .17 + A(0, 0, h), .030) for s in (1, -1)]; R(c - t * .17 + A(0, 0, h), c + t * .17 + A(0, 0, h), .030); R(c - t * .17 + A(0, 0, .035), c + t * .17 + A(0, 0, .035), .030); R(c - t * .17 + A(0, 0, .50), c + t * .17 + A(0, 0, .50), .03); [horn(c + A(0, 0, .50) + o * 0, s, 2, .19, .05, tuple(o), .03) for s in (1, -1)]; wire(c + A(0, 0, .5), c + A(0, 0, h))
    q = c + o * .24; R(q + A(0, 0, .03), q + A(0, 0, h), .032); R(c + A(0, 0, h), q + A(0, 0, h), .030); R(c + A(0, 0, .035), q + A(0, 0, .035), .030); R(q + A(0, 0, z - .07), q + A(0, 0, z + .07), .050, 'plate'); e = q + o * .12 + A(0, 0, z); pulley(e, tuple(t)); 
    if handle: g = e + o * .05 - A(0, 0, .30); wire(e + o * .05, g); T([g, g - t * .07 - A(0, 0, .10), g + t * .07 - A(0, 0, .10)], .009, 'hub', .02, True); grip(g - t * .07 - A(0, 0, .10), g + t * .07 - A(0, 0, .10))
    R(q + t * .30 + A(0, 0, .03), q - t * .30 + A(0, 0, .03), .030)
def dual(pin): M2(lambda s: cabletower(s * 1.0, 0, pin, out=(-s, 0))); R((-.78, 0, 2.1), (.78, 0, 2.1), .034); 
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_single_cable_machine', (40, 14), lambda p=p: cabletower(0, 0, p)); K(f'{n}-loaded_dual_cable_machine', (24, 14), lambda p=p: dual(p))
def latstation():
    base(-.25, .80); seat(.0, .50); R((0, .28, .03), (0, .28, .72), .032); roller((0, .24, .74), .20, .062); stack(.80, 2.15); R((0, .80, 2.15), (0, .06, 2.15), .036); pulley((0, .06, 2.09)); wire((0, .02, 2.07), (0, .02, 1.84)); T([(-.58, .02, 1.70), (-.40, .02, 1.82), (.40, .02, 1.82), (.58, .02, 1.70)], .020, 'plate', .10)
K('cable_lat_pulldown_machine', BACK, latstation)
def vhandle(g, o, m='plate'): # the close double handle of a row
    T([g - o * .0, g + A(-.07, 0, .03) + o * .10, g + A(-.07, 0, .03) + o * .22], .016, m, .02); T([g, g + A(.07, 0, -.03) + o * .10, g + A(.07, 0, -.03) + o * .22], .016, m, .02)
def cablerow():
    base(-.55, 1.15); box((0, -.16, .44), (.32, .86, .08), bev=.035); [R((0, y, .03), (0, y, .38), .034) for y in (-.42, .12)]; M2(lambda s: footplate((s * .17, .64, .30), (.18, .04, .32), 24)); R((-.17, .68, .22), (.17, .68, .22), .026); stack(1.15, 1.70); R((0, 1.15, .78), (0, .92, .78), .034); pulley((0, .90, .78)); wire((0, .86, .78), (0, .50, .80)); g = A(0, .52, .80); T([g, g + A(-.08, -.08, 0), g + A(-.08, -.22, 0)], .017, 'plate', .02); T([g, g + A(.08, -.08, 0), g + A(.08, -.22, 0)], .017, 'plate', .02); 
K('seated_cable_row_machine', (118, 18), cablerow)

# ---- arms
def preacher(pin, kind):
    base(-.25, .80); seat(-.02, .50); box((0, .36, .88), (.50, .36, .08), rx=-38, bev=.035); R((0, .36, .84), (0, .40, .03), .036); y = .80; x = .36; e = A(0, .30, .88) ; stack(y, 1.35) if pin else None
    X((0, .40, .70), (x, .40, .70), .030); X((x, .40, .70), (x, .32, .90), .030); PX((x, .32, .90)); tip = A(x, .62, 1.14) if kind != 'tri' else A(x, .58, .66)
    X((x, .32, .90), tip, .028); gr = tip * A(0, 1, 1); T([tip * A(-1, 1, 1), gr + A(-.18, 0, 0), gr + A(-.08, .03, .05), gr + A(.08, .03, .05), gr + A(.18, 0, 0), tip], .019, 'plate', .03)
    if kind == 'combo': t2 = A(x, .58, .66); X((x, .32, .90), t2, .024); grip(t2 * A(-1, 1, 1), t2)
    if not pin: X((x, .32, .90), (x, .05, .70), .026); HX((x, .05, .70), n=1, r=.17)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_preacher_curl_machine', (62, 16), lambda p=p: preacher(p, 'curl')); K(f'{n}-loaded_preacher_curl_triceps_extension_combo_machine', (62, 16), lambda p=p: preacher(p, 'combo'))
def triceps(pin): # seated, elbows on a flat pad in front, handles pushed down
    base(-.60, .55); seat(.0, .50); c, d = back(-.20, .52, 86, .50); y = -.60; stack(y, 1.55) if pin else R((0, y, .03), (0, y, 1.0), .038); R((0, y, .80), (0, -.24, .80), .030); box((0, .34, .92), (.52, .24, .08), bev=.035); R((0, .36, .88), (0, .42, .03), .034); x = .36; X((0, .38, .72), (x, .38, .72), .028); X((x, .38, .72), (x, .36, .96), .028); PX((x, .36, .96)); X((x, .36, .96), (x, .52, 1.26), .028); M2(lambda s: grip((s * x, .52, 1.26), (s * .12, .50, 1.28))); 
    if not pin: X((x, .36, .96), (x, .44, .70), .026); HX((x, .46, .66), n=1, r=.17)
for p, n in ((1, 'pin-loaded_tricep'), (0, 'plate-loaded_triceps')): K(f'{n}_extension_machine', (54, 16), lambda p=p: triceps(p))
def overtri(pin):
    chair(84, .46); y = -.60; stack(y, 1.60) if pin else R((0, y, .03), (0, y, 1.12), .038); R((0, y, .76), (0, -.22, .76), .03); x = .34; R((-x, y, 1.12), (x, y, 1.12), .034); X((x, y, 1.12), (x, -.14, 1.16), .030); PX((x, -.14, 1.16)); M2(lambda s: box((s * .22, -.02, 1.14), (.14, .26, .07), rx=-20, bev=.03)); TX([(x, -.14, 1.16), (x, -.34, 1.52), (x, -.30, 1.62)], .028); T([(-x, -.30, 1.62), (-.12, -.26, 1.62), (.12, -.26, 1.62), (x, -.30, 1.62)], .020, 'plate', .05)
    if not pin: HX((x, -.27, 1.38), n=1, r=.18)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_overhead_triceps_extension_machine', FRONT, lambda p=p: overtri(p))
def sidecurl():
    chair(84, .70); stack(-.60, 1.50); X((0, -.60, .86), (.36, -.60, .86), .032); X((.36, -.60, .86), (.36, -.02, .86), .032); PX((.36, -.02, .86)); M2(lambda s: box((s * .36, -.22, .93), (.11, .26, .07), bev=.03)); TX([(.38, -.02, .86), (.38, .24, .78), (.38, .30, .80)], .028); M2(lambda s: grip((s * .46, .30, .80), (s * .24, .30, .80)))
K('biceps_curl_machine_with_arms_at_side', FRONT, sidecurl)
def dipmachine():
    chair(86, .56); stack(-.60, 1.50); X((0, -.60, 1.0), (.38, -.60, 1.0), .034); PX((.38, -.60, 1.0)); TX([(.38, -.60, 1.0), (.38, -.10, .88), (.38, .04, .78)], .030); GX((.38, .0, .80), (.38, .26, .76), .024); R((0, .2, .44), (0, .30, .60), .024); roller((0, .28, .66), .20, .055)
K('pin-loaded_dip_machine', FRONT, dipmachine)
def assisted(pin):
    y = -.45; stack(y, 2.1) if pin else None; X((.36, y, .03), (.36, y, 2.1), .038); R((-.36, y, 2.1), (.36, y, 2.1), .036); R((-.36, y, .035), (.36, y, .035)); X((.36, y, .035), (.36, .55, .035), .036); R((-.36, .55, .035), (.36, .55, .035), .034); TX([(.36, y, 2.1), (.36, .15, 2.14), (.58, .22, 2.08)], .032); R((-.36, .10, 2.14), (.36, .10, 2.14), .022, 'plate'); GX((.42, .17, 2.13), (.58, .22, 2.08), .026); X((.36, y, 1.22), (.36, -.10, 1.22), .032); GX((.33, -.12, 1.22), (.33, .22, 1.22), .026); X((.16, y, .55), (.16, .05, .62), .028); box((0, .10, .66), (.40, .28, .08), bev=.035); footplate((0, .46, .25), (.50, .20, .03)); X((.24, .46, .03), (.24, .46, .24), .024)
    if not pin: HX((.37, y, .72), n=2)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'{n}-loaded_assisted_pull-up_dip_machine', (40, 12), lambda p=p: assisted(p))
def shrug(pin, stand=False):
    if stand: base(-.60, .55, .40); footplate((0, .0, .08), (.58, .56, .03))
    else: base(-.60, .5); seat(.02, .46); box((0, -.17, .86), (.28, .08, .46)); R((0, -.60, .84), (0, -.20, .84), .03); R((0, -.60, .03), (0, -.60, .87), .034)
    z = .58 if not stand else .80; y = -.60; stack(y, 1.45) if pin else None
    if not pin: TX([(.42, y, .03), (.42, y, z)], .036); R((-.42, y, .035), (.42, y, .035))
    R((-.42, y, z), (.42, y, z), .034); PX((.42, y, z)); X((.42, y, z), (.42, .36, z - .04), .030); M2(lambda s: (R((s * .42, .36, z - .04), (s * .30, .36, z - .04), .024), R((s * .42, -.12, z - .02), (s * .30, -.12, z - .02), .024), grip((s * .30, -.12, z - .02), (s * .30, .36, z - .04), .024)))
    if not pin: HX((.43, .24, z - .03), n=2)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'seated_{n}-loaded_shrug_machine', FRONT, lambda p=p: shrug(p))
K('standing_plate-loaded_shrug_machine', FRONT, lambda: shrug(0, True))
def finger():
    base(-.25, .55, .36); X((.34, .15, .03), (.34, .15, .92), .036); R((-.34, .15, .55), (.34, .15, .55), .03); R((-.34, .15, .92), (.34, .15, .92), .03); PX((.34, .15, .92)); X((.34, .15, .92), (.34, -.16, .74), .028); grip((-.34, -.16, .74), (.34, -.16, .74), .026); HX((.35, -.02, .82), n=2, r=.18); footplate((0, -.20, .08), (.56, .36, .03)); box((0, .11, .99), (.44, .12, .07), bev=.03)
K('standing_plate-loaded_finger_curl_machine', (140, 18), finger)

# ---- legs
def legext(pin, curl=False, stackh=1.35):
    chair(74, .66, seaty=.10, z=.58, front=.50); y = -.60; stack(y, stackh) if pin else R((0, y, .03), (0, y, .9), .034); x = .28; p = A(x, .30, .53); X((0, .22, .48), (x, .24, .48), .028); PX(p); f = A(x, .74, .46) if curl else A(x, .44, .17); X(p, f, .028); roller(f * A(0, 1, 1) + A(0, .0 if curl else .06, 0), .24, .062); GX((.24, .0, .46), (.24, .20, .58))
    if curl: R((x, .30, .53), (x, .24, .84), .026); roller((0, .24, .80), .24, .055)
    if not pin: R(p, p + A(.02, -.10, -.22), .03); horn(p + A(.02, -.10, -.22), 1, 2, .19)
def lyingcurl(pin):
    box((0, .30, .60), (.38, .74, .08), rx=-8, bev=.035); box((0, -.22, .61), (.38, .34, .08), rx=10, bev=.035); [R((0, yy, .03), (0, yy, .56), .036) for yy in (-.20, .48)]; base(-.45, .95); stack(.95, 1.35) if pin else None; p = A(.28, -.38, .58); X((0, -.20, .50), (.28, -.38, .52), .028); PX(p); X(p, (.28, -.84, .66), .028); roller((0, -.84, .72), .24, .062); GX((.26, .52, .40), (.26, .74, .46)); R((-.26, .52, .40), (.26, .52, .40), .024)
    if not pin: R(p, p + A(.02, -.06, -.20), .03); horn(p + A(.02, -.06, -.20), 1, 2, .19)
def standcurl(pin):
    base(-.30, .60, .34); y = .60; stack(y, 1.55) if pin else R((0, y, .03), (0, y, 1.25), .038); R((0, y, 1.14), (0, .18, 1.10), .032); box((0, .14, 1.06), (.34, .08, .30)); R((0, y, .66), (0, .18, .66), .032); box((0, .14, .66), (.38, .08, .20)); M2(lambda s: grip((s * .22, .30, 1.10), (s * .22, .06, 1.16))); R((-.22, .30, 1.10), (.22, .30, 1.10), .024); footplate((0, -.02, .08), (.60, .34, .03)); p = A(.26, .18, .56); R((0, .3, .62), p, .028); pivot(p); R(p, (.26, -.10, .20), .028); roller((.13, -.12, .20), .13, .06)
    if not pin: R(p, p + A(.02, .18, -.06), .028); horn(p + A(.02, .18, -.06), 1, 2, .18)
for p, n in ((1, 'pin'), (0, 'plate')):
    K(f'{n}-loaded_leg_extension_machine', FRONT, lambda p=p: legext(p)); K(f'seated_{n}-loaded_leg_curl_machine', FRONT, lambda p=p: legext(p, True)); K(f'lying_{n}-loaded_leg_curl_machine', (118 if p else 62, 18), lambda p=p: lyingcurl(p)); K(f'standing_{n}-loaded_leg_curl_machine', (128, 16), lambda p=p: standcurl(p))
def pinpress():
    back(-.20, .50, 52, .80, .36); seat(.02, .48, .40, .40); base(-.75, 1.15, .36); R((0, -.50, .86), (0, -.62, .04), .034); X((.16, -.75, .22), (.16, 1.05, .22), .022, 'metal'); R((0, .90, .05), (0, .90, .80), .036); R((-.28, .92, .98), (.28, .92, .98), .030); footplate((0, .86, .98), (.66, .05, .56), 8); stack(1.15, 1.60); GX((.27, -.06, .46), (.27, .16, .56)); R((-.27, .02, .44), (.27, .02, .44), .022)
K('pin-loaded_leg_press_machine', (62, 16), pinpress)
def rails(y0, z0, y1, z1, x=.34, r=.032): X((x, y0, z0), (x, y1, z1), r)
def platepress():
    back(-.34, .34, 38, .80, .40); box((0, -.14, .32), (.40, .40, .08), rx=-12, bev=.035); base(-1.0, 1.25, .46); R((0, -.86, .78), (0, -.95, .04), .034); R((0, -.16, .28), (0, -.16, .04), .034); rails(-.10, .20, 1.15, 1.45, .40); X((.40, 1.15, 1.45), (.40, 1.25, .03), .034); R((-.40, 1.15, 1.45), (.40, 1.15, 1.45), .032); X((.40, -.10, .20), (.40, -.10, .03), .032); X((.0, -.10, .035), (.40, -.10, .035)); c = A(0, .62, 1.06); k.box(c + A(0, -.04, .04), (.68, .05, .56), 'frame', np.stack([A(1, 0, 0), U(A(0, 1, 1)), U(A(0, -1, 1))], 1), .012); R((-.46, .68, 1.0), (.46, .68, 1.0), .036); HX((.45, .70, 1.0), n=2, r=.225); GX((.30, -.26, .36), (.30, -.04, .36))
K('plate-loaded_leg_press_machine', (132, 26), platepress)
def hack():
    base(-1.05, .55, .42); rails(-.95, 1.55, .30, .22, .36); X((.36, -.95, 1.55), (.36, -1.05, .03), .034); R((-.36, -.95, 1.55), (.36, -.95, 1.55), .032); n = U(A(0, 1.33, 1.25)); d = U(A(0, -1.25, 1.33)); Rm = np.stack([A(1, 0, 0), d, n], 1); c = A(0, -.42, .99); k.box(c + n * .05, (.36, .80, .08), 'pad', Rm, .035); R(c + A(-.36, 0, 0), c + A(.36, 0, 0), .03); q = c + d * .36; M2(lambda s: k.box(q + A(s * .16, 0, 0) + n * .18, (.11, .09, .24), 'pad', Rm, .035)); M2(lambda s: grip(q + A(s * .25, 0, 0) + n * .10, q + A(s * .25, 0, 0) + n * .30)); R(q + A(-.25, 0, 0) + n * .06, q + A(.25, 0, 0) + n * .06, .024); HX(c - d * .22 + A(.36, 0, 0), n=2, r=.21); k.box(A(0, .34, .22), (.66, .52, .04), 'frame', np.stack([A(1, 0, 0), U(A(0, 1, .55)), U(A(0, -.55, 1))], 1), .012)
K('hack_squat_machine', SIDE, hack)
def shoulderpads(c, n, Rm): M2(lambda s: k.box(c + A(s * .15, 0, 0), (.11, .26, .09), 'pad', Rm, .04))
def vsquat():
    base(-.95, .60, .44); X((.40, -.95, .03), (.40, -.95, .78), .036); R((-.40, -.95, .78), (.40, -.95, .78), .034); PX((.40, -.95, .78)); TX([(.40, -.95, .78), (.40, -.30, 1.50), (.40, -.05, 1.52)], .034); R((-.40, -.30, 1.50), (.40, -.30, 1.50), .030); box((0, -.24, 1.20), (.34, .08, .66), rx=8); R((0, -.30, 1.5), (0, -.28, .95), .03); M2(lambda s: box((s * .15, -.10, 1.55), (.11, .30, .09), bev=.04)); GX((.40, -.05, 1.52), (.27, .04, 1.46)); HX((.41, -.62, 1.15), n=2, r=.21); k.box(A(0, .20, .16), (.66, .62, .04), 'frame', np.stack([A(1, 0, 0), U(A(0, 1, -.28)), U(A(0, .28, 1))], 1), .012)
K('v-squat_machine', SIDE, vsquat)
def pendulum():
    base(-.95, .60, .44); X((.38, -.95, .03), (.38, -.55, 1.90), .038); R((-.38, -.55, 1.90), (.38, -.55, 1.90), .036); X((.38, -.60, 1.6), (.38, -.1, .03), .030); PX((.38, -.55, 1.90)); X((.26, -.55, 1.90), (.20, -.16, 1.02), .032); R((-.26, -.55, 1.9), (.26, -.55, 1.9), .030); X((.26, -.55, 1.90), (.26, -.95, 2.15), .032); R((-.26, -.95, 2.15), (.26, -.95, 2.15), .03); HX((.26, -.95, 2.15), n=2, r=.21); box((0, -.16, 1.06), (.34, .08, .78), rx=16); M2(lambda s: box((s * .15, -.10, 1.42), (.11, .28, .09), rx=16, bev=.04)); M2(lambda s: grip((s * .27, .0, 1.30), (s * .27, .14, 1.42))); R((-.27, -.06, 1.30), (.27, -.06, 1.30), .022); k.box(A(0, .36, .20), (.64, .50, .04), 'frame', np.stack([A(1, 0, 0), U(A(0, 1, .35)), U(A(0, -.35, 1))], 1), .012)
K('pendulum_squat_machine', SIDE, pendulum)
def belt(c, a=.19, b=.13, w=.11): ribbon(ellipse(c, a, b), w, .022, 'plate')
def beltsquat(lever):
    M2(lambda s: box((s * .36, .05, .20), (.34, .78, .05), 'frame', bev=.012)); X((.36, -.28, .03), (.36, -.28, .18), .03); X((.36, .38, .03), (.36, .38, .18), .03); X((.50, .38, .18), (.50, .46, 1.16), .034); R((-.50, .46, 1.16), (.50, .46, 1.16), .030); GX((.34, .46, 1.16), (.34, .26, 1.16), .024); belt((0, .02, .98))
    if lever: R((-.52, -.75, .035), (.52, -.75, .035)); X((.2, -.75, .035), (.2, -.28, .035)); R((0, -.75, .03), (0, -.75, .22), .038); pivot((0, -.75, .24), .09); R((0, -.75, .24), (0, .55, .30), .036); HX((0.0, .62, .30), n=2, r=.19, stub=.06); R((0, .5, .3), (0, .66, .3), .034); chain((0, .12, .92), (0, .05, .34), 9, .020, .007)
    else: R((-.36, -.75, .035), (.36, -.75, .035)); R((0, -.75, .035), (0, .2, .035)); X((.17, -.75, .03), (.17, -.75, 1.20), .032); R((-.17, -.75, 1.20), (.17, -.75, 1.20), .030); R((-.17, -.75, .56), (.17, -.75, .56), .032); HX((.17, -.75, .56), n=2, r=.20); pulley((0, .02, .12)); wire((0, .02, .16), (0, .06, .92)); wire((0, -.02, .08), (0, -.72, .08)); wire((0, -.75, .58), (0, -.75, 1.18))
K('lever-arm_belt_squat_machine', (38, 20), lambda: beltsquat(True)); K('pulley_belt_squat_machine', (38, 20), lambda: beltsquat(False))
def seatcalf(pin):
    base(-.25, .95); seat(-.02, .46); R((-.26, .46, .12), (.26, .46, .12), .042, 'plate'); R((0, .46, .03), (0, .46, .12), .03); z = .66; yb = .95; stack(yb, 1.30) if pin else None; M2(lambda s: box((s * .14, .30, z), (.20, .15, .10), bev=.045)); R((-.2, .32, z + .06), (.2, .32, z + .06), .026); p = A(0, .62, z + .06); R((0, .32, z + .06), (0, .95 if pin else .90, z + .08), .034); R((0, .62, .03), p, .034); pivot(p, .06); R((0, .36, z + .06), (0, .42, z + .30), .024); grip((-.18, .42, z + .30), (.18, .42, z + .30))
    if not pin: HX((0, .88, z + .08), n=2, r=.19, stub=.05)
def standcalf(pin):
    y = -.55; base(y, .45, .38); zt = 1.62; stack(y, 1.85) if pin else R((0, y, .03), (0, y, zt), .040); p = A(.26, y + .05, zt - .02); R((-.26, y, zt), (.26, y, zt), .034); PX(p); X(p, (.26, .10, zt + .04), .032); M2(lambda s: box((s * .17, .0, zt - .05), (.13, .34, .10), bev=.045)); M2(lambda s: R((s * .26, .10, zt + .04), (s * .17, .10, zt + .02), .024)); M2(lambda s: grip((s * .26, .10, zt + .04), (s * .26, .24, zt - .06))); prism([(-.02, .03), (.34, .03), (.34, .10), (.08, .18), (-.02, .18)], -.28, .28, 'plate')
    if not pin: HX((.27, -.24, zt + .01), n=2, r=.20)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'seated_{n}-loaded_calf_raise_machine', FRONT, lambda p=p: seatcalf(p)); K(f'standing_{n}-loaded_calf_raise_machine', FRONT, lambda p=p: standcalf(p))
def donkey():
    base(-.55, .85, .38); prism([(-.34, .03), (.0, .03), (.0, .18), (-.14, .18), (-.34, .10)], -.28, .28, 'plate'); R((0, .70, .03), (0, .70, .98), .038); box((0, .66, 1.02), (.50, .26, .08), bev=.035); grip((-.25, .88, .96), (.25, .88, .96)); R((0, .70, .93), (0, .88, .96), .026); R((0, -.55, .03), (0, -.55, 1.06), .038); pivot((0, -.55, 1.08), .10); X((.08, -.55, 1.08), (.24, -.02, 1.16), .030); R((-.24, -.02, 1.16), (.24, -.02, 1.16), .028); box((0, -.02, 1.09), (.36, .24, .09), bev=.04); HX((.17, -.24, 1.13), n=2, r=.19, stub=.08)
K('plate-loaded_donkey_calf_raise_machine', (60, 16), donkey)
def hips(pin, kind):
    chair(76, .68, seaty=.06, front=.55); y = -.60; stack(y, 1.35) if pin else R((0, y, .03), (0, y, .9), .034); R((0, .30, .03), (0, .30, .36), .036); R((-.12, .30, .36), (.12, .30, .36), .05, 'hub'); wide = kind != 'ab'; x = .30 if wide else .19; GX((.25, -.06, .46), (.25, .14, .60))
    def leg(s): e = A(s * (x + .06), .64, .40); T([(s * .10, .30, .36), (s * (x + .04), .46, .36), e], .030); R(e, e + A(0, 0, .26), .024); q = e + A(0, -.10, .22); off = {'ad': -1, 'ab': 1}.get(kind, 0); [box(q + A(s * o * .075, 0, 0), (.07, .28, .20), rz=-s * 14, bev=.03) for o in ((off,) if off else (-1, 1))]; R(e, e + A(0, .06, -.24), .022); grip(e + A(-s * .09, .06, -.24), e + A(s * .09, .06, -.24), .022)
    M2(leg)
    if not pin: TX([(.12, .30, .36), (.34, .10, .30), (.44, .02, .30)], .026); HX((.42, .02, .30), n=1, r=.18, stub=.03)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'seated_{n}-loaded_hip_abduction_machine', (28, 20), lambda p=p: hips(p, 'ab')); K(f'seated_{n}-loaded_hip_adduction_machine', (28, 20), lambda p=p: hips(p, 'ad')); K(f'seated_{n}-loaded_hip_abduction_adduction_combo_machine', (28, 20), lambda p=p: hips(p, 'both'))
def thrust(pin, top=False):
    base(-.62, .85, .46); box((0, -.42, .46), (.74, .28, .16), bev=.05); X((.28, -.42, .40), (.28, -.42, .03), .032); R((-.28, -.42, .035), (.28, -.42, .035), .03); footplate((0, .66, .07), (.72, .36, .03)); zt = .62 if top else .30; p = A(.50, -.56 if not top else -.50, .30); X((.50, p[1], .03), p, .034); R((-.50, p[1], .035), (.50, p[1], .035)); PX(p); e = A(.50, .24, zt); X(p, e, .032); R(e * A(-1, 1, 1), e, .022, 'metal'); roller(e * A(0, 1, 1), .24, .068); stack(-1.0, 1.30) if pin else None
    if pin: R((0, -1., .035), (0, -.6, .035), .035)
    else: HX(e + A(0, 0, 0), n=2, r=.21, stub=.04)
    if top: X((.50, .60, .03), (.50, .60, .84), .032); M2(lambda s: R((s * .50, .60, .52), (s * .50, .24 + .05, .52), .024))
K('pin-loaded_hip_thrust_machine', (56, 18), lambda: thrust(1)); K('plate-loaded_hip_thrust_machine_starting_from_the_bottom', (56, 18), lambda: thrust(0)); K('plate-loaded_hip_thrust_machine_starting_from_the_top', (56, 18), lambda: thrust(0, True))
def kickstand(pin):
    base(-.35, .65, .36); y = .65; stack(y, 1.60) if pin else R((0, y, .03), (0, y, 1.30), .040); R((0, y, 1.16), (0, .30, 1.16), .032); box((0, .26, 1.14), (.34, .08, .34)); M2(lambda s: grip((s * .24, .30, 1.22), (s * .24, .12, 1.36))); R((-.24, .32, 1.22), (.24, .32, 1.22), .024); p = A(.24, .40, .92); R((0, y, .92), p, .030); pivot(p); T([p, (.24, .06, .40), (.24, -.16, .30)], .030); k.box(A(.13, -.20, .28), (.20, .04, .30), 'frame', np.stack([A(1, 0, 0), U(A(0, 1, .5)), U(A(0, -.5, 1))], 1), .012); footplate((-.14, .0, .08), (.26, .44, .03))
    if not pin: horn(A(.25, .26, .70), 1, 2, .19)
def kickkneel(pin):
    base(-.40, .90, .34); box((-.02, .10, .52), (.46, .44, .08), bev=.035); R((0, .10, .03), (0, .10, .48), .036); box((0, .52, .86), (.34, .30, .08), rx=10, bev=.035); R((0, .56, .03), (0, .56, .82), .034); M2(lambda s: grip((s * .17, .80, .84), (s * .17, .66, .98))); R((-.17, .80, .84), (.17, .80, .84), .024); R((0, .56, .80), (0, .80, .84), .024); stack(.95, 1.35) if pin else None; p = A(.34, .16, .70); R((0, .18, .44), (.34, .16, .44), .03); R((.34, .16, .44), p, .03); pivot(p); T([p, (.34, -.30, .46), (.34, -.50, .44)], .030); k.box(A(.20, -.54, .46), (.24, .04, .30), 'frame', np.eye(3), .012)
    if not pin: horn(A(.35, -.10, .57), 1, 2, .19)
for p, n in ((1, 'pin'), (0, 'plate')): K(f'standing_{n}-loaded_glute_kickback_machine', (62, 16), lambda p=p: kickstand(p)); K(f'kneeling_{n}-loaded_glute_kickback_machine', (66, 18), lambda p=p: kickkneel(p))
def multihip():
    y = -.42; stack(y, 1.60); base(y, .45, .40); footplate((0, .20, .12), (.62, .50, .05)); R((0, y + .10, .95), (0, y + .24, .95), .14, 'hub'); p = A(0, y + .26, .95); T([p, (.26, y + .28, .80), (.30, y + .28, .55)], .032); R((.30, y + .28, .55), (.30, .26, .55), .020, 'metal'); k.rod((.30, -.10, .55), (.30, .24, .55), .07, 'pad', .025); TX([(.20, y, 1.20), (.44, y + .10, 1.20), (.44, .30, 1.16)], .028); GX((.44, .04, 1.18), (.44, .30, 1.16), .026)
K('multi_hip_machine', (32, 14), multihip)

# ---- middle
def crunch(pin, kind):
    chair(84, .44 if kind == 'over' else .56); y = -.60; stack(y, 1.55) if pin else R((0, y, .03), (0, y, 1.15), .038); zt = 1.15; R((0, y, .80), (0, -.22, .80), .03); x = .36; roller((0, .52, .16), .20, .055); R((0, .45, .03), (0, .52, .14), .025)
    X((0, y, zt), (x, y, zt), .032); 
    if kind == 'chest': X((x, y, zt), (x, -.10, zt - .10), .030); PX((x, -.10, zt - .10)); TX([(x, -.10, zt - .10), (x, .22, zt + .08), (.0, .26, zt + .02)], .028); box((0, .18, zt - .02), (.40, .11, .20), bev=.045); GX((.20, .26, zt + .04), (.20, .34, zt + .14))
    elif kind == 'front': PX((x, y, zt)); TX([(x, y, zt), (x, -.20, zt + .28), (x, .10, zt + .20)], .030); M2(lambda s: box((s * .22, -.02, zt + .18), (.13, .30, .09), bev=.04)); M2(lambda s: grip((s * x, .10, zt + .20), (s * .16, .18, zt + .10), .024)); R((-x, -.20, zt + .28), (x, -.20, zt + .28), .026)
    else: PX((x, y, zt)); TX([(x, y, zt), (x, -.34, zt + .50), (x, -.06, zt + .56)], .030); R((-x, -.34, zt + .50), (x, -.34, zt + .50), .026); box((0, -.30, zt + .28), (.26, .09, .22), bev=.04); R((0, -.34, zt + .5), (0, -.32, zt + .28), .024); M2(lambda s: (R((s * x, -.08, zt + .56), (s * .20, -.06, zt + .56), .022), grip((s * .20, -.06, zt + .58), (s * .20, -.06, zt + .32), .024)))
    if not pin: HX((x, -.34, zt - .05), n=2, r=.19)
K('pin-loaded_abdominal_crunch_machine_with_chest_pad', FRONT, lambda: crunch(1, 'chest')); K('pin-loaded_abdominal_crunch_machine_with_front_handles', FRONT, lambda: crunch(1, 'front')); K('pin-loaded_abdominal_crunch_machine_with_overhead_handles', FRONT, lambda: crunch(1, 'over')); K('plate-loaded_abdominal_crunch_machine_with_chest_pad', FRONT, lambda: crunch(0, 'chest'))
def backext(pin, combo=False):
    base(-.70, .55, .34); seat(.02, .50); box((0, -.18, .66), (.34, .09, .24), bev=.04); R((0, -.22, .64), (0, -.40, .05), .03); y = -.70; stack(y, 1.50) if pin else R((0, y, .03), (0, y, .74), .038); x = .34; X((0, -.22, .58), (x, -.14, .58), .030) ; X((0, y, .70) if not pin else (.20, y, .70), (x, -.14, .58), .028); PX((x, -.14, .58)); TX([(x, -.14, .58), (x, -.14, 1.06), (.16, -.14, 1.12)], .030); roller((0, -.16, 1.12), .20, .078); footplate((0, .56, .20), (.50, .04, .30), 20)
    if combo: TX([(x, -.14, .95), (x, .18, 1.12), (.16, .22, 1.12)], .026); roller((0, .20, 1.12), .20, .070)
    if not pin: HX((x + .01, -.14, .84), n=2, r=.19)
K('pin-loaded_back_extension_machine', FRONT, lambda: backext(1)); K('plate-loaded_back_extension_machine', FRONT, lambda: backext(0)); K('plate-loaded_crunch_back_extension_combo_machine', FRONT, lambda: backext(0, True))
def turntable(c, r=.24): c = A(*c); k.rod(c, c + A(0, 0, .05), r, 'plate', .01, 96); k.rod(c - A(0, 0, .05), c, r * .7, 'hub', .004, 64)
def rotation(kind):
    y = -.62 if kind != 'kneel' else .62; stack(y, 1.60)
    if kind == 'kneel': base(-.35, .62); R((0, -.05, .03), (0, -.05, .30), .05); turntable((0, -.05, .32)); box((0, -.05, .42), (.46, .38, .08), bev=.035); M2(lambda s: box((s * .20, -.05, .53), (.07, .34, .16), bev=.03)); box((0, .32, 1.05), (.34, .09, .30), bev=.04); R((0, y, 1.05), (0, .36, 1.05), .034); TX([(.06, .44, 1.05), (.34, .40, 1.05), (.34, .18, 1.10)], .026); GX((.34, .32, 1.07), (.34, .14, 1.11), .025); return
    base(y, .45); R((0, .02, .03), (0, .02, .40), .05)
    if kind == 'lower': turntable((0, .02, .40)); box((0, .02, .50), (.42, .38, .08), bev=.035); M2(lambda s: box((s * .20, .18, .60), (.07, .28, .15), bev=.03)); box((0, -.34, 1.04), (.34, .09, .46), bev=.04); R((0, y, 1.04), (0, -.38, 1.04), .034); TX([(.10, -.42, 1.10), (.36, -.38, 1.10), (.36, .0, 1.02)], .026); GX((.36, -.16, 1.06), (.36, .02, 1.01), .025); return
    seat(.02, .48, post=False); roller((0, .40, .50), .18, .055); R((0, .45, .03), (0, .40, .48), .026); R((0, y, 1.60), (0, .02, 1.60), .036); R((0, .02, 1.54), (0, .02, 1.66), .10, 'hub')
    if kind == 'chest': TX([(0, .02, 1.56), (.34, .02, 1.50), (.34, .22, 1.16), (.12, .28, 1.08)], .028); box((0, .24, 1.06), (.34, .10, .30), bev=.045); box((0, -.20, 1.06), (.30, .09, .36), bev=.04); TX([(.0, -.02, 1.56), (.10, -.28, 1.45), (.10, -.25, 1.15)], .024); GX((.34, .16, 1.26), (.34, .27, 1.04), .025)
    else: box((0, -.20, .98), (.30, .09, .44), bev=.04); TX([(.0, -.02, 1.56), (.10, -.28, 1.45), (.10, -.25, 1.15)], .024); TX([(0, .02, 1.56), (.40, .02, 1.50), (.40, .06, 1.20)], .028); M2(lambda s: box((s * .36, .10, 1.10), (.09, .11, .36), bev=.04)); M2(lambda s: grip((s * .40, .06, 1.28), (s * .40, .24, 1.28), .024))
K('kneeling_lower_trunk_rotation_machine', BACK, lambda: rotation('kneel')); K('seated_lower_trunk_rotation_machine', (36, 16), lambda: rotation('lower')); K('upper_trunk_rotation_machine_with_chest_pad', (36, 14), lambda: rotation('chest')); K('upper_trunk_rotation_machine_with_arm_or_shoulder_pads', (36, 14), lambda: rotation('arms'))
def abcoaster():
    base(-.45, .80, .34); P = [(0, .74 - .0, .30), (0, .50, .30), (0, .10, .44), (0, -.22, .72), (0, -.36, 1.06)]; M2(lambda s: T([A(*p) + A(s * .10, 0, 0) for p in P], .028, 'frame', .30)); X((.10, .72, .30), (.10, .72, .03), .03); X((.10, -.36, 1.06), (.10, -.45, .03), .034); box((0, .40, .44), (.44, .30, .08), rx=-8, bev=.035); R((-.18, .40, .36), (.18, .40, .36), .03); HX((.12, .46, .33), n=1, r=.13, stub=.08); R((-.30, -.40, 1.10), (.30, -.40, 1.10), .028); X((.10, -.36, 1.06), (.10, -.40, 1.10), .03); M2(lambda s: box((s * .25, -.26, 1.14), (.11, .28, .07), bev=.03)); X((.25, -.40, 1.1), (.25, -.14, 1.1), .022); M2(lambda s: grip((s * .25, -.10, 1.10), (s * .25, -.08, 1.28), .024))
K('ab_coaster_machine', (62, 18), abcoaster)
def revhyper(kind):
    zt = 1.10; M2(lambda s: (R((s * .30, .45, .03), (s * .30, .45, zt - .06), .036), R((s * .30, -.25, .03), (s * .30, -.25, zt - .06), .036), R((s * .30, -.45, .035), (s * .30, .65, .035), .034), R((s * .30, -.25, zt - .07), (s * .30, .45, zt - .07), .032))); R((-.30, .45, .30), (.30, .45, .30), .03); R((-.30, .45, zt - .07), (.30, .45, zt - .07), .03); R((-.30, -.25, zt - .07), (.30, -.25, zt - .07), .03); box((0, .10, zt), (.48, .86, .10), bev=.04); TX([(.30, .45, .90), (.30, .66, .90), (.24, .66, 1.06)], .024); GX((.24, .66, .98), (.24, .66, 1.12), .024)
    p = A(0, -.12, zt - .10); e = A(0, -.34, .34)
    if kind == 'pin': stack(1.0, 1.35); R((-.3, 1.0, .035), (.3, 1.0, .035)); X((.3, .6, .035), (.3, 1.0, .035)); X(p + A(.22, 0, 0), e + A(.22, 0, 0), .028); roller(e, .24, .06)
    elif kind == 'side': X(p + A(.22, 0, 0), e + A(.22, 0, 0), .028); roller(e, .22, .06); HX((.24, -.28, .48), n=2, r=.20, stub=.16)
    else: R(p, e, .034); HX(e + A(0, .03, .10), n=2, r=.17, stub=.0); roller(e - A(0, .06, .10), .20, .055); R(e, e - A(0, .06, .10), .028)
K('pin-loaded_reverse_hyperextension_machine', (112, 14), lambda: revhyper('pin')); K('center_pendulum_reverse_hyperextension_machine', (140, 12), lambda: revhyper('center')); K('side_plate-loaded_reverse_hyperextension_machine', (128, 12), lambda: revhyper('side'))
def sled():
    X((.28, -.50, .05), (.28, .50, .05), .045); M2(lambda s: T([(s * .28, .48, .05), (s * .28, .62, .07), (s * .28, .70, .16)], .040)); [R((-.28, y, .08), (.28, y, .08), .034) for y in (-.40, 0, .42)]; R((0, 0, .08), (0, 0, .62), .030, 'metal'); [k.plate((0, 0, .16 + i * .062), (0, 0, 1), .225, .055) for i in range(4)]; X((.28, -.42, .08), (.28, -.42, 1.02), .030); X((.28, .40, .08), (.28, .40, 1.02), .030); GX((.28, -.42, .70), (.28, -.42, 1.03), .034); GX((.28, .40, .70), (.28, .40, 1.03), .034)
K('sled', (52, 20), sled)
def smith():
    zt = 2.10; X((.70, -.50, .035), (.70, .55, .035), .036); X((.70, -.32, .03), (.70, -.32, zt), .036); R((-.70, -.32, zt), (.70, -.32, zt), .036); R((-.70, -.50, .035), (.70, -.50, .035), .034); X((.62, .0, .03), (.62, .0, zt), .020, 'metal'); X((.70, -.32, zt), (.62, .0, zt), .030); R((-.62, 0, .05), (-.70, 0, .05), .03); X((.62, 0, .05), (.70, 0, .05), .03); R((-.90, .0, 1.22), (.90, .0, 1.22), .020, 'metal'); M2(lambda s: R((s * .62, 0, 1.16), (s * .62, 0, 1.28), .038, 'plate')); M2(lambda s: horn((s * .68, 0, 1.22), s, 2, .22)); M2(lambda s: [R((s * .70, -.32, z), (s * .70, -.26, z + .03), .012, 'metal') for z in np.arange(.5, 1.9, .2)])
K('smith_machine', (30, 12), smith)

# ---- bars
def sleeves(h, x0, r=.030, m='metal'): M2(lambda s: (R((s * x0, 0, 0), (s * h, 0, 0), r, m), R((s * (x0 - .02), 0, 0), (s * (x0 + .01), 0, 0), r * 1.6, 'plate')))
BAR = (38, 34)
def fixed(ez=False):  # a bar with its weights welded on
    def one(y, z, r):
        s = .24; P = [(-.40, y, z), (-s, y, z), (-.13, y + .05, z), (0, y, z), (.13, y + .05, z), (s, y, z), (.40, y, z)] if ez else [(-.40, y, z), (.40, y, z)]; T(P, .020, 'metal', .05); M2(lambda q: (k.rod((q * .33, y, z), (q * (.33 + r), y, z), r, 'plate', .014, 64), k.rod((q * (.33 + r), y, z), (q * (.335 + r), y, z), r * .45, 'hub', .002, 48)))
    one(0, 0, .135); one(-.36, .0, .105)
K('fixed_weight_straight_bar', BAR, fixed); K('fixed_weight_ez_bar', BAR, lambda: fixed(True))
K('barbell', BAR, lambda: (R((-.52, 0, 0), (.52, 0, 0), .024, 'metal'), X((.14, 0, 0), (.44, 0, 0), .026, 'hole'), sleeves(.84, .52, .042)))
K('axle_bar', BAR, lambda: (R((-.60, 0, 0), (.60, 0, 0), .040, 'plate'), sleeves(.92, .60, .040, 'plate')))
def ez(): T([(-.52, 0, 0), (-.30, 0, 0), (-.20, .10, 0), (-.07, 0, 0), (.07, 0, 0), (.20, .10, 0), (.30, 0, 0), (.52, 0, 0)], .021, 'metal', .05); sleeves(.78, .50, .034)
K('ez_bar', BAR, ez)
def swiss(): M2(lambda s: R((-.52, s * .13, 0), (.52, s * .13, 0), .024)); X((.52, -.13, 0), (.52, .13, 0), .024); M2(lambda s: [grip((s * (x + .05), -.12, 0), (s * (x - .01), .12, 0), .020) for x in (.12, .24, .38)]); sleeves(.88, .54, .034)
K('swiss_bar', BAR, swiss)
def trap(): T([(-.52, 0, 0), (-.30, .36, 0), (.30, .36, 0), (.52, 0, 0), (.30, -.36, 0), (-.30, -.36, 0)], .026, 'frame', .05, True); M2(lambda s: (T([(s * .30, -.33, 0), (s * .30, -.10, .15), (s * .30, .10, .15), (s * .30, .33, 0)], .022, 'frame', .05), grip((s * .30, -.10, .15), (s * .30, .10, .15), .027))); sleeves(.86, .53, .034)
K('trap_bar', BAR, trap)
def camsquat(): T([(-.56, 0, 0), (-.50, 0, 0), (-.50, 0, .36), (.50, 0, .36), (.50, 0, 0), (.56, 0, 0)], .027, 'frame', .06); X((.10, 0, .36), (.40, 0, .36), .029, 'plate'); sleeves(.88, .56, .034)
K('cambered_squat_bar', (34, 14), camsquat)
def cambench(): T([(-.56, 0, 0), (-.30, 0, 0), (-.20, 0, .15), (.20, 0, .15), (.30, 0, 0), (.56, 0, 0)], .024, 'metal', .07); X((.33, 0, 0), (.48, 0, 0), .026, 'plate'); sleeves(.88, .56, .034)
K('cambered_bench_bar', (30, 14), cambench)
def ssb(): R((-.50, 0, 0), (.50, 0, 0), .026); k.rod((-.14, 0, .01), (.14, 0, .01), .062, 'pad', .03); M2(lambda s: (T([(s * .12, 0, .01), (s * .12, .14, .03), (s * .12, .28, -.05)], .055, 'pad', .10), grip((s * .12, .28, -.05), (s * .12, .46, -.13), .020))); M2(lambda s: T([(s * .48, 0, 0), (s * .56, -.03, -.08), (s * .62, -.03, -.08)], .027, 'frame', .04)); M2(lambda s: (R((s * .62, -.03, -.08), (s * .90, -.03, -.08), .034, 'metal'), R((s * .60, -.03, -.08), (s * .63, -.03, -.08), .054, 'plate')))
K('safety_squat_bar', (34, 22), ssb)
def log():
    M2(lambda s: k.rod((s * .25, 0, 0), (s * .56, 0, 0), .135, 'plate', .02, 64)); M2(lambda s: k.rod((-.27, 0, s * .085), (.27, 0, s * .085), .05, 'plate', .01)); R((-.27, -.095, 0), (.27, -.095, 0), .04, 'plate'); R((-.27, .095, 0), (.27, .095, 0), .03, 'plate'); X((.13, -.09, 0), (.13, .09, 0), .020, 'hub'); M2(lambda s: R((s * .56, 0, 0), (s * .80, 0, 0), .032, 'metal')); M2(lambda s: k.rod((s * .55, 0, 0), (s * .567, 0, 0), .10, 'hub', .004, 64))
K('strongman_log', (34, 42), log)

# ---- free weights
def hexbell(c, ax, r, L, rz=0):
    c = A(*c); a = U(A(*ax)); R(c - a * L * .6, c + a * L * .6, .016, 'metal')
    for s in (1, -1): k.rod(c + s * a * L * .50, c + s * a * L * 1.05, r, 'plate', .012, 64); k.rod(c + s * a * L * 1.045, c + s * a * L * 1.07, r * .5, 'hub', .002, 48)
K('dumbbells', (42, 30), lambda: (hexbell((.0, .16, .075), (1, .25, 0), .075, .15), hexbell((.02, -.10, .060), (1, .25, 0), .060, .13), hexbell((.03, -.31, .047), (1, .25, 0), .047, .11)))
def kettle(c, r): c = A(*c); k.ball(c + A(0, 0, r), r, 'plate'); k.rod(c + A(0, 0, r * .04), c + A(0, 0, r * .5), r * .62, 'plate', .006, 64); w = r * .74; h = r * 1.62; T([c + A(-w * .8, 0, r * 1.3), c + A(-w * 1.05, 0, r + h * .78), c + A(-w * .6, 0, r + h * 1.05), c + A(w * .6, 0, r + h * 1.05), c + A(w * 1.05, 0, r + h * .78), c + A(w * .8, 0, r * 1.3)], r * .17, 'plate', r * .5); 
K('kettlebells', (28, 16), lambda: (kettle((-.17, -.10, 0), .115), kettle((.13, -.02, 0), .090), kettle((-.03, .17, 0), .065)))
def medball(c, r): c = A(*c); k.ball(c, r, 'plate'); [ring(c, U(A(*a)), r * 1.0, r * .022, 'hub') for a in ((1, .25, .3), (-.3, 1, .25), (.1, -.35, 1))]
K('medicine_ball', (35, 18), lambda: (medball((-.15, -.10, .17), .17), medball((.17, .0, .125), .125), medball((.0, .20, .09), .09)))
def bumper(x, r, t, y=0): c = A(x, y, r); k.rod(c - A(t / 2, 0, 0), c + A(t / 2, 0, 0), r, 'plate', .012, 128); M2(lambda s: (ring(c + A(s * t / 2, 0, 0), A(1., 0, 0), r * .80, .0045, 'hub'), k.rod(c + A(s * (t / 2 - .004), 0, 0), c + A(s * (t / 2 + .005), 0, 0), r * .30, 'hub', .003, 64), k.rod(c + A(s * (t / 2), 0, 0), c + A(s * (t / 2 + .007), 0, 0), r * .125, 'hole', .002, 48)))
K('bumper_plates', (52, 16), lambda: (bumper(-.16, .225, .10), bumper(-.03, .225, .075), bumper(.085, .225, .050), bumper(.18, .225, .032)))
def ironplate(x, r, t, y=0): k.plate((x, y, r), (1, 0, 0), r, t)
K('weight_plates', (52, 16), lambda: (ironplate(-.14, .225, .05), ironplate(.0, .175, .04, .06), ironplate(.12, .125, .032, .12), ironplate(.22, .085, .026, .17)))

# ---- bands and worn weights
def longband(y, z, w, L=.40): # a loop laid on its edge, pinched in the middle
    P = [A(L * np.cos(x), .075 * np.sin(x) * (1 - .45 * np.exp(-(np.cos(x) / .45)**2)), 0) + A(.10 * y, y, z) for x in np.linspace(0, 2 * np.pi, 97)[:-1]]; ribbon(P, w, .010, 'plate')
K('long_elastic_bands', (18, 34), lambda: (longband(-.21, .0, .060), longband(.0, .0, .036), longband(.19, .0, .018)))
def shortband(x, y, w, r=.13): ribbon(ellipse((x, y, w / 2), r * 1.15, r * .75), w, .009, 'plate')
K('short_elastic_bands', (25, 32), lambda: (shortband(-.16, -.14, .085), shortband(.14, -.05, .060), shortband(-.02, .18, .040)))
def cuff(c, r, w, rz=0):
    c = A(*c); ribbon(ellipse(c, r, r * .88, lo=.35, hi=2 * np.pi - .1), w, .030, 'plate', False)
    for a in np.arange(1.0, 5.9, .55): p = c + A(r * 1.13 * np.cos(a), r * .88 * 1.15 * np.sin(a), 0); box(p, (.030, .046, w * .74), 'pad', rz=np.degrees(np.arctan2(np.sin(a) * r, np.cos(a) * r * .88)), bev=.012)
    ribbon(ellipse(c, r * 1.17, r * 1.05, lo=.15, hi=1.0, n=20), w * .42, .010, 'hub', False)
K('ankle_weights', (75, 30), lambda: (cuff((0, -.13, .06), .078, .12), cuff((.02, .13, .06), .078, .12)))
def vest():
    a, b = .190, .125
    for lo, hi in ((.14 * np.pi, .86 * np.pi), (1.14 * np.pi, 1.86 * np.pi)): ribbon(ellipse((0, 0, .22), a, b, lo=lo, hi=hi, n=40), .40, .030, 'plate', False)
    M2(lambda s: [box((s * .188, 0, z), (.020, .20, .045), 'hub', bev=.008) for z in (.10, .20)]); M2(lambda s: ribbon(rounded([(s * .105, .110, .36), (s * .112, .095, .52), (s * .112, .0, .57), (s * .112, -.095, .52), (s * .105, -.110, .36)], .10), .085, .028, 'plate', False, (1, 0, 0)))
    for z in (.09, .19, .29):
        for x in (-.10, 0, .10): y = b * np.sqrt(1 - (x / a)**2) + .022; box((x, y, z), (.078, .030, .070), 'pad', rz=-np.degrees(np.arctan(b * x / (a * a * np.sqrt(1 - (x / a)**2)))), bev=.012)
K('weighted_vest', (28, 14), vest)

# ---- loadable accessories
def fatgrip(y, x=0): 
    c = A(x, y, 0); a = np.linspace(.30, 2 * np.pi - .30, 40); ro, ri = .034, .014; sec = [(ro * np.cos(t), ro * np.sin(t)) for t in a] + [(ri * np.cos(t), ri * np.sin(t)) for t in a[::-1]]; n = len(sec); v = [c + A(sx * .065, p[1], p[0]) for sx in (-1, 1) for p in sec]; mesh(v, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], 'plate', False, .002)
K('fat_grip_attachments', (48, 34), lambda: (fatgrip(.065), fatgrip(-.065, -.03), R((-.16, .065, 0), (.16, .065, 0), .0135, 'metal')))
def harness():
    ribbon(ellipse((0, 0, .0), .088, .105), .040, .010, 'plate'); ribbon([A(0, .105 * np.cos(x), .125 * np.sin(x)) for x in np.linspace(0, np.pi, 40)], .032, .010, 'plate', False, (1, 0, 0)); ribbon([A(.088 * np.cos(x), 0, .125 * np.sin(x)) for x in np.linspace(0, np.pi, 40)], .032, .010, 'plate', False, (0, 1, 0)); q = A(0, .10, -.24); M2(lambda s: (ring((s * .092, .02, -.028), A(1., 0, 0), .014, .004, 'metal'), chain((s * .092, .02, -.042), q, 11, .011, .0035))); k.plate(q + A(0, 0, -.095), (0, 1, 0), .095, .028); ring(q, A(1., 0, 0), .016, .004, 'metal')
K('head_harness', (40, 14), harness)
def dipbelt():
    P = [A(.175 * np.cos(x), .135 * np.sin(x), 0) for x in np.linspace(.62 * np.pi, 2.38 * np.pi, 60)]; ribbon(P, .095, .016, 'plate', False); e = [P[0], P[-1]]; q = A(0, .17, -.17); [ring(p + A(0, .012, 0), A(1., 0, 0), .020, .005, 'metal') for p in e]; [chain(p + A(0, .01, -.02), q, 9, .014, .0045) for p in e]; k.plate(q + A(0, 0, -.115), (0, 1, 0), .125, .036)
K('loadable_dip_pull-up_belt', (35, 22), dipbelt)
K('wrist_roller', (30, 16), lambda: (X((.045, 0, 0), (.20, 0, 0), .020, 'plate'), R((-.05, 0, 0), (.05, 0, 0), .015, 'metal'), R((-.018, 0, 0), (.018, 0, 0), .024, 'hub'), wire((0, .02, 0), (0, .02, -.24)), k.plate((0, .02, -.33), (0, 1, 0), .10, .032)))

# ---- benches, racks and stations
def bench(y0, y1, z=.46, w=.30): L = y1 - y0; box((0, (y0 + y1) / 2, z - .04), (w, L, .09), bev=.035); [(R((0, y, .03), (0, y, z - .07), .034), R((-.24, y, .03), (.24, y, .03), .032)) for y in (y0 + .16, y1 - .16)]; R((0, y0 + .16, .14), (0, y1 - .16, .14), .028)
def adjust(ang, hy=.0, L=.84, rx=0, z=.46): back(hy, z, ang, L); box((0, hy + .20, z - .04 + .02 * (rx < 0)), (.32, .36, .08), rx=rx, bev=.035); e = A(0, hy - np.cos(ang * D) * L * .6, z - .10 + np.sin(ang * D) * L * .6); R((0, hy + .36, .03), (0, hy - .70, .03), .034); R((0, hy + .14, .03), (0, hy + .10, z - .08), .034); R(e, (0, hy - .58, .05), .030); [R((-w, y, .03), (w, y, .03), .032) for y, w in ((hy + .36, .20), (hy - .70, .27))]
K('flat_bench', (52, 20), lambda: bench(-.60, .60)); K('adjustable_bench', (52, 16), lambda: adjust(52))
K('seated_bench', (52, 14), lambda: (back(-.10, .48, 84, .46), seat(.08, .48, post=False), R((0, .10, .03), (0, .10, .42), .036), R((0, -.18, .03), (0, -.19, .80), .032), base(-.28, .30, .26)))
def decline(): box((0, -.22, .46), (.30, .92, .08), rx=20, bev=.035); base(-.62, .62, .28); R((0, -.50, .03), (0, -.50, .32), .034); R((0, .24, .03), (0, .24, .58), .034); T([(0, .18, .56), (0, .46, .78)], .030); roller((0, .46, .80), .20, .058); T([(0, .24, .5), (0, .62, .40)], .028); roller((0, .64, .40), .20, .058)
K('decline_bench', (52, 18), decline)
def station(body, yb, zb, x=.56, hooks=True, bar=True): body(); X((x, yb, .03), (x, yb, zb + .10), .036); X((x, yb - .26, .03), (x, yb + .30, .03), .034); R((-x, yb, .26), (x, yb, .26), .030); X((x, yb, zb - .05), (x, yb + .10, zb - .03), .018, 'metal'); X((x, yb + .10, zb - .03), (x, yb + .10, zb + .04), .016, 'metal'); R((-1.0, yb + .05, zb), (1.0, yb + .05, zb), .020, 'metal'); M2(lambda s: horn((s * .70, yb + .05, zb), s, 1, .225))
K('flat_bench_press_station', (40, 20), lambda: station(lambda: bench(-.66, .56), -.62, 1.04)); K('incline_bench_press_station', (40, 16), lambda: station(lambda: adjust(36), -.72, 1.36)); K('decline_bench_press_station', (40, 20), lambda: station(decline, -.78, .86)); K('seated_overhead_press_station', (40, 14), lambda: station(lambda: (back(-.10, .48, 84, .76), seat(.08, .48), base(-.45, .36, .26), R((0, -.20, 1.0), (0, -.44, .05), .03)), -.42, 1.62))
def captain():
    y = -.30; X((.30, y, .03), (.30, y, 1.56), .036); X((.30, -.45, .035), (.30, .55, .035), .036); R((-.30, -.45, .035), (.30, -.45, .035), .034); R((-.30, y, .50), (.30, y, .50), .03); box((0, y + .06, 1.38), (.32, .08, .50)); R((-.30, y, 1.38), (.30, y, 1.38), .03); M2(lambda s: (R((s * .30, y, 1.10), (s * .30, .26, 1.10), .030), box((s * .30, .0, 1.16), (.12, .38, .07), bev=.03), grip((s * .30, .24, 1.10), (s * .30, .24, 1.28), .024)))
K('captains_chair', (36, 12), captain)
def ghd(): base(-.62, .62, .32); R((0, .30, .03), (0, .30, .84), .038); M2(lambda s: k.rod((s * .03, .30, .92), (s * .27, .30, .92), .15, 'pad', .05)); R((-.2, .30, .84), (.2, .30, .84), .03); R((0, -.50, .03), (0, -.50, .98), .038); R((0, -.50, .58), (0, .30, .58), .034); box((0, -.56, .90), (.44, .03, .40), 'frame'); [roller((0, -.40, z), .20, .056) for z in (1.02, .84)]; R((0, -.5, .93), (0, -.40, .93), .028); M2(lambda s: grip((s * .22, .46, .60), (s * .22, .62, .68))); R((-.22, .46, .60), (.22, .46, .60), .024); R((0, .3, .58), (0, .46, .60), .026)
K('glute_ham_developer', (60, 16), ghd)
K('hip_thrust_bench', (50, 18), lambda: (box((0, 0, .40), (.90, .32, .14), bev=.05), X((.30, 0, .03), (.30, 0, .34), .034), X((.30, -.26, .03), (.30, .26, .03), .034), R((-.30, 0, .10), (.30, 0, .10), .028)))
def multigrip(): zt = 2.1; X((.62, -.10, .03), (.62, -.10, zt), .038); X((.62, -.50, .035), (.62, .45, .035), .036); R((-.62, -.50, .035), (.62, -.50, .035), .034); R((-.62, -.10, zt), (.62, -.10, zt), .034); TX([(.62, -.10, zt), (.62, .26, zt)], .030); R((-.34, .26, zt), (.34, .26, zt), .024, 'plate'); M2(lambda s: (grip((s * .34, .26, zt), (s * .62, .26, zt), .028), [grip((s * x, -.10, zt), (s * x, .26, zt), .024) for x in (.12, .34)], T([(s * .62, .26, zt), (s * .80, .32, zt - .08)], .026, 'plate')))
K('multi-grip_pull-up_bar', (36, 30), multigrip)
K('nordic_hamstring_curl_bench', (62, 20), lambda: (box((0, .10, .36), (.42, .78, .09), bev=.035), base(-.52, .42, .28), [R((0, y, .03), (0, y, .32), .034) for y in (-.18, .36)], X((.20, -.46, .03), (.20, -.46, .56), .030), roller((0, -.46, .52), .19, .065), footplate((0, -.54, .20), (.40, .04, .24))))
K('parallel_bars', (48, 14), lambda: (M2(lambda s: (R((s * .30, -.40, 1.15), (s * .30, .40, 1.15), .030, 'plate'), [(R((s * .30, y, .03), (s * .30, y, 1.13), .036), R((s * .30 - .22, y, .03), (s * .30 + .22, y, .03), .032)) for y in (-.28, .28)])), R((-.30, -.28, .40), (.30, -.28, .40), .030), R((-.30, -.28, .03), (.30, -.28, .03), .030)))
def rack():
    zt = 2.10; x = .56; ys = (-.50, .45); M2(lambda s: [R((s * x, y, .03), (s * x, y, zt), .040) for y in ys]); [M2(lambda s: R((s * x, ys[0], z), (s * x, ys[1], z), .036)) for z in (.04, zt)]; [R((-x, y, zt), (x, y, zt), .034 if y < 0 else .024, 'frame' if y < 0 else 'plate') for y in ys]; R((-x, ys[0], .04), (x, ys[0], .04), .034); X((x, ys[0], .72), (x, ys[1], .72), .022, 'metal'); M2(lambda s: R((s * x, .45, 1.34), (s * x, .56, 1.36), .020, 'metal')); R((-1.02, .54, 1.40), (1.02, .54, 1.40), .020, 'metal'); M2(lambda s: horn((s * .70, .54, 1.40), s, 1, .225)); M2(lambda s: [R((s * x, .485, z), (s * x, .492, z), .012, 'hole') for z in np.arange(.3, 2.0, .12)])
K('power_rack', (34, 12), rack)
def preacherbench(): base(-.30, .50, .30); seat(-.06, .46); box((0, .30, .86), (.56, .38, .08), rx=-42, bev=.035); R((0, .34, .03), (0, .34, .80), .036); M2(lambda s: R((s * .20, .34, .62), (s * .20, .52, .74), .020, 'metal')); R((-.20, .34, .62), (.20, .34, .62), .026); R((0, -.06, .25), (0, .34, .25), .028)
K('preacher_curl_bench', (128, 18), preacherbench)
def roman(): base(-.62, .50, .30); T([(0, -.55, .10), (0, .20, .74)], .036); R((0, .08, .03), (0, .08, .62), .034); M2(lambda s: box((s * .12, .22, .84), (.19, .32, .10), rx=45, bev=.045)); footplate((0, -.52, .15), (.46, .28, .03), 35); [roller((0, -.34 + o, .40 + o * 0 + z), .19, .055) for o, z in ((-.06, .06), (.06, -.06))]; M2(lambda s: grip((s * .24, .26, .70), (s * .24, .42, .78))); R((-.24, .24, .69), (.24, .24, .69), .024)
K('roman_chair', (62, 16), roman)
K('seal_row_bench', (50, 16), lambda: (box((0, 0, .86), (.28, 1.40, .09), bev=.035), M2(lambda s: (X((.0, s * .56, .82), (.30, s * .60, .03), .034), R((-.25, s * .59, .24), (.25, s * .59, .24), .028))), R((0, -.58, .78), (0, .58, .78), .030)))
def stand(): X((.50, -.05, .03), (.50, -.05, 1.60), .038); X((.50, -.45, .035), (.50, .45, .035), .036); R((-.50, -.38, .035), (.50, -.38, .035), .034); R((-.50, -.05, .32), (.50, -.05, .32), .030); M2(lambda s: (R((s * .50, -.05, 1.34), (s * .50, .08, 1.36), .022, 'metal'), R((s * .50, .08, 1.36), (s * .50, .08, 1.44), .020, 'metal'))); R((-1.0, .03, 1.41), (1.0, .03, 1.41), .020, 'metal'); M2(lambda s: horn((s * .66, .03, 1.41), s, 1, .225))
K('squat_stand', (34, 12), stand)

# ---- accessories
K('ab_wheel', (38, 22), lambda: (R((-.20, 0, .1), (.20, 0, .1), .012, 'metal'), X((.06, 0, .1), (.20, 0, .1), .020, 'plate'), M2(lambda s: (k.rod((s * .004, 0, .1), (s * .034, 0, .1), .100, 'plate', .010, 96), k.rod((s * .032, 0, .1), (s * .038, 0, .1), .070, 'hub', .002, 64)))))
K('aerobic_steps', (40, 22), lambda: (box((0, 0, .21), (.98, .38, .07), 'plate', bev=.03), box((0, 0, .249), (.88, .29, .008), 'hub', bev=.003), M2(lambda s: [box((s * .34, 0, z), (.28, .40, .060), 'frame', bev=.015) for z in (.035, .105)])))
def bandanchor(): box((0, 0, 0), (.09, .05, .05), 'plate', bev=.012) ; ribbon(rounded([(.0, .0, .018), (.0, .09, .045), (.0, .30, .050), (.0, .345, .0), (.0, .30, -.050), (.0, .09, -.045), (.0, .0, -.018)], .05), .040, .012, 'frame', False, (1, 0, 0)); k.rod((-.075, 0, 0), (.075, 0, 0), .040, 'plate', .012, 64); T([(-.30, .335, .0), (-.10, .325, .0), (.10, .325, .0), (.30, .335, 0)], .019, 'plate', .05)
K('anchor_point_for_elastic_band', (55, 28), bandanchor)
def suspanchor(): box((0, 0, 0), (.20, .022, .11), 'plate', bev=.010); M2(lambda s: [k.rod((s * .078, .010, z), (s * .078, .016, z), .010, 'hub', .002) for z in (.035, -.035)]); T([(-.045, .008, .0), (-.045, .075, .0), (.045, .075, 0), (.045, .008, 0)], .010, 'metal', .035); T([(0, .050, .016), (-.026, .070, -.005), (-.026, .070, -.085), (0, .070, -.105), (.026, .070, -.085), (.026, .070, -.005)], .0065, 'hub', .02, True); ribbon(rounded([(0, .070, -.100), (0, .070, -.26)], .01), .034, .006, 'plate', False, (1, 0, 0)) ; ribbon(rounded([(0, .066, -.098), (0, .060, -.26)], .01), .034, .006, 'plate', False, (1, 0, 0))
K('anchor_point_for_suspension_trainer', (32, 18), suspanchor)
K('bench_press_board_block', (40, 24), lambda: ([box((0, 0, .02 + i * .042), (.34, .115, .038), 'plate' if i % 2 == 0 else 'hub', bev=.005) for i in range(3)], box((.235, 0, .02), (.15, .045, .036), 'plate', bev=.012)))
K('calf_raise_block', (40, 24), lambda: (prism([(-.17, 0), (.17, 0), (.17, .05), (.02, .14), (-.17, .14)], -.30, .30, 'plate', .012), [box((0, y, .1425), (.52, .020, .006), 'hub', bev=.002) for y in (-.13, -.085, -.04)]))
def cablecuff(): ribbon(ellipse((0, 0, 0), .068, .058), .085, .014, 'plate'); ribbon(ellipse((0, 0, 0), .080, .070, lo=-.6, hi=1.9, n=40), .034, .006, 'hub', False); ring((.0, .088, .0), A(1., 0, 0), .024, .005, 'metal'); T([(0, .104, 0), (.018, .125, 0), (.018, .18, 0), (0, .20, 0), (-.018, .18, 0), (-.018, .125, 0)], .0055, 'metal', .015, True)
K('cuff_cable_attachment', (52, 30), cablecuff)
K('deadlift_blocks', (38, 20), lambda: (M2(lambda s: [box((s * .50, 0, .05 + i * .095), (.42, .52, .088), 'frame' if i % 2 else 'plate', bev=.012) for i in range(3)]), R((-.95, 0, .52), (.95, 0, .52), .020, 'metal'), M2(lambda s: horn((s * .42, 0, .52), s, 1, .225))))
def ringstrap(s, z=0): x = s * .17; ring((x, 0, .115), U(A(.25 * s, 1., 0)), .105, .0155, 'hub'); ribbon(rounded([(x, -.006, .225), (x, -.006, .62)], .01), .036, .006, 'plate', False, (1, 0, 0)); ribbon(rounded([(x, .012, .225), (x, .012, .50), (x, .0, .52)], .01), .036, .006, 'plate', False, (1, 0, 0)); ribbon(rounded([(x, .014, .24), (x, .020, .215), (x, 0, .198), (x, -.020, .215), (x, -.008, .24)], .01), .036, .006, 'plate', False, (1, 0, 0)); box((x, 0, .50), (.048, .030, .050), 'metal', bev=.006)
K('gymnastics_rings', (18, 10), lambda: M2(ringstrap))
def landmine(): box((0, 0, .012), (.26, .26, .024), 'plate', bev=.006); k.rod((0, 0, .02), (0, 0, .07), .045, 'hub', .006); M2(lambda s: box((s * .052, .02, .11), (.014, .07, .10), 'frame', bev=.006)); R((-.07, .02, .12), (.07, .02, .12), .012, 'metal'); d = U(A(0, 1, .55)); p = A(0, .02, .12); R(p - d * .03, p + d * .24, .038, 'frame'); R(p + d * .20, p + d * .62, .027, 'metal'); R(p + d * .235, p + d * .25, .043, 'plate')
K('landmine_attachment_wall_corner', (52, 20), landmine)
def lm_handle(f): d = A(0, 1, 0); R((0, -.30, 0), (0, .30, 0), .025, 'metal'); R((0, -.07, 0), (0, .07, 0), .036, 'frame'); f()
K('neutral_grip_landmine_row_attachment', (48, 34), lambda: lm_handle(lambda: M2(lambda s: (T([(s * .02, .0, .03), (s * .13, .0, .05), (s * .13, .0, .05)], .015, 'frame', .03), grip((s * .13, -.085, .05), (s * .13, .085, .05), .020)))))
K('overhand_grip_landmine_attachment', (48, 34), lambda: lm_handle(lambda: (T([(-.34, -.05, .05), (-.14, 0, .05), (.14, 0, .05), (.34, -.05, .05)], .015, 'frame', .05), M2(lambda s: grip((s * .18, -.01, .05), (s * .345, -.0515, .05), .021)), R((0, 0, 0), (0, 0, .05), .022))))
def nordicstrap(): box((0, 0, .0), (.30, .09, .075), 'pad', bev=.035); M2(lambda s: ribbon(rounded([(s * .09, .0, .046), (s * .09, .058, .030), (s * .09, .060, -.03), (s * .09, .10, -.055), (s * .09, .34, -.055)], .03), .040, .007, 'plate', False, (1, 0, 0))); k.rod((-.15, .36, -.055), (.15, .36, -.055), .022, 'plate', .008); M2(lambda s: box((s * .09, .20, -.048), (.056, .034, .014), 'metal', bev=.004))
K('nordic_hamstring_curl_strap', (40, 32), nordicstrap)
def plyo(c, w, d, h): c = A(*c); prism([(-d / 2, 0), (d / 2, 0), (d * .40, h), (-d * .40, h)], c[0] - w / 2, c[0] + w / 2, 'plate', .012) if c[1] == 0 else None
def plyos():
    def one(x, y, s, h, m): box((x, y, h / 2), (s, s, h), m, bev=.014); box((x, y, h + .002), (s * .82, s * .82, .008), 'hub', bev=.003); box((x + s / 2, y, h * .70), (.006, s * .30, .035), 'hole', bev=.002); box((x, y + s / 2, h * .70), (s * .30, .006, .035), 'hole', bev=.002)
    one(-.30, -.25, .52, .62, 'plate'); one(.22, .0, .46, .44, 'plate'); one(.02, .48, .40, .28, 'plate')
K('plyometric_boxes', (48, 24), plyos)
K('pull_up_bar', (30, 10), lambda: (T([(-.56, .20, 0), (-.42, .32, .04), (.42, .32, .04), (.56, .20, 0)], .022, 'metal', .06), M2(lambda s: (R((s * .36, 0, .04), (s * .36, .32, .04), .024), R((s * .36, .02, -.26), (s * .36, .27, .03), .020), box((s * .36, 0, -.08), (.07, .025, .44), 'plate', bev=.008), grip((s * .43, .315, .038), (s * .565, .195, -.001), .029), grip((s * .14, .32, .04), (s * .30, .32, .04), .029))), R((-.36, 0, .04), (.36, 0, .04), .022)))
def pushup(x): T([(x, -.085, .01), (x, -.060, .115), (x, .060, .115), (x, .085, .01)], .012, 'frame', .03); grip((x, -.055, .115), (x, .055, .115), .019); M2(lambda s: k.rod((x - .055, s * .085, .012), (x + .055, s * .085, .012), .013, 'plate', .006))
K('push_up_handles', (42, 24), lambda: M2(lambda s: pushup(s * .13)))
K('slant_board', (48, 22), lambda: (prism([(-.20, 0), (.20, 0), (.20, .012), (-.20, .17)], -.23, .23, 'plate', .008), [k.box(A(0, y, .012 + (.20 - y) * .395 + .006), (.40, .016, .006), 'hub', np.stack([A(1, 0, 0), U(A(0, 1, -.395)), U(A(0, .395, 1))], 1), .002) for y in np.arange(-.15, .17, .05)]))
def slingshot(): M2(lambda s: ribbon(ellipse((s * .17, 0, 0), .072, .062), .13, .012, 'plate')); box((0, .045, 0), (.24, .014, .11), 'pad', bev=.006); [box((0, .054, z), (.22, .004, .008), 'hub', bev=.001) for z in (.035, -.035)]
K('slingshot', (25, 32), slingshot)
K('split_squat_roller_stand', (45, 14), lambda: (R((0, 0, .03), (0, 0, .44), .034), R((0, -.24, .03), (0, .24, .03), .032), R((-.26, 0, .03), (.26, 0, .03), .032), R((0, 0, .44), (0, 0, .46), .05, 'hub'), roller((0, 0, .50), .22, .062)))
K('squat_box', (45, 24), lambda: (box((0, 0, .41), (.46, .46, .08), bev=.03), [R((x, y, .03), (x * .9, y * .9, .38), .026) for x in (.20, -.20) for y in (.20, -.20)], [(R((x, -.20, .12), (x, .20, .12), .020), R((-.20, x, .12), (.20, x, .12), .020)) for x in (.19, -.19)]))
def swissball(): r = .32; k.ball((0, 0, r), r, 'pad'); [ring((0, 0, r + r * np.sin(a)), A(0, 0, 1.), r * np.cos(a) + .001, .004, 'hub') for a in np.radians((-36, -18, 0, 18, 36, 54))]
K('stability_ball', (35, 20), swissball)
K('staircase', (118, 18), lambda: (prism([(-.60, 0)] + [p for i in range(5) for p in ((-.60 + i * .24, (i + 1) * .17), (-.60 + (i + 1) * .24, (i + 1) * .17))] + [(.60, 0)], -.38, .38, 'plate', .008), [box((0, -.60 + i * .24 + .03, (i + 1) * .17 + .002), (.74, .035, .008), 'hub', bev=.002) for i in range(5)], M2(lambda s: (T([(s * .36, -.52, .17), (s * .36, -.52, 1.02), (s * .36, .52, 1.72), (s * .36, .52, .85)], .024, 'frame', .08)))))
def suspension():
    T([(0, 0, .60), (.016, 0, .58), (.016, 0, .52), (0, 0, .50), (-.016, 0, .52), (-.016, 0, .58)], .006, 'metal', .012, True); ribbon([(0, 0, .505), (0, 0, .40)], .030, .008, 'plate', False, (1, 0, 0)); box((0, 0, .39), (.050, .020, .034), 'metal', bev=.006)
    def side(s): a, b = A(s * .01, 0, .38), A(s * .16, 0, .12); d = U(b - a); ribbon([a, b], .026, .007, 'plate', False, tuple(U(np.cross(d, A(0, 1, 0))))); box(a + (b - a) * .55, (.040, .020, .034), 'metal', ry=-s * 30, bev=.005); q = A(s * .16, 0, .12); T([q, q + A(-.065, 0, -.09), q + A(.065, 0, -.09)], .0065, 'plate', .012, True); k.rod(q + A(-.062, 0, -.09), q + A(.062, 0, -.09), .017, 'pad', .006); T([q + A(-.05, .0, -.095), q + A(-.045, .0, -.19), q + A(.045, 0, -.19), q + A(.05, 0, -.095)], .0065, 'plate', .05)
    M2(side)
K('suspension_trainer', (20, 10), suspension)
def vbar(): T([(-.065, .10, 0), (-.065, -.02, 0), (0, -.11, .0), (.065, -.02, 0), (.065, .10, 0)], .013, 'frame', .03); GX((.065, -.01, 0), (.065, .12, 0), .019); R((-.065, .0, 0), (.065, .0, 0), .010); ring((0, -.135, 0), A(0, 0, 1.), .022, .007, 'metal')
K('v_bar_row_grip_attachment', (35, 46), vbar)
K('yoga_blocks', (42, 22), lambda: (box((0, 0, .04), (.23, .15, .078), 'plate', bev=.012), box((.01, .01, .118), (.23, .15, .076), 'pad', rz=14, bev=.012), box((-.20, .06, .115), (.078, .15, .23), 'frame', rz=-10, bev=.012)))
