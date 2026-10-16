## Clothing library: the worn gear of both frames, built from the packs' outfit parts (clothing_lib.py), as
## assets/gear/clothing/<body>/<id>.glb + assets/gear/clothing/manifest.json. tools/convert_clothing_parts.gd then
## skins them into character parts (assets/characters/clothing/<body>/<id>.scn, data/character_parts.json).
##   base layer   base_torso / base_legs / base_feet: a plain dark undersuit and basic boots, shown where no gear is worn
##   starter sets the classes' recruit clothes (Chest / Legs / Boots items), tinted by the creator's starter colours
##                (Cloth_Primary / Cloth_Secondary):
##                  Soldier   Recruit Fatigues: patched work jacket with padded vest pieces, fatigue trousers, scuffed boots
##                  Corpsman  Field Scrubs: stained med smock with an armband, cargo pants, worn boots
##                  Operator  Recon Rags: utility jacket with a frayed scarf and hood, ragged trousers, wrapped boots
##   ragged line  levels 1-10 loot: patched cloth, scrap plates, tape, mismatched bolts, dull colours, no glow --
##                Chest, Legs, Boots, Gloves (over the hands), Shoulders (pauldrons over the shoulders) and Headgear
##                (a scrap helmet); their Trim takes the item's rarity colour and their Patch gets cleaner with rarity
## Run (the packs must be in assets/packs/):
##   blender -b --factory-startup --python tools/blender/gear/build_clothing.py
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import gear_lib as G
import appearance_lib as A
import clothing_lib as C

UP = Vector((0, 0, 1))
FRONT = Vector((0, -1, 0))

## body -> piece -> (pack outfit, part suffix): the pack part each piece starts from (fitted per frame)
SRC = {
    "masculine": {"base_torso": ("Casual2", "Body"), "base_legs": ("Casual2", "Legs"), "base_feet": ("Casual", "Feet"),
                  "suit_torso": ("Suit", "Body"),
                  "soldier_torso": ("Adventurer", "Body"), "soldier_legs": ("Adventurer", "Legs"), "soldier_feet": ("Adventurer", "Feet"),
                  "corpsman_torso": ("Casual", "Body"), "corpsman_legs": ("Worker", "Legs"), "corpsman_feet": ("Worker", "Feet"),
                  "operator_torso": ("Punk", "Body"), "operator_legs": ("Punk", "Legs"), "operator_feet": ("Punk", "Feet"),
                  "ragged_torso": ("Worker", "Body"), "ragged_legs": ("Casual2", "Legs"), "ragged_feet": ("Adventurer", "Feet"),
                  "hands": ("Suit", "Body"), "head": ("Casual", "Head")},
    "feminine": {"base_torso": ("Casual", "Body"), "base_legs": ("Casual", "Legs"), "base_feet": ("Casual", "Feet"),
                 "suit_torso": ("Suit", "Body"),
                 "soldier_torso": ("Adventurer", "Body"), "soldier_legs": ("Soldier", "Legs"), "soldier_feet": ("Adventurer", "Feet"),
                 "corpsman_torso": ("Casual", "Body"), "corpsman_legs": ("Worker", "Legs"), "corpsman_feet": ("Worker", "Feet"),
                 "operator_torso": ("Punk", "Body"), "operator_legs": ("Punk", "Legs"), "operator_feet": ("Punk", "Feet"),
                 "ragged_torso": ("Worker", "Body"), "ragged_legs": ("Casual", "Legs"), "ragged_feet": ("Worker", "Feet"),
                 "hands": ("Suit", "Body"), "head": ("Suit", "Head")},
}

pieces = {}


def part(rig, key):
    outfit, suffix = SRC[rig.body][key]
    return rig.part(outfit, suffix)


def torso_axis(rig):
    return rig.bones["Hips"][0], rig.bones["Chest"][1]


def add(groups, name, polys):
    groups.setdefault(name, []).extend(polys)


