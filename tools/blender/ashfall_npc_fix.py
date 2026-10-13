## Lore pass for NPC placement. Run after ashfall_interiors.py / ashfall_station.py.
import math
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
D = math.radians
NPC = "NPC_Spawns"


def sub(frame, x, y, yaw):
    return Frame(frame.at(x, y, 0), frame.yaw + yaw)


def terminal(prefix, coll, f, x=0.0, y=0.0):
    obj(prefix + "_Terminal", [box(-0.22, 0.22, 0, 0.32, 0, 0.95), box(-0.26, 0.26, 0.0, 0.36, 0, 0.06)], "dark_metal", coll, f, (x, y, 0))
    scr = rotx(box(-0.2, 0.2, -0.02, 0.0, 0.0, 0.3), D(-35))
    obj(prefix + "_Terminal_Screen", [xform(scr, Matrix.Translation((0, 0.12, 0.97)))], "screen", coll, f, (x, y, 0))


def floor_marker(prefix, coll, f, x, y, z=0.0):
    obj(prefix + "_FloorMarker", [ring(0, 0, 0, 0.012, 0.48, 0.58, 28)], "cyan", coll, f, (x, y, z))
    obj(prefix + "_FloorMarker_Inner", [ring(0, 0, 0, 0.008, 0.0, 0.40, 20)], "hazard", coll, f, (x, y, z))


def tag(ob, role, kind="npc"):
    ob["spawn_kind"] = kind
    ob["role"] = role
    return ob


# Old spots that no longer exist.
for n in ["Trainer_Pip_Terminal", "Trainer_Pip_Terminal_Screen", "Trainer_Pip_FloorMarker", "Trainer_Pip_FloorMarker_Inner",
          "NPC_Cyrus", "NPC_Mira"]:
    remove(n)

# ================================================================ Concourse: Wanted Board marker (interactive, no NPC)
APO = 3.69
t = D(108)
W = Frame((APO * math.cos(t), APO * math.sin(t), 0.1), t + math.pi / 2)
tag(empty("NPC_WantedBoard", W, (0.0, 0.42, 0), 0, NPC, kind="SINGLE_ARROW", size=0.6), "wanted_board", "interactable")

# ================================================================ Command Post: Mira at the comms desk
BA = Frame((-12.79, 9.29, 0.1), 2.513)
tag(empty("NPC_Mira", BA, (1.1, 1.8, 0), D(180), NPC), "mira")

# ================================================================ Trade Deck: vendor behind the counter
BB = Frame((-11.93, -8.67, 0.1), -2.513)
tag(empty("NPC_Vendor", BB, (1.95, -0.3, 0), D(90), NPC), "vendor")

# ================================================================ Med bay (south yard, against the perimeter wall)
MC = "Med_Bay"
collection(MC, bpy.data.collections["Hollowfront_Outpost"])
MB = Frame((-2.6, -17.6, 0.0), 0.0)        # open side faces +y (north, toward the hub)
obj("MedBay_Pad", [box(-2.3, 2.3, -1.6, 1.15, 0, 0.1)], "concrete", MC, MB)
F0 = 0.1
def roof_z(y):                              # underside of the sloped roof
    return 2.6 - (y + 1.75) * 0.18 / 2.9


def slant_box(x0, x1, y0, y1):
    v = [(x0, y0, F0), (x1, y0, F0), (x1, y1, F0), (x0, y1, F0),
         (x0, y0, roof_z(y0)), (x1, y0, roof_z(y0)), (x1, y1, roof_z(y1)), (x0, y1, roof_z(y1))]
    return v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]


walls = [slant_box(-2.3, 2.3, -1.6, -1.45),                        # back
         slant_box(-2.3, -2.15, -1.45, 0.7), slant_box(2.15, 2.3, -1.45, 0.7)]   # sides
obj("MedBay_Walls", walls, "ash_grey", MC, MB)
roof = [(-2.45, -1.75, 2.6), (2.45, -1.75, 2.6), (2.45, 1.15, 2.42), (-2.45, 1.15, 2.42)]
obj("MedBay_Roof", [(roof + [(p[0], p[1], p[2] + 0.12) for p in roof],
                     [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])],
    "ash_grey_dark", MC, MB, rusty=True)
