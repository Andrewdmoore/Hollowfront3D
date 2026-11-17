## Professions' props (data/professions.json), built like the quest items (build_quest_items.py: the gear library's
## primitives on the shared palette atlas, each prop's glow the fixed GEAR_Fluid slot in its own colour):
##   nodes      the resource nodes in the world (scripts/professions/resource_node.gd): scrap_heap, ferrite_vein,
##              hauler_wreck, sporeleaf_patch, dune_thistle, ashblossom, glowcap -- and the deployable turret
##              (scripts/professions/scrap_turret.gd)
##   items      every material and product, for its 64x64 icon (tools/build_profession_icons.gd): materials,
##              food (on a tin plate), tonics / stims (vials), kits and gadgets, recipe datapads
## Axes (Blender): +Z up, the origin on the ground under the middle; fronts face -Y (Godot +Z).
## Run: blender -b --factory-startup --python tools/blender/gear/build_profession_props.py [-- <id> ...]
## Writes assets/props/professions/<id>.glb (+ <id>.blend, the source).
import math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G
import build_quest_items as Q
from mathutils import Vector

OUT_DIR = os.path.join(G.REPO, "assets", "props", "professions")
D = math.radians


def rock(b, x, y, r, h, tone="rock", seg=6, tilt=0.0):
    b.cyl((x, y, -0.02), (x + tilt, y, h), r, tone=tone, seg=seg, r1=r * 0.45)


# ---------------------------------------------------------------- nodes
def scrap_heap(b):
    rng = random.Random(11)
    b.cyl((0, 0, 0), (0, 0, 0.18), 0.75, tone="packed_dirt", seg=9, r1=0.5)            # the mound
    for k in range(9):                                                              # plates, pipes, a wheel
        a = rng.uniform(0, 360)
        r = rng.uniform(0.1, 0.55)
        x, y = math.cos(D(a)) * r, math.sin(D(a)) * r
        if k % 3 == 0:
            b.box((x, y, 0.22 + rng.uniform(0, 0.15)), (rng.uniform(0.25, 0.5), rng.uniform(0.18, 0.3), 0.03),
                  tone=rng.choice(["rust", "dark_metal", "ash_grey_dark"]), rot=("Y", rng.uniform(-35, 35)))
        elif k % 3 == 1:
            b.cyl((x, y, 0.2), (x + rng.uniform(-0.4, 0.4), y + rng.uniform(-0.3, 0.3), 0.32 + rng.uniform(0, 0.25)), 0.035,
                  tone=rng.choice(["rust", "floor_metal"]), seg=7)
        else:
            b.box((x, y, 0.3), (0.16, 0.16, 0.16), tone=rng.choice(["olive", "hazard", "rust"]), rot=("Z", rng.uniform(0, 90)))
    b.cyl((0.3, -0.2, 0.32), (0.3, -0.12, 0.32), 0.17, tone="dark_metal", seg=12)       # a wheel hub
    b.cyl((0.3, -0.21, 0.32), (0.3, -0.2, 0.32), 0.07, slot=G.TRIM, seg=10)
    b.box((-0.25, -0.15, 0.36), (0.12, 0.004, 0.06), slot=G.FLUID)                      # a still-lit indicator


def ferrite_vein(b):
    for (x, y, r, h) in ((0, 0, 0.45, 0.85), (0.45, 0.2, 0.3, 0.55), (-0.4, 0.15, 0.32, 0.6), (0.1, 0.4, 0.28, 0.5)):
        rock(b, x, y, r, h)
    for k in range(8):                                                              # dark ore seams with glinting crystals
        a = D(k * 45 + 10)
        x, y = math.cos(a) * 0.38, math.sin(a) * 0.38
        b.box((x, y, 0.35 + 0.08 * (k % 3)), (0.2, 0.05, 0.08), tone="dark_metal", rot=("Z", k * 45 + 10))
        b.cyl((x * 1.08, y * 1.08, 0.36 + 0.08 * (k % 3)), (x * 1.18, y * 1.18, 0.5 + 0.08 * (k % 3)), 0.035, slot=G.FLUID, seg=5, r1=0.005)


