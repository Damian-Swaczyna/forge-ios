"""The machines that belong to one or two exercises. They share frame, seat, stack and axles with the others (kit.py, gear.py)."""
import numpy as np
from gear import *
from kit import Hinge, Slide, V, X, Y, Z, turn_x
from rig import unit
from solver import rot
both = lambda f: [f(s) for s in (-1, 1)]

def posts(h, x, w=W):
    """Uprights that carry the axle h on both sides."""
    def f(k):
        m = k.fixed; _, y, z = h.pivot
        for s in (-1, 1): m.beam("frame", (s * w, y, 60), (s * w, y, z - 20), 52, 96, 9, Y); m.rod("frame", (s * (w - 32), y, z), (s * (w + 30), y, z), 54, 6, 36); m.rod("steel", (s * (w + 29), y, z), (s * (w + 34), y, z), 40, 2, 32, False)
    return f
def brace(m, a, b, w=52, h=52): m.beam("frame", a, b, w, h, 8)

# --- chest and shoulders
def fly(h, grip, rear, lean):
    """Both arms hang from axles above the shoulders and turn towards each other."""
    def f(k):
        front = rear < 0; top = 1185; z = 1530; P = h.pivot; g = np.array(grip, float)
        k.base(-420 if not front else rear - 170, 640 if not front else 330); k.post(-88, 379); m = k.fixed
        k.tower(rear, turn=180 if front else 0, lift=wound(h, 190)); y = rear - 30 if not front else rear + 30
        if not front: b = k.backrest(0, 470, lean, (0, 300, 66)); m.beam("frame", b(470), (0, rear - 40, 1010), 52, 52, 8); m.beam("frame", (-220, rear - 40, 1010), (220, rear - 40, 1010), 52, 52, 8)
        else:
            k.pad(m, (0, -186, 930), (260, 70, 380), side=-1); m.beam("frame", (0, -236, 930), (0, rear + 50, 930), 60, 70, 8); m.beam("frame", (-220, rear + 50, 930), (220, rear + 50, 930), 52, 52, 8)
        m.beam("frame", (0, rear, top + 20), (0, rear, z + 60), 90, 90, 10, Y); m.beam("frame", (0, rear, z + 60), (0, P[1], z + 60), 80, 70, 10); m.beam("frame", (-215, P[1], z + 60), (215, P[1], z + 60), 76, 66, 10)
        for n, s in S:
            H = h if s < 0 else h.mirrored(); a = k.hinged("arm" + n, H); p = H.pivot; q = g * [-s, 1, 1]; r = (q - p) * [1, 1, 0]; d = unit(r); L = np.linalg.norm(r); o = lambda u, w: V(*(p + d * u)[:2], w)
            m.rod("frame", (*p[:2], z + 22), (*p[:2], z + 100), 46, 5, 32); a.rod("steel", (*p[:2], z - 48), (*p[:2], z + 30), 22, 3, 28); a.rod("frame", (*p[:2], z - 46), (*p[:2], z + 10), 52, 6, 36); k.cam(a, (*p[:2], z + 12), Z, 74, 18)
            a.tube("frame", [o(30, z - 18), o(L + 62, z - 18), o(L + 62, g[2] - 110), o(L + 4, g[2] - 110)], 21, 90, 22); k.handle(a, o(L, g[2]), Z, 88, 15.5, 8); a.tube("steel", [o(L + 62, g[2] + 110), o(L, g[2] + 110), o(L, g[2] + 84)], 12, 30, 16); a.rod("accent", o(L + 62, g[2] + 150), o(L + 62, g[2] + 155), 24, 1, 26, False)
    return f
def dip_bars():
    def f(k):
        m = k.fixed
        for s in (-1, 1):
            x = s * 275; m.rod("steel", (x, -330, 880), (x, 330, 880), 19, 3, 24); m.rod("grip", (x, -200, 880), (x, 60, 880), 21, 3, 24)
            for y in (-300, 330): m.beam("frame", (x, y, 40), (x, y, 866), 60, 60, 9, Y)
            m.beam("frame", (x, -460, 36), (x, 480, 36), 66, 60, 9); k.foot(m, (x, -430), (x, 450))
        m.beam("frame", (-275, 440, 36), (275, 440, 36), 62, 56, 9); m.beam("frame", (-275, 330, 560), (275, 330, 560), 52, 52, 8)
    return f
