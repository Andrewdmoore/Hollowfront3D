## Helpers for the character appearance library (tools/blender/gear/build_appearance.py). See README.md next to this file.
##
## Everything is modelled in the packs' character space: Blender world metres, +Z up, the face looking down -Y, the
## Head bone at (0, -0.043, 1.587) for both frames. tools/convert_appearance_parts.gd maps that space onto the converted
## character parts (x 0.01, the FBX's centimetres) and skins each piece: faces by the original head's weights, every
## other piece fully to the Head bone.
##
##  - pack heads: import a pack outfit's head and split it by material / connected island (skin, eyes, hair, brows, hats)
##  - meshes: build objects from polygon lists, merge, flat shading, solidify
##  - HeadSurface: ray casts against a head (or several) from a centre: the outermost surface in a direction, or a point
##    projected from the front
##  - generators in the chunky flat-shaded style: radial shells (hair, beards: a grid of directions around the head,
##    each pushed off the surface by a per-style offset and masked by a per-style region), tubes, blobs, decal strips
##    projected onto the face, tori
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

import gear_lib as G

PACKS = os.path.join(G.REPO, "assets", "packs", "Characters")
PACK_FBX = {
    "masculine": os.path.join(PACKS, "Ultimate Modular Men- Feb 2022", "Humanoid Rig", "Individual Characters", "FBX"),
    "feminine": os.path.join(PACKS, "Ultimate Modular Women - April 2022", "Humanoid Rigs", "Individual Characters", "FBX"),
}
OUT_DIR = os.path.join(G.GEAR_DIR, "appearance")


# ---------------------------------------------------------------- materials

## Material name -> (base colour (sRGB), roughness, metallic, emission energy). The names are the roles Godot reads
## (CharacterBuilder): Skin*, Eye, Hair*, FacialHair*, Brow, Scar, Glow; anything else keeps its colour.
MATS = {
    "Skin": ((0.89, 0.69, 0.55), 0.85, 0.0, 0.0),
    "Eye": ((0.08, 0.06, 0.05), 0.4, 0.0, 0.0),
    "Hair": ((0.24, 0.16, 0.1), 0.9, 0.0, 0.0),
    "Hair_Dark": ((0.16, 0.11, 0.07), 0.9, 0.0, 0.0),
    "Hair_Shaved": ((0.2, 0.14, 0.1), 0.95, 0.0, 0.0),
    "Hair_Tie": ((0.08, 0.08, 0.09), 0.7, 0.0, 0.0),
    "FacialHair": ((0.22, 0.15, 0.09), 0.9, 0.0, 0.0),
    "FacialHair_Stubble": ((0.22, 0.15, 0.09), 0.95, 0.0, 0.0),
    "Brow": ((0.2, 0.13, 0.08), 0.9, 0.0, 0.0),
    "Scar": ((0.78, 0.5, 0.45), 0.7, 0.0, 0.0),
    "Lip": ((0.7, 0.42, 0.38), 0.6, 0.0, 0.0),
    "Mouth": ((0.18, 0.07, 0.07), 0.8, 0.0, 0.0),
    "Paint_Red": ((0.55, 0.07, 0.05), 0.8, 0.0, 0.0),
    "Paint_White": ((0.88, 0.87, 0.82), 0.8, 0.0, 0.0),
    "Paint_Ink": ((0.07, 0.09, 0.16), 0.8, 0.0, 0.0),
    "Paint_Teal": ((0.1, 0.55, 0.55), 0.7, 0.0, 0.0),
    "Metal_Silver": ((0.78, 0.78, 0.8), 0.3, 0.9, 0.0),
    "Metal_Gold": ((0.9, 0.68, 0.25), 0.3, 0.9, 0.0),
    "Leather": ((0.09, 0.08, 0.07), 0.75, 0.0, 0.0),
    "Implant_Metal": ((0.22, 0.24, 0.27), 0.35, 0.85, 0.0),
    "Glow": ((0.25, 0.9, 1.0), 0.3, 0.0, 4.0),
}