def hauler_wreck(b):
    b.box((0, 0, 0.35), (2.2, 1.1, 0.7), tone="rust", rot=("Y", 8))                     # the hull section, half sunk
    b.box((0.2, 0, 0.75), (1.6, 0.9, 0.2), tone="ash_grey_dark", rot=("Y", 8))
    for x in (-0.8, -0.3, 0.2, 0.7):                                                # ribs
        b.box((x, 0, 0.4), (0.06, 1.16, 0.8), tone="dark_metal", rot=("Y", 8))
    b.box((-0.4, -0.56, 0.45), (0.8, 0.02, 0.18), tone="hazard", variant=G.V_SOLID, rot=("Y", 8))
    b.cyl((1.0, 0.2, 0.6), (1.5, 0.3, 0.9), 0.18, tone="dark_metal", seg=10)             # a thruster nozzle
    b.cyl((1.5, 0.3, 0.9), (1.55, 0.31, 0.93), 0.12, slot=G.FLUID, seg=10)
    b.box((-1.2, 0.3, 0.12), (0.5, 0.4, 0.04), tone="ash_grey", rot=("Z", 30))            # torn-off plating on the sand
    b.box((-0.9, -0.7, 0.08), (0.4, 0.3, 0.04), tone="rust", rot=("Z", -20))


def sporeleaf_patch(b):
    for (x, y, s) in ((0, 0, 1.0), (0.45, 0.2, 0.75), (-0.35, 0.3, 0.7), (0.1, -0.4, 0.65)):
        _scaled(b, Q.sporeleaf, x, y, s)


def _scaled(b, fn, x, y, s):
    """Runs builder `fn` into `b`, scaled by s and moved to (x, y): wraps box / cyl / _add."""
    class Proxy:
        def box(self, center, size, **kw):
            b.box((center[0] * s + x, center[1] * s + y, center[2] * s), tuple(c * s for c in size), **kw)

        def cyl(self, a, c, r, **kw):
            if "r1" in kw and kw["r1"] is not None:
                kw["r1"] = kw["r1"] * s
            b.cyl((a[0] * s + x, a[1] * s + y, a[2] * s), (c[0] * s + x, c[1] * s + y, c[2] * s), r * s, **kw)

        def _add(self, verts, faces, slot, tone, variant):
            b._add([Vector((v[0] * s + x, v[1] * s + y, v[2] * s)) for v in verts], faces, slot, tone, variant)
    fn(Proxy())


def dune_thistle(b):
    b.cyl((0, 0, 0), (0, 0, 0.08), 0.22, tone="sand_ash", seg=8, r1=0.12)
    for k in range(7):                                                              # spiny stalks
        a = D(k * 51)
        top = (math.cos(a) * 0.22, math.sin(a) * 0.22, 0.45 + 0.12 * (k % 3))
        b.cyl((0, 0, 0.05), top, 0.02, tone="olive", variant=G.V_DARK, seg=5)
        for t in (0.35, 0.65):
            p = Vector(top) * t
            b.box((p.x, p.y, p.z), (0.09, 0.012, 0.012), tone="sand_light", rot=("Z", k * 51 + 90))
        b.cyl((top[0], top[1], top[2] - 0.03), (top[0], top[1], top[2] + 0.06), 0.06, tone="sand_light", variant=G.V_LIGHT, seg=8, r1=0.02)
        b.cyl((top[0], top[1], top[2] + 0.04), (top[0], top[1], top[2] + 0.08), 0.045, slot=G.FLUID, seg=8, r1=0.01)


def ashblossom(b):
    for (x, y, s) in ((0, 0, 1.4), (0.3, 0.15, 1.1), (-0.25, 0.25, 1.0), (0.05, -0.3, 1.2)):
        _scaled(b, Q.ashbloom, x, y, s)