## starter pieces are named for their set (recruit / scrubs / recon); their SRC entries are the class's
SOURCE_OF = {"%s_%s" % (n, p): "%s_%s" % (c, p) for c, n in (("soldier", "recruit"), ("corpsman", "scrubs"), ("operator", "recon"))
             for p in ("torso", "legs", "feet")}
## piece -> the SRC entry whose converted pack part gives its skin weights (None: all on the Head bone)
WEIGHTS_FROM = {"ragged_hands": "hands", "ragged_shoulders": "suit_torso", "ragged_head": None}
SUFFIX_SLOT = {"Body": "torso", "Legs": "legs", "Pants": "legs", "Feet": "feet"}


def publish(rig, pid, slot, display, set_name, obj):
    path = os.path.join(C.OUT_DIR, rig.body, pid + ".glb")
    A.export_piece(obj, path)
    src = WEIGHTS_FROM.get(pid, SOURCE_OF.get(pid, pid))
    ref = ""
    if src:
        outfit, suffix = SRC[rig.body][src]
        ref = "%s_%s_%s" % (rig.body[0], outfit.lower(), SUFFIX_SLOT[suffix])
    pieces["%s_%s" % (rig.body[0], pid)] = {"body": rig.body, "slot": slot, "name": display, "set": set_name,
                                           "weights_from": ref,
                                           "glb": "res://" + os.path.relpath(path, G.REPO).replace("\\", "/")}
    A.remove(obj)
    print("[clothing]", rig.body, pid)


# ---------------------------------------------------------------- shared details

def patches(surf, a, b, spots, groups, name="Patch", lift=0.003, thick=0.0025):
    """Square-ish patches at (t, angle, size_t, size_angle) spots."""
    for i, (t, ang, st, sa) in enumerate(spots):
        add(groups, name, C.slab(surf, a, b, t - st / 2, t + st / 2, ang - sa / 2, ang + sa / 2, lift, thick, nt=2, na=2,
                                 wobble=0.0015, seed=i))


def plate(surf, a, b, t0, t1, ang0, ang1, groups, lift=0.012, thick=0.006, front=FRONT, rim=True, bolts_at=None, seed=0,
          plate_mat="Scrap_Plate"):
    """A scrap plate: the slab, a Trim rim strip along its top edge and bolts in its corners."""
    add(groups, plate_mat, C.slab(surf, a, b, t0, t1, ang0, ang1, lift, thick, nt=3, na=3, front=front, wobble=0.004, seed=seed))
    if rim:
        tr = t1 - (t1 - t0) * 0.12
        add(groups, "Trim", C.slab(surf, a, b, tr, t1, ang0, ang1, lift + thick, 0.003, nt=1, na=3, front=front))
    ts = bolts_at or [t0 + (t1 - t0) * 0.2, t0 + (t1 - t0) * 0.75]
    da = (ang1 - ang0) * 0.18
    add(groups, "Bolt", C.bolts(C.slab_points(surf, a, b, ts, [ang0 + da, ang1 - da], lift + thick, front=front), 0.008))


def limb(rig, bone, side):
    return rig.bones[bone + side]


def foot_axis(rig, side):
    h = rig.bones["Foot" + side][0].copy()
    return h, h + Vector((0, -0.2, 0))


# ---------------------------------------------------------------- base layer

## Where the bare regions reach past their own part (z, m): a skin band round the waist under the torso's hem and one
## round the ankles under the trousers, so any torso / legs / feet piece -- bare or gear -- overlaps the next one.
WAIST = {"masculine": (0.97, 1.08), "feminine": (1.09, 1.21)}       # (the band's top is used; it starts at the legs' top)
ANKLE = (0.07, 0.21)
SHIN_TOP = 0.46
UNDER = "Cloth_Secondary_Underwear"


def waist_filler(rig, lsrc, extra):
    """Skin round the waist from below this legs piece's top up to the waist line, just inside whatever surface is
    there (sunk 12 mm, so creases in tight trousers never let it through): hidden under every torso, it fills the gap
    under a shorter one."""
    hips = rig.bones["Hips"][0]
    pa, pb = Vector((0, hips.y, 0.0)), Vector((0, hips.y, 2.0))     # a vertical axis through the pelvis
    top = max(v.z for polys in lsrc.values() for p in polys for v in p)
    add(extra, "Skin", C.slab(C.Surface(part(rig, "base_torso"), lsrc), pa, pb, (top - 0.03) / 2.0, WAIST[rig.body][1] / 2.0,
                              0, 360, -0.012, 0.0025, nt=4, na=28, closed=True))


