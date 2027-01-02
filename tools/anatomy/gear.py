"""Equipment that several exercises use: benches, bars, dumbbells, racks, cable stations, and the pieces of the big machines.
Every function returns one that puts its pieces into a Kit."""
import numpy as np
import equipment
from kit import Hinge, Kit, Slide, V, X, Y, Z, turn_x
from mesh import Mesh
from rig import unit
from solver import frame, rot
W = 330                                             # half the distance between the rails of a machine
S = (("R", -1), ("L", 1))

# --- what the hands hold
def level(d):
    """A turn that puts x along d and keeps z as upright as it can."""
    d = unit(d); z = Z - Z @ d * d; z = unit(z) if np.linalg.norm(z) > .05 else unit(V(0, -1, 0) - V(0, -1, 0) @ d * d); return np.stack([d, np.cross(z, d), z], 1)
def between(c): return (c.g["R"] + c.g["L"]) / 2, level(c.g["L"] - c.g["R"])
def in_hand(s):
    def f(c): a = c.axis(s) * (-1 if s == "L" else 1); h = c.R["hand" + s] @ V(0, 0, -1); return c.g[s], frame(a, h)
    return f
def on_body(bone, rest):
    """A bar that lies on the body."""
    return lambda c: (c.moved(bone, rest).g["R"] * .5 + c.moved(bone, rest).g["L"] * .5, np.eye(3))
def barbell(track=between, half=1010, full=False, grip=655):
    def f(k):
        m = k.part("barbell", track=track)
        m.rod("steel", (-grip, 0, 0), (grip, 0, 0), 14, 2, 24)
        for s in (-1, 1):
            m.rod("steel", (s * grip, 0, 0), (s * (grip + 16), 0, 0), 37, 4, 32); m.rod("steel", (s * (grip + 16), 0, 0), (s * half, 0, 0), 24.5, 3, 28); m.rod("accent", (s * (half - 9), 0, 0), (s * (half + 1), 0, 0), 20, 1, 24, False)
            k.sleeve("barbell", (s * (grip + 17), 0, 0), (s, 0, 0), bar=True, full=full, room=half - grip - 30)
    return f
def short_bar(track=between): return barbell(track, 760, grip=480)
def dumbbells(sides="RL"):
    def f(k):
        for s in sides: k.part("dumbbell" + s, track=in_hand(s)).rod("steel", (-64, 0, 0), (64, 0, 0), 14.5, 2, 24); k.weight("dumbbell", "dumbbell" + s, room=64)
    return f
def one_dumbbell(track, half=64): return lambda k: (k.part("dumbbell", track=track).rod("steel", (-half, 0, 0), (half, 0, 0), 15, 2, 24), k.weight("dumbbell", "dumbbell", room=half))
def d_handles(sides="RL"):
    """Loose handles on a strap; the cable pulls at the strap."""
    def f(k):
        for s in sides: m = k.part("handle" + s, track=in_hand(s)); k.handle(m, (0, 0, 0), X, 58, 14, 8)
    return f
def strap(c, s, to, L=95):
    """Where the cable takes over from the two straps of a handle."""
    return c.g[s] + unit(np.array(to, float) - c.g[s]) * L
def cable_bar(half=270, bent=0, grips=None):
    def f(k):
        m = k.part("cablebar", track=between)
        if bent: m.tube("steel", [(-half - 130, 0, -bent), (-half, 0, 0), (half, 0, 0), (half + 130, 0, -bent)], 13, 70, 20)
        else: m.rod("steel", (-half, 0, 0), (half, 0, 0), 13.5, 2, 24)
        for s in (-1, 1):
            if bent: d = unit(V(130, 0, -bent)); m.rod("grip", V(s * half, 0, 0) + d * [s, 1, 1] * 40, V(s * half, 0, 0) + d * [s, 1, 1] * 142, 17, 3, 24, False)
            else: m.rod("rubber", (s * half, 0, 0), (s * (half + 9), 0, 0), 19, 3, 24, False)
        m.rod("steel", (-11, 0, 0), (11, 0, 0), 21, 3, 24, False)
    return f
def v_handle(x=55):
    """Two parallel grips joined in front."""
    def f(k):
        m = k.part("vhandle", track=lambda c: ((c.g["R"] + c.g["L"]) / 2, np.eye(3)))
        for s in (-1, 1): k.handle(m, (s * x, 0, 0), Z, 62, 14.5, 10); [m.tube("steel", [(s * x, 0, q * 70), (s * x * .55, -70, q * 48), (0, -120, 0)], 8, 30, 14, False) for q in (-1, 1)]
        m.rod("steel", (0, -112, 0), (0, -140, 0), 13, 3, 20, False)
    return f
