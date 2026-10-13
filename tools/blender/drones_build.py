## Hollowfront rogue station-defense drones: Sentry, Gun, Heavy. Atlas flat style (same UV rules as the outpost).
## Each drone: an Empty root "Drone_<Name>" at the ground point beneath it (facing +Y), parts parented to it with
## their pivots where they should move (body / optic at the hover centre, guns / cannon arm at their mounts).
import math
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
D = math.radians

# warning-red emissive tone added to the atlas at row 11 (tile index 22)
if "red_optic" not in TONE_NAMES:
    TONE_NAMES.append("red_optic")
TI["red_optic"] = TONE_NAMES.index("red_optic")
EMISSIVE.add("red_optic")


def lathe(prof, seg=12, rot=0.0):
    """Surface of revolution about Z. prof: [(radius, z)] bottom -> top; radius 0 makes a pole."""
    v, f, rings = [], [], []
    for r, z in prof:
        if r < 1e-6:
            rings.append([len(v)])
            v.append((0.0, 0.0, z))
        else:
            idx = []
            for k in range(seg):
                a = rot + 2 * math.pi * k / seg
                idx.append(len(v))
                v.append((r * math.cos(a), r * math.sin(a), z))
            rings.append(idx)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1:
            f += [(a[0], b[(k + 1) % seg], b[k]) for k in range(seg)]
        elif len(b) == 1:
            f += [(a[k], a[(k + 1) % seg], b[0]) for k in range(seg)]
        else:
            f += [(a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]) for k in range(seg)]
    if len(rings[0]) > 1:
        f.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1:
        f.append(tuple(rings[-1]))
    return v, f


def cyly(cx, cz, y0, y1, r, seg=10, r1=None):
    """Cylinder along +Y (forward) from y0 to y1, centred on (cx, cz)."""
    return xform(rotx(cylz(0, 0, y0, y1, r, seg, r1), D(-90)), Matrix.Translation((cx, 0, cz)))


def fix_normals(names):
    for n in names:
        ob = bpy.data.objects.get(n)
        if ob is None or ob.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()


def drone_root(name, x):
    remove(name)
    root = bpy.data.objects.new(name, None)
    root.empty_display_type = "SINGLE_ARROW"
    root.empty_display_size = 0.6
    root.location = (x, 0, 0)
    collection(name).objects.link(root)
    return root


def part(root, name, parts, tone, pivot, **props):
    """Mesh part with its origin at `pivot` (root-local), geometry given relative to that pivot."""
    ob = obj(name, parts, tone, root.users_collection[0].name, WORLD, (0, 0, 0), **props)
    ob.parent = root
    ob.location = pivot
    return ob


# ======================================================================= 1. SENTRY DRONE (~1 m, hover 1.5 m)
H = 1.5
r = drone_root("Drone_Sentry", -3.2)
body = lathe([(0.0, -0.30), (0.26, -0.27), (0.42, -0.12), (0.46, 0.0), (0.42, 0.12), (0.28, 0.25), (0.0, 0.29)], 14)
part(r, "Sentry_Body", [body], "ash_grey", (0, 0, H), rusty=True)
part(r, "Sentry_Band", [ring(0, 0, -0.035, 0.035, 0.455, 0.475, 14)], "hazard", (0, 0, H))
cap = lathe([(0.0, 0.22), (0.2, 0.25), (0.14, 0.33), (0.0, 0.345)], 10)
part(r, "Sentry_TopCap", [cap, cylz(0.08, -0.1, 0.3, 0.52, 0.012, 5)], "dark_metal", (0, 0, H))
# optic housing (forward, +Y) and glowing lens
housing = cyly(0, 0.02, 0.30, 0.50, 0.15, 12, 0.13)
part(r, "Sentry_OpticHousing", [housing], "dark_metal", (0, 0, H))
part(r, "Sentry_Optic", [cyly(0, 0.02, 0.50, 0.53, 0.105, 12)], "red_optic", (0, 0, H))
# stubby stabilizer fins at the rear, X pattern
fins = []
for k in range(4):
    a = D(45 + 90 * k)
    # plane through the forward axis: radial = X, along the body = Y; root tucked into the rear hull
    fin = prism([(0.0, -0.12), (0.0, 0.06), (0.22, -0.04), (0.22, -0.12)], -0.025, 0.025)
    fins.append(roty(xform(fin, Matrix.Translation((0.26, -0.30, 0))), a))
