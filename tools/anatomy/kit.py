"""The equipment of one exercise: solid pieces that only move as a whole, cables between pulleys, weight stacks and places for plates.
Nothing is stretched: every moving piece has one place and one turn per moment. Millimetres; the figure faces -y."""
import numpy as np
from mesh import Mesh
from rig import unit
from solver import rot

def turn_x(deg): return rot((1, 0, 0), deg)
V = lambda *x: np.array(x, float)
X, Y, Z = V(1, 0, 0), V(0, 1, 0), V(0, 0, 1)

class Hinge:
    """Turns around an axle by `deg` during the movement. What is held or carried goes along on an arc."""
    def __init__(self, pivot, axis, deg, start=0): self.pivot, self.axis, self.deg, self.start = np.array(pivot, float), unit(np.array(axis, float)), deg, start
    def at(self, t): return rot(self.axis, self.start + (self.deg - self.start) * t) if self.start + (self.deg - self.start) * t else np.eye(3)
    def point(self, p, t): return self.pivot + self.at(t) @ (np.array(p, float) - self.pivot)
    def track(self, c): return self.pivot, self.at(c.t)
    def mirrored(self): return Hinge(self.pivot * [-1, 1, 1], self.axis * [1, -1, -1], self.deg, self.start)
class Slide:
    """Goes along a straight guide."""
    def __init__(self, way, pivot=(0, 0, 0)): self.way, self.pivot = np.array(way, float), np.array(pivot, float)
    def at(self, t): return np.eye(3)
    def point(self, p, t): return np.array(p, float) + self.way * t
    def track(self, c): return self.pivot + self.way * c.t, np.eye(3)
    def mirrored(self): return Slide(self.way * [-1, 1, 1], self.pivot * [-1, 1, 1])

class Part:
    def __init__(self, pivot, track): self.mesh, self.pivot, self.track = Mesh(), np.array(pivot, float), track
    def place(self, c): return self.track(c) if self.track else (self.pivot, np.eye(3))
class Stack:
    """Where a weight stack stands. The app draws the plates, because how many of them move depends on the weight of the set."""
    plates, pitch, size = 20, 24, (262, 104, 21.5)
    def __init__(self, at, turn, lift): self.at, self.turn, self.lift = np.array(at, float), turn, lift