def rope(c, to, L=165):
    """Where the two ends of a rope meet: each end keeps its length."""
    m = (c.g["R"] + c.g["L"]) / 2; h = np.linalg.norm(c.g["R"] - m); return m + unit(np.array(to, float) - m) * np.sqrt(max(L * L - h * h, 400))
def rope_ends(k):
    for s, _ in S:
        m = k.part("rope" + s, track=in_hand(s)); m.rod("rubber", (-62, 0, 0), (50, 0, 0), 14, 4, 20); m.rod("rubber", (-76, 0, 0), (-58, 0, 0), 24, 6, 24, False)

# --- cables
def station(pulley, attach, turn=180, x=None, ratio=.5, name="station", top=2130):
    """A cable tower with a carriage at the height of the exercise. attach(c) -> where the cable ends. The stack rises by what is pulled out."""
    P = np.array(pulley, float)
    def f(k):
        out = rot((0, 0, 1), turn) @ V(0, -1, 0); foot = P * [1, 1, 0] - out * 120; far = lambda c: np.linalg.norm(attach(c) - P)
        start = [None]
        def lift(c):
            if start[0] is None: start[0] = min(far(c.again(t)) for t in np.linspace(0, 1, 9))
            return ratio * (far(c) - start[0])
        column(k, foot, turn, lift, top, name); m = k.part(name + "carriage"); R = rot((0, 0, 1), turn); q = lambda *v: foot + R @ V(*v)
        m.box("frame", q(0, -62, P[2]), (560, 34, 90), 8, R); [m.box("frame", q(s * 230, -8, P[2]), (78, 92, 120), 10, R) for s in (-1, 1)]; m.rod("accent", q(262, -8, P[2]), q(300, -8, P[2]), 17, 5, 24)
        m.box("frame", q(0, -88, P[2]), (54, 40, 76), 7, R); m.pulley(q(0, -112, P[2]), R @ X, 36, 18)
        k.cable(lambda c: [(attach(c), P)])
    return f
def column(k, foot, turn, lift, top, name):
    """Tall uprights around a weight stack."""
    k.tower(foot[1], foot[0], turn, lift, name=name); m = k.part(name + "mast", foot * [1, 1, 0]); R = rot((0, 0, 1), turn); q = lambda *v: np.array(foot) * [1, 1, 0] + R @ V(*v)
    for s in (-1, 1): m.beam("frame", q(s * 230, -8, 62), q(s * 230, -8, top), 52, 60, 8, R @ Y); m.beam("frame", q(s * 230, -130, 32), q(s * 230, 190, 32), 62, 56, 9); m.box("rubber", q(s * 230, -110, 3), (66, 50, 8), 3, R)
    m.beam("frame", q(-256, -8, top), q(256, -8, top), 70, 60, 9); m.beam("frame", q(-230, 170, 32), q(230, 170, 32), 60, 56, 9)
    for s in (-1, 1): m.beam("frame", q(s * 120, 26, 1216), q(s * 120, 26, top - 20), 26, 30, 5, R @ Y)

# --- places to lie, sit and stand
def mat(y0=-950, y1=950, w=640, x=0): return lambda k: k.part("mat", (x, (y0 + y1) / 2, 0)).box("rubber", (x, (y0 + y1) / 2, -8), (w, y1 - y0, 16), 6)
def bench(top=418, y0=-170, y1=900, w=290, x=0):
    def f(k):
        m = k.fixed; k.pad(m, (x, (y0 + y1) / 2, top - 38), (w, y1 - y0, 76), side=-1)
        m.beam("frame", (x, y0 + 60, top - 104), (x, y1 - 60, top - 104), 70, 54, 8)
        for y in (y0 + 110, y1 - 110): m.beam("frame", (x, y, 50), (x, y, top - 120), 64, 64, 9); m.beam("frame", (x - 235, y, 32), (x + 235, y, 32), 60, 52, 9); k.foot(m, (x - 215, y), (x + 215, y))
        m.beam("frame", (x, y0 + 110, 32), (x, y1 - 110, 32), 56, 48, 8)
    return f
