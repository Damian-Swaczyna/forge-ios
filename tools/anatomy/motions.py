"""The movement and equipment of every built-in exercise. Millimetres; the figure faces -y, the right hand is at x < 0.
Each entry: start pose, end pose, equipment, camera angle (0 front, 90 from the figure's left side)."""
import numpy as np
from rig import unit
from solver import rot
import equipment
IN, OUT, FWD, UP = (1, 0, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1)     # where the right thumb points
MIR = np.array([-1, 1, 1])
ALL = {}

# --- equipment: functions of the pose, called for every sample
def cyl(a, b, r, m="steel"): return dict(k="cyl", a=np.array(a, float), b=np.array(b, float), r=r, m=m)
def box(c, s, rx=0, m="pad"): return dict(k="box", c=np.array(c, float), s=np.array(s, float), rx=rx, m=m)
def fixed(*g): return lambda c: list(g)
def barbell(half=720, plate=205, r=14):
    def f(c):
        m = (c.g["R"] + c.g["L"]) / 2; d = unit(c.g["L"] - c.g["R"]); out = [cyl(m - d * half * 1.25, m + d * half * 1.25, r)]
        for s in (-1, 1): out += [cyl(m + s * d * half, m + s * d * (half + 45), plate, "dark"), cyl(m + s * d * (half + 45), m + s * d * (half + 75), plate * .7, "dark")]
        return out
    return f
def bar(half=300, r=13): return lambda c: [cyl((c.g["R"] + c.g["L"]) / 2 - unit(c.g["L"] - c.g["R"]) * half, (c.g["R"] + c.g["L"]) / 2 + unit(c.g["L"] - c.g["R"]) * half, r)]
def dumbbells(sides="RL", r=52):
    def f(c):
        out = []
        for s in sides:
            g, a = c.g[s], c.axis(s); out.append(cyl(g - a * 75, g + a * 75, 13))
            for q in (-1, 1): out.append(cyl(g + a * q * 68, g + a * q * 128, r, "dark"))
        return out
    return f
def handles(half=60): return lambda c: [cyl(c.g[s] - c.axis(s) * half, c.g[s] + c.axis(s) * half, 15, "dark") for s in "RL"]
def cable(x, y, z, each=False, sides="RL"):
    """From a pulley to the middle of the bar, or to each hand from its own side."""
    def f(c):
        if not each: m = (c.g["R"] + c.g["L"]) / 2 if sides == "RL" else c.g[sides]; return [cyl(m, (x, y, z), 5)]
        return [cyl(c.g[s], np.array([x, y, z]) * ([1, 1, 1] if s == "R" else MIR), 5) for s in sides]
    return f
def tower(y, z, x=0): return fixed(cyl((x, y, 0), (x, y, z + 90), 38, "dark"), cyl((x - 40, y, z), (x + 40, y, z), 48, "dark"), box((x, y, 15), (420, 420, 30), m="dark"))
def arms(px, py, pz):
    """A lever for each hand, hanging from the frame of the machine behind the seat."""
    return lambda c: [cyl(c.g[s], np.array([px, py, pz]) * ([1, 1, 1] if s == "R" else MIR), 17, "dark") for s in "RL"] + [cyl((px - 20, py, pz), (-px + 20, py, pz), 26, "dark"), cyl((0, py, 0), (0, py, pz), 32, "dark")]
def seat(hip_y, hip_z, back=0, w=330, back_len=720):
    """Seat under the hips and a backrest leaning `back` degrees."""
    g = [box((0, hip_y - 95, hip_z - 112), (w, 430, 60)), cyl((0, hip_y - 60, 0), (0, hip_y - 60, hip_z - 140), 40, "dark"), box((0, hip_y - 60, 14), (420, 560, 28), m="dark")]
    if back is not None:
        d = rot((1, 0, 0), -back) @ np.array([0, 0, 1.0]); n = rot((1, 0, 0), -back) @ np.array([0, 1.0, 0])
        g.append(box(np.array([0, hip_y, hip_z]) + d * (back_len / 2 - 60) + n * 148, (w - 30, 55, back_len), -back))
    return fixed(*g)
def bench(top=420, y0=-250, y1=960, w=290): return fixed(box((0, (y0 + y1) / 2, top - 32), (w, y1 - y0, 64)), *[cyl((x, y, 0), (x, y, top - 60), 22, "dark") for x in (-110, 110) for y in (y0 + 130, y1 - 130)])
def pads(where, r=48, half=230):
    """A roller across both legs at a place on the shin or thigh that moves with it."""
    def f(c): p = c.point(*where); return [cyl(p * [0, 1, 1] - [half, 0, 0], p * [0, 1, 1] + [half, 0, 0], r, "pad")]
    return f

def add(i, a, b, *gear, yaw=60, pitch=8, hold=False, rig=None):
    if rig: gear = (lambda c: [cyl(a, b, 4, "cable") for a, b in rig["at"](c.g["R"])[2]],)
    ALL[i] = dict(a=a, b={**a, **b}, gear=gear, yaw=yaw, pitch=pitch, hold=hold, rig=rig)

# --- body positions
def sit(y=0, z=470, lean=0, feet=-430, wide=-125, **k): return {**dict(hy=y, hz=z, pitch=-lean, f=(wide, y + feet, 58), kp=(-.15, -1, .6)), **k}
SUP = dict(hy=60, hz=505, pitch=-90, f=(-240, -330, 58), kp=(-.45, -.8, 1), neck=8)                       # on a flat bench
def incline(deg=35): return dict(hy=0, hz=470, pitch=-(90 - deg), f=(-240, -430, 58), kp=(-.4, -1, .7), neck=10)
STAND = dict(f=(-110, -66, 58), h=(-215, -110, 745), hp=(-.3, 1, 0))
HANG = dict(hy=-82, hz=1010, f=(-80, 40, 560), kp=(-.1, -1, -.2), fp=35)
BP = (-.75, .55, -.4)

