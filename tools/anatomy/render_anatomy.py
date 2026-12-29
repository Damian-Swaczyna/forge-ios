"""Renders FORGE's anatomical figure from the BodyParts3D meshes.

Every muscle in the figure is a separate mesh, so the per-muscle layers used by the
app are exact projections of real anatomy, not hand-drawn guesses.

Usage: python3 render_anatomy.py <stl_dir> <out_dir> [--height 2400] [--samples 96]
Data:  BodyParts3D, (c) The Database Center for Life Science, CC BY 4.0
"""
import argparse, math, os, re, struct
import numpy as np
import bpy

ap = argparse.ArgumentParser()
ap.add_argument("stl"); ap.add_argument("out")
ap.add_argument("--height", type=int, default=2400)
ap.add_argument("--samples", type=int, default=96)
ap.add_argument("--views", default="front,back")
ap.add_argument("--export", action="store_true", help="write the 3D model (anatomy3d.bin) instead of images")
args = ap.parse_args()
os.makedirs(args.out, exist_ok=True)

# Right-side FMA ids per FORGE muscle group. The left side is mirrored (see load()).
GROUPS = {
    "chest": ["FMA79979", "FMA34690", "FMA45874"],
    "frontDelts": ["FMA34680"],
    "sideDelts": ["FMA34682"],
    "rearDelts": ["FMA34684"],
    "biceps": ["FMA37684", "FMA37686", "FMA37668", "FMA37665"],
    "triceps": ["FMA37695", "FMA37697", "FMA37699"],
    "forearms": ["FMA38460", "FMA38479", "FMA38482", "FMA38486", "FMA38495", "FMA38498", "BP45", "BP47",
                 "FMA38501", "FMA38504", "FMA38519", "FMA38522", "FMA38525", "FMA38560", "FMA38562",
                 "FMA38617", "FMA38619", "FMA38638", "FMA38640", "FMA38463"],
    "abs": ["FMA13377"],
    "obliques": ["FMA13336", "FMA13892", "FMA13398"],
    "quads": ["FMA38928", "FMA38930", "FMA38932", "FMA38934"],
    "adductors": ["FMA22450", "FMA22452", "FMA22456", "FMA22459", "FMA43883", "FMA43886"],
    "tibialis": ["FMA22544"],
    "traps": ["FMA33581", "FMA33584", "FMA33586"],
    "lats": ["FMA13358", "FMA32551"],
    "rhomboids": ["FMA13381", "FMA13383"],
    "rotatorCuff": ["FMA32547", "FMA32553", "FMA32544"],
    "lowerBack": ["FMA22740", "FMA22742", "FMA22751", "FMA22779"],
    "glutes": ["FMA22328", "FMA22330"],
    "hamstrings": ["FMA45888", "FMA45891", "FMA22358", "FMA22448"],
    "calves": ["FMA45957", "FMA45960", "FMA22558", "FMA22560"],
}
# Muscles that are part of the picture but are not tracked by the app.
NEUTRAL = ["FMA13408", "FMA13346", "FMA13348", "FMA13352", "FMA13388", "FMA13390", "FMA13392", "FMA32540",
           "FMA22728", "FMA22726", "FMA22876", "FMA22354", "FMA22425", "FMA22546", "FMA22548", "FMA22550",
           "FMA22552", "FMA22554", "FMA65014", "FMA65016", "FMA65018", "FMA22591", "FMA13375", "FMA22322"]
TENDON = ["FMA58776", "FMA258847"]
CENTRE_TENDON = ["FMA11336"]
# Meshes whose fibres fan out from an insertion: which extreme of the mesh is the insertion.
FAN = {"FMA79979", "FMA34690", "FMA45874", "FMA13358", "FMA33581", "FMA33584", "FMA33586", "FMA34680",
       "FMA34682", "FMA34684", "FMA22328", "FMA22330", "FMA32547"}
PARTS = [l.split("\t")[:2] for l in open(os.path.join(args.stl, "..", "parts_list_e.txt"), encoding="utf8") if "\t" in l]
NAME = {i.strip(): n.strip() for i, n in PARTS}
ORDER = list(GROUPS)

