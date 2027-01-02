"""Writes the app's three files: the figure with its joints, how it moves in every exercise, and the machines.
python3 build_model.py <parts.pkl> <folder>"""
import json, os, pickle, struct, sys, numpy as np
import equipment, motions, parts, rig, solver
ORDER = {"muscle": 0, "neutral": 1, "tendon": 2, "bone": 3, "skin": 4}

def pad(head): head = json.dumps(head, separators=(",", ":")).encode(); return head + b" " * (-len(head) % 4)

def figure(path):
    groups = {}
    for p in parts.load(path):
        f = p["f"][p["ao"][p["f"]].max(1) > .015] if p["kind"] in ("bone", "neutral", "tendon") else p["f"]
        groups.setdefault((p["kind"], p["muscle"] or "", p["mirrored"]), []).append((p["v"], p["n"], f, p["uv"], p["ao"], rig.weights(p)))
    found, blob = [], b""
    for (kind, muscle, mirrored), items in sorted(groups.items(), key=lambda x: (ORDER[x[0][0]], x[0][1], x[0][2])):
        base, F = 0, []
        for it in items: F.append(it[2] + base); base += len(it[0])
        v, n, uv, ao, w = (np.concatenate([it[k] for it in items]) for k in (0, 1, 3, 4, 5)); f = np.concatenate(F)
        used = np.unique(f); new = np.zeros(len(v), int); new[used] = np.arange(len(used)); f = new[f]; assert len(used) < 65536
        w = w[used]; i = np.argsort(-w, 1)[:, :4]; k = np.take_along_axis(w, i, 1); k = np.round(k / k.sum(1)[:, None] * 255).astype(int); k[:, 0] += 255 - k.sum(1); i[k == 0] = 0
        rec = np.zeros(len(used), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("a", "u1"), ("t", "<i2", 2), ("i", "u1", 4), ("w", "u1", 4)])
        rec["p"] = np.round(v[used] * 16); rec["n"] = np.round(n[used] * 127); rec["a"] = np.round(ao[used] * 255); rec["t"] = np.clip(np.round(uv[used] * 32), -32768, 32767); rec["i"] = i; rec["w"] = k
        found.append(dict(kind=kind, muscle=muscle or None, mirrored=bool(mirrored), vertices=len(used), indices=int(f.size)))
        blob += rec.tobytes() + f.astype("<u2").tobytes()
    head = pad(dict(bones=rig.BONES, joints=[[round(float(x) / 1000, 4) for x in j] for j in solver.bind()], parts=found))
    print("figure:", sum(p["indices"] // 3 * (1 + p["mirrored"]) for p in found), "triangles")
    return b"FORGE3D2" + struct.pack("<I", len(head)) + head + blob

def quaternion(m):
    """x, y, z, w."""
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0], [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                  [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m[0, 0] + m[1, 1] + m[2, 2]]]) / 3
    v = np.linalg.eigh(k)[1][:, -1]; return v

SAMPLES = 13
def frame_of(name):
    """What the camera shows: the whole body with its weights, and of a big machine only what is near it."""
    import view
    m = motions.ALL[name]; cam = solver.rot((1, 0, 0), m["pitch"]) @ solver.rot((0, 0, 1), -m["yaw"]); pts = []
    for t in np.linspace(0, 1, 5):
        R, P, k, c = motions.evaluate(name, t); pts += [p + R[b] @ np.array([0, 0, 215.0 if b == "head" else 0]) + d * 75 for b, p in P.items() for d in np.concatenate([np.eye(3), -np.eye(3)])] + [P["foot" + s] + R["foot" + s] @ np.array([0, -170, -50.0]) for s in "RL"]
        for l in k.loads:
            part = k.parts[l["part"]]; pos, T = part.place(c); pts += [pos + T @ (l["at"] - part.pivot) + d * (200 if l["kind"] == "plates" else 100) for d in np.concatenate([np.eye(3), -np.eye(3)])]
    v = np.array(pts) @ cam.T; lo, hi = v.min(0), v.max(0); more = .2 * (hi - lo)[[0, 2]].max(); a, b = view.bounds(name); lo, hi = np.maximum(np.minimum(a, lo), lo - more), np.minimum(np.maximum(b, hi), hi + more); return cam.T @ ((lo + hi) / 2), hi - lo

pieces, ids, blob_pieces = [], {}, []
def piece(mesh, pivot):
    """A solid piece once, however many machines use it. Returns its number."""
    rows, blob = [], b""
    for look, (v, n, f) in sorted(mesh.parts().items()):
        rec = np.zeros(len(v), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("x", "u1")]); q = np.round((v - pivot) * 10); assert np.abs(q).max() < 32768; rec["p"] = q; rec["n"] = np.round(n * 127)
        rec, back = np.unique(rec, return_inverse=True); f = back.ravel()[f]; f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]; assert len(rec) < 65536, len(rec)
        blob += rec.tobytes() + f.astype("<u2").tobytes(); rows.append(dict(look=look, vertices=len(rec), indices=int(f.size))); blob += b"\0" * (-len(blob) % 4)
    if blob not in ids: ids[blob] = len(pieces); pieces.append(rows); blob_pieces.append(blob)
    return ids[blob]