# --- chest
PRESS = equipment.chest_press(0, 470, 6, (-300, -176, 885), (-300, -500, 885))
A = sit(lean=6); add("machine-chest-press", {**A, "f": (-150, -470, 71), "h": (-300, -176, 885), "hp": (-.55, .45, -.8), "ha": IN}, dict(h=(-300, -500, 885)), rig=PRESS, yaw=48, pitch=9)
add("barbell-bench-press", {**SUP, "h": (-330, 480, 735), "hp": (-.75, -.35, -.8), "ha": IN}, dict(h=(-300, 545, 1085)), bench(), barbell(), yaw=60, pitch=14)
A = incline(); add("incline-bench-press", {**A, "h": (-330, 170, 925), "hp": (-.75, -.1, -.9), "ha": IN}, dict(h=(-300, 60, 1335)), seat(0, 470, 55, back_len=800), barbell(), yaw=60, pitch=12)
add("dumbbell-bench-press", {**SUP, "h": (-345, 490, 745), "hp": (-.8, -.3, -.8), "ha": IN}, dict(h=(-190, 545, 1080)), bench(), dumbbells(), yaw=55, pitch=16)
add("incline-dumbbell-press", {**A, "h": (-345, 170, 930), "hp": (-.8, -.1, -.9), "ha": IN}, dict(h=(-190, 60, 1330)), seat(0, 470, 55, back_len=800), dumbbells(), yaw=50, pitch=12)
A = sit(lean=4); add("pec-fly-machine", {**A, "h": (-610, -190, 930), "hp": (-.4, .8, -.4), "ha": UP}, dict(h=(-60, -440, 930), hp=(-1, .1, -.2)), seat(0, 470, 4), handles(95), arms(-300, 215, 1420), yaw=25, pitch=18)
A = dict(STAND, f=(-120, -200, 58), fL=(120, 60, 58), pitch=12, neck=-8); add("cable-fly", {**A, "h": (-640, -190, 1230), "hp": (-.4, .8, -.5), "ha": UP}, dict(h=(-55, -570, 1010), hp=(-1, .2, -.1)), handles(45), cable(-900, 0, 1750, True), yaw=30)
P = dict(pitch=78, neck=-22, f=(-90, 640, 105), fp=62, kp=(-.1, 0, -1), ha=IN, hp=(-.7, .7, .1), curl=.12, wrist=0)
add("push-up", {**P, "hy": -130, "hz": 420, "h": (-250, -610, 35)}, dict(hy=-130, hz=215, pitch=88), fixed(box((0, -50, -8), (760, 1900, 16))), yaw=75, pitch=10)
D = dict(hy=-20, pitch=14, neck=-6, f=(-70, 330, 480), kp=(-.1, -1, -.6), fp=40, ha=FWD, hp=(-.25, 1, .1))
add("chest-dip", {**D, "hz": 900, "h": (-255, -90, 880)}, dict(hz=640, pitch=26), fixed(*[cyl((x, -330, 880), (x, 300, 880), 20) for x in (-255, 255)], *[cyl((x, 300, 880), (x, 300, 0), 26, "dark") for x in (-255, 255)]), yaw=55)
add("assisted-dip", {**D, "hz": 900, "h": (-255, -90, 880), "f": (-90, 250, 420)}, dict(hz=690, pitch=20, f=(-90, 250, 210)), fixed(*[cyl((x, -330, 880), (x, 300, 880), 20) for x in (-255, 255)], *[cyl((x, 340, 1500), (x, 340, 0), 26, "dark") for x in (-255, 255)]),
    lambda c: [box(c.point("shin", 40) * [0, 1, 1] + [0, 40, -85], (420, 460, 60))], yaw=55)

# --- back
A = sit(lean=4, z=470); add("lat-pulldown", {**A, "h": (-390, -130, 1590), "hp": (-.7, .2, -.7), "ha": IN}, dict(h=(-370, -165, 1060), pitch=-14, hp=(-.6, .35, -1)), seat(0, 470, None), bar(520), cable(0, -150, 2050), pads(("thigh", 330, 95)), fixed(cyl((-30, -150, 2050), (30, -150, 2050), 50, "dark")), yaw=145)
add("iso-lateral-pulldown", {**A, "h": (-330, -190, 1540), "hp": (-.8, .2, -.6), "ha": IN}, dict(h=(-320, -215, 1070), pitch=-12, hp=(-.6, .4, -1)), seat(0, 470, None), handles(), arms(-330, -640, 1760), pads(("thigh", 330, 95)), yaw=145)
A = sit(z=330, feet=-790, wide=-110, kp=(-.2, -.3, 1), fp=-8)
add("seated-cable-row", {**A, "pitch": 16, "neck": -8, "h": (-55, -690, 690), "hp": (-.35, 1, -.5), "ha": UP}, dict(pitch=-6, neck=0, h=(-60, -165, 640), hp=(-.35, 1, -.3)), fixed(box((0, 0, 200), (330, 480, 60)), box((0, -860, 130), (420, 30, 260), 0, "dark"), cyl((0, 0, 0), (0, 0, 170), 40, "dark")), lambda c: [cyl(c.g["R"], c.g["L"], 12)] , handles(), cable(0, -1500, 640), tower(-1500, 640), yaw=115)
add("straight-arm-pulldown", {**STAND, "pitch": 14, "neck": -8, "h": (-190, -745, 1490), "ha": IN, "hp": (-.6, .3, -.8)}, dict(h=(-205, -330, 735), hp=(-.3, 1, 0)), bar(280), cable(0, -900, 1980), tower(-900, 1980), yaw=115)
B = dict(hy=90, hz=760, pitch=62, neck=-28, f=(-140, -66, 58), kp=(-.15, -1, 0), hp=(-.45, 1, .3), ha=IN)
add("barbell-row", {**B, "h": (-270, -420, 440)}, dict(h=(-270, -215, 745), hp=(-.45, .8, 1)), barbell(), yaw=105)
B1 = dict(hy=110, hz=790, pitch=76, neck=-24, f=(-120, 40, 58), fL=(70, 250, 505), fpL=70, kpL=(0, -1, -.6), hL=(150, -420, 475), hpL=(.3, 1, 0), haL=IN, ha=FWD, hp=(-.2, 1, .4), curlL=1)
add("dumbbell-row", {**B1, "h": (-190, -400, 430)}, dict(h=(-200, -150, 760), hp=(-.15, .7, 1)), bench(430, -640, 420), dumbbells("R"), yaw=-65)
HB = lambda half: fixed(cyl((-half, -82, 2140), (half, -82, 2140), 16), *[cyl((x, -82, 0), (x, -82, 2160), 30, "dark") for x in (-half, half)])
add("pull-up", {**HANG, "hz": 1005, "f": (-80, 60, 575), "h": (-350, -82, 2140), "hp": (-1, -.1, -.3), "ha": IN}, dict(hz=1360, pitch=-10, f=(-80, 100, 930), hp=(-.9, .1, -.9)), HB(640), yaw=150)
add("assisted-pull-up", {**HANG, "hz": 1005, "h": (-350, -82, 2140), "hp": (-1, -.1, -.3), "ha": IN, "f": (-90, 230, 535)}, dict(hz=1340, pitch=-8, f=(-90, 230, 870), hp=(-.9, .1, -.9)), HB(640), lambda c: [box(c.point("shin", 40) * [0, 1, 1] + [0, 40, -85], (420, 460, 60))], yaw=145)
add("chin-up", {**HANG, "hz": 985, "f": (-80, 60, 555), "h": (-200, -82, 2140), "hp": (-.2, -1, -.4), "ha": OUT}, dict(hz=1380, pitch=-10, f=(-80, 100, 950), hp=(-.25, -.6, -1)), HB(640), yaw=40)
add("face-pull", {**STAND, "f": (-120, 0, 58), "pitch": -4, "h": (-60, -580, 1420), "hp": (-1, .2, 0), "ha": UP}, dict(h=(-245, -225, 1460), hp=(-1, .3, -.05)), handles(40), cable(0, -1250, 1480, False), lambda c: [cyl(c.g[s], (c.g["R"] + c.g["L"]) / 2 + [0, -130, 0], 9, "dark") for s in "RL"], tower(-1250, 1480), yaw=130)
E45 = dict(hy=0, hz=880, f=(-110, 480, 420), fp=-25, kp=(-.1, -1, .4), h=(80, -330, 0))
def backext(p): return dict(E45, pitch=p, neck=-6)
add("back-extension", {**backext(98), "lum": 14, "chest": 8, "h": (60, -470, 700), "hp": (-1, -.2, -.6), "ha": UP, "hug": 1}, dict(pitch=48, lum=-2, chest=0, h=(60, -480, 1130)), fixed(box((0, -70, 800), (330, 90, 260), 42), box((0, 560, 330), (420, 60, 260), -35, "dark"), cyl((0, -20, 720), (0, 520, 200), 34, "dark"), cyl((0, -40, 0), (0, -40, 760), 30, "dark"), cyl((0, 520, 0), (0, 520, 230), 30, "dark")), yaw=115)
DL = dict(f=(-125, -66, 58), kp=(-.3, -1, 0), ha=IN, hp=(-.3, 1, 0))
add("deadlift", {**DL, "hy": 190, "hz": 560, "pitch": 52, "neck": -22, "h": (-255, -165, 235)}, dict(hy=-82, hz=826, pitch=0, neck=0, h=(-245, -140, 735)), barbell(plate=225), yaw=55)

