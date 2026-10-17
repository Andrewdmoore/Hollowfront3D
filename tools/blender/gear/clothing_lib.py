## Helpers for the clothing library (tools/blender/gear/build_clothing.py): wearable gear made from the packs' outfit
## parts, in the packs' character space (Blender world metres, +Z up, the character facing -Y, T-pose rest).
## tools/convert_clothing_parts.gd skins every piece to the body's skeleton from the v2 base body's weights
## (base_body_lib.py), so a piece only has to sit on the body in this rest pose.
##
##  - Rig: one frame's pack outfit parts ({part: {material: polygons}}) and bone heads / tails, imported from the FBX
##  - recolour(): the pack part with its materials renamed onto the clothing roles (MATERIALS below)
##  - Surface: ray casts against a part from around a bone axis -- the outer surface at (axis fraction, angle)
##  - slab(): a raised piece conforming to the surface over an (axis fraction x angle) range -- patches, scrap plates,
##    padding, stains -- and band(): one all the way round (tape, wraps, armbands, straps, cuffs); bolts()
##  - overlay(): the polygons of a part near some bones, pushed out along their normals (gloves over the hands)
## Material names are the roles Godot reads (CharacterBuilder, parts with "colors": "named"): Skin* = skin tone,
## Cloth_Primary / Cloth_Secondary = the starter outfit colours, Trim = the item's rarity colour, Patch = cleaner with
## rarity; every other name keeps its colour.
import bpy, bmesh, math, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import gear_lib as G
import appearance_lib as A

OUT_DIR = os.path.join(G.GEAR_DIR, "clothing")

## Clothing materials: name -> (base colour sRGB, roughness, metallic). Dull, worn frontier colours.
MATERIALS = {
    "Skin": ((0.8078, 0.6784, 0.5255), 0.85, 0.0),      # (the faces' own skin colour: body and head match as made)
    "Skin_Dark": ((0.8078, 0.6784, 0.5255), 0.85, 0.0),  # (shaded darker by CharacterBuilder)
    # underwear on the bare base bodies: plain dark neutral, tinted by the starter outfit's secondary colour if chosen
    "Cloth_Secondary_Underwear": ((0.2, 0.2, 0.21), 0.85, 0.0),
    "Undersuit": ((0.16, 0.17, 0.18), 0.8, 0.0),
    "Undersuit_Seam": ((0.22, 0.23, 0.24), 0.75, 0.0),
    "Boot_Basic": ((0.13, 0.12, 0.11), 0.8, 0.0),
    "Sole": ((0.07, 0.07, 0.07), 0.9, 0.0),
    "Cloth_Primary": ((0.36, 0.38, 0.27), 0.9, 0.0),
    "Cloth_Secondary": ((0.3, 0.27, 0.21), 0.9, 0.0),
    # each starter set's own colours (as made); the creator's starter outfit colours tint them (Cloth_Primary* /
    # Cloth_Secondary* are those roles)
    "Cloth_Primary_Recruit": ((0.36, 0.38, 0.27), 0.9, 0.0),
    "Cloth_Secondary_Recruit": ((0.33, 0.3, 0.22), 0.9, 0.0),
    "Cloth_Primary_Scrubs": ((0.74, 0.74, 0.68), 0.9, 0.0),
    "Cloth_Secondary_Scrubs": ((0.32, 0.4, 0.38), 0.9, 0.0),
    "Cloth_Primary_Recon": ((0.34, 0.3, 0.25), 0.92, 0.0),
    "Cloth_Secondary_Recon": ((0.55, 0.5, 0.4), 0.92, 0.0),
    "Canvas": ((0.42, 0.37, 0.29), 0.92, 0.0),
    "Canvas_Dark": ((0.24, 0.22, 0.18), 0.92, 0.0),
    "Padding": ((0.3, 0.31, 0.24), 0.9, 0.0),
    "Strap": ((0.17, 0.14, 0.11), 0.75, 0.0),
    "Boot_Worn": ((0.26, 0.2, 0.14), 0.85, 0.0),
    "Scuff": ((0.4, 0.33, 0.25), 0.9, 0.0),
    "Patch": ((0.33, 0.29, 0.22), 0.92, 0.0),
    "Stain": ((0.45, 0.36, 0.26), 0.95, 0.0),
    "Armband": ((0.82, 0.8, 0.74), 0.85, 0.0),
    "Armband_Cross": ((0.62, 0.1, 0.08), 0.8, 0.0),
    "Scarf": ((0.42, 0.33, 0.24), 0.95, 0.0),
    "Wrap": ((0.52, 0.47, 0.38), 0.95, 0.0),
    "Scrap_Plate": ((0.34, 0.33, 0.31), 0.6, 0.55),
    "Scrap_Rust": ((0.4, 0.24, 0.14), 0.85, 0.2),
    "Bolt": ((0.5, 0.48, 0.44), 0.4, 0.8),
    "Tape": ((0.5, 0.5, 0.48), 0.7, 0.0),
    "Glove": ((0.2, 0.18, 0.15), 0.8, 0.0),
    "Trim": ((0.3, 0.29, 0.27), 0.7, 0.3),
}

