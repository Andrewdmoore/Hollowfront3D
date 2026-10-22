## NPC props: things the station's people hold or set down that aren't items (no catalog entry, never loot), built
## with the gear library's primitives on the shared palette atlas (GEAR_Body tones, GEAR_Trim; glows are the fixed
## GEAR_Fluid slot, one colour per prop, since GEAR_Glow is dead in the Standard-Issue look the game gives props):
##   security_rifle      Ashfall Security's carbine: stock, receiver, magazine, shroud, a sight with an amber dot,
##                       a light under the barrel
##   pip_rod             Pip's telescoping rod: a grip, a reel with a glowing coolant-cyan core, four nested sections
##                       with guide rings (the line and the lure hang from Socket_Tip in game: scripts/npc/npc_props.gd)
##   kassius_instrument  Kassius' strange instrument: an asymmetric scrap body round a resonator plate, a long neck with
##                       seven strings and a short drone neck of three, a pickup coil that glows violet, an antenna on
##                       the headstock and the cable to his amp
##   kassius_amp         the little amp it's wired into: a cabinet with a speaker grille, knobs, a glowing valve window
##                       and a whip antenna (set on the floor beside him)
## Axes (Blender): +Y = forward (the barrel, the rod, the instrument's neck), +Z = up; the GLB turns them into Godot's
## -Z forward / +Y up. Sockets (empties exported as nodes) are the hold points scripts/npc/npc_pose_modifier.gd puts
## the hands on: Socket_Grip (the right hand), Socket_Fore (the left hand), Socket_Muzzle / Socket_Tip, Socket_Neck /
## Socket_Strum (the instrument: fretting and strumming hands), Socket_Body (the instrument's back, against the chest).
## Run: blender -b --factory-startup --python tools/blender/gear/build_npc_props.py
## Writes assets/props/npc/<id>.glb (+ <id>.blend, the source).
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

OUT_DIR = os.path.join(G.REPO, "assets", "props", "npc")
os.makedirs(OUT_DIR, exist_ok=True)


def save(item, pid, sockets):
    for name, loc in sockets.items():
        G.add_socket(item, name, loc)
    G.export_glb(item, os.path.join(OUT_DIR, pid + ".glb"))
    G.bpy.ops.file.make_paths_relative()
    G.save_blend(os.path.join(OUT_DIR, pid + ".blend"))


# ---------------------------------------------------------------- the security carbine
G.reset_scene()
b = G.GearBuilder()
b.box((0, -0.25, 0.01), (0.04, 0.16, 0.07), tone="dark_metal")                      # stock
b.box((0, -0.33, 0.0), (0.042, 0.02, 0.11), tone="ash_grey_dark")                    # butt pad
b.box((0, -0.17, 0.035), (0.03, 0.05, 0.022), tone="dark_metal")                     # stock arm
b.box((0, 0.0, 0.05), (0.05, 0.32, 0.075), tone="ash_grey_dark")                     # receiver
b.box((0, 0.03, 0.093), (0.03, 0.26, 0.012), tone="dark_metal")                      # top rail
b.box((0, -0.005, -0.02), (0.032, 0.05, 0.09), tone="dark_metal", rot=("X", -12))     # pistol grip
b.box((0, 0.075, -0.035), (0.034, 0.06, 0.12), tone="dark_metal", rot=("X", 8))       # magazine
b.box((0, 0.06, 0.0), (0.008, 0.06, 0.006), slot=G.TRIM)                              # trigger guard
b.box((0, 0.26, 0.045), (0.056, 0.2, 0.06), tone="floor_metal")                      # shroud
for y in (0.19, 0.23, 0.27, 0.31):
    b.box((0.029, y, 0.05), (0.004, 0.018, 0.03), tone="dark_metal")                  # vents
b.box((0, 0.24, -0.006), (0.03, 0.09, 0.04), tone="dark_metal")                      # fore grip
b.cyl((0, 0.36, 0.05), (0, 0.48, 0.05), 0.011, tone="dark_metal", seg=8)              # barrel
b.cyl((0, 0.47, 0.05), (0, 0.51, 0.05), 0.017, tone="ash_grey_dark", seg=8)            # muzzle brake
b.box((0, 0.02, 0.118), (0.026, 0.08, 0.04), tone="dark_metal")                      # sight
b.cyl((0, 0.062, 0.12), (0, 0.064, 0.12), 0.009, slot=G.FLUID, seg=8)                  # the amber dot
b.box((0, -0.02, 0.0505), (0.052, 0.04, 0.012), slot=G.TRIM)                          # a band of trim
b.cyl((0, 0.36, 0.008), (0, 0.4, 0.008), 0.014, tone="dark_metal", seg=8)              # the light
b.cyl((0, 0.4, 0.008), (0, 0.402, 0.008), 0.011, slot=G.FLUID, seg=8)
rifle = b.finish("security_rifle", G.base_materials() + [G.fluid_material((1.0, 0.6, 0.18), 2.0, 0.5)])
save(rifle, "security_rifle", {"Socket_Grip": (0, 0.0, -0.01), "Socket_Fore": (0, 0.24, -0.006), "Socket_Muzzle": (0, 0.515, 0.05),
                               "Socket_Butt": (0, -0.33, 0.0)})