obj("MedBay_RoofPosts", [slant_box(-2.3, -2.15, 0.95, 1.1), slant_box(2.15, 2.3, 0.95, 1.1)], "dark_metal", MC, MB)
# green cross sign on the roof fascia
obj("MedBay_Sign", [box(-0.45, 0.45, 1.15, 1.2, 2.5, 3.25)], "white_panel", MC, MB)
obj("MedBay_Sign_Cross_NoCol", [box(-0.09, 0.09, 1.2, 1.215, 2.6, 3.15), box(-0.28, 0.28, 1.2, 1.215, 2.79, 2.97)], "coolant", MC, MB)
light("Light_MedBay_Sign", MB, (0, 1.6, 2.9), 18, (0.35, 1.0, 0.7), radius=0.2)
# cot along the west wall
CF = sub(MB, -1.65, -0.35, 0)
legs = [box(x - 0.03, x + 0.03, y - 0.03, y + 0.03, F0, F0 + 0.38) for x in (-0.35, 0.35) for y in (-0.9, 0.9)]
obj("MedBay_Cot_Frame", legs + [box(-0.38, 0.38, -0.95, 0.95, F0 + 0.32, F0 + 0.38)], "dark_metal", MC, CF)
obj("MedBay_Cot_Mattress", [box(-0.34, 0.34, -0.9, 0.9, F0 + 0.38, F0 + 0.48)], "ash_grey", MC, CF)
obj("MedBay_Cot_Blanket", [box(-0.36, 0.36, -0.88, 0.25, F0 + 0.48, F0 + 0.52)], "olive", MC, CF)
obj("MedBay_Cot_Pillow", [box(-0.25, 0.25, 0.48, 0.82, F0 + 0.48, F0 + 0.58)], "sign_paint", MC, CF)
# IV stand at the head of the cot
IV = sub(MB, -0.95, 0.35, 0)
base = [rotz(box(-0.25, 0.25, -0.02, 0.02, F0, F0 + 0.04), D(a)) for a in (0, 60, 120)]
obj("MedBay_IVStand", base + [cylz(0, 0, F0 + 0.04, F0 + 1.9, 0.015, 6), box(-0.18, 0.18, -0.01, 0.01, F0 + 1.86, F0 + 1.88)], "dark_metal", MC, IV)
obj("MedBay_IVStand_Bag", [box(0.06, 0.18, -0.03, 0.03, F0 + 1.55, F0 + 1.82)], "glass_dark", MC, IV)
obj("MedBay_IVStand_Line_NoCol", [box(0.11, 0.12, -0.005, 0.005, F0 + 0.95, F0 + 1.55)], "ash_grey", MC, IV)
# medical cabinet on the back wall
CB = sub(MB, 0.75, -1.45, 0)
obj("MedBay_Cabinet", [box(-0.55, 0.55, 0, 0.45, F0, F0 + 1.9)], "ash_grey", MC, CB)
obj("MedBay_Cabinet_Doors", [box(-0.5, -0.02, 0.45, 0.47, F0 + 0.95, F0 + 1.85), box(0.02, 0.5, 0.45, 0.47, F0 + 0.95, F0 + 1.85)], "glass_dark", MC, CB)
obj("MedBay_Cabinet_Drawers", [box(-0.5, 0.5, 0.45, 0.47, F0 + z, F0 + z + 0.24) for z in (0.08, 0.36, 0.64)], "dark_metal", MC, CB)
obj("MedBay_Cabinet_Cross_NoCol", [box(-0.04, 0.04, 0.47, 0.48, F0 + 1.55, F0 + 1.79), box(-0.12, 0.12, 0.47, 0.48, F0 + 1.63, F0 + 1.71)], "coolant", MC, CB)
light("Light_MedBay_Lamp", MB, (0, -0.4, 2.3), 30, (0.85, 1.0, 0.95), radius=0.3)
# Iri's trainer terminal against the east wall, facing into the bay
terminal("Trainer_Iri", MC, sub(MB, 2.15, 0.0, D(90)))
floor_marker("Trainer_Iri", MC, MB, 1.2, 0.0, F0)
for n in ["Trainer_Iri_Terminal", "Trainer_Iri_Terminal_Screen"]:
    bpy.data.objects[n].location.z = F0
tag(empty("NPC_Iri", MB, (1.2, 0.0, F0), 0, NPC), "iri")

