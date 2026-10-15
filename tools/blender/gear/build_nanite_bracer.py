## Nanite Bracer: the Corpsman's permanent wrist-mounted nanite emitter (a class prop, not an item), the visual source
## of every Corpsman spell. A band of scrap plates round the left forearm with trim rings at both ends, an emitter
## housing on the back of the forearm ending in a nozzle with a glowing nanite lens and three prongs, two nanite
## canisters (glass + green fluid) along the housing, a status light strip and a feed cable.
## +Y = along the forearm towards the hand, +Z = the back of the forearm, origin = the forearm's axis at the band's
## middle (Socket_Wrist, aligned to LeftLowerArm by data/classes.json corpsman cast_emitter); Socket_Emitter = the
## lens, where spells leave. Slots: GEAR_Body / GEAR_Trim / GEAR_Glow (Standard-Issue look in game) and the fixed
## GEAR_Fluid (lens + canisters), whose emission the game raises while a cast is in progress.
## Run: blender -b --factory-startup --python tools/blender/gear/build_nanite_bracer.py
## Writes assets/props/class/nanite_bracer.blend and nanite_bracer.glb.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G

ID = "nanite_bracer"
OUT_DIR = os.path.join(G.REPO, "assets", "props", "class")
FLUID_GREEN = (0.12, 1.0, 0.18)
R = 0.050          # band radius (outside of the spacesuit forearm)
L = 0.100          # band length
N = 10             # band plates

G.reset_scene()
os.makedirs(OUT_DIR, exist_ok=True)

b = G.GearBuilder()
w = 2 * R * math.tan(math.pi / N) * 1.04
for i in range(N):
    a = 360.0 * i / N
    x, z = R * math.sin(math.radians(a)), R * math.cos(math.radians(a))
    b.box((x, 0, z), (w, L, 0.008), tone="dark_metal" if i % 2 else "floor_metal", rot=("Y", a))
    for y in (-L / 2 + 0.006, L / 2 - 0.006):
        b.box(((R + 0.004) * math.sin(math.radians(a)), y, (R + 0.004) * math.cos(math.radians(a))), (w, 0.010, 0.006), slot=G.TRIM, rot=("Y", a))
# emitter housing on the back of the forearm, nozzle, lens, prongs
HZ = R + 0.020
b.box((0, 0.004, HZ), (0.046, 0.088, 0.026), tone="ash_grey_dark")
b.box((0, -0.030, HZ + 0.015), (0.030, 0.020, 0.008), tone="rust")
b.cyl((0, 0.048, HZ), (0, 0.070, HZ), 0.015, tone="dark_metal", seg=8)
b.cyl((0, 0.070, HZ), (0, 0.075, HZ), 0.017, slot=G.TRIM, seg=8)
b.cyl((0, 0.074, HZ), (0, 0.078, HZ), 0.012, slot=G.FLUID, seg=8)
for a in (90, 210, 330):
    px, pz = 0.019 * math.cos(math.radians(a)), HZ + 0.019 * math.sin(math.radians(a))
    b.box((px, 0.082, pz), (0.004, 0.016, 0.004), slot=G.TRIM)
# nanite canisters along the housing's sides
for x in (-0.031, 0.031):
    b.cyl((x, -0.036, HZ - 0.004), (x, -0.030, HZ - 0.004), 0.0105, slot=G.TRIM, seg=8)
    b.cyl((x, 0.030, HZ - 0.004), (x, 0.036, HZ - 0.004), 0.0105, slot=G.TRIM, seg=8)
    b.cyl((x, -0.030, HZ - 0.004), (x, 0.030, HZ - 0.004), 0.0068, slot=G.FLUID, seg=8)
    b.cyl((x, -0.030, HZ - 0.004), (x, 0.030, HZ - 0.004), 0.0092, slot=G.GLASS, seg=8)
# status lights, feed cable from the housing into the band's side
for y in (-0.012, 0.0, 0.012):
    b.box((0, y, HZ + 0.0135), (0.012, 0.005, 0.003), slot=G.GLOW)
b.cyl((0.024, -0.040, HZ - 0.006), (0.050, -0.044, R * 0.55), 0.004, tone="olive", seg=6)

item = b.finish(ID, G.base_materials() + [G.fluid_material(FLUID_GREEN, 0.6, 0.55), G.glass_material((0.55, 0.75, 0.65), 0.16)])
G.add_socket(item, "Socket_Wrist", (0.0, 0.0, 0.0))
G.add_socket(item, "Socket_Emitter", (0.0, 0.079, HZ))
G.export_glb(item, os.path.join(OUT_DIR, ID + ".glb"))
G.bpy.ops.file.make_paths_relative()
G.save_blend(os.path.join(OUT_DIR, ID + ".blend"))
