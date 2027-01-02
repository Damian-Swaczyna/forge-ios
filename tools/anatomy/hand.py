"""The hands. The source figure only has a rough shape for them, so they are modelled here: bones under rounded
skin, straight in the rest position, with three joints for the fingers and two for the thumb."""
import functools, numpy as np
from rig import J, HAND, unit, step

def capsule(p, a, b, ra, rb):
    d = b - a; t = np.clip((p - a) @ d / (d @ d), 0, 1); return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)
def melt(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)

# In the hand's own axes: along (wrist to knuckles), side (to the thumb), palm (out of the palm).
def own(v): return (v - J["wrist"]) @ HAND
L = np.linalg.norm(J["knuckles"] - J["wrist"])
SIDE = (29, 9.5, -10, -28.5); BASE = (L + 1, L + 4, L + 1, L - 5); R0 = (9.6, 9.9, 9.4, 8.2)
F1, F2, F3 = 43, 27, 23
def joints_of(k): s = (.95, 1, .96, .82)[k]; a = BASE[k]; return a, a + F1 * s, a + (F1 + F2) * s, a + (F1 + F2 + F3) * s
T = [np.array(x, float) for x in ((16, 24, 7), (48, 44, 15), (78, 53, 20), (101, 55, 22))]

def shape(q):
    """Distance from the skin; q in the hand's own axes."""
    v = lambda *x: np.array(x, float); out = None
    for k in range(4):                                             # the back of the hand
        c = capsule(q, v(4, SIDE[k] * .62, 0), v(BASE[k], SIDE[k], 0), 12.5, 10.6); out = c if out is None else melt(out, c, 9)
    out = melt(out, capsule(q, v(24, 20, 8), v(48, 24, 8), 13, 9), 9)          # ball of the thumb
    out = melt(out, capsule(q, v(18, -20, 6), v(54, -26, 5), 12, 9), 9)        # heel of the hand
    out = melt(out, capsule(q, v(-16, 0, -1) + [0, 9, 0], v(10, 9, 0), 15.5, 14), 8); out = melt(out, capsule(q, v(-16, -9, -1), v(10, -9, 0), 15.5, 14), 8)
    for k in range(4):
        a, b, c, d = joints_of(k); r = R0[k]; s = SIDE[k]; m = lambda x, y: v(x, s * (1 + .0006 * (x - a)), y)
        f = melt(melt(capsule(q, m(a, 0), m(b, 0), r * 1.03, r * .95), capsule(q, m(b, 0), m(c, 0), r * .97, r * .86), 2), capsule(q, m(c, 0), m(d - 7, .5), r * .88, r * .74), 2)
        out = melt(out, f, 3)
    t = melt(melt(capsule(q, T[0], T[1], 13, 11), capsule(q, T[1], T[2], 11, 9.6), 3), capsule(q, T[2], T[3], 10, 8), 2); return melt(out, t, 7)

@functools.cache
def part():
    from skimage.measure import marching_cubes; import fast_simplification as fs
    h = 2.0; lo, hi = np.array([-16, -56, -26.0]), np.array([190, 80, 42.0]); ax = [np.arange(a, b, h) for a, b in zip(lo, hi)]
    grid = np.stack(np.meshgrid(*ax, indexing="ij"), -1); d = shape(grid); d[0] = np.maximum(d[0], .5)
    v, f, _, _ = marching_cubes(d, 0, spacing=(h,) * 3); v = v + lo; v, f = fs.simplify(v.astype(np.float32), f.astype(np.int32), .80); v = v.astype(float)
    e = .6; n = np.stack([shape(v + e * np.eye(3)[k]) - shape(v - e * np.eye(3)[k]) for k in range(3)], 1); n /= np.linalg.norm(n, axis=1)[:, None]
    g = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    if (g * n[f[:, 0]]).sum() * np.linalg.det(HAND) < 0: f = f[:, ::-1]
    ao = np.clip(.25 + .75 * (.5 * shape(v + 6 * n) / 6 + .5 * shape(v + 14 * n) / 14), .2, 1)
    return dict(id="hand", kind="skin", muscle=None, mirrored=True, v=(J["wrist"] + v @ HAND.T).astype(np.float32), n=(n @ HAND.T).astype(np.float32), f=f.astype(np.int32), uv=np.stack([v[:, 1], v[:, 0]], 1).astype(np.float32), ao=ao)

def weights(v):
    """(hand, finger 1, 2, 3, thumb 1, 2) for every vertex, and how far it is a hand and not a forearm."""
    q = own(v); w = np.zeros((len(v), 6)); x = q[:, 0]
    d = np.stack([np.abs(q[:, 1] - s) for s in SIDE], 1); k = d.argmin(1); js = np.array([joints_of(i) for i in range(4)])[k]
    thumb = np.minimum(capsule(q, T[0], T[1], 13, 11), np.minimum(capsule(q, T[1], T[2], 11, 9.6), capsule(q, T[2], T[3], 10, 8))); rest = np.min([capsule(q, np.array([4, SIDE[i] * .62, 0.]), np.array([js_[3], SIDE[i], 0.]), 12, 9) for i, js_ in enumerate([joints_of(i) for i in range(4)])], 0)
    isT = step(-5, 5, rest - thumb) * step(20, 44, x); t2 = step(-7, 7, (q - T[2]) @ unit(T[3] - T[2])); t1 = step(-16, 14, (q - T[0]) @ unit(T[1] - T[0]) - 6)
    f1, f2, f3 = (step(-6, 7, x - js[:, i]) for i in range(3))
    w[:, 1] = f1 * (1 - f2); w[:, 2] = f2 * (1 - f3); w[:, 3] = f1 * f2 * f3; w *= (1 - isT)[:, None]; w[:, 4] = isT * t1 * (1 - t2); w[:, 5] = isT * t1 * t2
    w[:, 0] = np.clip(1 - w[:, 1:].sum(1), 0, 1); return w / w.sum(1)[:, None], step(-14, 12, x)
