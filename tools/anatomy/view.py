"""Pictures of the movements with the real figure and equipment, without a Mac. python3 view.py <parts.pkl> <out.jpg> ids... [--t 0,.5,1] [--yaw 90] [--size 300] [--cols 2]"""
import sys, numpy as np
from PIL import Image, ImageDraw
import check, motions as M, preview, solver
from kit import V
from mesh import Mesh
from rig import unit
COL = dict(frame=(.10, .11, .125), steel=(.55, .57, .6), plastic=(.05, .05, .055), rubber=(.06, .06, .065), grip=(.03, .03, .03), pad=(.17, .18, .2), pad_edge=(.07, .07, .08), accent=(.7, .95, .1), plate=(.2, .21, .225), plate_edge=(.5, .7, .1), hole=(.01, .01, .01), cable=(.4, .42, .44))
LIT = {"primary": 1.0}
def load_mesh(k, c, kg=40):
    """What the app adds: plates, dumbbell heads and the stack."""
    m = Mesh()
    for l in k.loads:
        pos, R = k.parts[l["part"]].place(c); p = k.parts[l["part"]]; at = pos + R @ (l["at"] - p.pivot); ax = R @ l["axis"]
        if l["kind"] == "plates": m.rod("plate", at, at + ax * 46, 225 if l["full"] else 205, 6, 36); m.rod("plate", at + ax * 48, at + ax * 70, 120, 4, 30)
        elif l["kind"] == "dumbbell":
            for s in (-1, 1): m.rod("plate", at + ax * s * l["room"], at + ax * s * (l["room"] + 62), 62, 8, 28)
        elif l["kind"] == "kettlebell": m.rod("plate", at - ax * 88, at + ax * 88, 92, 60, 28)
    for s in k.stacks:
        T = solver.rot((0, 0, 1), s.turn)
        for n in range(20): up = s.lift(c) if n >= 12 else 0; m.box("plate_edge" if n >= 12 else "plate", s.at + V(0, 0, 24 * n + 12 + up), s.size, 5, T, k=0)
    return m
def draw(i, t, yaw=None, pitch=None, size=300, box=None, zoom=None):
    b = check.body; k = M.kit(i); R, P, _, c = M.evaluate(i, t); v, n = b.posed(*solver.pack(R, P)); m = M.ALL[i]; yaw = m["yaw"] if yaw is None else yaw; pitch = m["pitch"] if pitch is None else pitch
    lit = np.isin(b.muscle, check.LIGHT.get(i, [])); col = np.repeat(b.grey[:, None] * .8, 3, 1); col[lit] = (.62, .86, .12); N_, V_, F_, C_, base = [n], [v], [b.f], [col * (.3 + .7 * b.a)[:, None]], len(v)
    def put(mesh, f, T):
        nonlocal base
        for look, (x, y, g) in mesh.parts().items(): V_.append(f(x)); N_.append(y @ T.T); F_.append(g + base); base += len(x); C_.append(np.tile(COL[look], (len(x), 1)))
    for p in k.parts.values(): pos, T = p.place(c); put(p.mesh, lambda x: (x - p.pivot) @ T.T + pos, T)
    put(load_mesh(k, c), lambda x: x, np.eye(3)); ropes = Mesh(); [ropes.rod("cable", a, q, 5, 1, 8) for a, q in k.cables(c) if np.linalg.norm(a - q) > 2]; put(ropes, lambda x: x, np.eye(3))
    v, n, f, col = map(np.concatenate, (V_, N_, F_, C_)); cam = solver.rot((1, 0, 0), pitch) @ solver.rot((0, 0, 1), -yaw); v, n = v @ cam.T, n @ cam.T; col = col ** .8
    if zoom is not None: mid = cam @ np.array(zoom[:3], float); s = size / zoom[3]; cx, cz = mid[0], mid[2]
    else:
        lo, hi = box if box is not None else bounds(i, yaw, pitch); s = size / max(hi[0] - lo[0], hi[2] - lo[2]); cx, cz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
    p = np.stack([size / 2 + (v[:, 0] - cx) * s, size / 2 - (v[:, 2] - cz) * s, v[:, 1]], 1); L1, L2 = unit(V(-.5, -.7, .6)), unit(V(.8, -.1, .3)); sh = .32 + .95 * np.clip(n @ L1, 0, 1) + .35 * np.clip(n @ L2, 0, 1) + .2 * np.clip(-n[:, 1], 0, 1)
    f = f[(p[f][:, :, 0].max(1) > 0) & (p[f][:, :, 0].min(1) < size) & (p[f][:, :, 1].max(1) > 0) & (p[f][:, :, 1].min(1) < size)]
    img, z = preview.raster(p.astype(float), np.clip(col * sh[:, None] * 1.3, 0, 1), f.astype(np.int64), size, size); img[z > 1e8] = .012; return Image.fromarray((np.clip(img, 0, 1) ** .5 * 255).astype(np.uint8))
