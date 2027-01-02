"""Measures every exercise at 0, 25, 50, 75 and 100 %: grips, wrists, feet, and whether the body goes into the equipment.
python3 check.py <parts.pkl> [ids...]; prints only what is out of bounds, or everything for the ids that are named."""
import sys, numpy as np
import motions as M, preview, rig, solver
from rig import J
ang = lambda a, b: np.degrees(np.arccos(np.clip(a @ b / np.linalg.norm(a) / np.linalg.norm(b), -1, 1)))
def region(n):
    for z, names in dict(hand=("hand", "fing", "thum"), forearm=("fore", "elbo"), upperArm=("uppe", "shou"), foot=("foot", "toes"), shin=("shin", "knee"), thigh=("thig", "hipH"), head=("head",)).items():
        if n[:4] in names: return z
    return "trunk"
def depth(s, v):
    if s[0] == "cyl":
        a, b, r = s[1:]; d = b - a; L = np.linalg.norm(d)
        if L < 1: return np.full(len(v), -9.0)
        u = d / L; x = (v - a) @ u; return np.minimum(np.minimum(x, L - x), r - np.linalg.norm(v - a - x[:, None] * u, axis=1))
    return (s[2] / 2 - np.abs((v - s[1]) @ s[3])).min(1)
body, LIGHT = None, {}
def load(path):
    """The figure with its weights; kept in /tmp, because working the weights out takes half a minute and much memory."""
    import hashlib, os, pickle
    key = hashlib.md5(b"".join(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f), "rb").read() for f in ("rig.py", "parts.py", "hand.py"))).hexdigest()[:10]; at = f"/tmp/body-{key}.pkl"
    if not os.path.exists(at): pickle.dump(preview.Body(path), open(at, "wb"))
    return pickle.load(open(at, "rb"))
def start(path):
    global body, pick, reg; body = load(path); pick = np.unique(body.f)[::2]; reg = np.array([region(rig.BONES[i]) for i in body.i[pick, 0]])
def measure(i):
    k = M.kit(i); out = dict(grip=0, wrist=0, elbow=[], foot=[], lift=[], into={}, twist=[]); last = None
    for t in np.linspace(0, 1, 9):
        R, P, _, c = M.evaluate(i, t); Rm, Pm = solver.pack(R, P); v, _ = preview.skin(body.v[pick].astype(float), body.n[pick].astype(float), body.i[pick], body.k[pick], Rm, Pm, body.bind)
        for s in "RL":
            m = np.eye(3) if s == "R" else solver.M; fd = P["hand" + s] - P["forearm0" + s]; h = m @ R["hand" + s] @ m
            out["wrist"] = max(out["wrist"], ang(fd, m @ h @ (J["knuckles"] - J["wrist"]))); out["grip"] = max(out["grip"], np.linalg.norm(c.g[s] - P["hand" + s] - m @ h @ (J["grip"] - J["wrist"]))); out["elbow"].append(180 - ang(P["upperArm" + s] - P["forearm0" + s], -fd) if False else ang(P["upperArm" + s] - P["forearm0" + s], fd))
            A = (m @ R["forearm0" + s] @ m).T @ (m @ R["forearm5" + s] @ m); f0 = rig.unit(J["wrist"] - J["elbow"]); e = np.array([1.0, 0, 0]); e = rig.unit(e - e @ f0 * f0); q = A @ e; w = np.degrees(np.arctan2(np.cross(e, q) @ f0, e @ q)); out["twist"].append(w - 360 if w > 60 else w)
        out["foot"].append(v[reg == "foot"][:, 2].min()); out["lift"].append([s.lift(c) for s in k.stacks])
        if last is not None: out["jump"] = max(out.get("jump", 0), np.degrees(2 * np.arcsin(np.clip(np.linalg.norm(Rm - last, axis=(1, 2)) / 2.8285, 0, 1))).max())
        last = Rm
        for n, p in k.parts.items():
            pos, turn = p.place(c); w = (v - pos) @ turn + p.pivot
            for s in p.mesh.solids:
                d = depth(s, w)
                if d.max() < 6: continue
                thin = s[3] if s[0] == "cyl" else min(s[2]) / 2
                for z in set(reg[d > 6]):
                    if z == "hand" and thin < 26: continue
                    x = np.sort(d[reg == z])[-3:][0]; soft = 20 if (s[0] == "cyl" and 42 <= s[3] <= 60 and n != "x") or (s[0] == "box" and 60 <= min(s[2]) <= 90 and max(s[2]) > 150 and min(s[2]) != 62) else 7
                    key = f"{z}>{n}"; 
                    if x > soft and x > out["into"].get(key, (0,))[0]: out["into"][key] = (round(float(x)), s[0], [round(float(q)) for q in (s[1] if s[0] == "box" else (s[1] + s[2]) / 2)], [round(float(q)) for q in s[2]] if s[0] == "box" else round(float(s[3])), round(float(t), 2))
    for a in ("elbow", "twist", "foot"): out[a] = [round(float(min(out[a]))), round(float(max(out[a])))]
    l = np.array(out["lift"]); out["lift"] = [[round(float(x)) for x in (c[0], c.min(), c.max(), c[-1])] for c in l.T]; out.update(grip=round(float(out["grip"]), 1), wrist=round(float(out["wrist"])), jump=round(float(out["jump"]))); return out
def problems(i, r):
    p = []
    if r["grip"] > 2: p.append(f"grip {r['grip']}")
    if r["wrist"] > 40: p.append(f"wrist {r['wrist']}")
    if r["foot"][0] < -6: p.append(f"foot {r['foot']}")
    if r["jump"] > 36: p.append(f"jump {r['jump']}")
    if r["twist"][0] < -190 or r["twist"][1] > 25: p.append(f"twist {r['twist']}")
    if any(min(c) < -2 or max(c) > 560 for c in r["lift"]): p.append(f"lift {r['lift']}")
    if r["elbow"][1] > 176: p.append(f"elbow {r['elbow']}")
    return p + [f"{k} {v}" for k, v in r["into"].items()]
def one(i):
    try: return i, measure(i)
    except Exception as e: import traceback; return i, traceback.format_exc()
if __name__ == "__main__":
    from multiprocessing import Pool
    ids = [x for x in sys.argv[2:] if x in M.ALL] or list(M.ALL)
    start(sys.argv[1])
    with Pool(4) as pool:
        for i, r in pool.imap(one, ids):
            if isinstance(r, str): print(i, r); continue
            print(i, f"g{r['grip']} w{r['wrist']} e{r['elbow']} tw{r['twist']} f{r['foot']} l{r['lift']}" if len(sys.argv) > 2 else "", "| " + "; ".join(problems(i, r)), flush=True)
