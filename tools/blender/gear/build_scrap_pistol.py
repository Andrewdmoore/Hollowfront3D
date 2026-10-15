## Scrap Pistol (gear id scrap_pistol, category weapons): the Operator's starter sidearm, remade for the gear library.
## A chunky salvaged pistol: raked grip with wire wraps, boxy receiver and slide, welded side plate, a power cell
## clamped on the right, heat fins over the barrel, a muzzle ring. +Y = barrel direction, +Z = up; origin near the
## grip. Socket_Grip sits in the middle of the handle, Socket_Muzzle at the muzzle core (GearCatalog aligns
## Socket_Grip to the right hand with the catalog's shared weapon offset).
## Slots: GEAR_Body (dark / worn metal, rust, olive wraps on the atlas), GEAR_Trim (slide strips, fins, muzzle ring,
## cell clamps, trigger), GEAR_Glow (power cell, muzzle core, front sight dot).
## Run: blender -b --factory-startup --python tools/blender/gear/build_scrap_pistol.py
## Writes assets/gear/weapons/scrap_pistol.blend (the item + one Asset Browser entry per rarity) and scrap_pistol.glb.
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "scrap_pistol"
CATEGORY = "weapons"
OUT_DIR = os.path.join(G.GEAR_DIR, CATEGORY)

G.reset_scene()
os.makedirs(OUT_DIR, exist_ok=True)
G.write_asset_catalogs()
cat = G.catalog()

b = G.GearBuilder()
RAKE = ("X", -14)
# grip, wire wraps, magazine plate
b.box((0, -0.010, 0.004), (0.030, 0.044, 0.090), tone="dark_metal", rot=RAKE)
for z in (-0.022, 0.006):
    b.box((0, -0.010 - z * 0.25, z), (0.033, 0.047, 0.008), tone="olive", rot=RAKE)
b.box((0, -0.022, -0.044), (0.033, 0.048, 0.010), tone="rust", rot=RAKE)
# receiver, slide, hammer, rear serrations
b.box((0, 0.045, 0.058), (0.032, 0.150, 0.030), tone="floor_metal")
b.box((0, 0.048, 0.090), (0.031, 0.168, 0.034), tone="ash_grey_dark")
b.box((0, -0.040, 0.090), (0.012, 0.012, 0.018), tone="dark_metal")
for y in (-0.024, -0.015, -0.006):
    b.box((0, y, 0.090), (0.033, 0.003, 0.026), tone="dark_metal")
# welded scrap plate on the left
b.box((-0.0175, 0.030, 0.060), (0.004, 0.060, 0.024), tone="rust", rot=("X", 6))
# barrel, muzzle ring + glowing core
b.cyl((0, 0.125, 0.082), (0, 0.176, 0.082), 0.009, tone="dark_metal")
b.cyl((0, 0.170, 0.082), (0, 0.181, 0.082), 0.013, slot=G.TRIM)
b.cyl((0, 0.180, 0.082), (0, 0.183, 0.082), 0.006, slot=G.GLOW)
# trim strips along the slide, heat fins
for x in (-0.0162, 0.0162):
    b.box((x, 0.060, 0.090), (0.003, 0.110, 0.008), slot=G.TRIM)
for y in (0.092, 0.106, 0.120):
    b.box((0, y, 0.109), (0.026, 0.006, 0.008), slot=G.TRIM)
# power cell on the right with two clamps
b.cyl((0.022, -0.004, 0.068), (0.022, 0.052, 0.068), 0.0095, slot=G.GLOW, seg=8)
for y in (0.0, 0.048):
    b.box((0.020, y, 0.068), (0.016, 0.006, 0.024), slot=G.TRIM)
# sights
b.box((0, -0.026, 0.110), (0.024, 0.008, 0.012), tone="dark_metal")
b.box((0, 0.124, 0.110), (0.006, 0.006, 0.010), slot=G.GLOW)
# trigger guard, front post, trigger
b.box((0, 0.030, 0.026), (0.008, 0.052, 0.006), tone="dark_metal")
b.box((0, 0.055, 0.038), (0.008, 0.006, 0.028), tone="dark_metal")
b.box((0, 0.020, 0.036), (0.006, 0.006, 0.020), slot=G.TRIM, rot=("X", -10))

item = b.finish(ID, G.base_materials())
# sockets: the handle's middle (between the wire wraps, on the raked grip's centre line), the muzzle core's face
G.add_weapon_sockets(item, grip=(0.0, -0.011, 0.0), muzzle=(0.0, 0.1835, 0.082))
blend_path = os.path.join(OUT_DIR, ID + ".blend")
glb_path = os.path.join(OUT_DIR, ID + ".glb")
G.export_glb(item, glb_path)

# one Asset Browser entry per rarity: linked duplicates (shared mesh) with the rarity's materials on object slots
previews = tempfile.mkdtemp(prefix="gear_")
info = cat["items"][ID]
for i, r in enumerate(info["rarities"]):
    rd = cat["rarities"][r]
    if r == "standard_issue":
        ob = item
    else:
        ob = item.copy()      # no sockets on the preview duplicates: only the exported item carries them
        ob.name = "%s.%s" % (ID, r)
        G.bpy.context.scene.collection.objects.link(ob)
        for slot, m in zip(ob.material_slots, G.rarity_materials(r)):
            slot.link = "OBJECT"
            slot.material = m
    ob.location = (i * 0.3, 0, 0)
    png = os.path.join(previews, ob.name + ".png")
    G.render_preview(ob, png)
    G.mark_asset(ob, CATEGORY, ["pistol", "operator", r], "%s (%s): %s" % (info["display_name"], rd["display_name"], rd["look"]), png)
item.location = (0, 0, 0)
G.bpy.ops.file.make_paths_relative()
G.save_blend(blend_path)
