"""The machines for legs, core and cardio."""
import numpy as np
from gear import *
from kit import Hinge, Slide, V, X, Y, Z, turn_x
from rig import J, unit
from solver import frame, rot
Rx = lambda deg: rot(X, deg)
def brace(m, a, b, w=52, h=52, n=Y): m.beam("frame", a, b, w, h, 8, n)
def moment(i, t=0):
    from motions import Context
    return Context(i, t)
def side_grips(k, y, z, x=262, back=90, down=60):
    """Two handles beside the seat."""
    m = k.fixed
    for s in (-1, 1): m.rod("steel", (s * x, y - 70, z), (s * x, y + back, z), 12, 2, 20); k.handle(m, (s * x, y, z), Y, 58, 15, 6); m.beam("frame", (s * x, y + back - 10, z + 14), (s * x, y + back - 10, down), 40, 40, 6, Y)
def grips_at(k, g, d, foot):
    """A handle along d on both sides, on a tube that comes up from `foot`."""
    m = k.fixed; d = unit(np.array(d, float))
    for s in (-1, 1): q = np.array(g, float) * [-s, 1, 1]; k.handle(m, q, d, 60, 15, 8); m.tube("steel", [q - d * 74, q - d * 110, np.array(foot, float) * [-s, 1, 1]], 14, 30, 18)
def sole(m, f, fp, size=(150, 300, 26), ahead=45, look="rubber"):
    """A plate under the sole of a foot whose ankle is at f."""
    T = Rx(fp); m.box(look, np.array(f, float) + T @ V(0, -ahead, -71 - size[2] / 2), size, 6, T)

# --- presses
def chair(k, hip, lean, y_front=-330, rails=300):
    """A seat and a back that leans far, on legs."""
    m = k.fixed; T = turn_x(-lean); u, n = T @ Z, T @ Y; h = V(0, *hip); c = h + n * 131 + u * 330
    k.pad(m, c, (340, 78, 740), T, side=1); q = h + V(0, -70, -135); S = Rx(-14); k.pad(m, q, (400, 360, 78), S, side=-1); b = c + n * 74; brace(m, b - u * 380, b + u * 300, 64, 54, n)
    brace(m, (0, b[1] + u[1] * 250, 40), b + u * 250, 60, 60); brace(m, (0, q[1], 40), q - Z * 70, 70, 70); m.beam("frame", (0, q[1] - 40, 36), (0, b[1] + u[1] * 250 + 40, 36), 66, 56, 9)
    for y in (q[1] - 20, b[1] + u[1] * 250): m.beam("frame", (-rails, y, 36), (rails, y, 36), 62, 56, 9); k.foot(m, (-rails + 20, y), (rails - 20, y))
def sled_press(S, f, low=False):
    def f_(k):
        chair(k, (0, 430), 50); m = k.fixed; n, u = V(0, -1, 1) / 2 ** .5, V(0, 1, 1) / 2 ** .5; f0 = np.array(f, float) * [0, 1, 1]; T = np.stack([X, u, n], 1)
        if low: f0 = f0 + u * 150 - n * 71
        c = f0 + n * 89 + u * 50; a = k.part("sled", c, lambda q: (c + S.way * q.t, np.eye(3)))
        a.box("frame", c, (640, 400, 34), 8, T); a.box("rubber", c - n * 20, (600, 372, 8), 3, T); [a.beam("frame", c + n * 50 + u * q - X * 385, c + n * 50 + u * q + X * 385, 60, 54, 8, u) for q in (-120, 120)]
        x = 400; o = lambda s, q: V(s * x, 0, 0) + c + n * q
        for s in (-1, 1):
            a.beam("frame", o(s, 50) - u * 165, o(s, 50) + u * 165, 76, 70, 9, n); a.box("frame", o(s, 0), (84, 86, 250), 10, T); a.rod("steel", o(s, 50) + X * s * 30, o(s, 50) + X * s * 42, 40, 3, 30); a.rod("steel", o(s, 50) + X * s * 40, o(s, 50) + X * s * 250, 24.5, 3, 28); k.sleeve("sled", o(s, 50) + X * s * 44, X * s, room=195)
            lo, hi = o(s, -560), o(s, 560); m.rod("steel", lo, hi, 24, 3, 26); m.rod("frame", lo - n * 30, lo + n * 10, 46, 5, 30); m.rod("frame", hi - n * 10, hi + n * 30, 46, 5, 30)
            m.beam("frame", (s * x, lo[1], 36), lo, 62, 70, 9, Y); m.beam("frame", (s * x, hi[1], 36), hi, 62, 70, 9, Y); m.beam("frame", (s * x, lo[1] + 60, 36), (s * x, hi[1] - 60, 36), 70, 60, 9); k.foot(m, (s * x, lo[1] + 30), (s * x, hi[1] - 30)); m.beam("frame", (s * x, 40, 36), (s * 290, 40, 36), 56, 50, 8)
        m.beam("frame", (-x, hi[1], 36), (x, hi[1], 36), 66, 58, 9); m.beam("frame", (-x, hi[1], hi[2] - 40), (x, hi[1], hi[2] - 40), 60, 60, 9); m.beam("frame", (-x, 40, 36), (x, 40, 36), 60, 52, 8); grips_at(k, (-290, 90, 400), (0, -.77, .64), (-290, 40, 60))
    return f_