## The packs' material names (".00x" suffix dropped) never stand in: every part says what each becomes.
SKIN_NAMES = ("Skin",)


def mat(name):
    c, r, m = MATERIALS[name]
    return A.material(name, color=A._linear(c), roughness=r, metallic=m, energy=0.0)


def _base(name):
    return name.split(".")[0]


class Rig:
    """One frame's pack outfits: parts[(outfit, suffix)] = {pack material: polygons}, bones[name] = (head, tail)."""

    def __init__(self, body):
        self.body = body
        self.parts = {}
        self.bones = {}

    def part(self, outfit, suffix):
        key = (outfit, suffix)
        if key not in self.parts:
            self._import(outfit)
        return self.parts[key]

    def _import(self, outfit):
        path = os.path.join(A.PACK_FBX[self.body], outfit + ".fbx")
        before = set(bpy.data.objects)
        mats_before = set(bpy.data.materials)
        bpy.ops.import_scene.fbx(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        for o in new:
            if o.type == "ARMATURE" and not self.bones:
                for b in o.data.bones:
                    self.bones[b.name] = (o.matrix_world @ b.head_local, o.matrix_world @ b.tail_local)
            if o.type != "MESH":
                continue
            suffix = o.name.split("_")[-1] if "_" in o.name else o.name
            mw = o.matrix_world
            groups = {}
            for p in o.data.polygons:
                name = _base(o.material_slots[p.material_index].name) if o.material_slots else "Skin"
                groups.setdefault(name, []).append([mw @ o.data.vertices[i].co for i in p.vertices])
            self.parts[(outfit, suffix)] = groups
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        for m in set(bpy.data.materials) - mats_before:
            bpy.data.materials.remove(m)
        for block in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions):
            for x in list(block):
                if x.users == 0:
                    block.remove(x)

    def axis(self, bone, side=""):
        h, t = self.bones[bone + side]
        return h.copy(), t.copy()


def init_materials():
    """Makes every clothing material first, so pieces built by name pick up these colours."""
    for name in MATERIALS:
        mat(name)


def recolour(groups, default, mapping=None, drop=None):
    """{clothing material: polygons}: `groups` with pack materials renamed -- Skin* stays Skin, `mapping` (pack name ->
    clothing name) for the named ones, everything else becomes `default`; `drop` (polygon centre -> bool) leaves
    polygons out (a pack's built-in backpack)."""
    mapping = mapping or {}
    out = {}
    for name, polys in groups.items():
        new = mapping.get(name) or ("Skin" if name.startswith(SKIN_NAMES) else default)
        keep = polys if drop is None else [p for p in polys if not drop(sum(p, Vector()) / len(p))]
        out.setdefault(new, []).extend(keep)
    return out


