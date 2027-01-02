"""Draws poses with the app's own files, to check them without a Mac. python3 preview.py <parts.pkl> <out.png> [ids...]"""
import sys, pickle, numpy as np, numba as nb
import parts, rig, solver

@nb.njit(cache=True)
def raster(p, col, f, W, H):
    z = np.full((H, W), 1e9, np.float32); img = np.zeros((H, W, 3), np.float32)
    for t in range(len(f)):
        a, b, c = f[t]; ax, ay, bx, by, cx, cy = p[a, 0], p[a, 1], p[b, 0], p[b, 1], p[c, 0], p[c, 1]
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9: continue
        for y in range(max(0, int(min(ay, by, cy))), min(H, int(max(ay, by, cy)) + 2)):
            for x in range(max(0, int(min(ax, bx, cx))), min(W, int(max(ax, bx, cx)) + 2)):
                u = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / den; v = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / den; w = 1 - u - v
                if u < 0 or v < 0 or w < 0: continue
                d = u * p[a, 2] + v * p[b, 2] + w * p[c, 2]
                if d < z[y, x]:
                    z[y, x] = d
                    for k in range(3): img[y, x, k] = u * col[a, k] + v * col[b, k] + w * col[c, k]
    return img, z

@nb.njit(cache=True)
def skin(v, n, idx, k, R, P, B):
    out = np.zeros_like(v); nn = np.zeros_like(v)
    for i in range(len(v)):
        for q in range(4):
            w = k[i, q]; b = idx[i, q]
            if w > 0:
                for r in range(3):
                    out[i, r] += w * P[b, r]
                    for c in range(3): out[i, r] += w * R[b, r, c] * (v[i, c] - B[b, c]); nn[i, r] += w * R[b, r, c] * n[i, c]
        l = np.sqrt((nn[i] ** 2).sum()) + 1e-9
        nn[i] /= l
    return out, nn

class Body:
    def __init__(self, path):
        V, N, F, W, A, C, base = [], [], [], [], [], [], 0
        for p in parts.load(path):
            w = rig.weights(p); base_col = {"skin": .3, "bone": .42}.get(p["kind"], .5)
            for s in ([1, -1] if p["mirrored"] else [1]):
                n = len(p["v"]); V.append(p["v"] * [s, 1, 1]); N.append(p["n"] * [s, 1, 1]); F.append(p["f"][:, ::s] + base); A.append(p["ao"])
                if s == -1:
                    w = w[:, [rig.INDEX[b[:-1] + "L"] if b[-1] == "R" and b not in solver.REST_JOINT else (rig.INDEX[b[:-1] + "R"] if b[-1] == "L" and b not in solver.REST_JOINT else i) for i, b in enumerate(rig.BONES)]]
                W.append(w); C += [(p["muscle"], base_col)] * n; base += n
        self.v, self.n, self.f, self.w, self.a = map(np.concatenate, (V, N, F, W, A)); self.c = C; self.muscle = np.array([c[0] or "" for c in C]); self.grey = np.array([c[1] for c in C])
        self.bind = solver.bind()
        self.i = np.argsort(-self.w, 1)[:, :4]; self.k = np.take_along_axis(self.w, self.i, 1); self.k /= self.k.sum(1)[:, None]
    def posed(self, R, P): return skin(self.v.astype(np.float64), self.n.astype(np.float64), self.i, self.k, R, P, self.bind)
