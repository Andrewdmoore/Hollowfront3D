## "v6" player bodies, stage 1: the Synty POLYGON Starter characters as base bodies, with the creator's head library
## refitted to their heads. PREVIEW ONLY -- the game still builds v4; nothing here is loaded by it.
##   blender -b --factory-startup --python tools/blender/build_v6_bodies.py [-- --only masculine]
## Needs the raw pack (assets/packs/synty/polygon-starter/, git-ignored). Writes one JSON per piece to
## assets/packs/synty/v6_work/pieces/<body>/<id>.json (ignored: the body pieces are the pack's geometry as modelled);
## tools/v6_convert_parts.gd turns them into skinned parts (assets/characters/v6/) + data/character_parts_v6.json.
##
## Per frame (masculine = SM_Character_Male_01, feminine = SM_Character_Female_01), all in the pack's rest pose
## (Blender metres, +Z up, the face down -Y):
##   the body     the mannequin without its welded hair and brows, cut into the creator's parts: head (the Head-bone
##                faces, eyes included), torso (down to the waist), legs, feet. Colour regions are material names, the
##                roles CharacterBuilder already reads: Skin (the creator's skin tone), Skin_Dark_Lips (the pack's own
##                mouth patch: the skin tone a little darker -- the subtle mouth line), Eye (the eye colour),
##                Cloth_Secondary_Underwear (the starter outfit's secondary colour, as on v4's base layer). The
##                underwear is modelled: the mesh is cut along level hems, and the faces between them become a shell
##                UNDERWEAR_LIFT off the body, joined to the skin by a rim (boxers; shorts and a tube top on Frame B).
##   the nose     the pack face is a flat plane: it gets the library's generated nose (the "standard" one), so a face
##                reads from the side and the nose ring has somewhere to hang
##   head pieces  the appearance library (tools/blender/gear/build_appearance.py), generated again on the Synty head
##                instead of warped onto it: hair, facial hair (Frame A), brows (Frame B's own as "Natural"; Frame A's
##                own is a bar across the whole face and is not used: natural_brows), scars, eyewear, face paint,
##                piercings. Three face types per frame, as v4: the Synty head ("standard") and v4's two variants
##                shaped from it by the library's own displacement fields.
##                The library's generators are written around v4's face heights (beard lines, the hairline), and the
##                Synty face is much longer below the eyes (eye to chin 17 cm against 10), so they run in a "generator
##                space": the Synty head with its heights below the eyes squeezed onto v4's (to_gen / from_gen: the
##                eyes and everything above only shift, so round things by the eye stay round), and every piece is
##                mapped back.
##   classic hair the packs' own hairstyles and beards (Quaternius meshes fitted to v4's skull) are carried over by
##                their height above the scalp: each vertex keeps its distance from v4's skull along its direction from
##                the head's centre, on the Synty skull.
import os, sys, json, math
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "gear"))
import bpy, bmesh
import numpy as np
from mathutils import Vector

import gear_lib as G
import appearance_lib as A
import build_appearance as BA

PACK = os.path.join(G.REPO, "assets", "packs", "synty", "polygon-starter", "Assets", "Synty", "PolygonStarter")
FBX = os.path.join(PACK, "Models", "Characters.fbx")
ATLAS = os.path.join(PACK, "Textures", "PolygonStarter_Texture_01.png")
OUT = os.path.join(G.REPO, "assets", "packs", "synty", "v6_work", "pieces")
V4_PARTS = os.path.join(G.REPO, "data", "character_parts.json")