def paint(groups, material, pred):
    """Moves the polygons whose centre passes `pred` into `material` (underwear painted on the body's own faces: it
    follows the surface exactly, so nothing pokes through). Changes `groups` in place."""
    moved = []
    for name in list(groups):
        keep = []
        for p in groups[name]:
            (moved if pred(sum(p, Vector()) / len(p)) else keep).append(p)
        groups[name] = keep
    groups.setdefault(material, []).extend(moved)


def slim_sleeves(groups, rig, keep=("Skin",)):
    """Pulls a shirt's sleeves in onto the arms (T-pose: along x): every vertex past the shoulder that isn't bare
    skin moves towards the arm axis, down to the bare arm's radius further out (+2 mm), fading in over 6 cm from the
    shoulder -- so a pack shirt recoloured as skin reads as a bare arm, no sleeve hem. Changes `groups` in place."""
    for side, sx in ((".L", 1.0), (".R", -1.0)):
        s0 = rig.bones["UpperArm" + side][0]
        e1 = rig.bones["LowerArm" + side][1]
        def axis_at(x):
            t = (x - s0.x) / (e1.x - s0.x)
            return s0.lerp(e1, max(0.0, min(1.0, t)))
        def radius(v):
            a = axis_at(v.x)
            return ((v.y - a.y) ** 2 + (v.z - a.z) ** 2) ** 0.5
        cloth = [v for name, polys in groups.items() if not name.startswith(keep) for p in polys for v in p if v.x * sx > abs(s0.x) + 0.02]
        skin = [v for name, polys in groups.items() if name.startswith(keep) for p in polys for v in p
                if abs(e1.x) - 0.05 > v.x * sx > abs(s0.x) + 0.02]
        if not cloth or not skin:
            continue
        end = max(v.x * sx for v in cloth)              # the sleeve hem
        near = [v for v in skin if end < v.x * sx < end + 0.04] or skin
        target = max(radius(v) for v in near) + 0.002
        for polys in groups.values():
            for p in polys:
                for v in p:
                    d = v.x * sx - abs(s0.x)
                    if d <= 0.0 or v.x * sx > end + 0.001:
                        continue
                    a = axis_at(v.x)
                    r = radius(v)
                    if r <= target:
                        continue
                    w = min(1.0, d / 0.06)
                    k = (r - (r - target) * w) / r
                    v.y = a.y + (v.y - a.y) * k
                    v.z = a.z + (v.z - a.z) * k


def angle_of(a, b, direction, front=Vector((0, -1, 0))):
    """The angle (degrees, as Surface.at counts it) of a world direction round the axis a -> b."""
    ax = (b - a).normalized()
    u = (front - ax * front.dot(ax)).normalized()
    v = ax.cross(u).normalized()
    return math.degrees(math.atan2(direction.dot(v), direction.dot(u)))


def ellipsoid_shell(center, radii, el0, el1, thick, n_az=20, n_el=6, az0=0.0, az1=360.0):
    """Polygons of a closed shell on an ellipsoid (radii x, y, z) between elevations el0..el1 (degrees, 90 = top) and
    azimuths az0..az1 (0 = front, -Y), `thick` deep inwards: a helmet dome, or a strip on one (tape, a rim)."""
    full = abs(az1 - az0) >= 359.9
    na = n_az
    def pt(az, el, inset):
        a, e = math.radians(az), math.radians(el)
        d = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        return center + Vector((d.x * (radii.x - inset), d.y * (radii.y - inset), d.z * (radii.z - inset)))
    cols = na if full else na + 1
    outer, inner = [], []
    for i in range(n_el + 1):
        el = el0 + (el1 - el0) * i / n_el
        ro, ri = [], []
        for j in range(cols):
            az = az0 + (az1 - az0) * j / na
            ro.append(pt(az, el, 0.0))
            ri.append(pt(az, el, thick))
        outer.append(ro)
        inner.append(ri)
    polys = []
    for i in range(n_el):
        for j in range(cols if full else cols - 1):
            j2 = (j + 1) % cols
            polys.append([outer[i][j], outer[i][j2], outer[i + 1][j2], outer[i + 1][j]])
            polys.append([inner[i][j], inner[i + 1][j], inner[i + 1][j2], inner[i][j2]])
    for j in range(cols if full else cols - 1):
        j2 = (j + 1) % cols
        polys.append([outer[0][j], inner[0][j], inner[0][j2], outer[0][j2]])
        polys.append([outer[n_el][j], outer[n_el][j2], inner[n_el][j2], inner[n_el][j]])
    if not full:
        for i in range(n_el):
            polys.append([outer[i][0], outer[i + 1][0], inner[i + 1][0], inner[i][0]])
            polys.append([outer[i][-1], inner[i][-1], inner[i + 1][-1], outer[i + 1][-1]])
    return polys


