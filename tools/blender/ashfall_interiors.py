import math
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())

D = math.radians
for n in ["Hub_Console", "Hub_Console_Screen", "Hub_Crate_01", "Hub_Crate_02", "Hub_Crate_03"]:
    remove(n)
for k in "ABC":
    for n in ["Console", "Console_Screen", "Desk", "Crate_01", "Crate_02", "Crate_03"]:
        remove(f"Building_{k}_{n}")

NPC = "NPC_Spawns"


def sub(frame, x, y, yaw):
    """Child frame at frame-local (x, y), rotated by yaw (keeps the floor height)."""
    return Frame(frame.at(x, y, 0), frame.yaw + yaw)


# ---------------------------------------------------------------- reusable props
def stool(name, coll, f, x, y):
    obj(name, [cylz(0, 0, 0, 0.03, 0.17, 10), cylz(0, 0, 0.03, 0.64, 0.035, 6)], "dark_metal", coll, f, (x, y, 0))
    obj(name + "_Seat", [cylz(0, 0, 0.64, 0.71, 0.18, 10)], "wood", coll, f, (x, y, 0))


def terminal(prefix, coll, f, x=0.0, y=0.0):
    """Small trainer terminal: pedestal + angled screen. Local +y faces the user."""
    obj(prefix + "_Terminal", [box(-0.22, 0.22, 0, 0.32, 0, 0.95), box(-0.26, 0.26, 0.0, 0.36, 0, 0.06)], "dark_metal", coll, f, (x, y, 0))
    scr = rotx(box(-0.2, 0.2, -0.02, 0.0, 0.0, 0.3), D(-35))
    obj(prefix + "_Terminal_Screen", [xform(scr, Matrix.Translation((0, 0.12, 0.97)))], "screen", coll, f, (x, y, 0))


def floor_marker(prefix, coll, f, x, y):
    obj(prefix + "_FloorMarker", [ring(0, 0, 0, 0.012, 0.48, 0.58, 28)], "cyan", coll, f, (x, y, 0))
    obj(prefix + "_FloorMarker_Inner", [ring(0, 0, 0, 0.008, 0.0, 0.40, 20)], "hazard", coll, f, (x, y, 0))


def crate(name, coll, f, x, y, z, s, tone="olive", yaw=0.0):
    obj(name, [cbox(0, 0, s[2] / 2, *s)], tone, coll, f, (x, y, z), yaw)


# ================================================================ CONCOURSE (hub)
HC = "Concourse"
collection(HC, bpy.data.collections["Hub"])
HUB = Frame((0, 0, 0.1), 0)
APO = 3.69                               # inner apothem of the decagon
def hub_wall(theta_deg):
    t = D(theta_deg)
    return Frame((APO * math.cos(t), APO * math.sin(t), 0.1), t + math.pi / 2)   # x along wall, +y into room

# Wanted Board (108 deg flat): wall screen + header + posters, terminal in front.
W = hub_wall(108)
obj("Concourse_WantedBoard", [box(-0.8, 0.8, 0, 0.08, 0.85, 2.35)], "dark_metal", HC, W)
obj("Concourse_WantedBoard_Screen", [box(-0.7, 0.7, 0.08, 0.1, 0.95, 2.2)], "screen", HC, W)
obj("Concourse_WantedBoard_Header", [box(-0.7, 0.7, 0.04, 0.12, 2.24, 2.33)], "amber", HC, W)
posters = []
for i, (px, pz) in enumerate([(-0.48, 1.75), (-0.16, 1.8), (0.16, 1.72), (0.48, 1.78), (-0.4, 1.25), (0.0, 1.3), (0.4, 1.22)]):
    posters.append(box(px - 0.13, px + 0.13, 0.1, 0.112, pz - 0.18, pz + 0.18))
obj("Concourse_WantedBoard_Posters_NoCol", posters, "sign_paint", HC, W)
terminal("Concourse_WantedBoard", HC, W, 0.0, 0.42)
light("Light_Hub_Interior_WantedBoard", W, (0, 0.6, 2.0), 25, (0.4, 0.85, 1.0), radius=0.3)
empty("NPC_Mira", W, (0.0, 1.25, 0), 0, NPC)