part(r, "Sentry_Fins", fins, "dark_metal", (0, 0, H), rusty=True)
part(r, "Sentry_Thruster", [cylz(0, 0, -0.34, -0.30, 0.12, 10), ring(0, 0, -0.335, -0.30, 0.12, 0.16, 12)], "amber", (0, 0, H))

# ======================================================================= 2. GUN DRONE (~1 m, hover 1.45 m)
H = 1.45
r = drone_root("Drone_Gun", 0.0)
hull = lathe([(0.0, -0.24), (0.34, -0.22), (0.48, -0.06), (0.48, 0.06), (0.36, 0.20), (0.0, 0.26)], 8, D(22.5))
part(r, "Gun_Body", [hull], "olive", (0, 0, H), rusty=True)
armor = [box(-0.34, 0.34, -0.30, 0.24, 0.20, 0.27), box(-0.22, 0.22, -0.40, -0.30, 0.0, 0.22)]
part(r, "Gun_Armor", armor, "dark_metal", (0, 0, H), rusty=True)
part(r, "Gun_Stripes", [box(-0.345, -0.25, -0.31, 0.25, 0.27, 0.285), box(0.25, 0.345, -0.31, 0.25, 0.27, 0.285)], "hazard", (0, 0, H))
part(r, "Gun_OpticHousing", [cyly(0, 0.04, 0.36, 0.52, 0.13, 8, 0.11)], "dark_metal", (0, 0, H))
part(r, "Gun_Optic", [cyly(0, 0.04, 0.52, 0.545, 0.085, 10)], "amber", (0, 0, H))
# twin barrels on an underslung mount; pivot at the mount so they can aim
mount = [cylz(0, 0, -0.12, 0.0, 0.14, 10), box(-0.17, 0.17, -0.10, 0.18, -0.22, -0.10)]
barrels = []
for sx in (-0.10, 0.10):
    barrels += [cyly(sx, -0.16, 0.10, 0.62, 0.035, 8), cyly(sx, -0.16, 0.56, 0.66, 0.05, 8),
                cyly(sx, -0.16, 0.05, 0.22, 0.055, 8)]
part(r, "Gun_Guns", mount + barrels, "dark_metal", (0, 0, H - 0.22))
part(r, "Gun_Muzzles", [cyly(sx, -0.16, 0.66, 0.665, 0.03, 8) for sx in (-0.10, 0.10)], "amber", (0, 0, H - 0.22))
side_fins = [box(0.46, 0.66, -0.16, 0.06, -0.02, 0.02), box(-0.66, -0.46, -0.16, 0.06, -0.02, 0.02),
             box(0.60, 0.66, -0.16, 0.0, 0.02, 0.12), box(-0.66, -0.60, -0.16, 0.0, 0.02, 0.12)]
part(r, "Gun_Fins", side_fins, "ash_grey_dark", (0, 0, H))
part(r, "Gun_Thruster", [cylz(0, -0.24, -0.27, -0.24, 0.09, 10)], "amber", (0, 0, H))

# ======================================================================= 3. HEAVY DRONE (~1.8 m, hover 1.6 m)
H = 1.6
r = drone_root("Drone_Heavy", 3.6)
oct_ = [(0.80 * math.cos(D(22.5 + 45 * k)), 0.72 * math.sin(D(22.5 + 45 * k))) for k in range(8)]
hull = [prism(oct_, -0.42, 0.30), prism([(p[0] * 0.78, p[1] * 0.80) for p in oct_], 0.30, 0.52),
        prism([(p[0] * 0.70, p[1] * 0.72) for p in oct_], -0.62, -0.42)]