class Surface:
    """Ray casts against polygons (a pack part, or several merged)."""

    def __init__(self, *group_sets):
        verts, faces, index = [], [], {}
        for groups in group_sets:
            for polys in groups.values():
                for poly in polys:
                    f = []
                    for v in poly:
                        k = A._key(v)
                        if k not in index:
                            index[k] = len(verts)
                            verts.append(v)
                        f.append(index[k])
                    faces.append(f)
        self.tree = BVHTree.FromPolygons(verts, faces)

    def at(self, a, b, t, angle_deg, front=Vector((0, -1, 0)), reach=0.6):
        """(point, outward direction) on the outer surface around the axis a -> b at fraction t, angle_deg round from
        `front` (towards axis x front); None if the ray misses. The ray comes in from just outside this part's own
        surface (found from the axis outwards), so a band round one leg never lands on the other."""
        ax = (b - a).normalized()
        u = (front - ax * front.dot(ax)).normalized()
        v = ax.cross(u).normalized()
        ang = math.radians(angle_deg)
        d = (u * math.cos(ang) + v * math.sin(ang)).normalized()
        p = a.lerp(b, t)
        inner, _, _, dist = self.tree.ray_cast(p, d, reach)
        if inner is not None:
            reach = min(reach, dist + 0.06)
        hit, n, _, _ = self.tree.ray_cast(p + d * reach, -d, reach)
        if hit is None:
            return None
        n = n.normalized()
        if n.dot(d) < 0:
            n = -n
        return hit, (n * 0.5 + d * 0.5).normalized()


def slab(surf, a, b, t0, t1, ang0, ang1, lift, thick, nt=4, na=4, front=Vector((0, -1, 0)), closed=False, wobble=0.0,
         seed=0):
    """Polygons of a raised piece on the surface over axis fractions t0..t1 and angles ang0..ang1 (degrees round the
    axis from `front`): its underside `lift` off the surface, `thick` deep. closed: all the way round (a band)."""
    na_pts = na if closed else na + 1
    grid = []
    for i in range(nt + 1):
        t = t0 + (t1 - t0) * i / nt
        row = []
        for j in range(na_pts):
            ang = ang0 + (ang1 - ang0) * j / (na if not closed else na)
            if closed:
                ang = ang0 + 360.0 * j / na
            h = surf.at(a, b, t, ang, front)
            if h is None:
                return []
            p, d = h
            w = wobble * math.sin(seed * 12.9898 + i * 4.1 + j * 7.3) if wobble else 0.0
            row.append((p + d * (lift + w * 0.5), p + d * (lift + thick + w)))
        grid.append(row)
    polys = []
    cols = na_pts
    for i in range(nt):
        for j in range(cols if closed else cols - 1):
            j2 = (j + 1) % cols
            lo = [grid[i][j][0], grid[i][j2][0], grid[i + 1][j2][0], grid[i + 1][j][0]]
            hi = [grid[i][j][1], grid[i + 1][j][1], grid[i + 1][j2][1], grid[i][j2][1]]
            polys.append(list(reversed(lo)))
            polys.append(hi)
    # rims: along the t edges, and the angle edges when open
    for j in range(cols if closed else cols - 1):
        j2 = (j + 1) % cols
        for i, flip in ((0, False), (nt, True)):
            q = [grid[i][j][0], grid[i][j2][0], grid[i][j2][1], grid[i][j][1]]
            polys.append(list(reversed(q)) if flip else q)
    if not closed:
        for i in range(nt):
            for j, flip in ((0, True), (cols - 1, False)):
                q = [grid[i][j][0], grid[i + 1][j][0], grid[i + 1][j][1], grid[i][j][1]]
                polys.append(list(reversed(q)) if flip else q)
    return polys


