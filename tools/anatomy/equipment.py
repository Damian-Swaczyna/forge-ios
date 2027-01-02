"""Machines as they stand in a gym: a welded frame, moving arms on real axles, cables over pulleys and a stack of plates.
A machine is one mechanism. Everything that moves follows from the turn of its arms; nothing is stretched."""
import numpy as np
from mesh import Mesh
from rig import unit

def turn_x(deg): t = np.radians(deg); c, s = np.cos(t), np.sin(t); return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])

class Stack:
    """Where the weight stack stands. The app draws the plates, because how many of them move depends on the weight of the set."""
    def __init__(self, y, x=0, bottom=112, plates=20, pitch=24, size=(262, 104, 21.5)): self.x, self.y, self.bottom, self.plates, self.pitch, self.size = x, y, bottom, plates, pitch, size
    def top(self): return self.bottom + self.plates * self.pitch

def tower(m, s, top=1185, w=440):
    """Uprights, guide rods and covers around a stack."""
    x, y = s.x, s.y
    for k in (-1, 1):
        m.beam("frame", (x + k * w / 2, y + 26, 60), (x + k * w / 2, y + 26, top), 46, 66, 9, (0, 1, 0)); m.rod("steel", (x + k * 92, y, 84), (x + k * 92, y, top - 20), 11, 2, 18); m.rod("rubber", (x + k * 92, y, 84), (x + k * 92, y, s.bottom - 2), 24, 4, 22)
        m.box("accent", (x + k * (w / 2 + 23.5), y + 26, top - 150), (2, 5, 190), .8, solid=False)
        for z in (130, top - 60): m.bolt((x + k * (w / 2 + 23), y + 26, z), (k, 0, 0))
    m.box("frame", (x, y, top + 8), (w + 52, 112, 62), 12); m.box("frame", (x, y, 66), (w, 96, 36), 6)
    m.box("plastic", (x, y + 74, (top + 90) / 2), (w - 90, 6, top - 150), 2.5)
    m.pulley((x, y - 0, top - 62), (1, 0, 0), 40)