def hack(S, p):
    def f(k):
        m = k.fixed; T = turn_x(p["pitch"]); u, n = T @ Z, T @ Y; h = V(0, p["hy"], p["hz"]); c = h + n * 131 + u * 290; a = k.part("sled", c, lambda q: (c + S.way * q.t, np.eye(3))); hand = np.array(p["h"], float)
        k.pad(a, c, (340, 78, 760), T, side=1); b = c + n * 86; [a.beam("frame", b + u * q - X * 290, b + u * q + X * 290, 60, 60, 8, u) for q in (-270, 250)]; a.beam("frame", b - u * 300, b + u * 400, 70, 50, 8, n)
        for s in (-1, 1):
            q = h + u * 600 + X * s * 122; k.roller(a, q - n * 90, q + n * 110, 46); a.beam("frame", q + n * 100, q + n * 205, 44, 44, 7); a.beam("frame", b + u * 325 + X * s * 20, b + u * 325 + X * s * 122, 50, 50, 7, u)
            g = hand * [-s, 1, 1]; d = unit(np.array(p["ha"], float)); k.handle(a, g, d, 62, 15, 10); a.tube("steel", [g - d * 76, g - d * 76 + n * 60, b + u * 325 + X * s * 200], 14, 40, 18); a.beam("frame", b + u * 325 + X * s * 100, b + u * 325 + X * s * 215, 50, 50, 7, u)
            for q in (-270, 250): a.box("frame", b + u * q + X * s * 290, (76, 84, 130), 10, T)
            e = b - u * 20 + X * s * 290; a.beam("frame", b - u * 270 + X * s * 318, b + u * 250 + X * s * 318, 30, 60, 6, n); a.rod("steel", e + X * s * 42, e + X * s * 54, 40, 3, 30); a.rod("steel", e + X * s * 52, e + X * s * 260, 24.5, 3, 28); k.sleeve("sled", e + X * s * 56, X * s, room=190)
            lo, hi = b - u * (b[2] - 70) / u[2] + X * s * 290, b + u * 420 + X * s * 290; m.rod("steel", lo, hi, 24, 3, 26); m.beam("frame", (s * 290, hi[1], 36), hi + Z * 20, 64, 74, 9, Y); m.beam("frame", (s * 290, -760, 36), (s * 290, hi[1] + 60, 36), 72, 62, 9); k.foot(m, (s * 290, -730), (s * 290, hi[1] + 30)); m.box("frame", lo - Z * 10, (80, 90, 60), 9)
        m.beam("frame", (-290, hi[1], hi[2] - 20), (290, hi[1], hi[2] - 20), 62, 62, 9); m.beam("frame", (-290, hi[1], 36), (290, hi[1], 36), 62, 56, 9)
        F = Rx(p["fp"]); q = V(0, *p["f"][1:]) + F @ V(0, -60, -71); m.box("rubber", q + F @ V(0, 0, -5), (520, 420, 10), 3, F); m.box("frame", q + F @ V(0, 0, -24), (560, 440, 28), 7, F); r = q + F @ V(0, -180, -30); m.beam("frame", (0, r[1], 36), r, 70, 60, 8, Y); m.beam("frame", (-290, r[1], 36), (290, r[1], 36), 60, 54, 8)
    return f
def horizontal_press(S, f):
    def f_(k):
        y0 = f[1] - 71; rail = y0 + S.way[1] - 120; seated(lean=18, front=rail - 40, lift=lambda c: .9 * abs(S.way[1]) * c.t)(k); m = k.fixed; z = 150; side_grips(k, -40, 420)
        a = k.part("sled", track=S.track); a.box("frame", (0, y0 - 24, f[2] + 50), (540, 30, 440), 8); a.box("rubber", (0, y0 - 5, f[2] + 50), (510, 10, 410), 3); [a.beam("frame", (s * 150, y0 - 60, f[2] + 50 - 190), (s * 150, y0 - 60, f[2] + 220), 50, 44, 7, Y) for s in (-1, 1)]; a.beam("frame", (-190, y0 - 62, f[2] - 120), (190, y0 - 62, f[2] - 120), 60, 60, 8)
        a.beam("frame", (0, y0 - 62, f[2] - 120), (0, y0 - 62, z + 20), 80, 70, 9, Y); a.box("frame", (0, y0 - 20, z), (150, 260, 110), 12); m.beam("frame", (0, -200, z), (0, rail, z), 80, 70, 9, X); m.beam("frame", (0, rail, 40), (0, rail, z), 70, 70, 9, Y); m.beam("frame", (0, -215, 40), (0, -215, z), 70, 70, 9, Y); m.beam("frame", (-W, -215, 40), (W, -215, 40), 60, 54, 8)
    return f_

# --- knees and hips
def knee_machine(name, h, side):
    """A lever on the axle of the knees, with a roller in front of the shins (1) or behind them (-1)."""
    def f(k):
        seated(hip_z=560, lean=12, front=-640, lift=wound(h, 210), feed=False)(k); m = k.fixed; c = moment(name); P = h.pivot; side_grips(k, -40, 505)
        m.beam("frame", (-W, P[1], 60), (-W, P[1], P[2] - 24), 54, 84, 9, Y); m.rod("frame", P - X * 302, P - X * 360, 52, 5, 36); m.rod("steel", P - X * 359, P - X * 366, 34, 2, 28, False)
        a = k.hinged("lever", h); a.rod("steel", P - X * 250, P - X * 320, 22, 3, 28); a.rod("frame", P - X * 246, P - X * 296, 50, 5, 36); k.cam(a, P - X * 236, X, 88, 18); r = c.point("shin", 288, 102 * side) * [0, 1, 1]; d = unit((r - P) * [0, 1, 1])
        a.tube("frame", [P - X * 271, P - X * 271 + d * np.linalg.norm(r - P) * .6, r - X * 271, r - X * 215], 21, 60, 22); k.roller(a, r - X * 212, r + X * 212, 46); a.rod("steel", r - X * 270, r + X * 226, 13, 2, 20)
        if side < 0:
            q = c.point("thigh", 318, 132) * [0, 1, 1]; k.roller(m, q - X * 212, q + X * 212, 46); m.rod("steel", q - X * W, q + X * 222, 14, 2, 20); m.beam("frame", (-W, q[1], P[2] - 60), q - X * W + Z * 30, 46, 60, 8, Y); m.beam("frame", (-W, P[1], P[2] - 90), (-W, q[1] + 20, P[2] - 90), 46, 50, 8)
        k.cable(lambda c: [(V(0, 434, 66), V(0, 434, 1123))])
    return f
