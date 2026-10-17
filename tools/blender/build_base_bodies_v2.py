## Bare base bodies v2: the sculpt's .blend and its review renders. The sculpt itself (both frames, their skin weights,
## the creator's body shape keys, the gear-fitting proxy) is tools/blender/gear/base_body_lib.py; the game's base body
## parts are published from it by tools/blender/gear/build_clothing.py.
## Writes assets/characters/base_bodies/base_bodies_v2.blend (per frame: Body_Torso / Body_Arms / Body_Hands /
## Body_Legs / Body_Feet with the shape keys Muscle_Bulk, Muscle_Lean, Fat_Heavy, Fat_Slim and the painted shading as
## the Col colour attribute; the default heads for reference) and the review renders
##   assets/renders/gear/base_body_v2_shapes.png   both frames at the neutral shape and every shape key's extreme
##                                                  (front, side), with the default heads
## (stage 1 wrote the current-vs-new sheets base_body_v2_stage1*.png: review(), torso_sheet()).
## Run (the packs must be in assets/packs/):
##   blender -b --factory-startup --python tools/blender/build_base_bodies_v2.py
import bpy, bmesh, json, math, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "gear"))
from mathutils import Vector
import numpy as np
import gear_lib as G
import clothing_lib as C
import base_body_lib as BL

REPO = G.REPO
OUT_BLEND = os.path.join(REPO, "assets", "characters", "base_bodies", "base_bodies_v2.blend")
OUT_PNG = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_stage1c.png")
OUT_TORSO = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_stage1c_lower.png")
OUT_SHAPES = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_shapes.png")
UNDER = (0.2, 0.2, 0.21)


def lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


# ---------------------------------------------------------------- the sculpt as objects

