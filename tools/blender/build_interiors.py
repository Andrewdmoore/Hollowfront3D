import bpy, math
from mathutils import Vector, Matrix

# ---------------------------------------------------------------- constants
FT = 0.10          # interior floor top (ground is z=0)
WT = 0.30          # wall thickness
DW, DH = 2.0, 2.6  # doorway clear width / height
D_TOP = FT + DH    # 2.7
CW = 2.2           # corridor interior width
HUB_H = 3.375      # hub wall top (= Hub_Collar underside)
COR_H = 3.375      # corridor outer top
BLD_H = 3.4        # building wall top
SLAB = 0.30        # ceiling slab thickness
NEW = []           # names of objects created by this script

C = bpy.data.collections
def coll(name):
    return C[name]

# ---------------------------------------------------------------- materials
def mat(name):
    return bpy.data.materials[name]

def make_mat(name, base, metallic=0.0, rough=0.5, emit=None, strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*base, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*emit, 1)
        bsdf.inputs["Emission Strength"].default_value = strength
    m.diffuse_color = (*base, 1)
    return m

M_FLOOR = make_mat("M_FloorPanel", (0.11, 0.12, 0.13), 0.7, 0.45)
M_LIGHTPANEL = make_mat("M_LightPanel_White", (0.9, 0.95, 1.0), emit=(0.85, 0.95, 1.0), strength=6.0)
M_CYAN_EMIT = make_mat("M_Light_Cyan_Emit", (0.2, 0.9, 1.0), emit=(0.2, 0.9, 1.0), strength=12.0)
M_SCREEN = make_mat("M_Screen_Cyan", (0.02, 0.1, 0.12), 0.0, 0.2, emit=(0.15, 0.75, 0.9), strength=3.0)
M_CRATE = make_mat("M_Crate_Olive", (0.22, 0.24, 0.16), 0.3, 0.7)

# ---------------------------------------------------------------- mesh helpers
def prism(pts2, z0, z1):
    """Closed convex prism from a 2D footprint (any winding)."""
    a = sum(pts2[i][0] * pts2[(i + 1) % len(pts2)][1] - pts2[(i + 1) % len(pts2)][0] * pts2[i][1] for i in range(len(pts2)))
    if a < 0:
        pts2 = list(reversed(pts2))
    n = len(pts2)
    v = [(p[0], p[1], z0) for p in pts2] + [(p[0], p[1], z1) for p in pts2]
    f = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        f.append((i, j, n + j, n + i))
    return v, f