def lying_curl(h):
    def f(k):
        m = k.fixed; P = h.pivot; c = moment("lying-leg-curl"); y = -1000; k.base(y - 170, P[1] + 90); k.tower(y, turn=180, lift=wound(h, 200), feed=False)
        k.pad(m, (0, -260, 398 - 38), (330, 600, 76), side=-1); k.pad(m, (0, 250, 446 - 38), (400, 340, 76), side=-1); m.beam("frame", (0, -520, 300), (0, 60, 300), 70, 54, 8); m.beam("frame", (0, 40, 300), (0, 110, 346), 70, 54, 8); m.beam("frame", (0, 90, 346), (0, 410, 346), 70, 50, 8)
        for q, z in ((-420, 300), (300, 340)): m.beam("frame", (0, q, 40), (0, q, z), 66, 66, 9, Y); m.beam("frame", (-W, q, 40), (W, q, 40), 60, 54, 8)
        m.beam("frame", (-W, P[1], 60), (-W, P[1], P[2] - 24), 54, 84, 9, Y); m.rod("frame", P - X * 302, P - X * 360, 52, 5, 36); a = k.hinged("lever", h); a.rod("steel", P - X * 250, P - X * 320, 22, 3, 28); a.rod("frame", P - X * 246, P - X * 296, 50, 5, 36); k.cam(a, P - X * 236, X, 84, 18)
        r = c.point("shin", 292, -102) * [0, 1, 1]; d = unit(r - P); a.tube("frame", [P - X * 271, P - X * 271 + d * 200, r - X * 271, r - X * 215], 21, 60, 22); k.roller(a, r - X * 212, r + X * 212, 46); a.rod("steel", r - X * 270, r + X * 226, 13, 2, 20)
        for s in (-1, 1): k.handle(m, (s * 235, -520, 300), Y, 60, 15, 8); m.tube("steel", [(s * 235, -448, 300), (s * 235, -400, 300), (s * 30, -400, 300)], 13, 30, 18)
    return f
def thrust(h):
    """A back cushion whose edge is the axle of two arms; a roller on them lies on the hips."""
    def f(k):
        m = k.fixed; P = h.pivot; c = moment("hip-thrust-machine"); r = c.moved("pelvis", (0, -235, 850)).g["R"] * [0, 1, 1]; x = 400
        k.pad(m, (0, P[1] + 130, P[2] - 38), (560, 290, 76), side=-1); m.beam("frame", (0, P[1] + 130, 40), (0, P[1] + 130, P[2] - 90), 90, 90, 10, Y)
        for s in (-1, 1): m.beam("frame", (s * x, P[1], 40), (s * x, P[1], P[2] + 10), 62, 84, 9, Y); m.beam("frame", (s * x, -760, 36), (s * x, P[1] + 300, 36), 72, 62, 9); k.foot(m, (s * x, -730), (s * x, P[1] + 270))
        for y in (P[1] + 130, P[1] + 270): m.beam("frame", (-x, y, 36), (x, y, 36), 64, 56, 9)
        a = k.hinged("arms", h); d = unit(r - P); L = np.linalg.norm(r - P); n = np.cross(d, X); n = n if n[2] > 0 else -n
        for s in (-1, 1):
            o = lambda q, w=0, e=0: P + X * s * (x + e) + d * q + n * w; m.rod("frame", o(0, 0, -36), o(0, 0, 36), 50, 5, 34); a.rod("steel", o(0, 0, 30), o(0, 0, 62), 24, 3, 28); a.rod("frame", o(0, 0, 40), o(0, 0, 84), 50, 5, 34); a.tube("frame", [o(0, 0, 62), o(L * .5, 30, 62), o(L, 0, 62), o(L + 130, 0, 62)], 23, 90, 22)
            a.rod("steel", o(L + 90, 0, 82), o(L + 90, 0, 94), 40, 3, 30); a.rod("steel", o(L + 90, 0, 92), o(L + 90, 0, 280), 24.5, 3, 28); k.sleeve("arms", o(L + 90, 0, 96), X * s, room=170)
        a.rod("steel", r - X * (x + 62), r + X * (x + 62), 14, 2, 24); k.roller(a, r - X * 215, r + X * 215, 42)
    return f
def thighs(h, p, side):
    """Cushions inside (1) or outside (-1) the thighs, on arms that turn under the hips."""
    def f(k):
        a0 = p["out"] - 2; seated(hip_z=500, lean=10, front=-560, lift=wound(h, 260), feed=False)(k); m = k.fixed; side_grips(k, -40, 430); z = 300; m.beam("frame", (-130, 0, z - 40), (130, 0, z - 40), 70, 50, 8)
        for n, s in S:
            H = h if s < 0 else h.mirrored(); a = k.hinged("arm" + n, H); T = rot(Z, a0 * s); q = lambda along, out, z_: V(s * 88, 0, z_) + T @ V(s * out, -along, 0); m.rod("frame", (s * 88, 0, z - 60), (s * 88, 0, z - 26), 44, 5, 30); a.rod("steel", (s * 88, 0, z - 40), (s * 88, 0, z + 30), 18, 3, 24)
            a.rod("frame", (s * 88, 0, z - 24), (s * 88, 0, z + 22), 42, 5, 32); w = -side * 104; a.tube("frame", [q(0, 0, z), q(200, 0, z), q(330, w, z), q(330, w, 420)], 20, 60, 20); k.pad(a, q(330, w, 500), (56, 190, 160), T, side=-side * s)
            b = np.array(p["f"]) * [-s, 1, 1]; T2 = T; c = b + T2 @ V(0, -45, -71 - 8); a.box("rubber", c, (130, 250, 14), 4, T2); e = b + T2 @ V(0, 20, -96); a.tube("frame", [q(330, w, z), q(330, w, e[2]), e], 16, 40, 18)
        k.cable(lambda c: [(V(0, 434, 66), V(0, 434, 1123))])
    return f
