## Pack headgear (category headgear): the Quaternius packs' hats and helmets as gear-library items -- Hard Hat, Straw
## Hat, Spacesuit Helmet, Tactical Helmet, Comms Headset. Each is the pack mesh (assets/packs/, not in git) split off
## its head, its colours mapped onto the rarity slots (GEAR_Body on a palette tone of the shared atlas, GEAR_Trim,
## GEAR_Glow; small lamps added where the original has no light), turned to the gear convention (+Y = facing, +Z = up)
## with Socket_Head where the catalog's "helmet" rule puts it on the Head bone, so it sits exactly as on the pack head.
## Bone-attached (data/gear_catalog.json attach rule "helmet"); attach.fit scales it for the other frame.
## Run: blender -b --factory-startup --python tools/blender/gear/build_pack_headgear.py
import math, os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector, Matrix
import gear_lib as G
import appearance_lib as A

CATEGORY = "headgear"
OUT_DIR = os.path.join(G.GEAR_DIR, CATEGORY)
## The Head bone (both frames) and the catalog helmet rule's offset in its space, in the packs' Blender space:
## bone-space +Y (Godot) = Blender +Z, +Z (facing) = Blender -Y.
HEAD = Vector((0.0, -0.0431, 1.5873))
SOCKET = HEAD + Vector((0.0, -0.012, 0.085))

## id -> source frame and outfit, pack colour -> (slot, tone), tags, extras
ITEMS = {
    "hard_hat": {"src": ("masculine", "Worker"), "map": {"Worker_Yellow": (G.BODY, "amber")}, "brim": 1.712,
                 "lamps": [("front", 1.79)], "tags": ["hat", "worker"]},
    "straw_hat": {"src": ("masculine", "Farmer"), "map": {"Beige": (G.BODY, "sand_light"), "Red": (G.TRIM, None)},
                  "lamps": [], "tags": ["hat", "farmer"]},
    "spacesuit_helmet": {"src": ("masculine", "Spacesuit"), "map": {"Grey": (G.BODY, "dark_metal"), "SciFi_Light": (G.BODY, "white_panel"),
                         "SciFi_Light_Accent": (G.TRIM, None)}, "lamps": [("left", 1.70), ("right", 1.70)], "tags": ["helmet", "sealed"]},
    "tactical_helmet": {"src": ("masculine", "Swat"), "map": {"Swat_Black": (G.BODY, "dark_metal"), "Swat": (G.TRIM, None),
                        "Visor": (G.GLOW, None)}, "lamps": [], "tags": ["helmet", "tactical"]},
    "comms_headset": {"src": ("feminine", "SciFi"), "map": {"Blue": (G.BODY, "dark_metal")}, "boom_x": 0.08,
                      "lamps": [("mic", 0.0)], "tags": ["headset", "comms"]},
}


def lamp(b, at, out, size=0.016):
    """A small lamp: a housing box on the surface at `at` facing `out`, a glowing lens in front."""
    out = out.normalized()
    rot = out.to_track_quat("Y", "Z").to_matrix()
    for (dy, sx, sz, slot) in ((0.004, size, size * 0.75, G.BODY), (0.0095, size * 0.7, size * 0.5, G.GLOW)):
        c = at + out * dy
        half = [Vector((x * sx / 2, y * 0.006 / 2, z * sz / 2)) for x, y, z in
                [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]]
        v = [c + rot @ h for h in half]
        f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        b._add(v, f, slot, "dark_metal", G.V_WORN)


def finish(b, name):
    """GearBuilder.finish without the normal recalculation (the pack meshes are open shells: keep their own winding),
    duplicate vertices welded."""
    import bmesh
    bmesh.ops.remove_doubles(b.bm, verts=b.bm.verts, dist=1e-6)
    me = bpy.data.meshes.new(name)
    b.bm.to_mesh(me)
    b.bm.free()
    for m in G.base_materials():
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def build(item_id, spec):
    body, outfit = spec["src"]
    head = A.import_pack_head(body, outfit)
    b = G.GearBuilder()
    pts = []
    for mname, (slot, tone) in spec["map"].items():
        for poly in head[mname]["polys"]:
            s = slot
            if "brim" in spec and slot == G.BODY and max(v.z for v in poly) < spec["brim"]:
                s = G.TRIM
            if "boom_x" in spec and slot == G.BODY and max(abs(v.x) for v in poly) < spec["boom_x"]:
                s = G.TRIM
            b._add(list(poly), [tuple(range(len(poly)))], s, tone or "dark_metal", G.V_WORN)
            pts.extend(poly)
    for where, z in spec["lamps"]:
        if where == "front":
            band = [p for p in pts if abs(p.x) < 0.02 and abs(p.z - z) < 0.02]
            p = min(band, key=lambda v: v.y)
            lamp(b, p, Vector((0, -1, 0.15)))
        elif where in ("left", "right"):
            sgn = 1 if where == "left" else -1
            band = [p for p in pts if abs(p.z - z) < 0.02 and p.x * sgn > 0]
            p = max(band, key=lambda v: abs(v.x))
            lamp(b, p, Vector((sgn, -0.2, 0)), size=0.02)
        elif where == "mic":
            p = min(pts, key=lambda v: v.y)               # the boom's tip, in front of the mouth
            lamp(b, p, Vector((0, -1, 0)), size=0.009)
    ob = finish(b, item_id)
    # gear convention: Socket_Head at the origin, +Y = facing (the packs face -Y)
    ob.data.transform(Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Translation(-SOCKET))
    G.add_socket(ob, "Socket_Head", (0.0, 0.0, 0.0))
    return ob


def main():
    G.reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    G.write_asset_catalogs()
    cat = G.catalog()
    previews = tempfile.mkdtemp(prefix="gear_")
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(ITEMS)
    for item_id in only:
        G.reset_scene()
        spec = ITEMS[item_id]
        item = build(item_id, spec)
        G.export_glb(item, os.path.join(OUT_DIR, item_id + ".glb"))
        info = cat["items"][item_id]
        for i, r in enumerate(info["rarities"]):
            rd = cat["rarities"][r]
            if r == "standard_issue":
                ob = item
            else:
                ob = item.copy()
                ob.name = "%s.%s" % (item_id, r)
                bpy.context.scene.collection.objects.link(ob)
                for slot, m in zip(ob.material_slots, G.rarity_materials(r)):
                    slot.link = "OBJECT"
                    slot.material = m
            ob.location = (i * 0.45, 0, 0)
            png = os.path.join(previews, ob.name + ".png")
            G.render_preview(ob, png)
            G.mark_asset(ob, CATEGORY, spec["tags"] + [r], "%s (%s): %s" % (info["display_name"], rd["display_name"], rd["look"]), png)
        item.location = (0, 0, 0)
        G.save_blend(os.path.join(OUT_DIR, item_id + ".blend"))


main()