# --- shoulders
add("overhead-press", {**STAND, "f": (-130, -66, 58), "h": (-250, -215, 1375), "hp": (-.35, -.5, -1), "ha": IN, "pitch": -3}, dict(h=(-255, -80, 1935), hp=(-.9, -.4, -.3), pitch=0), barbell(plate=165), yaw=40)
A = sit(lean=5); add("shoulder-press-machine", {**A, "h": (-330, -90, 1040), "hp": (-.7, -.1, -1), "ha": IN}, dict(h=(-240, -60, 1565), hp=(-1, -.2, -.4)), seat(0, 470, 5), handles(), arms(-400, 260, 1150), yaw=45)
add("dumbbell-shoulder-press", {**A, "h": (-370, -40, 1060), "hp": (-.7, -.1, -1), "ha": IN}, dict(h=(-180, -30, 1580), hp=(-1, -.2, -.4)), seat(0, 470, 5), dumbbells(), yaw=35)
add("lateral-raise", {**STAND, "h": (-235, -110, 750), "ha": FWD}, dict(h=(-725, -170, 1330), hp=(-.1, 1, .35), pitch=4), dumbbells(), yaw=15)
add("cable-lateral-raise", {**STAND, "h": (-60, -190, 760), "ha": FWD, "hp": (-.6, 1, 0), "hL": (270, -60, 860), "hpL": (1, .6, 0), "haL": FWD}, dict(h=(-725, -170, 1330), hp=(-.1, 1, .35)), lambda c: [cyl(c.g["R"] - c.axis("R") * 55, c.g["R"] + c.axis("R") * 55, 15, "dark")], cable(560, -150, 120, sides="R"), tower(-150, 120, 560), yaw=10)
add("rear-delt-fly", {**B, "pitch": 74, "h": (-90, -420, 400), "ha": FWD, "hp": (-1, .2, .3)}, dict(h=(-690, -400, 1060), hp=(-.2, .5, 1)), dumbbells(), yaw=25, pitch=14)
A = sit(); add("rear-delt-machine", {**A, "h": (-90, -560, 940), "hp": (-1, .1, -.2), "ha": UP}, dict(h=(-725, -110, 950), hp=(-.4, .8, -.4)), seat(0, 470, None), fixed(box((0, -245, 930), (250, 60, 380))), handles(95), arms(-250, -720, 1420), yaw=150, pitch=16)
add("shrug", {**STAND, "h": (-250, -90, 748), "ha": FWD}, dict(shrug=20, h=(-250, -90, 830)), dumbbells(), yaw=20)

# --- arms
C = dict(STAND, f=(-110, -66, 58)); CU = dict(h=(-215, -330, 1290), hp=(-.1, .75, -1))
add("barbell-curl", {**C, "h": (-235, -140, 748), "ha": OUT, "hp": (-.1, 1, -.1)}, CU, barbell(560, 130), yaw=50)
add("dumbbell-curl", {**C, "h": (-245, -110, 748), "ha": OUT, "hp": (-.1, 1, -.1)}, CU, dumbbells(), yaw=45)
add("hammer-curl", {**C, "h": (-235, -110, 748), "ha": FWD, "hp": (-.1, 1, -.1)}, dict(h=(-215, -320, 1290), ha=(0, .35, 1), hp=(-.1, .75, -1)), dumbbells(), yaw=55)
add("cable-curl", {**C, "h": (-215, -170, 752), "ha": OUT, "hp": (-.1, 1, -.1)}, dict(CU, h=(-205, -330, 1270)), bar(280), cable(0, -620, 90), tower(-620, 90), yaw=55)
A = sit(lean=-6); add("machine-biceps-curl", {**A, "h": (-190, -510, 610), "ha": OUT, "hp": (-.1, -.3, -1)}, dict(h=(-190, -290, 1075), hp=(-.1, -.5, -1)), seat(0, 470, None), fixed(box((0, -262, 660), (470, 60, 230), -42), cyl((0, -262, 0), (0, -262, 630), 26, "dark")), bar(230), yaw=60)
add("triceps-pushdown", {**C, "pitch": 8, "neck": -4, "h": (-160, -400, 1130), "ha": IN, "hp": (-.15, .8, -1)}, dict(h=(-190, -250, 770), hp=(-.15, 1, -.1)), bar(250), cable(0, -520, 1980), tower(-520, 1980), yaw=115)
A = sit(lean=5); add("machine-triceps-press", {**A, "h": (-275, -150, 740), "ha": FWD, "hp": (-.25, 1, .1)}, dict(h=(-265, -160, 450)), seat(0, 470, 5), handles(), arms(-330, 215, 760), yaw=55)
A = sit(lean=2); add("overhead-triceps-extension", {**A, "h": (-60, 215, 1190), "ha": IN, "hp": (-.25, -.5, 1)}, dict(h=(-65, -20, 1590), hp=(-.5, -1, .2)), seat(0, 470, 2, back_len=430), lambda c: [cyl((c.g["R"] + c.g["L"]) / 2 + [0, 0, z], (c.g["R"] + c.g["L"]) / 2 + [0, 0, z + q], r, m) for z, q, r, m in ((-170, 190, 15, "steel"), (-60, 60, 70, "dark"), (-235, 65, 70, "dark"))], yaw=65)
add("skull-crusher", {**SUP, "h": (-150, 850, 800), "hp": (-.12, .1, 1), "ha": IN}, dict(h=(-160, 620, 1080), hp=(-.3, .9, .5)), bench(), barbell(420, 120), yaw=65, pitch=12)
add("wrist-curl", {**sit(z=470), "pitch": 26, "neck": 10, "h": (-140, -520, 505), "ha": OUT, "hp": (-.1, 1, -.4), "wrist": 38}, dict(h=(-140, -500, 600), wrist=-42), seat(0, 470, None), barbell(330, 100), yaw=65)

# --- legs
Q = dict(f=(-150, -66, 58), out=18, kp=(-.35, -1, 0), ha=IN, hp=(-.4, .4, -1))
add("back-squat", {**Q, "h": (-390, 30, 1400), "pitch": 6}, dict(hy=230, hz=430, pitch=40, neck=-22, h=(-390, -210, 955)), lambda c: barbell()(c.moved("chest", (0, 48, 1385))), yaw=60)
add("goblet-squat", {**Q, "h": (-52, -290, 1200), "hp": (-.5, -.1, -1), "ha": UP, "curl": .5, "pitch": 3}, dict(hy=170, hz=400, pitch=24, neck=-12, h=(-52, -300, 800)), lambda c: [cyl((c.g["R"] + c.g["L"]) / 2 + [0, 0, z], (c.g["R"] + c.g["L"]) / 2 + [0, 0, z + q], r, m) for z, q, r, m in ((-130, 200, 15, "steel"), (40, 65, 72, "dark"), (-170, 65, 72, "dark"))], yaw=50)
L = dict(hy=0, hz=430, pitch=-48, neck=14, fp=-45, kp=(-.35, -1, 1), ha=FWD, h=(-290, -40, 330), hp=(-.4, 1, .2), out=8)
add("leg-press", {**L, "f": (-150, -330, 760)}, dict(f=(-150, -575, 960)), fixed(box((0, 330, 720), (330, 60, 800), -48), box((0, -20, 330), (340, 330, 60), 8), cyl((-260, 300, 60), (-260, -1050, 1290), 24, "dark"), cyl((260, 300, 60), (260, -1050, 1290), 24, "dark"), box((0, 0, 15), (640, 900, 30), m="dark")),
    lambda c: [box(np.array([0, c.p["f"][1], c.p["f"][2]]) + [0, -75, 65], (560, 40, 420), -45, "dark")], handles(50), yaw=70)