def shin_filler(rig, fsrc, extra):
    """Skin round both shins from just under this feet piece's top up to mid-shin, sunk inside the bare leg:
    trousers that stop short of the feet (made for tall boots) never leave a gap above low boots or bare feet."""
    legs = part(rig, "base_legs")
    leg_surf = C.Surface(legs)
    foot_surf = C.Surface(fsrc)
    top = max(v.z for polys in fsrc.values() for p in polys for v in p)
    hem = min(v.z for polys in legs.values() for p in polys for v in p)     # the bare legs' lowest point
    low = max(ANKLE[0], top - 0.02)                       # (inside a boot it isn't needed, and would poke through)
    for side in (".L", ".R"):
        ll = limb(rig, "LowerLeg", side)
        L = ll[0].z - ll[1].z
        t = lambda z: (ll[0].z - z) / L
        if low < hem + 0.012:                              # below the bare legs: sized from the foot's own ankle
            add(extra, "Skin", C.slab(foot_surf, ll[0], ll[1], t(hem + 0.012), t(low), 0, 360, -0.012, 0.0025,
                                      nt=2, na=24, closed=True))
        add(extra, "Skin", C.slab(leg_surf, ll[0], ll[1], t(SHIN_TOP), t(max(low, hem + 0.004)), 0, 360, -0.012, 0.0025,
                                  nt=6, na=24, closed=True))


def base_set(rig):
    """The bare base body (WoW-style), one piece per region: skin (the character's skin tone) and plain underwear --
    boxer shorts on both frames, a tube top on Frame B. Gear replaces exactly its region."""
    ta, tb = torso_axis(rig)
    tsrc = part(rig, "base_torso")
    torso = C.recolour(tsrc, "Skin")
    if rig.body == "masculine":
        C.slim_sleeves(torso, rig)
    if rig.body == "feminine":                    # the tube top round the chest
        C.paint(torso, UNDER, lambda c: 1.27 < c.z < 1.4 and abs(c.x) < 0.2)
    publish(rig, "base_torso", "torso", "Bare Torso", "base", C.build("base_torso", torso, {}))

    lsrc = part(rig, "base_legs")
    legs = C.recolour(lsrc, "Skin")
    extra = {}
    waist_filler(rig, lsrc, extra)
    # boxer shorts: everything from the waist down to mid-thigh
    ul = limb(rig, "UpperLeg", ".L")
    mid_thigh = ul[0].z + (ul[1].z - ul[0].z) * 0.36
    C.paint(legs, UNDER, lambda c: c.z > mid_thigh)
    publish(rig, "base_legs", "legs", "Bare Legs", "base", C.build("base_legs", legs, extra))

    fsrc = part(rig, "base_feet")
    feet = C.recolour(fsrc, "Skin", {"White": "Skin_Dark", "Grey": "Skin_Dark"})
    extra = {}
    shin_filler(rig, fsrc, extra)
    publish(rig, "base_feet", "feet", "Bare Feet", "base", C.build("base_feet", feet, extra))


# ---------------------------------------------------------------- starter sets

