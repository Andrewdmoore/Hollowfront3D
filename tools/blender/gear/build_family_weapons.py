## The gear families' weapons (tools/blender/gear/families.py): a rifle, a pistol, a melee weapon and an injector per
## family, one builder per weapon type and a style per family (palette tones, its accent glow -- the fixed GEAR_Fluid
## slot -- and its features), so a family's weapons read as a set and every family's as its own:
##   scrap      rusted pipe and wood, tape, mismatched parts            (the ragged line has the pistol, cosh, injector)
##   salvager   dark wood and worn steel, brass rivets, leather wraps, a dim green-amber glow
##   frontier_guard  boxy grey-blue service pieces, hazard stripes, rubber grips, a white-blue glow
##   cinder_rat charred black scrap, orange war paint, spikes and saw teeth, an ember glow
##   kessler_containment  sleek pale-grey shells, amber stripes, glowing amber lines
##   brood_chitin  dark ridged chitin, amber resin, curved spines, a green bioluminescent glow
## Also The Maw's Last Tooth (trinkets): a forearm-long fang on a cord. Conventions as every gear weapon (gear_lib.py):
## +Y = the barrel / blade, +Z up / the leading edge; guns' Socket_Grip on the raked handle, Socket_Muzzle at the barrel's
## end; melee Socket_Grip mid-handle, Socket_Tip at the striking end.
## Run: blender -b --factory-startup --python tools/blender/gear/build_family_weapons.py [-- <item id> ...]
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gear_lib as G
from families import FAMILIES, TRINKET

STYLES = {
    "scrap": {"body": "rust", "body2": "floor_metal", "dark": "dark_metal", "grip": "wood", "wrap": "olive", "accent": "ash_grey",
              "glow": (0.4, 0.9, 1.0), "tape": True},
    "salvager": {"body": "floor_metal", "body2": "wood_dark", "dark": "dark_metal", "grip": "wood_dark", "wrap": "rust", "accent": "amber",
                 "glow": (0.6, 0.9, 0.45), "rivets": True},
    "frontier_guard": {"body": "ash_grey_dark", "body2": "ash_grey", "dark": "dark_metal", "grip": "dark_metal", "wrap": "dark_metal",
                       "accent": "hazard", "glow": (0.55, 0.85, 1.0), "stripes": True},
    "cinder_rat": {"body": "dark_metal", "body2": "rust", "dark": "dark_metal", "grip": "rust", "wrap": "hazard", "accent": "hazard",
                   "glow": (1.0, 0.42, 0.1), "spikes": True, "stripes": True},
    "kessler_containment": {"body": "ash_grey", "body2": "white_panel", "dark": "ash_grey_dark", "grip": "ash_grey_dark", "wrap": "ash_grey_dark",
                            "accent": "amber", "glow": (1.0, 0.62, 0.2), "sleek": True},
    "brood_chitin": {"body": "glass_dark", "body2": "dark_metal", "dark": "glass_dark", "grip": "wood_dark", "wrap": "amber", "accent": "amber",
                     "glow": (0.45, 1.0, 0.6), "ribs": True, "spikes": True},
}
RAKE = ("X", -14)