# Benches under the 36 / 72 deg windows.
for i, th in enumerate((36, 72), 1):
    B = hub_wall(th)
    obj(f"Concourse_Bench_{i:02d}", [box(-0.75, 0.75, 0.08, 0.52, 0.40, 0.47), box(-0.75, 0.75, 0.0, 0.07, 0.47, 0.95)], "wood", HC, B)
    obj(f"Concourse_Bench_{i:02d}_Frame", [box(-0.68, -0.6, 0.12, 0.48, 0, 0.40), box(0.6, 0.68, 0.12, 0.48, 0, 0.40)], "dark_metal", HC, B)

# ---------------- Old Tamsin's galley corner (252 / 288 / 324 deg flats)
G = hub_wall(252)                        # stove + hood
obj("Galley_Stove", [box(-0.55, 0.55, 0, 0.65, 0, 0.88)], "dark_metal", HC, G)
obj("Galley_Stove_Top", [box(-0.55, 0.55, 0, 0.65, 0.88, 0.91)], "floor_metal", HC, G)
obj("Galley_Stove_Burners_NoCol", [cylz(-0.25, 0.36, 0.91, 0.925, 0.12, 12), cylz(0.25, 0.36, 0.91, 0.925, 0.12, 12)], "amber", HC, G)
obj("Galley_Stove_Pots", [cylz(-0.25, 0.36, 0.925, 1.13, 0.14, 10), cylz(0.25, 0.36, 0.925, 1.02, 0.17, 10, 0.15)], "rust", HC, G)
obj("Galley_Stove_Oven", [box(-0.4, 0.4, 0.65, 0.66, 0.15, 0.6)], "glass_dark", HC, G)
obj("Galley_Hood", [box(-0.5, 0.5, 0, 0.5, 1.95, 2.15), prism([(-0.5, 0), (0.5, 0), (0.25, 0.25), (-0.25, 0.25)], 2.15, 2.35),
                    cylz(0, 0.12, 2.35, 2.95, 0.1, 8)], "dark_metal", HC, G, rusty=True)
light("Light_Hub_Interior_Galley", G, (0, 0.9, 1.9), 55, (1.0, 0.72, 0.42), radius=0.2)
empty("NPC_Tamsin", G, (0.0, 1.05, 0), 0, NPC)

P = hub_wall(288)                        # pantry shelves (below the window)
obj("Galley_PantryShelves", [box(-0.72, -0.66, 0, 0.38, 0, 1.72), box(0.66, 0.72, 0, 0.38, 0, 1.72)]
    + [box(-0.66, 0.66, 0, 0.38, z, z + 0.035) for z in (0.12, 0.55, 0.98, 1.41)], "wood_dark", HC, P)
goods_a, goods_b, goods_c = [], [], []
import random
rnd = random.Random(11)
for z in (0.155, 0.585, 1.015, 1.445):
    x = -0.6
    while x < 0.55:
        kind = rnd.random()
        if kind < 0.45:
            r = rnd.uniform(0.045, 0.065); h = rnd.uniform(0.12, 0.2)
            (goods_a if rnd.random() < 0.5 else goods_c).append(cylz(x + r, 0.2, z, z + h, r, 8)); x += 2 * r + 0.03
        else:
            w = rnd.uniform(0.14, 0.22)
            goods_b.append(box(x, x + w, 0.06, 0.34, z, z + rnd.uniform(0.14, 0.3))); x += w + 0.03
obj("Galley_PantryGoods_Cans", goods_a, "rust", HC, P)
obj("Galley_PantryGoods_Jars", goods_c, "sign_paint", HC, P)
obj("Galley_PantryGoods_Boxes", goods_b, "olive", HC, P)

C3 = hub_wall(324)                       # serving counter + stools
obj("Galley_Counter", [box(-0.66, 0.66, 0, 0.55, 0, 0.98)], "wood", HC, C3)
obj("Galley_Counter_Top", [box(-0.7, 0.7, 0, 0.66, 0.98, 1.03)], "wood_dark", HC, C3)
obj("Galley_Counter_Bowls", [cylz(-0.3, 0.35, 1.03, 1.09, 0.08, 8, 0.1), cylz(0.25, 0.3, 1.03, 1.09, 0.08, 8, 0.1)], "ash_grey", HC, C3)
for i, x in enumerate((-0.5, 0.05, 0.6), 1):
    stool(f"Galley_Stool_{i:02d}", HC, C3, x, 1.05)

