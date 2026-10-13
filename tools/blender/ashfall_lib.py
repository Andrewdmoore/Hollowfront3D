## Shared helpers for the Ashfall Station pass: flat-shaded atlas props built from boxes/prisms/cylinders.
import bpy, bmesh, math
from mathutils import Vector, Matrix

SIZE, T, PAD = 1024, 64, 4
IN_PX = T - 2 * PAD
TONE_NAMES = ["ash_grey", "ash_grey_dark", "dark_metal", "concrete", "rust", "floor_metal", "cyan", "amber",
              "sand_light", "sand_ash", "packed_dirt", "hazard", "wood", "wood_dark", "glass_dark", "olive",
              "coolant", "white_panel", "screen", "rock", "sign_paint", "bulb"]
EMISSIVE = {"cyan", "amber", "coolant", "white_panel", "screen", "bulb"}
TI = {n: i for i, n in enumerate(TONE_NAMES)}
V_SOLID, V_WALL, V_WORN, V_RUST, V_LIGHT, V_DARK, V_EMIT, V_SPECK = range(8)
STRUCT = {"ash_grey", "ash_grey_dark", "concrete"}
WORN = {"dark_metal", "floor_metal", "olive", "wood", "wood_dark"}
M_ATLAS = bpy.data.materials["M_Outpost_Atlas"]
M_EMIT = bpy.data.materials["M_Outpost_Atlas_Emissive"]
Z = Vector((0, 0, 1))
NEW = []


def tile_uv(tone, variant, u, v):
    ti = TI[tone]
    row, c = ti // 2, (ti % 2) * 8 + variant
    e = 0.5 / IN_PX
    u = min(max(u, e), 1 - e); v = min(max(v, e), 1 - e)
    return ((c * T + PAD + u * IN_PX) / SIZE, (row * T + PAD + v * IN_PX) / SIZE)


def map_object(ob):
    """Same projection rules as the retexture pass (atlas_uv.py)."""
    tone = ob["atlas_tone"]
    emissive = tone in EMISSIVE
    mw = ob.matrix_world
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    for layer in list(bm.loops.layers.uv):
        bm.loops.layers.uv.remove(layer)
    uvl = bm.loops.layers.uv.new("UVMap")
    zs = [(mw @ v.co).z for v in bm.verts]
    zmin = min(zs) if zs else 0
    nmat = mw.to_3x3().inverted().transposed()
    rustish = ob.get("rusty", False)
    for f in bm.faces:
        f.smooth = False
        n = (nmat @ f.normal).normalized()
        P = [mw @ l.vert.co for l in f.loops]
        vertical = abs(n.z) < 0.35
        if vertical:
            t = Vector((-n.y, n.x, 0)).normalized() if Vector((n.x, n.y, 0)).length > 1e-6 else Vector((1, 0, 0))
            b = Z
        else:
            le = max(f.edges, key=lambda e: e.calc_length())
            t = (mw.to_3x3() @ (le.verts[1].co - le.verts[0].co)).normalized()
            b = n.cross(t).normalized()
        us = [p.dot(t) for p in P]; vs = [p.dot(b) for p in P]
        u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
        wu, wv = max(u1 - u0, 1e-6), max(v1 - v0, 1e-6)
        def nu(x):
            r = (x - u0) / wu
            return 0.5 + (r - 0.5) * 0.3 if wu < 0.12 else r
        def nv(x):
            r = (x - v0) / wv
            return 0.5 + (r - 0.5) * 0.3 if wv < 0.12 else r
        if emissive:
            var, mode = V_EMIT, "point"
        elif tone in ("glass_dark", "hazard", "sign_paint"):
            var, mode = V_SOLID, "point"
        elif tone == "rock":
            var, mode = V_SPECK, "face"
        elif tone == "rust" or rustish:
            var, mode = (V_RUST, "face") if vertical else (V_WORN, "face")
        elif tone in WORN:
            var, mode = V_WORN, "face"
        elif tone in STRUCT:
            if vertical:
                var, mode = V_WALL, "height"
            elif n.z < -0.35:
                var, mode = V_DARK, "point"
            else:
                var, mode = V_SOLID, "point"
        else:
            var, mode = V_SOLID, "point"
        if ob.get("dark_variant"):
            var, mode = V_DARK, "point"
        for l, p, uu, vv in zip(f.loops, P, us, vs):
            if mode == "point":
                l[uvl].uv = tile_uv(tone, var, 0.5, 0.5)
            elif mode == "height":
                l[uvl].uv = tile_uv(tone, var, nu(uu), (p.z - zmin) / 3.0)
            else:
                l[uvl].uv = tile_uv(tone, var, nu(uu), nv(vv))
    bm.to_mesh(me); bm.free()
    me.uv_layers["UVMap"].active = True
    me.uv_layers["UVMap"].active_render = True
    me.materials.clear()
    me.materials.append(M_EMIT if emissive else M_ATLAS)


# ---------------------------------------------------------------- primitive parts (vertex list, face list)
def prism(pts2, z0, z1):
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


