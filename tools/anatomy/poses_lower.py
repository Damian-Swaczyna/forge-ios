"""Legs, core and cardio."""
from motions import *
from gear import *
import machines as M
import machines_lower as L
FREE = dict(loose=8)
THIGH, SHIN = 426.3, 344.1
def leg(p, up, bend0, bend1, x=-95):
    """A knee that stays in place: the thigh `up` degrees above the front, the shin from bend0 to bend1 degrees in front of the vertical."""
    k = V(x, p["hy"] - THIGH * np.cos(np.radians(up)), p["hz"] + THIGH * np.sin(np.radians(up))); b = np.radians(bend0)
    return {**p, "f": k + SHIN * V(0, -np.sin(b), -np.cos(b)), "fp": -bend0, "kp": (0, -1, .8)}, Hinge((0, k[1], k[2]), X, -(bend1 - bend0))

# --- squats and presses
Q = dict(f=(-150, -66, 71), out=18, kp=(-.35, -1, 0), ha=IN, hp=(-.4, .5, -1))
add("back-squat", {**Q, "hz": 826, "pitch": 5}, dict(hz=440, pitch=40, neck=-24), barbell(on_body("chest", (0, 52, 1385))), yaw=60, down=True, then=[hands("chest", (-390, 52, 1385), y=-118)])
add("front-squat", {**Q, "hz": 826, "pitch": 1, "curl": .45}, dict(hz=430, pitch=20, neck=-12), barbell(on_body("chest", (0, -176, 1368))), yaw=60, down=True, then=[hands("chest", (105, -205, 1412), ha=(-.6, .8, 0), hp=(-.45, -1, .1), y=-118, left=(-105, -200, 1392))])
add("smith-squat", {**Q, "f": (-150, -230, 71), "hz": 800, "pitch": 3}, dict(hz=440, pitch=18, neck=-10), smith(-60), yaw=60, down=True, then=[hands("chest", (-390, 52, 1385), y=-60)])
crate = lambda c: ((c.g["R"] + c.g["L"]) / 2 - [0, 0, 12], np.stack([Z, X, Y], 1))
add("goblet-squat", {**Q, "hz": 826, "hp": (-.5, -.1, -1), "ha": UP, "pitch": 2}, dict(hy=150, hz=420, pitch=24, neck=-14), one_dumbbell(crate, 74), yaw=50, down=True, then=[hands("chest", (-34, -318, 1215))])
S45 = Slide((0, -222, 222)); LP = dict(hy=0, hz=430, pitch=-50, neck=16, f=(-150, -312, 738), fp=-135, kp=(-.45, .7, 1), ha=(0, -.77, .64), h=(-290, 90, 400), hp=(-.5, 1, -.2), out=-8)
add("leg-press", LP, dict(), L.sled_press(S45, LP["f"]), drive=[(S45, "f")], yaw=68)
def straight(ball, fp, hip, reach):
    """How far the sled stands from `ball` so that the leg is `reach` long."""
    n = V(0, -1, 1) / 2 ** .5; o = on_toes(ball + rot(X, -135) @ Z * 21, fp) - hip; b = o @ n; return -b + np.sqrt(b * b - o @ o + reach * reach)
ball = V(-100, -536, 862); _s = [straight(ball, fp, V(-88, 0, 430), 752) for fp in (-152, -112)]; ball = ball + V(0, -1, 1) / 2 ** .5 * _s[0]; SB = Slide(V(0, -1, 1) / 2 ** .5 * (_s[1] - _s[0]))
add("leg-press-calf-raise", {**LP, "out": 0, "fp": -152, "f": (-100, -500, 920)}, dict(fp=-112), L.sled_press(SB, ball, low=True), yaw=68, then=[toes(lambda t: ball + SB.way * t, flat=-135)])
HK = Slide((0, -190, -329)); HS = dict(hy=-40, hz=835, pitch=-30, neck=12, f=(-160, -430, 190), fp=-30, kp=(-.3, -1, .4), out=12, h=(-285, 70, 1330), ha=(0, .5, .866), hp=(-.7, .2, -1))
add("hack-squat", HS, dict(), L.hack(HK, HS), drive=[(HK, "h")], yaw=65, down=True, then=[lambda p, t: p.update(hy=-40 - 190 * t, hz=835 - 329 * t)])
HP = Slide((0, -315, 0)); A = sit(lean=18); A = {**A, "f": (-130, -430, 560), "fp": -90, "kp": (-.2, -.3, 1), "h": (-262, -40, 420), "ha": FWD, "hp": (-.3, 1, .2), "out": 0}
add("horizontal-leg-press", A, dict(), L.horizontal_press(HP, A["f"]), drive=[(HP, "f")], yaw=68)

