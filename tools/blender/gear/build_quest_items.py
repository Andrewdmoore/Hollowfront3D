## Quest items as real objects (data/quest_items.json): every item a quest has you gather, loot, read or carry, built
## with the gear library's primitives on the shared palette atlas (GEAR_Body tones, GEAR_Trim; each item's glow is the
## fixed GEAR_Fluid slot in its own colour -- GEAR_Glow is dead in the Standard-Issue look the game gives props).
## The world model is what you see where it lies (scripts/quests/gatherable.gd, on a corpse, on a desk) and what the
## 64x64 icon is rendered from (tools/build_quest_item_icons.gd).
## Axes (Blender): +Z up, the origin on the ground under the item's middle (it sits on the floor as placed).
## Run: blender -b --factory-startup --python tools/blender/gear/build_quest_items.py [-- <id> ...]
## Writes assets/props/quest_items/<id>.glb (+ <id>.blend, the source).
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G
from mathutils import Vector

OUT_DIR = os.path.join(G.REPO, "assets", "props", "quest_items")
D = math.radians


def leaf(b, base, direction, length, width, lift, tone="olive", slot=G.BODY, variant=G.V_SOLID, droop=0.0):
    """A broad leaf from `base` out along `direction` (xy), rising by `lift`, curling down by `droop` at the tip:
    a double-sided fan of quads (a mid-rib fold)."""
    bx, by, bz = base
    d = Vector((direction[0], direction[1], 0)).normalized()
    s = Vector((-d.y, d.x, 0))
    pts = []
    for k, t in enumerate((0.0, 0.35, 0.7, 1.0)):
        w = width * (0.25, 1.0, 0.8, 0.0)[k]
        c = Vector((bx, by, bz)) + d * length * t + Vector((0, 0, lift * math.sin(t * math.pi * 0.6) - droop * t * t))
        pts.append((c + s * w * 0.5 + Vector((0, 0, -w * 0.12)), c + Vector((0, 0, w * 0.08)), c - s * w * 0.5 + Vector((0, 0, -w * 0.12))))
    v = []
    for row in pts:
        v.extend(row)
    n = len(v)
    v += [p - Vector((0, 0, 0.002)) for p in v]          # the back side: its own vertices, just under the front
    f = []
    for r in range(3):
        a = r * 3
        f.append((a, a + 3, a + 4, a + 1))
        f.append((a + 1, a + 4, a + 5, a + 2))
        f.append((n + a + 1, n + a + 4, n + a + 3, n + a))
        f.append((n + a + 2, n + a + 5, n + a + 4, n + a + 1))
    b._add(v, f, slot, tone, variant)


def crate(b, cx, cy, sx, sy, sz, tone="olive", z=0.0, straps=True):
    b.box((cx, cy, z + sz / 2), (sx, sy, sz), tone=tone)
    for x in (cx - sx / 2 + 0.03, cx + sx / 2 - 0.03):
        b.box((x, cy, z + sz / 2), (0.03, sy + 0.012, sz + 0.012), slot=G.TRIM)
    if straps:
        b.box((cx, cy, z + sz * 0.55), (sx + 0.012, sy + 0.012, 0.03), tone="dark_metal")
    b.box((cx, cy - sy / 2 - 0.004, z + sz * 0.62), (sx * 0.4, 0.008, sz * 0.18), tone="hazard", variant=G.V_SOLID)


def canister(b, x, y, h, r, tone="rust", z=0.0, cap="dark_metal", lie=False):
    if lie:
        b.cyl((x - h / 2, y, z + r), (x + h / 2, y, z + r), r, tone=tone, seg=12)
        b.cyl((x + h / 2, y, z + r), (x + h / 2 + 0.03, y, z + r), r * 0.55, tone=cap, seg=10)
    else:
        b.cyl((x, y, z), (x, y, z + h), r, tone=tone, seg=12)
        b.cyl((x, y, z + h), (x, y, z + h + 0.03), r * 0.55, tone=cap, seg=10)
        b.cyl((x, y, z + h * 0.3), (x, y, z + h * 0.36), r * 1.04, slot=G.TRIM, seg=12)