# ---------------------------------------------------------------- Pip's telescoping rod
G.reset_scene()
b = G.GearBuilder()
b.cyl((0, -0.3, 0), (0, 0.04, 0), 0.017, tone="olive", seg=10)                        # the grip (wrapped)
for y in (-0.27, -0.2, -0.13, -0.06):
    b.cyl((0, y, 0), (0, y + 0.012, 0), 0.0185, tone="dark_metal", seg=10)
b.cyl((0, -0.31, 0), (0, -0.3, 0), 0.02, slot=G.TRIM, seg=10)                          # butt cap
b.cyl((0, 0.04, 0), (0, 0.12, 0), 0.014, tone="ash_grey_dark", seg=10)                 # reel seat
# the reel: a housing under the seat, a glowing core, a crank
b.cyl((-0.03, 0.08, -0.045), (0.03, 0.08, -0.045), 0.042, tone="dark_metal", seg=14)
b.cyl((-0.032, 0.08, -0.045), (0.032, 0.08, -0.045), 0.026, slot=G.FLUID, seg=14)
b.box((0, 0.08, -0.012), (0.012, 0.03, 0.03), tone="dark_metal")
b.box((0.045, 0.08, -0.045), (0.012, 0.008, 0.05), slot=G.TRIM)
b.cyl((0.045, 0.08, -0.07), (0.065, 0.08, -0.07), 0.007, tone="rust", seg=6)
# four telescoped sections, each a little thinner, a ferrule ring at every joint, guide rings
L = [0.12, 0.62, 1.1, 1.52, 1.9]
R = [0.012, 0.0095, 0.0075, 0.0055, 0.0035]
for i in range(4):
    b.cyl((0, L[i], 0), (0, L[i + 1], 0), R[i], tone="floor_metal" if i % 2 else "dark_metal", seg=8, r1=R[i + 1] * 1.05)
    b.cyl((0, L[i + 1] - 0.015, 0), (0, L[i + 1] + 0.005, 0), R[i + 1] * 1.6, slot=G.TRIM, seg=8)
    b.box((0, (L[i] + L[i + 1]) / 2, -R[i] - 0.012), (0.004, 0.004, 0.024), slot=G.TRIM)
b.cyl((0, 1.9, 0), (0, 1.93, 0), 0.006, slot=G.FLUID, seg=6)                          # a lit tip
rod = b.finish("pip_rod", G.base_materials() + [G.fluid_material((0.3, 0.95, 1.0), 2.5, 0.5)])
save(rod, "pip_rod", {"Socket_Grip": (0, -0.08, 0), "Socket_Fore": (0, 0.2, 0), "Socket_Tip": (0, 1.93, 0)})

# ---------------------------------------------------------------- Kassius' instrument
# the body lies in the XY plane, its face (the strings) towards +Z, the neck along +Y; Socket_Body on its
# back (-Z), against his chest
G.reset_scene()
b = G.GearBuilder()
b.box((-0.02, 0.0, 0.0), (0.3, 0.34, 0.06), tone="wood_dark", rot=("Z", 8))           # the main body
b.box((0.12, -0.08, 0.0), (0.12, 0.2, 0.055), tone="rust", rot=("Z", -20))            # a scrap wing
b.box((-0.15, 0.1, 0.0), (0.08, 0.14, 0.05), tone="dark_metal", rot=("Z", 30))        # the horn
b.cyl((0.0, -0.02, 0.03), (0.0, -0.02, 0.036), 0.1, tone="floor_metal", seg=16)       # the resonator plate
b.cyl((0.0, -0.02, 0.036), (0.0, -0.02, 0.04), 0.04, tone="dark_metal", seg=12)
b.box((0, 0.11, 0.036), (0.07, 0.03, 0.012), slot=G.FLUID)                            # the pickup coil
b.box((0, -0.13, 0.036), (0.08, 0.02, 0.014), slot=G.TRIM)                            # the bridge
b.box((0, 0.42, 0.012), (0.055, 0.56, 0.03), tone="wood", variant=G.V_WORN)          # the neck
b.box((0, 0.73, 0.012), (0.08, 0.1, 0.025), tone="dark_metal", rot=("X", -12))        # the headstock
for i in range(4):
    for sx in (-1, 1):
        b.cyl((sx * 0.04, 0.7 + 0.022 * i, 0.012), (sx * 0.055, 0.7 + 0.022 * i, 0.012), 0.004, slot=G.TRIM, seg=5)  # pegs
