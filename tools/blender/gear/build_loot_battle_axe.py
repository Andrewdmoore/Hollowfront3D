## Scrap Battle Axe (gear id loot_battle_axe, category weapons): the model every generated "Battle Axe" drop is held as
## (data/gear_catalog.json weapon_rules.types."Battle Axe".gear_id). A one-handed haft axe: wrapped grip and butt cap,
## a dark wooden haft, a collared head with a broad bit (trimmed edge on +Z), a back spike and a glowing rune cell.
## +Y = up the haft to the head, +Z = the cutting edge; origin in the grip. Socket_Grip in the middle of the grip,
## Socket_Tip at the middle of the bit's edge. Held by the catalog's "melee" attach rule.
## Run: blender -b --factory-startup --python tools/blender/gear/build_loot_battle_axe.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "loot_battle_axe"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
b.cyl((0, -0.09, 0), (0, -0.075, 0), 0.02, slot=G.TRIM, seg=8)                          # butt cap
b.cyl((0, -0.075, 0), (0, 0.62, 0), 0.0155, tone="wood_dark", seg=8, r1=0.014)            # haft
for i in range(5):
    y = -0.06 + i * 0.026
    b.cyl((0, y, 0), (0, y + 0.011, 0), 0.017, tone="olive", seg=8)                       # grip wraps
for y in (0.53, 0.64):
    b.cyl((0, y, 0), (0, y + 0.014, 0), 0.019, slot=G.TRIM, seg=8)                       # head collars
b.box((0, 0.59, 0.03), (0.016, 0.07, 0.05), tone="dark_metal")                           # cheek
b.box((0, 0.59, 0.085), (0.011, 0.14, 0.07), tone="floor_metal")                         # bit
b.box((0, 0.59, 0.123), (0.008, 0.16, 0.01), slot=G.TRIM)                                # cutting edge
b.box((0, 0.59, -0.04), (0.012, 0.03, 0.05), tone="dark_metal", rot=("X", 0))             # back spike
b.box((0, 0.59, -0.066), (0.008, 0.012, 0.012), slot=G.TRIM)
b.box((0, 0.59, 0.07), (0.013, 0.03, 0.022), slot=G.GLOW)                                # rune cell

item = b.finish(ID, G.base_materials())
G.add_melee_sockets(item, grip=(0.0, 0.0, 0.0), tip=(0.0, 0.59, 0.128))
G.publish(item, ID, "weapons", ["axe", "melee", "loot"])