def book(b, x, y, z, sx, sy, sz, tone="wood_dark", pages="white_panel", rot=0.0):
    b.box((x, y, z + sz / 2), (sx, sy, sz), tone=tone, rot=("Z", rot) if rot else None)
    b.box((x + 0.006, y, z + sz / 2), (sx - 0.01, sy - 0.012, sz - 0.008), tone=pages, variant=G.V_LIGHT, rot=("Z", rot) if rot else None)
    b.box((x - sx / 2 + 0.004, y, z + sz / 2), (0.012, sy + 0.004, sz + 0.004), tone=tone, rot=("Z", rot) if rot else None)


def core(b, z=0.0, scale=1.0, stamp=False):
    s = scale
    b.box((0, 0, z + 0.06 * s), (0.14 * s, 0.1 * s, 0.12 * s), tone="dark_metal")
    b.box((0, 0, z + 0.06 * s), (0.11 * s, 0.104 * s, 0.07 * s), slot=G.FLUID)
    b.box((0.04 * s, 0.0, z + 0.122 * s), (0.05 * s, 0.06 * s, 0.006 * s), tone="ash_grey_dark")          # a crack plate
    for x in (-0.072, 0.072):
        b.box((x * s, 0, z + 0.06 * s), (0.012 * s, 0.11 * s, 0.13 * s), slot=G.TRIM)
    for k in range(4):
        b.box(((-0.045 + k * 0.03) * s, -0.056 * s, z + 0.01 * s), (0.012 * s, 0.012 * s, 0.02 * s), tone="amber")
    if stamp:
        b.box((0, -0.0525 * s, z + 0.095 * s), (0.05 * s, 0.004, 0.02 * s), tone="amber", variant=G.V_SOLID)
        b.box((0, -0.0535 * s, z + 0.095 * s), (0.02 * s, 0.004, 0.03 * s), tone="ash_grey", variant=G.V_SOLID)


# ---------------------------------------------------------------- the items: id -> (builder, glow colour)
def sporeleaf(b):
    b.cyl((0, 0, 0), (0, 0, 0.06), 0.09, tone="packed_dirt", seg=8, r1=0.05)
    for k in range(7):
        a = D(k * 360 / 7 + 10)
        leaf(b, (0, 0, 0.05), (math.cos(a), math.sin(a)), 0.32 + 0.06 * (k % 3), 0.16, 0.12, tone="olive", droop=0.1)
        for t in (0.35, 0.6):                                        # spots
            p = Vector((math.cos(a), math.sin(a), 0)) * 0.32 * t
            b.box((p.x, p.y, 0.05 + 0.12 * math.sin(t * math.pi * 0.6) - 0.1 * t * t + 0.015), (0.03, 0.03, 0.01), slot=G.FLUID)
    for k in range(4):                                               # spore pods on stalks
        a = D(k * 90 + 45)
        top = (math.cos(a) * 0.06, math.sin(a) * 0.06, 0.2 + 0.04 * (k % 2))
        b.cyl((0, 0, 0.05), top, 0.008, tone="olive", seg=5)
        b.cyl((top[0], top[1], top[2] - 0.025), (top[0], top[1], top[2] + 0.025), 0.022, slot=G.FLUID, seg=8, r1=0.012)


def ashbloom(b):
    b.cyl((0, 0, 0), (0, 0, 0.04), 0.07, tone="sand_ash", seg=8, r1=0.04)
    for k in range(5):
        a = D(k * 72)
        leaf(b, (0, 0, 0.03), (math.cos(a), math.sin(a)), 0.18, 0.06, 0.05, tone="ash_grey_dark", droop=0.06)
    b.cyl((0, 0, 0.03), (0, 0, 0.32), 0.008, tone="olive", seg=5)
    for k in range(6):
        a = D(k * 60)
        leaf(b, (0, 0, 0.32), (math.cos(a), math.sin(a)), 0.09, 0.06, 0.05, tone="rust", variant=G.V_LIGHT, droop=0.0)
    b.cyl((0, 0, 0.31), (0, 0, 0.35), 0.022, slot=G.FLUID, seg=8)


