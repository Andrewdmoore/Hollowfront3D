## The Last Light: cantina in the Ashfall Station social district (the annex from ashfall_expand.py).
## Corridor D runs from the Hub's NNE face (72 deg) to the bar's south-west corner; the bar's exterior door opens
## north onto a covered patio with string lights and a fire pit. Bar frame BF: origin at the bar centre, local +y
## along the district axis (72 deg), so the bar spans x -9..9, y -6..6 (walls 0.3 m, 4 m high).
## Run after ashfall_expand.py on hollowfront_outpost.blend.
## The bar, patio and their lights / NPC empties are superseded by last_light_cantina.py, which clears and rebuilds them
## (it keeps the Hub opening and corridor D from here). Re-running this script brings the old boxy bar back.
import math, random
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
D = math.radians
rng = random.Random(7)
sc = bpy.context.scene
assert sc.get("ashfall_expanded"), "run ashfall_expand.py first"

ROOT = bpy.data.collections["Hollowfront_Outpost"]
SD = collection("Social_District", ROOT)
BAR = "Last_Light"; INT = "Last_Light_Interior"; PAT = "Last_Light_Patio"
collection(BAR, SD); collection(INT, SD); collection(PAT, SD)

AX = Frame((0, 0, 0), D(-18))                   # district axis
HUB_APOTHEM = 4.2 * math.cos(D(18))
BAR_V0 = 23.0                                   # bar's south (corridor-side) outer wall, along the axis
BF = Frame(AX.at(7.0, BAR_V0 + 6.0), D(-18))
WH, WT = 4.0, 0.3                               # wall height / thickness
XI, YI = 9.0 - WT, 6.0 - WT                     # interior half extents


def cyly(y0, y1, x, z, r, seg=10, r1=None):
    """Cylinder along Y."""
    return rotz(cylx(y0, y1, -x, z, r, seg, r1), math.pi / 2)


def spot_aim(ob, target):
    d = (Vector(target) - ob.location).normalized()
    ob.rotation_euler = Vector((0, 0, -1)).rotation_difference(d).to_euler()


def text_obj(name, body, size, tone, coll, frame, at, n, extrude=0.015, up=(0, 0, 1)):
    """Flat text mesh facing n (reading direction = up x n), centred at frame-local `at`."""
    remove(name)
    cu = bpy.data.curves.new(name + "_crv", "FONT")
    cu.body = body; cu.size = size; cu.extrude = extrude
    cu.align_x = "CENTER"; cu.align_y = "CENTER"
    tmp = bpy.data.objects.new(name + "_tmp", cu)
    bpy.context.scene.collection.objects.link(tmp)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp); bpy.data.curves.remove(cu)
    n = Vector(n).normalized(); u = Vector(up).normalized(); r = u.cross(n)
    M = Matrix(((r.x, u.x, n.x, 0), (r.y, u.y, n.y, 0), (r.z, u.z, n.z, 0), (0, 0, 0, 1)))
    me.transform(M); me.name = name
    ob = bpy.data.objects.new(name, me)
    ob.location = frame.at(*at); ob.rotation_euler = (0, 0, frame.yaw)
    ob["atlas_tone"] = tone
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


# ======================================================================= Hub: open the NNE face (copy of the NW opening)
hw = bpy.data.objects["Hub_Walls"]
bm = bmesh.new(); bm.from_mesh(hw.data)
def fang(f):
    c = f.calc_center_median()
    return math.degrees(math.atan2(c.y, c.x))