# ================================================================ COMMAND POST (Building A)
AC = "Command_Post"
collection(AC, bpy.data.collections["Buildings"])
BA = Frame((-12.79, 9.29, 0.1), 2.513)
M = sub(BA, 2.7, 0, D(90))               # monitor wall on the far wall
obj("CommandPost_MonitorWall", [box(-1.6, 1.6, 0, 0.06, 1.0, 2.55)], "dark_metal", AC, M)
scr, warn = [], []
for r_, z in enumerate((1.12, 1.82)):
    for c_, x in enumerate((-1.05, 0.0, 1.05)):
        (warn if (r_, c_) in ((0, 2), (1, 0)) else scr).append(box(x - 0.48, x + 0.48, 0.06, 0.08, z, z + 0.6))
obj("CommandPost_MonitorWall_Screens", scr, "screen", AC, M)
obj("CommandPost_MonitorWall_AlertScreens", warn, "amber", AC, M)
obj("CommandPost_MonitorDesk", [box(-1.45, 1.45, 0, 0.72, 0, 0.78), xform(rotx(box(-1.45, 1.45, -0.3, 0, 0, 0.04), D(18)), Matrix.Translation((0, 0.72, 0.78)))],
    "ash_grey_dark", AC, M)
obj("CommandPost_MonitorDesk_Keys", [box(-1.2, -0.4, 0.08, 0.38, 0.78, 0.8), box(0.4, 1.2, 0.08, 0.38, 0.78, 0.8)], "cyan", AC, M)
light("Light_Building_A_Interior_Monitors", M, (0, 0.9, 1.8), 40, (0.35, 0.8, 1.0), radius=0.4)

K = sub(BA, 0.6, 3.15, D(180))            # comms desk on the +y wall
obj("CommandPost_CommsDesk", [box(-1.0, 1.0, 0, 0.75, 0.74, 0.79), box(-0.95, -0.85, 0.05, 0.7, 0, 0.74), box(0.85, 0.95, 0.05, 0.7, 0, 0.74),
                              box(-0.85, 0.85, 0.05, 0.1, 0.3, 0.74)], "ash_grey_dark", AC, K)
obj("CommandPost_CommsRadio", [box(-0.75, -0.1, 0.05, 0.42, 0.79, 1.1), box(-0.7, -0.62, 0.15, 0.23, 1.1, 1.75)], "olive", AC, K)
obj("CommandPost_CommsRadio_Dials_NoCol", [box(-0.7, -0.15, 0.42, 0.43, 0.86, 1.04)], "amber", AC, K)
obj("CommandPost_CommsScreen", [xform(rotx(box(-0.32, 0.32, 0, 0.03, 0, 0.42), D(-12)), Matrix.Translation((0.45, 0.12, 0.82)))], "dark_metal", AC, K)
obj("CommandPost_CommsScreen_Display_NoCol", [xform(rotx(box(-0.28, 0.28, 0.03, 0.035, 0.03, 0.39), D(-12)), Matrix.Translation((0.45, 0.12, 0.82)))], "screen", AC, K)
obj("CommandPost_CommsMic", [cylz(0.05, 0.5, 0.79, 0.81, 0.07, 8), cylz(0.05, 0.5, 0.81, 1.05, 0.012, 6), cylz(0.05, 0.5, 1.05, 1.1, 0.03, 6)], "dark_metal", AC, K)
stool("CommandPost_CommsChair", AC, K, 0.1, 1.15)