def metres(v, digits=4): return [round(float(x) / 1000, digits) for x in v]
def movement(name):
    m = motions.ALL[name]; q, pos, ropes, lifts, tracks = [], [], [], [], {}; kit = motions.kit(name); names = list(kit.parts)
    for t in np.linspace(0, 1, SAMPLES):
        R, P, _, c = motions.evaluate(name, t); R, P = solver.pack(R, P); now = np.array([quaternion(r) for r in R])
        if q: now *= np.where((now * q[-1]).sum(1) < 0, -1, 1)[:, None]
        q.append(now); pos.append(P); ropes.append(kit.cables(c)); lifts.append([s.lift(c) for s in kit.stacks])
        for n in names:
            p, T = kit.parts[n].place(c); k = quaternion(T); last = tracks.setdefault(n, [])
            if last and k @ last[-1][1] < 0: k = -k
            last.append((np.array(p, float), k))
    q, pos = np.array(q), np.array(pos); worst = np.degrees(2 * np.arccos(np.clip(np.abs((q[1:] * q[:-1]).sum(2)), 0, 1))).max(0); b = worst.argmax()
    if worst[b] > 30: print("  jump:", name, rig.BONES[b], round(worst[b]))
    assert np.isfinite(q).all() and np.isfinite(pos).all()
    data = [np.round(q * 32767), np.round(pos * 10)]; gear = []; parts = []
    for k in range(len(ropes[0])):
        s = np.array([np.concatenate(r[k]) for r in ropes]); still = np.abs(s - s[0]).max() < .05; gear.append(dict(shape="cyl", look="cable", still=bool(still), radius=.004)); data.append(np.round((s[:1] if still else s) * 10))
    for n in names:
        p = np.array([x[0] for x in tracks[n]]); k = np.array([x[1] for x in tracks[n]]); still = bool(np.abs(p - p[0]).max() < .05 and np.abs(k - k[0]).max() < 1e-4); parts.append(dict(piece=piece(kit.parts[n].mesh, kit.parts[n].pivot), still=still))
        data += [np.round((p[:1] if still else p) * 10), np.round((k[:1] if still else k) * 32767)]
    flat = np.concatenate([d.ravel() for d in data]); assert np.abs(flat).max() < 32768, name
    lifts = np.array(lifts); stacks = [dict(at=metres(s.at), turn=float(s.turn), plates=s.plates, pitch=s.pitch / 1000, lift=[round(float(x) / 1000, 5) for x in lifts[:, k] - min(0, lifts[:, k].min())]) for k, s in enumerate(kit.stacks)]
    loads = [dict(kind=l["kind"], part=names.index(l["part"]), at=metres(l["at"] - kit.parts[l["part"]].pivot), axis=[round(float(x), 5) for x in l["axis"]], room=round(l["room"] / 1000, 4), share=l.get("share", 1), bar=bool(l.get("bar", False)), bumpers=bool(l.get("full", False))) for l in kit.loads]
    center, size = frame_of(name)
    head = dict(id=name, yaw=float(m["yaw"]), pitch=float(m["pitch"]), hold=bool(m["hold"]), down=bool(m["down"]), center=metres(center, 3), half=metres(size[[0, 2]] / 2, 3), gear=gear, parts=parts, stacks=stacks, loads=loads)
    return head, flat.astype("<i2").tobytes()

def machines():
    """Every solid piece once, and the numbers of the pieces of a weight stack."""
    stack = {k: piece(g, np.zeros(3)) for k, g in equipment.stack_pieces().items()}
    head = pad(dict(pieces=pieces, stack=stack)); print("pieces:", len(pieces), sum(p["indices"] // 3 for g in pieces for p in g), "triangles"); return b"FORGEEQ2" + struct.pack("<I", len(head)) + head + b"".join(blob_pieces)

def movements():
    heads, blob = [], b""
    for name in motions.ALL: h, d = movement(name); heads.append(h); blob += d
    head = pad(dict(samples=SAMPLES, bones=len(rig.BONES), motions=heads)); return b"FORGEMO2" + struct.pack("<I", len(head)) + head + blob

if __name__ == "__main__":
    # The movements come before the machines, because they collect the pieces.
    for name, make in (("Anatomy3D.bin", lambda: figure(sys.argv[1])), ("Motions.bin", movements), ("Equipment.bin", machines)):
        data = make(); open(os.path.join(sys.argv[2], name), "wb").write(data); print(name, len(data) // 1024, "KB")