def egg_fragment(b):
    for k, (x, y, r, h) in enumerate(((0, 0, 0.11, 0.09), (0.15, 0.05, 0.07, 0.06), (-0.12, 0.09, 0.06, 0.05))):
        b.cyl((x, y, 0), (x, y, h), r, tone="rock", seg=7, r1=r * 0.55)
        for j in range(2):                                         # glowing cracks over the shell
            a = D(40 * k + 90 * j)
            b.box((x + math.cos(a) * r * 0.25, y + math.sin(a) * r * 0.25, h + 0.002), (r * 0.9, 0.012, 0.006), slot=G.FLUID, rot=("Z", 40 * k + 90 * j))
            b.box((x + math.cos(a) * r * 0.8, y + math.sin(a) * r * 0.8, h * 0.5), (0.012, 0.012, h * 0.7), slot=G.FLUID)


def hangar_crate(b):
    crate(b, 0, 0, 0.6, 0.45, 0.42, tone="olive")


def supply_crate(b):
    crate(b, 0, 0, 0.5, 0.38, 0.36, tone="rust")
    b.box((0, 0, 0.37), (0.3, 0.2, 0.02), tone="sign_paint", variant=G.V_SOLID)        # Bex's stencil plate


def pump_filter(b):
    b.cyl((0, 0, 0), (0, 0, 0.3), 0.07, tone="ash_grey", seg=12)
    for z in (0.04, 0.1, 0.16, 0.22):
        b.cyl((0, 0, z), (0, 0, z + 0.025), 0.074, tone="ash_grey_dark", seg=12)
    b.cyl((0, 0, 0.3), (0, 0, 0.33), 0.05, slot=G.TRIM, seg=10)
    b.cyl((0, 0, 0.27), (0, 0, 0.3), 0.072, slot=G.FLUID, seg=12)


def dog_tags(b):
    for k in range(34):                                              # the chain, coiled loosely on the floor
        a = D(k * 16)
        r = 0.075 + 0.0018 * k
        b.box((math.cos(a) * r, math.sin(a) * r, 0.007), (0.024, 0.01, 0.01), tone="ash_grey", variant=G.V_LIGHT, rot=("Z", k * 16 + 90))
    for k, (x, y) in enumerate(((-0.01, -0.01), (0.04, 0.02))):      # the two tags
        b.box((x, y, 0.008 + 0.005 * k), (0.06, 0.1, 0.006), tone="white_panel", variant=G.V_LIGHT, rot=("Z", 15 + 20 * k))
        b.box((x, y, 0.0115 + 0.005 * k), (0.035, 0.006, 0.002), tone="dark_metal", rot=("Z", 15 + 20 * k))
    b.box((-0.01, -0.01, 0.012), (0.04, 0.05, 0.002), slot=G.FLUID, rot=("Z", 15))


def sedative_vial(b):
    b.box((0, 0, 0.03), (0.2, 0.12, 0.06), tone="white_panel")       # a med tray
    b.box((0, -0.061, 0.035), (0.05, 0.004, 0.03), tone="sign_paint", variant=G.V_SOLID)
    for k in range(3):
        x = -0.06 + 0.06 * k
        b.cyl((x, 0, 0.06), (x, 0, 0.15), 0.016, slot=G.FLUID, seg=8)
        b.cyl((x, 0, 0.15), (x, 0, 0.17), 0.017, tone="dark_metal", seg=8)


def ration_tin(b):
    for k, (x, y, z) in enumerate(((0, 0, 0), (0.12, 0.02, 0), (0.06, 0.0, 0.1))):
        b.cyl((x, y, z), (x, y, z + 0.1), 0.055, tone="olive" if k % 2 else "ash_grey", seg=12)
        b.cyl((x, y, z + 0.035), (x, y, z + 0.065), 0.056, tone="hazard", variant=G.V_SOLID, seg=12)
    b.cyl((0.18, -0.06, 0), (0.18, -0.06, 0.004), 0.05, slot=G.FLUID, seg=10)           # a torn foil lid