DS = sub(BA, 1.75, -3.2, 0)              # drone-status display (-y wall, east of the door)
obj("CommandPost_DroneStatus", [box(-0.6, 0.6, 0, 0.36, 0, 0.8), box(-0.6, 0.6, 0, 0.08, 0.8, 2.2)], "dark_metal", AC, DS)
obj("CommandPost_DroneStatus_Screen", [box(-0.52, 0.52, 0.08, 0.1, 0.9, 2.1)], "glass_dark", AC, DS)
icons_ok, icons_bad = [], []
for i in range(6):
    x = -0.36 + (i % 3) * 0.36; z = 1.75 - (i // 3) * 0.5
    (icons_bad if i in (2, 4) else icons_ok).append(box(x - 0.12, x + 0.12, 0.1, 0.112, z - 0.16, z + 0.16))
obj("CommandPost_DroneStatus_Icons_NoCol", icons_ok, "cyan", AC, DS)
obj("CommandPost_DroneStatus_Alerts_NoCol", icons_bad, "amber", AC, DS)
# a grounded scout drone on the console top
drone = [cbox(0, 0, 0.84, 0.14, 0.14, 0.08)] + [rotz(cbox(0.1, 0, 0.84, 0.1, 0.03, 0.02), D(45 + 90 * i)) for i in range(4)]
drone = [xform(p, Matrix.Translation((0.3, 0.23, 0))) for p in drone]
obj("CommandPost_DroneStatus_ScoutDrone", drone, "ash_grey_dark", AC, DS)

TA = sub(BA, -2.7, 2.4, D(-90))          # trainer spot: Iri
terminal("Trainer_Iri", AC, TA, 0.0, 0.0)
floor_marker("Trainer_Iri", AC, BA, -1.75, 2.05)
empty("NPC_Iri", BA, (-1.75, 2.05, 0), D(-90), NPC)

# ================================================================ TRADE DECK (Building B)
TC = "Trade_Deck"
collection(TC, bpy.data.collections["Buildings"])
BB = Frame((-11.93, -8.67, 0.1), -2.513)
CT = sub(BB, 0.95, -0.3, D(90))           # counter parallel to the far wall; vendor stands behind it
obj("TradeDeck_Counter", [box(-0.9, 1.3, -0.45, 0.0, 0, 0.98)], "olive", TC, CT, rusty=True)
obj("TradeDeck_Counter_Top", [box(-0.95, 1.35, -0.5, 0.06, 0.98, 1.03)], "wood_dark", TC, CT)
obj("TradeDeck_Counter_Till", [box(0.5, 0.85, -0.38, -0.12, 1.03, 1.2)], "dark_metal", TC, CT)
obj("TradeDeck_Counter_Till_Screen_NoCol", [box(0.55, 0.8, -0.121, -0.118, 1.06, 1.18)], "screen", TC, CT)
obj("TradeDeck_Counter_Wares", [box(-0.75, -0.45, -0.4, -0.1, 1.03, 1.16), cylz(-0.2, -0.25, 1.03, 1.22, 0.07, 8), cylz(0.0, -0.3, 1.03, 1.15, 0.06, 8)], "rust", TC, CT)
obj("TradeDeck_Sign", [box(-0.9, 0.9, -1.49, -1.45, 2.35, 2.75)], "sign_paint", TC, CT)
obj("TradeDeck_Sign_Light_NoCol", [box(-0.9, 0.9, -1.45, -1.41, 2.31, 2.35)], "amber", TC, CT)
empty("NPC_Cyrus", BB, (1.95, -0.3, 0), D(90), NPC)

for i, x in enumerate((-1.55, -0.15), 1):  # two vendor stalls along the -y wall
    S = sub(BB, x, -2.45, 0)
    obj(f"TradeDeck_Stall_{i:02d}_Table", [box(-0.55, 0.55, 0.05, 0.62, 0.8, 0.85), box(-0.5, 0.5, 0.1, 0.55, 0.0, 0.8)], "wood", TC, S)
    obj(f"TradeDeck_Stall_{i:02d}_Frame", [box(-0.58, -0.52, 0.56, 0.62, 0, 2.1), box(0.52, 0.58, 0.56, 0.62, 0, 2.1),
                                           box(-0.58, -0.52, 0.0, 0.06, 0, 2.3), box(0.52, 0.58, 0.0, 0.06, 0, 2.3)], "dark_metal", TC, S)
    aw = [(-0.6, 0.0, 2.3), (0.6, 0.0, 2.3), (0.6, 0.72, 2.05), (-0.6, 0.72, 2.05)]
    obj(f"TradeDeck_Stall_{i:02d}_Awning", [(aw + [(p[0], p[1], p[2] + 0.04) for p in aw], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])],
        "rust" if i == 1 else "olive", TC, S)
    wares = [box(-0.45, -0.2, 0.15, 0.4, 0.85, 1.0), box(-0.1, 0.12, 0.2, 0.45, 0.85, 0.95), cylz(0.3, 0.3, 0.85, 1.05, 0.08, 8)]
    obj(f"TradeDeck_Stall_{i:02d}_Wares", wares, "ash_grey_dark" if i == 1 else "sign_paint", TC, S)