def _linear(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def material(name, color=None, roughness=None, metallic=None, energy=None):
    """The material `name` (made once). Pack colours keep their own base colour (`color`)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    c, r, mt, e = MATS.get(name, ((0.5, 0.5, 0.5), 0.8, 0.0, 0.0))
    c = color or _linear(c)                   # (MATS colours are sRGB; pack colours come in linear already)
    r = roughness if roughness is not None else r
    mt = metallic if metallic is not None else mt
    e = energy if energy is not None else e
    m = G.flat_material(name, tuple(c[:3]), r, mt, emission=tuple(c[:3]) if e > 0 else None, energy=e)
    m.diffuse_color = (*c[:3], 1.0)           # (the viewport / Workbench preview colour)
    return m


# ---------------------------------------------------------------- pack heads

def _pack_mat_color(mat):
    if mat and mat.use_nodes:
        n = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if n:
            return tuple(n.inputs["Base Color"].default_value[:3])
    return tuple(mat.diffuse_color[:3]) if mat else (0.5, 0.5, 0.5)


def import_pack_head(body, outfit):
    """{material name: {"color": rgb, "polys": [[Vector, ...], ...]}} of `outfit`'s head mesh, in world space."""
    path = os.path.join(PACK_FBX[body], outfit + ".fbx")
    before = set(bpy.data.objects)
    mats_before = set(bpy.data.materials)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    head = next(o for o in new if o.type == "MESH" and o.name.lower().endswith("head"))
    mw = head.matrix_world
    out = {}
    for p in head.data.polygons:
        slot = head.material_slots[p.material_index]
        name = slot.name.split(".")[0]
        g = out.setdefault(name, {"color": _pack_mat_color(slot.material), "polys": []})
        g["polys"].append([mw @ head.data.vertices[i].co for i in p.vertices])
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for m in set(bpy.data.materials) - mats_before:      # the pack's materials never stand in for ours
        bpy.data.materials.remove(m)
    for block in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions):
        for x in list(block):
            if x.users == 0:
                block.remove(x)
    return out


def _key(v):
    return (round(v.x, 5), round(v.y, 5), round(v.z, 5))