def music_chip(b):
    b.box((0, 0, 0.004), (0.07, 0.045, 0.008), tone="dark_metal")
    b.box((0.0, 0.0, 0.009), (0.05, 0.03, 0.002), slot=G.FLUID)
    for k in range(5):
        b.box((-0.025 + 0.0125 * k, -0.024, 0.004), (0.006, 0.006, 0.004), tone="amber")
    b.box((0.032, 0.0, 0.004), (0.012, 0.03, 0.006), tone="sign_paint", variant=G.V_SOLID)


def leak_sealant(b):
    b.cyl((-0.12, 0, 0.055), (0.12, 0, 0.06), 0.055, tone="hazard", seg=12, r1=0.048)   # a dented tube, lying down
    b.box((0.02, -0.05, 0.08), (0.06, 0.02, 0.03), tone="dark_metal", rot=("Y", 20))     # the dent's crease
    b.cyl((0.12, 0, 0.06), (0.17, 0, 0.06), 0.02, tone="dark_metal", seg=8, r1=0.008)    # nozzle
    b.cyl((0.17, 0, 0.06), (0.185, 0, 0.055), 0.008, slot=G.FLUID, seg=6)
    b.cyl((-0.13, 0, 0.055), (-0.12, 0, 0.055), 0.058, slot=G.TRIM, seg=12)


def foreman_logbook(b):
    book(b, 0, 0, 0, 0.18, 0.24, 0.04, tone="wood_dark")
    b.box((0, -0.06, 0.042), (0.12, 0.03, 0.002), tone="hazard", variant=G.V_SOLID)


def dead_beacon(b):
    b.box((0, 0, 0.04), (0.3, 0.3, 0.08), tone="concrete")
    b.cyl((0, 0, 0.08), (0, 0, 0.9), 0.04, tone="dark_metal", seg=8)
    for z in (0.3, 0.6):
        b.cyl((0, 0, z), (0, 0, z + 0.05), 0.045, tone="hazard", variant=G.V_SOLID, seg=8)
    b.box((0, 0.05, 0.25), (0.12, 0.05, 0.16), tone="ash_grey_dark")                    # the cell hatch
    b.cyl((0, 0, 0.9), (0, 0, 1.02), 0.065, tone="glass_dark", seg=10)                  # the lamp (lights when fixed)
    b.cyl((0, 0, 1.02), (0, 0, 1.04), 0.05, slot=G.TRIM, seg=10)


def pipe_valve(b):
    b.cyl((-0.14, 0, 0.06), (0.14, 0, 0.06), 0.045, tone="rust", seg=10)
    for x in (-0.14, 0.14):
        b.cyl((x, 0, 0.06), (x + (0.02 if x > 0 else -0.02), 0, 0.06), 0.065, slot=G.TRIM, seg=10)
    b.cyl((0, 0, 0.06), (0, 0, 0.17), 0.02, tone="dark_metal", seg=8)
    for k in range(6):                                               # the hand wheel
        a = D(k * 60)
        b.box((math.cos(a) * 0.06, math.sin(a) * 0.06, 0.18), (0.02, 0.02, 0.015), tone="sign_paint", variant=G.V_SOLID)
        b.box((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.18), (0.06, 0.008, 0.008), tone="dark_metal", rot=("Z", k * 60))


def crawler_black_box(b):
    b.box((0, 0, 0.09), (0.26, 0.18, 0.18), tone="hazard", variant=G.V_SOLID)
    for z in (0.03, 0.15):
        b.box((0, 0, z), (0.27, 0.19, 0.025), tone="dark_metal")
    b.box((0, -0.092, 0.1), (0.08, 0.004, 0.03), slot=G.FLUID)
    b.box((0, 0, 0.19), (0.12, 0.03, 0.02), tone="dark_metal")       # handle


def stashed_core(b):
    core(b, stamp=True)


def drone_memory_core(b):
    core(b, scale=1.4)