def box(x0, x1, y0, y1, z0, z1):
    return prism([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1)

def cyl(x0, x1, y, z, r, seg=12):
    """Cylinder along local X."""
    v, f = [], []
    for x in (x0, x1):
        for k in range(seg):
            a = 2 * math.pi * k / seg
            v.append((x, y + r * math.cos(a), z + r * math.sin(a)))
    f.append(tuple(reversed(range(seg))))
    f.append(tuple(range(seg, 2 * seg)))
    for k in range(seg):
        j = (k + 1) % seg
        f.append((k, j, seg + j, seg + k))
    return v, f

def make_obj(name, parts, material, collection, loc=(0, 0, 0), rot_z=0.0, smooth=False):
    verts, faces = [], []
    for v, f in parts:
        o = len(verts)
        verts += v
        faces += [tuple(i + o for i in fc) for fc in f]
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.update()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    ob.rotation_euler = (0, 0, rot_z)
    coll(collection).objects.link(ob)
    NEW.append(name)
    return ob

def make_light(name, loc, energy, color, kind="POINT", radius=0.1):
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    ld.shadow_soft_size = radius
    ob = bpy.data.objects.new(name, ld)
    ob.location = loc
    coll("Lights").objects.link(ob)
    NEW.append(name)
    return ob

def remove(name):
    ob = bpy.data.objects.get(name)
    if ob:
        data = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
        if data is not None and data.users == 0:
            if isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
            elif isinstance(data, bpy.types.Light):
                bpy.data.lights.remove(data)

# Door wall: pieces for a straight wall from outer points P0->P1 (outward normal n),
# with an opening [s0, s1] measured along the wall from P0. Q0/Q1 are the inner corners.
def wall_with_door(P0, P1, Q0, Q1, n, s0, s1, z_top):
    e = (P1 - P0).normalized()
    A0, A1 = P0 + e * s0, P0 + e * s1
    B0, B1 = A0 - n * WT, A1 - n * WT
    t = lambda *ps: [(p.x, p.y) for p in ps]
    return [
        prism(t(P0, A0, B0, Q0), 0, z_top),          # jamb 1
        prism(t(A1, P1, Q1, B1), 0, z_top),          # jamb 2
        prism(t(A0, A1, B1, B0), 0, FT),             # threshold (flush with floor)
        prism(t(A0, A1, B1, B0), D_TOP, z_top),      # lintel
    ]

def v2(x, y):
    return Vector((x, y))

# ================================================================ HUB
SNAP = "C:/Users/adm11/AppData/Local/Temp/claude/C--Users-adm11/b0256721-c050-4b6e-be90-2d9e7062683c/scratchpad/pre_interiors_live_snapshot.blend"
hub = bpy.data.objects.get("Hub_Base")
if hub:
    hub_me, mw, hub_wall_mat = hub.data, hub.matrix_world.copy(), hub.data.materials[0]
else:
    with bpy.data.libraries.load(SNAP, link=False) as (src, dst):
        dst.objects = ["Hub_Base"]
    tmp = dst.objects[0]
    hub_me, mw = tmp.data, tmp.matrix_world.copy()
    bpy.data.objects.remove(tmp)
    hub_wall_mat = mat("M_AshGrey")
ring = []
for vtx in hub_me.vertices:
    w = mw @ vtx.co
    if w.z < 0.5:
        ring.append(v2(w.x, w.y))
# order CCW around centre
ring.sort(key=lambda p: math.atan2(p.y, p.x))
N = len(ring)
faces_info = []  # (P0, P1, outward normal, normal angle deg)
for i in range(N):
    P0, P1 = ring[i], ring[(i + 1) % N]
    e = (P1 - P0).normalized()
    n = v2(e.y, -e.x)  # CCW polygon -> outward is right-hand normal
    faces_info.append((P0, P1, n, math.degrees(math.atan2(n.y, n.x)) % 360))

# inner (mitred) polygon
def line_isect(p, d, q, g):
    den = d.x * g.y - d.y * g.x
    t = ((q.x - p.x) * g.y - (q.y - p.y) * g.x) / den
    return p + d * t
inner = []
for i in range(N):
    Pa0, Pa1, na, _ = faces_info[i - 1]
    Pb0, Pb1, nb, _ = faces_info[i]
    inner.append(line_isect(Pa0 - na * WT, (Pa1 - Pa0), Pb0 - nb * WT, (Pb1 - Pb0)))

def face_at(angle):
    return min(range(N), key=lambda i: abs(((faces_info[i][3] - angle + 180) % 360) - 180))

F_E = face_at(0)
F_A = face_at(144)
F_C = face_at(180)
F_B = face_at(216)
door_faces = {F_E, F_A, F_B, F_C}

hub_parts = []
for i in range(N):
    P0, P1, n, ang = faces_info[i]
    Q0, Q1 = inner[i], inner[(i + 1) % N]
    if i in door_faces:
        L = (P1 - P0).length
        hub_parts += wall_with_door(P0, P1, Q0, Q1, n, (L - DW) / 2, (L + DW) / 2, HUB_H)
    else:
        hub_parts.append(prism([(P0.x, P0.y), (P1.x, P1.y), (Q1.x, Q1.y), (Q0.x, Q0.y)], 0, HUB_H))

hub_mats = {"wall": hub_wall_mat}
remove("Hub_Base")
remove("Hub_EntryFrame")
for k in ("01", "04", "05", "06"):
    remove("Hub_Window_" + k)

make_obj("Hub_Walls", hub_parts, hub_mats["wall"], "Hub")
inner2 = [(p.x, p.y) for p in inner]
make_obj("Hub_Floor", [prism(inner2, 0, FT)], M_FLOOR, "Hub")
make_obj("Hub_Ceiling", [prism(inner2, HUB_H - SLAB, HUB_H)], mat("M_DarkMetal"), "Hub")

# windows: thin glass plates flush on the outside of the remaining faces
for wname, ang in (("Hub_Window_02", 36), ("Hub_Window_03", 72), ("Hub_Window_07", 288), ("Hub_Window_08", 324)):
    i = face_at(ang)
    P0, P1, n, a = faces_info[i]
    c = (P0 + P1) / 2
    ob = bpy.data.objects[wname]
    ob.data = bpy.data.meshes.new(wname)
    v, f = box(0, 0.04, -0.25, 0.25, 1.8, 2.6)
    ob.data.from_pydata(v, [], f)
    ob.data.materials.append(mat("M_Glass_Dark"))
    ob.location = (c.x, c.y, 0)
    ob.rotation_euler = (0, 0, math.radians(a))
    ob.scale = (1, 1, 1)
    NEW.append(wname)

# ---------- generic exterior door. Object frame: local X along the wall, local Y = outward,
# origin = centre of the opening on the outer wall face; opening spans x in [-DW/2, DW/2].
def exterior_door(prefix, centre2, outward, collection, panels="single", slide_dir=1):
    xdir = v2(outward.y, -outward.x)
    rot = math.atan2(xdir.y, xdir.x)
    loc = (centre2.x, centre2.y, 0)
    u0, u1 = -DW / 2, DW / 2
    PW = 0.25   # frame post width
    PD = 0.15   # frame depth (outward)
    frame = [
        box(u0 - PW, u0, 0, PD, 0, D_TOP),
        box(u1, u1 + PW, 0, PD, 0, D_TOP),
        box(u0 - PW, u1 + PW, 0, PD, D_TOP, D_TOP + 0.25),
    ]
    make_obj(prefix + "_Door_Frame", frame, mat("M_DarkMetal"), collection, loc, rot)
    w = u1 - u0
    if panels == "single":
        a, b = (u1, u1 + w) if slide_dir > 0 else (u0 - w, u0)
        make_obj(prefix + "_Door_Panel", [box(a, b, PD + 0.01, PD + 0.07, 0.05, D_TOP)], mat("M_AshGrey_Dark"), collection, loc, rot)
        t0, t1 = min(u0 - PW, a), max(u1 + PW, b)
    else:
        h = w / 2
        make_obj(prefix + "_Door_Panel_L", [box(u0 - h, u0, PD + 0.01, PD + 0.07, 0.05, D_TOP)], mat("M_AshGrey_Dark"), collection, loc, rot)
        make_obj(prefix + "_Door_Panel_R", [box(u1, u1 + h, PD + 0.01, PD + 0.07, 0.05, D_TOP)], mat("M_AshGrey_Dark"), collection, loc, rot)
        t0, t1 = u0 - h - 0.05, u1 + h + 0.05
    make_obj(prefix + "_Door_Track", [box(t0, t1, PD, PD + 0.1, D_TOP, D_TOP + 0.12)], mat("M_DarkMetal"), collection, loc, rot)
    make_obj(prefix + "_Door_Light", [box(-0.18, 0.18, 0, 0.08, D_TOP + 0.32, D_TOP + 0.40)], M_CYAN_EMIT, collection, loc, rot)
    return centre2 + outward * 0.35

# hub exterior door on the east face
P0, P1, n, a = faces_info[F_E]
lp = exterior_door("Hub", (P0 + P1) / 2, n, "Hub", panels="double")
le = bpy.data.objects.get("Light_Hub_Entry_Cyan")
if le:
    le.location = (lp.x, lp.y, D_TOP + 0.3)
    le.data.energy = 60

# hub interior: ceiling panel, light, console, crates
make_obj("Hub_CeilingLight", [box(-0.6, 0.6, -0.6, 0.6, HUB_H - SLAB - 0.05, HUB_H - SLAB)], M_LIGHTPANEL, "Hub")
make_light("Light_Hub_Interior", (0, 0, 2.85), 450, (0.85, 0.93, 1.0), radius=0.6)
make_light("Light_Hub_Interior_Fill", (0, 0, 1.4), 120, (0.6, 0.9, 1.0), radius=0.3)

def against_face(ang_deg, depth_half, gap=0.03):
    i = face_at(ang_deg)
    P0, P1, n, a = faces_info[i]
    c = (P0 + P1) / 2 - n * (WT + gap + depth_half)
    return c, math.radians(a)

c, r = against_face(72, 0.3)
# console: local X = outward normal (depth), local Y = along wall
make_obj("Hub_Console", [box(-0.3, 0.3, -0.8, 0.8, FT, FT + 0.95)], mat("M_DarkMetal"), "Hub", (c.x, c.y, 0), r)
make_obj("Hub_Console_Screen", [box(0.2, 0.26, -0.7, 0.7, FT + 0.95, FT + 1.55)], M_SCREEN, "Hub", (c.x, c.y, 0), r)
c, r = against_face(288, 0.4)
make_obj("Hub_Crate_01", [box(-0.4, 0.4, -0.4, 0.4, FT, FT + 0.8)], M_CRATE, "Hub", (c.x, c.y, 0), r)
make_obj("Hub_Crate_03", [box(-0.25, 0.25, -0.25, 0.25, FT + 0.8, FT + 1.3)], mat("M_Rust"), "Hub", (c.x, c.y, 0), r + 0.3)
i = face_at(288)
P0, P1, n, a = faces_info[i]
t = (P1 - P0).normalized()
c2 = c + t * 0.8 + n * 0.1
make_obj("Hub_Crate_02", [box(-0.3, 0.3, -0.3, 0.3, FT, FT + 0.6)], M_CRATE, "Hub", (c2.x, c2.y, 0), r)

# ================================================================ CORRIDORS + BUILDINGS
def hub_hit(origin, d):
    """Distance along ray (origin, d) to the hub outer polygon."""
    best = None
    for P0, P1, n, a in faces_info:
        e = P1 - P0
        den = d.x * e.y - d.y * e.x
        if abs(den) < 1e-9:
            continue
        t = ((P0.x - origin.x) * e.y - (P0.y - origin.y) * e.x) / den
        s = ((P0.x - origin.x) * d.y - (P0.y - origin.y) * d.x) / den
        if t > 0 and -1e-6 <= s <= 1 + 1e-6:
            best = t if best is None else min(best, t)
    return best

BUILD = {
    # key: (hub face, original building centre, depth along axis, width, exterior door side (+1/-1 local Y))
    "A": (F_A, (-13.0, 9.0), 6.0, 7.0, -1),
    "B": (F_B, 10.75, 5.5, 5.5, +1),   # pulled in / shrunk to clear the fishing pool
    "C": (F_C, (-20.0, 1.0), 6.0, 7.5, -1),
}
report = {}
for key, (fi, orig, BD, BW, side) in BUILD.items():
    P0, P1, n, ang = faces_info[fi]
    F = (P0 + P1) / 2
    yaw = math.atan2(n.y, n.x)
    left = v2(-n.y, n.x)
    proj = orig if isinstance(orig, float) else (v2(*orig) - F).dot(n)
    Lc = proj - BD / 2            # corridor length (hub face -> building outer face)
    bc = F + n * (proj)           # building centre on corridor axis
    report[key] = dict(Lc=round(Lc, 2), bc=(round(bc.x, 2), round(bc.y, 2)), yaw=round(math.degrees(yaw), 1))

    # ---- corridor (local: X along axis from hub face, Y left)
    hw_in, hw_out = CW / 2, CW / 2 + WT
    def hub_x(y):
        o = F + left * y + n * 5.0
        return 5.0 - hub_hit(o, -n)
    corridor_faces = {v[0] for v in BUILD.values()}
    for sgn, nm in ((1, "L"), (-1, "R")):
        yi, yo = sgn * hw_in, sgn * hw_out
        nb = (fi + sgn) % N           # left (+Y) is CCW = next face
        if nb in corridor_faces:
            # clip on the bisector plane through the shared hub vertex so neighbours only touch
            Vw = P1 if sgn > 0 else P0
            bis = (n + faces_info[nb][2]).normalized()
            to_l = lambda p: v2((p - F).dot(n), (p - F).dot(left))
            Vl, bl_ = to_l(Vw), v2(bis.dot(n), bis.dot(left))
            t = (yo - Vl.y) / bl_.y
            xb = Vl.x + bl_.x * t
            wparts = [prism([(hub_x(yi), yi), (Lc, yi), (Lc, yo), (xb, yo), (Vl.x, Vl.y)], 0, COR_H)]
        else:
            # wrap round the hub corner: two convex pieces split at the hub vertex
            Vw = P1 if sgn > 0 else P0
            Vl = v2((Vw - F).dot(n), (Vw - F).dot(left))
            wparts = [prism([(hub_x(yi), yi), (Lc, yi), (Lc, Vl.y), (Vl.x, Vl.y)], 0, COR_H),
                      prism([(Vl.x, Vl.y), (Lc, Vl.y), (Lc, yo), (hub_x(yo), yo)], 0, COR_H)]
        make_obj(f"Corridor_{key}_Wall_{nm}", wparts, mat("M_AshGrey_Dark"), "Walkways", (F.x, F.y, 0), yaw)
    cl = (F.x, F.y, 0)
    make_obj(f"Corridor_{key}_Floor", [box(0, Lc, -hw_in, hw_in, 0, FT - 0.02)], mat("M_DarkMetal"), "Walkways", cl, yaw)
    # floor panels: tiles with 3 cm seams
    tiles, x, TL = [], 0.0, 1.2
    while x < Lc - 1e-3:
        x1 = min(x + TL, Lc)
        tiles.append(box(x + 0.015, x1 - 0.015, -hw_in + 0.02, hw_in - 0.02, FT - 0.02, FT))
        x = x1
    make_obj(f"Corridor_{key}_FloorPanels", tiles, M_FLOOR, "Walkways", cl, yaw)
    ceil_z = COR_H - SLAB
    make_obj(f"Corridor_{key}_Ceiling", [box(0, Lc, -hw_in, hw_in, ceil_z, COR_H)], mat("M_DarkMetal"), "Walkways", cl, yaw)
    # ceiling light strip: segmented fixtures running the length
    segs, x = [], 0.4
    while x + 1.0 <= Lc - 0.4:
        segs.append(box(x, x + 1.0, -0.09, 0.09, ceil_z - 0.04, ceil_z))
        x += 1.3
    make_obj(f"Corridor_{key}_CeilingLights", segs, M_CYAN_EMIT, "Walkways", cl, yaw)
    nl = max(2, int(round(Lc / 3.2)))
    for k in range(nl):
        xx = Lc * (k + 0.5) / nl
        p = F + n * xx
        make_light(f"Light_Corridor_{key}_{k+1:02d}", (p.x, p.y, ceil_z - 0.25), 70, (0.55, 0.9, 1.0), radius=0.25)
    # pipes along walls (2 cm off the wall face, 15 cm off each end)
    pipes = [(hw_in - 0.02 - 0.06, 2.72, 0.06, "M_DarkMetal"),
             (hw_in - 0.02 - 0.04, 2.50, 0.04, "M_Rust"),
             (-(hw_in - 0.02 - 0.08), 0.40, 0.08, "M_DarkMetal")]
    for k, (py, pz, pr, pm) in enumerate(pipes):
        make_obj(f"Corridor_{key}_Pipe_{k+1:02d}", [cyl(0.15, Lc - 0.15, py, pz, pr)], mat(pm), "Walkways", cl, yaw, smooth=True)
    # exterior trims (kept clear of hub collar overhang / building)
    make_obj(f"Corridor_{key}_RoofTrim", [box(0.7, Lc - 0.2, -hw_out - 0.06, hw_out + 0.06, COR_H, COR_H + 0.1)], mat("M_DarkMetal"), "Walkways", cl, yaw)
    make_obj(f"Corridor_{key}_Skirt", [box(0.7, Lc - 0.2, hw_out, hw_out + 0.06, 0, 0.24), box(0.7, Lc - 0.2, -hw_out - 0.06, -hw_out, 0, 0.24)], mat("M_DarkMetal"), "Walkways", cl, yaw)
    make_obj(f"Corridor_{key}_AccentStrip", [box(0.7, Lc - 0.3, hw_out, hw_out + 0.02, 1.25, 1.35), box(0.7, Lc - 0.3, -hw_out - 0.02, -hw_out, 1.25, 1.35)], mat("M_Accent_Cyan"), "Walkways", cl, yaw)

    # ---- building (local: X along corridor axis, origin at building centre)
    hx, hy = BD / 2, BW / 2
    bl = (bc.x, bc.y, 0)
    V = lambda x, y: v2(x, y)
    parts = []
    # -X wall (corridor door, centred)
    parts += wall_with_door(V(-hx, -hy), V(-hx, hy), V(-hx + WT, -hy), V(-hx + WT, hy), V(-1, 0), hy - DW / 2, hy + DW / 2, BLD_H)
    # +X wall (solid)
    parts.append(box(hx - WT, hx, -hy, hy, 0, BLD_H))
    # side walls between the end walls; exterior door on `side`
    du0, du1 = -1.5, 0.5   # door span along local X
    for s in (1, -1):
        if s == side:
            # outer face y = s*hy; walk from x=-hx+WT to hx-WT
            Pa, Pb = V(-hx + WT, s * hy), V(hx - WT, s * hy)
            Qa, Qb = V(-hx + WT, s * (hy - WT)), V(hx - WT, s * (hy - WT))
            parts += wall_with_door(Pa, Pb, Qa, Qb, V(0, s), du0 - (-hx + WT), du1 - (-hx + WT), BLD_H)
        else:
            parts.append(box(-hx + WT, hx - WT, min(s * hy, s * (hy - WT)), max(s * hy, s * (hy - WT)), 0, BLD_H))
    bm_old = bpy.data.objects.get(f"Building_{key}_Main")
    wall_mat = bm_old.data.materials[0] if bm_old else mat("M_AshGrey")
    remove(f"Building_{key}_Main")
    remove(f"Building_{key}_Door")
    make_obj(f"Building_{key}_Walls", parts, wall_mat, "Buildings", bl, yaw)
    make_obj(f"Building_{key}_Floor", [box(-hx + WT, hx - WT, -hy + WT, hy - WT, 0, FT)], M_FLOOR, "Buildings", bl, yaw)
    make_obj(f"Building_{key}_Ceiling", [box(-hx + WT, hx - WT, -hy + WT, hy - WT, BLD_H - SLAB, BLD_H)], mat("M_DarkMetal"), "Buildings", bl, yaw)
    # roof trim (existing object, rebuilt to new size)
    rt = bpy.data.objects[f"Building_{key}_RoofTrim"]
    me = bpy.data.meshes.new(rt.name)
    v, f = box(-hx - 0.075, hx + 0.075, -hy - 0.075, hy + 0.075, BLD_H, BLD_H + 0.1)
    me.from_pydata(v, [], f)
    me.materials.append(rt.data.materials[0])
    rt.data = me
    rt.location, rt.rotation_euler, rt.scale = bl, (0, 0, yaw), (1, 1, 1)
    NEW.append(rt.name)
    # utility box against the far (+X) wall, outside
    ub = bpy.data.objects[f"Building_{key}_UtilityBox"]
    me = bpy.data.meshes.new(ub.name)
    v, f = box(0, 0.45, -0.3, 0.3, 0, 1.0)
    me.from_pydata(v, [], f)
    me.materials.append(ub.data.materials[0])
    ub.data = me
    p = bc + n * hx + left * (-side * 1.6)
    ub.location, ub.rotation_euler, ub.scale = (p.x, p.y, 0), (0, 0, yaw), (1, 1, 1)
    NEW.append(ub.name)

    # roof whip antenna (was on the old low roof): move onto the new roof trim
    ant = {"A": "04", "B": "05", "C": "06"}[key]
    wa, wt = bpy.data.objects[f"Antenna_Whip_{ant}"], bpy.data.objects[f"Antenna_WhipTip_{ant}"]
    zmin = min((wa.matrix_world @ v.co).z for v in wa.data.vertices)
    tgt = bc + n * (hx - 0.6) + left * (-side * (hy - 0.6))
    d = Vector((tgt.x - wa.location.x, tgt.y - wa.location.y, BLD_H + 0.1 - zmin))
    wa.location += d
    wt.location += d

    # exterior door on the side wall; door object frame: X along wall, Y outward
    outward = left * side
    centre2 = bc + outward * hy + n * ((du0 + du1) / 2)
    # frame +X is n when side=+1 and -n when side=-1; panel always slides toward the far end (+n)
    lp = exterior_door(f"Building_{key}", centre2, outward, "Buildings", "single", slide_dir=side)
    make_light(f"Light_Building_{key}_Door_Cyan", (lp.x, lp.y, D_TOP + 0.3), 40, (0.3, 0.9, 1.0), radius=0.1)

    # interior: ceiling panel + lights + furniture (local building frame)
    ceil_b = BLD_H - SLAB
    make_obj(f"Building_{key}_CeilingLight", [box(-0.9, 0.9, -0.35, 0.35, ceil_b - 0.05, ceil_b)], M_LIGHTPANEL, "Buildings", bl, yaw)
    make_light(f"Light_Building_{key}_Interior", (bc.x, bc.y, 2.8), 260, (1.0, 0.92, 0.8), radius=0.5)
    # console against +X wall
    cx = hx - WT - 0.02 - 0.25
    make_obj(f"Building_{key}_Console", [box(cx - 0.25, cx + 0.25, -1.0, 1.0, FT, FT + 1.0)], mat("M_DarkMetal"), "Buildings", bl, yaw)
    make_obj(f"Building_{key}_Console_Screen", [box(cx + 0.15, cx + 0.21, -0.9, 0.9, FT + 1.0, FT + 1.6)], M_SCREEN, "Buildings", bl, yaw)
    # desk toward the non-door side wall
    dy = -side * (hy - WT - 0.6 - 0.4)
    desk = [box(-0.8, 0.8, dy - 0.4, dy + 0.4, FT + 0.7, FT + 0.75),
            box(-0.78, -0.73, dy - 0.38, dy + 0.38, FT, FT + 0.7),
            box(0.73, 0.78, dy - 0.38, dy + 0.38, FT, FT + 0.7)]
    make_obj(f"Building_{key}_Desk", desk, mat("M_AshGrey_Dark"), "Buildings", bl, yaw)
    # crates in the far corner on the door side
    ccx = hx - WT - 0.03 - 0.4
    ccy = side * (hy - WT - 0.03 - 0.4)
    make_obj(f"Building_{key}_Crate_01", [box(ccx - 0.4, ccx + 0.4, ccy - 0.4, ccy + 0.4, FT, FT + 0.8)], M_CRATE, "Buildings", bl, yaw)
    make_obj(f"Building_{key}_Crate_02", [box(ccx - 1.1, ccx - 0.5, ccy - 0.3, ccy + 0.3, FT, FT + 0.6)], mat("M_Rust"), "Buildings", bl, yaw)
    make_obj(f"Building_{key}_Crate_03", [box(ccx - 0.25, ccx + 0.25, ccy - 0.25, ccy + 0.25, FT + 0.8, FT + 1.3)], M_CRATE, "Buildings", bl, yaw)

# old building accent light: move above the new roof
la = bpy.data.objects.get("Light_Building_A_Amber")
if la:
    a = bpy.data.objects["Building_A_RoofTrim"].location
    la.location = (a.x, a.y, BLD_H + 0.6)

# old walkway geometry and lights
for key in "ABC":
    for suf in ("Corridor", "RoofTrim", "Skirt", "AccentStrip"):
        remove(f"Walkway_{key}_{suf}")
for nme in ("Light_Walkway_A_Cyan", "Light_Walkway_B_AccentStrip", "Light_Walkway_C_AccentStrip"):
    remove(nme)

bpy.context.scene["interior_new_objects"] = NEW
print("faces E/A/C/B:", F_E, F_A, F_C, F_B, [round(faces_info[i][3], 1) for i in (F_E, F_A, F_C, F_B)])
print("face lengths:", [round((faces_info[i][1] - faces_info[i][0]).length, 3) for i in (F_E, F_A, F_C, F_B)])
print(report)
print("created", len(NEW))