kill = [f for f in bm.faces if 54.5 < fang(f) < 89.5]
src = [f for f in bm.faces if 126.5 < fang(f) < 161.5]
if kill and src and not hw.get("opened_72"):
    dup = bmesh.ops.duplicate(bm, geom=src)
    nv = [g for g in dup["geom"] if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.rotate(bm, verts=nv, cent=(0, 0, 0), matrix=Matrix.Rotation(D(-72), 3, "Z"))
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    bm.to_mesh(hw.data); hw["opened_72"] = True
bm.free()
map_object(hw)
for n in ("Hub_Window_03", "Concourse_Bench_02", "Concourse_Bench_02_Frame"):
    remove(n)
sc["ashfall_new_objects"] = [n for n in sc.get("ashfall_new_objects", []) if bpy.data.objects.get(n)]

# ======================================================================= Corridor D (same build as corridor A, stretched)
CF = Frame(AX.at(0, HUB_APOTHEM), D(72))
LC = BAR_V0 - HUB_APOTHEM
LA = 8.81
for o in [ob for ob in bpy.data.objects if ob.name.startswith("Corridor_A_")]:
    part = o.name[len("Corridor_A_"):]
    name = "Corridor_D_" + part
    remove(name)
    me = o.data.copy(); me.name = name
    if part in ("FloorPanels", "CeilingLights"):
        # repeat the first tile along the new length
        vs = [v.co.copy() for v in me.vertices]
        chunk = 8
        tiles = [vs[i:i + chunk] for i in range(0, len(vs), chunk)]
        tiles.sort(key=lambda t: min(p.x for p in t))
        t0 = tiles[0]; x0 = min(p.x for p in t0)
        pitch = min(p.x for p in tiles[1]) - x0
        faces = [tuple(i for i in p.vertices) for p in o.data.polygons if all(i < chunk for i in p.vertices)]
        if part == "FloorPanels":
            span = LC - 2 * x0
            cnt = max(1, round(span / pitch)); sx = (span / cnt) / pitch
            src_t = [Vector((x0 + (p.x - x0) * sx, p.y, p.z)) for p in t0]; step = span / cnt
        else:
            sl = max(p.x for p in t0) - x0
            cnt = int((LC - 2 * x0 - sl) // pitch) + 1; src_t = t0; step = pitch
        verts, fcs = [], []
        for k in range(cnt):
            off = len(verts)
            verts += [(p.x + k * step, p.y, p.z) for p in src_t]
            fcs += [tuple(i + off for i in f) for f in faces]
        me = bpy.data.meshes.new(name); me.from_pydata(verts, [], fcs); me.update()
    else:
        for v in me.vertices:
            if v.co.x > LA / 2:
                v.co.x += LC - LA
    ob = bpy.data.objects.new(name, me)
    ob.location = CF.at(0, 0); ob.rotation_euler = (0, 0, CF.yaw)
    for k in o.keys():
        ob[k] = o[k]
    collection("Walkways").objects.link(ob)
    NEW.append(name)
for i in range(6):
    x = 1.4 + i * (LC - 2.8) / 5
    light(f"Light_Corridor_D_{i + 1:02d}", CF, (x, 0, 2.8), 70.0, (0.55, 0.9, 1.0), radius=0.25)

# ======================================================================= shell
def wall_run(name, axis, c, a0, a1, openings, tone="ash_grey", t0=None, t1=None, z1=WH):
    """Wall along `axis` ('x' or 'y') at constant other-coordinate band [t0, t1], from a0 to a1, with
    openings [(b0, b1, z_top)] cut out (lintel above each)."""
    parts = []
    cuts = sorted(openings)
    s = a0
    def piece(p0, p1, z0, zz1):
        if axis == "x":
            return box(p0, p1, t0, t1, z0, zz1)
        return box(t0, t1, p0, p1, z0, zz1)
    for b0, b1, zt in cuts:
        if b0 > s:
            parts.append(piece(s, b0, 0, z1))
        parts.append(piece(b0, b1, zt, z1))
        s = b1
    if a1 > s:
        parts.append(piece(s, a1, 0, z1))
    return obj(name, parts, tone, BAR, BF)

COR_U = 0.0 - 7.0                               # corridor centre in bar x
wall_run("LastLight_Wall_S", "x", 0, -9.0, 9.0, [(COR_U - 1.1, COR_U + 1.1, 3.08)], t0=-6.0, t1=-YI)
DOOR_X = 1.0
wall_run("LastLight_Wall_N", "x", 0, -9.0, 9.0, [(DOOR_X - 1.0, DOOR_X + 1.0, 2.7)], t0=YI, t1=6.0)
wall_run("LastLight_Wall_E", "y", 0, -YI, YI, [], t0=XI, t1=9.0)
wall_run("LastLight_Wall_W", "y", 0, -YI, YI, [], t0=-9.0, t1=-XI)
obj("LastLight_Floor", [box(-XI, XI, -YI, YI, 0.0, 0.1)], "wood", BAR, BF)
obj("LastLight_Floor_Thresholds", [box(COR_U - 1.1, COR_U + 1.1, -6.0, -YI, 0.0, 0.1),
                                   box(DOOR_X - 1.0, DOOR_X + 1.0, YI, 6.0, 0.0, 0.1)], "floor_metal", BAR, BF)
obj("LastLight_Ceiling", [box(-9.0, 9.0, -6.0, 6.0, WH - 0.3, WH)], "dark_metal", BAR, BF)
obj("LastLight_RoofTrim", [box(-9.1, 9.1, -6.1, 6.1, WH, WH + 0.1)], "dark_metal", BAR, BF)
obj("LastLight_Skirt", [box(-9.06, 9.06, -6.06, -6.0, 0, 0.24), box(-9.06, 9.06, 6.0, 6.06, 0, 0.24),
                        box(-9.06, -9.0, -6.0, 6.0, 0, 0.24), box(9.0, 9.06, -6.0, 6.0, 0, 0.24)], "dark_metal", BAR, BF)
# facade: amber band under the trim, windows (east + flanking the door)
obj("LastLight_Facade_Strip_NoCol", [box(-9.03, 9.03, -6.03, -6.0, 3.55, 3.63), box(-9.03, 9.03, 6.0, 6.03, 3.55, 3.63),
                                     box(-9.03, -9.0, -6.0, 6.0, 3.55, 3.63), box(9.0, 9.03, -6.0, 6.0, 3.55, 3.63)],
    "amber", BAR, BF)
wins, frames = [], []
for y in (-3.6, -1.2, 1.2, 3.6):
    wins.append(box(9.0, 9.04, y - 0.6, y + 0.6, 1.3, 2.4))
    frames += [box(9.0, 9.08, y - 0.68, y + 0.68, 1.22, 1.3), box(9.0, 9.08, y - 0.68, y + 0.68, 2.4, 2.48),
               box(9.0, 9.08, y - 0.68, y - 0.6, 1.3, 2.4), box(9.0, 9.08, y + 0.6, y + 0.68, 1.3, 2.4)]
for x in (-5.6, -3.5, 4.6, 7.2):
    wins.append(box(x - 0.6, x + 0.6, 6.0, 6.04, 1.3, 2.4))
    frames += [box(x - 0.68, x + 0.68, 6.0, 6.08, 1.22, 1.3), box(x - 0.68, x + 0.68, 6.0, 6.08, 2.4, 2.48),
               box(x - 0.68, x - 0.6, 6.0, 6.08, 1.3, 2.4), box(x + 0.6, x + 0.68, 6.0, 6.08, 1.3, 2.4)]
obj("LastLight_Windows", wins, "glass_dark", BAR, BF)
obj("LastLight_WindowFrames", frames, "dark_metal", BAR, BF)
# rooftop: AC box + the "last light" lantern beacon
obj("LastLight_Roof_AC", [box(-6.5, -4.7, -3.5, -2.2, WH + 0.1, WH + 0.9)], "concrete", BAR, BF)
obj("LastLight_Roof_AC_Fan", [cylz(-5.6, -2.85, WH + 0.9, WH + 0.95, 0.5, 10)], "dark_metal", BAR, BF)
obj("LastLight_Beacon_Mast", [cylz(6.5, -3.5, WH + 0.1, WH + 1.6, 0.08, 6), box(6.2, 6.8, -3.8, -3.2, WH + 0.1, WH + 0.2)],
    "dark_metal", BAR, BF)
obj("LastLight_Beacon_Lamp", [cylz(6.5, -3.5, WH + 1.6, WH + 2.0, 0.17, 8), cylz(6.5, -3.5, WH + 2.0, WH + 2.1, 0.2, 8, 0.08)],
    "amber", BAR, BF)
light("Light_LastLight_Beacon", BF, (6.5, -3.5, WH + 1.85), 90.0, (1.0, 0.6, 0.25), radius=0.2)

# exterior door (same assembly as the building doors; panel slid open), its light, the neon sign
for part in ("Frame", "Panel", "Track", "Light"):
    src_o = bpy.data.objects[f"Building_C_Door_{part}"]
    name = f"LastLight_Door_{part}"
    remove(name)
    ob = bpy.data.objects.new(name, src_o.data.copy()); ob.data.name = name
    ob.location = BF.at(DOOR_X, 6.0, 0); ob.rotation_euler = (0, 0, BF.yaw)
    ob["atlas_tone"] = src_o["atlas_tone"]
    collection(BAR).objects.link(ob); NEW.append(name)
# a downward spot: Godot lamps cast no shadows, so an omni here would leak through the wall onto the bar ceiling
dc = light("Light_LastLight_Door_Cyan", BF, (DOOR_X, 6.35, 3.0), 40.0, (0.3, 0.9, 1.0), kind="SPOT", radius=0.1)
dc.data.spot_size = D(120); dc.data.spot_blend = 0.85
spot_aim(dc, BF.at(DOOR_X, 6.35, 0.0))
SZ0, SZ1 = 3.62, 4.62
txt = text_obj("LastLight_Sign_Text_NoCol", "THE LAST LIGHT", 0.58, "amber", BAR, BF, (DOOR_X, 6.14, (SZ0 + SZ1) / 2), (0, 1, 0))
tw = max(v.co.x for v in txt.data.vertices) - min(v.co.x for v in txt.data.vertices)
SX0, SX1 = DOOR_X - tw / 2 - 0.35, DOOR_X + tw / 2 + 0.35
obj("LastLight_Sign_Board", [box(SX0, SX1, 6.0, 6.1, SZ0, SZ1), box(SX0 + 0.3, SX0 + 0.42, 5.7, 6.0, SZ0, WH + 0.1),
                             box(SX1 - 0.42, SX1 - 0.3, 5.7, 6.0, SZ0, WH + 0.1)], "dark_metal", BAR, BF)
tube = [box(SX0, SX1, 6.1, 6.14, SZ0 + 0.02, SZ0 + 0.05), box(SX0, SX1, 6.1, 6.14, SZ1 - 0.05, SZ1 - 0.02),
        box(SX0, SX0 + 0.03, 6.1, 6.14, SZ0 + 0.02, SZ1 - 0.02), box(SX1 - 0.03, SX1, 6.1, 6.14, SZ0 + 0.02, SZ1 - 0.02)]
obj("LastLight_Sign_Tube_NoCol", tube, "cyan", BAR, BF)
light("Light_LastLight_Sign", BF, (DOOR_X, 6.9, 4.0), 45.0, (1.0, 0.62, 0.28), radius=0.6)

# ======================================================================= interior
# wainscot + amber cove strip
wain = [box(-XI, XI, YI - 0.03, YI, 0.1, 1.1), box(-XI, -XI + 0.03, -YI, YI, 0.1, 1.1), box(-XI, XI, -YI, -YI + 0.03, 0.1, 1.1)]
obj("LastLight_Wainscot", [box(-XI, DOOR_X - 1.0, YI - 0.03, YI, 0.1, 1.1), box(DOOR_X + 1.0, XI, YI - 0.03, YI, 0.1, 1.1),
                           box(-XI, -XI + 0.03, -YI, YI, 0.1, 1.1),
                           box(-XI, COR_U - 1.1, -YI, -YI + 0.03, 0.1, 1.1), box(COR_U + 1.1, XI, -YI, -YI + 0.03, 0.1, 1.1)],
    "wood", INT, BF)
obj("LastLight_CoveStrip_NoCol", [box(-XI, XI, YI - 0.04, YI, 3.45, 3.5), box(-XI, XI, -YI, -YI + 0.04, 3.45, 3.5),
                                   box(-XI, -XI + 0.04, -YI, YI, 3.45, 3.5), box(XI - 0.04, XI, -YI, YI, 3.45, 3.5)], "amber", INT, BF)

# --- bar counter (east), back-bar with glowing bottles, stools, bartender
CY0, CY1 = -4.7, 1.6
obj("LastLight_Counter", [box(5.1, 5.7, CY0, CY1, 0.1, 1.05)], "wood_dark", INT, BF)
obj("LastLight_Counter_Top", [box(4.9, 5.8, CY0 - 0.1, CY1 + 0.1, 1.05, 1.12)], "wood", INT, BF)
obj("LastLight_Counter_Neon_NoCol", [box(5.07, 5.1, CY0, CY1, 0.18, 0.23), box(4.88, 4.9, CY0 - 0.1, CY1 + 0.1, 1.06, 1.1)],
    "cyan", INT, BF)
obj("LastLight_Counter_FootRail", [cyly(CY0 + 0.1, CY1 - 0.1, 4.98, 0.25, 0.025, 6)], "dark_metal", INT, BF)
taps = [cylz(5.55, y, 1.12, 1.45, 0.03, 6) for y in (-2.2, -1.9, -1.6)] + [box(5.3, 5.6, -2.3, -1.5, 1.4, 1.48)]
obj("LastLight_Counter_Taps", taps, "dark_metal", INT, BF)
glasses = [cylz(5.0 + rng.uniform(0, 0.35), y, 1.12, 1.26, 0.035, 6) for y in (-4.1, -3.3, -0.4, 0.9, 1.3)]
obj("LastLight_Counter_Glasses_NoCol", glasses, "glass_dark", INT, BF)
# back bar
BB0, BB1 = -4.5, 1.4
obj("LastLight_BackBar", [box(8.2, 8.7, BB0, BB1, 0.1, 1.0), box(8.6, 8.7, BB0, BB1, 1.0, 2.75),
                          box(8.2, 8.7, BB0, BB0 + 0.06, 1.0, 2.75), box(8.2, 8.7, BB1 - 0.06, BB1, 1.0, 2.75)], "wood_dark", INT, BF)
SHELVES = (1.25, 1.75, 2.25)
obj("LastLight_BackBar_Shelves", [box(8.25, 8.6, BB0 + 0.06, BB1 - 0.06, z - 0.04, z) for z in SHELVES + (2.71,)], "wood", INT, BF)
obj("LastLight_BackBar_Glow_NoCol", [box(8.57, 8.6, BB0 + 0.1, BB1 - 0.1, z + 0.02, z + 0.06) for z in SHELVES], "cyan", INT, BF)
obj("LastLight_BackBar_CabinetDoors", [box(8.17, 8.2, y, y + 0.95, 0.18, 0.95) for y in (-4.4, -3.4, -2.4, -1.4, -0.4, 0.4)],
    "dark_metal", INT, BF)
bottles = {"amber": [], "cyan": [], "coolant": [], "bulb": []}
for z in (1.0,) + SHELVES:
    if z == 1.0:
        continue
    y = BB0 + 0.2
    while y < BB1 - 0.2:
        h = rng.uniform(0.22, 0.34); r = rng.uniform(0.032, 0.045); x = rng.uniform(8.33, 8.47)
        tone = rng.choice(["amber", "amber", "cyan", "coolant", "bulb"])
        bottles[tone] += [cylz(x, y, z, z + h, r, 6), cylz(x, y, z + h, z + h + 0.09, r * 0.35, 6)]
        y += rng.uniform(0.11, 0.17)
for tone, parts in bottles.items():
    obj(f"LastLight_Bottles_{tone.capitalize()}_NoCol", parts, tone, INT, BF)
for i, y in enumerate([CY0 + 0.6 + k * (CY1 - CY0 - 1.2) / 5 for k in range(6)]):
    obj(f"LastLight_Stool_{i + 1:02d}", [cylz(0, 0, 0.1, 0.13, 0.2, 10), cylz(0, 0, 0.13, 0.76, 0.035, 6)], "dark_metal", INT, BF, (4.4, y, 0))
    obj(f"LastLight_Stool_{i + 1:02d}_Seat", [cylz(0, 0, 0.76, 0.84, 0.2, 10)], "rust", INT, BF, (4.4, y, 0))
empty("NPC_Bartender", BF, (7.1, -1.6, 0.1), D(90))
nb = bpy.data.objects["NPC_Bartender"]; nb["spawn_kind"] = "npc"; nb["role"] = "bartender"

# --- booths: four along the west wall, one on the north wall
def booth(k, cx, cy, yaw):
    """Booth with its table against the wall: local -x = wall, benches at +-y."""
    f = Frame(BF.at(cx, cy, 0), BF.yaw + yaw)
    seats, frame_ = [], []
    for s in (-1, 1):
        y0, y1 = sorted((s * 0.52, s * 0.98))
        frame_ += [box(0.0, 1.75, y0, y1, 0.1, 0.4)]
        seats += [box(0.0, 1.7, y0, y1, 0.4, 0.5)]
        b0, b1 = sorted((s * 0.86, s * 0.98))
        seats += [box(0.0, 1.7, b0, b1, 0.5, 1.15)]
        frame_ += [box(0.0, 1.75, b0 - 0.02, b1 + 0.02, 1.15, 1.22)]
    obj(f"LastLight_Booth_{k:02d}_Frame", frame_, "wood_dark", INT, f)
    obj(f"LastLight_Booth_{k:02d}_Seats", seats, "rust", INT, f)
    obj(f"LastLight_Booth_{k:02d}_Table", [box(0.0, 1.45, -0.4, 0.4, 0.72, 0.77), box(0.55, 0.75, -0.08, 0.08, 0.1, 0.72),
                                           box(0.3, 1.0, -0.25, 0.25, 0.1, 0.13)], "wood", INT, f)
    obj(f"LastLight_Booth_{k:02d}_Lamp_NoCol", [cylz(0.8, 0, 1.75, 1.95, 0.22, 8, 0.07), box(0.79, 0.81, -0.01, 0.01, 1.95, WH - 0.3)],
        "amber", INT, f)
    light(f"Light_LastLight_Booth_{k:02d}", f, (0.8, 0, 1.65), 22.0, (1.0, 0.62, 0.3), radius=0.15)
for k, y in enumerate((-2.6, -0.2, 2.2, 4.6)):
    booth(k + 1, -XI, y, 0.0)
booth(5, -4.5, YI, D(-90))

# --- stage corner (north-east) with the speaker stack
obj("LastLight_Stage", [box(5.6, XI, 2.6, YI, 0.1, 0.4)], "wood_dark", INT, BF)
obj("LastLight_Stage_Edge_NoCol", [box(5.6, XI, 2.58, 2.6, 0.3, 0.34), box(5.58, 5.6, 2.6, YI, 0.3, 0.34)], "amber", INT, BF)
obj("LastLight_Stage_Backdrop", [box(XI - 0.08, XI, 2.7, YI - 0.05, 0.4, 3.2), box(5.7, XI - 0.05, YI - 0.08, YI, 0.4, 3.2)], "olive", INT, BF)
SF = Frame(BF.at(7.95, 4.95, 0), BF.yaw + D(-45))
obj("LastLight_Stage_SpeakerStack", [box(-0.4, 0.4, -0.35, 0.35, 0.4, 1.05), box(-0.36, 0.36, -0.32, 0.32, 1.05, 1.62),
                                     box(-0.3, 0.3, -0.28, 0.28, 1.62, 2.02)], "dark_metal", INT, SF)
cones = [cyly(-0.38 + (0.03 if z > 1.5 else 0), -0.34 + (0.03 if z > 1.5 else 0), x, z, r, 10) for x, z, r in
         ((-0.18, 0.72, 0.15), (0.18, 0.72, 0.15), (0.0, 1.33, 0.2), (-0.12, 1.82, 0.08), (0.12, 1.82, 0.08))]
obj("LastLight_Stage_SpeakerCones_NoCol", cones, "ash_grey_dark", INT, SF)
obj("LastLight_Stage_Monitor", [rotx(box(-0.35, 0.35, -0.22, 0.22, 0.0, 0.32), D(-25))], "dark_metal", INT,
    Frame(BF.at(6.2, 3.1, 0.4), BF.yaw + D(45)))
obj("LastLight_Stage_MicStand", [cylz(0, 0, 0.4, 0.43, 0.16, 8), cylz(0, 0, 0.43, 1.55, 0.015, 6),
                                 xform(cylx(0, 0.35, 0, 1.55, 0.012, 6), Matrix.Rotation(D(-20), 4, "Y"))], "dark_metal", INT,
    Frame(BF.at(7.0, 4.1, 0), BF.yaw + D(-135)))
obj("LastLight_Stage_AmpCrate", [box(-0.35, 0.35, -0.25, 0.25, 0.4, 0.9)], "olive", INT, Frame(BF.at(8.2, 3.3, 0), BF.yaw))
empty("LastLight_Stage_PerformerSpot", BF, (7.1, 4.4, 0.4), D(135), coll=INT, kind="SINGLE_ARROW")

# --- holo-game table
HX, HY = 1.2, -0.3
obj("LastLight_HoloTable", [cylz(HX, HY, 0.1, 0.18, 0.7, 6), cylz(HX, HY, 0.18, 0.86, 0.45, 6, 0.75)], "dark_metal", INT, BF)
obj("LastLight_HoloTable_Top", [cylz(HX, HY, 0.86, 0.9, 0.8, 6)], "glass_dark", INT, BF)
obj("LastLight_HoloTable_Rim_NoCol", [ring(HX, HY, 0.88, 0.92, 0.74, 0.82, 6)], "cyan", INT, BF)
holo = [cylz(HX, HY, 0.93, 0.94, 0.62, 6)]
for k in range(7):
    a = k * 2 * math.pi / 7 + 0.4; rr = rng.uniform(0.15, 0.5)
    hx, hy = HX + rr * math.cos(a), HY + rr * math.sin(a)
    holo.append(cylz(hx, hy, 0.95, 0.95 + rng.uniform(0.08, 0.35), 0.05, 4))
holo.append(ring(HX, HY, 1.35, 1.37, 0.18, 0.22, 12))
obj("LastLight_HoloTable_Hologram_NoCol", holo, "cyan", INT, BF)
light("Light_LastLight_Holo", BF, (HX, HY, 1.4), 30.0, (0.3, 0.85, 1.0), radius=0.3)

# --- standing tables
for k, (x, y) in enumerate(((-3.8, -1.0), (-1.4, 2.6), (3.0, -3.4))):
    obj(f"LastLight_StandTable_{k + 1:02d}", [cylz(0, 0, 0.1, 0.13, 0.28, 10), cylz(0, 0, 0.13, 1.04, 0.04, 6)], "dark_metal", INT, BF, (x, y, 0))
    obj(f"LastLight_StandTable_{k + 1:02d}_Top", [cylz(0, 0, 1.04, 1.09, 0.38, 12)], "wood", INT, BF, (x, y, 0))

# --- dartboard target wall (south wall, east of the corridor door)
DWF = Frame(BF.at(-2.5, -YI, 0), BF.yaw)
obj("LastLight_Darts_Backboard", [box(-1.5, 1.5, 0.0, 0.06, 0.9, 2.5)], "wood_dark", INT, DWF)
boards, rings_r, bull = [], [], []
for x in (-0.75, 0.75):
    tf = Matrix.Translation((x, 0.06, 1.73)) @ Matrix.Rotation(D(-90), 4, "X")
    boards.append(xform(cylz(0, 0, 0.0, 0.04, 0.24, 20), tf))
    rings_r += [xform(ring(0, 0, 0.04, 0.05, 0.17, 0.2, 20), tf), xform(ring(0, 0, 0.04, 0.05, 0.1, 0.12, 20), tf)]
    bull.append(xform(cylz(0, 0, 0.04, 0.055, 0.03, 8), tf))
obj("LastLight_Darts_Boards", boards, "dark_metal", INT, DWF)
obj("LastLight_Darts_Rings_NoCol", rings_r, "sign_paint", INT, DWF)
obj("LastLight_Darts_Bulls_NoCol", bull, "hazard", INT, DWF)
obj("LastLight_Darts_Score_NoCol", [box(-0.3, 0.3, 0.06, 0.09, 1.55, 2.0)], "screen", INT, DWF)
obj("LastLight_Darts_ThrowLine_NoCol", [box(-1.4, 1.4, 2.35, 2.42, 0.1, 0.11)], "hazard", INT, DWF)
dl = light("Light_LastLight_Darts", DWF, (0, 0.9, 3.2), 25.0, (1.0, 0.8, 0.55), kind="SPOT", radius=0.2)
dl.data.spot_size = D(80); dl.data.spot_blend = 0.7
spot_aim(dl, DWF.at(0, 0.0, 1.6))

# --- jukebox (north wall, between booth 5 and the door)
JF = Frame(BF.at(-2.0, YI - 0.32, 0), BF.yaw + D(180))           # local +y faces the room
obj("LastLight_Jukebox", [box(-0.45, 0.45, -0.3, 0.3, 0.1, 1.35), cyly(-0.3, 0.3, 0, 1.35, 0.45, 12)], "wood_dark", INT, JF)
obj("LastLight_Jukebox_Glow_NoCol", [box(-0.4, -0.32, 0.3, 0.33, 0.25, 1.4), box(0.32, 0.4, 0.3, 0.33, 0.25, 1.4),
                                     box(-0.3, 0.3, 0.3, 0.33, 1.42, 1.5)], "amber", INT, JF)
obj("LastLight_Jukebox_Panel_NoCol", [box(-0.28, 0.28, 0.3, 0.32, 0.35, 0.95)], "cyan", INT, JF)
obj("LastLight_Jukebox_Window", [box(-0.28, 0.28, 0.3, 0.32, 1.0, 1.3)], "glass_dark", INT, JF)
light("Light_LastLight_Jukebox", JF, (0, 0.7, 1.1), 15.0, (1.0, 0.6, 0.25), radius=0.2)

# --- interior name sign above the back-bar
text_obj("LastLight_BackBar_Sign_NoCol", "THE LAST LIGHT", 0.3, "cyan", INT, BF, (XI - 0.02, (BB0 + BB1) / 2, 3.1), (-1, 0, 0))

# --- mood lighting
# the ceiling lights are wide downward spots: soft pools on the floor and counter, no hot spot smeared on the ceiling
for name, at, e, col in [("Light_LastLight_Bar_01", (5.4, -3.2, 3.2), 45.0, (1.0, 0.62, 0.3)),
                         ("Light_LastLight_Bar_02", (5.4, 0.1, 3.2), 45.0, (1.0, 0.62, 0.3)),
                         ("Light_LastLight_Fill", (-1.0, 0.0, 3.4), 80.0, (1.0, 0.72, 0.5)),
                         ("Light_LastLight_Fill_Cyan", (-6.5, 0.0, 3.3), 25.0, (0.35, 0.8, 1.0))]:
    pool = light(name, BF, at, e, col, kind="SPOT", radius=0.3)
    pool.data.spot_size = D(120); pool.data.spot_blend = 0.85
    spot_aim(pool, BF.at(at[0], at[1], 0.0))
light("Light_LastLight_BackBar_Cyan", BF, (7.9, -1.6, 1.6), 35.0, (0.3, 0.85, 1.0), radius=0.4)
sp = light("Light_LastLight_Stage_Spot", BF, (4.6, 1.8, 3.6), 220.0, (0.35, 0.85, 1.0), kind="SPOT", radius=0.15)
sp.data.spot_size = D(45); sp.data.spot_blend = 0.4
spot_aim(sp, BF.at(7.1, 4.3, 0.6))
sa = light("Light_LastLight_Stage_Amber", BF, (8.0, 3.2, 2.9), 30.0, (1.0, 0.55, 0.2), kind="SPOT", radius=0.3)
sa.data.spot_size = D(120); sa.data.spot_blend = 0.85
spot_aim(sa, BF.at(8.0, 3.2, 0.0))

# --- patrons
for k, (x, y, yaw) in enumerate(((-1.4, 2.0, D(0)), (3.9, -2.6, D(-90)), (1.2, -1.45, D(0)))):
    e = empty(f"NPC_Patron_{k + 1:02d}", BF, (x, y, 0.1), yaw)
    e["spawn_kind"] = "npc"; e["role"] = "patron"

# ======================================================================= patio (north of the bar)
PY0, PY1, PX0, PX1 = 6.0, 17.4, -7.0, 9.0
obj("LastLight_Patio_Deck", [box(PX0, PX1, PY0, PY1, 0.0, 0.12)], "wood", PAT, BF)
obj("LastLight_Patio_Deck_Edge", [box(PX0 - 0.06, PX1 + 0.06, PY1, PY1 + 0.06, 0.0, 0.12), box(PX0 - 0.06, PX0, PY0, PY1, 0.0, 0.12),
                                  box(PX1, PX1 + 0.06, PY0, PY1, 0.0, 0.12)], "dark_metal", PAT, BF)
# two lean-to canopies off the bar wall, leaving the door bay (and the sign) open to the sky
CAN_Y1, Z_WALL, Z_EDGE = 12.2, 3.45, 2.85
def canopy(name, x0, x1):
    sheet = [(x0, PY0, Z_WALL), (x1, PY0, Z_WALL), (x1, CAN_Y1, Z_EDGE), (x0, CAN_Y1, Z_EDGE),
             (x0, PY0, Z_WALL + 0.06), (x1, PY0, Z_WALL + 0.06), (x1, CAN_Y1, Z_EDGE + 0.06), (x0, CAN_Y1, Z_EDGE + 0.06)]
    fc = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    obj(name + "_Roof", [(sheet, fc)], "rust", PAT, BF)
    posts, beams = [], []
    for x in (x0 + 0.2, x1 - 0.2):
        posts.append(box(x - 0.08, x + 0.08, CAN_Y1 - 0.38, CAN_Y1 - 0.22, 0.12, Z_EDGE))
    beams.append(box(x0, x1, CAN_Y1 - 0.4, CAN_Y1 - 0.2, Z_EDGE - 0.12, Z_EDGE + 0.02))
    beams.append(box(x0, x1, PY0, PY0 + 0.2, Z_WALL - 0.14, Z_WALL))
    obj(name + "_Posts", posts, "dark_metal", PAT, BF)
    obj(name + "_Beams", beams, "dark_metal", PAT, BF)
    return (x0 + 0.2, CAN_Y1 - 0.3), (x1 - 0.2, CAN_Y1 - 0.3)
WPOST = canopy("LastLight_Patio_CanopyW", PX0, DOOR_X - 1.6)
EPOST = canopy("LastLight_Patio_CanopyE", DOOR_X + 1.6, PX1)

def patio_table(k, x, y, n_chairs, a0):
    obj(f"LastLight_Patio_Table_{k:02d}", [cylz(0, 0, 0.12, 0.15, 0.3, 10), cylz(0, 0, 0.15, 0.74, 0.05, 6)], "dark_metal", PAT, BF, (x, y, 0))
    obj(f"LastLight_Patio_Table_{k:02d}_Top", [cylz(0, 0, 0.74, 0.79, 0.55, 12)], "wood", PAT, BF, (x, y, 0))
    for j in range(n_chairs):
        a = a0 + j * 2 * math.pi / n_chairs
        cf = Frame(BF.at(x + 0.95 * math.cos(a), y + 0.95 * math.sin(a), 0), BF.yaw + a - math.pi / 2)   # back away from the table
        obj(f"LastLight_Patio_Table_{k:02d}_Chair_{j + 1}", [box(-0.22, 0.22, -0.2, 0.2, 0.42, 0.47),
            box(-0.22, 0.22, 0.17, 0.22, 0.47, 0.95)] + [cylz(sx * 0.18, sy * 0.16, 0.12, 0.42, 0.025, 4) for sx in (-1, 1) for sy in (-1, 1)],
            "dark_metal", PAT, cf)
patio_table(1, -5.0, 8.7, 3, 0.3)
patio_table(2, -2.2, 10.2, 3, 1.2)
patio_table(3, 4.4, 8.7, 3, 0.9)
patio_table(4, 7.2, 10.2, 3, 0.1)

# fire pit for the party of five
FX, FY = DOOR_X, 14.8
obj("LastLight_FirePit_Bowl", [ring(FX, FY, 0.12, 0.55, 0.62, 0.85, 12), cylz(FX, FY, 0.12, 0.2, 0.66, 12)], "rust", PAT, BF)
obj("LastLight_FirePit_Stones", [cylz(FX + 1.0 * math.cos(a), FY + 1.0 * math.sin(a), 0.12, 0.3, 0.16, 5)
                                 for a in [k * 2 * math.pi / 14 for k in range(14)]], "rock", PAT, BF)
obj("LastLight_FirePit_Logs", [xform(cylx(-0.4, 0.4, 0, 0.32, 0.07, 6), Matrix.Translation((FX, FY, 0)) @ Matrix.Rotation(a, 4, "Z"))
                               for a in (0.2, 1.3, 2.4)], "wood_dark", PAT, BF)
obj("LastLight_FirePit_Embers_NoCol", [cylz(FX, FY, 0.2, 0.24, 0.5, 10)], "amber", PAT, BF)
light("Light_LastLight_FirePit", BF, (FX, FY, 0.8), 160.0, (1.0, 0.55, 0.22), radius=0.3)
for j in range(5):
    a = D(-90 + 36 + j * 72)                       # five seats around, the gap faces the bar door
    sx, sy = FX + 2.1 * math.cos(a), FY + 2.1 * math.sin(a)
    sf = Frame(BF.at(sx, sy, 0), BF.yaw + a - math.pi / 2)  # local -y faces the fire
    obj(f"LastLight_FirePit_Seat_{j + 1:02d}", [box(-0.5, 0.5, -0.3, 0.3, 0.12, 0.42), box(-0.5, 0.5, 0.2, 0.32, 0.42, 0.95)], "wood_dark", PAT, sf)
    obj(f"LastLight_FirePit_Seat_{j + 1:02d}_Cushion", [box(-0.46, 0.46, -0.27, 0.2, 0.42, 0.52)], "olive", PAT, sf)

# string lights: canopy fronts -> poles behind the fire circle, sagging, bulbs every ~0.6 m
POLES = [(PX0 + 0.3, PY1 - 0.4), (PX1 - 0.3, PY1 - 0.4)]
obj("LastLight_Patio_LightPoles", [cylz(x, y, 0.12, 3.2, 0.06, 6) for x, y in POLES], "dark_metal", PAT, BF)
runs = [((*WPOST[1], Z_EDGE), (*EPOST[0], Z_EDGE)), ((*POLES[0], 3.15), (*POLES[1], 3.15)),
        ((*WPOST[0], Z_EDGE), (*POLES[0], 3.15)), ((*EPOST[1], Z_EDGE), (*POLES[1], 3.15)),
        ((*WPOST[1], Z_EDGE), (*POLES[1], 3.15)), ((*EPOST[0], Z_EDGE), (*POLES[0], 3.15))]
wire, bulbs = [], []
li = 0
for a, b in runs:
    a, b = Vector(a), Vector(b)
    L = (b - a).length; n = max(2, int(L / 0.6)); sag = 0.05 * L
    pts = [a.lerp(b, t / n) - Vector((0, 0, sag * 4 * (t / n) * (1 - t / n))) for t in range(n + 1)]
    for p, q in zip(pts, pts[1:]):
        d = q - p
        wire.append(xform(cylx(0, d.length, 0, 0, 0.008, 4),
                          Matrix.Translation(p) @ Vector((1, 0, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4()))
    for p in pts[1:-1]:
        bulbs.append(box(p.x - 0.045, p.x + 0.045, p.y - 0.045, p.y + 0.045, p.z - 0.13, p.z - 0.04))
    mid = pts[len(pts) // 2]
    li += 1
    light(f"Light_LastLight_StringLights_{li:02d}", BF, (mid.x, mid.y, mid.z - 0.25), 12.0, (1.0, 0.78, 0.5), radius=0.4)
obj("LastLight_Patio_StringWire_NoCol", wire, "dark_metal", PAT, BF)
obj("LastLight_Patio_StringBulbs_NoCol", bulbs, "bulb", PAT, BF)
light("Light_LastLight_Patio_W", BF, (-3.8, 9.0, 2.6), 25.0, (1.0, 0.7, 0.42), radius=0.4)
light("Light_LastLight_Patio_E", BF, (5.8, 9.0, 2.6), 25.0, (1.0, 0.7, 0.42), radius=0.4)

# ======================================================================= cameras for the renders
def camera(name, loc, target, lens):
    remove(name)
    cd = bpy.data.cameras.new(name); cd.lens = lens; cd.clip_end = 1000
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    ROOT.objects.link(co)
    return co
camera("Cam_Exterior_LastLight", BF.at(13.5, 18.5, 5.6), BF.at(-0.5, 6.5, 1.6), 22)
camera("Cam_Interior_LastLight", BF.at(-0.4, -5.45, 2.3), BF.at(1.8, 2.6, 1.0), 15)

finish()
print("corridor D length %.2f m" % LC)