def slope(hip_y, hip_z, lean, length=800, w=300, seat=True, flat=250):
    """An adjustable bench: a seat and a back that leans `lean` degrees."""
    def f(k):
        m = k.fixed; T = turn_x(-lean); u, n = T @ Z, T @ Y; b = V(0, hip_y, hip_z) + n * 131; c = b + u * (length / 2 - 30)
        k.pad(m, c, (w, 76, length), T, side=1); g = b + n * 62; m.beam("frame", g + u * 10, g + u * (length - 140), 64, 50, 8, n)
        s = hip_z - 91
        if seat: k.pad(m, (0, hip_y - flat / 2 + 20, s - 38), (w, flat + 130, 76), side=-1); m.beam("frame", (0, hip_y - flat / 2, s - 90), (0, hip_y + 120, s - 90), 64, 44, 8)
        a, q = g + u * 60, g + u * (length * .62); m.beam("frame", (0, hip_y - 30, 40), (0, hip_y - 30, s - 80), 64, 64, 9); y = max(q[1] - 20, hip_y + 320); m.beam("frame", (0, y, 44), q, 50, 50, 8, (0, 1, 0))
        m.beam("frame", (0, hip_y - 30, 32), (0, y, 32), 60, 50, 8)
        for z in (hip_y - 30, y): m.beam("frame", (-240, z, 32), (240, z, 32), 60, 52, 9); k.foot(m, (-220, z), (220, z))
        m.beam("frame", (0, hip_y - 30, s - 90), a, 50, 44, 8, (0, 1, 0)) if seat else None; m.rod("accent", (-58, y - 30, 90), (-32, y - 30, 90), 17, 5, 24)
    return f
def rack(y, z, x=540, low=0):
    """Two uprights with hooks for the bar."""
    def f(k):
        m = k.fixed
        for s in (-1, 1):
            m.beam("frame", (s * x, y, 30), (s * x, y, z + 90), 60, 60, 8, (0, 1, 0)); m.beam("frame", (s * x, y - 330, 32), (s * x, y + 260, 32), 62, 54, 9); k.foot(m, (s * x, y - 305), (s * x, y + 235))
            m.box("accent", (s * x, y - 38, z - 10), (40, 18, 60), 4); m.box("rubber", (s * x, y - 66, z - 26), (38, 62, 12), 4); m.box("accent", (s * x, y - 94, z - 10), (38, 10, 40), 3)
            for h in range(6): m.rod("hole", (s * x - 30.6, y, z - 120 - 90 * h), (s * x + 30.6, y, z - 120 - 90 * h), 10, .5, 14, False)
        m.beam("frame", (-x, y + 230, 32), (x, y + 230, 32), 56, 50, 8)
    return f
def smith(y, grip_half=560, top=2120, back=260):
    """A bar on two carriages that run on vertical guides."""
    def f(k):
        m = k.fixed; x = 625
        for s in (-1, 1):
            m.rod("steel", (s * x, y, 70), (s * x, y, top - 30), 15, 2, 22); m.beam("frame", (s * x, y + 90, 40), (s * x, y + 90, top), 62, 74, 9, (0, 1, 0)); m.beam("frame", (s * x, y - 420, 36), (s * x, y + back + 120, 36), 70, 62, 9); m.box("frame", (s * x, y + 30, top - 20), (80, 180, 60), 10); m.box("frame", (s * x, y + 30, 66), (70, 120, 30), 6)
            k.foot(m, (s * x, y - 390), (s * x, y + back + 90)); [m.rod("steel", (s * (x - 34), y + 62, z), (s * (x - 34), y + 30, z), 8, 2, 14, False) for z in range(420, 1900, 150)]
        m.beam("frame", (-x, y + 90, top), (x, y + 90, top), 74, 62, 9); m.beam("frame", (-x, y + back + 90, 36), (x, y + back + 90, 36), 66, 58, 9)
        b = k.part("smithbar", track=lambda c: (V(0, c.g["R"][1], c.g["R"][2]), np.eye(3)))
        b.rod("steel", (-x + 30, 0, 0), (x - 30, 0, 0), 14.5, 2, 24)
        for s in (-1, 1):
            b.box("frame", (s * x, 0, 0), (66, 62, 130), 9); b.rod("steel", (s * (x + 32), 0, 0), (s * (x + 46), 0, 0), 37, 4, 32); b.rod("steel", (s * (x + 46), 0, 0), (s * (x + 330), 0, 0), 24.5, 3, 28); b.box("accent", (s * (x - 36), 0, 0), (6, 30, 84), 2); k.sleeve("smithbar", (s * (x + 47), 0, 0), (s, 0, 0), bar=True, room=270)
    return f
def frame_bars(half=620, z=2140, y=-82, r=16, dips=None):
    """A pull-up bar between two posts."""
    def f(k):
        m = k.fixed; m.rod("steel", (-half, y, z), (half, y, z), r, 2, 24)
        for s in (-1, 1): m.beam("frame", (s * (half + 30), y, 40), (s * (half + 30), y, z + 50), 70, 70, 10, (0, 1, 0)); m.beam("frame", (s * (half + 30), y - 480, 36), (s * (half + 30), y + 480, 36), 70, 62, 9); m.rod("steel", (s * half, y, z), (s * (half - 12), y, z), 34, 3, 28, False); k.foot(m, (s * (half + 30), y - 450), (s * (half + 30), y + 450))
        m.beam("frame", (-half, y + 440, 36), (half, y + 440, 36), 66, 58, 9)
    return f