class Kit:
    def __init__(self): self.parts, self.stacks, self.loads, self.ropes = {}, [], [], []; self.fixed = self.part("frame")
    def part(self, name, pivot=(0, 0, 0), track=None):
        if name not in self.parts: self.parts[name] = Part(pivot, track)
        return self.parts[name].mesh
    def hinged(self, name, h): return self.part(name, h.pivot, h.track)
    def cable(self, f): self.ropes.append(f)                  # f(c) -> [(a, b)...]
    def line(self, *pts): self.ropes.append(lambda c: list(zip(pts, pts[1:])))
    def cables(self, c): return [(np.array(a, float), np.array(b, float)) for f in self.ropes for a, b in f(c)]
    def sleeve(self, part, at, axis, share=.5, bar=False, full=False, room=400):
        """A place for plates: they are put on at `at` and go on along `axis`. share: how much of the weight hangs here; bar: the weight includes the bar."""
        self.loads.append(dict(kind="plates", part=part, at=np.array(at, float), axis=unit(np.array(axis, float)), share=share, bar=bar, full=full, room=room))
    def weight(self, kind, part, at=(0, 0, 0), axis=(1, 0, 0), **k): self.loads.append(dict(kind=kind, part=part, at=np.array(at, float), axis=unit(np.array(axis, float)), **k))

    # --- pieces that many machines share
    def tower(self, y, x=0, turn=0, lift=None, top=1185, name="tower", feed=True):
        """A weight stack in its frame. turn 180: it stands in front of the figure and shows its plates to it."""
        pose = rot((0, 0, 1), turn); at = V(x, y, 0); m = self.part(f"{name}", at, None); m0 = Mesh(); column(m0, top); move(m, m0, lambda v: v @ pose.T + at, pose)
        s = Stack(at + [0, 0, 112], turn, lift or (lambda c: 0.0)); self.stacks.append(s); head = 112 + 20 * 24 + 24
        if feed: self.cable(lambda c: [(at + pose @ V(0, -36, 66), at + pose @ V(0, -36, top - 62)), (at + V(0, 0, top - 47), at + V(0, 0, head + s.lift(c)))])
        return at
    def base(self, y0, y1, W=330, cross=()):
        m = self.fixed
        for k in (-1, 1):
            m.beam("frame", (k * W, y0, 40), (k * W, y1, 40), 62, 74, 10)
            for y in (y0 + 30, y1 - 30): m.box("rubber", (k * W, y, 4), (78, 70, 9), 3)
        for y in (*cross, y1 - 30): m.beam("frame", (-W, y, 40), (W, y, 40), 62, 62, 9)
    def post(self, y, z, size=(430, 430), pad=78, knob=True, x=0):
        """A seat on a telescopic post. z: the top of the cushion."""
        m = self.fixed; p = V(x, y, 0); t = z - pad - 2
        m.beam("frame", p + [0, 0, 60], p + [0, 0, min(262, t - 60)], 84, 84, 10); m.beam("steel", p + [0, 0, min(250, t - 70)], p + [0, 0, t - 14], 62, 62, 7); m.box("frame", p + [0, 0, t - 8], (size[0] * .62, size[1] * .7, 14), 4)
        if knob: m.rod("steel", p + [-42, 0, 226], p + [-70, 0, 226], 8, 2); m.rod("accent", p + [-68, 0, 226], p + [-100, 0, 226], 19, 5, 24)
        m.box("pad", (x, y, z - pad / 2), (*size, pad), 27, None, 7, 6, 4); m.box("pad_edge", (x, y, t + 6), (size[0] - 26, size[1] - 26, 16), 5)
    def backrest(self, hip_y, hip_z, lean, foot, length=640, w=330, arm=None):
        """Leans with the back; its beam ends at `foot` on the floor. Returns a function (up along the back, behind it) -> place."""
        m = self.fixed; T = turn_x(-lean); u, n = T @ Z, T @ Y; b0 = V(0, hip_y, hip_z) + n * 131; mid = length / 2 + 10
        m.box("pad", b0 + u * mid, (w, 78, length), 28, T, 7, 6, 4); m.box("pad_edge", b0 + u * mid + n * 36, (w - 24, 16, length - 26), 5, T)
        b = b0 + n * 78; m.beam("frame", b + u * (length - 40), b - u * 60, 60, 72, 9, (0, 1, 0)); m.beam("frame", b - u * 60, foot, 60, 72, 9, (0, 1, 0))
        for k in (150, length - 140): m.box("frame", b0 + u * k + n * 46, (200, 10, 70), 3, T)
        return lambda up, back=0: b + u * up + n * back
    def pad(self, m, c, size, turn=None, edge=True, side=1):
        """A cushion with its board on the side away from the body (along the thinnest side of the box)."""
        k = int(np.argmin(size)); T = np.eye(3) if turn is None else turn; m.box("pad", c, size, min(26, size[k] * .36), T, 6, 5, 3)
        if edge: s = np.array(size, float) - 22; s[k] = 14; o = np.zeros(3); o[k] = side * (size[k] / 2 - 2); m.box("pad_edge", np.array(c, float) + T @ o, s, 4, T)
    def roller(self, m, a, b, r=48):
        """A round cushion on a steel tube."""
        a, b = np.array(a, float), np.array(b, float); d = unit(b - a); L = np.linalg.norm(b - a)
        m.turned("pad", a, b, [(0, 0), (0, r - 14), (4, r - 5), (12, r), (L - 12, r), (L - 4, r - 5), (L, r - 14), (L, 0)], 30)
        for p, q in ((a, -d), (b, d)): m.rod("steel", p - q * 2, p + q * 7, r * .5, 2, 24, False)
    def handle(self, m, c, d, half=66, r=15.5, shaft=18):
        """A rubber grip, middle c, along d."""
        c, d = np.array(c, float), unit(np.array(d, float)); a = c - d * half; L = 2 * half
        m.turned("grip", a, c + d * half, [(0, 0), (0, r), (3, r + 3.5), (8, r + 3.5), (11, r), (L - 11, r), (L - 8, r + 3.5), (L - 3, r + 3.5), (L, r), (L, 0)], 26); m.rod("steel", a - d * shaft, c + d * (half + shaft), 11, 2, 20, False)
    def axle(self, m, c, d=X, half=60, r=46):
        c, d = np.array(c, float), unit(np.array(d, float)); m.rod("frame", c - d * half, c + d * half, r, 5, 36)
        for s in (-1, 1): m.rod("steel", c + d * s * (half - 1), c + d * s * (half + 6), r * .55, 2, 30, False); m.bolt(c + d * s * (half + 5), d * s, r * .2)
    def cam(self, m, c, d=X, r=120, w=26):
        """The disc that winds the cable up."""
        c, d = np.array(c, float), unit(np.array(d, float)); a = c - d * w / 2
        m.turned("frame", a, c + d * w / 2, [(0, 0), (0, r), (5, r), (w / 2 - 4, r - 6), (w / 2 + 4, r - 6), (w - 5, r), (w, r), (w, 0)], 48, False)
        s = unit(np.cross(d, Z if abs(d[2]) < .9 else X)); q = np.cross(d, s)
        for k in range(6): e = np.cos(k * np.pi / 3) * s + np.sin(k * np.pi / 3) * q; m.rod("hole", a + e * r * .62 - d * .6, c + d * (w / 2 + .6) + e * r * .62, r * .13, .5, 16, False)
    def foot(self, m, *at):
        for p in at: m.box("rubber", (p[0], p[1], 4), (74, 74, 9), 3)

def move(into, mesh, f, R=np.eye(3)):
    for look, (v, n, g) in mesh.parts().items(): into.put(look, f(v), n @ R.T, g)
    for s in mesh.solids: into.solids.append(("box", f(s[1]), s[2], R @ s[3]) if s[0] == "box" else ("cyl", f(s[1]), f(s[2]), s[3]))

def column(m, top=1185, w=440):
    """Uprights, guide rods and the cover of a weight stack, around its middle."""
    for k in (-1, 1):
        m.beam("frame", (k * w / 2, 26, 60), (k * w / 2, 26, top), 46, 66, 9, (0, 1, 0)); m.rod("steel", (k * 92, 0, 84), (k * 92, 0, top - 20), 11, 2, 18); m.rod("rubber", (k * 92, 0, 84), (k * 92, 0, 110), 24, 4, 22)
        m.box("accent", (k * (w / 2 + 23.5), 26, top - 150), (2, 5, 190), .8, solid=False)
        for z in (130, top - 60): m.bolt((k * (w / 2 + 23), 26, z), (k, 0, 0))
    m.box("frame", (0, 0, top + 8), (w + 52, 112, 62), 12); m.box("frame", (0, 0, 66), (w, 96, 36), 6)
    m.box("plastic", (0, 74, (top + 90) / 2), (w - 90, 6, top - 150), 2.5); m.pulley((0, 0, top - 62), (1, 0, 0), 40); m.pulley((0, -36, 52), (1, 0, 0), 34, 18)
    m.beam("frame", (-w / 2 - 23, 0, 32), (w / 2 + 23, 0, 32), 110, 50, 8)