H = dict(f=(-150, -330, 90), fp=-18, kp=(-.3, -1, .2), out=12, ha=FWD, hp=(-.6, -.2, -1), pitch=-20)
add("hack-squat", {**H, "hy": -40, "hz": 830, "h": (-280, -10, 1290)}, dict(hy=110, hz=480, h=(-280, 135, 945)), lambda c: [box(c.point("chest", 0) * [0, 1, 1] + rot((1, 0, 0), -20) @ np.array([0, 135, -70]), (340, 60, 900), -20)] + [cyl(c.point("clavicle", 90) * k + [0, 0, 70], c.point("clavicle", 90) * k + [0, 130, 100], 48, "pad") for k in ([1, 1, 1], [-1, 1, 1])],
    fixed(cyl((-250, -40, 40), (-250, 480, 1500), 26, "dark"), cyl((250, -40, 40), (250, 480, 1500), 26, "dark"), box((0, -370, 50), (640, 520, 40), 18, "dark")), handles(), yaw=65)
X = dict(hy=0, hz=560, pitch=-12, kp=(-.12, -1, .5), h=(-265, -30, 470), ha=FWD, hp=(-.3, 1, .2), out=4)
add("leg-extension", {**X, "f": (-90, -330, 195)}, dict(f=(-90, -745, 590), fp=-65), seat(0, 560, 12), handles(50), pads(("shin", 270, 85)), yaw=70)
add("leg-curl", {**X, "f": (-90, -745, 575), "fp": -65}, dict(f=(-90, -240, 225), fp=-5), seat(0, 560, 12), handles(50), pads(("shin", 280, -85)), pads(("thigh", 330, 95)), yaw=70)
add("romanian-deadlift", {**DL, "h": (-235, -145, 742)}, dict(hy=130, hz=790, pitch=74, neck=-26, h=(-235, -290, 440)), barbell(plate=190), yaw=115)
HT = dict(f=(-150, -470, 58), kp=(-.25, -.6, 1), ha=IN, hp=(-1, .3, 0), neck=34)
add("hip-thrust", {**HT, "hy": -30, "hz": 230, "pitch": -48, "h": (-330, -120, 330)}, dict(hy=-40, hz=470, pitch=-88, h=(-330, -45, 585)), bench(430, 280, 640, 900), lambda c: barbell(plate=215)(c.moved("pelvis", (0, -190, 850))), yaw=65)
LU = dict(ha=FWD, hp=(-.2, 1, 0), out=4)
add("walking-lunge", {**LU, "hy": -82, "hz": 800, "f": (-90, -330, 58), "fL": (90, 230, 90), "fpL": 35, "h": (-240, -110, 720)}, dict(hz=490, hy=-60, f=(-90, -430, 58), fL=(90, 420, 125), fpL=62, kpL=(0, -1, -.7), h=(-240, -90, 410)), dumbbells(), yaw=65)
T = sit(lean=10, z=500); Tg = dict(T, h=(-265, -30, 410), ha=FWD, hp=(-.3, 1, .2))
Kn = lambda s: lambda c: [box(c.point("thigh", 360, 0) * k + np.array([s * 78, 0, 0]) * k, (45, 200, 150)) for k in ([1, 1, 1], [-1, 1, 1])]
add("hip-adduction", {**Tg, "f": (-430, -330, 170), "kp": (-1, -.8, .5)}, dict(f=(-110, -430, 170), kp=(-.1, -1, .5)), seat(0, 500, 10), handles(50), Kn(1), yaw=12, pitch=20)
add("hip-abduction", {**Tg, "f": (-110, -430, 170), "kp": (-.1, -1, .5)}, dict(f=(-430, -330, 170), kp=(-1, -.8, .5)), seat(0, 500, 10), handles(50), Kn(-1), yaw=12, pitch=20)
CR = dict(h=(-230, -230, 1330), hp=(-.6, .2, -1), ha=IN, out=4)
add("standing-calf-raise", {**CR, "hz": 890, "f": (-90, -66, 120), "fp": -14}, dict(hz=975, h=(-230, -230, 1415), f=(-90, -100, 205), fp=38), fixed(box((0, -205, 45), (560, 190, 90), 0, "dark")), lambda c: [cyl(c.point("clavicle", 110) * k + [0, -110, 62], c.point("clavicle", 110) * k + [0, 120, 62], 46, "pad") for k in ([1, 1, 1], [-1, 1, 1])] , handles(), yaw=115)
SC = sit(z=470, feet=-360, wide=-90)
add("seated-calf-raise", {**SC, "f": (-90, -400, 115), "fp": -14, "h": (-110, -430, 640), "ha": IN, "hp": (-.5, .7, -.2)}, dict(f=(-90, -425, 190), fp=34, h=(-110, -430, 700)), seat(0, 470, None), fixed(box((0, -535, 45), (460, 190, 90), 0, "dark")), pads(("thigh", 360, 105)), yaw=70)
add("tibialis-raise", {**STAND, "hy": 60, "hz": 815, "pitch": -4, "f": (-95, -150, 58), "fp": 0, "h": (-215, 10, 745)}, dict(fp=-32), fixed(box((0, 225, 800), (900, 60, 1600), 0, "dark")), yaw=70)

# --- core
FL = dict(hy=0, hz=112, pitch=-90, f=(-110, -480, 58), kp=(-.15, -.3, 1))
add("crunch", {**FL, "h": (-140, 640, 215), "hp": (-1, .1, .1), "ha": (.5, 0, -1), "curl": .4, "neck": 6}, dict(lum=16, chest=34, neck=20, h=(-140, 465, 480), hp=(-1, -.2, .3)), fixed(box((0, 80, -8), (640, 1500, 16))), yaw=75, pitch=12)
K = dict(hy=120, hz=470, f=(-100, 390, 70), fp=70, kp=(-.1, -1, -.5), ha=UP, hp=(-.6, -.7, -.6))
add("cable-crunch", {**K, "pitch": 12, "h": (-110, -190, 985)}, dict(pitch=30, lum=34, chest=34, neck=14, h=(-110, -400, 480), hp=(-.6, .2, -.8)), cable(0, -430, 1900), lambda c: [cyl(c.g[s], (c.g["R"] + c.g["L"]) / 2 + [0, -30, 170], 9, "dark") for s in "RL"], tower(-430, 1900), fixed(box((0, 160, -8), (560, 900, 16))), yaw=65)
add("hanging-leg-raise", {**HANG, "hz": 995, "f": (-70, -66, 230), "fp": 25, "h": (-270, -82, 2140), "hp": (-1, -.1, -.3), "ha": IN}, dict(pitch=-14, lum=8, f=(-70, -790, 1110), kp=(-.1, -.4, 1)), HB(640), yaw=65)
RT = dict(hy=0, hz=112, pitch=-38, lum=6, chest=6, f=(-100, -560, 130), kp=(-.1, -.3, 1), ha=UP, haL=UP, hp=(-1, .3, -.4), curl=.7)
add("russian-twist", {**RT, "twist": 36, "h": (-320, -130, 400), "hL": (-220, -150, 400), "hpL": (.6, -.5, -.5)}, dict(twist=-36, h=(220, -150, 400), hL=(320, -130, 400), hp=(-.6, -.5, -.5), hpL=(1, .3, -.4)), lambda c: [cyl((c.g["R"] + c.g["L"]) / 2 - [0, 25, 0], (c.g["R"] + c.g["L"]) / 2 + [0, 25, 0], 105, "dark")], fixed(box((0, -150, -8), (640, 1300, 16))), yaw=35, pitch=16)
add("plank", dict(pitch=84, hy=-60, hz=290, neck=-18, f=(-80, 700, 105), fp=62, kp=(-.1, 0, -1), h=(-150, -760, 45), hp=(-.2, .5, -1), ha=UP), dict(hz=300), fixed(box((0, -50, -8), (640, 1900, 16))), yaw=75, hold=True)
add("side-plank", dict(roll=-70, hy=0, hz=330, hx=0, f=(715, 0, 45), fL=(715, 0, 125), align=1, kp=(0, -1, 0), h=(-440, -250, 45), hp=(0, .3, -1), ha=UP, hL=(-20, -60, 500), hpL=(-.2, .2, 1), haL=FWD, curlL=.2), dict(hz=345), fixed(box((50, 0, -8), (1900, 640, 16))), yaw=20, hold=True)