def kickback(h, f0):
    def f(k):
        m = k.fixed; P = h.pivot; y = -960; k.base(y - 170, 330); k.tower(y, turn=180, lift=wound(h, 260), feed=False); c = moment("glute-kickback-machine"); x = 345
        q, T = c.P["chest"] + c.R["chest"] @ (V(0, -262, 1130) - J["chest"]), c.R["chest"]; k.pad(m, q, (300, 72, 420), T, side=-1); b = q + T @ V(0, -60, 0); m.beam("frame", (0, b[1] - 40, 40), b + V(0, -40, 30), 76, 76, 9, Y); m.beam("frame", b, b + V(0, -60, 0), 60, 60, 8); m.beam("frame", (-W, b[1] - 40, 40), (W, b[1] - 40, 40), 62, 54, 8)
        g = c.g["R"]; 
        for s in (-1, 1): e = g * [-s, 1, 1]; k.handle(m, e, Z, 60, 15, 8); m.tube("steel", [e - Z * 72, e - Z * 120 + Y * 0, V(0, b[1] - 50, e[2] - 130)], 14, 40, 18)
        m.beam("frame", (-W, P[1], 60), (-W, P[1], P[2] - 24), 54, 84, 9, Y); m.rod("frame", P - X * 302, P - X * 360, 52, 5, 36); a = k.hinged("lever", h); a.rod("steel", P - X * 250, P - X * 320, 22, 3, 28); a.rod("frame", P - X * 246, P - X * 296, 50, 5, 36); k.cam(a, P - X * 236, X, 92, 18)
        F = Rx(8); o = np.array(f0, float) + F @ V(0, -35, -71 - 14); a.box("rubber", o, (170, 270, 14), 4, F); a.box("frame", o + F @ V(0, 0, -18), (180, 280, 22), 6, F); w = V(-271, o[1], o[2] - 34); a.tube("frame", [P - X * 271, P - X * 271 + (w - P + X * 271) * .6, w, o + F @ V(0, 0, -34)], 21, 60, 22)
    return f
def cuff_at(c, to): p = c.point("shin", 312); return p + unit(np.array(to, float) - p) * 74
def cuff(to):
    d = unit(J["ankle"] - J["knee"])
    def f(k):
        m = k.part("cuff", track=lambda c: (c.point("shin", 312), c.R["shinR"])); m.turned("rubber", -d * 34, d * 34, [(0, 34), (0, 47), (4, 51), (64, 51), (68, 47), (68, 34)], 30)
    return f
def stand_bar():
    """Uprights to hold on to."""
    def f(k):
        m = k.fixed
        for s in (-1, 1): m.beam("frame", (s * 330, -560, 40), (s * 330, -560, 1010), 54, 54, 8, Y); m.beam("frame", (s * 330, -700, 32), (s * 330, -330, 32), 60, 52, 9); k.foot(m, (s * 330, -675), (s * 330, -355)); k.handle(m, (s * 150, -560, 1120), Z, 62, 15, 8); m.tube("steel", [(s * 150, -560, 1050), (s * 150, -560, 1000), (s * 330, -560, 1000)], 14, 30, 18)
        m.beam("frame", (-330, -560, 1000), (330, -560, 1000), 50, 50, 8)
    return f

# --- calves
def calf_yoke(ball):
    def f(k):
        m = k.fixed; z0 = moment("standing-calf-raise").p["hz"]; y = 430; up = lambda c: c.p["hz"] - z0; top = 1820; column(k, V(0, y, 0), 0, up, top, "station"); c = moment("standing-calf-raise")
        m.box("frame", (0, ball[1] - 85, 40), (620, 190, 80), 10); m.box("rubber", (0, ball[1] - 80, ball[2] - 9), (600, 175, 18), 6); [m.beam("frame", (s * 260, ball[1] - 150, 32), (s * 260, y, 32), 60, 52, 9) for s in (-1, 1)]
        a = k.part("yoke", track=lambda q: (V(0, 0, up(q)), np.eye(3))); sh = c.P["chest"] + c.R["chest"] @ (V(0, -60, 1452) - J["chest"]); z = sh[2]
        for s in (-1, 1): a.box("frame", (s * 230, y - 8, z + 40), (78, 92, 200), 10); k.roller(a, (s * 125, sh[1] - 120, z), (s * 125, sh[1] + 130, z), 46); a.tube("frame", [(s * 125, sh[1] + 120, z), (s * 125, y - 90, z), (s * 125, y - 90, z + 40)], 20, 60, 20); g = c.g["R"] * [-s, 1, 1]; k.handle(a, g, X, 62, 15, 8); a.tube("steel", [g - X * s * 76, V(s * 125, sh[1] - 110, z - 10), V(s * 125, sh[1] - 60, z)], 13, 30, 18)
        a.beam("frame", (-230, y - 76, z + 40), (230, y - 76, z + 40), 60, 60, 9)
    return f
