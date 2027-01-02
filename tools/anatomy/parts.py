"""Reads the simplified meshes and puts the modelled hands in place of the rough ones."""
import pickle, numpy as np
import hand
from rig import J, step
def load(path):
    out = []
    for p in pickle.load(open(path, "rb")):
        v, f = p["v"], p["f"]
        if p["kind"] == "skin":
            arm = (np.abs(v[:, 0]) > 170) & (v[:, 2] < 860) & (v[:, 2] > 600); f = f[~arm[f].any(1)]; v = v.copy()
            # The hem of the head goes in under the muscles of the neck instead of standing off like a collar.
            used = np.unique(f); z = v[:, 2]; hem = z[used][z[used] > 1300].min(); t = 1 - step(0, 55, z - hem); t[z < 1300] = 0
            mid = np.array([0, -75.0]); v[:, :2] = mid + (v[:, :2] - mid) * (1 - .24 * t)[:, None]; p = {**p, "v": v, "ao": p["ao"] * (1 - .55 * t)}
        elif p["mirrored"] and v[:, 2].min() < 830 and v[:, 0].max() < -150:
            f = f[(hand.own(v)[:, 0] < 10)[f].all(1)]             # what ends inside the hand would stick out of a closed fist
        elif p["id"] == "FMA45874": f = f[(v[:, 2] > 1168)[f].all(1)]      # frayed end of the chest over the ribs
        if len(f): out.append({**p, "f": f})
    return out + [hand.part()]