def islands(polys):
    """Connected islands (sharing a vertex position) of a polygon list."""
    parent = list(range(len(polys)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    seen = {}
    for i, p in enumerate(polys):
        for v in p:
            k = _key(v)
            if k in seen:
                a, b = find(i), find(seen[k])
                if a != b:
                    parent[a] = b
            else:
                seen[k] = i
    groups = {}
    for i in range(len(polys)):
        groups.setdefault(find(i), []).append(polys[i])
    return list(groups.values())


def bbox(points):
    mn = Vector((min(p.x for p in points), min(p.y for p in points), min(p.z for p in points)))
    mx = Vector((max(p.x for p in points), max(p.y for p in points), max(p.z for p in points)))
    return mn, mx


def split_brows(polys, eye_top):
    """(hair polys, brow polys): brows are the small islands just above the eyes at the front of the face."""
    hair, brows = [], []
    for isl in islands(polys):
        pts = [v for p in isl for v in p]
        mn, mx = bbox(pts)
        size = mx - mn
        if mn.z > eye_top - 0.01 and mx.z < eye_top + 0.04 and mx.y < -0.11 and size.x < 0.07 and size.z < 0.03:
            brows.extend(isl)
        else:
            hair.extend(isl)
    return hair, brows


# ---------------------------------------------------------------- meshes

def mesh_object(name, groups, merge=1e-5, flat=True, recalc=True):
    """An object from {material name: polygon list} (each polygon a list of Vectors), one material slot per group."""
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    index = {}
    mats = []
    for mname, polys in groups.items():
        if not polys:
            continue
        mi = len(mats)
        mats.append(mname)
        for poly in polys:
            vs = []
            for v in poly:
                k = _key(v)
                if k not in index:
                    index[k] = bm.verts.new(v)
                vs.append(index[k])
            if len(set(vs)) < 3:
                continue
            try:
                f = bm.faces.new(vs)
            except ValueError:          # (a duplicate face)
                continue
            f.material_index = mi
    if merge:
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge)
    if recalc:                      # every piece is made of closed solids: normals face out (Godot culls back faces)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for mname in mats:
        me.materials.append(material(mname))
    for p in me.polygons:
        p.use_smooth = not flat
    return ob


def object_polys(ob):
    """{material name: polygon list} of an object (world space)."""
    out = {}
    mw = ob.matrix_world
    for p in ob.data.polygons:
        name = ob.material_slots[p.material_index].name.split(".")[0] if ob.material_slots else "Skin"
        out.setdefault(name, []).append([mw @ ob.data.vertices[i].co for i in p.vertices])
    return out


def merge_groups(*gs):
    out = {}
    for g in gs:
        for k, v in g.items():
            out.setdefault(k, []).extend(v)
    return out


def solidify(ob, thickness, offset=-1.0):
    m = ob.modifiers.new("solid", "SOLIDIFY")
    m.thickness = thickness
    m.offset = offset
    m.use_even_offset = True
    m.use_quality_normals = True
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(object=ob):
        bpy.ops.object.modifier_apply(modifier=m.name)


def remove(ob):
    me = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    if me and me.users == 0:
        bpy.data.meshes.remove(me)


# ---------------------------------------------------------------- head surface

class HeadSurface:
    """Ray casts against one or more head objects."""

    def __init__(self, objects, center):
        dg = bpy.context.evaluated_depsgraph_get()
        self.trees = [BVHTree.FromObject(o, dg) for o in objects]
        self.c = Vector(center)

    def outer(self, d, far=0.5):
        """Distance from the centre to the outermost surface along direction `d` (None: no hit)."""
        d = d.normalized()
        o = self.c + d * far
        best = None
        for t in self.trees:
            hit = t.ray_cast(o, -d, far * 2)
            if hit[0] is not None:
                r = (hit[0] - self.c).dot(d)
                best = r if best is None else max(best, r)
        return best

    def front(self, x, z, y0=-0.5):
        """(point, normal) where a ray from the front (along +Y) at (x, z) first hits the head; (None, None) if none."""
        best = None
        for t in self.trees:
            hit = t.ray_cast(Vector((x, y0, z)), Vector((0, 1, 0)), 1.0)
            if hit[0] is not None and (best is None or hit[3] < best[3]):
                best = hit
        return (best[0], best[1]) if best else (None, None)

    def nearest(self, p):
        best = None
        for t in self.trees:
            hit = t.find_nearest(p)
            if hit[0] is not None and (best is None or hit[3] < best[3]):
                best = hit
        return best


def direction(az, el):
    """Unit direction: az 0 = the face (-Y), +az towards +X; el up from the horizontal (radians)."""
    return Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))


# ---------------------------------------------------------------- generators

