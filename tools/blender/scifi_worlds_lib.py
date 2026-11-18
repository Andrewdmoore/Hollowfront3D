## POLYGON Sci-Fi Worlds pieces converted for Ashfall (docs/SCIFI_WORLDS_ASSETS.md). exec() it from a pass run on a .blend
## that has the outpost atlas materials (hollowfront_outpost.blend, ashen_reaches.blend):
##   exec(open(r"C:\Dev\hollowfront3d\tools\blender\scifi_worlds_lib.py").read())
##   me = sfw_mesh("SM_Prop_Crate_01")        # the converted mesh (made once per .blend, shared by every placement)
## The pack itself stays outside the repo (assets/packs/synty/scifi-worlds, git-ignored); what the game uses is the
## converted mesh saved in the .blend and exported with it.
## Conversion:
##  - the model's meshes joined into one, in metres, +Z up, its origin at the centre of its base;
##  - every face re-coloured from the pack's atlas swatch under it to the nearest Ashfall tone (muted ash-grey, rust,
##    dark gunmetal, faded Kessler grey-and-amber, sand, olive; the pack's blues / purples become gunmetal and Kessler
##    grey, its bright paint faded), mapped onto OUR atlas (T_Outpost_Atlas: M_Outpost_Atlas / _Emissive), so it shares
##    the station's material, its baked wear and, in Godot, the weathering shader (outpost_import.gd);
##  - the atlas variant per face carries the weathering: walls of structural tones grime towards the ground (V_WALL,
##    the tile's v = height up the face), metal / wood / olive faces get worn edges (V_WORN), some vertical metal faces
##    rust streaks (V_RUST), up-facing faces a dusty light variant (V_LIGHT), down-facing ones dark (V_DARK);
##  - the pack's emissive swatches (its Emissive_Mask) glow amber or cyan (V_EMIT on M_Outpost_Atlas_Emissive):
##    warm ones amber, cool ones cyan -- the station's grimy amber / cyan scheme.
import bpy, bmesh, colorsys, math, os
import numpy as np
from mathutils import Vector, Matrix

exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
# (this .blend's OWN atlas materials: the zone also links the station's, under the same names -- a piece on the linked
# one would export a second copy of the atlas into the zone's GLB)
M_ATLAS = next(m for m in bpy.data.materials if m.name.startswith("M_Outpost_Atlas") and not m.name.startswith("M_Outpost_Atlas_Emissive") and m.library is None)
M_EMIT = next(m for m in bpy.data.materials if m.name.startswith("M_Outpost_Atlas_Emissive") and m.library is None)

SFW_RAW = r"C:\Dev\hollowfront3d\assets\packs\synty\scifi-worlds\extracted\Assets\PolygonSciFiWorlds"
SFW_MODELS = os.path.join(SFW_RAW, "Models")
_SFW_IMG = {}


def _sfw_image(name):
    if name not in _SFW_IMG:
        img = bpy.data.images.load(os.path.join(SFW_RAW, "Textures", name), check_existing=True)
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
        _SFW_IMG[name] = px
        bpy.data.images.remove(img)
    return _SFW_IMG[name]


def _sample(px, u, v):
    h, w = px.shape[:2]
    x = min(max(int((u % 1.0) * w), 0), w - 1)
    y = min(max(int((v % 1.0) * h), 0), h - 1)           # (Blender pixels: row 0 = the bottom, as UV v = 0)
    return px[y, x]


def sfw_tone(rgb, emissive):
    """An atlas swatch (linear RGB from the image) -> (Ashfall tone, emissive?)."""
    r, g, b = [c ** (1 / 2.2) for c in rgb[:3]]          # (to sRGB-ish for the hue / lightness rules)
    hue, sat, val = colorsys.rgb_to_hsv(r, g, b)
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    deg = hue * 360.0
    if emissive and val > 0.35:
        warm = sat < 0.25 or deg < 70 or deg > 300
        return ("amber" if warm else "cyan"), True
    # (one step darker than the swatch's own lightness, never the clean concrete white: nothing factory-fresh)
    if lum < 0.12:
        return "dark_metal", False
    if sat < 0.16:
        # (the pack's sci-fi whites and light greys: gunmetal and faded Kessler grey under the desert sun -- a step
        # lighter read near-white in game, like fresh paint)
        if lum < 0.40:
            return "dark_metal", False
        if lum < 0.58:
            return "floor_metal", False
        if lum < 0.80:
            return "ash_grey_dark", False
        return "ash_grey", False
    if deg < 22 or deg >= 330:
        return "rust", False
    if deg < 48:                                          # orange / brown
        if lum < 0.30:
            return "wood_dark", False
        if lum < 0.46:
            return "packed_dirt" if sat < 0.55 else "rust", False
        return "rust" if sat > 0.55 else "sand_ash", False
    if deg < 70:                                          # yellow: faded Kessler amber paint (strong small accents), or sand
        return ("hazard" if sat > 0.7 and lum > 0.55 else "sand_ash"), False
    if deg < 170:                                         # green
        return "olive", False
    if deg < 265:                                         # cyan / blue: gunmetal and Kessler grey
        return ("floor_metal" if lum < 0.38 else "ash_grey_dark" if lum < 0.6 else "ash_grey"), False
    return ("dark_metal" if lum < 0.3 else "ash_grey_dark"), False   # purple / magenta