def cable_spool(b):
    b.cyl((0, -0.12, 0.17), (0, 0.12, 0.17), 0.17, tone="wood", seg=14)
    b.cyl((0, -0.1, 0.17), (0, 0.1, 0.17), 0.13, tone="dark_metal", seg=14)
    for y in (-0.06, -0.02, 0.02, 0.06):
        b.cyl((0, y, 0.17), (0, y + 0.035, 0.17), 0.135, tone="amber", seg=14)
    b.cyl((0, -0.13, 0.17), (0, 0.13, 0.17), 0.03, tone="ash_grey_dark", seg=8)
    b.cyl((0.12, 0.08, 0.05), (0.24, 0.1, 0.01), 0.012, tone="amber", seg=6)


def crew_toolbox(b):
    b.box((0, 0, 0.08), (0.36, 0.16, 0.16), tone="sign_paint")
    b.box((0, 0, 0.165), (0.37, 0.165, 0.02), tone="dark_metal")
    for x in (-0.08, 0.08):
        b.box((x, 0, 0.2), (0.02, 0.02, 0.06), tone="dark_metal")
    b.box((0, 0, 0.23), (0.18, 0.025, 0.02), tone="dark_metal")
    b.box((-0.1, -0.082, 0.09), (0.07, 0.004, 0.04), tone="white_panel", variant=G.V_SOLID)      # BENNY on tape
    b.box((0.12, -0.08, 0.12), (0.02, 0.004, 0.02), slot=G.FLUID)


def servo_motor(b):
    b.cyl((0, -0.1, 0.1), (0, 0.1, 0.1), 0.1, tone="dark_metal", seg=12)
    for y in (-0.06, -0.02, 0.02, 0.06):
        b.cyl((0, y, 0.1), (0, y + 0.015, 0.1), 0.108, slot=G.TRIM, seg=12)
    b.cyl((0, 0.1, 0.1), (0, 0.17, 0.1), 0.025, tone="ash_grey", seg=8)
    b.box((0, -0.02, 0.01), (0.22, 0.2, 0.02), tone="ash_grey_dark")
    b.box((0.08, -0.08, 0.2), (0.05, 0.04, 0.04), tone="dark_metal")
    b.box((0.08, -0.101, 0.2), (0.02, 0.003, 0.015), slot=G.FLUID)


def hauler_plating(b):
    b.box((0, 0, 0.02), (0.6, 0.4, 0.03), tone="rust", rot=("Y", 6))
    b.box((0.05, 0.03, 0.045), (0.5, 0.32, 0.02), tone="ash_grey_dark", rot=("Y", 6))
    for x in (-0.25, 0.25):
        for y in (-0.16, 0.16):
            b.cyl((x, y, 0.03), (x, y, 0.05), 0.012, slot=G.TRIM, seg=6)
    b.box((-0.1, -0.1, 0.06), (0.16, 0.05, 0.004), tone="hazard", variant=G.V_SOLID)


def array_fuse(b):
    b.box((0, 0, 0.35), (0.3, 0.12, 0.7), tone="ash_grey_dark")       # a fuse box on its post
    b.box((0, -0.061, 0.45), (0.22, 0.004, 0.3), tone="dark_metal")
    for k in range(3):
        b.cyl((-0.06 + 0.06 * k, -0.07, 0.38), (-0.06 + 0.06 * k, -0.07, 0.52), 0.016, tone="glass_dark", seg=8)
    b.box((0, -0.064, 0.62), (0.1, 0.004, 0.04), tone="hazard", variant=G.V_SOLID)
    b.box((0, -0.065, 0.3), (0.04, 0.004, 0.03), slot=G.FLUID)        # its status light (green when fixed)


def vex_ledger(b):
    book(b, 0, 0, 0, 0.2, 0.27, 0.035, tone="dark_metal", rot=12)
    b.box((0.02, -0.03, 0.037), (0.06, 0.2, 0.002), tone="amber", variant=G.V_SOLID, rot=("Z", 12))      # a bookmark ribbon


def kessler_data_case(b):
    b.box((0, 0, 0.07), (0.34, 0.24, 0.14), tone="ash_grey")
    b.box((0, 0, 0.142), (0.35, 0.245, 0.01), tone="amber", variant=G.V_SOLID)
    b.box((0, -0.122, 0.09), (0.08, 0.004, 0.04), tone="dark_metal")
    b.box((0, -0.124, 0.09), (0.03, 0.004, 0.015), slot=G.FLUID)
    b.box((0.1, -0.121, 0.05), (0.05, 0.003, 0.018), tone="amber", variant=G.V_SOLID)        # the chevron


