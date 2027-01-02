"""Joints of the 3D figure and how strongly each vertex follows them. Millimetres, z up, face towards -y, right side at x < 0."""
import numpy as np

TWIST = 6     # the forearm turns in this many steps, so that it does not look wrung
FORE = [f"forearm{k}" for k in range(TWIST)]
# The joints that end in "Half" stand between their two neighbours; they keep a strongly bent joint round.
SIDE_BONES = ["clavicle", "shoulderHalf", "upperArm", "elbowHalf", *FORE, "hand", "finger1", "finger2", "finger3", "thumb1", "thumb2", "hipHalf", "thigh", "kneeHalf", "shin", "foot", "toes"]
BONES = ["pelvis", "lumbar", "chest", "head"] + [f"{b}{s}" for s in "RL" for b in SIDE_BONES]
INDEX = {b: i for i, b in enumerate(BONES)}
J = {"pelvis": (0, -65, 900), "lumbar": (0, -65, 1000), "chest": (0, -58, 1130), "head": (0, -65, 1400),
     "clavicle": (-15, -105, 1345), "shoulder": (-167, -72, 1322), "elbow": (-213, -66, 1047), "wrist": (-262, -112, 815),
     "knuckles": (-263, -133, 742), "fingertip": (-265, -150, 665), "hip": (-88, -82, 828), "knee": (-76, -72, 402),
     "ankle": (-74, -66, 58), "toe": (-105, -160, 12), "ball": (-98, -147, 8)}
J = {k: np.array(v, float) for k, v in J.items()}

def unit(v): return v / np.linalg.norm(v)
# The hand's own axes as columns: from the wrist to the knuckles, to the thumb, out of the palm.
_a = unit(J["knuckles"] - J["wrist"]); _s = unit(np.array([-1.0, 0, 0]) + _a[0] * _a); HAND = np.stack([_a, _s, np.cross(_s, _a)], 1)
_L = np.linalg.norm(J["knuckles"] - J["wrist"])
_at = lambda *x: J["wrist"] + HAND @ np.array(x, float)
J.update(finger1=_at(_L + 1, 0, 0), finger2=_at(_L + 41.5, 0, 0), finger3=_at(_L + 67, 0, 0), thumb1=_at(16, 24, 7), thumb2=_at(78, 53, 20), grip=_at(_L - 11, 0, 27))

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def between(t): return np.clip(1 - 2 * t, 0, 1), 1 - np.abs(2 * t - 1), np.clip(2 * t - 1, 0, 1)
def along(v, a, b):
    d = unit(J[b] - J[a]); s = (v - J[a]) @ d
    return s, np.linalg.norm(v - J[a] - s[:, None] * d, axis=1)

ARM = {"FMA23130": "upper", "FMA23464": "fore", "FMA23467": "fore"}
UPPER_MESH = {"FMA37684", "FMA37686", "FMA37668", "FMA37665", "FMA37695", "FMA37697", "FMA37699"}
DELTS = {"FMA34680", "FMA34682", "FMA34684"}
TO_ARM = {"FMA79979", "FMA34690", "FMA45874", "FMA13358", "FMA32551", "FMA32547", "FMA32553", "FMA32544"}

def weights(part):
    """n x bones for the mesh as stored: the right side of mirrored parts, both sides of the others."""
    v = part["v"]
    if part["mirrored"]:
        w = side(part, v, "R")
        if part["muscle"] in ("chest", "lats"): w = smooth(v, w, 24)
        return w
    w = np.zeros((len(v), len(BONES)))
    for s, m in (("R", v[:, 0] <= 0), ("L", v[:, 0] > 0)):
        if m.any(): w[m] = side(part, v[m] * ([1, 1, 1] if s == "R" else [-1, 1, 1]), s)
    return w

def smooth(v, w, r):
    """Takes the steps out of the weights, so that a wide muscle stretches evenly."""
    d = ((v[:, None] - v[None]) ** 2).sum(2); k = np.exp(-d / (2 * r * r)); k[d > 9 * r * r] = 0; return k @ w / k.sum(1)[:, None]