def assisted(h, top_z, dips):
    """A platform for the knees on two guides; the stack pulls it up."""
    def f(k):
        y = 640; m = k.fixed; z1 = 2140; dy = h.way[2]; down = dips
        k.tower(y + 120, lift=lambda c: .9 * abs(dy) * (c.t if down else 1 - c.t))
        for s in (-1, 1):
            m.beam("frame", (s * 330, y, 40), (s * 330, y, z1 + 40), 64, 74, 9, Y); m.beam("frame", (s * 330, -620, 36), (s * 330, y + 260, 36), 70, 62, 9); k.foot(m, (s * 330, -590), (s * 330, y + 230)); m.rod("steel", (s * 120, y - 50, 70), (s * 120, y - 50, 1120), 14, 2, 20)
            m.beam("frame", (s * 330, y, 880), (s * 330, 300, 880), 52, 60, 8); m.tube("frame", [(s * 330, 320, 880), (s * 275, 200, 880), (s * 275, -240, 880)], 20, 60, 20); m.rod("grip", (s * 275, -210, 880), (s * 275, 60, 880), 22, 3, 24)
            m.tube("frame", [(s * 330, y, z1), (s * 330, -82, z1), (s * 250, -82, z1)], 20, 80, 20)
        m.rod("steel", (-330, -82, z1), (330, -82, z1), 16, 2, 24); m.beam("frame", (-330, y, 1150), (330, y, 1150), 62, 60, 9); m.beam("frame", (-330, y, z1 + 20), (330, y, z1 + 20), 62, 60, 9); m.beam("frame", (-330, y + 230, 36), (330, y + 230, 36), 66, 58, 9); m.beam("frame", (-330, y - 50, 60), (330, y - 50, 60), 62, 30, 6)
        t = top_z; c = k.part("carriage", track=h.track); k.pad(c, (0, 60, t), (430, 370, 74), side=-1); c.beam("frame", (0, 30, t - 62), (0, y - 20, t - 62), 120, 50, 9); c.box("frame", (0, y - 50, t - 62), (320, 60, 130), 10); [c.rod("plastic", (s * 120, y - 50, t - 150), (s * 120, y - 50, t + 26), 27, 4, 24) for s in (-1, 1)]; c.beam("frame", (0, y - 130, t - 78), (0, 160, t - 70), 60, 40, 6)
        k.cable(lambda c: [(V(0, y - 50, t + 4) + h.way * c.t, V(0, y - 50, 1120))])
    return f
def decline_bench(name="decline-bench-press"):
    def f(k):
        from motions import Context
        m = k.fixed; T = turn_x(-14); u, n = T @ Y, T @ Z; mid = V(0, 60, 620) + u * 300 - n * 130; k.pad(m, mid, (290, 1060, 76), T, side=-1); c = Context(name, 0)
        m.beam("frame", mid - u * 470 - n * 66, mid + u * 470 - n * 66, 70, 54, 8); a, b = mid - u * 400 - n * 90, mid + u * 400 - n * 90
        for p in (a, b): m.beam("frame", (0, p[1], 40), p, 64, 64, 9, Y); m.beam("frame", (-240, p[1], 32), (240, p[1], 32), 60, 52, 9); k.foot(m, (-220, p[1]), (220, p[1]))
        r1, r2 = c.point("thigh", 285, -142) * [0, 1, 1], c.point("shin", 290, 122) * [0, 1, 1]
        m.beam("frame", (0, r2[1], 32), (0, b[1], 32), 56, 48, 8); m.beam("frame", (0, r2[1] - 30, 40), (0, r2[1] - 30, r2[2] - 20), 52, 52, 8, Y); m.beam("frame", (0, r2[1] - 30, r2[2] - 60), (0, r1[1], r1[2] - 40), 46, 46, 7); m.beam("frame", (0, r1[1], r1[2] - 20), a + [0, 0, 30], 46, 46, 7)
        for p in (r1, r2): k.roller(m, p - X * 250, p + X * 250, 48)
    return f
