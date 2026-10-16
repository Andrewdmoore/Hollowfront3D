## Rebar Cosh (gear id rebar_cosh, category weapons): the ragged line's club (levels 1-10, data/gear_catalog.json
## "ragged"), dropped for the melee types. A length of pipe with a taped grip and a head of welded rebar stubs, nuts and
## bolts; no lights. +Y = along the shaft to the head, +Z = the leading side; origin in the grip. Socket_Grip in the
## middle of the taped grip, Socket_Tip at the head. Held by the catalog's "melee" attach rule.
## Slots: GEAR_Body (rusty / dark metal, tape), GEAR_Trim (a pipe clamp and the pommel ring: the rarity's colour), no
## GEAR_Glow parts.
## Run: blender -b --factory-startup --python tools/blender/gear/build_rebar_cosh.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "rebar_cosh"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
# pommel ring, taped grip (0.15 m), pipe shaft
b.cyl((0, -0.088, 0), (0, -0.074, 0), 0.02, slot=G.TRIM, seg=8)
b.cyl((0, -0.074, 0), (0, 0.48, 0), 0.0145, tone="rust", seg=8)
for i in range(5):
    y = -0.068 + i * 0.029
    b.cyl((0, y, 0), (0, y + 0.024, 0), 0.0172, tone="ash_grey", seg=8)
b.cyl((0, 0.15, 0), (0, 0.166, 0), 0.019, slot=G.TRIM, seg=8)                       # pipe clamp
b.cyl((0, 0.26, 0), (0, 0.274, 0), 0.0165, tone="ash_grey", seg=8)                   # a tape fix
# the head: welded rebar stubs, nuts and a bolt, a dented end cap
for ang, y in ((0, 0.42), (90, 0.44), (180, 0.43), (270, 0.45), (45, 0.47), (225, 0.46)):
    import math
    a = math.radians(ang)
    d = (math.cos(a) * 0.024, 0, math.sin(a) * 0.024)
    b.cyl((d[0] * 0.4, y - 0.035, d[2] * 0.4), (d[0], y + 0.035, d[2]), 0.0055, tone="dark_metal", seg=6)
for y, r in ((0.40, 0.022), (0.455, 0.024)):
    b.cyl((0, y, 0), (0, y + 0.013, 0), r, tone="floor_metal", seg=6)                  # welded nuts
b.cyl((0.02, 0.43, 0.0), (0.042, 0.43, 0.0), 0.0045, tone="rust", seg=6)             # a bolt through
b.cyl((0, 0.48, 0), (0, 0.5, 0), 0.0175, tone="dark_metal", seg=8)                   # end cap

item = b.finish(ID, G.base_materials())
G.add_melee_sockets(item, grip=(0.0, 0.001, 0.0), tip=(0.0, 0.5, 0.0))
G.publish(item, ID, "weapons", ["club", "melee", "ragged", "loot"])