# ================================================================ Drill Hall: firing lane on the far wall
DC = "Drill_Hall"
BC = Frame((-20.0, 0.0, 0.1), math.pi)
obj("DrillHall_FloorLines_NoCol", [box(-2.4, 2.4, 1.72, 1.8, 0, 0.022)], "hazard", DC, BC)
obj("DrillHall_Range_FiringLine_NoCol", [box(0.7, 0.78, -1.25, 1.25, 0, 0.012)], "hazard", DC, BC)
obj("DrillHall_Range_Bench", [box(0.85, 1.1, -1.25, 1.25, 0.95, 1.02), box(0.88, 1.07, -1.2, -1.0, 0, 0.95), box(0.88, 1.07, 1.0, 1.2, 0, 0.95),
                              box(0.9, 1.05, -1.0, 1.0, 0.0, 0.7)], "wood_dark", DC, BC)
obj("DrillHall_Range_Dividers", [box(1.1, 2.7, 1.25, 1.33, 0, 1.3), box(1.1, 2.7, -1.33, -1.25, 0, 1.3)], "dark_metal", DC, BC, rusty=True)
obj("DrillHall_Range_Backstop", [box(2.58, 2.7, -1.25, 1.25, 0.2, 2.5)], "rust", DC, BC)
for i, y in enumerate((-0.75, 0.0, 0.75), 1):
    obj(f"DrillHall_Range_Target_{i:02d}", [cbox(0, 0, 0.55, 0.05, 0.05, 1.1), box(-0.12, 0.12, -0.12, 0.12, 0, 0.05),
                                            box(-0.04, 0.0, -0.24, 0.24, 1.1, 1.75)], "wood", DC, BC, (2.35, y, 0))
    obj(f"DrillHall_Range_Target_{i:02d}_Face_NoCol", [box(-0.052, -0.04, -0.14, 0.14, 1.28, 1.56), box(-0.06, -0.052, -0.05, 0.05, 1.37, 1.47)],
        "hazard" if i != 2 else "amber", DC, BC, (2.35, y, 0))
# weapon racks move off the far wall: one by the exterior door, one in the south-west corner
for i, (x, y, yaw) in enumerate([(1.7, -3.45, 0.0), (-2.7, -2.4, D(-90))], 1):
    R = sub(BC, x, y, yaw)
    obj(f"DrillHall_WeaponRack_{i:02d}", [box(-0.5, -0.44, 0, 0.32, 0, 1.6), box(0.44, 0.5, 0, 0.32, 0, 1.6),
                                          box(-0.44, 0.44, 0, 0.32, 0.12, 0.17), box(-0.44, 0.44, 0.0, 0.06, 1.3, 1.4)], "wood_dark", DC, R)
    guns = []
    for j in range(4):
        g = [box(-0.025, 0.025, -0.05, 0.05, 0.0, 1.05), box(-0.03, 0.03, -0.09, 0.02, 0.25, 0.42), box(-0.02, 0.02, 0.02, 0.1, 0.55, 0.6)]
        guns += [xform(rotx(p, D(-6)), Matrix.Translation((-0.3 + j * 0.2, 0.2, 0.17))) for p in g]
    obj(f"DrillHall_WeaponRack_{i:02d}_Weapons", guns, "dark_metal", DC, R)
# Cyrus: range master at the south end of the firing bench
terminal("Trainer_Cyrus", DC, sub(BC, 0.95, -1.7, D(90)))
floor_marker("Trainer_Cyrus", DC, BC, -0.05, -1.7)
tag(empty("NPC_Cyrus", BC, (-0.05, -1.7, 0), D(90), NPC), "cyrus")
# Kael: beside the dummies, terminal on the corridor-side wall
terminal("Trainer_Kael", DC, sub(BC, -2.7, 1.45, D(-90)))
floor_marker("Trainer_Kael", DC, BC, -1.75, 1.45, 0.025)
tag(empty("NPC_Kael", BC, (-1.75, 1.45, 0), D(-90), NPC), "kael")

# ================================================================ Fishing pool: Pip at the lean-to, by the rod
tag(empty("NPC_Pip", WORLD, (-21.6, -12.1, 0.0), math.atan2(-13.0 + 12.1, -18.0 + 21.6) - math.pi / 2, NPC), "pip")

for n, r in [("NPC_Tamsin", "tamsin")]:
    tag(bpy.data.objects[n], r)

finish()