def overhead_arms(h, grip):
    """Arms from behind on an axle above the stack."""
    def f(k):
        m = k.fixed; P = h.pivot; press_arms(h, grip, cam=0, bend=-30)(k); a = k.parts["arms"].mesh; k.cam(a, P, X, 84, 26)
        for s in (-1, 1): m.beam("frame", (s * 250, P[1], 1185), (s * 250, P[1], P[2] - 30), 52, 90, 9, Y); m.rod("frame", (s * 220, P[1], P[2]), (s * 282, P[1], P[2]), 50, 5, 34)
        m.beam("frame", (-276, P[1], 1196), (276, P[1], 1196), 90, 40, 8); k.cable(lambda c: [(V(0, P[1], P[2] - 84), V(0, P[1], 616 + k.stacks[0].lift(c)))])
    return f
def lateral(h, grip):
    """A cushion outside each upper arm, on axles behind the shoulders."""
    def f(k):
        m = k.fixed; y = 300; g = np.array(grip, float)
        m.beam("frame", (-240, y + 90, h.pivot[2]), (240, y + 90, h.pivot[2]), 74, 74, 9); [m.beam("frame", (s * 205, y + 90, h.pivot[2]), (s * 205, 470, h.pivot[2]), 60, 60, 8) for s in (-1, 1)]
        for n, s in S:
            H = h if s < 0 else h.mirrored(); a = k.hinged("arm" + n, H); p = H.pivot; o = lambda x, y_, z: V(p[0] + s * x, y_, p[2] - z)
            m.rod("frame", (p[0], y + 50, p[2]), (p[0], y + 130, p[2]), 48, 5, 32); a.rod("steel", (p[0], y - 30, p[2]), (p[0], y + 60, p[2]), 22, 3, 28); a.rod("frame", (p[0], y - 28, p[2]), (p[0], y + 30, p[2]), 52, 6, 36); k.cam(a, (p[0], y + 38, p[2]), Y, 84, 18)
            a.tube("frame", [o(0, y, 20), o(150, y, 120), o(150, y, 250), o(150, -60, 250)], 21, 70, 22); k.pad(a, o(122, -20, 185), (64, 170, 170), side=s); a.beam("frame", o(152, -20, 190), o(152, 60, 250), 30, 90, 7, Z)
            a.tube("frame", [o(150, -60, 250), o(150, g[1] - 20, 250), o(68, g[1] - 20, 333)], 15, 60, 20); k.handle(a, g * [-s, 1, 1], Z, 62, 15, 6); a.tube("steel", [o(68, g[1] - 20, 333), (s * -g[0], g[1], g[2] - 78), (s * -g[0], g[1], g[2] - 64)], 12, 20, 16)
        k.cable(lambda c: [(V(0, 470, 1138), V(0, 470, 616 + k.stacks[0].lift(c)))])
    return f
def dip_arms(h, grip):
    def f(k):
        m = k.fixed; P = h.pivot; posts(h, 382, 330)(k); a = k.hinged("arms", h); g = np.array(grip, float); x = abs(g[0]) + 62
        a.rod("steel", P - X * (x + 30), P + X * (x + 30), 23, 3, 30)
        for s in (-1, 1):
            a.rod("frame", P + X * s * (x - 22), P + X * s * (x + 24), 46, 5, 36); e = V(s * x, g[1] + 110, g[2] + 6); a.tube("frame", [P + X * s * x, e, V(s * x, g[1] - 86, g[2])], 22, 90, 22)
            k.handle(a, (s * abs(g[0]), g[1], g[2]), Y, 66, 16, 4); [a.tube("steel", [(s * x, g[1] + q * 78, g[2] + 2), (s * abs(g[0]), g[1] + q * 78, g[2]), (s * abs(g[0]), g[1] + q * 66, g[2])], 12, 16, 14) for q in (-1, 1)]
        k.cable(lambda c: [(V(0, 434, 66), V(0, 434, 1123)), (V(0, 470, 1138), V(0, 470, 616 + k.stacks[0].lift(c)))]); k.cam(a, P, X, 90, 26); k.line(P + [0, 20, -88], (0, 434, 40))
    return f