def rifle(b, s):
    # stock, grip, receiver, barrel with a shroud, magazine, sight; the family's extras
    b.box((0, -0.2, 0.06), (0.03, 0.2, 0.07), tone=s["body2"])
    b.box((0, -0.29, 0.055), (0.034, 0.02, 0.09), tone=s["dark"])
    b.box((0, -0.01, 0.004), (0.03, 0.044, 0.09), tone=s["grip"], rot=RAKE)
    b.box((0, 0.12, 0.075), (0.04, 0.28, 0.06), tone=s["body"])
    b.cyl((0, 0.26, 0.085), (0, 0.6, 0.085), 0.011, tone=s["dark"], seg=10)
    b.cyl((0, 0.26, 0.085), (0, 0.44, 0.085), 0.02 if not s.get("sleek") else 0.024, tone=s["body"] if not s.get("ribs") else s["dark"], seg=10)
    b.box((0, 0.1, 0.01), (0.026, 0.05, 0.1), tone=s["dark"], rot=("X", 10))
    b.cyl((0, 0.06, 0.125), (0, 0.18, 0.125), 0.014, tone=s["dark"], seg=10)
    b.cyl((0, 0.18, 0.125), (0, 0.182, 0.125), 0.011, slot=G.FLUID, seg=10)
    for x in (-0.0205, 0.0205):
        b.box((x, 0.12, 0.08), (0.003, 0.2, 0.01), slot=G.TRIM)
    b.cyl((0, 0.59, 0.085), (0, 0.6, 0.085), 0.016, slot=G.TRIM, seg=10)
    b.cyl((0, 0.598, 0.085), (0, 0.602, 0.085), 0.007, slot=G.FLUID, seg=8)
    b.box((0.021, 0.03, 0.08), (0.004, 0.06, 0.02), slot=G.FLUID)
    _extras(b, s, 0.12, 0.28, 0.075, 0.03, 0.06, gun=True)
    return (0.0, -0.011, 0.0), (0.0, 0.602, 0.085)


def pistol(b, s):
    b.box((0, -0.010, 0.004), (0.03, 0.044, 0.09), tone=s["grip"], rot=RAKE)
    b.box((0, -0.022, -0.044), (0.033, 0.048, 0.01), tone=s["dark"], rot=RAKE)
    b.box((0, 0.045, 0.06), (0.032, 0.15, 0.032), tone=s["body"])
    b.box((0, 0.05, 0.092), (0.031, 0.17, 0.032), tone=s["body2"] if not s.get("sleek") else s["body"])
    b.cyl((0, 0.125, 0.082), (0, 0.18, 0.082), 0.009, tone=s["dark"])
    b.cyl((0, 0.172, 0.082), (0, 0.183, 0.082), 0.013, slot=G.TRIM)
    b.cyl((0, 0.182, 0.082), (0, 0.185, 0.082), 0.006, slot=G.FLUID)
    for x in (-0.0162, 0.0162):
        b.box((x, 0.06, 0.092), (0.003, 0.11, 0.008), slot=G.TRIM)
    b.box((0.017, 0.0, 0.07), (0.004, 0.05, 0.014), slot=G.FLUID)
    b.box((0, 0.03, 0.026), (0.008, 0.052, 0.006), tone=s["dark"])
    _extras(b, s, 0.05, 0.17, 0.076, 0.032, 0.064, gun=True)
    return (0.0, -0.011, 0.0), (0.0, 0.185, 0.082)


