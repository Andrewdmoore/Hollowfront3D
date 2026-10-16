## Salvager Helmet (gear id salvager_helmet, category headgear): a scrap-metal work helmet -- dome built from stacked
## rings, a brim, a glowing visor slit across the front and a side lamp. Bone-attached (data/gear_catalog.json attach
## rule "helmet": Socket_Head on the Head bone) and hides the hair (attach.hides). Origin / Socket_Head = the middle of
## the head, +Y = facing, +Z = up. Slots: GEAR_Body (worn metal), GEAR_Trim (brim, ribs, lamp housing), GEAR_Glow
## (visor slit, lamp).
## Run: blender -b --factory-startup --python tools/blender/gear/build_salvager_helmet.py
import math, os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "salvager_helmet"
CATEGORY = "headgear"
OUT_DIR = os.path.join(G.GEAR_DIR, CATEGORY)
R = 0.15           # dome radius (Quaternius heads are big and round)

G.reset_scene()
os.makedirs(OUT_DIR, exist_ok=True)
G.write_asset_catalogs()
cat = G.catalog()

b = G.GearBuilder()
# dome: rings stacked up from the brow line, shrinking
rings = 7
for i in range(rings):
    z0 = 0.02 + i * 0.03
    t0 = (z0 - 0.02) / (rings * 0.03)
    t1 = (z0 + 0.03 - 0.02) / (rings * 0.03)
    r0 = R * math.cos(t0 * math.pi * 0.45)
    r1 = R * math.cos(t1 * math.pi * 0.45)
    b.cyl((0, 0, z0), (0, 0, z0 + 0.03), r0, tone="floor_metal" if i % 2 else "ash_grey_dark", seg=12, r1=r1)
b.cyl((0, 0, 0.0), (0, 0, 0.022), R * 1.02, tone="dark_metal", seg=12)              # band over the ears
b.cyl((0, 0, -0.004), (0, 0, 0.006), R * 1.06, slot=G.TRIM, seg=12)                # brim
for a in (0, 90, 180, 270):                                                           # welded ribs
    b.box((R * 0.72 * math.sin(math.radians(a)), R * 0.72 * math.cos(math.radians(a)), 0.13), (0.012, 0.012, 0.18),
          slot=G.TRIM, rot=("Y" if a in (90, 270) else "X", (-38 if a in (0, 90) else 38)))
b.box((0, R * 0.98, 0.034), (0.16, 0.012, 0.018), slot=G.GLOW)                       # visor slit
b.box((R * 1.0, 0.02, 0.045), (0.03, 0.05, 0.035), slot=G.TRIM)                       # side lamp housing
b.cyl((R * 1.0, 0.045, 0.045), (R * 1.0, 0.052, 0.045), 0.012, slot=G.GLOW, seg=8)

item = b.finish(ID, G.base_materials())
G.add_socket(item, "Socket_Head", (0.0, 0.0, 0.0))
G.export_glb(item, os.path.join(OUT_DIR, ID + ".glb"))
previews = tempfile.mkdtemp(prefix="gear_")
info = cat["items"][ID]
for i, r in enumerate(info["rarities"]):
    rd = cat["rarities"][r]
    if r == "standard_issue":
        ob = item
    else:
        ob = item.copy()
        ob.name = "%s.%s" % (ID, r)
        G.bpy.context.scene.collection.objects.link(ob)
        for slot, m in zip(ob.material_slots, G.rarity_materials(r)):
            slot.link = "OBJECT"
            slot.material = m
    ob.location = (i * 0.45, 0, 0)
    png = os.path.join(previews, ob.name + ".png")
    G.render_preview(ob, png)
    G.mark_asset(ob, CATEGORY, ["helmet", r], "%s (%s): %s" % (info["display_name"], rd["display_name"], rd["look"]), png)
item.location = (0, 0, 0)
G.bpy.ops.file.make_paths_relative()
G.save_blend(os.path.join(OUT_DIR, ID + ".blend"))