# --- knees
X0 = dict(hy=0, hz=560, pitch=-12, h=(-262, -40, 505), ha=FWD, hp=(-.3, 1, .2), out=4)
A, H = leg(X0, 2, -10, 84); add("leg-extension", A, dict(), L.knee_machine("leg-extension", H, 1), drive=[(H, "f fp")], yaw=70)
A, H = leg(X0, 2, 82, -22); add("leg-curl", A, dict(), L.knee_machine("leg-curl", H, -1), drive=[(H, "f fp")], yaw=70)
k0 = V(-95, 60 + THIGH, 533); H = Hinge((0, k0[1], k0[2]), X, 112); d0 = rot(X, -3) @ V(0, SHIN, 0)
add("lying-leg-curl", dict(hy=60, hz=533, pitch=90, neck=-16, f=k0 + d0, fp=78, kp=(0, 0, -1), h=(-235, -520, 300), ha=FWD, hp=(-1, .3, -.2), out=0), dict(), L.lying_curl(H), drive=[(H, "f fp")], yaw=75, pitch=12)

# --- hips
DL = dict(f=(-125, -66, 71), kp=(-.3, -1, 0), ha=IN, hp=(-.3, 1, 0))
add("romanian-deadlift", {**DL, "hang": 566, "h": (-240, -192, 768)}, dict(hy=130, hz=796, pitch=72, neck=-26, h=(-240, -215, 440)), barbell(), yaw=105, down=True, mid=dict(hy=40, hz=832, pitch=34, neck=-12, h=(-240, -212, 620)))
like("dumbbell-romanian-deadlift", "romanian-deadlift", dict(h=(-200, -205, 768), **FREE), dict(h=(-200, -225, 440)), (dumbbells(),), yaw=75, mid=dict(hy=40, hz=832, pitch=34, neck=-12, h=(-200, -228, 620)))
add("sumo-deadlift", {**DL, "f": (-360, -66, 71), "kp": (-1, -.7, 0), "out": 38, "hang": 575, "hy": 130, "hz": 505, "pitch": 50, "neck": -24, "h": (-150, -180, 228)}, dict(hy=-82, hz=778, pitch=0, neck=0, h=(-170, -190, 690)), barbell(full=True), yaw=40)
EDGE = V(0, 300, 430); BACK_AT = (0, 34, 1235)
HT = dict(f=(-150, -470, 71), kp=(-.25, -.6, 1), ha=IN, hp=(-1, .3, 0), neck=34, pitch=-50)
add("hip-thrust", HT, dict(pitch=-90), M.cross_bench(430, 430), barbell(on_body("pelvis", (0, -232, 850))), lambda k: k.roller(k.part("barbell"), (-210, 0, 0), (210, 0, 0), 40), yaw=65, then=[pinned("chest", BACK_AT, EDGE), hands("pelvis", (-340, -232, 850))])
H = Hinge(EDGE, X, -40); add("hip-thrust-machine", {**HT, "h": (-330, -150, 330)}, dict(pitch=-90), L.thrust(H), yaw=65, then=[pinned("chest", BACK_AT, EDGE), hands("pelvis", (-318, -235, 850))])
LU = dict(ha=FWD, hp=(-.2, 1, 0), out=4, hang=560, loose=8)
add("walking-lunge", {**LU, "hy": -60, "hz": 742, "f": (-90, -400, 71), "fL": (90, 300, 180), "fpL": 40, "kpL": (0, -1, -.3), "h": (-245, -60, 690)}, dict(hz=480, hy=-50, fpL=60, kpL=(0, -1, -.9), h=(-245, -50, 410)), dumbbells(), yaw=65, down=True, then=[toes((90, 320, 0), "L")])
add("bulgarian-split-squat", {**LU, "hy": 0, "hz": 790, "pitch": 8, "neck": -6, "f": (-90, -240, 71), "fL": (90, 590, 512), "fpL": 130, "kpL": (0, -1, -1), "h": (-245, -10, 720)}, dict(hz=500, hy=20, pitch=16, neck=-10, h=(-245, -20, 410)), dumbbells(), M.cross_bench(690, 415), yaw=65, down=True)
add("step-up", {**LU, "hy": -60, "hz": 800, "pitch": 18, "neck": -8, "f": (-95, -330, 430), "fL": (95, 60, 121), "fpL": 20, "kpL": (.1, -1, 0), "h": (-245, -130, 730)}, dict(hy=-346, hz=1200, pitch=0, neck=0, fL=(95, -330, 430), fpL=0, h=(-245, -370, 1080)), dumbbells(), L.plyo_box(), yaw=70, mid=dict(hy=-235, hz=985, pitch=16, fL=(95, 60, 440), fpL=45, neck=-8, h=(-245, -250, 900)))
add("kettlebell-swing", dict(f=(-190, -66, 71), kp=(-.4, -1, 0), out=18, ha=IN, hang=585, hy=150, hz=735, pitch=64, neck=-26, h=(-46, 130, 560), hp=(-1, .4, 0), loose=25), dict(hy=-82, hz=828, pitch=-3, neck=0, h=(-46, -640, 1240), hp=(-1, .2, -.3)), L.kettlebell(), yaw=75, then=[L.swing])
TG = dict(sit(lean=10, z=500), h=(-262, -40, 430), ha=FWD, hp=(-.3, 1, .2))
def spread(a0, a1):
    d = lambda a: rot(Z, -a); foot = V(0, -THIGH, 0) + SHIN * V(0, -np.sin(.25), -np.cos(.25)); hip = V(-88, 0, 500)
    return {**TG, "f": hip + d(a0) @ foot, "kp": d(a0) @ V(0, -1, .8), "out": a0 + 2}, dict(out=a1 + 2), Hinge((-88, 0, 500), Z, -(a1 - a0))