LEVER = V(0, -800, 330)
def seated_calf(ball):
    def f(k):
        from motions import body_point
        m = k.fixed; P = LEVER; k.post(-60, 379, (430, 380)); q0 = knee_top(moment("seated-calf-raise").p); L = np.linalg.norm(q0 - P)
        m.box("frame", (0, ball[1] - 85, 40), (520, 190, 80), 10); m.box("rubber", (0, ball[1] - 80, ball[2] - 9), (500, 175, 18), 6); m.beam("frame", (0, -60, 36), (0, P[1], 36), 66, 56, 9)
        for y in (20, P[1]): m.beam("frame", (-300, y, 36), (300, y, 36), 64, 56, 9); k.foot(m, (-280, y), (280, y))
        a = k.part("arms", track=lambda c: (P, Rx(angle(knee_top(c.p)))))
        a.rod("steel", -X * 330, X * 330, 20, 3, 28)
        for s in (-1, 1):
            m.beam("frame", (s * 290, P[1], 36), (s * 290, P[1], P[2] + 10), 54, 70, 9, Y); m.rod("frame", P + X * s * 262, P + X * s * 318, 46, 5, 34); a.rod("frame", X * s * 216, X * s * 258, 44, 5, 34); a.tube("frame", [X * s * 237, V(s * 237, L * .5, 30), V(s * 237, L, 0)], 21, 80, 22); a.rod("steel", (s * 256, L * .72, 18), (s * 268, L * .72, 18), 40, 3, 30); a.rod("steel", (s * 266, L * .72, 18), (s * 460, L * .72, 18), 24.5, 3, 28); k.sleeve("arms", (s * 270, L * .72, 18), X * s, room=180)
        a.rod("steel", (-237, L, 0), (237, L, 0), 15, 2, 22); [k.pad(a, (s * 95, L, 0), (150, 190, 62), side=1) for s in (-1, 1)]; g = HOLD; a.rod("steel", (-170, L + g[1], g[2]), (170, L + g[1], g[2]), 14, 2, 22); [(k.handle(a, (s * 120, L + g[1], g[2]), X, 50, 15, 2), a.rod("steel", (s * 22, L, 20), (s * 22, L + g[1], g[2]), 12, 2, 18)) for s in (-1, 1)]
    return f
HOLD = V(-120, -60, 130)
def knee_top(p):
    from motions import body_point
    q, R = body_point(p, "thighR", J["hip"] + (J["knee"] - J["hip"]) * .8); return (q + R @ V(0, -1, 0) * 122) * [0, 1, 1]
def angle(q): v = q - LEVER; return np.degrees(np.arctan2(v[2], v[1]))
def on_lever(p, t):
    q = knee_top(p); R = Rx(angle(q)); h = LEVER + R @ V(-120, seat_length() + HOLD[1], HOLD[2]); p["h"] = h; p.pop("hL", None)
_len = []
def seat_length():
    if not _len:
        _len.append(0.0); _len[0] = np.linalg.norm(knee_top(moment("seated-calf-raise").p) - LEVER)
    return _len[0]
def wall(): return lambda k: (k.fixed.box("frame", (0, 182, 900), (900, 30, 1800), 8), k.fixed.box("plastic", (0, 182, 40), (906, 36, 80), 4))

# --- steps and weights
def plyo_box():
    def f(k): m = k.fixed; m.box("frame", (0, -360, 165), (620, 420, 330), 10); m.box("rubber", (0, -360, 340), (610, 410, 20), 6); [m.box("hole", (s * 310.5, -360, 230), (2, 130, 34), .8, solid=False) for s in (-1, 1)]
    return f
def kettlebell():
    def track(c): m = (c.g["R"] + c.g["L"]) / 2; s = (c.P["upperArmR"] + c.P["upperArmL"]) / 2; d = unit(m - s); return m, np.stack([X, np.cross(-d, X), -d], 1)
    def f(k):
        m = k.part("kettlebell", track=track); m.tube("steel", [(-78, 0, -98), (-88, 0, -30), (-62, 0, 0), (62, 0, 0), (88, 0, -30), (78, 0, -98)], 16, 32, 20); R = 98; z = -165
        pts = [(R - R * np.cos(a), R * np.sin(a)) for a in np.linspace(0, np.pi * .86, 22)]; m.turned("frame", (0, 0, z + R), (0, 0, z - R), pts + [(pts[-1][0], 0)], 40); m.turned("accent", (0, 0, z + 9), (0, 0, z - 9), [(0, R - 2), (0, R + .6), (18, R + .6), (18, R - 2)], 48, False)
    return f
def swing(p, t):
    """Straight arms around the shoulders, from behind the knees to the front."""
    from motions import body_point
    s = body_point(p, "chest", J["shoulder"])[0]; a = np.radians(-24 + 108 * t); q = s + 548 * V(0, -np.sin(a), -np.cos(a)); p["h"] = V(-46, q[1], q[2])
def both_hands(rest, half, more):
    """Both hands on one dumbbell in front of the chest; the arms turn a little further than the chest."""
    def f(p, t):
        from motions import body_point
        o, R = body_point(p, "chest", J["chest"]); R = R @ rot(Z, p["twist"] * (more - 1)); q = o + R @ (rest - J["chest"]); x = R @ X
        p["h"], p["hL"], p["ha"], p["haL"] = q - x * half, q + x * half, R @ Z, R @ Z; p["hpL"] = R @ V(1, .3, -.4); p["hp"] = R @ V(-1, .3, -.4)
    return f