# --- back
def thigh_pads(k, y0, hz=470):
    m = k.fixed; z = hz + 102; k.roller(m, (-250, -300, z), (250, -300, z), 50); m.beam("frame", (0, -300, z), (0, y0, z), 50, 60, 8); m.rod("accent", (40, y0 + 90, z + 20), (40, y0 + 90, z + 62), 15, 4, 20, False)
def pulldown():
    def f(k):
        y = -760; P = V(0, -150, 2040); lift = [None]; end = lambda c: (c.g["R"] + c.g["L"]) / 2
        def up(c):
            if lift[0] is None: lift[0] = np.linalg.norm(end(c.again(0)) - P)
            return np.linalg.norm(end(c) - P) - lift[0]
        column(k, V(0, y, 0), 180, up, 2130, "station"); m = k.fixed; k.post(-88, 379); m.beam("frame", (0, 40, 32), (0, y, 32), 70, 58, 9); m.beam("frame", (-250, 40, 32), (250, 40, 32), 62, 54, 9); k.foot(m, (-225, 40), (225, 40)); thigh_pads(k, y + 60); m.beam("frame", (-230, y + 40, 572), (230, y + 40, 572), 56, 56, 8)
        m.beam("frame", (0, y, 2150), (0, P[1] - 20, 2150), 74, 80, 10); m.beam("frame", (0, y + 20, 1900), (0, y + 330, 2120), 56, 56, 8); [m.pulley((0, q, 2082), X, 44, 20) for q in (P[1] - 44, y)]; [m.beam("frame", (s * 20, q, 2120), (s * 20, q, 2076), 7, 50, 3, Y) for s in (-1, 1) for q in (P[1] - 44, y)]
        k.cable(lambda c: [(end(c), P), (V(0, P[1] - 44, 2126), V(0, y, 2126))])
    return f
def close_grip():
    def f(k):
        m = k.part("vhandle", track=lambda c: ((c.g["R"] + c.g["L"]) / 2, np.eye(3)))
        for s in (-1, 1): k.handle(m, (s * 55, 0, 0), Y, 62, 14.5, 10); [m.tube("steel", [(s * 55, q * 70, 0), (s * 32, q * 48, 60), (0, 0, 92)], 8, 30, 14, False) for q in (-1, 1)]
        m.rod("steel", (0, 0, 84), (0, 0, 112), 13, 3, 20, False)
    return f
def iso_pulldown(h, grip):
    """Two arms on an axle in front; their other ends carry the plates, which go up when the hands come down."""
    def f(k):
        P = h.pivot; g = np.array(grip, float); m = k.fixed; y = P[1]; k.post(-88, 379); thigh_pads(k, y + 30)
        for s in (-1, 1): m.beam("frame", (s * 200, y, 40), (s * 200, y, P[2] + 20), 64, 84, 9, Y); m.beam("frame", (s * 330, y - 420, 36), (s * 330, 120, 36), 70, 62, 9); k.foot(m, (s * 330, y - 390), (s * 330, 90)); brace(m, (s * 200, y, 760), (s * 200, y - 380, 50)); m.rod("frame", (s * 165, y, P[2]), (s * 262, y, P[2]), 52, 5, 34)
        for q in (y - 380, y, 90): m.beam("frame", (-330, q, 36), (330, q, 36), 64, 58, 9)
        m.beam("frame", (0, y, 36), (0, -88, 36), 60, 54, 9); m.beam("frame", (-200, y, 572), (200, y, 572), 60, 60, 8); m.beam("frame", (-200, y, P[2] - 110), (200, y, P[2] - 110), 60, 60, 8)
        a = k.hinged("arms", h); v = (g - P) * [0, 1, 1]; r = np.linalg.norm(v); u = v / r; a.rod("steel", P - X * 400, P + X * 400, 22, 3, 28)
        for s in (-1, 1):
            o = lambda x, q, z=0: P + X * s * x + u * q + Z * z; a.rod("frame", o(330, 0), o(386, 0), 46, 5, 36); a.tube("frame", [o(358, -330), o(358, 0), o(358, r - 120, 60), o(358, r + 30)], 23, 110, 22)
            a.rod("steel", o(358, r), o(abs(g[0]) - 80, r), 12, 2, 20); a.turned("grip", o(abs(g[0]) - 76, r), o(abs(g[0]) + 52, r), [(0, 0), (0, 15), (3, 19), (8, 19), (11, 15.5), (117, 15.5), (120, 19), (125, 19), (128, 15), (128, 0)], 26)
            a.rod("steel", o(380, -330), o(392, -330), 40, 3, 30); a.rod("steel", o(390, -330), o(590, -330), 24.5, 3, 28); k.sleeve("arms", o(394, -330), (s, 0, 0), room=185)
    return f
