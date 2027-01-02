"""The movement and equipment of every built-in exercise. Millimetres; the figure faces -y, the right hand is at x < 0.
Each entry: start pose, end pose, equipment (see gear.py and machines.py), camera angle (0 front, 90 from the figure's left side).
`drive` lets a machine lead the body: what is listed goes along with an axle or a slide, so that hands and feet stay on it."""
import numpy as np
from rig import J, unit
from kit import Hinge, Kit, Slide, V, X, Y, Z
from solver import rot
import solver
import gear as G
IN, OUT, FWD, UP, BACK = (1, 0, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1), (0, 1, 0)     # where the right thumb points
ALL, PIVOTS = {}, {}

def add(i, a, b, *gear, yaw=60, pitch=8, hold=False, drive=(), pivot=None, down=False, mid=None, then=()):
    """down: the movement starts at the top, so the first half lowers the weight."""
    ALL[i] = dict(a=a, b={**a, **b}, gear=gear, yaw=yaw, pitch=pitch, hold=hold, drive=drive, down=down, mid=mid, then=then)
    if pivot: PIVOTS[i] = pivot
def like(i, base, a={}, b={}, gear=None, pivot=None, **o):
    """The same movement with other hands, another seat or other equipment."""
    m = ALL[base]; ALL[i] = {**m, "a": {**m["a"], **a}, "b": {**m["b"], **a, **{k: v for k, v in m["b"].items() if k not in a}, **b}, "gear": m["gear"] if gear is None else gear, **o}
    if pivot is not None: PIVOTS[i] = pivot
    elif base in PIVOTS: PIVOTS[i] = PIVOTS[base]

class Context:
    def __init__(self, i, t):
        m = ALL[i]; self.id, self.t = i, t; p = solver.blend(m["a"], m["b"], t, PIVOTS.get(i, {}), m["mid"])
        for h, keys in m["drive"]:
            for k in keys.split():
                s = m["a"].get(k, solver.REST.get(k)); base = k.rstrip("L")
                p[k] = h.point(s, t) if base in ("h", "f") else h.at(t) @ np.array(s, float) if np.ndim(s) else s + (h.start + (h.deg - h.start) * t) * (1 if base == "fp" else 1)
        for f in m["then"]: f(p, t)
        self.p = p; self.R, self.P, self.g = solver.solve(p)
    def again(self, t): return Context(self.id, t)
    def axis(self, s):
        """The direction the thumb of a closed hand points to."""
        return unit(self.R["hand" + s] @ np.array([-1.0 if s == "R" else 1.0, 0, 0]))
    def point(self, bone, along, front=0, side="R"):
        """A place on a limb: millimetres along it and in front of it."""
        a, b = {"shin": ("knee", "ankle"), "thigh": ("hip", "knee"), "chest": ("chest", "chest"), "clavicle": ("clavicle", "shoulder"), "upperArm": ("shoulder", "elbow")}[bone]
        d = unit(J[b] - J[a]) if a != b else np.zeros(3); n = bone if bone == "chest" else bone + side
        return self.P[n] + self.R[n] @ ((d * along + np.array([0, -1.0, 0]) * front) * ([1, 1, 1] if side == "R" else [-1, 1, 1]))
    def moved(self, bone, rest):
        """Something that lies on the body instead of in the hands."""
        q = self.P[bone] + self.R[bone] @ (np.array(rest, float) - J[bone]); out = Context.__new__(Context); out.__dict__ = {**self.__dict__, "g": {"R": q - [200, 0, 0], "L": q + [200, 0, 0]}}; return out

# --- what depends on the rest of the body: functions for `then`, which change a pose p at the moment t
def body_point(p, bone, rest):
    R, P, _ = solver.solve(p); j = J[solver.REST_JOINT[bone if bone in solver.REST_JOINT else bone[:-1]]]; return P[bone] + R[bone] @ (np.array(rest, float) - j), R[bone]
def hands(bone, rest, ha=None, hp=None, y=None, left=None):
    """The hands stay at a place of the body (given for the standing figure). y: the body moves so that this place stays above a line on the floor."""
    def f(p, t):
        q, R = body_point(p, bone, rest)
        if y is not None: p["hy"] += y - q[1]; q = q + [0, y - q[1], 0]
        p["h"] = q; p["hL"] = body_point(p, bone, np.array(rest, float) * [-1, 1, 1] if left is None else left)[0]
        for k, v in (("ha", ha), ("hp", hp)):
            if v is not None: p[k] = R @ np.array(v, float); p[k + "L"] = R @ (np.array(v, float) * [-1, 1, 1])
    return f
def pinned(bone, rest, at):
    """A place of the body stays where it is, such as the back on the edge of a bench."""
    def f(p, t): d = np.array(at, float) - body_point(p, bone, rest)[0]; p["hy"] += d[1]; p["hz"] += d[2]
    return f
BALL, HEEL = V(0, -81, -50), V(0, 45, -71)           # the joint of the toes stands 21 mm above the floor
def on_toes(ball, fp, part=BALL):
    """Where the ankle is when the foot is turned by fp around the ball of the foot (or the heel)."""
    return np.array(ball, float) - rot(X, fp) @ part
def toes(ball, side="", part=BALL, flat=0):
    def f(p, t):
        fp = p.get("fp" + side, p["fp"]); g = np.array(ball(t) if callable(ball) else ball, float); p["f" + side] = on_toes(g + rot(X, flat) @ Z * (21 if part is BALL else 0), fp, part)
        if part is BALL: p["tp" + side] = np.clip(fp - flat, -25, 66)
    return f

_kits = {}
def kit(i):
    if i not in _kits:
        k = Kit()
        for f in ALL[i]["gear"]: f(k)
        if not k.parts["frame"].mesh.looks: del k.parts["frame"]
        _kits[i] = k
    return _kits[i]
def evaluate(i, t): c = Context(i, t); return c.R, c.P, kit(i), c

def joints(pose): R, P, _ = solver.solve({**solver.REST, **{k: np.array(v, float) if np.ndim(v) else v for k, v in pose.items()}}); return P
def elbow(pose): return joints(pose)["forearm0R"]
def knee(pose): return joints(pose)["shinR"]

# --- body positions
def sit(y=0, z=470, lean=0, feet=-440, wide=-150, **k): return {**dict(hy=y, hz=z, pitch=-lean, f=(wide, y + feet, 71), kp=(-.15, -1, .6)), **k}
SUP = dict(hy=60, hz=505, pitch=-90, f=(-250, -330, 71), kp=(-.45, -.8, 1), neck=8)                       # on a flat bench
STAND = dict(f=(-110, -66, 71), h=(-225, -110, 770), hp=(-.3, 1, 0))
HANG = dict(hy=-82, f=(-80, 40, 560), kp=(-.1, -1, -.2), fp=35)
FLOOR = dict(f=(-80, 640, 184), fp=62, kp=(-.1, 0, -1))                                                  # on the toes, face down
LOOSE = dict(loose=8)                                                                                    # a handle that turns with the hand

import poses_upper, poses_lower                                                                          # fill ALL