# --- what swings around a joint
_elbow = {"h": (-225, -75, 1045)}; _knee = {"f": (-90, -420, 545)}; _front = (0, 110, 380)
PIVOTS = {"machine-chest-press": {"h": PRESS["pivot"]}, "overhead-press": {"h": (-252, 230, 1650)}, "lateral-raise": {"h": (-190, -72, 1335)}, "cable-lateral-raise": {"h": (-190, -72, 1335)}, "rear-delt-fly": {"h": (-190, -385, 890)}, "cable-fly": {"h": (-167, -185, 1310)},
          "pec-fly-machine": {"h": (-167, 20, 964)}, "barbell-curl": _elbow, "dumbbell-curl": _elbow, "hammer-curl": _elbow, "cable-curl": _elbow, "triceps-pushdown": {"h": (-190, -130, 1045)},
          "machine-biceps-curl": {"h": (-190, -270, 770)}, "rear-delt-machine": {"h": (-167, -40, 964)}, "straight-arm-pulldown": {"h": (-167, -175, 1310)},
          "overhead-triceps-extension": {"h": (-120, -40, 1280)}, "skull-crusher": {"h": (-150, 580, 790)}, "leg-extension": _knee, "leg-curl": _knee, "hanging-leg-raise": {"f": (-70, -82, 1000)},
          "russian-twist": {"h": _front, "hL": _front}}

# --- added in 0.7.1: mostly the movements above with other hands, seats or equipment
def like(i, base, a={}, b={}, gear=None, pivot=None, **o):
    m = ALL[base]; ALL[i] = {**m, "a": {**m["a"], **a}, "b": {**m["b"], **a, **{k: v for k, v in m["b"].items() if k not in a}, **b}, "gear": m["gear"] if gear is None else gear, **o}
    if pivot is not None: PIVOTS[i] = pivot
    elif base in PIVOTS: PIVOTS[i] = PIVOTS[base]
