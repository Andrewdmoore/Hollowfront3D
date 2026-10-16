## Salvaged Blade (gear id loot_blade, category weapons): the model every generated "Blade" drop is held as (data/
## gear_catalog.json weapon_rules.types.Blade.gear_id). A machete-like scrap blade: wrapped grip, pommel, a crossguard,
## a flat blade with a trimmed cutting edge on +Z, a clipped point and a glowing plasma channel down both flats.
## +Y = along the blade to the point, +Z = the cutting edge; origin in the grip. Socket_Grip in the middle of the
## handle, Socket_Tip at the point. Held by the catalog's "melee" attach rule.
## Run: blender -b --factory-startup --python tools/blender/gear/build_loot_blade.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "loot_blade"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
b.cyl((0, -0.08, 0), (0, -0.066, 0), 0.019, slot=G.TRIM, seg=8)                       # pommel
b.cyl((0, -0.066, 0), (0, 0.068, 0), 0.015, tone="wood_dark", seg=8)                     # handle
for i in range(5):
    y = -0.055 + i * 0.025
    b.cyl((0, y, 0), (0, y + 0.01, 0), 0.0165, tone="olive", seg=8)                     # wraps
b.box((0, 0.076, 0.004), (0.022, 0.016, 0.085), tone="dark_metal")                       # crossguard
b.box((0, 0.076, 0.004), (0.026, 0.006, 0.06), slot=G.TRIM)
b.box((0, 0.33, 0.006), (0.006, 0.5, 0.05), tone="floor_metal")                          # blade
b.box((0, 0.33, 0.033), (0.0045, 0.5, 0.008), slot=G.TRIM)                               # cutting edge
b.box((0, 0.605, 0.0), (0.0055, 0.07, 0.036), tone="floor_metal", rot=("X", 28))         # clipped point
b.box((0, 0.6, 0.016), (0.004, 0.06, 0.012), slot=G.TRIM, rot=("X", 28))
for x in (-0.0034, 0.0034):
    b.box((x, 0.3, 0.0), (0.0015, 0.36, 0.008), slot=G.GLOW)                             # plasma channel

item = b.finish(ID, G.base_materials())
G.add_melee_sockets(item, grip=(0.0, 0.0, 0.0), tip=(0.0, 0.632, 0.004))
G.publish(item, ID, "weapons", ["blade", "melee", "loot"])