A, B_, H = spread(48, 6); add("hip-adduction", A, B_, L.thighs(H, A, 1), drive=[(H, "f kp")], yaw=14, pitch=20)
A, B_, H = spread(6, 46); add("hip-abduction", A, B_, L.thighs(H, A, -1), drive=[(H, "f kp")], yaw=14, pitch=20)
KP = V(0, 20, 860); H = Hinge(KP, X, 58, 0); f0 = V(-100, -150, 262)
add("glute-kickback-machine", dict(hy=0, hz=826, pitch=36, neck=-16, f=f0, fL=(95, 0, 71), fp=8, fpL=0, kp=(-.1, -1, -.1), h=(-200, -520, 1130), hp=(-.6, .5, -1), ha=UP, out=2), dict(), L.kickback(H, f0), drive=[(H, "f fp")], yaw=-60)
CP = V(0, -760, 130); add("cable-glute-kickback", dict(hy=-40, hz=826, pitch=16, neck=-8, f=(-100, -210, 130), fL=(95, -40, 91), fp=0, fpL=0, kp=(-.1, -1, 0), h=(-150, -560, 1120), hp=(-.5, .6, -1), ha=UP, out=2), dict(f=(-105, 520, 400), fp=48), L.cuff(CP), station(CP, lambda c: L.cuff_at(c, CP)), L.stand_bar(), yaw=-65, pivot={"f": (-88, -40, 826)})