def rails(y, x=620, top=2050): return fixed(*[cyl((s * x, y, 0), (s * x, y, top), 22, "dark") for s in (-1, 1)], cyl((-x, y, top), (x, y, top), 22, "dark"))
def one(half=55): return lambda c: [cyl(c.g["R"] - c.axis("R") * half, c.g["R"] + c.axis("R") * half, 15, "dark")]
def upright(c, half=95, r=62): m = (c.g["R"] + c.g["L"]) / 2; return [cyl(m - [0, 0, half], m + [0, 0, half], 15), cyl(m + [0, 0, half - 30], m + [0, 0, half + 40], r, "dark"), cyl(m - [0, 0, half + 40], m - [0, 0, half - 30], r, "dark")]
BACK = (0, 1, 0)
A = sit(lean=28); add("incline-chest-press-machine", {**A, "h": (-265, -60, 990), "hp": (-.9, .3, -.6), "ha": IN}, dict(h=(-200, -330, 1270)), seat(0, 470, 28), handles(), arms(-330, 330, 1500), yaw=55)
A = sit(lean=6); add("decline-chest-press-machine", {**A, "h": (-265, -110, 800), "hp": (-.9, .6, .1), "ha": IN}, dict(h=(-200, -430, 660)), seat(0, 470, 6), handles(), arms(-330, 215, 1350), yaw=55)
add("decline-bench-press", dict(hy=60, hz=600, pitch=-104, f=(-130, -400, 500), kp=(-.2, -.2, 1), neck=8, h=(-330, 420, 700), hp=(-.75, -.2, -.8), ha=IN), dict(h=(-300, 420, 1050)), fixed(box((0, 330, 450), (290, 1100, 64), -14), cyl((0, -150, 0), (0, -150, 540), 26, "dark"), cyl((0, 760, 0), (0, 760, 320), 26, "dark")), barbell(), yaw=60, pitch=14)
like("smith-bench-press", "barbell-bench-press", dict(h=(-330, 500, 735)), dict(h=(-310, 500, 1085)), (bench(), barbell(600, 170), rails(500)))
add("dumbbell-fly", {**SUP, "h": (-690, 520, 660), "hp": (-.3, 0, -1), "ha": BACK}, dict(h=(-75, 530, 1085), hp=(-1, 0, -.2)), bench(), dumbbells(), yaw=30, pitch=18); PIVOTS["dumbbell-fly"] = {"h": (-167, 520, 540)}
add("dumbbell-pullover", {**SUP, "h": (-50, 500, 1080), "hp": (-1, .1, -.2), "ha": IN}, dict(h=(-50, 1075, 690), hp=(-1, .2, .4)), bench(), upright, yaw=70, pitch=12); PIVOTS["dumbbell-pullover"] = {"h": (-120, 560, 540)}
like("low-cable-fly", "cable-fly", dict(h=(-560, -90, 800)), dict(h=(-60, -580, 1330)), (handles(45), cable(-900, 0, 120, True)))
like("close-grip-pulldown", "lat-pulldown", dict(h=(-65, -160, 1590), ha=FWD, hp=(-.6, .1, -1)), dict(h=(-65, -235, 1090), hp=(-.4, .5, -1)), (seat(0, 470, None), handles(70), lambda c: [cyl(c.g["R"], c.g["L"], 12)], cable(0, -150, 2050), pads(("thigh", 330, 95))))
A = sit(lean=4); add("pullover-machine", {**A, "h": (-190, 40, 1580), "hp": (-.5, -1, .3), "ha": IN}, dict(h=(-190, -400, 700), hp=(-.6, .5, -.6)), seat(0, 470, 4), bar(240), arms(-330, 215, 960), yaw=60); PIVOTS["pullover-machine"] = {"h": (-167, 10, 964)}
A = sit(); add("seated-row-machine", {**A, "h": (-190, -640, 860), "hp": (-.4, .8, -.8), "ha": UP}, dict(h=(-215, -200, 830), hp=(-.4, 1, -.2)), seat(0, 470, None), fixed(box((0, -245, 880), (250, 60, 380))), handles(), arms(-250, -800, 1380), yaw=140, pitch=12)
like("one-arm-cable-row", "seated-cable-row", dict(h=(-110, -690, 690), hL=(150, -230, 440), hpL=(.6, 1, .2), haL=IN), dict(h=(-170, -120, 640), pitch=-2), (fixed(box((0, 0, 200), (330, 480, 60)), box((0, -860, 130), (420, 30, 260), 0, "dark"), cyl((0, 0, 0), (0, 0, 170), 40, "dark")), one(), cable(0, -1500, 640, sides="R"), tower(-1500, 640)), yaw=-115)
def lever(c): m = (c.g["R"] + c.g["L"]) / 2; p = np.array([0, 1150.0, 40]); d = unit(m - p); return [cyl(p, m + d * 330, 16), cyl(m + d * 200, m + d * 270, 165, "dark"), cyl(c.g["R"], c.g["L"], 13)]
add("t-bar-row", {**B, "h": (-95, -400, 470), "ha": FWD}, dict(h=(-95, -280, 740), hp=(-.4, 1, .6)), lever, handles(45), yaw=105)
add("incline-dumbbell-row", dict(hy=60, hz=640, pitch=52, neck=-18, f=(-190, 470, 110), fp=52, kp=(-.3, -.6, -1), h=(-215, -330, 420), hp=(-.4, 1, .3), ha=IN), dict(h=(-255, -110, 740), hp=(-.5, .9, .8)), fixed(box((0, -245, 690), (290, 60, 960), 52), cyl((0, -300, 0), (0, -300, 590), 30, "dark"), cyl((0, 60, 0), (0, 60, 440), 26, "dark")), dumbbells(), yaw=75)
A = sit(); add("back-extension-machine", {**A, "pitch": 30, "neck": -8, "h": (-265, -110, 470), "ha": FWD, "hp": (-.4, 1, .2)}, dict(pitch=-20, neck=2), seat(0, 470, None), handles(), lambda c: [cyl(c.point("chest", 0) * [0, 1, 1] - [190, 0, 0] + c.R["chest"] @ np.array([0, 165, 150]), c.point("chest", 0) * [0, 1, 1] + [190, 0, 0] + c.R["chest"] @ np.array([0, 165, 150]), 58, "pad")], yaw=75)
A = sit(lean=5); add("smith-shoulder-press", {**A, "h": (-310, -190, 1080), "hp": (-.6, -.2, -1), "ha": IN}, dict(h=(-300, -190, 1540), hp=(-1, -.3, -.4)), seat(0, 470, 5), barbell(600, 150), rails(-190), yaw=45)
like("arnold-press", "dumbbell-shoulder-press", dict(h=(-150, -290, 1080), ha=(-.6, .8, 0), hp=(-.2, -.4, -1)), dict(h=(-180, -30, 1580), ha=(.8, .6, 0), hp=(-1, -.2, -.4)))
add("front-raise", {**STAND, "h": (-205, -215, 760), "ha": IN}, dict(h=(-190, -735, 1330), hp=(-.6, .5, -.6), pitch=-3), dumbbells(), yaw=60); PIVOTS["front-raise"] = {"h": (-190, -90, 1335)}
A = sit(); add("lateral-raise-machine", {**A, "h": (-235, -330, 740), "hp": (-.15, .6, -1), "ha": UP}, dict(h=(-500, -330, 960), hp=(-1, .5, .1)), seat(0, 470, 0), handles(50), arms(-230, 215, 1180), yaw=20, pitch=14)
add("cable-rear-delt-fly", {**STAND, "f": (-130, -30, 58), "h": (40, -640, 1350), "hp": (-1, .1, -.2), "ha": UP}, dict(h=(-725, -190, 1350), hp=(-.4, .8, -.4)), handles(45), cable(900, -330, 1450, True), yaw=25, pitch=14); PIVOTS["cable-rear-delt-fly"] = {"h": (-167, -100, 1330)}
like("barbell-shrug", "shrug", dict(h=(-240, -185, 748), ha=IN), dict(h=(-240, -185, 830)), (barbell(),), yaw=35)
add("upright-row", {**STAND, "h": (-150, -190, 748), "ha": IN}, dict(h=(-150, -250, 1230), hp=(-1, .15, .55)), barbell(520, 120), yaw=35)
add("cable-external-rotation", {**STAND, "h": (-10, -330, 1045), "hp": (-.1, 1, -.6), "ha": UP, "hL": (270, -60, 860), "hpL": (1, .6, 0), "haL": FWD}, dict(h=(-500, -180, 1045)), one(), cable(560, -260, 1045, sides="R"), tower(-260, 1045, 560), yaw=15, pitch=14); PIVOTS["cable-external-rotation"] = {"h": (-215, -75, 1045)}
like("preacher-curl", "machine-biceps-curl", gear=ALL["machine-biceps-curl"]["gear"][:2] + (barbell(330, 105),))
like("reverse-curl", "barbell-curl", dict(ha=IN))
add("incline-dumbbell-curl", {**sit(lean=40), "h": (-270, 340, 330), "ha": OUT, "hp": (-.1, 1, -.1)}, dict(h=(-235, 60, 860), hp=(-.1, .75, -1)), seat(0, 470, 40), dumbbells(), yaw=65); PIVOTS["incline-dumbbell-curl"] = {"h": (-240, 320, 610)}
add("concentration-curl", {**sit(feet=-400, wide=-270, kp=(-.6, -1, .6)), "pitch": 44, "neck": 6, "h": (-110, -420, 330), "ha": OUT, "hp": (-.2, .8, -.6), "hL": (220, -330, 560), "hpL": (1, .4, .2), "haL": IN}, dict(h=(-130, -545, 800), hp=(-.2, .5, -1)), seat(0, 470, None), dumbbells("R"), yaw=35); PIVOTS["concentration-curl"] = {"h": (-160, -360, 600)}
like("rope-hammer-curl", "hammer-curl", dict(h=(-100, -190, 750)), dict(h=(-100, -330, 1270)), (lambda c: [cyl(c.g[s] + [0, 0, 60], (c.g["R"] + c.g["L"]) / 2 + [0, -40, -80], 11, "dark") for s in "RL"], cable(0, -620, 90), tower(-620, 90)))
like("machine-triceps-extension", "machine-biceps-curl", dict(h=(-190, -330, 1040), ha=IN, hp=(-.1, -.4, -1)), dict(h=(-190, -555, 640), hp=(-.1, -.3, -1)))
like("dumbbell-triceps-extension", "overhead-triceps-extension")
add("triceps-kickback", {**B, "h": (-210, -110, 730), "ha": FWD, "hp": (-.15, 1, .7)}, dict(h=(-215, 290, 1010), ha=IN), dumbbells(), yaw=75); PIVOTS["triceps-kickback"] = {"h": (-210, -80, 975)}
like("close-grip-bench-press", "barbell-bench-press", dict(h=(-185, 460, 735), hp=(-.35, -.7, -.7)), dict(h=(-185, 535, 1085)))
add("bench-dip", dict(hy=-90, hz=520, pitch=-4, f=(-110, -700, 75), fp=-22, kp=(-.1, -.3, 1), h=(-230, 85, 480), ha=IN, hp=(-.2, 1, .2)), dict(hz=300, hy=-100, pitch=4), bench2 := fixed(box((0, 215, 430), (1000, 300, 64)), *[cyl((x, 215, 0), (x, 215, 400), 24, "dark") for x in (-380, 380)]), yaw=65)
add("front-squat", {**Q, "h": (-215, -225, 1385), "hp": (-.25, -1, -.5), "pitch": 2}, dict(hy=170, hz=410, pitch=20, neck=-10, h=(-215, -215, 950)), lambda c: barbell()(c.moved("chest", (0, -178, 1372))), yaw=60)
add("smith-squat", {**Q, "f": (-150, -190, 58), "h": (-390, 30, 1400), "pitch": 6}, dict(hy=130, hz=430, pitch=22, neck=-8, h=(-390, 10, 995)), lambda c: barbell(600, 190)([m := c.moved("chest", (0, 48, 1385)), m.g.update({s: m.g[s] * [1, 0, 1] + [0, 45, 0] for s in "RL"})][0]), rails(45), yaw=60)
A = sit(lean=18); add("horizontal-leg-press", {**A, "f": (-130, -430, 560), "fp": -78, "kp": (-.2, -.6, 1), "h": (-265, -30, 430), "ha": FWD, "hp": (-.3, 1, .2)}, dict(f=(-130, -770, 560)), seat(0, 470, 18), handles(50), lambda c: [box(np.array([0, c.p["f"][1] - 85, c.p["f"][2] + 60]), (520, 40, 460), -10, "dark")], fixed(cyl((0, -120, 60), (0, -1000, 60), 30, "dark")), yaw=70)
add("lying-leg-curl", dict(hy=60, hz=520, pitch=90, neck=-12, f=(-90, 850, 500), fp=70, kp=(-.05, 0, -1), h=(-230, -560, 330), ha=UP, hp=(-1, .3, -.2)), dict(f=(-90, 420, 890), fp=70), bench(450, -620, 460, 330), handles(50), pads(("shin", 300, -80)), yaw=75, pitch=12); PIVOTS["lying-leg-curl"] = {"f": (-90, 450, 505)}
like("dumbbell-romanian-deadlift", "romanian-deadlift", dict(h=(-215, -165, 750)), dict(h=(-215, -290, 440)), (dumbbells(),), yaw=75)
add("sumo-deadlift", {**DL, "f": (-360, -66, 58), "kp": (-1, -.7, 0), "out": 38, "hy": 150, "hz": 500, "pitch": 54, "neck": -24, "h": (-150, -165, 235)}, dict(hy=-82, hz=765, pitch=0, neck=0, h=(-150, -165, 690)), barbell(plate=225), yaw=40)
like("hip-thrust-machine", "hip-thrust", gear=(fixed(box((0, 460, 395), (640, 300, 70)), cyl((0, 460, 0), (0, 460, 360), 40, "dark"), box((0, 0, 14), (640, 1300, 28), m="dark")), lambda c: [cyl(c.moved("pelvis", (0, -185, 850)).g[s] * [k, 1, 1], c.moved("pelvis", (0, -185, 850)).g[s] * [0, 1, 1], 62, "pad") for s, k in (("R", 1.2), ("L", 1.2))]))
add("glute-kickback-machine", {**STAND, "hy": 0, "hz": 800, "pitch": 34, "neck": -14, "f": (-100, -210, 330), "fL": (95, 0, 58), "fp": 20, "fpL": 0, "h": (-200, -560, 1120), "hp": (-.6, .5, -1), "ha": UP}, dict(f=(-105, 560, 330), fp=62, fpL=0), handles(), fixed(box((0, -345, 1010), (320, 60, 380), 34), cyl((0, -420, 0), (0, -420, 900), 34, "dark"), cyl((-200, -560, 1000), (200, -560, 1000), 20, "dark")), lambda c: [box(np.array([-100, c.p["f"][1], c.p["f"][2]]) + rot((1, 0, 0), c.p["fp"]) @ np.array([0, -50, -85]), (170, 300, 36), c.p["fp"], "dark")], yaw=65)
def cuff(c): p = c.point("shin", 330); return [cyl(p - [60, 0, 0], p + [60, 0, 0], 52, "dark"), cyl(p, (0, -760, 90), 5)]
add("cable-glute-kickback", {**STAND, "pitch": 14, "neck": -6, "f": (-100, -190, 80), "fL": (95, -40, 58), "h": (-140, -560, 1120), "hp": (-.5, .6, -1), "ha": UP}, dict(f=(-105, 430, 230), fp=28, fpL=0), cuff, tower(-760, 1150), fixed(cyl((-200, -575, 1040), (-200, -575, 1200), 16), cyl((-200, -760, 1120), (200, -760, 1120), 16)), handles(50), yaw=65)
like("bulgarian-split-squat", "walking-lunge", dict(fL=(90, 510, 500), fpL=80, kpL=(0, -1, -.6), hz=770, hy=0), dict(hz=500, hy=20, fL=(90, 510, 500), fpL=80, kpL=(0, -1, -.9), h=(-240, 0, 410)), (dumbbells(), fixed(box((0, 610, 400), (700, 300, 64)), cyl((-250, 610, 0), (-250, 610, 370), 22, "dark"), cyl((250, 610, 0), (250, 610, 370), 22, "dark"))))
add("step-up", {**LU, "hy": 60, "hz": 800, "pitch": 14, "neck": -6, "f": (-95, -330, 408), "fL": (95, 60, 58), "h": (-240, -60, 730)}, dict(hy=-340, hz=1170, pitch=0, neck=0, fL=(95, -330, 408), h=(-240, -370, 1080)), dumbbells(), fixed(box((0, -360, 175), (620, 420, 350), 0, "dark")), yaw=70)
def bell(c): m = (c.g["R"] + c.g["L"]) / 2; s = (c.P["upperArmR"] + c.P["upperArmL"]) / 2; d = unit(m - s); return [cyl(c.g["R"], c.g["L"], 16), cyl(m + d * 15, m + d * 60, 45), cyl(m + d * 55, m + d * 205, 92, "dark")]
add("kettlebell-swing", dict(f=(-190, -66, 58), kp=(-.4, -1, 0), out=18, ha=IN, hy=130, hz=745, pitch=62, neck=-24, h=(-45, 60, 560), hp=(-1, .4, 0)), dict(hy=-82, hz=815, pitch=-3, neck=0, h=(-45, -640, 1230), hp=(-1, .2, -.3)), bell, yaw=75)
like("leg-press-calf-raise", "leg-press", dict(f=(-100, -560, 945), fp=-64), dict(f=(-100, -596, 985), fp=-18))
A = sit(lean=2); add("ab-crunch-machine", {**A, "h": (-190, -130, 1230), "hp": (-.8, -.6, -.6), "ha": UP}, dict(lum=20, chest=30, neck=14, h=(-190, -500, 1010), hp=(-.8, .2, -1)), seat(0, 470, 2), handles(), arms(-330, 215, 1350), yaw=65)
add("captains-chair-leg-raise", {**HANG, "hz": 960, "f": (-75, -40, 200), "fp": 25, "h": (-265, -350, 1170), "hp": (-.15, 1, -.5), "ha": UP}, dict(pitch=-8, lum=8, f=(-80, -420, 700), kp=(-.1, -.7, 1)), fixed(box((0, 105, 1290), (300, 60, 720)), box((-265, -190, 1105), (100, 400, 60)), box((265, -190, 1105), (100, 400, 60)), cyl((-265, 105, 0), (-265, 105, 1105), 28, "dark"), cyl((265, 105, 0), (265, 105, 1105), 28, "dark"), cyl((-265, 105, 1105), (265, 105, 1105), 24, "dark")), handles(), yaw=60)
add("lying-leg-raise", {**FL, "f": (-60, -880, 130), "kp": (-.05, -.1, 1), "fp": 45, "h": (-240, -40, 45), "ha": FWD, "hp": (-1, .4, .2)}, dict(f=(-60, -90, 920), fp=-50, kp=(-.05, 1, .2)), fixed(box((0, -50, -8), (640, 1900, 16))), yaw=75, pitch=12); PIVOTS["lying-leg-raise"] = {"f": (-60, 0, 125)}
def wheel(c): m = (c.g["R"] + c.g["L"]) / 2; return [cyl(m - [32, 0, 0], m + [32, 0, 0], 92, "dark"), cyl(m - [190, 0, 0], m + [190, 0, 0], 14)]
add("ab-wheel", {**K, "pitch": 66, "neck": -16, "h": (-125, -420, 92), "ha": IN, "hp": (-.8, .6, .2), "hy": 60}, dict(hy=-120, hz=330, pitch=82, neck=-20, h=(-125, -1080, 92)), wheel, fixed(box((0, 200, -8), (560, 1000, 16))), yaw=75, pitch=10)
def swung(x, y, z, deg): r = rot((0, 0, 1), deg) @ np.array([x, y + 60.0, 0]); return (r[0], r[1] - 60, z)
A = sit(); add("rotary-torso-machine", {**A, "twist": 38, "h": swung(-230, -360, 950, 38), "hL": swung(230, -360, 950, 38), "hp": (-.8, .3, -.8), "ha": UP, "haL": UP}, dict(twist=-38, h=swung(-230, -360, 950, -38), hL=swung(230, -360, 950, -38)), seat(0, 470, None), handles(), lambda c: [cyl(c.g["R"], c.g["L"], 16, "dark")], fixed(cyl((0, 190, 0), (0, 190, 1250), 30, "dark")), yaw=25, pitch=18)
PIVOTS["rotary-torso-machine"] = {"h": (0, -60, 950), "hL": (0, -60, 950)}
add("cable-woodchop", {**STAND, "f": (-190, -66, 58), "twist": -34, "h": (-370, -430, 1500), "hL": (-330, -470, 1500), "hp": (-1, .2, -.4), "hpL": (.3, -.4, -1), "ha": UP, "haL": UP}, dict(twist=34, h=(330, -430, 850), hL=(370, -390, 850), hp=(-.3, -.4, -1), hpL=(1, .4, -.4), pitch=10), lambda c: [cyl((c.g["R"] + c.g["L"]) / 2 - [0, 0, 80], (c.g["R"] + c.g["L"]) / 2 + [0, 0, 80], 17, "dark")], cable(-900, -330, 1850), tower(-330, 1850, -900), yaw=10, pitch=12)
PIVOTS["cable-woodchop"] = {"h": (-60, -80, 1250), "hL": (60, -80, 1250)}

