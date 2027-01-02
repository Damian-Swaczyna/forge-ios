"""Turns a short description of a pose into the position and rotation of every joint."""
import numpy as np
from rig import BONES, FORE, HAND, INDEX, J, TWIST, unit

M = np.diag([-1.0, 1, 1])
def rot(axis, deg):
    a = unit(np.array(axis, float)); t = np.radians(deg); K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K
def frame(d, s):
    """Columns: direction d, then s made perpendicular to it, then their cross product."""
    d = unit(d); s = unit(s - (s @ d) * d); return np.stack([d, s, np.cross(d, s)], 1)
def turn(d0, s0, d1, s1): return frame(d1, s1) @ frame(d0, s0).T
def two_bones(root, target, a, b, pole):
    """Middle joint of a two-part limb. `pole` is where the elbow or knee points."""
    v = target - root; L = np.linalg.norm(v); d = unit(v); L = np.clip(L, abs(a - b) + 5, a + b - 2)
    x = (a * a - b * b + L * L) / (2 * L); h = np.sqrt(max(a * a - x * x, 0)); p = pole - (pole @ d) * d
    return root + d * x + unit(p) * h, root + d * L

CUT = -195
REST = dict(hy=-82, hz=841, loose=90, pitch=0, roll=0, yaw=0, lum=0, chest=0, neck=0, twist=0, shrug=0, reach=0,
            h=(-225, -110, 770), hp=(-.3, 1, 0), ha=(0, -1, 0), curl=1, wrist=0,
            f=(-92, -66, 71), fp=0, tp=0, align=0, out=8, kp=(-.12, -1, 0))
GRIP = J["grip"]                          # the middle of a bar in the closed hand
FIST = (55, 89, 24)                       # how far each finger joint closes around a bar
THUMB = (-63, -24, 103, 47)

def halfway(a, b):
    """The turn in the middle of two turns."""
    d = a.T @ b; c = np.clip((np.trace(d) - 1) / 2, -1, 1); t = np.arccos(c); v = np.array([d[2, 1] - d[1, 2], d[0, 2] - d[2, 0], d[1, 0] - d[0, 1]])
    return a @ rot(v, np.degrees(t) / 2) if np.linalg.norm(v) > 1e-6 else a

def part_way(a, b, axis, start=-180):
    """Half of the way from a to b for a limb along `axis`: half of the swing and half of the turning around itself.
    `start`: where the turning is cut open, at a place that no joint reaches."""
    u, v = a @ axis, b @ axis; n = np.cross(u, v); k = np.linalg.norm(n); deg = np.degrees(np.arctan2(k, u @ v)); n = n / k if k > 1e-6 else np.array([1.0, 0, 0])
    d = (rot(n, deg) @ a).T @ b; e = unit(np.cross(axis, [0, 1.0, 0])); w = d @ e; turned = np.degrees(np.arctan2(np.cross(e, w) @ axis, e @ w)); turned = (turned - start) % 360 + start
    return rot(n, deg / 2) @ a @ rot(axis, turned / 2)

def blend(a, b, t, pivots={}, mid=None):
    """Between two poses. A hand or foot with a pivot swings around it instead of moving in a straight line."""
    out = {}
    look = lambda q, k: q[k] if k in q else q.get(k[:-1], REST[k[:-1]]) if k not in REST else REST[k]      # "fL" falls back to "f"
    for k in {**REST, **a, **b}:
        x, y = np.array(look(a, k), float), np.array(look(b, k), float); v = x + (y - x) * t
        if mid and k in mid: v = x * (1 - t) * (1 - 2 * t) + 4 * t * (1 - t) * np.array(mid[k], float) + y * t * (2 * t - 1)      # through a third pose in the middle
        if k in pivots:
            c = np.array(pivots[k], float); p, q = x - c, y - c; lp, lq = np.linalg.norm(p), np.linalg.norm(q); w = np.arccos(np.clip(p @ q / lp / lq, -1, 1))
            v = c + (np.sin((1 - t) * w) * p / lp + np.sin(t * w) * q / lq) / np.sin(w) * (lp + (lq - lp) * t)
        out[k] = v if v.ndim else float(v)
    return out

