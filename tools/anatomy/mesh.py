"""Solid pieces of gym equipment as triangles: bevelled, with smooth normals. Millimetres."""
import numpy as np
from rig import unit

class Mesh:
    """Pieces by material. Every piece is also kept as a simple solid, to check that the body stays out of it."""
    def __init__(self): self.looks, self.solids = {}, []
    def put(self, look, v, n, f):
        V, N, F = self.looks.setdefault(look, ([], [], [])); base = sum(map(len, V)); g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        f = np.where(((g * n[f].sum(1)).sum(1) < 0)[:, None], f[:, ::-1], f); V.append(v); N.append(n); F.append(f + base)
    def parts(self): return {k: tuple(np.concatenate(x) for x in v) for k, v in self.looks.items()}

    def box(self, look, c, size, r=5, turn=None, pillow=0, sub=1, k=2, solid=True):
        """A box with round edges. `pillow` swells the two widest sides, as on a cushion."""
        c, h = np.array(c, float), np.array(size, float) / 2; T = np.eye(3) if turn is None else turn; r = min(r, h.min() * .98); core = h - r
        a = np.tan(np.radians(np.linspace(-45, 0, k + 1))); d = np.concatenate([a, np.zeros(max(0, sub - 1)), -a[::-1]])
        s = np.concatenate([-np.ones(k + 1), np.linspace(-1, 1, sub + 1)[1:-1], np.ones(k + 1)]); m = len(d); thin = int(np.argmin(size))
        idx = np.arange(m * m).reshape(m, m); q = np.stack([idx[:-1, :-1], idx[1:, :-1], idx[1:, 1:], idx[:-1, 1:]], -1).reshape(-1, 4); f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        for ax in range(3):
            u, w = [i for i in range(3) if i != ax]
            for sg in (-1, 1):
                n = np.zeros((m, m, 3)); n[..., u] = d[:, None]; n[..., w] = d[None]; n[..., ax] = sg; n /= np.linalg.norm(n, axis=-1, keepdims=True)
                p = np.zeros((m, m, 3)); p[..., u] = s[:, None] * core[u]; p[..., w] = s[None] * core[w]; p[..., ax] = sg * core[ax]; p = (p + n * r).reshape(-1, 3); n = n.reshape(-1, 3)
                if pillow:
                    o = [i for i in range(3) if i != thin]; x = p[:, o] / h[o]; lift = pillow * np.prod(1 - np.clip(np.abs(x), 0, 1) ** 3, 1); side = np.sign(p[:, thin]); p[:, thin] += lift * side * (np.abs(p[:, thin]) > core[thin] * .5)
                    if ax == thin:
                        for j, i in enumerate(o): n[:, i] += pillow * 3 * x[:, j] ** 2 * np.sign(x[:, j]) / h[i] * (1 - np.clip(np.abs(x[:, 1 - j]), 0, 1) ** 3)
                        n /= np.linalg.norm(n, axis=1, keepdims=True)
                self.put(look, c + p @ T.T, n @ T.T, f)
        if solid: self.solids.append(("box", c, np.array(size, float), T))
    def beam(self, look, a, b, w, h, r=6, up=(0, 0, 1)):
        """A rectangular tube from a to b; w across, h along `up`."""
        a, b = np.array(a, float), np.array(b, float); d = unit(b - a); up = np.array(up, float); up = unit(up - up @ d * d) if abs(up @ d) < .98 else unit(np.cross(d, [1, 0, 0])); s = np.cross(d, up)
        self.box(look, (a + b) / 2, (w, np.linalg.norm(b - a), h), r, np.stack([s, d, up], 1))
    def turned(self, look, a, b, profile, seg=28, solid=True):
        """A turned piece around the axle a to b. profile: (place along in mm from a, radius), corners stay sharp where the radius jumps."""
        a, b = np.array(a, float), np.array(b, float); d = unit(b - a); s = unit(np.cross(d, [0, 0, 1] if abs(d[2]) < .9 else [1, 0, 0])); t = np.cross(d, s); an = np.arange(seg + 1) * 2 * np.pi / seg; ring = np.cos(an)[:, None] * s + np.sin(an)[:, None] * t
        for (x0, r0), (x1, r1) in zip(profile, profile[1:]):
            e = np.array([x1 - x0, r1 - r0]); L = np.hypot(*e)
            if L < 1e-6: continue
            n = unit(ring * e[0] - d * e[1]) if False else (ring * e[0] - d * e[1]) / L; v = np.concatenate([a + d * x0 + ring * r0, a + d * x1 + ring * r1]); i = np.arange(seg); m = seg + 1
            self.put(look, v, np.concatenate([n, n]), np.concatenate([np.stack([i, i + 1, i + m], 1), np.stack([i + 1, i + m + 1, i + m], 1)]))
        if solid: self.solids.append(("cyl", a, b, max(r for _, r in profile)))
    def rod(self, look, a, b, r, bevel=2, seg=24, solid=True):
        L = np.linalg.norm(np.array(b, float) - np.array(a, float)); c = min(bevel, r * .5, L * .4); self.turned(look, a, b, [(0, 0), (0, r - c), (c, r), (L - c, r), (L, r - c), (L, 0)], seg, solid)
    def tube(self, look, path, r, bend=60, seg=20, solid=True):
        """A round tube along a path, with round bends."""
        P = [np.array(p, float) for p in path]; out = [P[0]]
        for a, b, c in zip(P, P[1:], P[2:]):
            u, w = unit(a - b), unit(c - b); k = min(bend, .45 * np.linalg.norm(a - b), .45 * np.linalg.norm(c - b))
            for t in np.linspace(0, 1, 8): out.append((1 - t) ** 2 * (b + u * k) + 2 * t * (1 - t) * b + t * t * (b + w * k))
        out.append(P[-1]); Q = np.array(out); d = np.gradient(Q, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; s = unit(np.cross(d[0], [0, 0, 1] if abs(d[0][2]) < .9 else [1, 0, 0])); an = np.arange(seg + 1) * 2 * np.pi / seg; V, N = [], []
        for q, e in zip(Q, d): s = unit(s - s @ e * e); t = np.cross(e, s); n = np.cos(an)[:, None] * s + np.sin(an)[:, None] * t; V.append(q + n * r); N.append(n)
        m = seg + 1; i = np.arange(seg); F = [np.concatenate([np.stack([i, i + 1, i + m], 1), np.stack([i + 1, i + m + 1, i + m], 1)]) + k * m for k in range(len(Q) - 1)]; self.put(look, np.concatenate(V), np.concatenate(N), np.concatenate(F))
        for p, q in ((Q[0], Q[0] - d[0] * 2), (Q[-1], Q[-1] + d[-1] * 2)): self.turned(look, p, q, [(0, r), (2, r * .86), (2, 0)], seg, False)
        if solid: self.solids += [("cyl", a, b, r) for a, b in zip(P, P[1:])]
    # --- made of the above
    def bolt(self, at, n, r=9): at, n = np.array(at, float), unit(np.array(n, float)); self.rod("steel", at, at + n * 3, r * 1.5, 1, 20, False); self.rod("steel", at + n * 2, at + n * 10, r, 1.5, 6, False)
    def pulley(self, c, axis, r=42, w=22):
        c, d = np.array(c, float), unit(np.array(axis, float)); a = c - d * w / 2
        self.turned("plastic", a, c + d * w / 2, [(0, 0), (0, r), (3, r), (w / 2 - 2, r - 8), (w / 2 + 2, r - 8), (w - 3, r), (w, r), (w, 0)], 36, False); self.rod("steel", a - d * 5, c + d * (w / 2 + 5), 9, 1.5, 18, False)
