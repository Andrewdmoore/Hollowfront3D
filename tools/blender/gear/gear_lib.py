## Shared helpers for Hollowfront gear builds (tools/blender/gear/build_<id>.py). See README.md next to this file.
##
##  - paths: the repo, assets/gear/<category>/, data/gear_catalog.json, the palette atlas (assets/textures)
##  - materials: the three gear slots every item uses (+ the optional fixed GEAR_Fluid / GEAR_Glass) -- GEAR_Body (worn metal on the shared palette atlas
##    T_Outpost_Atlas + its MR map), GEAR_Trim (flat accent strips), GEAR_Glow (lights / cells) -- and per-rarity
##    copies of them (GEAR_Body.relic ...) built from the catalog's rarity table, for Blender previews
##  - GearBuilder: primitives (boxes, cylinders, wedges) into ONE mesh with a material slot per part, atlas UVs
##    from a palette tone per part
##  - sockets: the standard empties every weapon carries -- Socket_Grip (where the palm wraps the handle; +Y along the
##    barrel / blade, +Z up) and Socket_Muzzle (the barrel tip, where shots and muzzle effects start). Godot aligns
##    Socket_Grip to the hand bone (GearCatalog.attach), so the mesh origin itself doesn't matter
##  - assets: mark an object as an asset in its category's Asset Browser catalog, with tags and a rendered preview
##  - export: the item alone to <category>/<id>.glb (+Y up; the three slot materials, NO images: Godot's GearCatalog
##    puts the shared atlas on GEAR_Body, so the atlas isn't copied into every item)
## Run builds headless:  blender -b --factory-startup --python tools/blender/gear/build_<id>.py
import bpy, bmesh, json, math, os
from mathutils import Matrix, Vector

REPO = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
GEAR_DIR = os.path.join(REPO, "assets", "gear")
CATALOG_JSON = os.path.join(REPO, "data", "gear_catalog.json")
ATLAS = os.path.join(REPO, "assets", "textures", "T_Outpost_Atlas.png")
ATLAS_MR = os.path.join(REPO, "assets", "textures", "T_Outpost_Atlas_MR.png")
CATEGORIES = ["weapons", "headgear", "shoulders", "back", "chest", "legs", "boots", "tools", "trinkets"]
SLOTS = ["GEAR_Body", "GEAR_Trim", "GEAR_Glow"]
BODY, TRIM, GLOW = range(3)
## Optional fixed slots after the three rarity slots (same order): an item's own look that rarity never changes --
## GEAR_Fluid (an emissive liquid, e.g. the Scrap Injector's green vials) and GEAR_Glass (translucent glass).
FIXED_SLOTS = ["GEAR_Fluid", "GEAR_Glass"]
FLUID, GLASS = 3, 4

# Asset Browser catalogs (assets/gear/blender_assets.cats.txt): fixed UUIDs, one per category.
CAT_UUIDS = {
    "weapons": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e01", "headgear": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e02",
    "shoulders": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e03", "back": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e04",
    "chest": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e05", "legs": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e06",
    "boots": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e07", "tools": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e08", "trinkets": "5d2f4a10-7c1e-4b8a-9f01-0a1b2c3d4e09",
}

# The shared palette atlas (same layout as tools/blender/ashfall_lib.py): 22 tones, 2 per row, 8 variants each.
SIZE, T, PAD = 1024, 64, 4
IN_PX = T - 2 * PAD
TONE_NAMES = ["ash_grey", "ash_grey_dark", "dark_metal", "concrete", "rust", "floor_metal", "cyan", "amber",
              "sand_light", "sand_ash", "packed_dirt", "hazard", "wood", "wood_dark", "glass_dark", "olive",
              "coolant", "white_panel", "screen", "rock", "sign_paint", "bulb"]
TI = {n: i for i, n in enumerate(TONE_NAMES)}
V_SOLID, V_WALL, V_WORN, V_RUST, V_LIGHT, V_DARK, V_EMIT, V_SPECK = range(8)


def catalog():
    with open(CATALOG_JSON, encoding="utf-8") as f:
        return json.load(f)


def reset_scene():
    """An empty scene (keeps the file's settings)."""
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
        for x in list(block):
            if x.users == 0:
                block.remove(x)


def tile_uv(tone, variant, u, v):
    ti = TI[tone]
    row, c = ti // 2, (ti % 2) * 8 + variant
    e = 0.5 / IN_PX
    u = min(max(u, e), 1 - e)
    v = min(max(v, e), 1 - e)
    return ((c * T + PAD + u * IN_PX) / SIZE, (row * T + PAD + v * IN_PX) / SIZE)   # (pixel row 0 = UV bottom)


# ---------------------------------------------------------------- materials