UNDERWEAR_LIFT = 0.006
OVERLAP = 0.008                                     # the strip two neighbouring body regions share
MIN_CLEAR = 0.004                                   # a carried-over hairstyle's least height above the Synty scalp
## v4 pieces that do not carry over to the Synty head cleanly (stage 1 review): not in the v6 library. Looks that
## use them move to the nearest style (tools/v6_convert_parts.gd MIGRATE).
## Casual II (Classic) leaves gaps at the Synty hairline that light leaks through (verify_creator's leak check).
DROPPED = ("m_hair_pack_punk", "m_hair_pack_casual2")   # (and every classic beard: built on v4 mouths, far too open here)
## Small details grown so they read at game distance on the bigger head: scars, and the piercings that were specks.
SCAR_GROW = 1.8
PIERCING_GROW = {"ear_studs": 2.0, "brow_bar": 2.0, "nose_ring": 1.5, "full_set": 1.6}
HEAD_BONES = ("Head", "Jaw", "Eyes", "Eyebrows")
SURF_BONES = HEAD_BONES + ("Neck",)                 # what the head generators see (the nape needs the neck)
SKIN = (0.808, 0.678, 0.525)                        # (v4's Skin, sRGB)
MAT = {"Skin": (SKIN, 0.85), "Skin_Dark_Lips": (tuple(c * 0.86 for c in SKIN), 0.85), "Eye": ((0.078, 0.059, 0.051), 0.4),
       "Cloth_Secondary_Underwear": ((0.2, 0.2, 0.212), 0.85), "Brow": ((0.2, 0.13, 0.08), 0.9)}

V6 = {
    "masculine": {
        "mesh": "SM_Character_Male_01",
        # level cuts (m): the waist (torso above / legs below), the ankle (feet below), the underwear's hems
        "waist": 0.955, "ankle": 0.095, "bottoms": (0.70, 0.955), "top": None,
        # the head's centre in generator space, v4's hairline lowered to the Synty skull (shorter above the eyes), and
        # the skull's half-width (the ears stand out beyond it)
        "center": (0.0, -0.02, 1.700), "hairline_shift": -0.012, "ear_x": 0.119, "own_brows": False,
    },
    "feminine": {
        "mesh": "SM_Character_Female_01",
        "waist": 0.965, "ankle": 0.095, "bottoms": (0.745, 0.965), "top": (1.185, 1.315),
        "center": (0.0, -0.02, 1.692), "hairline_shift": -0.012, "ear_x": 0.119, "own_brows": True,
    },
}


# ================================================================ the pack figure

class Figure:
    """One mannequin in world space: a bmesh with its weights, a per-face role (0 skin, 1 eye, 2 mouth, 3 / 4 underwear: bottoms / top)
    and the islands the pack welded on (hair: dropped; brows: kept apart as polygons)."""

    def __init__(self, ob, pixels):
        self.groups = [g.name for g in ob.vertex_groups]
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.transform(ob.matrix_world)
        self.bm = bm
        self.dl = bm.verts.layers.deform.verify()
        self.role = bm.faces.layers.int.new("role")
        uv = bm.loops.layers.uv.active
        H, W = pixels.shape[:2]

        def colour(f):
            u = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
            return tuple(round(float(x), 2) for x in pixels[min(H - 1, int(u.y * H)), min(W - 1, int(u.x * W))][:3])
        isl = self._islands()
        isl.sort(key=lambda vs: -len(vs))
        body, hair, rest = isl[0], isl[1], isl[2:]
        main = {}
        for f in {f for v in body for f in v.link_faces}:
            main[colour(f)] = main.get(colour(f), 0) + 1
        base = max(main, key=main.get)
        mouth = 0
        for f in {f for v in body for f in v.link_faces}:
            c = f.calc_center_median()
            if colour(f) != base and abs(c.x) < 0.05 and c.y < -0.08 and c.z > 1.45:
                f[self.role] = 2
                mouth += 1
        self.brows = []
        eyes = 0
        for vs in rest:
            faces = {f for v in vs for f in v.link_faces}
            if all(colour(f) == (0.0, 0.0, 0.0) for f in faces):
                for f in faces:
                    f[self.role] = 1
                eyes += 1
            else:
                self.brows += [[v.co.copy() for v in f.verts] for f in faces]
                bmesh.ops.delete(bm, geom=list(vs), context="VERTS")
        bmesh.ops.delete(bm, geom=list(hair), context="VERTS")
        print("[v6]   %s: body %d verts, hair %d dropped, %d eye islands, %d brow polys, %d mouth faces" % (
            ob.name, len(body), len(hair), eyes, len(self.brows), mouth))

    def _islands(self):
        seen, out = set(), []
        for v in self.bm.verts:
            if v in seen:
                continue
            stack, vs = [v], []
            seen.add(v)
            while stack:
                x = stack.pop()
                vs.append(x)
                for e in x.link_edges:
                    y = e.other_vert(x)
                    if y not in seen:
                        seen.add(y)
                        stack.append(y)
            out.append(vs)
        return out

    def weights(self, v):
        return {self.groups[i]: w for i, w in v[self.dl].items() if w > 1e-4}

    def bone_of(self, f):
        tot = {}
        for v in f.verts:
            for n, w in self.weights(v).items():
                tot[n] = tot.get(n, 0.0) + w
        return max(tot, key=tot.get) if tot else ""

    def cut(self, z, select=None):
        """A level edge loop at height z through the faces `select` picks (default: all)."""
        faces = [f for f in self.bm.faces if select is None or select(f)]
        geom = set(faces)
        for f in faces:
            geom.update(f.edges)
            geom.update(f.verts)
        bmesh.ops.bisect_plane(self.bm, geom=list(geom), dist=1e-5, plane_co=(0, 0, z), plane_no=(0, 0, 1))

    def shell(self, pick, lift, role=3):
        """The skin faces `pick` chooses become underwear: a copy `lift` off the body in their place, a rim down to
        the skin along its edge (wound to face out, like the faces it joins)."""
        region = {f for f in self.bm.faces if f[self.role] == 0 and pick(f)}
        if not region:
            return 0
        normal = {}
        for f in region:
            for v in f.verts:
                normal[v] = normal.get(v, Vector()) + f.normal * f.calc_area()
        up = {}
        for v, n in normal.items():
            nv = self.bm.verts.new(v.co + n.normalized() * lift)
            nv[self.dl] = v[self.dl]
            up[v] = nv
        for f in list(region):
            nf = self.bm.faces.new([up[v] for v in f.verts])
            nf[self.role] = role
            for l in f.loops:
                if sum(1 for g in l.edge.link_faces if g in region) == 1:
                    a, b = l.vert, l.link_loop_next.vert
                    rim = self.bm.faces.new([up[b], up[a], a, b])
                    rim[self.role] = role
        bmesh.ops.delete(self.bm, geom=list(region), context="FACES_ONLY")
        return len(region)

    def triangles(self):
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        self.bm.normal_update()