def radial_shell(name, surf, point_fn, n_az=24, el_lo=-70.0, el_hi=84.0, n_el=22, mat="Hair", thickness=0.006,
                 az_lo=-180.0, az_hi=180.0, cap=True, seat=0.002):
    """A shell over the head: a grid of directions (azimuth x elevation, degrees); point_fn(az, el, d, r) gives the
    grid point (or None to leave it out) for the direction d whose outer surface is r from the centre. Faces need all
    four corners. With cap (and a full turn), the top row closes with a fan. Closed and seated on the head (seat, m):
    its inner surface lies `seat` under the head's surface and a rim joins the two along every edge, so no gap
    between hair and scalp shows the shell's inside or the background; seat None: solidified inwards by `thickness`."""
    wrap = az_hi - az_lo >= 359.9
    cols = n_az if wrap else n_az + 1
    grid = []
    inner = []
    for j in range(n_el + 1):
        el = math.radians(el_lo + (el_hi - el_lo) * j / n_el)
        row, irow = [], []
        for i in range(cols):
            az = math.radians(az_lo + (az_hi - az_lo) * i / n_az)
            d = direction(az, el)
            r = surf.outer(d)
            row.append(point_fn(az, el, d, r) if r is not None else None)
            irow.append(surf.c + d * (r - (seat or 0.0)) if r is not None else None)
        grid.append(row)
        inner.append(irow)
    quads = []
    for j in range(n_el):
        for i in range(cols if wrap else cols - 1):
            i2 = (i + 1) % cols
            q = [(j, i), (j, i2), (j + 1, i2), (j + 1, i)]
            if all(grid[a][b] is not None for a, b in q):
                quads.append(q)
    apex = apex_in = None
    if cap and wrap and all(p is not None for p in grid[n_el]):
        d = Vector((0, 0, 1))
        r = surf.outer(d)
        apex = point_fn(0.0, math.pi / 2, d, r) if r is not None else None
        apex_in = surf.c + d * (r - (seat or 0.0)) if apex is not None else None
    polys = [[grid[a][b] for a, b in q] for q in quads]
    if apex is not None:
        polys += [[grid[n_el][i], grid[n_el][(i + 1) % cols], apex] for i in range(cols)]
    if not polys:
        return None
    if seat is not None:
        polys += [[inner[a][b] for a, b in reversed(q)] for q in quads]
        if apex is not None:
            polys += [[apex_in, inner[n_el][(i + 1) % cols], inner[n_el][i]] for i in range(cols)]
        used = {}
        for q in quads:
            for k in range(4):
                e = tuple(sorted((q[k], q[(k + 1) % 4])))
                used[e] = used.get(e, 0) + 1
        if apex is not None:
            for i in range(cols):
                e = tuple(sorted(((n_el, i), (n_el, (i + 1) % cols))))
                used[e] = used.get(e, 0) + 1
        for (a, b), n in used.items():
            if n == 1:                                          # an open edge: a rim down to the inner surface
                polys.append([grid[a[0]][a[1]], grid[b[0]][b[1]], inner[b[0]][b[1]], inner[a[0]][a[1]]])
    ob = mesh_object(name, {mat: polys})
    _orient_outward(ob, surf.c)
    if seat is None and thickness > 0:
        solidify(ob, thickness)
    return ob


def _orient_outward(ob, c):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    out = sum((f.normal.dot(f.calc_center_median() - c) for f in bm.faces), 0.0)
    if out < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def ring_points(center, axis, radius, n, phase=0.0):
    axis = axis.normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u).normalized()
    return [center + (u * math.cos(phase + 2 * math.pi * k / n) + v * math.sin(phase + 2 * math.pi * k / n)) * radius
            for k in range(n)]


def tube(points, radii, sides=6, cap_ends=True, twist=0.0):
    """Polygons of a tapered tube through `points` (radius per point)."""
    rings = []
    prev_u = None
    for i, p in enumerate(points):
        t = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if prev_u is None:
            prev_u = t.orthogonal().normalized()
        u = (prev_u - t * prev_u.dot(t)).normalized()
        prev_u = u
        v = t.cross(u).normalized()
        a0 = twist * i
        rings.append([p + (u * math.cos(a0 + 2 * math.pi * k / sides) + v * math.sin(a0 + 2 * math.pi * k / sides)) * radii[i]
                      for k in range(sides)])
    polys = []
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            polys.append([rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]])
    if cap_ends:
        polys.append(list(reversed(rings[0])))
        polys.append(list(rings[-1]))
    return polys


def blob(center, radii, rot=None, seg=6, rings=4):
    """Polygons of a low-poly ellipsoid."""
    rot = rot or Matrix.Identity(3)
    pts = []
    for j in range(1, rings):
        el = -math.pi / 2 + math.pi * j / rings
        pts.append([center + rot @ Vector((math.cos(el) * math.cos(2 * math.pi * k / seg) * radii[0],
                                           math.cos(el) * math.sin(2 * math.pi * k / seg) * radii[1],
                                           math.sin(el) * radii[2])) for k in range(seg)])
    bot = center + rot @ Vector((0, 0, -radii[2]))
    top = center + rot @ Vector((0, 0, radii[2]))
    polys = []
    for k in range(seg):
        k2 = (k + 1) % seg
        polys.append([bot, pts[0][k2], pts[0][k]])
        polys.append([top, pts[-1][k], pts[-1][k2]])
        for j in range(len(pts) - 1):
            polys.append([pts[j][k], pts[j][k2], pts[j + 1][k2], pts[j + 1][k]])
    return polys


