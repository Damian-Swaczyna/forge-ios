"""Joints of the 3D figure and how strongly each vertex follows them. Millimetres, z up, face towards -y, right side at x < 0."""
import numpy as np

SIDE_BONES = ["clavicle", "upperArm", "forearm0", "forearm1", "forearm2", "forearm3", "hand", "fingers", "thigh", "shin", "foot"]
BONES = ["pelvis", "lumbar", "chest", "head"] + [f"{b}{s}" for s in "RL" for b in SIDE_BONES]
INDEX = {b: i for i, b in enumerate(BONES)}
J = {"pelvis": (0, -65, 900), "lumbar": (0, -65, 1000), "chest": (0, -58, 1130), "head": (0, -65, 1400),
     "clavicle": (-15, -105, 1345), "shoulder": (-167, -72, 1322), "elbow": (-213, -66, 1047), "wrist": (-262, -112, 815),
     "knuckles": (-263, -133, 742), "fingertip": (-265, -150, 665), "hip": (-88, -82, 828), "knee": (-76, -72, 402),
     "ankle": (-74, -66, 58), "toe": (-105, -160, 12)}
J = {k: np.array(v, float) for k, v in J.items()}

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def unit(v): return v / np.linalg.norm(v)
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
    if part["mirrored"]: return side(part, v, "R")
    w = np.zeros((len(v), len(BONES)))
    for s, m in (("R", v[:, 0] <= 0), ("L", v[:, 0] > 0)):
        if m.any(): w[m] = side(part, v[m] * ([1, 1, 1] if s == "R" else [-1, 1, 1]), s)
    return w

def side(part, v, s):
    w = np.zeros((len(v), len(BONES))); I = lambda b: INDEX.get(b + s, INDEX.get(b))
    x, z = np.abs(v[:, 0]), v[:, 2]; fid, kind, muscle = part["id"], part["kind"], part["muscle"]
    # --- the trunk
    head = step(1375, 1435, z); chest = step(1085, 1185, z); lumbar = step(935, 1030, z)
    torso = np.zeros_like(w)
    torso[:, I("head")] = head; torso[:, I("chest")] = (1 - head) * chest
    torso[:, I("lumbar")] = (1 - head) * (1 - chest) * lumbar; torso[:, I("pelvis")] = (1 - head) * (1 - chest) * (1 - lumbar)
    # --- the arm, from the shoulder to the fingertips
    su, du = along(v, "shoulder", "elbow"); sf, _ = along(v, "elbow", "wrist"); sh, _ = along(v, "wrist", "knuckles"); sk, _ = along(v, "knuckles", "fingertip")
    Lf = np.linalg.norm(J["wrist"] - J["elbow"])
    arm = np.zeros_like(w); fore = step(-28, 32, sf); hand = step(-14, 16, sh); fing = step(-6, 22, sk)
    if kind == "skin": fing *= 1 - step(286, 300, x) * step(680, 700, z)   # the thumb stays with the palm
    t = np.clip(sf / Lf, 0, 1) * 3
    arm[:, I("upperArm")] = 1 - fore
    for k in range(4): arm[:, I(f"forearm{k}")] = fore * (1 - hand) * np.clip(1 - np.abs(t - k), 0, 1)
    arm[:, I("hand")] = fore * hand * (1 - fing); arm[:, I("fingers")] = fore * hand * fing
    # --- the leg
    st, dt = along(v, "hip", "knee"); ss, _ = along(v, "knee", "ankle")
    leg = np.zeros_like(w); shin = step(-38, 38, ss); foot = step(75, 35, z)
    leg[:, I("thigh")] = 1 - shin; leg[:, I("shin")] = shin * (1 - foot); leg[:, I("foot")] = shin * foot
    mix = lambda a, b, t: a * (1 - t)[:, None] + b * t[:, None]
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