# ================================================================ generator space

class Warp:
    """Synty heights <-> generator heights: piecewise linear through the anchors, slope 1 beyond them."""

    def __init__(self, anchors):
        self.a = sorted(anchors)

    def _map(self, z, i, j):
        a = self.a
        if z <= a[0][i]:
            return a[0][j] + (z - a[0][i])
        for p, q in zip(a, a[1:]):
            if z <= q[i]:
                return p[j] + (q[j] - p[j]) * (z - p[i]) / (q[i] - p[i])
        return a[-1][j] + (z - a[-1][i])

    def to_gen(self, v):
        return Vector((v.x, v.y, self._map(v.z, 0, 1)))

    def from_gen(self, v):
        return Vector((v.x, v.y, self._map(v.z, 1, 0)))


class Head(A.HeadSurface):
    """The Synty head as the generators see it. The head ends at the neck (the torso is another part), so a ray cast
    steeply down can miss the near side altogether and come out through the far one: that is no surface in that
    direction (v4's faces had a neck column there; without this a bob's hem turned up in front of the forehead)."""

    def outer(self, d, far=0.5):
        r = A.HeadSurface.outer(self, d, far)
        return r if r is not None and r > 0.02 else None


class Skull(Head):
    """The head as hair sees it: the outermost surface within SPREAD of a direction, not just along it. The Synty
    skull is a box with hard edges, and a hair shell is a grid of points 13 degrees apart: laid on the surface itself,
    the flat faces between its points cut under every edge (skin showed through thin shells in strips). Laid on this,
    the shell clears them."""
    SPREAD = math.radians(7.5)

    def outer(self, d, far=0.5):
        d = d.normalized()
        best = Head.outer(self, d, far)
        if best is None:
            return None
        t = d.orthogonal().normalized()
        b = d.cross(t)
        for k in range(6):
            a = math.pi * k / 3
            r = Head.outer(self, d + (t * math.cos(a) + b * math.sin(a)) * math.tan(self.SPREAD), far)
            if r is not None:
                best = max(best, r)
        return best


def polys_map(groups, fn):
    return {k: [[fn(v) for v in p] for p in polys] for k, polys in groups.items()}


