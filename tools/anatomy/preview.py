"""Draws poses with the app's own files, to check them without a Mac. python3 preview.py <parts.pkl> <out.png> [ids...]"""
import sys, pickle, numpy as np, numba as nb
from PIL import Image, ImageDraw
import rig, solver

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
        for p in pickle.load(open(path, "rb")):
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

def cyl(a, b, r, n=12):
    a, b = np.array(a, float), np.array(b, float); d = rig.unit(b - a); s = np.cross(d, [0, 0, 1] if abs(d[2]) < .9 else [1, 0, 0]); s = rig.unit(s); t = np.cross(d, s)
    ring = [np.cos(k * 2 * np.pi / n) * s + np.sin(k * 2 * np.pi / n) * t for k in range(n)]
    v = [a + r * q for q in ring] + [b + r * q for q in ring] + [a + r * q for q in ring] + [b + r * q for q in ring] + [a, b]; nn = ring * 2 + [-d] * n + [d] * n + [-d, d]; f = []
    for k in range(n): q = (k + 1) % n; f += [(k, q, n + k), (q, n + q, n + k), (4 * n, 2 * n + q, 2 * n + k), (4 * n + 1, 3 * n + k, 3 * n + q)]
    return np.array(v), np.array(nn), np.array(f)
def box(c, size, rx):
    R = solver.rot((1, 0, 0), rx); v, nn, f = [], [], []
    for ax in range(3):
        for s in (-1, 1):
            n = np.zeros(3); n[ax] = s; u, w = np.eye(3)[(ax + 1) % 3], np.eye(3)[(ax + 2) % 3]; b = len(v)
            for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)): v.append(R @ ((n + i * u + j * w) * np.array(size) / 2) + c); nn.append(R @ n)
            f += [(b, b + 1, b + 2), (b, b + 2, b + 3)]
    return np.array(v), np.array(nn), np.array(f)

COL = {"steel": .55, "dark": .16, "pad": .24}
def draw(body, R, P, gear, lit, yaw, W=230, H=250, pitch=8, bounds=None):
    v, n = body.posed(R, P); k = .25 + .75 * body.a; col = np.repeat(body.grey[:, None], 3, 1)
    for m, t in lit.items(): q = body.muscle == m; col[q] = col[q] * (1 - t) + np.array([.78, .95, .21]) * t
    V, N, F, C = [v], [n], [body.f], [col * k[:, None]]; base = len(v)
    for g in gear:
        a = cyl(g["a"], g["b"], g["r"]) if g["k"] == "cyl" else box(g["c"], g["s"], g["rx"])
        V.append(a[0]); N.append(a[1]); F.append(a[2] + base); base += len(a[0]); C.append(np.full((len(a[0]), 3), COL[g["m"]]))
    v, n, f, col = map(np.concatenate, (V, N, F, C)); cam = solver.rot((1, 0, 0), pitch) @ solver.rot((0, 0, 1), -yaw)
    v, n = v @ cam.T, n @ cam.T
    lo, hi = bounds if bounds is not None else (v.min(0), v.max(0)); s = min(W / (hi[0] - lo[0] + 60), H / (hi[2] - lo[2] + 60)); c = (lo + hi) / 2
    p = np.stack([W / 2 + (v[:, 0] - c[0]) * s, H / 2 - (v[:, 2] - c[2]) * s, v[:, 1]], 1)
    sh = .3 + .85 * np.clip(n @ rig.unit(np.array([-.5, -.7, .6])), 0, 1) + .25 * np.clip(n @ rig.unit(np.array([.7, -.3, .2])), 0, 1) + .12 * np.clip(-n[:, 1], 0, 1)
    img, z = raster(p.astype(np.float64), np.clip(col * sh[:, None] * 1.35, 0, 1).astype(np.float64), f.astype(np.int64), W, H)
    img[z > 1e8] = .06
    return Image.fromarray((np.sqrt(np.clip(img, 0, 1)) * 255 * .95).astype(np.uint8)), (lo, hi)