def row_bench():
    def f(k):
        m = k.fixed; k.pad(m, (0, 10, 200), (330, 620, 76), side=-1); m.beam("frame", (0, 280, 134), (0, -1180, 134), 76, 56, 9)
        for y in (230, -700): m.beam("frame", (0, y, 30), (0, y, 120), 64, 64, 8, Y); m.beam("frame", (-240, y, 30), (240, y, 30), 60, 50, 9); k.foot(m, (-215, y), (215, y))
        for s in (-1, 1): m.box("rubber", (s * 125, -908, 212), (170, 24, 290), 8, turn_x(-16)); m.box("frame", (s * 125, -926, 209), (176, 12, 296), 4, turn_x(-16)); m.beam("frame", (0, -900, 160), (s * 125, -906, 170), 46, 46, 7)
    return f
def hyper_bench():
    """A cushion under the thighs at 45 degrees, rollers behind the ankles and a plate for the feet."""
    def f(k):
        m = k.fixed; T = rot(X, 45); n, u = T @ Y, T @ Z; leg = lambda a, b=0: V(0, 0, 880) - u * a + n * b
        for s in (-1, 1): k.pad(m, leg(190, -128) + X * s * 92, (160, 84, 270), T, side=-1); m.box("frame", leg(190, -182) + X * s * 92, (120, 12, 200), 4, T)
        m.beam("frame", leg(70, -215), leg(900, -215), 62, 62, 9); a = leg(190, -215); b = leg(840, -215); m.beam("frame", (0, a[1], 40), a, 66, 66, 9, Y); m.beam("frame", (0, b[1], 40), b, 62, 62, 9, Y); m.beam("frame", (0, a[1] - 90, 32), (0, b[1] + 90, 32), 62, 54, 9)
        for y in (a[1] - 60, b[1] + 60): m.beam("frame", (-280, y, 32), (280, y, 32), 62, 54, 9); k.foot(m, (-255, y), (255, y))
        r = leg(735, 92); k.roller(m, r - X * 240, r + X * 240, 44); m.beam("frame", r, leg(735, -215), 40, 40, 6); m.box("frame", leg(925, -60), (430, 300, 20), 6, T); m.box("rubber", leg(912, -60), (420, 286, 10), 4, T); m.beam("frame", leg(925, -215), leg(925, -80), 60, 50, 7)
    return f
def row_machine(h, grip):
    """A cushion for the chest; the arms stand on an axle under the seat."""
    def f(k):
        P = h.pivot; y = -900; k.base(y - 170, 330); k.post(-88, 379); m = k.fixed; k.pad(m, (0, -186, 890), (260, 70, 400), side=-1); m.beam("frame", (0, -236, 890), (0, -420, 890), 60, 70, 8); m.beam("frame", (0, -420, 40), (0, -420, 930), 74, 74, 9, Y); m.beam("frame", (0, -420, 800), (0, y + 60, 800), 56, 56, 8); m.beam("frame", (-220, y + 50, 800), (220, y + 50, 800), 52, 52, 8); m.beam("frame", (0, y, 36), (0, 300, 36), 60, 54, 9)
        k.tower(y, turn=180, lift=wound(h, 330)); posts(h, 382)(k); press_arms(h, grip, cam=90, d=Z)(k); k.line(V(0, P[1] - 90, P[2]), V(0, y + 60, 40))
    return f