def soldier_set(rig):
    src = part(rig, "soldier_torso")
    torso = C.recolour(src, "Cloth_Primary_Recruit", {"LightGreen": "Cloth_Secondary_Recruit", "White": "Canvas_Dark", "Brown": "Strap",
                                              "Brown2": "Strap", "Brown_02": "Strap", "Gold": "Bolt", "Hair_Brown": "Strap"},
                       drop=lambda c: c.y > 0.07 and c.z > 1.15)        # (Frame B's pack jacket has a backpack built in)
    surf = C.Surface(src)
    a, b = torso_axis(rig)
    extra = {}
    # padded vest pieces: two chest pads, a back pad, a strap round the ribs
    for i, (g0, g1) in enumerate(((-52, -14), (14, 52))):
        add(extra, "Padding", C.slab(surf, a, b, 0.6, 0.9, g0, g1, 0.008, 0.016, nt=3, na=3, wobble=0.003, seed=i))
    add(extra, "Padding", C.slab(surf, a, b, 0.55, 0.92, 140, 220, 0.008, 0.016, nt=3, na=3, wobble=0.003, seed=5))
    add(extra, "Strap", C.band(surf, a, b, 0.52, 0.03, 0.006, 0.004))
    patches(surf, a, b, [(0.35, 30, 0.08, 22), (0.72, -70, 0.07, 18)], extra)
    for side in (".L", ".R"):
        ua = limb(rig, "UpperArm", side)
        patches(C.Surface(src), ua[0], ua[1], [(0.55, 10, 0.25, 50)], extra)
    publish(rig, "recruit_torso", "torso", "Recruit Fatigue Jacket", "recruit_fatigues", C.build("recruit_torso", torso, extra))

    src = part(rig, "soldier_legs")
    legs = C.recolour(src, "Cloth_Secondary_Recruit", {"Brown2": "Canvas_Dark", "Black": "Strap", "Swat": "Padding"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        patches(surf, ul[0], ul[1], [(0.45, 25 if side == ".L" else -25, 0.12, 40)], extra)
        ll = limb(rig, "LowerLeg", side)
        add(extra, "Padding", C.slab(surf, ll[0], ll[1], 0.0, 0.14, -45, 45, 0.006, 0.012, nt=2, na=3))
    waist_filler(rig, src, extra)
    publish(rig, "recruit_legs", "legs", "Recruit Fatigue Trousers", "recruit_fatigues", C.build("recruit_legs", legs, extra))

    src = part(rig, "soldier_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole", "Grey": "Boot_Worn"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        patches(surf, fa[0], fa[1], [(0.6, 30, 0.2, 40), (0.3, -40, 0.15, 30)], extra, name="Scuff", lift=0.0015, thick=0.0015)
    shin_filler(rig, src, extra)
    publish(rig, "recruit_feet", "feet", "Recruit Boots", "recruit_fatigues", C.build("recruit_feet", feet, extra))


def corpsman_set(rig):
    src = part(rig, "corpsman_torso")
    torso = C.recolour(src, "Cloth_Primary_Scrubs", {"Orange": "Cloth_Primary_Scrubs", "Hair_Brown": "Cloth_Primary_Scrubs",
                                              "Hair_Blond": "Cloth_Primary_Scrubs", "Brown": "Cloth_Primary_Scrubs"})
    surf = C.Surface(src)
    a, b = torso_axis(rig)
    extra = {}
    # stains down the front, a chest pocket, the medic armband on the left arm
    for i, (t, ang, st, sa) in enumerate([(0.3, -18, 0.07, 16), (0.48, 26, 0.05, 12), (0.18, 8, 0.05, 20), (0.66, -40, 0.04, 10)]):
        add(extra, "Stain", C.slab(surf, a, b, t - st / 2, t + st / 2, ang - sa / 2, ang + sa / 2, 0.0015, 0.0012, nt=2, na=2,
                                   wobble=0.002, seed=i))
    add(extra, "Patch", C.slab(surf, a, b, 0.68, 0.8, 18, 40, 0.004, 0.004, nt=2, na=2))
    ua = limb(rig, "UpperArm", ".L")
    add(extra, "Armband", C.band(surf, ua[0], ua[1], 0.55, 0.06, 0.004, 0.004))
    add(extra, "Armband_Cross", C.slab(surf, ua[0], ua[1], 0.52, 0.58, -14, 14, 0.008, 0.002, nt=1, na=1))
    add(extra, "Armband_Cross", C.slab(surf, ua[0], ua[1], 0.495, 0.605, -5, 5, 0.008, 0.002, nt=1, na=1))
    publish(rig, "scrubs_torso", "torso", "Field Scrubs Smock", "field_scrubs", C.build("scrubs_torso", torso, extra))

    src = part(rig, "corpsman_legs")
    legs = C.recolour(src, "Cloth_Secondary_Scrubs", {"Brown2": "Canvas_Dark", "DarkBrown": "Canvas_Dark", "Worker_Vest": "Cloth_Secondary_Scrubs"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        ang = C.angle_of(ul[0], ul[1], Vector((1 if side == ".L" else -1, 0, 0)))
        add(extra, "Canvas_Dark", C.slab(surf, ul[0], ul[1], 0.42, 0.62, ang - 22, ang + 22, 0.004, 0.012, nt=2, na=2))  # cargo pocket
    waist_filler(rig, src, extra)
    publish(rig, "scrubs_legs", "legs", "Field Scrubs Cargo Pants", "field_scrubs", C.build("scrubs_legs", legs, extra))

    src = part(rig, "corpsman_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        patches(surf, fa[0], fa[1], [(0.55, 0, 0.25, 50)], extra, name="Scuff", lift=0.0015, thick=0.0015)
    shin_filler(rig, src, extra)
    publish(rig, "scrubs_feet", "feet", "Field Scrubs Boots", "field_scrubs", C.build("scrubs_feet", feet, extra))


def operator_set(rig):
    src = part(rig, "operator_torso")
    head = part(rig, "head")
    torso = C.recolour(src, "Cloth_Primary_Recon", {"White": "Cloth_Secondary_Recon", "Pink": "Cloth_Secondary_Recon", "Hair_Brown": "Cloth_Primary_Recon",
                                              "Brown": "Strap"})
    surf = C.Surface(src)
    neck = C.Surface(src, {k: v for k, v in head.items() if k.startswith("Skin")})
    a, b = torso_axis(rig)
    extra = {}
    # the frayed scarf round the neck, its loose end down the chest, the hood bunched behind
    n0, n1 = rig.bones["Neck"]
    add(extra, "Scarf", C.band(neck, n0, n1, 0.18, 0.075, 0.004, 0.024, n=12, wobble=0.012, seed=3))
    add(extra, "Scarf", C.slab(surf, a, b, 0.66, 0.98, -24, -4, 0.02, 0.012, nt=3, na=2, wobble=0.006, seed=7))
    hood_a, hood_b = rig.bones["Chest"][0], n1
    add(extra, "Scarf", C.slab(C.Surface(src, head), hood_a, hood_b, 0.55, 1.0, 130, 230, 0.012, 0.045, nt=3, na=4, wobble=0.012, seed=11))
    # utility pouches and patches on the jacket
    add(extra, "Strap", C.slab(surf, a, b, 0.42, 0.52, 30, 55, 0.004, 0.018, nt=1, na=2))
    add(extra, "Strap", C.slab(surf, a, b, 0.42, 0.52, -55, -30, 0.004, 0.018, nt=1, na=2))
    patches(surf, a, b, [(0.3, 180, 0.1, 30)], extra)
    publish(rig, "recon_torso", "torso", "Recon Rags Jacket", "recon_rags", C.build("recon_torso", torso, extra))

    src = part(rig, "operator_legs")
    legs = C.recolour(src, "Canvas_Dark", {"LightBlue": "Canvas_Dark", "Black": "Canvas_Dark"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        add(extra, "Wrap", C.band(surf, ul[0], ul[1], 0.62, 0.035, 0.003, 0.004, wobble=0.003, seed=2))
        patches(surf, ul[0], ul[1], [(0.3, 0, 0.1, 35)], extra)
    waist_filler(rig, src, extra)
    publish(rig, "recon_legs", "legs", "Recon Rags Trousers", "recon_rags", C.build("recon_legs", legs, extra))

    src = part(rig, "operator_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Boot_Worn", "Grey": "Sole"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ll = limb(rig, "LowerLeg", side)
        for i, t in enumerate((0.72, 0.8, 0.88)):
            add(extra, "Wrap", C.band(surf, ll[0], ll[1], t, 0.028, 0.003, 0.004, wobble=0.003, seed=i))
    shin_filler(rig, src, extra)
    publish(rig, "recon_feet", "feet", "Recon Rags Wraps", "recon_rags", C.build("recon_feet", feet, extra))


# ---------------------------------------------------------------- the ragged line (levels 1-10)

def ragged_set(rig):
    src = part(rig, "ragged_torso")
    torso = C.recolour(src, "Canvas", {"Worker_Yellow": "Canvas_Dark", "Worker_Vest": "Canvas", "White": "Canvas_Dark",
                                       "LightBrown": "Canvas_Dark", "Brown2": "Strap", "Brown_02": "Strap", "DarkBrown": "Strap",
                                       "Brown": "Strap"})
    surf = C.Surface(src)
    a, b = torso_axis(rig)
    extra = {}
    plate(surf, a, b, 0.62, 0.88, -46, -8, extra, seed=1)
    plate(surf, a, b, 0.55, 0.8, 10, 44, extra, seed=2, plate_mat="Scrap_Rust")
    plate(surf, a, b, 0.5, 0.9, 150, 210, extra, seed=3)
    for i, t in enumerate((0.42, 0.66)):
        add(extra, "Tape", C.slab(surf, a, b, t, t + 0.04, -60 + 70 * i, -20 + 70 * i, 0.017, 0.0015, nt=1, na=2))
    add(extra, "Strap", C.band(surf, a, b, 0.36, 0.035, 0.006, 0.004))
    patches(surf, a, b, [(0.25, -30, 0.08, 20), (0.3, 60, 0.07, 16)], extra)
    publish(rig, "ragged_torso", "torso", "Scrap Plate Vest", "ragged", C.build("ragged_torso", torso, extra))

    src = part(rig, "ragged_legs")
    legs = C.recolour(src, "Canvas", {"Orange": "Canvas", "Skin": "Canvas"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        ll = limb(rig, "LowerLeg", side)
        plate(surf, ll[0], ll[1], -0.02, 0.16, -40, 40, extra, lift=0.008, seed=4, rim=True, bolts_at=[0.04, 0.12])
        for i, t in enumerate((0.35, 0.7)):
            add(extra, "Tape", C.band(surf, ul[0], ul[1], t, 0.03, 0.003, 0.003, wobble=0.002, seed=i))
        add(extra, "Tape", C.band(surf, ll[0], ll[1], 0.45, 0.03, 0.003, 0.003, wobble=0.002, seed=5))
        patches(surf, ul[0], ul[1], [(0.52, 15, 0.12, 40)], extra)
    waist_filler(rig, src, extra)
    publish(rig, "ragged_legs", "legs", "Taped Leg Guards", "ragged", C.build("ragged_legs", legs, extra))

    src = part(rig, "ragged_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole", "Grey": "Boot_Worn"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        top = C.angle_of(fa[0], fa[1], UP, front=UP)
        plate(surf, fa[0], fa[1], 0.62, 0.95, top - 45, top + 45, extra, lift=0.004, thick=0.005, front=UP, seed=6,
              bolts_at=[0.7, 0.88])
        ll = limb(rig, "LowerLeg", side)
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.84, 0.025, 0.003, 0.004))
        add(extra, "Strap", C.band(surf, fa[0], fa[1], 0.42, 0.03, 0.003, 0.004, front=UP))
    shin_filler(rig, src, extra)
    publish(rig, "ragged_feet", "feet", "Scrap-Sole Boots", "ragged", C.build("ragged_feet", feet, extra))

    # gloves: a shell over both hands, taped wrists, a knuckle plate
    body = part(rig, "hands")
    extra = {}
    shell = []
    for side, sx in ((".L", 1), (".R", -1)):
        h0, h1 = rig.bones["Hand" + side]
        tip = h0 + (h1 - h0).normalized() * 0.3
        wrist_x = abs(h0.x) - 0.012
        shell += C.overlay(body, [(h0, tip, 0.075)], 0.0035, keep=lambda c, w=wrist_x: abs(c.x) > w)
    gloves = {"Glove": shell}
    surf = C.Surface({"x": shell})
    for i, side in enumerate((".L", ".R")):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        add(extra, "Tape", C.band(C.Surface(body), la0, la1, 0.93, 0.04, 0.0045, 0.003, wobble=0.0015, seed=i))
        top = C.angle_of(h0, h1, UP)
        plate(surf, h0, h1, 0.55, 0.95, top - 35, top + 35, extra, lift=0.002, thick=0.004, seed=8 + i, rim=False,
              bolts_at=[0.7])
    publish(rig, "ragged_hands", "hands", "Taped Scrap Gloves", "ragged", C.build("ragged_hands", gloves, extra))

    # pauldrons: plates over both shoulders, strapped under the arm
    surf = C.Surface(part(rig, "ragged_torso"), part(rig, "suit_torso"))
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        plate(surf, s0, u1, 0.28, 0.72, top - 80, top + 80, extra, lift=0.022, thick=0.007, seed=20 + i,
              bolts_at=[0.38, 0.62])
        add(extra, "Scrap_Rust", C.slab(surf, s0, u1, 0.5, 0.78, top - 70, top + 70, 0.03, 0.006, nt=2, na=3, wobble=0.003, seed=30 + i))
        add(extra, "Strap", C.band(surf, u0, u1, 0.62, 0.03, 0.006, 0.004))
    publish(rig, "ragged_shoulders", "shoulders", "Scrap Pauldrons", "ragged", C.build("ragged_shoulders", {}, extra))

    # helmet: a dented pot over the cranium, a Trim rim, a taped cross, rivets
    head = part(rig, "head")
    skin = [v for k, polys in head.items() if k.startswith("Skin") for p in polys for v in p]
    mn, mx = A.bbox(skin)
    # (the head part runs down the neck: the dome is placed from the crown, its rim just above the brows)
    c = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2 + 0.006, mx.z - 0.08))
    r = Vector(((mx.x - mn.x) / 2 + 0.028, (mx.y - mn.y) / 2 + 0.028, 0.115))
    extra = {}
    add(extra, "Scrap_Plate", C.ellipsoid_shell(c, r, 0, 90, 0.008, n_az=18, n_el=5))
    add(extra, "Trim", C.ellipsoid_shell(c, r + Vector((0.005, 0.005, 0.0)), -2, 10, 0.006, n_az=18, n_el=1))
    for az in (0, 90):
        add(extra, "Tape", C.ellipsoid_shell(c, r + Vector((0.003, 0.003, 0.003)), 8, 90, 0.002, n_az=2, n_el=4, az0=az - 6, az1=az + 6))
        add(extra, "Tape", C.ellipsoid_shell(c, r + Vector((0.003, 0.003, 0.003)), 8, 90, 0.002, n_az=2, n_el=4, az0=az + 174, az1=az + 186))
    pts = []
    for az in (40, 140, 220, 320):
        a_, e_ = math.radians(az), math.radians(18)
        d = Vector((math.sin(a_) * math.cos(e_), -math.cos(a_) * math.cos(e_), math.sin(e_)))
        pts.append((c + Vector((d.x * r.x, d.y * r.y, d.z * r.z)), d))
    add(extra, "Bolt", C.bolts(pts, 0.009))
    publish(rig, "ragged_head", "headwear", "Dented Scrap Helmet", "ragged", C.build("ragged_head", {}, extra))


G.reset_scene()
for body in ("masculine", "feminine"):
    rig = C.Rig(body)
    part(rig, "base_torso")              # (the first import also reads the bones)
    base_set(rig)
    soldier_set(rig)
    corpsman_set(rig)
    operator_set(rig)
    ragged_set(rig)
os.makedirs(C.OUT_DIR, exist_ok=True)
with open(os.path.join(C.OUT_DIR, "manifest.json"), "w") as f:
    json.dump({"_about": "Clothing pieces built by tools/blender/gear/build_clothing.py (pack character space); "
               "tools/convert_clothing_parts.gd turns them into character parts.", "pieces": pieces}, f, indent="\t")
print("[clothing] %d pieces -> %s" % (len(pieces), C.OUT_DIR))
