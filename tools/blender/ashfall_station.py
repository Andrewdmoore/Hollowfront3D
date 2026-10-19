import math
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
D = math.radians
NPC = "NPC_Spawns"


def terminal(prefix, coll, f, x=0.0, y=0.0):
    obj(prefix + "_Terminal", [box(-0.22, 0.22, 0, 0.32, 0, 0.95), box(-0.26, 0.26, 0.0, 0.36, 0, 0.06)], "dark_metal", coll, f, (x, y, 0))
    scr = rotx(box(-0.2, 0.2, -0.02, 0.0, 0.0, 0.3), D(-35))
    obj(prefix + "_Terminal_Screen", [xform(scr, Matrix.Translation((0, 0.12, 0.97)))], "screen", coll, f, (x, y, 0))


def floor_marker(prefix, coll, f, x, y):
    obj(prefix + "_FloorMarker", [ring(0, 0, 0, 0.012, 0.48, 0.58, 28)], "cyan", coll, f, (x, y, 0))
    obj(prefix + "_FloorMarker_Inner", [ring(0, 0, 0, 0.008, 0.0, 0.40, 20)], "hazard", coll, f, (x, y, 0))


# ---------------------------------------------------------------- container stack ~1 m south-east
if not bpy.context.scene.get("ashfall_containers_moved"):
    for o in bpy.data.collections["Containers"].objects:
        o.location.x += 0.71
        o.location.y -= 0.71
    bpy.context.scene["ashfall_containers_moved"] = True


# ---------------------------------------------------------------- shuttle on the landing pad (nose east, toward the gate)
SC = "Shuttle"
collection(SC, bpy.data.collections["LandingPad"])
PAD = 0.26                                   # top of LandingPad_Rim (octagon plate)


def loft(stations):
    """Hexagonal-section hull along X. stations: (x, half_width, z_bottom, z_top)."""
    rings = []
    for x, w, zb, zt in stations:
        zm = zb + (zt - zb) * 0.45
        rings.append([(x, -0.7 * w, zb), (x, 0.7 * w, zb), (x, w, zm), (x, 0.72 * w, zt), (x, -0.72 * w, zt), (x, -w, zm)])
    v = [p for r in rings for p in r]
    f = [tuple(reversed(range(6))), tuple(range(6 * (len(rings) - 1), 6 * len(rings)))]
    for i in range(len(rings) - 1):
        a, b = 6 * i, 6 * (i + 1)
        for k in range(6):
            j = (k + 1) % 6
            f.append((a + k, a + j, b + j, b + k))
    return v, f


hull = [(9.5, 1.05, 1.35, 2.55), (10.3, 1.3, 1.15, 2.95), (15.4, 1.3, 1.15, 2.95), (17.3, 1.0, 1.3, 2.6), (18.6, 0.42, 1.55, 2.05)]
CY = 3.7                                     # shuttle centre line (y)
SF = Frame((0, CY, PAD), 0)
obj("Shuttle_Hull", [loft(hull)], "ash_grey", SC, SF, rusty=True)
obj("Shuttle_Canopy", [loft([(15.0, 0.95, 2.45, 3.0), (16.4, 0.85, 2.35, 2.82), (17.5, 0.55, 2.2, 2.45)])], "glass_dark", SC, SF)
obj("Shuttle_Fin", [([(9.5, -0.07, 2.5), (10.9, -0.07, 2.9), (10.3, -0.07, 3.95), (9.6, -0.07, 3.95),
                      (9.5, 0.07, 2.5), (10.9, 0.07, 2.9), (10.3, 0.07, 3.95), (9.6, 0.07, 3.95)],
                     [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])], "ash_grey_dark", SC, SF)
# the wings: a swept pair at the hull's widest line (its chine, z 1.96 from x 10.3 on), the roots buried in the hull,
# the engines in their trailing roots, all of it aft of the hatch (x 13.0..14.4, port side: the old wings crossed the
# doorway and the ramp hung under them like a third, broken wing). Identical either side (s: port -1, starboard +1).
W_ROOT_Y, W_TIP_Y = 1.05, 3.4                 # (root inside the hull: it is 1.24 wide at the wing's underside)
W_LE, W_TE = (12.8, 11.2), (9.7, 10.2)        # leading / trailing edge x at the root and at the tip
W_Z = (1.84, 2.0)


def wing_x(edge, y):
    return edge[0] + (edge[1] - edge[0]) * (y - W_ROOT_Y) / (W_TIP_Y - W_ROOT_Y)


def wing_band(y0, y1):
    return [(wing_x(W_TE, y0), y0), (wing_x(W_LE, y0), y0), (wing_x(W_LE, y1), y1), (wing_x(W_TE, y1), y1)]