def solve(p):
    """Returns (rotation, joint position) per bone, plus the grip points."""
    R, P = {}, {}
    base = rot((0, 0, 1), p["yaw"]) @ rot((0, 1, 0), p["roll"]) @ rot((1, 0, 0), p["pitch"])
    hip0 = np.array([0, J["hip"][1], J["hip"][2]]); hip = np.array([0, p["hy"], p["hz"]])
    if "hx" in p: hip[0] = p["hx"]
    R["pelvis"] = base; P["pelvis"] = hip + base @ (J["pelvis"] - hip0)
    def child(b, parent, local): R[b] = R[parent] @ local; P[b] = P[parent] + R[parent] @ (J[b] - J[parent])
    child("lumbar", "pelvis", rot((1, 0, 0), p["lum"]) @ rot((0, 0, 1), p["twist"] * .4))
    child("chest", "lumbar", rot((1, 0, 0), p["chest"]) @ rot((0, 0, 1), p["twist"] * .6))
    child("head", "chest", rot((1, 0, 0), p["neck"]))
    grips, twist = {}, {}
    for s in "RL":
        m = np.eye(3) if s == "R" else M
        get = lambda k: (np.array(p[k + "L"], float) if np.ndim(p[k + "L"]) else p[k + "L"]) if s == "L" and k + "L" in p else (m @ np.array(p[k], float) if np.ndim(p[k]) else p[k])
        Rc, Pc = m @ R["chest"] @ m, m @ P["chest"]; Rp, Pp = m @ R["pelvis"] @ m, m @ P["pelvis"]
        vec = lambda k: m @ get(k) if np.ndim(get(k)) else get(k)
        target, pole, axis = vec("h"), unit(vec("hp")), unit(vec("ha"))
        # The shoulder blade follows an arm that is raised above the horizontal.
        sc = Pc + Rc @ (J["clavicle"] - J["chest"]); sh = Pc + Rc @ (J["shoulder"] - J["chest"])
        up = (Rc.T @ unit(target - sh))[2]; lift = p["blade"] if "blade" in p else 26 * np.clip((up + .15) / 1.1, 0, 1) + p["shrug"]
        Rcl = Rc @ rot((0, 1, 0), lift) @ rot((0, 0, 1), p["reach"])
        shoulder = sc + Rcl @ (J["shoulder"] - J["clavicle"])
        la, lb = np.linalg.norm(J["elbow"] - J["shoulder"]), np.linalg.norm(J["wrist"] - J["elbow"])
        wrist = target.copy(); d0 = J["knuckles"] - J["wrist"]; a0 = np.array([-1.0, 0, 0])
        if "hang" in p:                   # straight arms: how high the hands are follows from the shoulders
            d = target - shoulder; target = np.array([target[0], target[1], shoulder[2] - np.sqrt(max(p["hang"] ** 2 - d[0] ** 2 - d[1] ** 2, 1e4))]); wrist = target.copy()
        given = axis
        for _ in range(12):
            elbow, w = two_bones(shoulder, wrist, la, lb, pole); fd = unit(w - elbow)
            # A loose handle turns with the hand, so that the wrist stays nearly straight.
            axis = given; tilt = np.degrees(np.arcsin(np.clip(axis @ fd, -1, 1))); over = tilt - np.clip(tilt, -get("loose"), get("loose"))
            if abs(over) > .01: q = np.cross(axis, fd); axis = rot(q, -over) @ axis
            # The hand is turned around the grip first, then the wrist can bend a little.
            Rh = rot(axis, p["wrist"]) @ (frame(axis, fd) @ frame(a0, d0).T)
            wrist = wrist * .3 + .7 * (target - Rh @ (GRIP - J["wrist"]))
        u = unit(elbow - shoulder); u0 = J["elbow"] - J["shoulder"]; f0 = np.array([0, -1.0, 0]); n0 = np.cross(unit(u0), f0)
        bend = fd - (fd @ u) * u; f = unit(bend) if np.linalg.norm(bend) > .12 else unit(-(pole - (pole @ u) * u))
        Ru = turn(u0, f0, u, f); n = np.cross(u, f); fd0 = J["wrist"] - J["elbow"]
        Rf = turn(fd0, n0, fd, n)
        # What is left between forearm and hand is the turning of the forearm, spread over its length.
        a, b = Rf @ a0, Rh @ a0; a = unit(a - (a @ fd) * fd); b = unit(b - (b @ fd) * fd)
        ang = np.degrees(np.arctan2(np.cross(a, b) @ fd, a @ b))
        if ang > 60: ang -= 360           # supinated 0, palm down about -180
        grips[s] = m @ target
        twist[s] = ang
        out = {"clavicle": (Rcl, sc), "upperArm": (Ru, shoulder), "shoulderHalf": (part_way(Rcl, Ru, unit(u0), CUT), shoulder), "elbowHalf": (halfway(Ru, Rf), elbow)}
        for k, b in enumerate(FORE): out[b] = (rot(fd, ang * k / (TWIST - 1)) @ Rf, elbow)
        out["hand"] = (Rh, w); q = w + Rh @ (J["finger1"] - J["wrist"]); turned = 0; c = get("curl")
        for k, deg in enumerate(FIST):
            turned += deg * c; r = Rh @ rot(HAND[:, 1], turned); out[f"finger{k + 1}"] = (r, q)
            if k < 2: q = q + r @ (J[f"finger{k + 2}"] - J[f"finger{k + 1}"])
        # The thumb comes round in front of the palm and closes over the fingers.
        t1 = Rh @ rot(HAND[:, 0], THUMB[0] * c) @ rot(HAND[:, 2], THUMB[1] * c); q = w + Rh @ (J["thumb1"] - J["wrist"])
        out["thumb1"] = (t1, q); out["thumb2"] = (t1 @ rot(HAND[:, 1], THUMB[2] * c) @ rot(HAND[:, 2], THUMB[3] * c), q + t1 @ (J["thumb2"] - J["thumb1"]))
        # --- leg
        hj = Pp + Rp @ (J["hip"] - J["pelvis"]); ankle, kp = vec("f"), unit(vec("kp")); fp = get("fp")
        la, lb = np.linalg.norm(J["knee"] - J["hip"]), np.linalg.norm(J["ankle"] - J["knee"])
        knee, an = two_bones(hj, ankle, la, lb, kp); t = unit(knee - hj); sd = unit(an - knee)
        bend = sd - (sd @ t) * t; f = unit(bend) if np.linalg.norm(bend) > .06 else unit(-(kp - (kp @ t) * t))
        t0, b0 = J["knee"] - J["hip"], np.array([0, 1.0, 0]); Rt = turn(t0, b0, t, f)
        Rs = turn(J["ankle"] - J["knee"], np.cross(unit(t0), b0), sd, np.cross(t, f))
        out["thigh"] = (Rt, hj); out["shin"] = (Rs, knee); out["hipHalf"] = (halfway(Rp, Rt), hj); out["kneeHalf"] = (halfway(Rt, Rs), knee)
        Rft = rot((0, 0, 1), -p["out"]) @ rot((1, 0, 0), fp) if not p["align"] else Rs @ rot((1, 0, 0), fp)
        out["foot"] = (Rft, an); out["toes"] = (Rft @ rot((1, 0, 0), -get("tp")), an + Rft @ (J["ball"] - J["ankle"]))      # tp: how far the toes bend up
        for b_, (r, q) in out.items(): R[b_ + s], P[b_ + s] = m @ r @ m, m @ q
    return R, P, grips

def pack(R, P): return np.stack([R[b] for b in BONES]), np.stack([P[b] for b in BONES])
REST_JOINT = {"pelvis": "pelvis", "lumbar": "lumbar", "chest": "chest", "head": "head", "clavicle": "clavicle", "shoulderHalf": "shoulder", "upperArm": "shoulder", "elbowHalf": "elbow", **{b: "elbow" for b in FORE},
              "hand": "wrist", **{b: b for b in ("finger1", "finger2", "finger3", "thumb1", "thumb2")}, "hipHalf": "hip", "thigh": "hip", "kneeHalf": "knee", "shin": "knee", "foot": "ankle", "toes": "ball"}
def bind():
    out = []
    for b in BONES:
        j = J[REST_JOINT[b if b in REST_JOINT else b[:-1]]]; out.append(j * ([-1, 1, 1] if b[-1] == "L" and b not in REST_JOINT else [1, 1, 1]))
    return np.array(out)
