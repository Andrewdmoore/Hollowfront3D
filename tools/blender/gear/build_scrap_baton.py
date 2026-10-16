## Scrap Baton (gear id scrap_baton, category weapons): the Soldier's starter, a sci-fi riot baton. Rubber-wrapped grip
## with a pommel cap and a collar, a metal shaft with trim bands and a status strip, an emitter head with coil rings
## and two shock prongs round a glowing plasma tip. +Y = along the shaft to the tip, +Z = the leading side; origin in
## the grip. Socket_Grip in the middle of the wrapped handle, Socket_Tip at the plasma tip (swing trails start there).
## Held by the catalog's "melee" attach rule (one calibrated offset for every one-handed melee weapon).
## Slots: GEAR_Body (dark metal, worn shaft, olive wraps), GEAR_Trim (pommel, collar, bands, coils, prongs),
## GEAR_Glow (plasma tip, status strip).
## Run: blender -b --factory-startup --python tools/blender/gear/build_scrap_baton.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "scrap_baton"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
# pommel cap, wrapped grip (0.15 m: a full fist), collar; 0.675 m in all (about 0.65 m in the hand)
b.cyl((0, -0.09, 0), (0, -0.074, 0), 0.023, slot=G.TRIM, seg=10)
b.cyl((0, -0.074, 0), (0, 0.076, 0), 0.017, tone="dark_metal", seg=10)
for i in range(6):
    y = -0.064 + i * 0.0235
    b.cyl((0, y, 0), (0, y + 0.013, 0), 0.0188, tone="olive", seg=10)
b.cyl((0, 0.076, 0), (0, 0.09, 0), 0.025, slot=G.TRIM, seg=10)
# shaft with trim bands and a glowing status strip on the leading side
b.cyl((0, 0.09, 0), (0, 0.505, 0), 0.014, tone="floor_metal", seg=8, r1=0.013)
for y in (0.21, 0.36):
    b.cyl((0, y, 0), (0, y + 0.011, 0), 0.0162, slot=G.TRIM, seg=8)
b.box((0, 0.165, 0.0132), (0.0065, 0.075, 0.0045), slot=G.GLOW)
# emitter head, coil rings, shock prongs, plasma tip
b.cyl((0, 0.505, 0), (0, 0.555, 0), 0.0195, tone="dark_metal", seg=10)
for y in (0.513, 0.528, 0.543):
    b.cyl((0, y, 0), (0, y + 0.007, 0), 0.0225, slot=G.TRIM, seg=10)
for x in (-0.0145, 0.0145):
    b.box((x, 0.556, 0), (0.0045, 0.05, 0.008), slot=G.TRIM)
b.cyl((0, 0.555, 0), (0, 0.585, 0), 0.013, slot=G.GLOW, seg=8, r1=0.0065)

item = b.finish(ID, G.base_materials())
G.add_melee_sockets(item, grip=(0.0, 0.001, 0.0), tip=(0.0, 0.585, 0.0))
G.publish(item, ID, "weapons", ["baton", "melee", "soldier"])