def melee(b, s, fam):
    # a wrapped handle, a guard, and the family's head: hook-blade, shock baton, cleaver, sleek blade, chitin cleaver
    b.cyl((0, -0.09, 0), (0, -0.074, 0), 0.023, slot=G.TRIM, seg=10)
    b.cyl((0, -0.074, 0), (0, 0.08, 0), 0.017, tone=s["grip"], seg=10)
    for i in range(5):
        y = -0.06 + i * 0.028
        b.cyl((0, y, 0), (0, y + 0.012, 0), 0.0188, tone=s["wrap"], seg=10)
    b.box((0, 0.088, 0), (0.024, 0.016, 0.06), tone=s["dark"])
    if fam == "frontier_guard":                  # shock baton: a round shaft, a glowing emitter head
        b.cyl((0, 0.096, 0), (0, 0.5, 0), 0.016, tone=s["body"], seg=10)
        for y in (0.2, 0.32, 0.44):
            b.cyl((0, y, 0), (0, y + 0.02, 0), 0.019, tone=s["accent"], seg=10)
        b.cyl((0, 0.5, 0), (0, 0.56, 0), 0.022, tone=s["dark"], seg=10)
        b.cyl((0, 0.56, 0), (0, 0.585, 0), 0.015, slot=G.FLUID, seg=10)
        return (0.0, 0.0, 0.0), (0.0, 0.585, 0.0)
    if fam == "scrap":
        b.cyl((0, 0.096, 0), (0, 0.5, 0), 0.014, tone=s["body"], seg=8)
        return (0.0, 0.0, 0.0), (0.0, 0.5, 0.0)
    length = {"salvager": 0.5, "cinder_rat": 0.46, "kessler_containment": 0.6, "brood_chitin": 0.52}[fam]
    width = {"salvager": 0.05, "cinder_rat": 0.11, "kessler_containment": 0.045, "brood_chitin": 0.09}[fam]
    tone = {"salvager": "floor_metal", "cinder_rat": "dark_metal", "kessler_containment": "white_panel", "brood_chitin": "glass_dark"}[fam]
    n = 6
    for i in range(n):                             # the blade in sections (tapering, curving towards the edge for cleavers)
        y0 = 0.096 + length * i / n
        y1 = 0.096 + length * (i + 1) / n
        w = width * (1.0 - 0.55 * (i / n) ** 2) if fam != "kessler_containment" else width * (1.0 - 0.6 * i / n)
        z = 0.012 + (0.02 * math.sin(i / n * math.pi) if fam == "brood_chitin" else 0.0)
        b.box((0, (y0 + y1) / 2, z + w / 2 - 0.012), (0.006, y1 - y0 + 0.002, w), tone=tone)
        b.box((0, (y0 + y1) / 2, z + w - 0.01), (0.007, y1 - y0 + 0.002, 0.006), slot=G.TRIM)     # the bright edge
        if fam == "cinder_rat" and i % 2 == 0:       # saw teeth on the back
            b.box((0, (y0 + y1) / 2, -0.016), (0.006, 0.012, 0.012), tone=s["accent"], rot=("X", 45))
        if fam == "brood_chitin":                    # ridges, resin
            b.box((0.0045, (y0 + y1) / 2, z + w * 0.3), (0.003, y1 - y0 - 0.01, 0.01), tone=s["accent"])
    if fam == "salvager":                            # the hook
        b.box((0, 0.096 + length - 0.02, 0.06), (0.007, 0.03, 0.04), tone=tone, rot=("X", 35))
        for y in (0.15, 0.3):
            b.cyl((-0.005, y, 0.02), (0.005, y, 0.02), 0.006, tone="amber", seg=6)
    if fam == "kessler_containment":
        b.box((0.004, 0.096 + length * 0.45, 0.02), (0.003, length * 0.8, 0.004), slot=G.FLUID)
    if fam == "cinder_rat":
        b.box((0.004, 0.2, 0.05), (0.003, 0.18, 0.02), tone="hazard")
    return (0.0, 0.0, 0.0), (0.0, 0.096 + length, 0.02)


def injector(b, s):
    b.box((0, -0.01, 0.004), (0.03, 0.044, 0.09), tone=s["grip"], rot=RAKE)
    b.cyl((0, -0.02, 0.07), (0, 0.16, 0.07), 0.024, tone=s["body"], seg=12)
    b.cyl((0, 0.0, 0.07), (0, 0.11, 0.07), 0.018, slot=G.FLUID, seg=12)            # the vial
    for y in (0.0, 0.11):
        b.cyl((0, y - 0.006, 0.07), (0, y + 0.006, 0.07), 0.027, slot=G.TRIM, seg=12)
    b.cyl((0, 0.16, 0.07), (0, 0.2, 0.07), 0.014, tone=s["dark"], seg=10, r1=0.008)
    b.cyl((0, 0.2, 0.07), (0, 0.245, 0.07), 0.0025, tone="ash_grey", seg=6)        # the needle
    b.cyl((0, -0.04, 0.07), (0, -0.02, 0.07), 0.016, tone=s["dark"], seg=10)        # plunger cap
    b.box((0, 0.03, 0.026), (0.008, 0.05, 0.006), tone=s["dark"])
    _extras(b, s, 0.07, 0.17, 0.07, 0.05, 0.05, gun=False)
    return (0.0, -0.011, 0.0), (0.0, 0.245, 0.07)