# --- calves
bl = V(-90, -170, 95); CR = dict(hp=(-.6, .2, -1), ha=IN, out=2, kp=(-.12, -1, 0))
def rise(p, t): p["hz"] = p["f"][2] + 765
add("standing-calf-raise", {**CR, "fp": -16}, dict(fp=36), L.calf_yoke(bl), yaw=115, then=[toes(bl), rise, hands("chest", (-250, -235, 1330))])
sb = V(-90, -500, 95); add("seated-calf-raise", {**sit(z=470, wide=-90), "fp": -16, "ha": IN, "hp": (-.5, .7, -.2), "h": (-120, -470, 740), "out": 2}, dict(fp=30), L.seated_calf(sb), yaw=70, then=[toes(sb), L.on_lever])
add("tibialis-raise", {**STAND, "hy": 20, "hz": 815, "pitch": -5, "f": (-95, -190, 71), "h": (-235, 30, 745), "loose": 90}, dict(fp=-30), L.wall(), yaw=70, then=[toes((-95, -145, 0), part=HEEL)])

# --- core
FL = dict(hy=0, hz=126, pitch=-90, f=(-110, -480, 71), kp=(-.15, -.3, 1))
EARS = hands("head", (-112, -20, 1545), ha=(.1, -.2, -1), hp=(-1, -.35, .1))
add("crunch", {**FL, "curl": .25, "neck": 6}, dict(lum=16, chest=34, neck=18), mat(-800, 950), yaw=75, pitch=12, then=[EARS])
KN = dict(f=(-100, 390, 60), fp=166, kp=(-.1, -1, -.5)); CC = V(0, -520, 1900)
add("cable-crunch", {**KN, "hy": 90, "hz": 500, "pitch": 14}, dict(hy=130, hz=490, pitch=30, lum=34, chest=34, neck=10), mat(-250, 620), rope_ends, lambda k: k.cable(lambda c: [(rope(c, CC, 230), c.g[s] + c.axis(s) * -45) for s in "RL"]), station(CC, lambda c: rope(c, CC, 230)), yaw=70, then=[hands("head", (-120, -185, 1470), ha=(.1, 1, .1), hp=(-.7, -.6, -1))])
add("hanging-leg-raise", {**HANG, "hz": 1035, "f": (-70, -60, 272), "fp": 30, "h": (-270, -82, 2140), "hp": (-1, -.1, -.3), "ha": IN}, dict(pitch=-16, lum=8, f=(-70, -800, 1120), fp=-40, kp=(-.1, -.4, 1)), frame_bars(), yaw=65, pivot={"f": (-70, -82, 1035)})
RT = dict(hy=0, hz=126, pitch=-38, lum=6, chest=6, f=(-100, -560, 150), kp=(-.1, -.3, 1), ha=IN, hp=(-1, .3, -.4), fp=-25)
add("russian-twist", {**RT, "twist": 36}, dict(twist=-36), mat(-850, 800), one_dumbbell(lambda c: (V(0, 0, -12) + (c.g["R"] + c.g["L"]) / 2, frame(c.axis("R"), X)), 74), yaw=35, pitch=16, then=[L.both_hands(V(0, -430, 1075), 34, 1.35)])
add("plank", dict(pitch=83, hy=-60, hz=318, neck=-18, f=(-80, 690, 184), fp=62, kp=(-.1, 0, -1), h=(-150, -760, 52), hp=(-.2, .5, -1), ha=UP), dict(hz=328), mat(w=700), yaw=75, hold=True, then=[toes((-80, 702, 0))])
add("side-plank", dict(roll=-70, hy=0, hz=335, hx=0, f=(715, 0, 86), fL=(715, 0, 166), align=1, kp=(0, -1, 0), h=(-440, -250, 52), hp=(0, .3, -1), ha=UP, hL=(-20, -60, 500), hpL=(-.2, .2, 1), haL=FWD, curlL=.2), dict(hz=350), lambda k: k.part("mat").box("rubber", (80, 0, -8), (1900, 760, 16), 6), yaw=20, hold=True)
A = sit(lean=2); H = Hinge((0, 8, 660), X, 52); h0 = V(-225, -205, 1085)
add("ab-crunch-machine", {**A, "h": h0, "hp": (-.5, .1, -1), "ha": IN}, dict(lum=20, chest=32, neck=8), L.crunch(H, h0), drive=[(H, "h hp ha")], yaw=65)
add("captains-chair-leg-raise", {**HANG, "hz": 975, "hy": -60, "f": (-75, -60, 212), "fp": 30, "h": (-272, -350, 1195), "hp": (-.15, 1, -.5), "ha": UP}, dict(pitch=-10, lum=8, f=(-80, -440, 800), fp=5, kp=(-.1, -.7, 1)), L.captain(), yaw=60, pivot={"f": (-80, -60, 975)})
add("lying-leg-raise", {**FL, "f": (-60, -762, 120), "kp": (-.05, -.1, 1), "fp": -60, "h": (-240, 40, 42), "ha": IN, "hp": (-1, .4, .2), "curl": .15}, dict(f=(-60, -70, 880), fp=-150, kp=(-.05, 1, .2)), mat(-950, 950), yaw=75, pitch=12, pivot={"f": (-60, 0, 126)})
def knees(p, t): a = np.radians(8 + 42 * t); p["hy"], p["hz"] = 52 - THIGH * np.sin(a), 78 + THIGH * np.cos(a)
add("ab-wheel", {**KN, "pitch": 72, "neck": -16, "h": (-128, -500, 92), "ha": IN, "hp": (-.8, .6, .2)}, dict(pitch=77, neck=-20, h=(-128, -1030, 92)), L.wheel(), mat(-1250, 620), yaw=75, pitch=10, then=[knees])
add("rotary-torso-machine", {**sit(), "twist": 36}, dict(twist=-36), L.rotary(), yaw=25, pitch=18, then=[hands("chest", (-235, -345, 1290), ha=UP, hp=(-.8, .3, -.8))])
WC = V(-900, -330, 1850)
add("cable-woodchop", {**STAND, "f": (-190, -66, 71), "hz": 826, "twist": -34, "h": (-290, -390, 1440), "hL": (-272, -422, 1350), "hp": (-1, .2, -.4), "hpL": (.3, -.4, -1), "ha": UP, "haL": UP, "loose": 25}, dict(twist=34, h=(255, -390, 930), hL=(273, -350, 840), hp=(-.3, -.4, -1), hpL=(1, .4, -.4), pitch=12, hz=800), L.chop_handle(), station(WC, lambda c: L.chop_end(c, WC), -90), yaw=10, pitch=12, pivot={"h": (-60, -80, 1250), "hL": (60, -80, 1250)})