def patient_record(b):
    b.box((0, 0, 0.004), (0.2, 0.28, 0.008), tone="wood")              # a clipboard
    b.box((0, 0.005, 0.009), (0.18, 0.24, 0.003), tone="white_panel", variant=G.V_LIGHT)
    b.box((0, 0.12, 0.012), (0.08, 0.03, 0.01), tone="dark_metal")
    b.box((-0.03, -0.04, 0.011), (0.1, 0.012, 0.001), tone="sign_paint", variant=G.V_SOLID)
    b.box((0.06, 0.06, 0.011), (0.03, 0.03, 0.001), slot=G.FLUID)


def charge_manifest(b):
    b.box((0, 0, 0.004), (0.22, 0.3, 0.008), tone="sand_light", variant=G.V_LIGHT, rot=("Z", -10))     # folded sheets
    b.box((0.01, 0.01, 0.01), (0.2, 0.28, 0.006), tone="white_panel", variant=G.V_LIGHT, rot=("Z", 5))
    b.box((0.04, -0.09, 0.014), (0.07, 0.03, 0.002), tone="sign_paint", variant=G.V_SOLID, rot=("Z", 5))
    b.box((-0.05, 0.08, 0.014), (0.03, 0.03, 0.001), slot=G.FLUID, rot=("Z", 5))


def power_cell(b):
    canister(b, -0.05, 0, 0.18, 0.04, tone="dark_metal", cap="ash_grey")
    canister(b, 0.06, 0.02, 0.18, 0.04, tone="rust", cap="ash_grey", lie=True)
    b.cyl((-0.05, 0, 0.07), (-0.05, 0, 0.12), 0.041, slot=G.FLUID, seg=12)
    b.cyl((0.03, 0.02, 0.04), (0.08, 0.02, 0.04), 0.041, slot=G.FLUID, seg=12)


def targeting_log(b):
    b.box((0, 0, 0.012), (0.12, 0.035, 0.024), tone="dark_metal")
    b.box((0.065, 0, 0.012), (0.02, 0.024, 0.014), tone="ash_grey")
    b.box((-0.01, 0, 0.025), (0.06, 0.02, 0.002), slot=G.FLUID)
    b.box((-0.05, 0, 0.012), (0.02, 0.037, 0.026), tone="sign_paint", variant=G.V_SOLID)


def kessler_token(b):
    b.cyl((0, 0, 0), (0, 0, 0.012), 0.045, tone="ash_grey", seg=16)
    b.cyl((0, 0, 0.012), (0, 0, 0.014), 0.04, tone="amber", variant=G.V_SOLID, seg=16)
    for side in (-1, 1):                                             # the chevron
        b.box((side * 0.012, 0.0, 0.016), (0.04, 0.01, 0.004), tone="dark_metal", rot=("Z", side * 40))
    b.cyl((0, 0, 0.0145), (0, 0, 0.0155), 0.006, slot=G.FLUID, seg=8)


def writhing_bait(b):
    for k in range(9):                                               # a glistening grub-worm, curled
        a = D(k * 38)
        r = 0.05 + 0.006 * k
        z = 0.025 + 0.01 * math.sin(k)
        b.cyl((math.cos(a) * r, math.sin(a) * r, z), (math.cos(a + D(38)) * (r + 0.006), math.sin(a + D(38)) * (r + 0.006), z),
              0.024 - 0.0015 * k, slot=G.FLUID if k % 2 else G.BODY, tone="rust", variant=G.V_LIGHT, seg=8)


def care_package(b):
    b.box((0, 0, 0.12), (0.32, 0.26, 0.24), tone="sand_light", variant=G.V_LIGHT)
    b.box((0, 0, 0.12), (0.33, 0.03, 0.245), tone="wood_dark")       # twine
    b.box((0, 0, 0.12), (0.03, 0.27, 0.245), tone="wood_dark")
    b.box((0.08, -0.131, 0.16), (0.1, 0.004, 0.06), tone="white_panel", variant=G.V_SOLID)
    b.box((0, 0, 0.247), (0.06, 0.06, 0.006), slot=G.FLUID)          # a little tag