def cbox(cx, cy, cz, sx, sy, sz):
    """Box from centre + size."""
    return box(cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2, cz - sz / 2, cz + sz / 2)


def cylz(cx, cy, z0, z1, r, seg=10, r1=None):
    """Vertical cylinder / frustum (r at z0, r1 at z1)."""
    r1 = r if r1 is None else r1
    v = [(cx + r * math.cos(2 * math.pi * k / seg), cy + r * math.sin(2 * math.pi * k / seg), z0) for k in range(seg)]
    v += [(cx + r1 * math.cos(2 * math.pi * k / seg), cy + r1 * math.sin(2 * math.pi * k / seg), z1) for k in range(seg)]
    f = [tuple(reversed(range(seg))), tuple(range(seg, 2 * seg))]
    for k in range(seg):
        j = (k + 1) % seg
        f.append((k, j, seg + j, seg + k))
    return v, f


def cylx(x0, x1, y, z, r, seg=10, r1=None):
    """Cylinder along X."""
    r1 = r if r1 is None else r1
    v = [(x0, y + r * math.cos(2 * math.pi * k / seg), z + r * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
    v += [(x1, y + r1 * math.cos(2 * math.pi * k / seg), z + r1 * math.sin(2 * math.pi * k / seg)) for k in range(seg)]
    f = [tuple(range(seg)), tuple(reversed(range(seg, 2 * seg)))]
    for k in range(seg):
        j = (k + 1) % seg
        f.append((j, k, seg + k, seg + j))
    return v, f


def ring(cx, cy, z0, z1, r_in, r_out, seg=24):
    """Flat annulus prism (closed)."""
    v = []
    for z in (z0, z1):
        for r in (r_out, r_in):
            v += [(cx + r * math.cos(2 * math.pi * k / seg), cy + r * math.sin(2 * math.pi * k / seg), z) for k in range(seg)]
    oB, iB, oT, iT = 0, seg, 2 * seg, 3 * seg
    f = []
    for k in range(seg):
        j = (k + 1) % seg
        f.append((oT + k, oT + j, iT + j, iT + k))      # top
        f.append((oB + j, oB + k, iB + k, iB + j))      # bottom
        f.append((oB + k, oB + j, oT + j, oT + k))      # outer
        f.append((iB + j, iB + k, iT + k, iT + j))      # inner
    return v, f


def xform(part, m):
    v, f = part
    return [tuple(m @ Vector(p)) for p in v], f


def rotz(part, a, about=(0, 0, 0)):
    return xform(part, Matrix.Translation(about) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation(-Vector(about)))


def rotx(part, a, about=(0, 0, 0)):
    return xform(part, Matrix.Translation(about) @ Matrix.Rotation(a, 4, "X") @ Matrix.Translation(-Vector(about)))


def roty(part, a, about=(0, 0, 0)):
    return xform(part, Matrix.Translation(about) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Translation(-Vector(about)))


# ---------------------------------------------------------------- objects
def collection(name, parent=None):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c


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


class Frame:
    """Local placement frame: origin (x, y, z) + yaw. Converts local positions to world."""
    def __init__(self, origin=(0, 0, 0), yaw=0.0):
        self.o = Vector(origin); self.yaw = yaw
    def at(self, x, y, z=0.0):
        c, s = math.cos(self.yaw), math.sin(self.yaw)
        return Vector((self.o.x + c * x - s * y, self.o.y + s * x + c * y, self.o.z + z))


WORLD = Frame()


def obj(name, parts, tone, coll, frame=WORLD, at=(0, 0, 0), yaw=0.0, **props):
    """Mesh object at frame-local position `at` with local yaw; geometry in object space."""
    remove(name)
    verts, faces = [], []
    for v, f in parts:
        o = len(verts)
        verts += v
        faces += [tuple(i + o for i in fc) for fc in f]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate(); me.update()
    ob = bpy.data.objects.new(name, me)
    ob.location = frame.at(*at)
    ob.rotation_euler = (0, 0, frame.yaw + yaw)
    ob["atlas_tone"] = tone
    for k, v in props.items():
        ob[k] = v
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


def light(name, frame, at, energy, color, coll="Lights", kind="POINT", radius=0.1):
    remove(name)
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy; ld.color = color; ld.shadow_soft_size = radius
    ob = bpy.data.objects.new(name, ld)
    ob.location = frame.at(*at)
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


def empty(name, frame, at, yaw=0.0, coll="NPC_Spawns", kind="ARROWS", size=0.5):
    remove(name)
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_type = kind; ob.empty_display_size = size
    ob.location = frame.at(*at)
    ob.rotation_euler = (0, 0, frame.yaw + yaw)
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


def finish():
    bpy.context.view_layer.update()
    n = 0
    for name in NEW:
        ob = bpy.data.objects.get(name)
        if ob and ob.type == "MESH" and "atlas_tone" in ob:
            map_object(ob); n += 1
    lst = list(bpy.context.scene.get("ashfall_new_objects", []))
    lst += [x for x in NEW if x not in lst]
    bpy.context.scene["ashfall_new_objects"] = lst
    print("mapped", n, "objects; total new this pass", len(NEW))