def _image(path, noncolor):
    name = os.path.basename(path)
    im = bpy.data.images.get(name) or bpy.data.images.load(path)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    return im


def _principled(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    b.location = (200, 0)
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m, nt, b


def body_material(name="GEAR_Body", look=None):
    """Worn metal from the palette atlas; `look` (a catalog rarity "body" entry) tints it and scales roughness /
    metallic, as GearCatalog does in Godot. Without one: the plain base material the GLB carries."""
    look = look or {"tint": [1, 1, 1], "roughness_scale": 1.0, "metallic_scale": 1.0}
    m, nt, b = _principled(name)
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = _image(ATLAS, False)
    tc.interpolation = "Closest"
    tc.location = (-600, 200)
    tm = nt.nodes.new("ShaderNodeTexImage")
    tm.image = _image(ATLAS_MR, True)
    tm.interpolation = "Closest"
    tm.location = (-600, -150)
    sp = nt.nodes.new("ShaderNodeSeparateColor")
    sp.location = (-300, -150)
    nt.links.new(tm.outputs["Color"], sp.inputs["Color"])
    col = tc.outputs["Color"]
    if look["tint"] != [1, 1, 1]:
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[7].default_value = (*look["tint"], 1.0)
        mix.location = (-250, 200)
        nt.links.new(col, mix.inputs[6])
        col = mix.outputs[2]
    nt.links.new(col, b.inputs["Base Color"])
    for socket, chan, scale in (("Roughness", 1, look["roughness_scale"]), ("Metallic", 2, look["metallic_scale"])):
        src = sp.outputs[chan]
        if scale != 1.0:
            mul = nt.nodes.new("ShaderNodeMath")
            mul.operation = "MULTIPLY"
            mul.use_clamp = True
            mul.inputs[1].default_value = scale
            mul.location = (-50, -150 - 120 * chan)
            nt.links.new(src, mul.inputs[0])
            src = mul.outputs[0]
        nt.links.new(src, b.inputs[socket])
    return m


def flat_material(name, color, roughness, metallic, emission=None, energy=0.0):
    m, nt, b = _principled(name)
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = roughness
    b.inputs["Metallic"].default_value = metallic
    if emission and energy > 0.0:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = energy
    return m


def base_materials():
    """The three slots as exported (Standard-Issue values): what the GLB carries and Godot swaps per rarity."""
    std = catalog()["rarities"]["standard_issue"]
    return [body_material("GEAR_Body"), flat_material("GEAR_Trim", std["trim"]["color"], std["trim"]["roughness"], std["trim"]["metallic"]),
            flat_material("GEAR_Glow", std["glow"]["color"], 0.4, 0.0, std["glow"]["color"], std["glow"]["energy"])]


def fluid_material(color, energy=1.0, base_scale=0.35):
    """GEAR_Fluid: a glowing liquid that keeps its colour in every rarity (a darker base under the emission, so it
    reads as coloured, not white, once the glow blooms)."""
    return flat_material("GEAR_Fluid", tuple(c * base_scale for c in color), 0.15, 0.0, color, energy)


def glass_material(color=(0.78, 0.95, 0.88), alpha=0.3):
    """GEAR_Glass: clear-ish glass, alpha-blended (glTF alphaMode BLEND), the same in every rarity."""
    m = flat_material("GEAR_Glass", color, 0.05, 0.0)
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Alpha"].default_value = alpha
    try:
        m.surface_render_method = "BLENDED"
    except (AttributeError, TypeError):
        m.blend_method = "BLEND"
    m.use_backface_culling = False
    return m


def rarity_materials(rarity):
    """GEAR_Body.<rarity>, GEAR_Trim.<rarity>, GEAR_Glow.<rarity> from the catalog (Blender previews / assets)."""
    r = catalog()["rarities"][rarity]
    t, g = r["trim"], r["glow"]
    return [body_material("GEAR_Body." + rarity, r["body"]),
            flat_material("GEAR_Trim." + rarity, t["color"], t["roughness"], t["metallic"], t.get("emission"), t.get("emission_energy", 0.0)),
            flat_material("GEAR_Glow." + rarity, g["color"], 0.35, 0.0, g["color"], g["energy"])]


# ---------------------------------------------------------------- geometry

class GearBuilder:
    """Collects primitive parts into one mesh. Each part has a material slot (BODY / TRIM / GLOW) and, for BODY,
    a palette tone (its UVs land in that tone's atlas tile: worn variant, faces projected flat)."""

    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def _add(self, verts, faces, slot, tone, variant):
        vs = [self.bm.verts.new(v) for v in verts]
        for f in faces:
            face = self.bm.faces.new([vs[i] for i in f])
            face.material_index = slot
            face.smooth = False
            n = face.normal
            t = (face.loops[1].vert.co - face.loops[0].vert.co).normalized()
            b = n.cross(t).normalized()
            us = [l.vert.co.dot(t) for l in face.loops]
            ws = [l.vert.co.dot(b) for l in face.loops]
            u0, u1, w0, w1 = min(us), max(us), min(ws), max(ws)
            for l, uu, ww in zip(face.loops, us, ws):
                if slot == BODY:
                    l[self.uv].uv = tile_uv(tone, variant, (uu - u0) / max(u1 - u0, 1e-6), (ww - w0) / max(w1 - w0, 1e-6))
                else:
                    l[self.uv].uv = tile_uv("white_panel", V_SOLID, 0.5, 0.5)

    def box(self, center, size, slot=BODY, tone="dark_metal", variant=V_WORN, rot=None):
        """Axis-aligned box at `center` with `size` (x, y, z); `rot`: (axis, degrees) about the box centre."""
        cx, cy, cz = center
        sx, sy, sz = (s / 2 for s in size)
        v = [Vector((cx + x * sx, cy + y * sy, cz + z * sz)) for x, y, z in
             [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]]
        if rot:
            m = Matrix.Rotation(math.radians(rot[1]), 3, rot[0])
            c = Vector(center)
            v = [c + m @ (p - c) for p in v]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self._add(v, f, slot, tone, variant)

    def cyl(self, a, b, r, slot=BODY, tone="dark_metal", variant=V_WORN, seg=10, r1=None):
        """Capped cylinder from point a to point b (radius r, r1 at b)."""
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized()
        w = axis.cross(u).normalized()
        r1 = r if r1 is None else r1
        v = []
        for end, rr in ((a, r), (b, r1)):
            for k in range(seg):
                ang = 2 * math.pi * k / seg
                v.append(end + (u * math.cos(ang) + w * math.sin(ang)) * rr)
        f = [tuple(range(seg))[::-1], tuple(range(seg, 2 * seg))]
        f += [(k, (k + 1) % seg, seg + (k + 1) % seg, seg + k) for k in range(seg)]
        self._add(v, f, slot, tone, variant)

    def finish(self, name, materials):
        me = bpy.data.meshes.new(name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in materials:
            me.materials.append(m)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ---------------------------------------------------------------- sockets

SOCKET_GRIP = "Socket_Grip"
SOCKET_MUZZLE = "Socket_Muzzle"


def add_socket(ob, name, location, rotation=(0.0, 0.0, 0.0)):
    """An empty `name` parented to `ob` at `location` (item space, metres), `rotation` (XYZ Euler degrees) from the
    item's axes. Exported to the GLB as a plain node of that name."""
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.empty_display_type = "ARROWS"
    e.empty_display_size = 0.04
    e.parent = ob
    e.matrix_parent_inverse.identity()
    e.location = location
    e.rotation_euler = tuple(math.radians(a) for a in rotation)
    return e


SOCKET_TIP = "Socket_Tip"


def add_melee_sockets(ob, grip, tip):
    """A melee weapon's two sockets. grip: the middle of the handle where the fist closes on it, +Y along the shaft /
    blade towards the striking end, +Z = the leading edge (the side that hits: an edge, an axe bit). tip: the
    striking end (same orientation), where swing trails and impact effects start."""
    return add_socket(ob, SOCKET_GRIP, grip), add_socket(ob, SOCKET_TIP, tip)


def publish(item, item_id, category, tags, spacing=0.3):
    """The usual end of a build: export the item to <category>/<id>.glb, then one Asset Browser entry per rarity
    (linked duplicates with the rarity's materials on object slots, rendered previews) and save <id>.blend."""
    out_dir = os.path.join(GEAR_DIR, category)
    os.makedirs(out_dir, exist_ok=True)
    export_glb(item, os.path.join(out_dir, item_id + ".glb"))
    import tempfile
    previews = tempfile.mkdtemp(prefix="gear_")
    cat = catalog()
    info = cat["items"][item_id]
    for i, r in enumerate(info["rarities"]):
        rd = cat["rarities"][r]
        if r == "standard_issue":
            ob = item
        else:
            ob = item.copy()      # no sockets on the preview duplicates: only the exported item carries them
            ob.name = "%s.%s" % (item_id, r)
            bpy.context.scene.collection.objects.link(ob)
            for slot, m in zip(ob.material_slots, rarity_materials(r)):
                slot.link = "OBJECT"
                slot.material = m
        ob.location = (i * spacing, 0, 0)
        png = os.path.join(previews, ob.name + ".png")
        render_preview(ob, png)
        mark_asset(ob, category, list(tags) + [r], "%s (%s): %s" % (info["display_name"], rd["display_name"], rd["look"]), png)
    item.location = (0, 0, 0)
    bpy.ops.file.make_paths_relative()
    save_blend(os.path.join(out_dir, item_id + ".blend"))


def add_weapon_sockets(ob, grip, muzzle, grip_rotation=(0.0, 0.0, 0.0)):
    """Every weapon's two sockets. grip: the centre of the handle where the palm wraps it, oriented +Y along the
    barrel / blade and +Z up (the default when the item is modelled that way; `grip_rotation` otherwise).
    muzzle: the barrel tip (same orientation: +Y = the shot direction)."""
    return add_socket(ob, SOCKET_GRIP, grip, grip_rotation), add_socket(ob, SOCKET_MUZZLE, muzzle, grip_rotation)


# ---------------------------------------------------------------- assets / export

## The appearance library's catalogs (build_appearance.py): slot -> (uuid, title). Every build writes the whole file,
## so these live here too.
APPEARANCE_CATS = {
    "head": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f01", "Faces"), "hair": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f02", "Hair"),
    "facial_hair": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f03", "Facial Hair"), "brows": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f04", "Brows"),
    "scar": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f05", "Scars"), "eyewear": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f06", "Eyewear"),
    "face_paint": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f07", "Face Paint"), "piercing": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f08", "Piercings"),
    "headwear": ("6e3a5b21-8d2f-4c9b-a012-1b2c3d4e5f09", "Headwear"),
}