def side(part, v, s):
    w = np.zeros((len(v), len(BONES))); I = lambda b: INDEX.get(b + s, INDEX.get(b))
    x, z = np.abs(v[:, 0]), v[:, 2]; fid, kind, muscle = part["id"], part["kind"], part["muscle"]
    # --- the trunk
    head = step(1375, 1435, z); chest = step(1085, 1185, z); lumbar = step(935, 1030, z)
    torso = np.zeros_like(w)
    torso[:, I("head")] = head; torso[:, I("chest")] = (1 - head) * chest
    torso[:, I("lumbar")] = (1 - head) * (1 - chest) * lumbar; torso[:, I("pelvis")] = (1 - head) * (1 - chest) * (1 - lumbar)
    # --- the arm, from the shoulder to the fingertips
    su, du = along(v, "shoulder", "elbow"); sf, _ = along(v, "elbow", "wrist")
    Lf = np.linalg.norm(J["wrist"] - J["elbow"])
    import hand as H
    held, palm = H.weights(v)
    arm = np.zeros_like(w); upper, half, fore = between(step(-46, 46, sf))
    t = np.clip(sf / Lf, 0, 1) * (TWIST - 1)
    arm[:, I("upperArm")] = upper; arm[:, I("elbowHalf")] = half
    for k in range(TWIST): arm[:, I(f"forearm{k}")] = fore * (1 - palm) * np.clip(1 - np.abs(t - k), 0, 1)
    for k, b in enumerate(("hand", "finger1", "finger2", "finger3", "thumb1", "thumb2")): arm[:, I(b)] = fore * palm * (held[:, k] if kind == "skin" else k == 0)
    # --- the leg
    st, dt = along(v, "hip", "knee"); ss, _ = along(v, "knee", "ankle")
    leg = np.zeros_like(w); thigh, half, shin = between(step(-52, 52, ss)); foot = step(75, 35, z)
    leg[:, I("thigh")] = thigh; leg[:, I("kneeHalf")] = half; leg[:, I("shin")] = shin * (1 - foot); toes = step(-128, -164, v[:, 1]); leg[:, I("foot")] = shin * foot * (1 - toes); leg[:, I("toes")] = shin * foot * toes
    def mix(a, b, t):
        """From a to b over a joint, by way of the joint that stands between them."""
        via = I("shoulderHalf") if b is arm else I("hipHalf") if b is leg else None
        if via is None: return a * (1 - t)[:, None] + b * t[:, None]
        x, y, q = between(t); out = a * x[:, None] + b * q[:, None]; out[:, via] += y; return out
    clav = np.zeros_like(w); clav[:, I("clavicle")] = 1

    if kind == "skin": return np.where((z > 1300)[:, None], torso, np.where((z < 300)[:, None], leg, arm))
    if muscle == "forearms" or (kind == "bone" and x.min() > 185 and z.max() < 1100): return arm
    if fid in UPPER_MESH: return mix(clav, arm, step(-25, 45, su))
    if muscle in ("frontDelts", "sideDelts", "rearDelts"): return mix(clav, arm, step(-45, 105, su))
    if muscle == "rotatorCuff": return mix(clav, arm, (1 - step(25, 70, du)) * step(-30, 15, su) * .9)
    if muscle in ("chest", "lats"):
        base = mix(torso, clav, .35 * step(40, 140, x) * step(1180, 1300, z))
        return mix(base, arm, (1 - step(28, 105 if muscle == "chest" else 85, du)) * step(-25, 35, su))
    if muscle == "traps": return mix(torso, clav, step(25, 105, x) * step(1150, 1290, z) * (1 - head))
    if muscle == "rhomboids": return mix(torso, clav, step(20, 85, x))
    if muscle in ("abs", "obliques", "lowerBack"): return torso
    if muscle in ("quads", "tibialis", "calves", "hamstrings"): return mix(torso, leg, step(-70, 40, st))
    if muscle == "adductors": return mix(torso, leg, step(-45, 95, st))
    if muscle == "glutes": return mix(torso, leg, step(-85, 75, st) * step(25, 95, x))
    if kind == "bone":
        c = v.mean(0)
        if z.max() < 1100 and z.max() > 700 and z.min() < 500: return leg                       # femur
        if z.max() < 460: return leg
        if fid in ("FMA23130", "FMA23131"): return arm
        if fid in ("FMA13395", "FMA13396", "FMA13322", "FMA13323"): return clav
        return torso
    # Untracked muscles and tendons: by place.
    if z.max() < 700 and x.min() > 10: return leg
    if x.max() > 150 and z.max() > 1000 and z.min() > 950 and du.mean() < 60: return mix(clav, arm, step(-20, 40, su))
    if z.min() < 700: return mix(torso, leg, step(-75, 45, st))
    if z.mean() < 960: return mix(torso, leg, step(-40, 60, st) * (1 - step(60, 130, dt)))
    if muscle is None and x.mean() > 60 and z.mean() > 1200: return mix(torso, clav, step(50, 120, x))
    return torso
