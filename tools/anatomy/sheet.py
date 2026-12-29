"""python3 sheet.py parts.pkl out.png [ids]: start and end pose of each exercise with the working muscles lit."""
import warnings; warnings.filterwarnings("ignore")
import os; os.environ["OMP_NUM_THREADS"] = "1"
import sys, re, pickle, os, numpy as np
from concurrent.futures import ProcessPoolExecutor
from PIL import Image, ImageDraw
import preview, solver, motions
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Packages/ForgeCore/Sources/ForgeCore/Catalog/ExerciseCatalog.swift")).read()
TIMES = [float(x) for x in os.environ.get("T", "0,1").split(",")]; LIT = {}
for block in re.split(r'\n\s+id: "', src)[1:]:
    LIT[block.split('"')[0]] = {m: 1 if r == "primary" else .45 for m, r in re.findall(r'\(\.(\w+), \.(primary|secondary)', block)} or {**{m: 1 for m in re.findall(r'\.(\w+)', (re.search(r'primary: \[(.*?)\]', block) or [0, ''])[1])}, **{m: .45 for m in re.findall(r'\.(\w+)', (re.search(r'secondary: \[(.*?)\]', block) or [0, ''])[1])}}
body = None
def load(path):
    """The weights only change with rig.py, so they are kept between runs."""
    here = os.path.dirname(os.path.abspath(__file__)); keep = path + ".body"
    if not os.path.exists(keep) or os.path.getmtime(keep) < max(os.path.getmtime(path), os.path.getmtime(here + "/rig.py"), os.path.getmtime(here + "/preview.py")):
        with open(keep, "wb") as f: pickle.dump(preview.Body(path), f)
    return pickle.load(open(keep, "rb"))
def one(i):
    global body
    body = body or load(sys.argv[1]); out = Image.new("RGB", (470, 268), (30, 30, 34)); m = motions.ALL[i]
    try:
        ev = [motions.evaluate(i, t) for t in TIMES]; pts = []
        for R, P, gear, c in ev:
            v, _ = body.posed(*solver.pack(R, P)); cam = solver.rot((1, 0, 0), m["pitch"]) @ solver.rot((0, 0, 1), -m["yaw"]); pts.append(v @ cam.T)
        v = np.concatenate(pts); b = (v.min(0) - 90, v.max(0) + 90)
        for k, (R, P, gear, c) in enumerate(ev): im, _ = preview.draw(body, *solver.pack(R, P), gear, LIT.get(i, {}), m["yaw"], pitch=m["pitch"], bounds=b); out.paste(im, (k * 235, 18))
    except Exception as e: ImageDraw.Draw(out).text((5, 60), repr(e)[:70], fill="red")
    ImageDraw.Draw(out).text((4, 3), i, fill="white"); return out
if __name__ == "__main__":
    load(sys.argv[1]); ids = sys.argv[3:] or list(motions.ALL)
    with ProcessPoolExecutor(4) as ex: ims = list(ex.map(one, ids, chunksize=4))
    n = 4; s = Image.new("RGB", (n * 474, -(-len(ims) // n) * 272), "white")
    for k, im in enumerate(ims): s.paste(im, (k % n * 474, k // n * 272))
    s.save(sys.argv[2])