def ashbloom_hooch(b):
    b.cyl((0, 0, 0), (0, 0, 0.18), 0.05, tone="glass_dark", seg=12)
    b.cyl((0, 0, 0.02), (0, 0, 0.14), 0.046, slot=G.FLUID, seg=12)   # the hooch, glowing faintly
    b.cyl((0, 0, 0.18), (0, 0, 0.25), 0.04, tone="glass_dark", seg=10, r1=0.016)
    b.cyl((0, 0, 0.25), (0, 0, 0.29), 0.016, tone="wood", seg=8)
    b.box((0, -0.05, 0.09), (0.06, 0.004, 0.05), tone="sand_light", variant=G.V_SOLID)


ITEMS = {
    "sporeleaf": (sporeleaf, (0.45, 1.0, 0.55)), "ashbloom": (ashbloom, (1.0, 0.55, 0.3)),
    "egg_fragment": (egg_fragment, (0.75, 0.4, 1.0)), "hangar_crate": (hangar_crate, (1.0, 0.7, 0.3)),
    "supply_crate": (supply_crate, (1.0, 0.7, 0.3)), "pump_filter": (pump_filter, (0.3, 0.95, 1.0)),
    "dog_tags": (dog_tags, (0.9, 0.95, 1.0)), "sedative_vial": (sedative_vial, (0.5, 0.75, 1.0)),
    "ration_tin": (ration_tin, (0.95, 0.85, 0.5)), "music_chip": (music_chip, (0.85, 0.4, 1.0)),
    "leak_sealant": (leak_sealant, (0.4, 1.0, 0.7)), "foreman_logbook": (foreman_logbook, (1.0, 0.75, 0.35)),
    "dead_beacon": (dead_beacon, (1.0, 0.6, 0.2)), "pipe_valve": (pipe_valve, (0.3, 0.95, 1.0)),
    "crawler_black_box": (crawler_black_box, (1.0, 0.35, 0.2)), "stashed_core": (stashed_core, (1.0, 0.65, 0.2)),
    "drone_memory_core": (drone_memory_core, (0.35, 0.85, 1.0)), "cable_spool": (cable_spool, (1.0, 0.6, 0.2)),
    "crew_toolbox": (crew_toolbox, (0.4, 1.0, 0.5)), "servo_motor": (servo_motor, (0.3, 0.95, 1.0)),
    "hauler_plating": (hauler_plating, (1.0, 0.6, 0.2)), "array_fuse": (array_fuse, (1.0, 0.3, 0.2)),
    "vex_ledger": (vex_ledger, (1.0, 0.7, 0.3)), "kessler_data_case": (kessler_data_case, (1.0, 0.65, 0.2)),
    "patient_record": (patient_record, (0.5, 1.0, 0.7)), "charge_manifest": (charge_manifest, (1.0, 0.4, 0.25)),
    "power_cell": (power_cell, (0.4, 0.85, 1.0)), "targeting_log": (targeting_log, (1.0, 0.3, 0.25)),
    "kessler_token": (kessler_token, (1.0, 0.65, 0.2)), "writhing_bait": (writhing_bait, (0.95, 0.35, 0.6)),
    "care_package": (care_package, (1.0, 0.85, 0.5)), "ashbloom_hooch": (ashbloom_hooch, (1.0, 0.6, 0.25)),
}

def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for pid, (build, glow) in ITEMS.items():
        if only and pid not in only:
            continue
        G.reset_scene()
        b = G.GearBuilder()
        build(b)
        item = b.finish(pid, G.base_materials() + [G.fluid_material(glow, 2.2, 0.45)])
        G.export_glb(item, os.path.join(OUT_DIR, pid + ".glb"))
        G.bpy.ops.file.make_paths_relative()
        G.save_blend(os.path.join(OUT_DIR, pid + ".blend"))
    print("[quest_items] built %d" % (len(only) if only else len(ITEMS)))


if __name__ == "__main__":         # (tools/blender/gear/build_profession_props.py imports the builders)
    main()