def torus(center, axis, radius, tube_r, seg=10, sides=4):
    axis = axis.normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u).normalized()
    rings = []
    for k in range(seg):
        a = 2 * math.pi * k / seg
        p = center + (u * math.cos(a) + v * math.sin(a)) * radius
        radial = (p - center).normalized()
        rings.append([p + (radial * math.cos(2 * math.pi * s / sides) + axis * math.sin(2 * math.pi * s / sides)) * tube_r
                      for s in range(sides)])
    polys = []
    for k in range(seg):
        k2 = (k + 1) % seg
        for s in range(sides):
            s2 = (s + 1) % sides
            polys.append([rings[k][s], rings[k2][s], rings[k2][s2], rings[k][s2]])
    return polys


def octa(center, r):
    pts = [center + Vector(d) * r for d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0))]
    top, bot = center + Vector((0, 0, r)), center - Vector((0, 0, r))
    polys = []
    for k in range(4):
        polys.append([pts[k], pts[(k + 1) % 4], top])
        polys.append([pts[(k + 1) % 4], pts[k], bot])
    return polys


def decal_strip(surf, pts, widths, lift=0.0015, height=0.002, project=None):
    """Polygons of a raised strip lying on the face along `pts` ((x, z) pairs, projected from the front, or any
    surface points with `project` = "nearest"), `widths` per point. The strip sits `lift` off the surface and is
    `height` thick (a flat box section), so it reads like a decal in the flat-shaded style."""
    base = []
    for (x, z) in pts:
        p, n = surf.front(x, z)
        if p is None:
            return []
        base.append((p, n.normalized()))
    left, right, ltop, rtop = [], [], [], []
    for i, (p, n) in enumerate(base):
        a = base[min(i + 1, len(base) - 1)][0] - base[max(i - 1, 0)][0]
        side = n.cross(a).normalized() * (widths[i] * 0.5)
        lo = p + n * lift
        hi = p + n * (lift + height)
        left.append(lo + side)
        right.append(lo - side)
        ltop.append(hi + side)
        rtop.append(hi - side)
    polys = []
    for i in range(len(base) - 1):
        polys.append([ltop[i], rtop[i], rtop[i + 1], ltop[i + 1]])
        polys.append([left[i], ltop[i], ltop[i + 1], left[i + 1]])
        polys.append([rtop[i], right[i], right[i + 1], rtop[i + 1]])
        polys.append([right[i], left[i], left[i + 1], right[i + 1]])
    polys.append([left[0], right[0], rtop[0], ltop[0]])
    polys.append([right[-1], left[-1], ltop[-1], rtop[-1]])
    return polys


def decal_patch(surf, outline, lift=0.0012, height=0.0015):
    """Polygons of a raised flat patch on the face: `outline` is a closed loop of (x, z) points (projected from the
    front), filled as a fan from its centroid."""
    top, bot = [], []
    for (x, z) in outline:
        p, n = surf.front(x, z)
        if p is None:
            return []
        bot.append(p + n * lift)
        top.append(p + n * (lift + height))
    cx = sum(x for x, _ in outline) / len(outline)
    cz = sum(z for _, z in outline) / len(outline)
    pc, nc = surf.front(cx, cz)
    ctop = pc + nc * (lift + height)
    cbot = pc + nc * lift
    polys = []
    n = len(outline)
    for i in range(n):
        i2 = (i + 1) % n
        polys.append([top[i], top[i2], ctop])
        polys.append([bot[i2], bot[i], cbot])
        polys.append([bot[i], bot[i2], top[i2], top[i]])
    return polys


def smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def lerp_table(table, x):
    """Piecewise-linear lookup in a sorted [(x, y), ...] table."""
    if x <= table[0][0]:
        return table[0][1]
    for (x0, y0), (x1, y1) in zip(table, table[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return table[-1][1]


def export_piece(ob, path):
    """`ob` alone to a GLB (+Y up, flat-shaded, materials without images)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_animations=False, export_skins=False)