wings = [prism([(x, s * y) for x, y in wing_band(W_ROOT_Y, W_TIP_Y)], *W_Z) for s in (-1, 1)]
obj("Shuttle_Wings", wings, "ash_grey_dark", SC, SF)
obj("Shuttle_WingStripes", [prism([(x, s * y) for x, y in wing_band(W_TIP_Y - 0.3, W_TIP_Y)], W_Z[1], W_Z[1] + 0.005) for s in (-1, 1)],
    "hazard", SC, SF)
obj("Shuttle_Engines", [cylx(8.85, 10.6, s * 0.95, 1.95, 0.42, 10) for s in (-1, 1)], "dark_metal", SC, SF, rusty=True)
obj("Shuttle_Exhaust_NoCol", [cylx(8.8, 8.85, s * 0.95, 1.95, 0.33, 10) for s in (-1, 1)], "cyan", SC, SF)
legs = []
for lx, ly in ((17.0, 0.0), (10.6, -0.95), (10.6, 0.95)):
    legs += [box(lx - 0.09, lx + 0.09, ly - 0.09, ly + 0.09, 0.05, 1.3), box(lx - 0.28, lx + 0.28, ly - 0.28, ly + 0.28, 0.0, 0.05)]
obj("Shuttle_LandingLegs", legs, "dark_metal", SC, SF)
obj("Shuttle_Hatch", [box(13.0, 14.4, -1.31, -1.29, 1.2, 2.55)], "dark_metal", SC, SF)
rv = [(13.05, -1.32, 1.16), (14.35, -1.32, 1.16), (14.35, -2.9, 0.07), (13.05, -2.9, 0.07)]
rv = rv + [(x, y, z - 0.07) for x, y, z in rv]
obj("Shuttle_Ramp", [(rv, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])], "floor_metal", SC, SF)
obj("Shuttle_NavLights_NoCol", [cbox((wing_x(W_LE, W_TIP_Y) + wing_x(W_TE, W_TIP_Y)) / 2, s * (W_TIP_Y + 0.02), sum(W_Z) / 2, 0.18, 0.04, 0.06)
                                 for s in (-1, 1)] + [cbox(18.62, 0, 1.8, 0.04, 0.3, 0.06)], "amber", SC, SF)
light("Light_Shuttle_Hatch", SF, (13.7, -1.9, 2.8), 40, (1.0, 0.78, 0.5), radius=0.2)

# trainer spot: Pip, the pilot, south of the shuttle
PF = Frame((17.2, 1.25, PAD), math.pi)      # local +y faces south (world -y)
terminal("Trainer_Pip", SC, PF)
floor_marker("Trainer_Pip", SC, PF, 0.0, 0.95)
empty("NPC_Pip", PF, (0.0, 0.95, 0), 0, NPC)

# ---------------------------------------------------------------- sealed mine shaft (inside the wall, north-east)
MC = "Mine_Shaft"
collection(MC, bpy.data.collections["Hollowfront_Outpost"])
MF = Frame((17.5, 11.0, 0.0), 0)
obj("MineShaft_Collar", [box(-2.0, 2.0, -2.0, 2.0, 0, 0.42)], "concrete", MC, MF)
oct8 = [(1.25 * math.cos(D(22.5 + 45 * k)), 1.25 * math.sin(D(22.5 + 45 * k))) for k in range(8)]
obj("MineShaft_Hatch", [prism(oct8, 0.42, 0.52)], "dark_metal", MC, MF, rusty=True)
obj("MineShaft_Hatch_WeldBars", [box(-1.3, 1.3, -0.12, 0.12, 0.52, 0.6), box(-0.12, 0.12, -1.3, 1.3, 0.52, 0.6)], "rust", MC, MF)
obj("MineShaft_Hatch_LockWheel", [ring(0, 0, 0.6, 0.66, 0.2, 0.32, 12), cylz(0, 0, 0.6, 0.72, 0.07, 8)], "hazard", MC, MF)
obj("MineShaft_Headframe", [box(-1.8, -1.6, -1.8, -1.6, 0.42, 4.2), box(1.6, 1.8, -1.8, -1.6, 0.42, 4.2),
                            box(-1.8, -1.6, 1.6, 1.8, 0.42, 4.2), box(1.6, 1.8, 1.6, 1.8, 0.42, 4.2),
                            box(-1.8, 1.8, -1.8, -1.6, 4.0, 4.2), box(-1.8, 1.8, 1.6, 1.8, 4.0, 4.2),
                            box(-0.1, 0.1, -1.8, 1.8, 4.2, 4.4), cylx(-0.4, 0.4, 0, 4.0, 0.35, 12)],
    "dark_metal", MC, MF, rusty=True)