def chest_press(hip_y, hip_z, lean, grip0, grip1):
    """A seated press. The arms stand on one axle in front of the seat; a crank under the axle pulls the cable."""
    grip0, grip1 = np.array(grip0, float), np.array(grip1, float); AX = np.array([0, (grip0[1] + grip1[1]) / 2, 262.0]); gx = abs(grip0[0]); R = np.hypot(*(grip0 - AX)[1:])
    ang = lambda g: np.degrees(np.arctan2(-(g[1] - AX[1]), g[2] - AX[2])); a0 = ang(grip0); frame, arms, s = Mesh(), Mesh(), Stack(470)
    X = 382; W = 330; m = frame
    # Base: two rails joined behind the legs and under the tower.
    for k in (-1, 1):
        m.beam("frame", (k * W, AX[1] - 60, 40), (k * W, 640, 40), 62, 74, 10); m.box("rubber", (k * W, AX[1] - 40, 4), (78, 70, 9), 3); m.box("rubber", (k * W, 610, 4), (78, 70, 9), 3)
        m.beam("frame", (k * W, AX[1], 60), (k * W, AX[1], AX[2] - 20), 52, 96, 9, (0, 1, 0)); m.beam("frame", (k * W, AX[1] + 190, 62), (k * W, AX[1] + 26, AX[2] - 62), 40, 50, 7)
        m.rod("frame", AX + [k * (W - 32), 0, 0], AX + [k * (W + 30), 0, 0], 54, 6, 36); m.rod("steel", AX + [k * (W + 29), 0, 0], AX + [k * (W + 34), 0, 0], 40, 2, 32, False)
        for q in range(4): t = np.radians(45 + 90 * q); m.bolt(AX + [k * (W - 33), 44 * np.cos(t), 44 * np.sin(t)], (-k, 0, 0), 5)
    for y, h in ((hip_y - 62, 62), (300, 62), (610, 62)): m.beam("frame", (-W, y, 40), (W, y, 40), 62, h, 9)
    # A narrow channel between the feet guides the cable.
    for k in (-1, 1): m.beam("frame", (k * 30, -70, 50), (k * 30, AX[1] - 145, 50), 10, 72, 3)
    m.rod("steel", (-34, AX[1] - 118, 50), (34, AX[1] - 118, 50), 10, 2)
    front = np.array([0, AX[1] - 118, 52.0]); m.pulley(front, (1, 0, 0), 34, 18); m.box("rubber", (0, AX[1] - 148, 50), (70, 12, 74), 4)
    # Seat on a telescopic post.
    p = np.array([0, hip_y - 62, 0.0]); m.beam("frame", p + [0, 0, 60], p + [0, 0, 262], 84, 84, 10); m.beam("steel", p + [0, 0, 250], p + [0, 0, hip_z - 184], 62, 62, 7); m.box("frame", p + [0, 0, hip_z - 178], (270, 300, 14), 4)
    m.rod("steel", p + [-42, 0, 226], p + [-70, 0, 226], 8, 2); m.rod("accent", p + [-68, 0, 226], p + [-100, 0, 226], 19, 5, 24); z = hip_z - 171
    m.box("pad", (0, hip_y - 88, z + 41), (430, 430, 78), 27, None, 7, 6, 4); m.box("pad_edge", (0, hip_y - 88, z + 6), (404, 404, 16), 5)
    # Backrest, leaning with the back.
    T = turn_x(-lean); u, n = T @ [0, 0, 1.0], T @ [0, 1.0, 0]; base = np.array([0, hip_y, hip_z]) + n * 131
    m.box("pad", base + u * 330, (330, 78, 640), 28, T, 7, 6, 4); m.box("pad_edge", base + u * 330 + n * 36, (306, 16, 614), 5, T)
    b = base + n * 78; m.beam("frame", b + u * 600, b - u * 190, 60, 72, 9, (0, 1, 0)); foot = b - u * 190; m.beam("frame", foot, (0, 300, 66), 60, 72, 9, (0, 1, 0))
    m.beam("frame", p + [0, 20, 208], foot + [0, 0, 40], 52, 52, 8); m.beam("frame", b + u * 470, (0, s.y - 40, 1010), 52, 52, 8); m.beam("frame", (-220, s.y - 40, 1010), (220, s.y - 40, 1010), 52, 52, 8)
    for k in (150, 500): m.box("frame", base + u * k + n * 46, (200, 10, 70), 3, T)
    tower(m, s); rear = np.array([0, s.y - 8, 40.0]); m.pulley([0, s.y - 32, 60], (1, 0, 0), 34, 18)
    # --- arms, in the position of the start
    m = arms; o = lambda x, r, w=0: AX + np.array([x, 0, 0]) + turn_x(a0) @ np.array([0, w, r])      # r up along the arm, w behind it
    m.rod("steel", AX - [X + 30, 0, 0], AX + [X + 30, 0, 0], 23, 3, 30)
    for k in (-1, 1):
        m.rod("frame", AX + [k * (X - 16), 0, 0], AX + [k * (X + 26), 0, 0], 46, 5, 36); m.rod("steel", AX + [k * (X + 25), 0, 0], AX + [k * (X + 34), 0, 0], 20, 3, 6)
        m.tube("frame", [o(k * (X + 5), 20), o(k * (X + 5), R - 190, 26), o(k * (X + 5), R - 50, 10), o(k * (X + 5), R + 46, 0)], 24, 90, 24)
        m.box("frame", o(k * (X + 5), R), (58, 58, 74), 12, turn_x(a0)); m.rod("steel", o(k * (gx - 84), R), o(k * (X - 8), R), 13, 2, 22)
        m.turned("grip", o(k * (gx - 78), R), o(k * (gx + 70), R), [(0, 0), (0, 15), (3, 19), (8, 19), (11, 15.5), (137, 15.5), (140, 19), (145, 19), (148, 15), (148, 0)], 26)
        m.tube("steel", [o(k * (X + 5), R + 30), o(k * (X + 5), R + 92), o(k * (X - 62), R + 138)], 13, 40, 18, False)
        m.rod("accent", o(k * (X + 5), R + 37.5), o(k * (X + 5), R + 41.5), 29, 1, 30, False); m.bolt(o(k * (X + 34), R), (k, 0, 0), 7)
    # Crank, with a pulley at its end, and the plate that sets the starting position.
    c = 196
    for k in (-1, 1): m.beam("frame", AX + [k * 17, 0, 0], AX + [k * 17, 0, -c], 9, 52, 4, (0, 1, 0))
    m.rod("frame", AX - [44, 0, 0], AX + [44, 0, 0], 44, 5, 32); m.pulley(AX - [0, 0, c], (1, 0, 0), 30, 18)
    m.turned("frame", AX + [150, 0, 0], AX + [162, 0, 0], [(0, 0), (0, 78), (2, 80), (10, 80), (12, 78), (12, 0)], 40, False)
    for k in range(7): t = np.radians(200 + 23 * k); m.rod("rubber", AX + [149, 62 * np.cos(t), 62 * np.sin(t)], AX + [163, 62 * np.cos(t), 62 * np.sin(t)], 7, 1, 14, False)
    m.rod("accent", AX + [140, 0, 62], AX + [186, 0, 62], 9, 3, 18, False); m.rod("accent", AX + [180, 0, 62], AX + [204, 0, 62], 17, 5, 22, False)
    # --- how it moves: the cable neither stretches nor slackens, so the crank lifts the plates by twice what it draws in
    tip = lambda a: AX + turn_x(a - a0) @ np.array([0, 0, -float(c)]); far = lambda a: np.linalg.norm(tip(a) - front)
    def at(grip):
        a = ang(np.array(grip)); lift = 2 * (far(a) - far(a0)); p_ = tip(a); up = np.array([0, 0, 1.0]); f_, hook = front, s.top() + 24 + lift
        d = unit(f_ - p_); nn = np.array([0, -d[2], d[1]]); nn = nn if nn[2] > 0 else -nn
        cables = [(p_ + nn * 24, f_ + nn * 24 + [0, -4, 0]), (p_ - nn * 24, f_ - nn * 28), (f_ + [0, 6, -28], (0, s.y - 36, 32)), ((0, s.y - 60, 66), (0, s.y - 34, 1123)), ((0, s.y, 1160 - 22), (0, s.y, hook))]
        return a - a0, lift, cables
    return dict(model="chest-press", groups=dict(frame=(np.zeros(3), frame), arms=(AX, arms)), stack=s, at=at, pivot=(-gx, AX[1], AX[2]))