# --- pieces of the seated machines
def floor_feed(k, y, rear, cam_z, r):
    """The cable from a disc on the front axle, under the seat, to the stack behind."""
    m = k.fixed
    for s in (-1, 1): m.beam("frame", (s * 30, y + r, 50), (s * 30, rear - 40, 50), 10, 60, 3)
    m.pulley((0, y + r * .2, 54), X, 32, 18); q = y + r; k.line(V(0, q, cam_z), V(0, y + r * .2 + 32, 60)); k.line(V(0, y + r * .2 + 20, 30), V(0, rear - 40, 30))
def press_arms(h, grip, x=382, bend=26, cam=110, half=70, d=X, stub=True):
    """Two arms on one axle across the machine, with a grip at the end of each."""
    def f(k):
        m = k.hinged("arms", h); P = h.pivot * [0, 1, 1]; g = np.array(grip, float); v = (g - P) * [0, 1, 1]; R = np.linalg.norm(v); u = v / R; n = np.cross(u, X)
        m.rod("steel", P - X * (x + 30), P + X * (x + 30), 23, 3, 30)
        for s in (-1, 1):
            o = lambda a, r, w=0: P + X * a * s + u * r + n * w
            m.rod("frame", P + X * s * (x - 20), P + X * s * (x + 26), 46, 5, 36); m.rod("steel", P + X * s * (x + 25), P + X * s * (x + 34), 20, 3, 6)
            m.tube("frame", [o(x + 3, 20), o(x + 3, R * .7, bend), o(x + 3, R - 40, bend * .4), o(x + 3, R + 36)], 24, 90, 24); m.box("frame", o(x + 3, R), (58, 58, 74), 12, np.stack([X, np.cross(u, X), u], 1))
            gx = abs(g[0]); m.rod("steel", o(gx - 80, R), o(x - 8, R), 13, 2, 22) if d is X else None
            if d is X: m.turned("grip", o(gx - 76, R), o(gx + half, R), [(0, 0), (0, 15), (3, 19), (8, 19), (11, 15.5), (half + 65, 15.5), (half + 68, 19), (half + 73, 19), (half + 76, 15), (half + 76, 0)], 26)
            else: e = np.array(d, float) * [s, 1, 1]; c = V(gx * s, 0, 0) + (g * [0, 1, 1]); k.handle(m, c, e, 64, 15.5, 8); m.tube("steel", [o(x + 3, R), c + e * 84, c + e * 66], 12, 30, 18); m.tube("steel", [o(x + 3, R - 60), c - e * 84, c - e * 66], 12, 30, 18)
            m.rod("accent", o(x + 3, R + 37), o(x + 3, R + 41), 27, 1, 30, False)
        if cam: k.cam(m, P, X, cam, 30)
    return f
def seated(hip_y=0, hip_z=470, lean=5, front=-420, rear=470, back=640, seat=(430, 430), lift=None, foot=(0, 300, 66), top=1185, cross=(), feed=True, w=W, bw=330, sy=-88):
    """Base, seat and backrest, with the weight stack behind."""
    def f(k):
        k.base(front, rear + 170, w, cross); k.post(hip_y + sy, hip_z - 91, seat); k.fixed.beam("frame", (0, hip_y + sy, 226), (0, hip_y + 200, 130), 52, 52, 8); k.fixed.beam("frame", (0, hip_y + sy, 36), (0, rear, 36), 56, 50, 8)
        if back: b = k.backrest(hip_y, hip_z, lean, foot, back, bw); rear is not None and k.fixed.beam("frame", b(back * .74), (0, rear - 40, min(top, 1185) - 175), 52, 52, 8); k.fixed.beam("frame", (-220, rear - 40, min(top, 1185) - 175), (220, rear - 40, min(top, 1185) - 175), 52, 52, 8)
        k.tower(rear, lift=lift, top=top, feed=feed)
    return f
def wound(h, r): return lambda c: r * np.radians(abs(h.deg - h.start) * c.t)

def approved_press(hip_y, hip_z, lean, g0, g1):
    """The chest press that damian approved, as it was."""
    o = equipment.chest_press(hip_y, hip_z, lean, g0, g1)
    def f(k):
        k.fixed = k.part("frame"); k.parts["frame"].mesh = o["groups"]["frame"][1]; at = lambda c: o["at"](c.g["R"]); k.part("arms", o["groups"]["arms"][0], lambda c: (o["groups"]["arms"][0], turn_x(at(c)[0]))); k.parts["arms"].mesh = o["groups"]["arms"][1]
        from kit import Stack
        k.stacks.append(Stack((0, o["stack"].y, 112), 0, lambda c: at(c)[1])); k.cable(lambda c: at(c)[2])
    return f, o["pivot"]