def band(surf, a, b, t, width, lift, thick, n=14, front=Vector((0, -1, 0)), wobble=0.0, seed=0):
    """A ring round the axis at fraction t, `width` metres wide along the axis."""
    L = (b - a).length
    dt = width / L * 0.5
    return slab(surf, a, b, t - dt, t + dt, 0.0, 360.0, lift, thick, nt=1, na=n, front=front, closed=True,
                wobble=wobble, seed=seed)


def bolts(points, size=0.007):
    """Small cubes (bolt heads) at (point, outward direction) pairs."""
    polys = []
    for p, d in points:
        c = p + d * size * 0.5
        u = d.orthogonal().normalized() * size * 0.5
        v = d.cross(u).normalized() * size * 0.5
        w = d * size * 0.5
        corners = [c + sx * u + sy * v + sz * w for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        # (cube faces from the 8 corners: index bits x, y, z)
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            polys.append([corners[k] for k in f])
    return polys


def slab_points(surf, a, b, ts, angs, lift, front=Vector((0, -1, 0))):
    """(point, direction) pairs on the surface (lifted) at every (t, angle) combination -- where bolts go."""
    out = []
    for t in ts:
        for ang in angs:
            h = surf.at(a, b, t, ang, front)
            if h:
                out.append((h[0] + h[1] * lift, h[1]))
    return out


def overlay(groups, near, push, keep=None):
    """{material: polygons} of the polygons of `groups` whose centre is within reach of a bone segment in `near`
    ([(head, tail, radius), ...]) and passes `keep` (centre -> bool), every vertex pushed `push` along its averaged
    normal (a shell over that region: gloves)."""
    def close(c):
        for h, t, r in near:
            ab = t - h
            s = max(0.0, min(1.0, (c - h).dot(ab) / ab.length_squared))
            if (h + ab * s - c).length <= r:
                return True
        return False
    picked = []
    for polys in groups.values():
        for poly in polys:
            c = sum(poly, Vector()) / len(poly)
            if close(c) and (keep is None or keep(c)):
                picked.append(poly)
    normals = {}
    for poly in picked:
        n = (poly[1] - poly[0]).cross(poly[2] - poly[0])
        if n.length > 0:
            n.normalize()
            for v in poly:
                normals.setdefault(A._key(v), Vector()).__iadd__(n)
    out = []
    for poly in picked:
        out.append([v + normals.get(A._key(v), Vector()).normalized() * push for v in poly])
    return out


def build(name, part_groups, extra_groups):
    """One object: the recoloured pack part (as is) plus the added pieces (closed solids, normals recalculated)."""
    init_materials()
    base = A.mesh_object(name, part_groups, merge=1e-6, recalc=False) if part_groups else None
    extras = {k: v for k, v in extra_groups.items() if v}
    if not extras:
        return base
    add = A.mesh_object(name + "_add", extras, merge=1e-6, recalc=True)
    if base is None:
        add.name = name
        return add
    bpy.ops.object.select_all(action="DESELECT")
    base.select_set(True)
    add.select_set(True)
    bpy.context.view_layer.objects.active = base
    bpy.ops.object.join()
    return base