def stack_pieces(size=(262, 104, 21.5)):
    """One plate, the top plate with its rod, a small extra plate and the pin, each around its own middle."""
    w, d, h = size; out = {}
    m = Mesh(); m.box("plate", (0, 0, 0), size, 5); m.rod("hole", (70, -d / 2 - .6, 0), (70, -d / 2 + 2, 0), 6.5, .5, 16); m.box("plate_edge", (-40, -d / 2 - .1, 0), (96, 2, 9), .8); out["plate"] = m
    m = Mesh(); m.box("steel", (0, 0, 0), size, 6); m.rod("steel", (0, 0, h / 2), (0, 0, h / 2 + 26), 17, 4, 24); m.rod("hole", (70, -d / 2 - .6, 0), (70, -d / 2 + 2, 0), 6.5, .5, 16); out["head"] = m
    m = Mesh(); m.box("plate", (0, 0, 0), (150, 74, 18), 5); m.box("accent", (0, -37, 0), (70, 2, 6), .8); out["extra"] = m
    m = Mesh(); m.rod("steel", (70, -d / 2 - 30, 0), (70, -d / 2 + 30, 0), 6, 1.5, 16); m.rod("accent", (70, -d / 2 - 58, 0), (70, -d / 2 - 20, 0), 15, 4, 24); out["pin"] = m
    return out