# --- cardio
add("elliptical", dict(hy=-90, hz=930, f=(-110, -330, 300), fL=(110, 190, 300), kp=(-.1, -1, 0), h=(-250, -260, 1190), hL=(250, -540, 1190), ha=UP, hp=(-.4, 1, -.6)), dict(), L.elliptical(), yaw=65, then=[L.stride])
add("rowing-ergometer", dict(hy=-300, hz=345, pitch=24, neck=-10, f=(-100, -790, 215), fp=-45, kp=(-.15, -.4, 1), h=(-105, -900, 640), ha=IN, hp=(-.4, 1, -.4), out=2), dict(hy=-85, pitch=-20, neck=4, h=(-115, -350, 660), hp=(-.5, 1, -.2)), L.rower(), yaw=75)
add("stair-climber", dict(hy=-40, hz=985, pitch=8, neck=-4, f=(-105, -190, 440), fL=(105, -190, 240), kp=(-.1, -1, .1), h=(-300, -270, 1084), ha=(0, -1, .25), hp=(-.5, 1, .2), out=2), dict(), L.stepper(), yaw=60, then=[L.steps])
SK = V(-120, -700, 2060); add("ski-ergometer", dict(STAND, hz=876, f=(-130, -30, 106), h=(-150, -400, 1800), hp=(-1, 0, -.7), ha=IN, neck=-6, loose=20), dict(hy=70, hz=807, pitch=50, neck=-16, h=(-215, -130, 655), hp=(-.5, 1, .3)), d_handles(), L.ski(SK), yaw=115, pivot={"h": (-167, -60, 1250)})