def read(fid):
    b = open(os.path.join(args.stl, fid + ".stl"), "rb").read()
    n = struct.unpack("<I", b[80:84])[0]
    t = np.frombuffer(b[84:], dtype=np.dtype([("f", "<f4", 12), ("a", "<u2")]), count=n)["f"][:, 3:].reshape(-1, 3)
    v, inv = np.unique(np.round(t, 3), axis=0, return_inverse=True)
    f = inv.reshape(-1, 3)
    ok = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    return v.astype(np.float64), f[ok]

def mesh(name, v, f, mat, idx, attrs=None):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v)); me.vertices.foreach_set("co", (v / 1000).astype(np.float32).ravel())
    me.loops.add(len(f) * 3); me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    me.polygons.add(len(f)); me.polygons.foreach_set("loop_start", np.arange(0, len(f) * 3, 3, dtype=np.int32))
    me.update(calc_edges=True); me.validate()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), dtype=bool))
    if attrs is not None and len(me.vertices) == len(attrs):
        a = me.attributes.new("fibre", "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", attrs.astype(np.float32).ravel())
    ob = bpy.data.objects.new(name, me); ob["group"] = idx
    me.materials.append(mat); bpy.context.scene.collection.objects.link(ob)
    return ob

def fibre(fid, v):
    """Coordinates in which x,y vary across fibres and z along them."""
    c = v.mean(0); u, s, w = np.linalg.svd((v - c)[:: max(1, len(v) // 4000)], full_matrices=False)
    p = (v - c) @ w.T
    if fid not in FAN:
        return np.stack([p[:, 1], p[:, 2], p[:, 0]], 1)
    # insertion = the most lateral end of the muscle
    lat = v[v[:, 0] <= np.quantile(v[:, 0], 0.03)].mean(0)
    if fid == "FMA22330": lat = v[v[:, 2] <= np.quantile(v[:, 2], 0.03)].mean(0)
    if fid in ("FMA34680", "FMA34682", "FMA34684"): lat = v[v[:, 2] <= np.quantile(v[:, 2], 0.03)].mean(0)
    d = v - lat; r = np.linalg.norm(d, axis=1)
    m = (v.mean(0) - lat); m /= np.linalg.norm(m)
    side = np.cross(m, w[2]); side /= np.linalg.norm(side)
    ang = np.arctan2(d @ side, d @ m)
    return np.stack([ang * np.median(r), d @ w[2] * 0.3, r], 1)

def material(name, base, rough, bump, fibres=True, sheen=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; N = nt.nodes; L = nt.links
    b = next(n for n in N if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*base, 1); b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = 0.35
    if fibres:
        at = N.new("ShaderNodeAttribute"); at.attribute_name = "fibre"
        mp = N.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (0.62, 0.62, 0.007)
        L.new(at.outputs["Vector"], mp.inputs["Vector"])
        nz = N.new("ShaderNodeTexNoise"); nz.inputs["Scale"].default_value = 1.0; nz.inputs["Detail"].default_value = 3
        L.new(mp.outputs["Vector"], nz.inputs["Vector"])
        bp = N.new("ShaderNodeBump"); bp.inputs["Strength"].default_value = bump; bp.inputs["Distance"].default_value = 0.0016
        L.new(nz.outputs["Fac"], bp.inputs["Height"]); L.new(bp.outputs["Normal"], b.inputs["Normal"])
        rmp = N.new("ShaderNodeValToRGB")
        rmp.color_ramp.elements[0].position = 0.35; rmp.color_ramp.elements[1].position = 0.62
        rmp.color_ramp.elements[0].color = (*[c * 0.7 for c in base], 1); rmp.color_ramp.elements[1].color = (*[min(1, c * 1.12) for c in base], 1)
        L.new(nz.outputs["Fac"], rmp.inputs["Fac"]); L.new(rmp.outputs["Color"], b.inputs["Base Color"])
    return m

for o in list(bpy.data.objects): bpy.data.objects.remove(o)
sc = bpy.context.scene
M = {"muscle": material("muscle", (.42, .42, .43), .48, .42), "neutral": material("neutral", (.34, .34, .355), .55, .5),
     "tendon": material("tendon", (.50, .50, .50), .5, .3), "bone": material("bone", (.30, .30, .31), .7, 0, False),
     "skin": material("skin", (.20, .205, .215), .55, 0, False)}

# Superficial sheets hide the muscles below them in a real body. As in anatomy atlases, the thin,
# non-contractile part of those sheets is opened so that the muscle underneath is visible:
#   external/internal oblique aponeurosis -> rectus abdominis
#   thoracolumbar fascia (latissimus)     -> erector spinae
#   lateral edge of the lower trapezius   -> rhomboids
_rv, _ = read("FMA13377")
_rz = np.arange(_rv[:, 2].min(), _rv[:, 2].max(), 12)
_rx = np.array([np.quantile(np.abs(_rv[np.abs(_rv[:, 2] - z) < 10, 0]), .99) for z in _rz])
_rx = np.convolve(np.pad(_rx, 3, mode="edge"), np.ones(7) / 7, "valid")
def clip(v, f, d):
    """Keeps the part of the mesh where d >= 0. Triangles on the border are split, so the cut is smooth."""
    pos = d >= 0; n = pos[f].sum(1)
    out = [f[n == 3]]; verts = [v]; base = len(v)
    for k in (1, 2):
        t = f[n == k]
        if not len(t): continue
        lone = pos[t] if k == 1 else ~pos[t]            # the corner that is alone on its side comes first
        i = lone.argmax(1); r = np.arange(len(t))
        t = np.stack([t[r, i], t[r, (i + 1) % 3], t[r, (i + 2) % 3]], 1)
        def cross(p, q):
            w = d[p] / (d[p] - d[q]); return v[p] + (v[q] - v[p]) * w[:, None]
        verts += [cross(t[:, 0], t[:, 1]), cross(t[:, 0], t[:, 2])]
        x, y = base + r, base + len(t) + r; base += 2 * len(t)
        out += [np.stack([t[:, 0], x, y], 1)] if k == 1 else [np.stack([x, t[:, 1], t[:, 2]], 1), np.stack([x, t[:, 2], y], 1)]
    v2, f2 = np.concatenate(verts), np.concatenate(out)
    v2, inv = np.unique(np.round(v2, 3), axis=0, return_inverse=True); f2 = inv.reshape(-1)[f2]
    return v2, f2[(f2[:, 0] != f2[:, 1]) & (f2[:, 1] != f2[:, 2]) & (f2[:, 0] != f2[:, 2])]

def opened(fid, v, f):
    x, y, z = np.abs(v[:, 0]), v[:, 1], v[:, 2]
    if fid in ("FMA13336", "FMA13892"):
        return clip(v, f, np.maximum(x - np.interp(z, _rz, _rx) + 2, y + 90))
    if fid == "FMA13358":
        return clip(v, f, np.maximum(x - np.minimum((1125 - z) * .55 - 2, 74), z - 1125))
    if fid == "FMA33581":
        return clip(v, f, 6 + np.clip(z - 1105, 0, None) * .15 - x)
    return v, f

MID = 0.0
def both(fid, mat, idx, fib=True):
    v, f = opened(fid, *read(fid)); fb = fibre(fid, v) if fib else None
    mesh(fid + "_R", v, f, mat, idx, fb)
    w = v.copy(); w[:, 0] = 2 * MID - w[:, 0]
    mesh(fid + "_L", w, f[:, ::-1], mat, idx, fb)

have = {f[:-4] for f in os.listdir(args.stl)}
for i, g in enumerate(ORDER, 1):
    for fid in GROUPS[g]: both(fid, M["muscle"], i)
for fid in NEUTRAL: both(fid, M["neutral"], 0)
for fid in TENDON:
    if fid in have: both(fid, M["tendon"], 0)
# Deep wall behind the openings, so that no gap shows through the body.
for fid in ("FMA9756",):
    v, f = read(fid)
    if v[:, 0].max() < 20: both(fid, M["neutral"], 0)
    else: mesh(fid, v, f, M["neutral"], 0, fibre(fid, v))
for fid in CENTRE_TENDON:
    v, f = read(fid); mesh(fid, v, f, M["tendon"], 0, fibre(fid, v))

USED = {i for l in GROUPS.values() for i in l} | set(NEUTRAL) | set(TENDON)
BONE = ("bone", "vertebra", "sacrum", "rib", "sternum", "manubrium", "clavicle", "scapula", "humerus", "radius",
        "ulna", "femur", "tibia", "fibula", "patella", "costal cartilage", "xiphoid", "mandible", "maxilla", "talus", "calcaneus")
for fid in sorted(have):
    n = NAME.get(fid, "").lower()
    if fid not in USED and re.search(r"\b(" + "|".join(BONE) + r")s?\b", n) \
            and not re.search(r"artery|vein|nerve|marrow|head of|muscle|flexor|extensor", n):
        v, f = read(fid); mesh(fid, v, f, M["bone"], 0)

# Skin is only kept for the head, hands and feet, where individual muscles would add noise.
v, f = read("FMA7163")
head = v[:, 2] - (1428 - np.clip(-v[:, 1] - 20, 0, 150) * 0.30)
hand = np.minimum(np.abs(v[:, 0]) - 185, 812 - v[:, 2])
foot = 72 - v[:, 2]
hv, hf = clip(v, f, np.maximum(np.maximum(head, hand), foot))
mesh("skin", hv, hf, M["skin"], 0)

if args.export:
    # The app's 3D model: decimated meshes with fibre coordinates and baked ambient occlusion.
    # Triangles that no light reaches are inside the body and are left out. Muscles are stored once and mirrored by the app.
    import json
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    BUDGET = {"muscle": 52000, "neutral": 9000, "tendon": 1500, "bone": 16000, "skin": 14000}
    objs = [o for o in bpy.data.objects if o.type == "MESH"]
    kind = {o.name: o.data.materials[0].name for o in objs}
    mirrored = {o.name for o in objs if o.name.endswith("_L")}
    total = {k: sum(len(o.data.polygons) for o in objs if kind[o.name] == k and o.name not in mirrored) for k in BUDGET}
    data = {}
    for o in objs:
        if o.name in mirrored: continue
        # Small meshes keep relatively more triangles than large ones.
        n = len(o.data.polygons); d = o.modifiers.new("d", "DECIMATE"); d.ratio = min(1, max(BUDGET[kind[o.name]] / total[kind[o.name]], 120 / n))
    graph = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        if o.name in mirrored: continue
        me = o.evaluated_get(graph).to_mesh(); me.calc_loop_triangles()
        v = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", v)
        nn = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("normal", nn)
        f = np.empty(len(me.loop_triangles) * 3, np.int32); me.loop_triangles.foreach_get("vertices", f)
        uv = np.zeros((len(me.vertices), 3), np.float32)
        if "fibre" in me.attributes: me.attributes["fibre"].data.foreach_get("vector", r := np.empty(uv.size, np.float32)); uv = r.reshape(-1, 3)
        data[o.name] = (kind[o.name], o["group"], v.reshape(-1, 3).copy(), nn.reshape(-1, 3).copy(), f.reshape(-1, 3).copy(), uv[:, [0, 2]].copy())
    print("decimated", sum(len(d[4]) for d in data.values()), flush=True)
    av, af, base = [], [], 0
    for name, (k, g, v, n, f, uv) in data.items():
        copies = [(v, f)] + ([(v * [-1, 1, 1], f[:, ::-1])] if name.endswith("_R") else [])
        for cv, cf in copies: av.append(cv); af.append(cf + base); base += len(cv)
    tree = BVHTree.FromPolygons(np.concatenate(av).tolist(), np.concatenate(af).tolist())
    rng = np.random.default_rng(1); dirs = rng.normal(size=(48, 3)); dirs /= np.linalg.norm(dirs, axis=1)[:, None]
    def light(v, n):
        out = np.zeros(len(v))
        for i in range(len(v)):
            p = Vector(v[i] + n[i] * .0012); c = dirs @ n[i]; hit = w = 0
            for d, a in zip(dirs, c):
                if a <= 0.05: continue
                w += a
                if tree.ray_cast(p, Vector(d), .35)[0] is None: hit += a
            out[i] = hit / w if w else 0
        return out
    parts, blob = [], b""
    merged = {}
    for name, (k, g, v, n, f, uv) in data.items():
        ao = light(v, n); f = f[ao[f].max(1) > .015]
        key = (k, g, name.endswith("_R")); merged.setdefault(key, []).append((v, n, f, uv, ao))
    for (k, g, sym), items in sorted(merged.items()):
        b = 0; V, N_, F, U, A = [], [], [], [], []
        for v, n, f, uv, ao in items: V.append(v); N_.append(n); F.append(f + b); U.append(uv); A.append(ao); b += len(v)
        v, n, f, uv, ao = map(np.concatenate, (V, N_, F, U, A))
        used = np.unique(f); re_ = np.zeros(len(v), int); re_[used] = np.arange(len(used)); f = re_[f]
        assert len(used) < 65536, (k, g, len(used))
        rec = np.zeros(len(used), dtype=[("p", "<i2", 3), ("n", "i1", 3), ("a", "u1"), ("t", "<i2", 2)])
        rec["p"] = np.round(v[used] * 1000 * 16); rec["n"] = np.round(n[used] * 127); rec["a"] = np.round(ao[used] * 255); rec["t"] = np.clip(np.round(uv[used] * 32), -32768, 32767)
        parts.append({"kind": k, "muscle": ORDER[g - 1] if g else None, "mirrored": bool(sym), "vertices": len(used), "indices": f.size})
        blob += rec.tobytes() + f.astype("<u2").tobytes()
        print(parts[-1])
    head = json.dumps(parts, separators=(",", ":")).encode(); head += b" " * (-len(head) % 4)
    open(os.path.join(args.out, "anatomy3d.bin"), "wb").write(b"FORGE3D1" + struct.pack("<I", len(head)) + head + blob)
    raise SystemExit

# --- lighting, camera
def area(loc, size, power, target=(0, -0.09, 0.95)):
    l = bpy.data.lights.new("a", "AREA"); l.size = size; l.energy = power
    o = bpy.data.objects.new("a", l); o.location = loc; sc.collection.objects.link(o)
    from mathutils import Vector
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler(); return o
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (1, 1, 1, 1); bg.inputs[1].default_value = 0.16
Zmin, Zmax = -20, 1650
HM = (Zmax - Zmin) / 1000 * 1.02; W = 0.72
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = HM; camo = bpy.data.objects.new("c", cam)
sc.collection.objects.link(camo); sc.camera = camo
sc.render.resolution_y = args.height; sc.render.resolution_x = int(round(args.height * W / HM / 2)) * 2
sc.render.film_transparent = True; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGBA"

flat = {}
def flatmat(i):
    if i not in flat:
        m = bpy.data.materials.new(f"id{i}"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
        e = nt.nodes.new("ShaderNodeEmission"); o = nt.nodes.new("ShaderNodeOutputMaterial")
        e.inputs[0].default_value = (i / 32, i / 32, i / 32, 1); nt.links.new(e.outputs[0], o.inputs[0]); flat[i] = m
    return flat[i]

for view in args.views.split(","):
    s = -1 if view == "front" else 1
    camo.location = (0, s * 3 - 0.09, (Zmax + Zmin) / 2000); camo.rotation_euler = (math.pi / 2, 0, 0 if s < 0 else math.pi)
    k = -s  # keep the key light on the viewer's left in both views
    lights = [area((-1.7 * k, s * 2.0 - .09, 2.5), .9, 85), area((1.9 * k, s * 1.5 - .09, 1.2), 1.4, 22),
              area((-1.5 * k, -s * 1.3 - .09, 1.6), .7, 60), area((1.5 * k, -s * 1.3 - .09, 1.4), .7, 60)]
    sc.cycles.samples = args.samples; sc.cycles.use_denoising = True; sc.cycles.filter_width = 1.2
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = os.path.join(args.out, f"{view}_beauty.png"); bpy.ops.render.render(write_still=True)
    # id pass: flat emission, no antialiasing, linear values
    saved = {o.name: o.data.materials[0] for o in bpy.data.objects if o.type == "MESH"}
    for o in bpy.data.objects:
        if o.type == "MESH": o.data.materials[0] = flatmat(o["group"])
    sc.render.resolution_percentage = 200; sc.cycles.samples = 1; sc.cycles.use_denoising = False; sc.cycles.filter_width = 0.01
    sc.view_settings.view_transform = "Raw"; sc.render.image_settings.color_depth = "16"
    sc.render.filepath = os.path.join(args.out, f"{view}_id.png"); bpy.ops.render.render(write_still=True)
    sc.render.image_settings.color_depth = "8"; sc.render.resolution_percentage = 100
    for o in bpy.data.objects:
        if o.type == "MESH": o.data.materials[0] = saved[o.name]
    for l in lights: bpy.data.objects.remove(l)
print("ORDER", ORDER)