for i in range(7):
    x = -0.024 + 0.008 * i
    b.cyl((x, -0.13, 0.043), (x, 0.69, 0.028), 0.0009, slot=G.TRIM, seg=3)             # strings
# the drone neck: short, along the body's left edge, three strings
b.box((-0.13, 0.2, 0.012), (0.03, 0.26, 0.025), tone="wood_dark", rot=("Z", 6))
for i in range(3):
    x = -0.14 + 0.008 * i
    b.cyl((x, 0.0, 0.04), (x - 0.03, 0.32, 0.028), 0.0009, slot=G.TRIM, seg=3)
b.cyl((0, 0.77, 0.02), (0.02, 0.95, 0.03), 0.003, tone="floor_metal", seg=5)           # the antenna
b.cyl((0.02, 0.95, 0.03), (0.021, 0.96, 0.03), 0.007, slot=G.FLUID, seg=6)
for x, y in ((0.1, -0.12), (0.13, -0.06), (0.07, -0.17)):
    b.cyl((x, y, 0.03), (x, y, 0.045), 0.011, tone="dark_metal", seg=8)                # knobs
# the cable: out of the jack at the bottom edge, hanging in a loop
b.cyl((0.0, -0.17, 0.0), (0.0, -0.2, 0.0), 0.008, tone="floor_metal", seg=6)
pts = [(0.0, -0.2, 0.0), (0.03, -0.28, -0.05), (0.05, -0.32, -0.2), (0.04, -0.3, -0.45), (0.0, -0.25, -0.7)]
for p0, p1 in zip(pts, pts[1:]):
    b.cyl(p0, p1, 0.005, tone="dark_metal", seg=5)
inst = b.finish("kassius_instrument", G.base_materials() + [G.fluid_material((0.7, 0.35, 1.0), 2.2, 0.5)])
save(inst, "kassius_instrument", {"Socket_Body": (0, 0.0, -0.03), "Socket_Neck": (0, 0.5, 0.012), "Socket_Strum": (0, -0.03, 0.05)})

# ---------------------------------------------------------------- Kassius' amp
G.reset_scene()
b = G.GearBuilder()
b.box((0, 0, 0.19), (0.42, 0.26, 0.38), tone="wood_dark")                             # the cabinet
b.box((0, -0.131, 0.16), (0.36, 0.004, 0.26), tone="glass_dark")                      # the grille cloth
for r in (0.11, 0.08, 0.05):
    b.cyl((0, -0.13, 0.16), (0, -0.136, 0.16), r, slot=G.TRIM, seg=16, r1=r - 0.004)  # speaker rings
b.box((0, -0.04, 0.39), (0.4, 0.18, 0.02), tone="dark_metal")                        # the top plate
for i in range(4):
    b.cyl((-0.15 + 0.07 * i, -0.135, 0.33), (-0.15 + 0.07 * i, -0.15, 0.33), 0.013, tone="dark_metal", seg=8)  # knobs
b.box((0.13, -0.132, 0.33), (0.08, 0.006, 0.04), slot=G.FLUID)                        # the valve window
b.box((0, 0.0, 0.41), (0.16, 0.03, 0.025), tone="rust")                              # the handle
for sx in (-1, 1):
    b.box((sx * 0.08, 0.0, 0.4), (0.02, 0.03, 0.03), tone="dark_metal")
b.cyl((0.17, 0.08, 0.4), (0.19, 0.1, 0.95), 0.003, tone="floor_metal", seg=5)          # the whip antenna
b.cyl((0.19, 0.1, 0.95), (0.19, 0.1, 0.96), 0.007, slot=G.FLUID, seg=6)
for sx in (-1, 1):
    for sy in (-1, 1):
        b.box((sx * 0.19, sy * 0.11, 0.01), (0.04, 0.04, 0.02), tone="dark_metal")    # feet
amp = b.finish("kassius_amp", G.base_materials() + [G.fluid_material((1.0, 0.55, 0.2), 2.5, 0.5)])
save(amp, "kassius_amp", {"Socket_Jack": (-0.16, -0.135, 0.33)})
print("[npc_props] done ->", OUT_DIR)