def _extras(b, s, y, ly, z, w, h, gun=True):
    """The family's marks on a gun's / injector's body centred at (y, z), length ly, width w, height h."""
    if s.get("tape"):
        for k in (-0.3, 0.25):
            b.box((0, y + ly * k, z), (w + 0.004, 0.018, h + 0.004), tone="olive")
    if s.get("rivets"):
        for k in (-0.35, 0.0, 0.35):
            b.cyl((-w / 2 - 0.002, y + ly * k, z + h * 0.25), (w / 2 + 0.002, y + ly * k, z + h * 0.25), 0.004, tone="amber", seg=6)
        b.box((0, y - ly * 0.15, z - h * 0.2), (w + 0.006, 0.03, h * 0.7), tone="rust")       # a leather wrap
    if s.get("stripes"):
        for k in (-0.2, 0.2):
            b.box((0, y + ly * k, z), (w + 0.003, 0.014, h + 0.003), tone=s["accent"])
    if s.get("spikes"):
        for k in (-0.25, 0.1, 0.4):
            b.cyl((0, y + ly * k, z + h / 2), (0, y + ly * k - 0.012, z + h / 2 + 0.04), 0.007, tone="ash_grey", seg=5, r1=0.0005)
    if s.get("sleek"):
        b.box((0, y, z + h / 2 + 0.002), (w * 0.6, ly * 0.85, 0.006), tone=s["body2"])
        b.box((w / 2 + 0.002, y, z), (0.003, ly * 0.8, 0.005), slot=G.FLUID)
    if s.get("ribs"):
        for k in range(5):
            b.box((0, y - ly * 0.4 + ly * 0.2 * k, z + h / 2), (w + 0.008, 0.01, 0.012), tone="glass_dark", rot=("X", 20))
        b.box((-w / 2 - 0.003, y, z), (0.004, ly * 0.6, h * 0.5), tone="amber")


def tooth(b):
    for k in range(7):                               # a long curved fang, tapering
        t0, t1 = k / 7, (k + 1) / 7
        def at(t):
            return (0.0, 0.03 + 0.28 * t, 0.06 * math.sin(t * math.pi * 0.8))
        b.cyl(at(t0), at(t1), 0.03 * (1 - 0.85 * t0) + 0.002, tone="white_panel", seg=10, r1=0.03 * (1 - 0.85 * t1) + 0.002)
    b.cyl((0, 0.0, 0), (0, 0.035, 0), 0.034, tone="amber", seg=10)                  # a resin cap
    b.cyl((0, 0.012, 0), (0, 0.024, 0), 0.036, slot=G.FLUID, seg=10)
    for k in range(10):                              # the cord loop
        a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
        p = lambda a: (0.03 * math.sin(a), -0.03 - 0.03 * (1 - math.cos(a)), 0.0)
        b.cyl(p(a0), p(a1), 0.004, tone="wood_dark", seg=5)


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    G.write_asset_catalogs()
    out = os.path.join(G.GEAR_DIR, "weapons")
    os.makedirs(out, exist_ok=True)
    n = 0
    for fam, f in FAMILIES.items():
        s = STYLES[fam]
        for key, (iid, name) in f["weapons"].items():
            if os.path.exists(os.path.join(out, iid + ".glb")) and iid in ("taped_sidearm", "rebar_cosh", "patchwork_injector"):
                continue                             # (the ragged line's own: build_<id>.py)
            if only and iid not in only:
                continue
            G.reset_scene()
            b = G.GearBuilder()
            if key == "melee":
                grip, tip = melee(b, s, fam)
            else:
                grip, tip = {"rifle": rifle, "pistol": pistol, "injector": injector}[key](b, s)
            item = b.finish(iid, G.base_materials() + [G.fluid_material(s["glow"], 2.4, 0.45)])
            if key == "melee":
                G.add_melee_sockets(item, grip=grip, tip=tip)
            else:
                G.add_weapon_sockets(item, grip=grip, muzzle=tip)
            G.publish(item, iid, "weapons", [key, fam, "family", "loot"])
            n += 1
    if not only or TRINKET[0] in only:
        G.reset_scene()
        b = G.GearBuilder()
        tooth(b)
        item = b.finish(TRINKET[0], G.base_materials() + [G.fluid_material((0.45, 1.0, 0.6), 1.6, 0.45)])
        G.publish(item, TRINKET[0], "trinkets", ["trinket", "unique", "maw"])
        n += 1
    print("[family_weapons] built %d" % n)


main()