def wheel():
    def f(k):
        def track(c): m = (c.g["R"] + c.g["L"]) / 2; return m, Rx(np.degrees((m[1] + 470) / 92))
        m = k.part("wheel", track=track); m.turned("rubber", (-30, 0, 0), (30, 0, 0), [(0, 66), (0, 86), (6, 92), (54, 92), (60, 86), (60, 66)], 56); m.rod("frame", (-22, 0, 0), (22, 0, 0), 68, 4, 44); [m.rod("accent", (s * 22.5 - .5, 46 * np.cos(a), 46 * np.sin(a)), (s * 22.5 + .5, 46 * np.cos(a), 46 * np.sin(a)), 9, .3, 18, False) for s in (-1, 1) for a in np.arange(5) * 1.2566]; m.rod("steel", (-196, 0, 0), (196, 0, 0), 11, 2, 20); [k.handle(m, (s * 128, 0, 0), X, 64, 15.5, 2) for s in (-1, 1)]
    return f
def chop_handle():
    def track(c): m = (c.g["R"] + c.g["L"]) / 2; return m, frame(c.g["R"] - c.g["L"], V(1, 0, 0))
    return lambda k: k.handle(k.part("rope", track=track), (0, 0, 0), X, 108, 15, 6)
def chop_end(c, to): m = (c.g["R"] + c.g["L"]) / 2; return m + unit(np.array(to, float) - m) * 100

# --- core
def crunch(h, grip):
    def f(k):
        seated(lean=2, lift=wound(h, 260), feed=False, back=430)(k); m = k.fixed; P = h.pivot; posts(k, h); a = k.hinged("arms", h); g = np.array(grip, float); x = 372; c = moment("ab-crunch-machine"); a.rod("steel", P - X * (x + 30), P - X * (x - 40), 22, 3, 28); a.rod("steel", P + X * (x - 40), P + X * (x + 30), 22, 3, 28); k.cam(a, P + X * (x + 34), X, 100, 22)
        q = c.P["chest"] + c.R["chest"] @ (V(0, -272, 1215) - J["chest"])
        for s in (-1, 1): o = lambda w, y, z: V(s * w, y, z); a.rod("frame", P + X * s * (x - 22), P + X * s * (x + 22), 48, 5, 34); a.tube("frame", [P + X * s * x, o(x, P[1], g[2] - 120), o(x, g[1], g[2]), o(x - 70, g[1], g[2])], 21, 60, 22); k.handle(a, g * [-s, 1, 1], X, 66, 15.5, 20); a.tube("frame", [o(x, P[1], q[2] - 60), o(x, q[1], q[2]), o(190, q[1], q[2])], 17, 60, 20)
        k.roller(a, q - X * 185, q + X * 185, 46)
    return f
def posts(k, h, w=W):
    m = k.fixed; _, y, z = h.pivot
    for s in (-1, 1): m.beam("frame", (s * w, y, 60), (s * w, y, z - 20), 52, 96, 9, Y); m.rod("frame", (s * (w - 32), y, z), (s * (w + 24), y, z), 54, 6, 36)
def captain():
    def f(k):
        m = k.fixed; c = moment("captains-chair-leg-raise"); z = 1118; k.pad(m, (0, 108, 1230), (320, 72, 760), side=1); m.beam("frame", (0, 168, 850), (0, 168, 1640), 70, 50, 8, Y)
        for s in (-1, 1): x = s * 285; k.pad(m, (x, -170, z - 32), (120, 430, 64), side=-1); m.beam("frame", (x, 190, z - 92), (x, -360, z - 92), 56, 50, 8); m.beam("frame", (x, 190, 40), (x, 190, z - 70), 66, 76, 9, Y); m.beam("frame", (x, -420, 36), (x, 420, 36), 70, 60, 9); k.foot(m, (x, -390), (x, 390)); k.handle(m, c.g["R"] * [-s, 1, 1], Z, 60, 15, 8); m.tube("steel", [V(s * 272, -350, c.g["R"][2] - 70), V(s * 272, -350, z - 92), V(x, -330, z - 92)], 14, 20, 18)
        for z_ in (36, z - 92, 870): m.beam("frame", (-285, 190, z_), (285, 190, z_), 60, 56, 9)
    return f
def rotary():
    """The upper body sits in a frame that hangs from an axle above the head."""
    def f(k):
        m = k.fixed; y0 = 16; top = 1500; k.base(-420, 660); k.post(-60, 379, (430, 400)); tw = lambda c: c.p["twist"]; k.tower(480, lift=lambda c: 240 * np.radians(abs(tw(c) - 36)), feed=False); m.beam("frame", (0, -60, 36), (0, 480, 36), 60, 54, 9)
        for s in (-1, 1): m.beam("frame", (s * 110, 560, 40), (s * 110, 560, top + 40), 60, 70, 9, Y)
        m.beam("frame", (-110, 560, top + 70), (110, 560, top + 70), 90, 62, 9); m.beam("frame", (0, 560, top + 70), (0, y0 - 40, top + 70), 90, 62, 9); m.rod("frame", (0, y0, top + 20), (0, y0, top + 110), 56, 6, 36)
        a = k.part("arms", (0, y0, 0), lambda c: (V(0, y0, 0), rot(Z, tw(c)))); a.rod("steel", (0, y0, top - 40), (0, y0, top + 30), 26, 3, 30); k.cam(a, (0, y0, top + 2), Z, 110, 24); a.beam("frame", (-300, y0, top - 40), (300, y0, top - 40), 62, 56, 9); hz = 1290 - 828 + 470; gy = -345 + 82
        for s in (-1, 1): a.tube("frame", [(s * 290, y0, top - 40), (s * 330, y0 - 40, top - 60), (s * 330, -120, hz + 180), (s * 330, gy - 60, hz)], 21, 70, 22); a.tube("steel", [(s * 330, gy - 40, hz + 40), (s * 235, gy, hz + 92), (s * 235, gy, hz + 60)], 13, 30, 18); k.handle(a, (s * 235, gy, hz), Z, 62, 15.5, 8); a.tube("frame", [(s * 330, gy - 60, hz), (s * 330, gy - 60, hz - 60), (s * 180, -198, hz - 90)], 18, 50, 20)
        k.roller(a, (-170, -198, hz - 90), (170, -198, hz - 90), 46)
    return f