# --- cardio
STEP = lambda *names: lambda c: [box(np.array(c.p[k], float) + [0, -60, -75], (150, 340, 36), 0, "dark") for k in names]
def poles(c): return [cyl(c.g[s] + [0, 0, 60], (k * 250, -330, 250), 17, "dark") for s, k in (("R", -1), ("L", 1))]
add("elliptical", dict(hy=-60, hz=930, f=(-110, -330, 190), fL=(110, 190, 230), fpL=16, kp=(-.1, -1, 0), h=(-250, -260, 1190), hL=(250, -540, 1190), ha=UP, hp=(-.4, 1, -.6)), dict(f=(-110, 190, 230), fp=16, fL=(110, -330, 190), fpL=0, h=(-250, -540, 1190), hL=(250, -260, 1190)), STEP("f", "fL"), poles, fixed(cyl((0, -760, 0), (0, -760, 1350), 34, "dark"), box((0, -760, 1380), (300, 60, 200), -20, "dark"), box((0, -100, 20), (560, 1500, 40), m="dark")), yaw=65)
add("rowing-ergometer", dict(hy=-300, hz=330, pitch=24, neck=-10, f=(-100, -790, 200), fp=-30, kp=(-.15, -.4, 1), h=(-95, -900, 640), ha=IN, hp=(-.4, 1, -.4)), dict(hy=60, pitch=-20, neck=4, h=(-110, -230, 660), hp=(-.5, 1, -.2)), lambda c: [box((0, c.p["hy"], c.p["hz"] - 125), (300, 260, 50))], fixed(cyl((0, -1000, 190), (0, 520, 190), 34, "dark"), cyl((0, 480, 0), (0, 480, 190), 30, "dark"), cyl((-60, -1230, 400), (60, -1230, 400), 270, "dark"), box((0, -850, 180), (380, 40, 260), -30, "dark")), bar(230), cable(0, -1230, 560), yaw=75)
add("stair-climber", dict(hy=-40, hz=960, pitch=8, neck=-4, f=(-105, -230, 420), fL=(105, -110, 150), kp=(-.1, -1, .1), h=(-300, -330, 1060), ha=FWD, hp=(-.5, 1, .2)), dict(f=(-105, -110, 150), fL=(105, -230, 420)), STEP("f", "fL"), fixed(*[cyl((x, -640, 1060), (x, 60, 1060), 18) for x in (-300, 300)], *[cyl((x, -640, 0), (x, -640, 1400), 26, "dark") for x in (-300, 300)], box((0, -640, 1400), (660, 60, 220), -20, "dark"), box((0, -300, 20), (700, 900, 40), m="dark")), yaw=60)
add("ski-ergometer", dict(STAND, f=(-130, -30, 58), h=(-140, -400, 1800), hp=(-1, 0, -.7), ha=IN, neck=-6), dict(hy=70, hz=760, pitch=50, neck=-16, h=(-215, -130, 640), hp=(-.5, 1, .3)), handles(), cable(-90, -720, 2050, True), fixed(cyl((0, -760, 0), (0, -760, 2050), 45, "dark"), cyl((-120, -740, 2050), (120, -740, 2050), 45, "dark"), box((0, -640, 15), (560, 700, 30), m="dark"), cyl((-60, -760, 500), (60, -760, 500), 230, "dark")), yaw=115); PIVOTS["ski-ergometer"] = {"h": (-167, -60, 1250)}

