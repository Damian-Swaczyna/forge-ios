"""Writes the app's two files: the figure with its joints, and how it moves in every exercise.
python3 build_model.py <parts.pkl> <folder>"""
import json, os, pickle, struct, sys, numpy as np
import motions, rig, solver
ORDER = {"muscle": 0, "neutral": 1, "tendon": 2, "bone": 3, "skin": 4}

def pad(head): head = json.dumps(head, separators=(",", ":")).encode(); return head + b" " * (-len(head) % 4)

def figure(path):
    groups = {}
    for p in pickle.load(open(path, "rb")):
        f = p["f"][p["ao"][p["f"]].max(1) > .015] if p["kind"] in ("bone", "neutral", "tendon") else p["f"]
        groups.setdefault((p["kind"], p["muscle"] or "", p["mirrored"]), []).append((p["v"], p["n"], f, p["uv"], p["ao"], rig.weights(p)))
    parts, blob = [], b""
    for (kind, muscle, mirrored), items in sorted(groups.items(), key=lambda x: (ORDER[x[0][0]], x[0][1], x[0][2])):
        base, F = 0, []
        for it in items: F.append(it[2] + base); base += len(it[0])
        v, n, uv, ao, w = (np.concatenate([it[k] for it in items]) for k in (0, 1, 3, 4, 5)); f = np.concatenate(F)
        used = np.unique(f); new = np.zeros(len(v), int); new[used] = np.arange(len(used)); f = new[f]; assert len(used) < 65536
        w = w[used]; i = np.argsort(-w, 1)[:, :4]; k = np.take_along_axis(w, i, 1); k = np.round(k / k.sum(1)[:, None] * 255).astype(int); k[:, 0] += 255 - k.sum(1); i[k == 0] = 0
        rec = np.zeros(len(used), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("a", "u1"), ("t", "<i2", 2), ("i", "u1", 4), ("w", "u1", 4)])
        rec["p"] = np.round(v[used] * 16); rec["n"] = np.round(n[used] * 127); rec["a"] = np.round(ao[used] * 255); rec["t"] = np.clip(np.round(uv[used] * 32), -32768, 32767); rec["i"] = i; rec["w"] = k
        parts.append(dict(kind=kind, muscle=muscle or None, mirrored=bool(mirrored), vertices=len(used), indices=int(f.size)))
        blob += rec.tobytes() + f.astype("<u2").tobytes()
    head = pad(dict(bones=rig.BONES, joints=[[round(float(x) / 1000, 4) for x in j] for j in solver.bind()], parts=parts))
    print("figure:", sum(p["indices"] // 3 * (1 + p["mirrored"]) for p in parts), "triangles")
    return b"FORGE3D2" + struct.pack("<I", len(head)) + head + blob

def quaternion(m):
    """x, y, z, w."""
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0], [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                  [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m[0, 0] + m[1, 1] + m[2, 2]]]) / 3
    v = np.linalg.eigh(k)[1][:, -1]; return v

SAMPLES = 9
def movement(name):
    m = motions.ALL[name]; q, pos, gear, pts = [], [], [], []
    cam = solver.rot((1, 0, 0), m["pitch"]) @ solver.rot((0, 0, 1), -m["yaw"])
    for t in np.linspace(0, 1, SAMPLES):
        R, P, g, _ = motions.evaluate(name, t); R, P = solver.pack(R, P); now = np.array([quaternion(r) for r in R])
        if q: now *= np.where((now * q[-1]).sum(1) < 0, -1, 1)[:, None]
        q.append(now); pos.append(P); gear.append(g)
        # Room for the whole body around the joints: 75 mm, more for the head.
        for b, r, p in zip(rig.BONES, R, P): pts += [p + r @ np.array([0, 0, 215.0 if b == "head" else 0]) + d * 75 for d in np.concatenate([np.eye(3), -np.eye(3)])]
        pts += [P[k] + R[k] @ np.array([0, -170, -50.0]) for k, b in enumerate(rig.BONES) if b[:4] == "foot"]
        for x in g:
            if x["k"] == "box": pts += [x["c"] + solver.rot((1, 0, 0), x["rx"]) @ (np.array(s) * x["s"] / 2) for s in ((1, 1, 1), (-1, 1, 1), (1, -1, 1), (1, 1, -1), (-1, -1, 1), (-1, 1, -1), (1, -1, -1), (-1, -1, -1))]
            elif x["r"] not in (5, 38, 9): pts += [e + d * min(x["r"], 90) for e in (x["a"], x["b"]) for d in np.concatenate([np.eye(3), -np.eye(3)])]
    q, pos = np.array(q), np.array(pos); worst = np.degrees(2 * np.arccos(np.clip(np.abs((q[1:] * q[:-1]).sum(2)), 0, 1))).max(0); b = worst.argmax()
    if worst[b] > 40: print("  jump:", name, rig.BONES[b], round(worst[b]))
    v = np.array(pts) @ cam.T; lo, hi = v.min(0), v.max(0); center = cam.T @ ((lo + hi) / 2); assert np.isfinite(q).all() and np.isfinite(pos).all()
    data = [np.round(q * 32767), np.round(pos * 10)]; items = []
    for k, x in enumerate(gear[0]):
        s = np.array([np.concatenate([g[k]["a"], g[k]["b"]]) if x["k"] == "cyl" else g[k]["c"] for g in gear]); still = np.abs(s - s[0]).max() < .05
        items.append(dict(shape=x["k"], look=x["m"], still=bool(still), **(dict(radius=round(x["r"] / 1000, 4)) if x["k"] == "cyl" else dict(size=[round(float(a) / 1000, 4) for a in x["s"]], tilt=float(x["rx"])))))
        data.append(np.round((s[:1] if still else s) * 10))
    flat = np.concatenate([d.ravel() for d in data]); assert np.abs(flat).max() < 32768, name
    head = dict(id=name, yaw=float(m["yaw"]), pitch=float(m["pitch"]), hold=bool(m["hold"]), center=[round(float(c) / 1000, 3) for c in center], half=[round(float(h) / 2000, 3) for h in (hi - lo)[[0, 2]]], gear=items)
    return head, flat.astype("<i2").tobytes()

def movements():
    heads, blob = [], b""
    for name in motions.ALL: h, d = movement(name); heads.append(h); blob += d
    head = pad(dict(samples=SAMPLES, bones=len(rig.BONES), motions=heads)); return b"FORGEMO1" + struct.pack("<I", len(head)) + head + blob

if __name__ == "__main__":
    for name, data in (("Anatomy3D.bin", figure(sys.argv[1])), ("Motions.bin", movements())):
        open(os.path.join(sys.argv[2], name), "wb").write(data); print(name, len(data) // 1024, "KB")