# --- cardio
CRANK, SWING = V(0, 560, 330), V(0, -560, 900)
def four_bar(phi, r=230, L=600, D=1120):
    """A foot bar between a crank at the back and a swinging arm in front. Returns pin, lower end of the arm."""
    c = CRANK + r * V(0, np.cos(phi), np.sin(phi)); v = SWING - c; d = np.linalg.norm(v); a = (D * D - L * L + d * d) / (2 * d); h = np.sqrt(D * D - a * a); u = v / d; n = V(0, -u[2], u[1]); b = c + u * a; return c, min((b + n * h, b - n * h), key=lambda q: q[2])
def pedal(phi): c, b = four_bar(phi); u = (c - b) / np.linalg.norm(c - b); return b + u * 480, np.degrees(np.arctan2(u[2], u[1])), unit(b - SWING)
def stride(p, t):
    for side, k in (("", 0), ("L", 1)):
        q, deg, d = pedal(np.pi * (1 - t + k)); R = Rx(deg); s = -1 if k == 0 else 1; x = s * 110; p["f" + side] = V(x, q[1], q[2]) + R @ V(0, 25, 42 + 71); p["fp" + side] = deg; h = SWING - d * 330 + np.cross(X, d) * 110; p["h" + side] = V(s * 262, h[1], h[2]); p["ha" + side] = -d
def elliptical():
    def f(k):
        m = k.fixed; m.beam("frame", (0, -760, 40), (0, 900, 40), 90, 70, 10); [(m.beam("frame", (-300, y, 36), (300, y, 36), 76, 60, 9), k.foot(m, (-280, y), (280, y))) for y in (-740, 880)]; m.beam("frame", (0, -600, 40), (0, -600, 1290), 90, 80, 10, Y); m.box("frame", (0, -590, 1380), (300, 46, 210), 14, Rx(-25)); m.box("plastic", (0, -566, 1390), (260, 6, 160), 3, Rx(-25)); m.beam("frame", (0, -600, 1270), (0, -600, 1330), 60, 50, 8, Y)
        m.rod("plastic", CRANK - X * 52, CRANK + X * 52, 300, 14, 72); m.rod("frame", CRANK - X * 56, CRANK + X * 56, 120, 6, 44); m.beam("frame", CRANK * [0, 1, 0] + Z * 40, CRANK, 70, 70, 8, Y); m.rod("steel", SWING - X * 300, SWING + X * 300, 18, 3, 24); m.rod("frame", SWING - X * 70, SWING + X * 70, 50, 6, 32)
        for s, n, j in ((-1, "R", 0), (1, "L", 1)):
            ph = lambda c, j=j: np.pi * (1 - c.t + j); a = k.part("crank" + n, CRANK, lambda c, j=j: (CRANK, Rx(np.degrees(ph(c, j))))); o = CRANK; a.beam("frame", o + X * s * 76, o + X * s * 76 + Y * 230, 30, 62, 8, Z); a.rod("steel", o + X * s * 50, o + X * s * 94, 26, 3, 26); a.rod("steel", o + X * s * 70 + Y * 230, o + X * s * 200 + Y * 230, 15, 2, 22)
            bar = k.part("bar" + n, (0, 0, 0), lambda c, j=j: (four_bar(ph(c, j))[1], Rx(pedal(ph(c, j))[1]))); x = s * 190; bar.beam("frame", (x, 0, 0), (x, 1120, 0), 50, 44, 8, Z); [bar.rod("frame", (x - 34, y, 0), (x + 34, y, 0), 34, 4, 28) for y in (0, 1120)]; bar.box("frame", (s * 112, 480, 18), (176, 380, 22), 6); bar.box("rubber", (s * 112, 480, 35), (160, 360, 14), 4); bar.box("rubber", (s * 112, 300, 52), (160, 14, 40), 4)
            arm = k.part("arm" + n, SWING, lambda c, j=j: (SWING, Rx(np.degrees(np.arctan2(-pedal(ph(c, j))[2][1], -pedal(ph(c, j))[2][2])) * -1))); o = SWING + X * s * 262; arm.rod("frame", o - X * 36, o + X * 36, 46, 5, 34); arm.tube("frame", [o, o - Z * 560, o - Z * 600 - X * s * 40], 20, 30, 20); arm.rod("steel", o - Z * 600 - X * s * 90, o - Z * 600 + X * s * 10, 14, 2, 20); arm.tube("frame", [o, o + Z * 130, o + Z * 220 + Y * 110, o + Z * 430 + Y * 110], 17, 70, 20); k.handle(arm, o + Z * 330 + Y * 110, Z, 90, 18, 0)
    return f