crate("TradeDeck_Goods_01", TC, BB, 1.85, 1.85, 0, (0.9, 0.9, 0.8), "olive", 0.05)
crate("TradeDeck_Goods_02", TC, BB, 1.85, 1.85, 0.8, (0.7, 0.7, 0.55), "rust", -0.1)
crate("TradeDeck_Goods_03", TC, BB, 1.05, 2.0, 0, (0.55, 0.6, 0.6), "wood", 0.2)
crate("TradeDeck_Goods_04", TC, BB, 1.85, 1.85, 1.35, (0.45, 0.45, 0.35), "olive", 0.3)
obj("TradeDeck_Goods_Barrels", [cylz(-2.05, 2.05, 0, 0.9, 0.28, 10), cylz(-2.05, 1.45, 0, 0.9, 0.28, 10)], "rust", TC, BB, rusty=True)

# ================================================================ DRILL HALL (Building C)
DC = "Drill_Hall"
collection(DC, bpy.data.collections["Buildings"])
BC = Frame((-20.0, 0.0, 0.1), math.pi)
obj("DrillHall_FloorMat", [box(-2.4, 2.4, 1.8, 3.3, 0, 0.02)], "olive", DC, BC, dark_variant=True)
obj("DrillHall_FloorLines_NoCol", [box(-2.4, 2.4, 1.72, 1.8, 0, 0.022), box(-2.4, 2.4, -1.25, -1.17, 0, 0.012)], "hazard", DC, BC)
for i, x in enumerate((-1.8, -0.6, 0.6, 1.8), 1):
    obj(f"DrillHall_Dummy_{i:02d}_Base", [cylz(0, 0, 0.02, 0.1, 0.3, 10), cylz(0, 0, 0.1, 1.0, 0.05, 6)], "dark_metal", DC, BC, (x, 2.55, 0), D(180))
    body = [box(-0.22, 0.22, -0.14, 0.14, 1.0, 1.6), box(-0.11, 0.11, -0.11, 0.11, 1.62, 1.86),
            cylx(-0.42, -0.22, 0, 1.48, 0.05, 6), cylx(0.22, 0.42, 0, 1.48, 0.05, 6)]
    obj(f"DrillHall_Dummy_{i:02d}", [rotz(p, D(rnd.uniform(-20, 20))) for p in body], "wood", DC, BC, (x, 2.55, 0), D(180))
    obj(f"DrillHall_Dummy_{i:02d}_Target_NoCol", [box(-0.09, 0.09, -0.15, -0.14, 1.25, 1.43)], "hazard", DC, BC, (x, 2.55, 0), D(180))

R = sub(BC, 2.7, 0, D(90))               # weapon racks on the far wall
for i, x in enumerate((-1.0, 1.0), 1):
    obj(f"DrillHall_WeaponRack_{i:02d}", [box(x - 0.5, x - 0.44, 0, 0.32, 0, 1.6), box(x + 0.44, x + 0.5, 0, 0.32, 0, 1.6),
                                          box(x - 0.44, x + 0.44, 0, 0.32, 0.12, 0.17), box(x - 0.44, x + 0.44, 0.0, 0.06, 1.3, 1.4)], "wood_dark", DC, R)
    guns = []
    for j in range(4):
        gx = x - 0.3 + j * 0.2
        g = [box(-0.025, 0.025, -0.05, 0.05, 0.0, 1.05), box(-0.03, 0.03, -0.09, 0.02, 0.25, 0.42), box(-0.02, 0.02, 0.02, 0.1, 0.55, 0.6)]
        guns += [xform(rotx(p, D(-6)), Matrix.Translation((gx, 0.2, 0.17))) for p in g]
    obj(f"DrillHall_WeaponRack_{i:02d}_Weapons", guns, "dark_metal", DC, R)

TK = sub(BC, 2.15, -3.45, 0)             # trainer spot: Kael (corner east of the door)
terminal("Trainer_Kael", DC, TK, 0.0, 0.0)
floor_marker("Trainer_Kael", DC, BC, 1.55, -2.15)
empty("NPC_Kael", BC, (1.55, -2.15, 0), D(180), NPC)

finish()