# ================================================================ writing pieces

def mat_info(name):
    m = bpy.data.materials.get(name)
    if name in MAT:
        return {"color": list(MAT[name][0]), "roughness": MAT[name][1], "metallic": 0.0, "emission": 0.0}
    if m is None:
        c, r, mt, e = A.MATS.get(name, ((0.5, 0.5, 0.5), 0.8, 0.0, 0.0))
        return {"color": list(c), "roughness": r, "metallic": mt, "emission": e}
    n = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
    lin = tuple(n.inputs["Base Color"].default_value[:3]) if n else tuple(m.diffuse_color[:3])
    srgb = [round(1.055 * x ** (1 / 2.4) - 0.055 if x > 0.0031308 else 12.92 * x, 4) for x in lin]
    e = 0.0
    if n and "Emission Strength" in n.inputs:
        ec = n.inputs["Emission Color"].default_value[:3] if "Emission Color" in n.inputs else (0, 0, 0)
        e = float(n.inputs["Emission Strength"].default_value) if max(ec) > 0.0 else 0.0
    return {"color": srgb, "roughness": round(float(n.inputs["Roughness"].default_value), 3) if n else 0.8,
            "metallic": round(float(n.inputs["Metallic"].default_value), 3) if n else 0.0, "emission": round(e, 3)}