def glowcap(b):
    rock(b, -0.2, 0.15, 0.3, 0.25, tone="rock")
    for (x, y, h, r) in ((0, 0, 0.45, 0.2), (0.25, -0.1, 0.3, 0.14), (-0.15, -0.2, 0.25, 0.11), (0.1, 0.22, 0.2, 0.09)):
        b.cyl((x, y, 0), (x, y, h), r * 0.25, tone="sand_light", variant=G.V_LIGHT, seg=7)
        b.cyl((x, y, h - 0.02), (x, y, h + r * 0.55), r, slot=G.FLUID, seg=10, r1=r * 0.25)     # the glowing cap
        b.cyl((x, y, h - 0.03), (x, y, h), r * 0.95, tone="olive", variant=G.V_DARK, seg=10)


def deployable_turret(b):
    for k in range(3):                                                              # tripod
        a = D(k * 120 + 30)
        b.cyl((0, 0, 0.3), (math.cos(a) * 0.35, math.sin(a) * 0.35, 0.0), 0.025, tone="dark_metal", seg=6)
    b.cyl((0, 0, 0.28), (0, 0, 0.4), 0.12, tone="hazard", variant=G.V_SOLID, seg=10)
    b.box((0, 0, 0.5), (0.26, 0.3, 0.18), tone="rust")
    b.cyl((0, -0.15, 0.52), (0, -0.55, 0.52), 0.035, tone="dark_metal", seg=8)          # the barrel (fronts face -Y)
    b.cyl((0, -0.55, 0.52), (0, -0.58, 0.52), 0.045, slot=G.TRIM, seg=8)
    b.box((0, -0.152, 0.58), (0.08, 0.004, 0.03), slot=G.FLUID)