part(r, "Heavy_Body", hull, "ash_grey_dark", (0, 0, H), rusty=True)
plates = [box(-0.62, 0.62, 0.66, 0.80, -0.36, 0.24),                 # front glacis
          box(0.76, 0.90, -0.48, 0.40, -0.34, 0.22), box(-0.90, -0.76, -0.48, 0.40, -0.34, 0.22),   # side skirts
          box(-0.55, 0.55, -0.48, 0.30, 0.52, 0.62),                  # roof plate
          box(-0.45, 0.45, -0.82, -0.66, -0.30, 0.20)]                # rear plate
part(r, "Heavy_Plating", plates, "dark_metal", (0, 0, H), rusty=True)
part(r, "Heavy_Stripes", [box(-0.62, 0.62, 0.80, 0.815, -0.20, -0.12), box(-0.62, 0.62, 0.80, 0.815, 0.04, 0.12)], "hazard", (0, 0, H))
bolts = [cyly(x, z, 0.80, 0.84, 0.035, 6) for x in (-0.52, 0.52) for z in (-0.28, 0.16)]
part(r, "Heavy_Bolts", bolts, "dark_metal", (0, 0, H))
part(r, "Heavy_OpticHousing", [cyly(0, -0.03, 0.80, 0.98, 0.20, 10, 0.17)], "dark_metal", (0, 0, H))
part(r, "Heavy_Optic", [cyly(0, -0.03, 0.98, 1.01, 0.14, 12)], "red_optic", (0, 0, H))
# heavy cannon arm on the right shoulder (pivot at the shoulder joint)
arm = [cylx(0.0, 0.22, 0, 0, 0.22, 10),                                # shoulder joint
       box(0.12, 0.42, -0.20, 0.55, -0.20, 0.10),                       # upper arm housing
       cyly(0.27, -0.05, 0.40, 1.35, 0.13, 10),                         # barrel
       cyly(0.27, -0.05, 0.40, 0.75, 0.19, 10),                         # barrel sleeve
       cyly(0.27, -0.05, 1.25, 1.45, 0.17, 8),                          # muzzle brake
       box(0.18, 0.36, 0.55, 1.05, 0.10, 0.18)]                         # top rail
part(r, "Heavy_CannonArm", arm, "dark_metal", (0.90, 0, H + 0.05), rusty=True)
part(r, "Heavy_CannonMuzzle", [cyly(0.27, -0.05, 1.45, 1.455, 0.09, 8)], "red_optic", (0.90, 0, H + 0.05))
# small sensor mast on the left, and twin thrusters underneath
part(r, "Heavy_Mast", [cylz(-0.45, -0.35, 0.62, 1.05, 0.03, 6), box(-0.56, -0.34, -0.38, -0.32, 0.95, 1.05)], "dark_metal", (0, 0, H))
part(r, "Heavy_Thrusters", [cylz(x, -0.1, -0.66, -0.62, 0.17, 10) for x in (-0.35, 0.35)], "amber", (0, 0, H))

fix_normals(NEW)
finish()
for root in ("Drone_Sentry", "Drone_Gun", "Drone_Heavy"):
    ob = bpy.data.objects[root]
    meshes = [c for c in ob.children if c.type == "MESH"]
    zs = [(c.matrix_world @ Vector(p)).z for c in meshes for p in c.bound_box]
    xs = [(c.matrix_world @ Vector(p)).x - ob.location.x for c in meshes for p in c.bound_box]
    ys = [(c.matrix_world @ Vector(p)).y for c in meshes for p in c.bound_box]
    print("%s parts=%d  size x %.2f  y %.2f  z %.2f  (bottom %.2f top %.2f)" % (root, len(meshes), max(xs) - min(xs),
          max(ys) - min(ys), max(zs) - min(zs), min(zs), max(zs)))