def build_object(name, body, piece, coll, variant=None):
    """One piece of a built body (base_body_lib.Body) as a flat-shaded object with the shading (Col) and the shape
    keys (or, with `variant`, the piece at that shape key's extreme as its own mesh)."""
    polys = body.pieces[piece]
    src = body.pieces[piece] if variant is None else body.variant[variant][piece]
    mf = BL.mat_of(body.fr, piece)
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    bm = bmesh.new()
    index = {}
    order = []
    mats = []
    for (poly, _), (vpoly, _) in zip(polys, src):
        vs = []
        for v, vv in zip(poly, vpoly):
            k = BL.key(v)
            if k not in index:
                index[k] = bm.verts.new(vv)
                order.append(k)
            vs.append(index[k])
        if len(set(vs)) < 3:
            continue
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        m = mf(sum(poly, Vector()) / len(poly))
        if m not in mats:
            mats.append(m)
        f.material_index = mats.index(m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(MATS["Underwear" if m == BL.UNDER else "Skin"])
    for p in me.polygons:
        p.use_smooth = False
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, k in enumerate(order):
        s = body.verts[k]["shade"]
        ca.data[i].color = (s, s, s, 1.0)
    if variant is None:
        ob.shape_key_add(name="Basis")
        for sname in BL.SHAPES:
            sk = ob.shape_key_add(name=sname)
            sk.value = 0.0                          # (added at full strength otherwise)
            for i, k in enumerate(order):
                sk.data[i].co = body.verts[k]["pos"] + body.verts[k]["deltas"][sname]
    return ob


MATS = {}


def make_materials(head_skin):
    """Skin: the default head's own Skin material (its base colour, roughness, metallic) with the painted shading
    multiplied in; the underwear: plain dark neutral (same shading)."""
    b = next(n for n in head_skin.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    skin = (tuple(b.inputs["Base Color"].default_value), b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value)
    for key, (col, rough, metal) in (("Skin", skin), ("Underwear", ((*lin(UNDER), 1.0), 0.85, 0.0))):
        m = bpy.data.materials.new("BaseBody_" + key)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[6].default_value = col
        nt.links.new(attr.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.diffuse_color = col
        MATS[key] = m


PIECES = ("Torso", "Arms", "Hands", "Legs", "Feet")


# ---------------------------------------------------------------- default heads, current bodies

def import_glb(path, coll):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
    return [o for o in new if o.type == "MESH"]


def default_head(body):
    parts = json.load(open(os.path.join(REPO, "data", "character_parts.json")))
    m = parts["legacy_heads"]["%s_casual_head" % body[0]]
    man = json.load(open(os.path.join(REPO, "assets", "gear", "appearance", "manifest.json")))["pieces"]
    return [os.path.join(REPO, man[m[k]]["glb"].replace("res://", "")) for k in ("head", "hair", "brows") if m.get(k)]


def current_bodies(body, tmp):
    """The base bodies the game uses now (as committed), from git."""
    out = []
    for slot in ("torso", "legs", "feet"):
        rel = "assets/gear/clothing/%s/base_%s.glb" % (body, slot)
        dst = os.path.join(tmp, "%s_%s.glb" % (body, slot))
        data = subprocess.check_output(["git", "-C", REPO, "show", "HEAD:" + rel])
        if data.startswith(b"version https://git-lfs"):             # (stored in LFS: the pointer -> the file)
            data = subprocess.check_output(["git", "-C", REPO, "lfs", "smudge"], input=data)
        with open(dst, "wb") as f:
            f.write(data)
        out.append(dst)
    return out


# ---------------------------------------------------------------- review renders

def label(text, loc, size, coll, rot=(math.radians(90), 0, 0), parent=None):
    cu = bpy.data.curves.new("L_" + text, "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    ob = bpy.data.objects.new("L_" + text, cu)
    ob.location = loc
    ob.rotation_euler = rot
    coll.objects.link(ob)
    if parent:
        ob.parent = parent
    m = bpy.data.materials.new("LabelMat")
    m.use_nodes = True
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.9, 0.9, 0.9, 1)
    out = next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL")
    m.node_tree.links.new(em.outputs[0], out.inputs[0])
    cu.materials.append(m)
    return ob


def stage(sc):
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.data.energy = 3.0
    sun.data.angle = 0.0                    # (hard shadows: no sampling noise)
    sun.rotation_euler = (math.radians(60), math.radians(10), math.radians(-25))
    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
    sc.collection.objects.link(fill)
    fill.data.energy = 1.0
    fill.rotation_euler = (math.radians(70), 0, math.radians(160))
    sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.05, 0.055, 0.06, 1)
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"


def figure(view, objs, loc, deg, name):
    em = bpy.data.objects.new(name, None)
    view.objects.link(em)
    em.location = loc
    em.rotation_euler = (0, 0, math.radians(deg))
    for o in objs:
        c = o.copy()
        view.objects.link(c)
        c.parent = em
    return em


def review(groups, out_png=None, views=None):
    """groups: [(row label, [(column label, [objects])])] -> the full-figure comparison."""
    sc = bpy.context.scene
    view = bpy.data.collections.new("Review")
    sc.collection.children.link(view)
    # per view: current and new side by side (T-pose figures are ~1.7 m wide from the front, narrow from the side)
    views = views or [("front", 0.0, 1.8), ("side", 90.0, 0.7), ("back", 180.0, 1.8), ("3/4", 35.0, 1.6)]
    span = sum(w for _, _, w in views) * len(groups[0][1]) + 0.3 * (len(views) - 1)
    for r, (row, cols) in enumerate(groups):
        z0 = -r * 2.35
        label(row, Vector((-span / 2 - 0.05, -1, z0 + 1.0)), 0.16, view)
        x0 = -span / 2
        for vname, deg, w in views:
            for (name, objs) in cols:
                x = x0 + w / 2
                x0 += w
                figure(view, objs, (x, 0, z0), deg, "V_%s_%s_%d" % (name, vname, r))
                label("%s, %s" % (name, vname), Vector((x, -1, z0 + 1.98)), 0.07, view)
            x0 += 0.3
    for c in bpy.data.collections:
        c.hide_render = c.name != "Review"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span + 0.9
    cam.location = (0, -12, -0.2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sc.render.resolution_x = 3840
    sc.render.resolution_y = int(3840 * 4.75 / (span + 0.9))
    sc.render.filepath = out_png or OUT_PNG
    bpy.ops.render.render(write_still=True)
    for o in list(view.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(view)
    bpy.data.objects.remove(cam, do_unlink=True)


def torso_sheet(groups, tmp):
    """The torsos as the game camera sees them: each figure alone, the camera 4 m away (the spring arm) a little above
    chest height, 70 deg vertical field of view at 1920 x 1080; the torso cropped and tiled at 2x (nearest), so the
    sheet shows exactly the pixels a player sees."""
    sc = bpy.context.scene
    # (view, turn, the camera's aim height): the torso, then the waist down
    shots = [[("front", 0.0, 1.3), ("3/4", 35.0, 1.3), ("back", 180.0, 1.3)],
             [("side, waist down", 90.0, 0.42), ("back, waist down", 180.0, 0.42)]]
    cam = bpy.data.objects.new("GameCam", bpy.data.cameras.new("GameCam"))
    sc.collection.objects.link(cam)
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(70)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
    cw, ch = 300, 330                 # the crop round the torso (px at 1080p)
    tiles = []
    for (row, cols) in groups:
      for views in shots:
        line = []
        for vname, deg, aim in views:
            for (name, objs) in cols:
                view = bpy.data.collections.new("Shot")
                sc.collection.children.link(view)
                for c in bpy.data.collections:
                    c.hide_render = c.name != "Shot"
                figure(view, objs, (0, 0, 0), deg, "S")
                target = Vector((0, 0, aim))
                d = Vector((0, -1, 0.42)).normalized()
                cam.location = target + d * 4.0
                cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
                lab = label("%s %s, %s" % (row, name, vname), Vector((0, 0.232, -1.0)), 0.02, view, rot=(0, 0, 0), parent=cam)
                path = os.path.join(tmp, "shot_%d_%d.png" % (len(tiles), len(line)))
                sc.render.filepath = path
                bpy.ops.render.render(write_still=True)
                img = bpy.data.images.load(path)
                px = np.array(img.pixels[:], dtype=np.float32).reshape(1080, 1920, 4)[::-1]     # (top row first)
                bpy.data.images.remove(img)
                cy = 1080 // 2 - 10
                crop = px[cy - ch // 2 - 40: cy + ch // 2 - 40, 960 - cw // 2: 960 + cw // 2]
                line.append(np.repeat(np.repeat(crop, 2, axis=0), 2, axis=1))
                for o in list(view.objects):
                    bpy.data.objects.remove(o, do_unlink=True)
                bpy.data.collections.remove(view)
        tiles.append(line)
    gap = 12
    th, tw = tiles[0][0].shape[0], tiles[0][0].shape[1]
    H = len(tiles) * th + (len(tiles) + 1) * gap
    W = max(len(l) for l in tiles) * tw + (max(len(l) for l in tiles) + 1) * gap
    sheet = np.zeros((H, W, 4), dtype=np.float32)
    sheet[..., :3] = 0.03
    sheet[..., 3] = 1.0
    for r, line in enumerate(tiles):
        for c, t in enumerate(line):
            y, x = gap + r * (th + gap), gap + c * (tw + gap)
            sheet[y:y + th, x:x + tw] = t
    out = bpy.data.images.new("torso_sheet", W, H, alpha=False)
    out.pixels = sheet[::-1].ravel()
    out.filepath_raw = OUT_TORSO
    out.file_format = "PNG"
    out.save()
    bpy.data.objects.remove(cam, do_unlink=True)


# ---------------------------------------------------------------- main

def main():
    bodies = {}
    for body in ("masculine", "feminine"):
        bodies[body] = BL.Body(BL.Frame(body))
    G.reset_scene()
    sc = bpy.context.scene
    heads = {}
    for body in ("masculine", "feminine"):
        hc = bpy.data.collections.new("DefaultHead_" + ("A" if body == "masculine" else "B"))
        sc.collection.children.link(hc)
        heads[body] = []
        for p in default_head(body):
            heads[body] += import_glb(p, hc)
    head_skin = next(s.material for o in heads["masculine"] for s in o.material_slots if s.material and s.material.name.startswith("Skin"))
    make_materials(head_skin)
    rows = []
    stats = {}
    for body in ("masculine", "feminine"):
        letter = "A" if body == "masculine" else "B"
        coll = bpy.data.collections.new("BaseBody_" + letter)
        sc.collection.children.link(coll)
        obs = [build_object("%s_Body_%s" % (letter, piece), bodies[body], piece, coll) for piece in PIECES]
        for ob in obs:
            stats[ob.name] = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        cols = [("Neutral", obs + heads[body])]
        tmp = bpy.data.collections.new("Shapes_" + letter)
        sc.collection.children.link(tmp)
        for sname in BL.SHAPES:
            cols.append((sname.replace("_", " "), [build_object("%s_%s_%s" % (letter, sname, piece), bodies[body], piece, tmp, sname)
                                                   for piece in PIECES] + heads[body]))
        rows.append(("Frame %s" % letter, cols))
    total = {b: sum(v for k, v in stats.items() if k.startswith(b + "_")) for b in ("A", "B")}
    print("[base_bodies_v2] tris", stats, "total", total)
    stage(sc)
    review(rows, OUT_SHAPES, [("front", 0.0, 1.75), ("side", 90.0, 0.62)])
    for c in list(bpy.data.collections):
        if c.name.startswith("Shapes_"):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(c)
    for c in bpy.data.collections:
        c.hide_render = False
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("[base_bodies_v2] ->", OUT_BLEND, OUT_SHAPES)


main()