def rower():
    def f(k):
        m = k.fixed; c = moment("rowing-ergometer"); z = c.p["hz"] - 91; m.beam("frame", (0, -1000, z - 110), (0, 420, z - 110), 84, 70, 10); m.beam("steel", (0, -760, z - 70), (0, 410, z - 70), 54, 12, 3); m.beam("frame", (0, 380, 40), (0, 380, z - 130), 70, 60, 9, Y); m.beam("frame", (-210, 380, 32), (210, 380, 32), 70, 52, 9); m.beam("frame", (0, -1180, 40), (0, -1000, z - 110), 84, 70, 9); m.beam("frame", (-270, -1190, 32), (270, -1190, 32), 74, 54, 9); k.foot(m, (-190, 380), (190, 380), (-250, -1190), (250, -1190))
        w = V(0, -1180, 430); m.rod("plastic", w - X * 70, w + X * 70, 275, 20, 72); m.rod("frame", w - X * 78, w + X * 78, 92, 8, 44); [m.turned("frame", w + X * s * 71, w + X * s * 76, [(0, r - 5), (0, r), (5, r), (5, r - 5)], 64, False) for s in (-1, 1) for r in (140, 180, 220, 258)]; m.beam("frame", w + V(0, 40, 200), w + V(0, 110, 560), 50, 44, 8, Y); m.box("frame", w + V(0, 130, 590), (210, 34, 150), 10, Rx(-20)); m.box("plastic", w + V(0, 149, 596), (176, 5, 116), 2, Rx(-20))
        for s in (-1, 1): sole(m, c.p["f"] * V(-s, 1, 1), -45, (130, 320, 22)); q = c.p["f"] * V(-s, 1, 1) + Rx(-45) @ V(0, -95, 0); m.box("accent", q + Rx(-45) @ V(0, 0, -2), (128, 34, 6), 2, Rx(-45), solid=False)
        m.beam("frame", (-120, -905, z - 20), (120, -905, z - 20), 60, 60, 8); m.beam("frame", (0, -905, z - 100), (0, -905, z - 20), 60, 60, 8, Y)
        a = k.part("seat", (0, 0, 0), lambda c: (V(0, c.p["hy"], 0), np.eye(3))); k.pad(a, (0, 0, z - 24), (300, 250, 48), side=-1); a.box("frame", (0, 0, z - 62), (110, 200, 24), 5); [a.rod("rubber", (s * 44 - 9, y, z - 82), (s * 44 + 9, y, z - 82), 20, 3, 22) for s in (-1, 1) for y in (-70, 70)]
        h = lambda c: (c.g["R"] + c.g["L"]) / 2; cable_bar(230)(k); k.cable(lambda c: [(h(c), V(0, -1010, 590))]); m.rod("frame", (-40, -1010, 590), (40, -1010, 590), 36, 5, 28)
    return f
STEP = V(0, -850, 330)
def steps(p, t):
    for side, s, w in (("", -1, 1 - 2 * t), ("L", 1, 2 * t - 1)): a = 9 * w; R = Rx(a); q = STEP + R @ V(0, 660, 0); p["f" + side] = V(s * 105, q[1], q[2]) + R @ V(0, 0, 71 + 28); p["fp" + side] = a * .6
def stepper():
    def f(k):
        m = k.fixed
        for s, n in ((-1, "R"), (1, "L")):
            a = k.part("step" + n, STEP, lambda c, s=s: (STEP, Rx(9 * (1 - 2 * c.t) * -s))); x = s * 105; o = lambda y, z: STEP + V(x, y, z); a.rod("frame", o(0, 0) - X * 46, o(0, 0) + X * 46, 40, 5, 30); a.beam("frame", o(0, 0), o(640, -14), 54, 60, 8, Z); a.box("frame", o(630, 8), (170, 380, 24), 6); a.box("rubber", o(630, 22), (160, 366, 10), 4)
            m.beam("frame", (s * 300, -900, 36), (s * 300, 330, 36), 72, 60, 9); k.foot(m, (s * 300, -870), (s * 300, 300)); m.tube("frame", [(s * 300, -880, 60), (s * 300, -760, 1060), (s * 300, 80, 1060), (s * 300, 170, 980), (s * 300, 210, 60)], 22, 90, 22); m.rod("grip", (s * 300, -560, 1060), (s * 300, 0, 1060), 24, 3, 24)
        m.rod("steel", STEP - X * 190, STEP + X * 190, 16, 2, 22); m.box("plastic", (0, -900, 330), (430, 230, 560), 30); m.beam("frame", (-300, -880, 50), (300, -880, 50), 70, 60, 9); m.beam("frame", (-300, 300, 36), (300, 300, 36), 66, 56, 9); m.beam("frame", (0, -880, 600), (0, -780, 1260), 90, 70, 10, Y); m.beam("frame", (-300, -770, 1060), (300, -770, 1060), 50, 50, 8); m.box("frame", (0, -760, 1330), (330, 46, 220), 14, Rx(-25)); m.box("plastic", (0, -737, 1340), (290, 6, 170), 3, Rx(-25))
    return f
def ski(at):
    def f(k):
        m = k.fixed; y = at[1] - 60; m.box("frame", (0, -430, 14), (620, 960, 28), 8); m.box("rubber", (0, -250, 31), (560, 560, 8), 3); [m.beam("frame", (s * 70, y - 20, 28), (s * 70, y - 20, 2100), 46, 70, 8, Y) for s in (-1, 1)]; m.box("plastic", (0, y - 30, 1160), (100, 40, 1700), 8); w = V(0, y - 20, 560)
        m.turned("plastic", w - Y * 90, w + Y * 90, [(0, 0), (0, 225), (20, 245), (160, 245), (180, 225), (180, 0)], 72); [m.turned("frame", w + Y * 90, w + Y * 95, [(0, r - 5), (0, r), (5, r), (5, r - 5)], 64, False) for r in (70, 110, 150, 190)]; m.beam("frame", (-190, y - 20, 2110), (190, y - 20, 2110), 90, 70, 10); m.box("frame", (0, y + 36, 1330), (200, 30, 150), 10); m.box("plastic", (0, y + 53, 1334), (170, 5, 118), 2)
        for s in (-1, 1): m.pulley((s * abs(at[0]), at[1], at[2] + 20), Y, 34, 18); m.beam("frame", (s * abs(at[0]), y, 2110), (s * abs(at[0]), at[1], 2090), 40, 40, 6)
        k.cable(lambda c: [(strap(c, n, at * [-s, 1, 1]), at * [-s, 1, 1]) for n, s in S])
    return f
