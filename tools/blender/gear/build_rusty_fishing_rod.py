## Rusty Fishing Rod (gear id rusty_fishing_rod, category tools; Pip's Lucky Lure uses the same model in its Relic
## look): Pip's spare, a scrappy frontier rod. A duct-taped grip on a pipe-section butt with a hose-clamp collar, a
## patched reel housing bolted under the seat with a glowing radioactive-green coolant core (GEAR_Fluid: the same in
## every rarity) and a bent crank, three mismatched telescoped sections (dark pipe, rusted tube, bare steel) joined by
## taped ferrules, bent-wire line guides, a status LED (GEAR_Glow) and a lit tip. +Y = along the rod to the tip, +Z =
## the reel side up (the reel hangs under, at -Z); origin in the grip. Socket_Grip in the middle of the taped grip
## (held by the catalog's "melee" attach rule, like a baton), Socket_Tip at the tip, where the line leaves
## (scripts/fishing/fishing_spot.gd).
## Run: blender -b --factory-startup --python tools/blender/gear/build_rusty_fishing_rod.py
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "rusty_fishing_rod"

G.reset_scene()
G.write_asset_catalogs()
b = G.GearBuilder()
# butt cap, the pipe-section butt, a duct-taped grip (0.2 m), a hose-clamp collar
b.cyl((0, -0.2, 0), (0, -0.185, 0), 0.024, slot=G.TRIM, seg=10)
b.cyl((0, -0.185, 0), (0, -0.1, 0), 0.02, tone="rust", seg=10)
b.cyl((0, -0.1, 0), (0, 0.1, 0), 0.0175, tone="dark_metal", seg=10)
for i, y in enumerate((-0.095, -0.06, -0.022, 0.018, 0.055)):
    b.cyl((0, y, 0), (0, y + 0.028 + 0.004 * (i % 2), 0), 0.0192, tone="ash_grey" if i % 2 else "olive", seg=10)
b.cyl((0, 0.1, 0), (0, 0.118, 0), 0.0215, slot=G.TRIM, seg=10)
b.box((0, 0.109, 0.022), (0.008, 0.012, 0.01), slot=G.TRIM)                         # the clamp's screw
# the reel seat and the reel: a patched housing under the seat, the glowing core, side plates, a bent crank
b.cyl((0, 0.118, 0), (0, 0.22, 0), 0.0145, tone="ash_grey_dark", seg=10)
b.box((0, 0.17, -0.022), (0.014, 0.034, 0.014), tone="dark_metal")                  # the foot
b.cyl((-0.032, 0.17, -0.06), (0.032, 0.17, -0.06), 0.045, tone="dark_metal", seg=14)
b.cyl((-0.034, 0.17, -0.06), (0.034, 0.17, -0.06), 0.03, slot=G.FLUID, seg=14)
for x in (-0.036, 0.036):
    b.cyl((x, 0.17, -0.06), (x + (0.004 if x > 0 else -0.004), 0.17, -0.06), 0.047, slot=G.TRIM, seg=14)
b.box((-0.038, 0.19, -0.04), (0.003, 0.018, 0.016), tone="rust")                    # a patch plate
b.box((0.044, 0.17, -0.06), (0.01, 0.007, 0.006), slot=G.TRIM)
b.box((0.051, 0.17, -0.082), (0.004, 0.006, 0.026), tone="rust")                    # the crank arm (bent)
b.cyl((0.051, 0.17, -0.105), (0.072, 0.17, -0.105), 0.006, tone="wood_dark", seg=6)
b.box((0, 0.215, 0.016), (0.005, 0.012, 0.003), slot=G.GLOW)                        # the status LED
# three mismatched sections, each a little thinner: taped ferrules, bent-wire guides on the reel side
L = [0.22, 0.72, 1.18, 1.56]
R = [0.012, 0.0088, 0.0062, 0.0036]
TONES = ["dark_metal", "rust", "floor_metal"]
for i in range(3):
    b.cyl((0, L[i], 0), (0, L[i + 1], 0), R[i], tone=TONES[i], seg=8, r1=R[i + 1] * 1.08)
    b.cyl((0, L[i + 1] - 0.03, 0), (0, L[i + 1] + 0.006, 0), R[i + 1] * 1.75, tone="olive" if i != 1 else "ash_grey", seg=8)
    for k in (0.35, 0.75):
        y = L[i] + (L[i + 1] - L[i]) * k
        r = R[i] + (R[i + 1] - R[i]) * k
        b.box((0, y, -r - 0.011), (0.0035, 0.0035, 0.022), slot=G.TRIM)          # the guide's leg
        b.cyl((-0.007, y, -r - 0.024), (0.007, y, -r - 0.024), 0.0055, slot=G.TRIM, seg=6)
b.cyl((0, 1.56, 0), (0, 1.585, 0), 0.005, slot=G.GLOW, seg=6)                      # a lit tip

item = b.finish(ID, G.base_materials() + [G.fluid_material((0.45, 1.0, 0.3), 2.6, 0.45)])
G.add_melee_sockets(item, grip=(0.0, 0.0, 0.0), tip=(0.0, 1.585, 0.0))
G.publish(item, ID, "tools", ["fishing", "rod", "angling", "tool"])