def pullover(h, grip):
    def f(k):
        m = k.fixed; P = h.pivot; a = k.hinged("arms", h); g = np.array(grip, float); v = (g - P) * [0, 1, 1]; r = np.linalg.norm(v); u = v / r; x = 335
        for s in (-1, 1):
            o = lambda q, w=x: P + X * s * w + u * q; m.beam("frame", (s * 330, 410, P[2]), (s * 330, P[1], P[2]), 50, 70, 8); m.beam("frame", (s * 330, 470, 60), (s * 330, 470, P[2] + 30), 52, 76, 9, Y); m.beam("frame", (s * 250, 470, 900), (s * 330, 470, 900), 50, 50, 8); m.rod("frame", P + X * s * 300, P + X * s * 358, 50, 5, 34)
            a.rod("frame", o(0, 360), o(0, 392), 62, 5, 36); a.tube("frame", [o(0, 388), o(r - 60, 388), o(r, 320), o(r, 262)], 22, 80, 22); k.pad(a, o(265, 300) + np.cross(X, u) * 0, (60, 120, 190), np.stack([X, np.cross(u, X), u], 1), side=s); a.beam("frame", o(265, 330), o(265, 384), 40, 40, 6)
        a.rod("steel", o(r, 262) * [0, 1, 1] - X * 270, o(r, 262) * [0, 1, 1] + X * 270, 14, 2, 24); [a.rod("grip", (s * 120, *o(r)[1:]), (s * 260, *o(r)[1:]), 17, 3, 24) for s in (-1, 1)]; k.cam(a, P + X * 382, X, 130, 24)
    return f
def t_bar(h, grip):
    def f(k):
        m = k.fixed; P = h.pivot; g = np.array(grip, float) * [0, 1, 1]; u = unit(g - P); L = np.linalg.norm(g - P); m.box("frame", (0, P[1] + 30, 20), (420, 300, 24), 6); [m.box("frame", (s * 36, P[1], 62), (12, 90, 90), 4) for s in (-1, 1)]
        for s in (-1, 1): m.box("rubber", (s * 225, -60, 6), (170, 420, 12), 4); m.beam("frame", (s * 62, P[1] - 90, 26), (s * 62, -250, 26), 40, 28, 6)
        a = k.hinged("arms", h); a.rod("steel", P, P + u * (L + 120), 19, 3, 26); a.rod("steel", P + u * (L + 120), P + u * (L + 132), 40, 3, 30); a.rod("steel", P + u * (L + 130), P + u * (L + 400), 24.5, 3, 28); a.rod("steel", P - X * 24, P + X * 24, 14, 2, 20, False); k.sleeve("arms", P + u * (L + 133), u, share=1, full=False, room=250)
        a.rod("steel", g - X * 104, g + X * 104, 13, 2, 22, False); [k.handle(a, g + X * s * abs(grip[0]), u, 64, 15, 6) for s in (-1, 1)]
    return f
def prone_bench():
    def f(k):
        m = k.fixed; T = rot(X, 52); c = V(0, -245, 690) + T @ V(0, -10, 0); k.pad(m, V(0, -222, 700) + T @ V(0, -22, 130), (290, 76, 680), T, side=-1); n = T @ V(0, -1, 0); u = T @ Z; b = V(0, -222, 700) + n * 86
        m.beam("frame", b - u * 260, b + u * 380, 64, 50, 8, n); m.beam("frame", (0, 30, 40), (0, 30, 430), 64, 64, 9, Y); m.beam("frame", (0, -430, 40), b + u * 190, 52, 52, 8, Y); m.beam("frame", (0, -470, 32), (0, 80, 32), 60, 50, 8)
        for y in (-430, 40): m.beam("frame", (-240, y, 32), (240, y, 32), 60, 52, 9); k.foot(m, (-220, y), (220, y))
    return f
