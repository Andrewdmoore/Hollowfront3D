## Scrap Injector (gear id scrap_injector, category weapons): the Corpsman's starter, a patched-together dart pistol
## that fires glowing medical darts. Chunky salvaged frame: raked grip with wire wraps, a fat receiver with a welded
## patch plate and bolts, a gas canister over the back of the grip, a vented shroud round a long needle barrel, and a
## rack of three glass vials of glowing green fluid clamped on the right side, fed into the receiver by tubes. The
## middle vial is cracked: split glass, a crooked shard, crack lines, half its fluid gone, a drop on the rack.
## +Y = barrel direction, +Z = up. Socket_Grip in the middle of the handle (same grip as the Scrap Pistol), Socket_Muzzle
## at the needle tip (GearCatalog aligns Socket_Grip to the right hand with the catalog's shared weapon offset).
## Slots: GEAR_Body (dark / worn metal, rust, olive wraps on the atlas), GEAR_Trim (vial caps, rack straps, barrel
## bands, muzzle collar, trigger), GEAR_Glow (status lights, gauge, front sight: the rarity light), plus the fixed
## GEAR_Fluid (the green vial fluid and the dart tip, green in every rarity) and GEAR_Glass (the vial glass).
## Run: blender -b --factory-startup --python tools/blender/gear/build_scrap_injector.py
## Writes assets/gear/weapons/scrap_injector.blend (the item + one Asset Browser entry per rarity) and scrap_injector.glb.
import os, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "scrap_injector"
CATEGORY = "weapons"
OUT_DIR = os.path.join(G.GEAR_DIR, CATEGORY)
FLUID_GREEN = (0.12, 1.0, 0.18)

G.reset_scene()
os.makedirs(OUT_DIR, exist_ok=True)
G.write_asset_catalogs()
cat = G.catalog()

b = G.GearBuilder()
RAKE = ("X", -14)
# grip (as the Scrap Pistol's, so the shared hand offset fits), wire wraps, rust pad
b.box((0, -0.010, 0.004), (0.032, 0.046, 0.092), tone="dark_metal", rot=RAKE)
for z in (-0.024, 0.004):
    b.box((0, -0.010 - z * 0.25, z), (0.035, 0.049, 0.009), tone="olive", rot=RAKE)
b.box((0, -0.022, -0.045), (0.035, 0.050, 0.011), tone="rust", rot=RAKE)
# fat receiver, top hump, welded patch plate on the left with bolts
b.box((0, 0.040, 0.066), (0.040, 0.170, 0.042), tone="floor_metal")
b.box((0, 0.020, 0.096), (0.034, 0.120, 0.020), tone="ash_grey_dark")
b.box((-0.0215, 0.055, 0.066), (0.004, 0.070, 0.030), tone="rust", rot=("X", -5))
for y, z in ((0.026, 0.078), (0.084, 0.078), (0.026, 0.054), (0.084, 0.054)):
    b.cyl((-0.023, y, z), (-0.0265, y, z), 0.0035, tone="dark_metal", seg=6)
# gas canister over the back of the grip, its clamp ring, and the pressure gauge
b.cyl((0, -0.078, 0.080), (0, -0.040, 0.080), 0.019, tone="rust", seg=10)
b.cyl((0, -0.083, 0.080), (0, -0.078, 0.080), 0.014, tone="dark_metal", seg=10)
b.cyl((0, -0.062, 0.080), (0, -0.056, 0.080), 0.021, slot=G.TRIM, seg=10)
b.cyl((0, -0.050, 0.099), (0, -0.050, 0.106), 0.009, tone="dark_metal", seg=8)
b.cyl((0, -0.050, 0.106), (0, -0.050, 0.108), 0.007, slot=G.GLOW, seg=8)
# vented shroud and the long needle barrel, taped where it was patched, muzzle collar + dart tip
b.box((0, 0.150, 0.070), (0.028, 0.060, 0.026), tone="dark_metal")
for y in (0.130, 0.150, 0.170):
    b.box((0, y, 0.070), (0.030, 0.005, 0.028), slot=G.TRIM)
b.cyl((0, 0.178, 0.070), (0, 0.236, 0.070), 0.0065, tone="ash_grey_dark", seg=8)
b.cyl((0, 0.196, 0.070), (0, 0.208, 0.070), 0.0085, tone="olive", seg=8)
b.cyl((0, 0.228, 0.070), (0, 0.238, 0.070), 0.0105, slot=G.TRIM, seg=8)
b.cyl((0, 0.238, 0.070), (0, 0.244, 0.070), 0.0042, slot=G.FLUID, seg=6, r1=0.0015)
# status lights on the hump, sights
for y in (-0.010, 0.004):
    b.box((0.0, y, 0.107), (0.010, 0.006, 0.004), slot=G.GLOW)