def write_piece(body, pid, meta, surfaces):
    """surfaces: [(material name, [triangle corner Vectors...], weights per corner or None (all Head))]."""
    out = dict(meta)
    out["id"] = pid
    out["body"] = body
    out["surfaces"] = []
    tris = 0
    for name, corners, weights in surfaces:
        if not corners:
            continue
        s = {"material": name}
        s.update(mat_info(name))
        s["verts"] = [round(c, 5) for v in corners for c in v]
        if weights is not None:
            bones = sorted({n for w in weights for n in w})
            idx = {n: i for i, n in enumerate(bones)}
            s["bones"] = bones
            s["weights"] = [[[idx[n], round(x, 4)] for n, x in sorted(w.items(), key=lambda t: -t[1])[:4]] for w in weights]
        tris += len(corners) // 3
        out["surfaces"].append(s)
    path = os.path.join(OUT, body, pid + ".json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(out, f, separators=(",", ":"))
    return tris


def tri_corners(polys):
    out = []
    for p in polys:
        for i in range(1, len(p) - 1):
            out += [p[0], p[i], p[i + 1]]
    return out


def write_object(body, ob, meta, back):
    """A generated head piece (an object in generator space) -> its JSON, mapped back; the object is removed."""
    groups = polys_map(A.object_polys(ob), back)
    pid = ob.name
    surfaces = [(name, tri_corners(polys), None) for name, polys in groups.items()]
    for name in groups:                                   # (read the materials before the object goes)
        mat_info(name)
    n = write_piece(body, pid, meta, surfaces)
    A.remove(ob)
    return pid, n


def natural_brows(ctx, name):
    """Frame A's "Natural" brows. The pack's own is one heavy bar across the whole face, which read as a visor beside
    short hair (stage 1 review), and "Natural" is what the default look and most roster looks wear: a plain pair
    instead, a little slimmer than "Thick"."""
    pts, w = BA.brow_curves("thick", ctx.lm["eye_x"], ctx.lm["eye_z"])
    polys = []
    for s in (1, -1):
        polys += A.decal_strip(ctx.surf, [(s * x, z - 0.002) for x, z in pts], [x * 0.78 for x in w], lift=0.0008, height=0.0035)
    return A.mesh_object(name, {"Brow": polys})


def enlarge(ob, k):
    """Every separate solid of a piece grown k times about its own middle (a stud stays where it is, just bigger)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen = set()
    for v in bm.verts:
        if v in seen:
            continue
        stack, vs = [v], []
        seen.add(v)
        while stack:
            x = stack.pop()
            vs.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y not in seen:
                    seen.add(y)
                    stack.append(y)
        mid = sum((x.co for x in vs), Vector()) / len(vs)
        for x in vs:
            x.co = mid + (x.co - mid) * k
    bm.to_mesh(ob.data)
    bm.free()


# ================================================================ the classic (pack) styles

def import_glb_polys(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    out = {}
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type == "MESH":
            out = A.merge_groups(out, A.object_polys(o))
        bpy.data.objects.remove(o, do_unlink=True)
    return out


def carry_over(groups, src, dst):
    """Polygons fitted to the head `src` (a HeadSurface) put on `dst`: every vertex keeps its direction from the head's
    centre and its distance from the surface along it."""
    cache = {}

    def move(v):
        k = A._key(v)
        if k not in cache:
            d = v - src.c
            L = d.length
            d = d.normalized() if L > 1e-6 else Vector((0, 0, 1))
            r0, r1 = src.outer(d), dst.outer(d)
            if r0 is None or r1 is None:
                cache[k] = dst.c + (v - src.c)
            else:
                off = L - r0
                if -0.006 < off < MIN_CLEAR:      # (lying on the scalp: clear of the new one; a seat sunk deeper stays sunk)
                    off = MIN_CLEAR
                cache[k] = dst.c + d * (r1 + off)
        return cache[k]
    return polys_map(groups, move)


# ================================================================ a frame

def build_frame(body, pixels, v4_parts, report):
    cfg6 = V6[body]
    v4cfg = BA.FRAMES[body]
    p = v4cfg["prefix"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=FBX)
    fig = Figure(bpy.data.objects[cfg6["mesh"]], pixels)
    bm, role = fig.bm, fig.role
    # ---- the underwear: level hems, then a shell between them
    lo, hi = cfg6["bottoms"]
    for z in sorted({lo, hi, cfg6["waist"], cfg6["ankle"], cfg6["waist"] + OVERLAP, cfg6["ankle"] + OVERLAP}):
        fig.cut(z)
    n = fig.shell(lambda f: lo < f.calc_center_median().z < hi, UNDERWEAR_LIFT)
    if cfg6["top"]:
        t0, t1 = cfg6["top"]
        chest = lambda f: abs(f.calc_center_median().x) < 0.26 and 1.0 < f.calc_center_median().z < 1.5
        for z in (t0, t1):
            fig.cut(z, chest)
        n += fig.shell(lambda f: t0 < f.calc_center_median().z < t1 and fig.bone_of(f).startswith("Spine"), UNDERWEAR_LIFT, 4)
    print("[v6]   underwear: %d faces lifted" % n)
    fig.triangles()
    # ---- parts
    names = {0: "Skin", 1: "Eye", 2: "Skin_Dark_Lips", 3: "Cloth_Secondary_Underwear", 4: "Cloth_Secondary_Underwear"}
    parts = {"head": {}, "torso": {}, "legs": {}, "feet": {}}
    surf_polys = {"Skin": [], "Eye": []}
    for f in bm.faces:
        cz = f.calc_center_median().z
        bone = fig.bone_of(f)
        slot = "head" if bone in HEAD_BONES else "feet" if cz < cfg6["ankle"] else "legs" if cz < cfg6["waist"] else "torso"
        if f[role] >= 3:                                # (the bottoms are the legs' all the way up their waistband, the top the torso's)
            slot = "legs" if f[role] == 3 else "torso"
        g = parts[slot].setdefault(names[f[role]], ([], []))
        for v in f.verts:
            g[0].append(v.co.copy())
            g[1].append(fig.weights(v))
        # the regions overlap, as v4's do: the legs also carry the torso's first strip over the waist, the feet the
        # legs' first strip over the ankle (the same faces twice, so whatever is worn in one region meets the other)
        over = "legs" if slot == "torso" and f[role] == 0 and cz < cfg6["waist"] + OVERLAP else             "feet" if slot == "legs" and f[role] == 0 and cz < cfg6["ankle"] + OVERLAP else None
        if over:
            g2 = parts[over].setdefault(names[f[role]], ([], []))
            for v in f.verts:
                g2[0].append(v.co.copy())
                g2[1].append(fig.weights(v))
        if bone in SURF_BONES:
            surf_polys["Eye" if f[role] == 1 else "Skin"].append([v.co.copy() for v in f.verts])
    # ---- generator space
    eye_pts = [v for pp in surf_polys["Eye"] for v in pp]
    eye_z = sum(v.z for v in eye_pts) / len(eye_pts)
    mouth_pts = [v.co for f in bm.faces if f[role] == 2 for v in f.verts]
    mouth_z = sum(v.z for v in mouth_pts) / len(mouth_pts)
    front = [v for pp in surf_polys["Skin"] for v in pp if abs(v.x) < 0.03 and v.y < -0.09]
    chin_z = min(v.z for v in front)
    v4_eye = {"masculine": 1.6967, "feminine": 1.6911}[body]
    warp = Warp([(chin_z, v4cfg["chin_z"]), (mouth_z, v4cfg["mouth_z"]), (eye_z - 0.03, v4_eye - 0.03)])
    print("[v6]   head: eyes z %.3f, mouth %.3f, chin %.3f (generator space: %.3f / %.3f / %.3f)" % (
        eye_z, mouth_z, chin_z, v4_eye, v4cfg["mouth_z"], v4cfg["chin_z"]))
    gen = polys_map(surf_polys, warp.to_gen)
    cfg = dict(v4cfg)
    cfg["center"] = cfg6["center"]
    cfg["hairline"] = [(a, z + cfg6["hairline_shift"]) for a, z in v4cfg["hairline"]]
    c = Vector(cfg["center"])
    lm = BA.landmarks(cfg, gen["Eye"], gen["Skin"])
    ex = cfg6["ear_x"]
    flat = lambda v: Vector((max(-ex, min(ex, v.x)), v.y, v.z))
    made = []

    def piece(ob, slot, style, name, face=None, grow=1.0):
        meta = {"slot": slot, "style": style, "name": name, "class": "player"}
        if face:
            meta["face"] = face
        if grow != 1.0:
            enlarge(ob, grow)
        made.append(write_object(body, ob, meta, warp.from_gen))

    def attempt(label, fn):
        try:
            fn()
        except Exception as e:                            # (a style the Synty head can't take: reported, not fatal)
            report.append("%s %s: %s: %s" % (body, label, type(e).__name__, e))
            print("[v6]   FAILED %s: %s" % (label, e))
    # ---- the body parts (the head: one per face type, below)
    for slot, label in (("torso", "Bare Torso"), ("legs", "Bare Legs"), ("feet", "Bare Feet")):
        pid = "%s_base_%s" % (p, slot)
        meta = {"slot": slot, "name": label, "class": "base", "colors": "named", "set": "base"}
        made.append((pid, write_piece(body, pid, meta, [(name, co, w) for name, (co, w) in parts[slot].items()])))
    # ---- the face types: the Synty head, and v4's two variants per frame shaped from it the same way (the library's
    # displacement fields: jaw, cheekbones, brow, chin), each with its own generated nose
    kinds = {"standard": "Standard"}
    kinds.update(v4cfg["variants"])
    faces = {}
    skulls = []
    for fid, label in kinds.items():
        F = BA.variant_field(body, fid, lm) if fid != "standard" else (lambda v: Vector())
        shaped = polys_map(gen, lambda v: v + F(v))
        bare = A.mesh_object("_bare_%s" % fid, {"Skin": shaped["Skin"]}, recalc=False)
        npolys, tip = BA.nose(Head([bare], c), cfg, fid, body, lm)
        A.remove(bare)
        head = {}
        for name, (co, w) in parts["head"].items():
            moved = []
            for v in co:
                g = warp.to_gen(v)
                moved.append(warp.from_gen(g + F(g)))
            head[name] = (moved, list(w))
        nose_tris = tri_corners([[warp.from_gen(v) for v in pp] for pp in npolys])
        head["Skin"][0].extend(nose_tris)
        head["Skin"][1].extend([{"Head": 1.0}] * len(nose_tris))
        pid = "%s_head_%s" % (p, fid)
        meta = {"slot": "head", "style": fid, "name": label, "class": "player"}
        made.append((pid, write_piece(body, pid, meta, [(name, co, w) for name, (co, w) in head.items()])))
        ob = A.mesh_object("_v6_head_%s" % fid, {"Skin": shaped["Skin"] + npolys, "Eye": shaped["Eye"]}, recalc=False)
        flm = dict(lm)
        flm["nose"] = tip
        faces[fid] = (BA.Ctx(body, cfg, Head([ob], c), flm), F)
        # hair lies on the skull, not over the ears (the pack's ears are big boxes that reach above v4's hairline: a
        # shell over them climbed each ear and left a slit behind it): the hair's surface has them pressed flat, so
        # they stand out through the hair
        skulls.append(A.mesh_object("_v6_skull_%s" % fid, {"Skin": [[flat(v) for v in pp] for pp in shaped["Skin"]]},
                                    merge=0, recalc=False))
    # ---- hair (one set per frame, over every face type)
    hair_surf = Skull(skulls, c)
    hctx = BA.Ctx(body, cfg, hair_surf, lm)
    for style, label in BA.HAIR_NAMES.items():
        attempt("hair " + style, lambda: piece(BA.hair_style(hctx, style), "hair", style, label))
    # ---- the classic styles, carried over from v4's skull
    v4c = Vector(v4cfg["center"])
    v4_head = import_glb_polys(os.path.join(G.GEAR_DIR, "appearance", body, "%s_head_standard.glb" % p))
    v4_ob = A.mesh_object("_v4_head", v4_head, recalc=False)
    v4_surf = A.HeadSurface([v4_ob], v4c)
    for pid, part in sorted(v4_parts.items()):
        if part["body"] != body or part.get("class") != "player" or part["slot"] != "hair":
            continue
        if not str(part.get("style", "")).startswith("pack_") or pid in DROPPED:
            continue

        def classic(pid=pid, part=part):
            groups = import_glb_polys(os.path.join(G.REPO, part["source"].replace("res://", "").replace("/", os.sep)))
            ob = A.mesh_object(pid, carry_over(groups, v4_surf, hair_surf), merge=0, recalc=False)
            piece(ob, "hair", part["style"], part["name"])
        attempt("classic " + pid, classic)
    A.remove(v4_ob)
    # ---- the face-fitted pieces, per face type
    orig = [[warp.to_gen(v) for v in pp] for pp in fig.brows]
    for fid, (ctx, F) in faces.items():
        face = "%s_head_%s" % (p, fid)
        if cfg["beards"]:
            for style, label in BA.BEARD_NAMES.items():
                attempt("beard " + style, lambda: piece(BA.beard(ctx, style, fid), "facial_hair", style, label, face))
        for style, label in BA.BROW_NAMES.items():
            if style == "original" and not cfg6["own_brows"]:
                attempt("brows " + style, lambda: piece(natural_brows(ctx, "%s_brows_original_%s" % (p, fid)), "brows", style, label, face))
                continue
            attempt("brows " + style, lambda: piece(BA.brows(ctx, style, fid, F, orig), "brows", style, label, face))
        for style, label in BA.SCAR_NAMES.items():
            attempt("scar " + style, lambda: piece(BA.scar(ctx, style, fid), "scar", style, label, face, SCAR_GROW))
        for style, label in BA.EYEWEAR_NAMES.items():
            attempt("eyewear " + style, lambda: piece(BA.eyewear(ctx, style, fid), "eyewear", style, label, face))
        for style, label in BA.PAINT_NAMES.items():
            attempt("paint " + style, lambda: piece(BA.face_paint(ctx, style, fid), "face_paint", style, label, face))
        for style, label in BA.PIERCING_NAMES.items():
            attempt("piercing " + style, lambda: piece(BA.piercing(ctx, style, fid), "piercing", style, label, face,
                                                       PIERCING_GROW.get(style, 1.0)))
    bm.free()
    empty = [pid for pid, n in made if n == 0]
    for pid in empty:
        report.append("%s %s: came out empty" % (body, pid))
    print("[v6] %s: %d pieces, %d triangles; empty: %s" % (body, len(made), sum(n for _, n in made), empty))


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(V6)
    if not os.path.exists(FBX):
        raise SystemExit("the raw pack is not at %s" % PACK)
    with open(V4_PARTS, encoding="utf-8") as f:
        v4_parts = json.load(f)["parts"]
    report = []
    for body in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        img = bpy.data.images.load(ATLAS)
        pixels = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)
        build_frame(body, pixels, v4_parts, report)
    with open(os.path.join(OUT, "report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=1)
    print("[v6] problems (%d): %s" % (len(report), report))


if __name__ == "__main__":
    main()
