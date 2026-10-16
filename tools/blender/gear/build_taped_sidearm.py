## Taped Sidearm (gear id taped_sidearm, category weapons): the ragged line's pistol (levels 1-10, data/gear_catalog.json
## "ragged"), dropped for the Pulse Pistol type. A pipe-barrel zip gun on a cracked grip: tape round the grip and the
## barrel, mismatched bolts, a scrap side plate, no lights. +Y = barrel direction, +Z = up. Socket_Grip in the middle
## of the handle (the Scrap Pistol's grip, so the shared hand offset fits), Socket_Muzzle at the pipe's mouth.
## Slots: GEAR_Body (dark / rusty metal, tape on the atlas), GEAR_Trim (a clamp band and the trigger: the rarity's
## colour, a little of it), no GEAR_Glow parts.
## Run: blender -b --factory-startup --python tools/blender/gear/build_taped_sidearm.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "taped_sidearm"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
RAKE = ("X", -14)
# cracked grip with tape wraps, a rust plate where the magazine was
b.box((0, -0.010, 0.004), (0.030, 0.044, 0.090), tone="dark_metal", rot=RAKE)
for z in (-0.026, -0.006, 0.014):
    b.box((0, -0.010 - z * 0.25, z), (0.034, 0.048, 0.010), tone="ash_grey", rot=RAKE)
b.box((0, -0.022, -0.044), (0.031, 0.046, 0.010), tone="rust", rot=RAKE)
# boxy receiver from a junction box, a scrap side plate
b.box((0, 0.040, 0.070), (0.034, 0.120, 0.044), tone="floor_metal")
b.box((0.0185, 0.034, 0.070), (0.004, 0.070, 0.032), tone="rust", rot=("X", 4))
# pipe barrel, taped twice, a clamp band
b.cyl((0, 0.095, 0.080), (0, 0.205, 0.080), 0.010, tone="dark_metal", seg=8)
for y in (0.12, 0.165):
    b.cyl((0, y, 0.080), (0, y + 0.016, 0.080), 0.0118, tone="ash_grey", seg=8)
b.cyl((0, 0.098, 0.080), (0, 0.108, 0.080), 0.0135, slot=G.TRIM, seg=8)
# mismatched bolts: two hex heads, a round one, a wing nut
for x, y, z, r in ((0.018, 0.010, 0.082, 0.004), (0.018, 0.064, 0.058, 0.0035), (-0.018, 0.020, 0.080, 0.003),
                   (-0.018, 0.064, 0.060, 0.0042)):
    b.cyl((x, y, z), (x + (0.004 if x > 0 else -0.004), y, z), r, tone="floor_metal" if r < 0.004 else "rust", seg=6)
b.box((0, 0.064, 0.094), (0.016, 0.004, 0.006), tone="rust")
# hammer, sight nub, trigger guard (bent wire), trigger
b.box((0, -0.030, 0.094), (0.012, 0.014, 0.016), tone="dark_metal")
b.box((0, 0.190, 0.093), (0.004, 0.006, 0.006), tone="dark_metal")
b.box((0, 0.030, 0.026), (0.006, 0.052, 0.005), tone="dark_metal")
b.box((0, 0.020, 0.036), (0.006, 0.006, 0.020), slot=G.TRIM, rot=("X", -10))

item = b.finish(ID, G.base_materials())
G.add_weapon_sockets(item, grip=(0.0, -0.011, 0.0), muzzle=(0.0, 0.206, 0.080))
G.publish(item, ID, "weapons", ["pistol", "ragged", "loot"])