obj("MineShaft_Cable", [cylz(0, 0, 0.6, 3.65, 0.025, 6)], "dark_metal", MC, MF)
posts, tape = [], []
R = 2.7
corners = [(-R, -R), (R, -R), (R, R), (-R, R)]
for i in range(4):
    (ax, ay), (bx, by) = corners[i], corners[(i + 1) % 4]
    for t in (0.0, 0.5):
        px, py = ax + (bx - ax) * t, ay + (by - ay) * t
        posts.append(box(px - 0.06, px + 0.06, py - 0.06, py + 0.06, 0, 1.15))
    for z in (0.62, 1.0):
        if ax == bx:
            tape.append(box(ax - 0.01, ax + 0.01, min(ay, by), max(ay, by), z, z + 0.07))
        else:
            tape.append(box(min(ax, bx), max(ax, bx), ay - 0.01, ay + 0.01, z, z + 0.07))
obj("MineShaft_TapePosts", posts, "dark_metal", MC, MF)
obj("MineShaft_HazardTape", tape, "hazard", MC, MF)
obj("MineShaft_WarningSign", [box(-0.45, 0.45, -R - 0.08, -R - 0.065, 0.55, 1.05)], "sign_paint", MC, MF)
obj("MineShaft_WarningSign_Stripe_NoCol", [box(-0.45, 0.45, -R - 0.085, -R - 0.08, 0.92, 1.0)], "hazard", MC, MF)
lamps = []
for i, (lx, ly) in enumerate(((-1.9, -1.9), (1.9, 1.9))):
    obj(f"MineShaft_WarningLight_{i + 1:02d}_Post", [box(lx - 0.08, lx + 0.08, ly - 0.08, ly + 0.08, 0.42, 2.45)], "dark_metal", MC, MF)
    obj(f"MineShaft_WarningLight_{i + 1:02d}_Lamp", [cylz(lx, ly, 2.45, 2.7, 0.13, 8)], "amber", MC, MF)
    light(f"Light_MineShaft_Warning_{i + 1:02d}", MF, (lx, ly, 2.95), 90, (1.0, 0.45, 0.12), radius=0.1)
obj("MineShaft_Headframe_Beacon", [cylz(0, 0, 4.4, 4.6, 0.1, 8)], "amber", MC, MF)

# ---------------------------------------------------------------- locked foreman's office shack
FC = "Foreman_Office"
collection(FC, bpy.data.collections["Hollowfront_Outpost"])
FF = Frame((8.5, 12.6, 0.0), 0)             # door on the south face (-y)
HEXF = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
obj("ForemanOffice_Body", [([(-1.6, -1.3, 0), (1.6, -1.3, 0), (1.6, 1.3, 0), (-1.6, 1.3, 0),
                             (-1.6, -1.3, 2.72), (1.6, -1.3, 2.72), (1.6, 1.3, 2.5), (-1.6, 1.3, 2.5)], HEXF)],
    "ash_grey_dark", FC, FF, rusty=True)
obj("ForemanOffice_Roof", [([(-1.85, -1.6, 2.745), (1.85, -1.6, 2.745), (1.85, 1.55, 2.5), (-1.85, 1.55, 2.5),
                             (-1.85, -1.6, 2.825), (1.85, -1.6, 2.825), (1.85, 1.55, 2.58), (-1.85, 1.55, 2.58)], HEXF)], "rust", FC, FF)
obj("ForemanOffice_Door", [box(-1.05, -0.15, -1.36, -1.3, 0.15, 2.15)], "wood_dark", FC, FF)
obj("ForemanOffice_Door_Bar", [box(-1.15, -0.05, -1.42, -1.36, 1.05, 1.17)], "dark_metal", FC, FF, rusty=True)
obj("ForemanOffice_Padlock", [box(-0.35, -0.2, -1.47, -1.42, 0.95, 1.12)], "hazard", FC, FF)
obj("ForemanOffice_Window", [box(0.35, 1.25, -1.33, -1.3, 1.25, 1.95)], "glass_dark", FC, FF)
obj("ForemanOffice_WindowBars", [box(0.35 + 0.18 * k, 0.39 + 0.18 * k, -1.36, -1.33, 1.25, 1.95) for k in range(6)], "dark_metal", FC, FF)
obj("ForemanOffice_Sign", [box(-1.0, -0.2, -1.33, -1.3, 2.2, 2.42)], "sign_paint", FC, FF)
obj("ForemanOffice_Step", [box(-1.15, -0.05, -1.75, -1.3, 0, 0.15)], "concrete", FC, FF)
obj("ForemanOffice_AC_Unit", [box(1.62, 1.95, -0.5, 0.4, 1.4, 2.0)], "ash_grey", FC, FF, rusty=True)

finish()