def bounds(i, yaw=None, pitch=None):
    """Room for the figure and the equipment; a cable tower may be cut off by the edge."""
    m = M.ALL[i]; yaw = m["yaw"] if yaw is None else yaw; pitch = m["pitch"] if pitch is None else pitch; pts = []; k = M.kit(i)
    for t in (0, .5, 1):
        R, P, _, c = M.evaluate(i, t); q = np.array(list(P.values())); pts += [q + d * 75 for d in np.concatenate([np.eye(3), -np.eye(3)])] + [np.array([P["head"] + R["head"] @ V(0, 0, 260)])]
        pts += [P["foot" + s] + (R["foot" + s] @ V(0, -170, -50))[None] for s in "RL"]
        for n, p in k.parts.items():
            if n.startswith("station") and not (n == "station" and abs(p.pivot[0]) < 9) or n == "mat": continue
            pos, T = p.place(c); pts += [(x[::5] - p.pivot) @ T.T + pos for x, _, _ in p.mesh.parts().values()]
        for l in k.loads:
            pos, T = k.parts[l["part"]].place(c); at = pos + T @ (l["at"] - k.parts[l["part"]].pivot); r = 215 if l["kind"] == "plates" else 110; pts += [at[None] + d * r for d in np.concatenate([np.eye(3), -np.eye(3)])]
    v = np.concatenate(pts) @ (solver.rot((1, 0, 0), pitch) @ solver.rot((0, 0, 1), -yaw)).T; return v.min(0) - 30, v.max(0) + 30
def row(a):
    i, ts, yaw, pitch, size = a
    try: ims = [draw(i, t, yaw, pitch, size) for t in ts]
    except Exception as e: import traceback; traceback.print_exc(); ims = [Image.new("RGB", (size, size))] * len(ts)
    o = Image.new("RGB", (size * len(ts) + 6, size + 4), "white"); [o.paste(x, (size * k, 0)) for k, x in enumerate(ims)]; ImageDraw.Draw(o).text((6, 4), i, fill="white"); return o
if __name__ == "__main__":
    from multiprocessing import Pool
    a = sys.argv[1:]; opt = {}
    while any(x.startswith("--") for x in a): j = next(j for j, x in enumerate(a) if x.startswith("--")); opt[a[j][2:]] = a[j + 1]; del a[j:j + 2]
    check.start(a[0]); ids = [x for x in a[2:] if x in M.ALL] or list(M.ALL); ts = [float(x) for x in opt.get("t", "0,.5,1").split(",")]; size = int(opt.get("size", 300)); cols = int(opt.get("cols", 2))
    with Pool(4) as pool: ims = pool.map(row, [(i, ts, float(opt["yaw"]) if "yaw" in opt else None, float(opt["pitch"]) if "pitch" in opt else None, size) for i in ids], chunksize=1)
    w, h = ims[0].size; O = Image.new("RGB", (w * cols, h * -(-len(ims) // cols)), "white"); [O.paste(x, (k % cols * w, k // cols * h)) for k, x in enumerate(ims)]; O.save(a[1], quality=88)