def write_asset_catalogs():
    """assets/gear/blender_assets.cats.txt: one Asset Browser catalog per category (Gear/<Category>) and per appearance
    slot (Appearance/<Slot>)."""
    lines = ["# Blender asset catalogs for the Hollowfront gear library (written by tools/blender/gear/gear_lib.py).",
             "VERSION 1", ""]
    for c in CATEGORIES:
        lines.append("%s:Gear/%s:Gear-%s" % (CAT_UUIDS[c], c.capitalize(), c.capitalize()))
    for uid, title in APPEARANCE_CATS.values():
        lines.append("%s:Appearance/%s:Appearance-%s" % (uid, title, title.replace(" ", "")))
    with open(os.path.join(GEAR_DIR, "blender_assets.cats.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


def mark_asset(ob, category, tags, description, preview_png=None):
    ob.asset_mark()
    ad = ob.asset_data
    ad.catalog_id = CAT_UUIDS[category]
    ad.description = description
    ad.author = "Hollowfront"
    for t in ["hollowfront-gear", category] + list(tags):
        if t not in ad.tags:
            ad.tags.new(t)
    if preview_png and os.path.exists(preview_png):
        try:
            with bpy.context.temp_override(id=ob):
                bpy.ops.ed.lib_id_load_custom_preview(filepath=preview_png)
        except Exception as e:      # previews are a nicety; the asset works without one
            print("[gear] no custom preview for %s: %s" % (ob.name, e))


def render_preview(ob, path, size=256):
    """A small studio render of `ob` alone (Workbench-free: EEVEE if it runs headless, else Cycles CPU)."""
    sc = bpy.context.scene
    hidden = [o for o in sc.objects if o is not ob and o.type == "MESH" and not o.hide_render]
    for o in hidden:
        o.hide_render = True
    cam_data = bpy.data.cameras.new("GearPreviewCam")
    cam = bpy.data.objects.new("GearPreviewCam", cam_data)
    sc.collection.objects.link(cam)
    lo = Vector(ob.bound_box[0])
    hi = Vector(ob.bound_box[6])
    centre = ob.matrix_world @ ((lo + hi) / 2)
    span = (hi - lo).length
    cam.location = centre + Vector((1.15, -0.55, 0.45)).normalized() * span * 1.9
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 70
    sun_data = bpy.data.lights.new("GearPreviewSun", "SUN")
    sun_data.energy = 3.5
    sun = bpy.data.objects.new("GearPreviewSun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    sc.collection.objects.link(sun)
    sc.camera = cam
    if sc.world is None:
        sc.world = bpy.data.worlds.new("GearPreviewWorld")
    sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.09, 0.1, 0.11, 1.0)
    bg.inputs[1].default_value = 0.8
    sc.render.resolution_x = size
    sc.render.resolution_y = size
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.objects.remove(sun, do_unlink=True)
    bpy.data.cameras.remove(cam_data)
    bpy.data.lights.remove(sun_data)


def export_glb(ob, path):
    """`ob` and its sockets (+Y up, its materials without images: the atlas stays shared) to `path`."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    for c in ob.children:
        if c.type == "EMPTY":
            c.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_materials="EXPORT", export_image_format="NONE",
                              export_animations=False)
    print("[gear] exported", path)


def save_blend(path):
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("[gear] saved", path)