# ---------------------------------------------------------------- items (icon sources)
def ingot(b, tone, n=3, glow=False):
    for k in range(n):
        b.box((-0.06 + 0.06 * (k % 2), -0.03 + 0.04 * k, 0.025 + 0.045 * (k // 2)), (0.16, 0.06, 0.045), tone=tone, rot=("Z", 15 * k))
    if glow:
        b.box((0, 0, 0.11), (0.05, 0.05, 0.01), slot=G.FLUID)


def scrap_metal(b):
    b.box((0, 0, 0.02), (0.22, 0.16, 0.025), tone="rust", rot=("Z", 15))
    b.box((0.03, 0.02, 0.05), (0.16, 0.1, 0.02), tone="ash_grey_dark", rot=("Z", -20))
    b.cyl((-0.06, -0.04, 0.07), (0.08, 0.05, 0.08), 0.012, tone="dark_metal", seg=6)
    b.box((0.05, -0.04, 0.07), (0.03, 0.03, 0.01), slot=G.TRIM)


def copper_wire(b):
    for k in range(5):
        b.cyl((0, 0, 0.012 + 0.018 * k), (0, 0, 0.026 + 0.018 * k), 0.08 - 0.004 * k, tone="amber", variant=G.V_LIGHT, seg=14)
    b.cyl((0, 0, 0), (0, 0, 0.12), 0.035, tone="dark_metal", seg=10)
    b.cyl((0.06, 0, 0.1), (0.15, 0.03, 0.03), 0.008, tone="amber", seg=5)


def ferrite_ore(b):
    for (x, y, r, h) in ((0, 0, 0.08, 0.1), (0.07, 0.04, 0.05, 0.07), (-0.06, 0.05, 0.05, 0.06)):
        rock(b, x, y, r, h, tone="dark_metal")
    b.box((0.0, -0.05, 0.08), (0.04, 0.01, 0.02), slot=G.FLUID)


def quartz_shard(b):
    for k, (x, y, h) in enumerate(((0, 0, 0.18), (0.04, 0.03, 0.12), (-0.04, 0.02, 0.1))):
        b.cyl((x, y, 0), (x + 0.01 * k, y, h), 0.035 - 0.006 * k, slot=G.FLUID, seg=6, r1=0.004)
    rock(b, 0, 0, 0.07, 0.03)


def alloy_plating(b):
    Q.hauler_plating(b)


def power_coupling(b):
    b.cyl((-0.1, 0, 0.05), (0.1, 0, 0.05), 0.045, tone="dark_metal", seg=12)
    for x in (-0.1, 0.1):
        b.cyl((x, 0, 0.05), (x + (0.025 if x > 0 else -0.025), 0, 0.05), 0.03, slot=G.TRIM, seg=10)
    b.cyl((-0.05, 0, 0.05), (0.05, 0, 0.05), 0.047, slot=G.FLUID, seg=12)


def servo_motor(b):
    Q.servo_motor(b)


def circuit_board(b):
    b.box((0, 0, 0.006), (0.2, 0.14, 0.012), tone="olive", variant=G.V_DARK)
    for k in range(4):
        b.box((-0.06 + 0.04 * k, 0.02, 0.016), (0.025, 0.03, 0.01), tone="dark_metal")
    b.box((0.05, -0.04, 0.016), (0.04, 0.03, 0.008), tone="amber")
    b.box((-0.05, -0.04, 0.014), (0.05, 0.004, 0.004), slot=G.FLUID)


def sporeleaf_frond(b):
    Q.leaf(b, (-0.1, 0, 0.01), (1, 0.2), 0.24, 0.12, 0.04, tone="olive", droop=0.02)
    b.box((0.0, 0.0, 0.035), (0.025, 0.025, 0.01), slot=G.FLUID)


def thistle_down(b):
    b.cyl((0, 0, 0), (0, 0, 0.06), 0.03, tone="olive", seg=6)
    for k in range(10):
        a = D(k * 36)
        b.cyl((0, 0, 0.07), (math.cos(a) * 0.08, math.sin(a) * 0.08, 0.1 + 0.03 * (k % 2)), 0.006, tone="sand_light", variant=G.V_LIGHT, seg=4)
    b.cyl((0, 0, 0.06), (0, 0, 0.1), 0.03, slot=G.FLUID, seg=8)


def ashblossom_petal(b):
    for k in range(3):
        a = D(k * 120)
        Q.leaf(b, (0, 0, 0.01), (math.cos(a), math.sin(a)), 0.12, 0.08, 0.03, tone="rust", variant=G.V_LIGHT)
    b.cyl((0, 0, 0.0), (0, 0, 0.03), 0.02, slot=G.FLUID, seg=8)


def glowcap_spores(b):
    b.cyl((0, 0, 0), (0, 0, 0.1), 0.05, tone="glass_dark", seg=12)
    b.cyl((0, 0, 0.01), (0, 0, 0.08), 0.046, slot=G.FLUID, seg=12)
    b.cyl((0, 0, 0.1), (0, 0, 0.12), 0.03, tone="wood", seg=8)


def skitter_leg(b):
    b.cyl((-0.12, 0, 0.03), (0.0, 0.02, 0.05), 0.025, tone="ash_grey_dark", seg=7)
    b.cyl((0.0, 0.02, 0.05), (0.12, -0.02, 0.02), 0.018, tone="ash_grey_dark", seg=7, r1=0.006)
    b.cyl((-0.13, 0, 0.03), (-0.1, 0, 0.03), 0.03, tone="rust", variant=G.V_LIGHT, seg=8)


def ashback_flank(b):
    b.cyl((-0.08, 0, 0.04), (0.08, 0, 0.05), 0.06, tone="rust", variant=G.V_LIGHT, seg=10, r1=0.045)
    b.cyl((-0.11, 0, 0.04), (-0.07, 0, 0.04), 0.02, tone="white_panel", seg=8)
    b.box((0.02, 0, 0.1), (0.08, 0.06, 0.012), tone="sand_light", variant=G.V_LIGHT)


def station_spice(b):
    b.cyl((0, 0, 0), (0, 0, 0.12), 0.045, tone="sign_paint", seg=12)
    b.cyl((0, 0, 0.12), (0, 0, 0.14), 0.046, tone="dark_metal", seg=12)
    b.box((0, -0.046, 0.06), (0.05, 0.004, 0.04), tone="white_panel", variant=G.V_SOLID)


def plate(b, food_tone, extra=None):
    b.cyl((0, 0, 0), (0, 0, 0.015), 0.12, tone="ash_grey", seg=16)
    b.cyl((0, 0, 0.012), (0, 0, 0.02), 0.1, tone="ash_grey_dark", seg=16)
    b.cyl((-0.04, 0, 0.02), (0.05, 0.01, 0.045), 0.04, tone=food_tone, variant=G.V_LIGHT, seg=8)
    if extra:
        extra(b)


def bowl(b, food_tone):
    b.cyl((0, 0, 0), (0, 0, 0.07), 0.09, tone="wood", seg=14, r1=0.06)
    b.cyl((0, 0, 0.05), (0, 0, 0.065), 0.082, tone=food_tone, variant=G.V_LIGHT, seg=14)


def vial(b, label_tone="white_panel", fat=False):
    r = 0.045 if fat else 0.032
    b.cyl((0, 0, 0), (0, 0, 0.02), r * 1.04, tone="glass_dark", seg=12)            # (the liquid is the body: it glows)
    b.cyl((0, 0, 0.02), (0, 0, 0.12), r, slot=G.FLUID, seg=12)
    b.cyl((0, 0, 0.12), (0, 0, 0.15), r * 1.02, tone="glass_dark", seg=12, r1=r * 0.55)
    b.cyl((0, 0, 0.15), (0, 0, 0.18), r * 0.5, tone="dark_metal", seg=8)
    b.box((0, -r - 0.001, 0.07), (r * 1.1, 0.003, 0.04), tone=label_tone, variant=G.V_SOLID)


def injector(b):
    b.cyl((0, 0, 0.02), (0, 0, 0.16), 0.022, tone="ash_grey", seg=10)
    b.cyl((0, 0, 0.04), (0, 0, 0.12), 0.02, slot=G.FLUID, seg=10)
    b.cyl((0, 0, 0.16), (0, 0, 0.2), 0.008, tone="dark_metal", seg=6)
    b.cyl((0, 0, 0.0), (0, 0, 0.02), 0.03, tone="hazard", variant=G.V_SOLID, seg=10)


def kit(b, tone="olive"):
    b.box((0, 0, 0.05), (0.22, 0.14, 0.1), tone=tone)
    b.box((0, 0, 0.102), (0.23, 0.145, 0.012), tone="dark_metal")
    b.box((0, -0.072, 0.06), (0.06, 0.004, 0.03), slot=G.FLUID)
    for x in (-0.09, 0.09):
        b.box((x, 0, 0.05), (0.012, 0.15, 0.1), slot=G.TRIM)


def scanner(b):
    b.box((0, 0, 0.012), (0.12, 0.2, 0.024), tone="dark_metal")
    b.box((0, 0.03, 0.026), (0.09, 0.1, 0.004), slot=G.FLUID)
    b.cyl((0.04, -0.09, 0.02), (0.04, -0.09, 0.09), 0.006, tone="ash_grey", seg=6)
    b.box((0, -0.06, 0.026), (0.07, 0.03, 0.004), tone="amber", variant=G.V_SOLID)


def datapad(b, tone):
    b.box((0, 0, 0.008), (0.16, 0.22, 0.016), tone=tone)
    b.box((0, 0.01, 0.017), (0.13, 0.16, 0.003), slot=G.FLUID)
    b.box((0, -0.09, 0.017), (0.05, 0.015, 0.003), tone="dark_metal")


def feast(b):
    b.box((0, 0, 0.02), (0.3, 0.2, 0.04), tone="wood")
    for (x, y, t) in ((-0.08, -0.03, "rust"), (0.06, -0.02, "olive"), (0.0, 0.05, "sand_light")):
        b.cyl((x, y, 0.04), (x, y, 0.08), 0.05, tone=t, variant=G.V_LIGHT, seg=10, r1=0.03)


ITEMS = {
    # id: (builder, glow)
    "scrap_heap": (scrap_heap, (1.0, 0.55, 0.2)), "ferrite_vein": (ferrite_vein, (0.5, 0.75, 1.0)),
    "hauler_wreck": (hauler_wreck, (1.0, 0.5, 0.2)), "sporeleaf_patch": (sporeleaf_patch, (0.45, 1.0, 0.55)),
    "dune_thistle": (dune_thistle, (1.0, 0.95, 0.6)), "ashblossom": (ashblossom, (1.0, 0.55, 0.3)),
    "glowcap": (glowcap, (0.35, 1.0, 0.85)), "deployable_turret": (deployable_turret, (1.0, 0.35, 0.2)),
    "scrap_metal": (scrap_metal, (1.0, 0.6, 0.2)), "copper_wire": (copper_wire, (1.0, 0.6, 0.2)),
    "ferrite_ore": (ferrite_ore, (0.5, 0.75, 1.0)), "quartz_shard": (quartz_shard, (0.85, 0.95, 1.0)),
    "alloy_plating": (alloy_plating, (1.0, 0.6, 0.2)), "power_coupling": (power_coupling, (0.4, 0.85, 1.0)),
    "servo_motor": (servo_motor, (0.3, 0.95, 1.0)), "circuit_board": (circuit_board, (0.4, 1.0, 0.5)),
    "sporeleaf_frond": (sporeleaf_frond, (0.45, 1.0, 0.55)), "thistle_down": (thistle_down, (1.0, 0.95, 0.6)),
    "ashblossom_petal": (ashblossom_petal, (1.0, 0.55, 0.3)), "glowcap_spores": (glowcap_spores, (0.35, 1.0, 0.85)),
    "skitter_leg": (skitter_leg, (1.0, 0.5, 0.3)), "ashback_flank": (ashback_flank, (1.0, 0.5, 0.3)),
    "station_spice": (station_spice, (1.0, 0.4, 0.2)),
    "grilled_ashfish": (lambda b: plate(b, "cyan"), (1.0, 0.7, 0.3)), "skitter_kebab": (lambda b: plate(b, "ash_grey_dark", skitter_leg), (1.0, 0.6, 0.3)),
    "sporeleaf_stew": (lambda b: bowl(b, "olive"), (0.45, 1.0, 0.55)), "ashback_roast": (lambda b: plate(b, "rust"), (1.0, 0.55, 0.3)),
    "thistle_tea": (lambda b: vial(b, "sand_light", fat=True), (1.0, 0.9, 0.55)), "glowcap_skillet": (lambda b: bowl(b, "coolant"), (0.35, 1.0, 0.85)),
    "reaches_feast": (feast, (1.0, 0.75, 0.4)),
    "sporeleaf_tonic": (lambda b: vial(b), (0.45, 1.0, 0.55)), "thistle_draught": (lambda b: vial(b, "sand_light"), (0.4, 0.8, 1.0)),
    "ashblossom_salve": (lambda b: vial(b, "rust", fat=True), (1.0, 0.45, 0.35)), "focus_stim": (injector, (1.0, 0.9, 0.3)),
    "glowcap_elixir": (lambda b: vial(b, "cyan", fat=True), (0.35, 1.0, 0.85)), "berserker_stim": (injector, (1.0, 0.3, 0.2)),
    "reaches_panacea": (lambda b: vial(b, "amber", fat=True), (1.0, 0.85, 0.45)),
    "scrap_plating_kit": (lambda b: kit(b, "rust"), (1.0, 0.6, 0.2)), "field_repair_patch": (lambda b: kit(b, "white_panel"), (0.4, 1.0, 0.5)),
    "survey_scanner": (scanner, (0.35, 0.9, 1.0)), "calibration_kit": (lambda b: kit(b, "dark_metal"), (1.0, 0.8, 0.3)),
    "ferrite_plating_kit": (lambda b: kit(b, "ash_grey_dark"), (0.5, 0.75, 1.0)),
    "recipe_glowcap_skillet": (lambda b: datapad(b, "wood"), (1.0, 0.8, 0.4)), "recipe_reaches_feast": (lambda b: datapad(b, "wood"), (1.0, 0.8, 0.4)),
    "formula_berserker_stim": (lambda b: datapad(b, "white_panel"), (0.45, 1.0, 0.6)), "formula_reaches_panacea": (lambda b: datapad(b, "white_panel"), (0.45, 1.0, 0.6)),
    "schematic_deployable_turret": (lambda b: datapad(b, "olive"), (0.35, 0.85, 1.0)), "schematic_guard_chestplate": (lambda b: datapad(b, "olive"), (0.35, 0.85, 1.0)),
}


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    n = 0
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
        n += 1
    print("[profession_props] built %d" % n)


if __name__ == "__main__":
    main()