def back_machine(h):
    """The roller behind the shoulder blades turns around the hips, like the back."""
    def f(k):
        k.base(-560, 720); k.post(-60, 379, (430, 360)); m = k.fixed; P = h.pivot; k.tower(560, lift=wound(h, 300), feed=False); posts(h, 382)(k); m.beam("frame", (0, -60, 36), (0, 560, 36), 60, 54, 9); m.beam("frame", (-W, 0, 40), (W, 0, 40), 60, 60, 8)
        a = k.hinged("arms", h); T = rot(X, 30); o = lambda x, y, z: P + X * x + T @ V(0, y, z); a.rod("steel", P - X * 410, P - X * 300, 22, 3, 28); a.rod("steel", P + X * 300, P + X * 410, 22, 3, 28)
        for s in (-1, 1): a.rod("frame", P + X * s * 364, P + X * s * 410, 48, 5, 36); a.tube("frame", [o(s * 386, 0, 20), o(s * 386, 200, 300), o(s * 386, 150, 420), o(s * 200, 150, 420)], 22, 80, 22)
        k.roller(a, o(-210, 150, 420), o(210, 150, 420), 58); k.cam(a, P + X * 386, X, 110, 24); m.box("rubber", (0, -560, 110), (560, 20, 200), 6, turn_x(-25)); m.box("frame", (0, -572, 106), (566, 10, 206), 4, turn_x(-25))
        for s in (-1, 1): m.rod("steel", (s * 262, -130, 420), (s * 262, 20, 420), 12, 2, 20); k.handle(m, (s * 262, -60, 420), Y, 58, 15, 6); m.beam("frame", (s * 262, 10, 420), (s * 262, 10, 60), 40, 40, 6, Y)
        k.cable(lambda c: [(V(0, 524, 66), V(0, 524, 1123)), (V(0, 560, 1138), V(0, 560, 616 + k.stacks[0].lift(c)))])
    return f

# --- arms
def arm_pad(E, stack=True):
    """A seat and a slanted cushion under the upper arms. E: where the elbows turn."""
    def f(k):
        m = k.fixed; T = rot(X, -48)
        if stack: k.base(-620, 640); k.tower(470, lift=None); m.beam("frame", (0, -620 + 30, 40), (0, 470, 40), 60, 54, 9)
        else: m.beam("frame", (0, -270, 32), (0, 60, 32), 62, 54, 9); [(m.beam("frame", (-270, y, 32), (270, y, 32), 62, 54, 9), k.foot(m, (-245, y), (245, y))) for y in (-250, 40)]
        k.post(20, 379, (430, 330)); u = unit(V(0, E[1] - 62, E[2] - 964)); n = unit(V(0, u[2], -u[1])); n = -n if n[2] < 0 else n; c = V(0, *E[1:]) - u * 48 - n * 96
        k.pad(m, c, (520, 70, 130), np.stack([X, n, np.cross(X, n)], 1), side=-1); q = c - n * 70; m.beam("frame", (0, q[1], 40), q, 74, 74, 9, Y); m.box("frame", c - n * 46, (300, 12, 120), 4, np.stack([X, n, np.cross(X, n)], 1))
    return f
def curl_lever(h, grip, over=False):
    """Arms on the axle of the elbows, with a bar for the hands."""
    def f(k):
        P = h.pivot; g = np.array(grip, float); m = k.fixed; a = k.hinged("arms", h); x = 345; v = (g - P) * [0, 1, 1]; r = np.linalg.norm(v); u = v / r
        for s in (-1, 1): m.beam("frame", (s * W, P[1], 60), (s * W, P[1], P[2] - 20), 50, 76, 9, Y); m.rod("frame", P + X * s * 302, P + X * s * 358, 48, 5, 34); a.rod("frame", P + X * s * 360, P + X * s * 396, 50, 5, 36); a.tube("frame", [P + X * s * 380, P + X * s * 380 + u * (r - 10), P + X * s * 290 + u * r], 20, 60, 22)
        a.rod("steel", P + u * r - X * 300, P + u * r + X * 300, 14, 2, 24); [a.rod("grip", P + u * r + X * s * 130, P + u * r + X * s * 280, 17, 3, 24) for s in (-1, 1)]; k.cam(a, P + X * 378, X, 96, 24); k.stacks[0].lift = wound(h, 190)
    return f
def cross_bench(y=215, z=462):
    def f(k):
        m = k.fixed; k.pad(m, (0, y, z - 38), (1060, 290, 76), side=-1); m.beam("frame", (-470, y, z - 102), (470, y, z - 102), 70, 52, 8)
        for s in (-1, 1): m.beam("frame", (s * 380, y, 40), (s * 380, y, z - 118), 64, 64, 9, Y); m.beam("frame", (s * 380, y - 220, 32), (s * 380, y + 220, 32), 60, 52, 9); k.foot(m, (s * 380, y - 200), (s * 380, y + 200))
    return f
