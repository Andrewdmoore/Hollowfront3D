## Patchwork Injector (gear id patchwork_injector, category weapons): the ragged line's dart gun (levels 1-10,
## data/gear_catalog.json "ragged"), dropped for the Scrap Injector type. A taped-up syringe gun: the Scrap Pistol's
## grip, a pipe receiver, a long needle, one taped vial of dim green fluid on top, a hose, mismatched bolts; no lights.
## +Y = barrel direction, +Z = up. Socket_Grip in the middle of the handle (the shared weapon offset), Socket_Muzzle at
## the needle tip.
## Slots: GEAR_Body, GEAR_Trim (vial cap and a band), no GEAR_Glow parts; the fixed GEAR_Fluid (dim green) and
## GEAR_Glass (the vial).
## Run: blender -b --factory-startup --python tools/blender/gear/build_patchwork_injector.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "patchwork_injector"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
RAKE = ("X", -14)
b.box((0, -0.010, 0.004), (0.031, 0.045, 0.090), tone="dark_metal", rot=RAKE)
for z in (-0.02, 0.012):
    b.box((0, -0.010 - z * 0.25, z), (0.035, 0.049, 0.011), tone="ash_grey", rot=RAKE)
# pipe receiver, a scrap shroud, the needle
b.cyl((0, -0.02, 0.07), (0, 0.13, 0.07), 0.017, tone="floor_metal", seg=8)
b.box((0, 0.06, 0.07), (0.04, 0.05, 0.028), tone="rust")
b.cyl((0, 0.13, 0.07), (0, 0.16, 0.07), 0.009, tone="dark_metal", seg=8)
b.cyl((0, 0.16, 0.07), (0, 0.245, 0.07), 0.0022, tone="ash_grey", seg=6)
b.cyl((0, 0.10, 0.07), (0, 0.112, 0.07), 0.0195, slot=G.TRIM, seg=8)
# one vial on top, taped down, a hose into the receiver
b.cyl((0, 0.0, 0.101), (0, 0.088, 0.101), 0.0085, slot=G.FLUID, seg=8)
b.cyl((0, -0.002, 0.101), (0, 0.09, 0.101), 0.0105, slot=G.GLASS, seg=8)
b.cyl((0, 0.09, 0.101), (0, 0.098, 0.101), 0.011, slot=G.TRIM, seg=8)
for y in (0.018, 0.07):
    b.box((0, y, 0.098), (0.026, 0.012, 0.026), tone="ash_grey")
b.cyl((0, 0.098, 0.101), (0, 0.118, 0.086), 0.003, tone="dark_metal", seg=6)
# mismatched bolts, trigger
for x, y, z, r in ((0.02, 0.05, 0.07, 0.004), (-0.02, 0.07, 0.072, 0.0032), (0.02, 0.075, 0.064, 0.003)):
    b.cyl((x, y, z), (x + (0.004 if x > 0 else -0.004), y, z), r, tone="rust" if r > 0.0035 else "floor_metal", seg=6)
b.box((0, 0.030, 0.026), (0.006, 0.05, 0.005), tone="dark_metal")
b.box((0, 0.020, 0.036), (0.006, 0.006, 0.020), slot=G.TRIM, rot=("X", -10))

item = b.finish(ID, G.base_materials() + [G.fluid_material((0.2, 0.75, 0.25), 0.35, 0.5), G.glass_material((0.5, 0.6, 0.55), 0.22)])
G.add_weapon_sockets(item, grip=(0.0, -0.011, 0.0), muzzle=(0.0, 0.245, 0.07))
G.publish(item, ID, "weapons", ["injector", "corpsman", "ragged", "loot"])