def _face_variant(tone, emissive, n, seed):
    if emissive:
        return V_EMIT
    if tone in ("hazard", "sign_paint", "glass_dark"):
        return V_SOLID
    vertical = abs(n.z) < 0.35
    if n.z > 0.7:
        return V_WORN                                     # (worn on top; the dust is the weathering shader's)
    if n.z < -0.35:
        return V_DARK
    if tone == "rust":
        return V_RUST if vertical else V_WORN
    if tone in ("dark_metal", "floor_metal") and vertical and seed % 10 < 3:
        return V_RUST                                     # (rust streaks on some metal sides)
    if tone in STRUCT:
        if vertical and seed % 4 == 0:
            return V_RUST                                 # (rust run down a quarter of the painted sides)
        return V_WALL if vertical else V_SOLID
    return V_WORN


def _import_fbx(name):
    path = os.path.join(SFW_MODELS, name + ".fbx")
    assert os.path.exists(path), "not in the pack: " + path
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, use_custom_normals=False)
    return [o for o in bpy.data.objects if o not in before]


def sfw_mesh(name):
    """The converted mesh of pack model `name` (e.g. "SM_Prop_Crate_01"), made once per .blend: "SFW_<name>"."""
    key = "SFW_" + name.removeprefix("SM_")
    # (this .blend's own: the zone links the station's, made the same way under the same names, on ITS materials)
    have = next((m for m in bpy.data.meshes if m.name == key and m.library is None), None)
    if have:
        return have
    objs = _import_fbx(name)
    meshes = [o for o in objs if o.type == 'MESH']
    assert meshes, "no mesh in " + name
    tex = _sfw_image("Alts/PolygonScifiWorlds_Texture_01_A.png")
    mask = _sfw_image("Emissive/Emissive_Mask.png")
    bm = bmesh.new()
    for o in meshes:
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        tmp.transform(o.matrix_world)
        me_tmp = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me_tmp)
        tmp.free()
        bm.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    # metres, base centre at the origin
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    size = hi - lo
    s = 0.01 if max(size) > 60.0 else 1.0                 # (an FBX in centimetres)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))), verts=bm.verts)
    old_uv = bm.loops.layers.uv.active
    cols = []
    for f in bm.faces:
        if old_uv is not None:
            u = sum(l[old_uv].uv.x for l in f.loops) / len(f.loops)
            v = sum(l[old_uv].uv.y for l in f.loops) / len(f.loops)
            rgb = _sample(tex, u, v)
            em = _sample(mask, u, v)[0] > 0.5
        else:
            rgb, em = (0.3, 0.3, 0.3, 1.0), False
        cols.append(sfw_tone(rgb, em))
    for layer in list(bm.loops.layers.uv):
        bm.loops.layers.uv.remove(layer)
    uvl = bm.loops.layers.uv.new("UVMap")
    for i, f in enumerate(bm.faces):
        tone, em = cols[i]
        f.smooth = False
        f.material_index = 1 if em else 0
        n = f.normal.normalized() if f.normal.length > 1e-9 else Z
        var = _face_variant(tone, em, n, hash((round(f.calc_center_median().x, 2), round(f.calc_center_median().y, 2), i)) & 0xFFFF)
        P = [l.vert.co for l in f.loops]
        if abs(n.z) < 0.35:
            t = Vector((-n.y, n.x, 0)).normalized() if Vector((n.x, n.y, 0)).length > 1e-6 else Vector((1, 0, 0))
            bv = Z
        else:
            le = max(f.edges, key=lambda e: e.calc_length())
            t = (le.verts[1].co - le.verts[0].co).normalized()
            bv = n.cross(t).normalized()
        us = [p.dot(t) for p in P]
        vs = [p.dot(bv) for p in P]
        u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
        wu, wv = max(u1 - u0, 1e-6), max(v1 - v0, 1e-6)
        for k, l in enumerate(f.loops):
            if var in (V_SOLID, V_EMIT) or wu < 0.03 or wv < 0.03:
                uu, vv = 0.5, 0.5
            else:
                uu, vv = (us[k] - u0) / wu, (vs[k] - v0) / wv
            l[uvl].uv = tile_uv(tone, var, uu, vv)
    me = bpy.data.meshes.new(key)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(M_ATLAS)
    me.materials.append(M_EMIT)
    me["sfw_source"] = name
    me["sfw_size"] = [round(c * s, 3) for c in size]
    return me


def sfw_place(mesh, coll, name, loc, yaw_deg=0.0, scale=1.0):
    """A placement: an object sharing `mesh` (glTF exports one mesh, Godot one resource)."""
    ob = bpy.data.objects.new(name, mesh)
    ob.location = loc
    ob.rotation_euler = (0.0, 0.0, math.radians(yaw_deg))
    ob.scale = (scale, scale, scale)
    coll.objects.link(ob)
    return ob