b.box((0, -0.034, 0.109), (0.026, 0.008, 0.012), tone="dark_metal")
b.box((0, 0.076, 0.109), (0.006, 0.006, 0.012), slot=G.GLOW)
# trigger guard, front post, trigger
b.box((0, 0.030, 0.026), (0.008, 0.052, 0.006), tone="dark_metal")
b.box((0, 0.055, 0.038), (0.008, 0.006, 0.028), tone="dark_metal")
b.box((0, 0.020, 0.036), (0.006, 0.006, 0.020), slot=G.TRIM, rot=("X", -10))

# vial rack on the right: a backing plate, two straps, three vials (glass, fluid, caps), feed tubes into the receiver
VX, VR, Z0, Z1 = 0.036, 0.0095, 0.046, 0.104
b.box((0.0235, 0.040, 0.075), (0.005, 0.105, 0.066), tone="dark_metal")
for z in (0.058, 0.092):
    b.box((0.031, 0.040, z), (0.012, 0.108, 0.006), slot=G.TRIM)
for i, y in enumerate((0.004, 0.040, 0.076)):
    cracked = i == 1
    b.cyl((VX, y, Z0), (VX, y, Z0 + 0.007), VR + 0.0015, slot=G.TRIM, seg=8)
    b.cyl((VX, y, Z1 - 0.007), (VX, y, Z1), VR + 0.0015, slot=G.TRIM, seg=8)
    top = Z0 + 0.007 + (0.022 if cracked else 0.046)
    b.cyl((VX, y, Z0 + 0.007), (VX, y, top), VR - 0.0022, slot=G.FLUID, seg=8)
    if cracked:     # glass split: the lower half in place, the upper half knocked crooked, crack lines across both
        b.cyl((VX, y, Z0 + 0.007), (VX, y, Z0 + 0.031), VR, slot=G.GLASS, seg=8)
        b.cyl((VX + 0.0012, y - 0.001, Z0 + 0.034), (VX + 0.003, y + 0.0015, Z1 - 0.008), VR, slot=G.GLASS, seg=8)
        b.box((VX + VR * 0.75, y, Z0 + 0.030), (0.0012, 0.013, 0.0012), tone="white_panel", variant=G.V_SOLID, rot=("X", 28))
        b.box((VX + VR * 0.8, y - 0.003, Z0 + 0.041), (0.0012, 0.0012, 0.016), tone="white_panel", variant=G.V_SOLID, rot=("Y", 18))
        b.box((VX + VR * 0.7, y + 0.004, Z0 + 0.022), (0.0012, 0.009, 0.0012), tone="white_panel", variant=G.V_SOLID, rot=("X", -35))
        b.box((VX + 0.0005, y + 0.001, Z0 - 0.003), (0.004, 0.004, 0.005), slot=G.FLUID)     # a drop leaking out
    else:
        b.cyl((VX, y, Z0 + 0.007), (VX, y, Z1 - 0.007), VR, slot=G.GLASS, seg=8)
    b.cyl((VX, y, Z1), (0.018, y, 0.098), 0.0028, tone="rust", seg=6)

item = b.finish(ID, G.base_materials() + [G.fluid_material(FLUID_GREEN, 0.55, 0.55), G.glass_material((0.55, 0.75, 0.65), 0.16)])
G.add_weapon_sockets(item, grip=(0.0, -0.011, 0.0), muzzle=(0.0, 0.244, 0.070))
blend_path = os.path.join(OUT_DIR, ID + ".blend")
glb_path = os.path.join(OUT_DIR, ID + ".glb")
G.export_glb(item, glb_path)

# one Asset Browser entry per rarity: linked duplicates (shared mesh) with the rarity's materials on object slots
# (the fixed Fluid / Glass slots stay the mesh's)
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
    ob.location = (i * 0.35, 0, 0)
    png = os.path.join(previews, ob.name + ".png")
    G.render_preview(ob, png)
    G.mark_asset(ob, CATEGORY, ["dart gun", "injector", "corpsman", r], "%s (%s): %s" % (info["display_name"], rd["display_name"], rd["look"]), png)
item.location = (0, 0, 0)
G.bpy.ops.file.make_paths_relative()
G.save_blend(blend_path)