# --- evaluation
from rig import J
import solver
class Context:
    def __init__(self, R, P, g, p): self.R, self.P, self.g, self.p = R, P, g, p
    def axis(self, s):
        """The direction the thumb of a closed hand points to."""
        return unit(self.R["hand" + s] @ np.array([-1.0 if s == "R" else 1.0, 0, 0]))
    def point(self, bone, along, front=0):
        """A place on the right limb: millimetres along it and in front of it."""
        a, b = {"shin": ("knee", "ankle"), "thigh": ("hip", "knee"), "chest": ("chest", "chest"), "clavicle": ("clavicle", "shoulder")}[bone]
        d = unit(J[b] - J[a]) if a != b else np.zeros(3); n = bone if bone == "chest" else bone + "R"
        return self.P[n] + self.R[n] @ (d * along + np.array([0, -1.0, 0]) * front)
    def moved(self, bone, rest):
        """A barbell lying on the body instead of in the hands."""
        q = self.P[bone] + self.R[bone] @ (np.array(rest, float) - J[bone]); out = Context(self.R, self.P, {"R": q - [200, 0, 0], "L": q + [200, 0, 0]}, self.p); return out

def evaluate(i, t):
    m = ALL[i]; p = solver.blend(m["a"], m["b"], t, PIVOTS.get(i, {})); R, P, g = solver.solve(p); c = Context(R, P, g, p); c.t = t
    return R, P, [x for f in m["gear"] for x in f(c)], c
