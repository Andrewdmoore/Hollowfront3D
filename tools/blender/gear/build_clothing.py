## Clothing library: the bare base bodies and the worn gear of both frames, as assets/gear/clothing/<body>/<id>.glb +
## assets/gear/clothing/manifest.json + assets/gear/clothing/<body>/body_ref.json. tools/convert_clothing_parts.gd then
## skins them into character parts (assets/characters/clothing/<body>/<id>.scn, data/character_parts.json).
##   base layer   base_torso (torso, arms, hands) / base_legs (pelvis with the underwear, legs) / base_feet: the v2 bare
##                base bodies (base_body_lib.py), shown where no gear is worn; body_ref.json carries their skin weights
##                and shape keys (Muscle / Body Fat) for the converter, which hands them on to every gear piece
##   gear         made from the packs' outfit parts (clothing_lib.py), refitted to the v2 bodies: every pack part is
##                pushed out of the body (base_body_lib.fit) before the details go on, its own pack skin is dropped, and
##                the base body's skin is added wherever the piece leaves it showing (base_body_lib.covered: bare arms,
##                hands, the neck, a strip under every hem), so a piece never shows the old pack body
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
import base_body_lib as BL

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
## The frame being built (base_body_lib.Body) and its fitted pack parts
BODY = {}
FITTED = {}
## Pack parts used as they are (heads: the scarf's neck, the helmet's dome)
UNFITTED = ("head", "face_ref")
## How far gear cloth stays out of the body (m): boots sit closer
MARGIN = {"Feet": 0.005}
## body -> piece -> (how far (m) its jacket hem comes down before fitting, over how much of the jacket): Frame B's
## pack jackets end above every trouser waistband at the back and sides, leaving a strip of skin (and its Punk top is a
## crop top: the recon jacket comes down to the waistband like the others)
HEM_DROP = {"feminine": {"soldier_torso": (0.045, 0.07), "ragged_torso": (0.045, 0.07), "operator_torso": (0.14, 0.13)}}
## body -> piece -> (outer, inner) pack materials of a layered top: fit() pushes the inner layer further out than the
## outer one where the body widens, so the outer one is pushed back over it (Frame B's recon vest over its lowered top)
LAYERS = {"feminine": {"operator_torso": ("Black", "Pink")}}


def part(rig, key):
    """A pack part ({material: polygons}) refitted to the v2 body (or as it is, for UNFITTED)."""
    outfit, suffix = SRC[rig.body][key]
    if key in UNFITTED:
        return rig.part(outfit, suffix)
    drop = HEM_DROP.get(rig.body, {}).get(key)
    k = (rig.body, outfit, suffix, drop)
    if k not in FITTED:
        src = rig.part(outfit, suffix)
        if drop:
            src = lower_hem(src, rig.bones["Hips"][0], *drop)
        FITTED[k] = BL.fit(src, BODY[rig.body], margin=MARGIN.get(suffix, 0.007))
        if drop:
            # a lowered hem hangs over the boxers' waistband (pushed out over the torso's bottom: base_body_lib.contain),
            # which fit() (the body's proxy lofts) doesn't see; it clears the sculpted lower back too
            hips = rig.bones["Hips"][0]
            under = [p for slot in ("legs", "torso") for polys in BODY[rig.body].slot_polys(slot).values() for p in polys]
            push_out(FITTED[k], under, hips, 0.006, hips.z + 0.25)
        if key in LAYERS.get(rig.body, {}):
            outer, inner = LAYERS[rig.body][key]
            hips = rig.bones["Hips"][0]
            push_out(FITTED[k], FITTED[k][inner], hips, 0.004, rig.bones["Neck"][0].z, names=(outer,))
    return FITTED[k]


def push_out(groups, under, centre, margin, z1, names=None, passes=3):
    """Moves the vertices of `groups` ({material: polygons}; only the `names` materials, if given) between `centre`'s
    height and `z1` out from the vertical axis through `centre` until they're `margin` outside the outermost surface of
    `under` (polygons) on their line -- each vertex, and each polygon's centre (a big face's corners can sit clear of
    a curve its middle cuts through: its corners move with it). Changes `groups` in place (shared vertices move
    once a pass)."""
    tree = BL.Body._tree(under)

    def need(v):
        """(outward direction, how far v must move out along it) or None."""
        if not centre.z < v.z < z1 or abs(v.x - centre.x) > 0.25:
            return None
        out_dir = Vector((v.x - centre.x, v.y - centre.y, 0.0))
        if out_dir.length < 1e-6:
            return None
        out_dir.normalize()
        hit = tree.ray_cast(v + out_dir * 0.1, -out_dir, 0.2)[0]            # (from outside in: the outermost)
        if hit is None:
            return None
        d = (v - hit).dot(out_dir)
        return (out_dir, margin - d) if d < margin else None

    polys = [p for name, ps in groups.items() if names is None or name in names for p in ps]
    for _ in range(passes):
        push = {}
        def want(u, n):
            if id(u) not in push or push[id(u)][1] < n[1]:
                push[id(u)] = (u, n[1], n[0])
        for p in polys:
            for v in p:
                n = need(v)
                if n:
                    want(v, n)
            n = need(sum(p, Vector()) / len(p))
            if n:
                for v in p:
                    want(v, n)
        if not push:
            break
        for u, amount, out_dir in push.values():
            u += out_dir * amount


def lower_hem(groups, centre, drop, zone, flare=0.016, sectors=24):
    """A copy of a jacket ({material: polygons}) with its hem `drop` under its lowest point, level all round: round the
    vertical axis through `centre`, in each sector the cloth's lowest point (the hem there) moves down to that level,
    fading out over `zone` above it, so the bottom of the jacket stretches rather than a band being added, flaring
    out by up to `flare` (it hangs over the boxers' waistband; fit() then takes it out over the hips). A level hem
    leaves no notch for patch_holes to fill with cloth under the boxers. Skin below the hem (the pack's own, dropped
    later) moves with it."""
    def sector(v):
        return int((math.degrees(math.atan2(v.x - centre.x, -(v.y - centre.y))) % 360.0) / 360.0 * sectors) % sectors
    hem = [math.inf] * sectors
    for name, polys in groups.items():
        if name.startswith(C.SKIN_NAMES):
            continue
        for p in polys:
            for v in p:
                if abs(v.x - centre.x) < 0.25:              # (the body, not the T-posed arms)
                    i = sector(v)
                    hem[i] = min(hem[i], v.z)
    lowest = min(hem)
    hem = [h if h < math.inf else lowest for h in hem]
    out = {}
    for name, polys in groups.items():
        out[name] = []
        for p in polys:
            q = []
            for v in p:
                v = v.copy()
                if abs(v.x - centre.x) < 0.25:
                    h = hem[sector(v)]
                    w = min(max(1.0 - (v.z - h) / zone, 0.0), 1.0)
                    v.z -= (h - lowest + drop) * w
                    out_dir = Vector((v.x - centre.x, v.y - centre.y, 0.0))
                    if out_dir.length > 1e-6:
                        v += out_dir.normalized() * flare * w
                q.append(v)
            out[name].append(q)
    return out


def dress(rig, slot, groups, extra):
    """A gear piece over the v2 body: its pack skin goes and the base body's skin for `slot` comes in wherever the
    piece's cloth (groups + extra) leaves it showing -- as the cloth's own material where it shows through a hole in
    the cloth (base_body_lib.patch_holes). Changes `groups` in place."""
    for name in [n for n in groups if n.startswith(C.SKIN_NAMES)]:
        del groups[name]
    cloth = [p for g in (groups, extra) for polys in g.values() for p in polys]
    kept = BL.patch_holes(groups, BL.covered(BODY[rig.body], slot, cloth), body=BODY[rig.body])
    for name, polys in kept.items():
        groups.setdefault(name, []).extend(polys)
    return groups


def torso_axis(rig):
    return rig.bones["Hips"][0], rig.bones["Chest"][1]


def add(groups, name, polys):
    groups.setdefault(name, []).extend(polys)


## pieces skinned wholly to the Head bone
HEAD_BONE = ("ragged_head",)


def publish(rig, pid, slot, display, set_name, obj):
    path = os.path.join(C.OUT_DIR, rig.body, pid + ".glb")
    A.export_piece(obj, path)
    # skin weights and shape keys: the v2 body's (body_ref.json), exactly for the base pieces, blended from the
    # nearest body vertices for gear; headwear rides the Head bone
    pieces["%s_%s" % (rig.body[0], pid)] = {"body": rig.body, "slot": slot, "name": display, "set": set_name,
                                           "weights_from": "" if pid in HEAD_BONE else "body", "base": set_name == "base",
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

def base_set(rig):
    """The bare base body (WoW-style), one part per region from the v2 sculpt: torso (with the arms and hands), legs
    (the pelvis and the underwear: boxers on both frames) and feet; Frame B's tube top is on the torso. Skin takes the
    character's skin tone (the faces' own skin colour as made), the underwear the starter outfit's secondary."""
    body = BODY[rig.body]
    for slot, display in (("torso", "Bare Torso"), ("legs", "Bare Legs"), ("feet", "Bare Feet")):
        C.init_materials()
        ob = A.mesh_object("base_" + slot, body.slot_polys(slot), merge=1e-6, recalc=False)
        publish(rig, "base_" + slot, slot, display, "base", ob)
    with open(os.path.join(C.OUT_DIR, rig.body, "body_ref.json"), "w") as f:
        json.dump(body.ref(), f, separators=(",", ":"))


# ---------------------------------------------------------------- starter sets

def soldier_set(rig):
    src = part(rig, "soldier_torso")
    torso = C.recolour(src, "Cloth_Primary_Recruit", {"LightGreen": "Cloth_Secondary_Recruit", "White": "Canvas_Dark", "Brown": "Strap",
                                              "Brown2": "Strap", "Brown_02": "Strap", "Gold": "Bolt", "Hair_Brown": "Strap"},
                       drop=lambda c: c.z > 1.15 and c.y > (0.07 if c.z > 1.3 else 0.095))  # (Frame B's pack jacket has a backpack built in)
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
    publish(rig, "recruit_torso", "torso", "Recruit Fatigue Jacket", "recruit_fatigues", C.build("recruit_torso", dress(rig, "torso", torso, extra), extra))

    src = part(rig, "soldier_legs")
    legs = C.recolour(src, "Cloth_Secondary_Recruit", {"Brown2": "Canvas_Dark", "Black": "Strap", "Swat": "Padding"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        patches(surf, ul[0], ul[1], [(0.45, 25 if side == ".L" else -25, 0.12, 40)], extra)
        ll = limb(rig, "LowerLeg", side)
        add(extra, "Padding", C.slab(surf, ll[0], ll[1], 0.0, 0.14, -45, 45, 0.006, 0.012, nt=2, na=3))
    publish(rig, "recruit_legs", "legs", "Recruit Fatigue Trousers", "recruit_fatigues", C.build("recruit_legs", dress(rig, "legs", legs, extra), extra))

    src = part(rig, "soldier_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole", "Grey": "Boot_Worn"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        patches(surf, fa[0], fa[1], [(0.6, 30, 0.2, 40), (0.3, -40, 0.15, 30)], extra, name="Scuff", lift=0.0015, thick=0.0015)
    publish(rig, "recruit_feet", "feet", "Recruit Boots", "recruit_fatigues", C.build("recruit_feet", dress(rig, "feet", feet, extra), extra))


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
    publish(rig, "scrubs_torso", "torso", "Field Scrubs Smock", "field_scrubs", C.build("scrubs_torso", dress(rig, "torso", torso, extra), extra))

    src = part(rig, "corpsman_legs")
    legs = C.recolour(src, "Cloth_Secondary_Scrubs", {"Brown2": "Canvas_Dark", "DarkBrown": "Canvas_Dark", "Worker_Vest": "Cloth_Secondary_Scrubs"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        ang = C.angle_of(ul[0], ul[1], Vector((1 if side == ".L" else -1, 0, 0)))
        add(extra, "Canvas_Dark", C.slab(surf, ul[0], ul[1], 0.42, 0.62, ang - 22, ang + 22, 0.004, 0.012, nt=2, na=2))  # cargo pocket
    publish(rig, "scrubs_legs", "legs", "Field Scrubs Cargo Pants", "field_scrubs", C.build("scrubs_legs", dress(rig, "legs", legs, extra), extra))

    src = part(rig, "corpsman_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        patches(surf, fa[0], fa[1], [(0.55, 0, 0.25, 50)], extra, name="Scuff", lift=0.0015, thick=0.0015)
    publish(rig, "scrubs_feet", "feet", "Field Scrubs Boots", "field_scrubs", C.build("scrubs_feet", dress(rig, "feet", feet, extra), extra))


def operator_set(rig):
    src = part(rig, "operator_torso")
    head = part(rig, "head")
    torso = C.recolour(src, "Cloth_Primary_Recon", {"White": "Cloth_Secondary_Recon", "Pink": "Cloth_Secondary_Recon", "Hair_Brown": "Cloth_Primary_Recon",
                                              "Brown": "Strap"})
    surf = C.Surface(src)
    neck = C.Surface(src, {k: v for k, v in head.items() if k.startswith("Skin")},
                     {"Skin": [p for p, _ in BODY[rig.body].pieces["Torso"]]})     # (the body's neck column too)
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
    publish(rig, "recon_torso", "torso", "Recon Rags Jacket", "recon_rags", C.build("recon_torso", dress(rig, "torso", torso, extra), extra))

    src = part(rig, "operator_legs")
    legs = C.recolour(src, "Canvas_Dark", {"LightBlue": "Canvas_Dark", "Black": "Canvas_Dark"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        add(extra, "Wrap", C.band(surf, ul[0], ul[1], 0.62, 0.035, 0.003, 0.004, wobble=0.003, seed=2))
        patches(surf, ul[0], ul[1], [(0.3, 0, 0.1, 35)], extra)
    publish(rig, "recon_legs", "legs", "Recon Rags Trousers", "recon_rags", C.build("recon_legs", dress(rig, "legs", legs, extra), extra))

    src = part(rig, "operator_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Boot_Worn", "Grey": "Sole"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        ll = limb(rig, "LowerLeg", side)
        for i, t in enumerate((0.72, 0.8, 0.88)):
            add(extra, "Wrap", C.band(surf, ll[0], ll[1], t, 0.028, 0.003, 0.004, wobble=0.003, seed=i))
    publish(rig, "recon_feet", "feet", "Recon Rags Wraps", "recon_rags", C.build("recon_feet", dress(rig, "feet", feet, extra), extra))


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
    publish(rig, "ragged_torso", "torso", "Scrap Plate Vest", "ragged", C.build("ragged_torso", dress(rig, "torso", torso, extra), extra))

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
    publish(rig, "ragged_legs", "legs", "Taped Leg Guards", "ragged", C.build("ragged_legs", dress(rig, "legs", legs, extra), extra))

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
    publish(rig, "ragged_feet", "feet", "Scrap-Sole Boots", "ragged", C.build("ragged_feet", dress(rig, "feet", feet, extra), extra))

    # gloves: a shell over both of the v2 body's hands, taped wrists, a knuckle plate
    body = {"Skin": [p for p, _ in BODY[rig.body].pieces["Hands"]]}
    arms = BODY[rig.body].slot_polys("torso")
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
        add(extra, "Tape", C.band(C.Surface(arms), la0, la1, 0.93, 0.04, 0.0045, 0.003, wobble=0.0015, seed=i))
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


for body in ("masculine", "feminine"):
    BODY[body] = BL.Body(BL.Frame(body))          # (resets the scene)
    rig = C.Rig(body)
    rig.part("Casual", "Body")           # (the first import also reads the bones)
    base_set(rig)
    soldier_set(rig)
    corpsman_set(rig)
    operator_set(rig)
    ragged_set(rig)
os.makedirs(C.OUT_DIR, exist_ok=True)
with open(os.path.join(C.OUT_DIR, "manifest.json"), "w") as f:
    json.dump({"_about": "Clothing pieces built by tools/blender/gear/build_clothing.py (pack character space): the v2 bare "
               "base bodies and the gear refitted to them; tools/convert_clothing_parts.gd turns them into character parts "
               "(weights_from \"body\": the frame's body_ref.json).", "pieces": pieces}, f, indent="\t")
print("[clothing] %d pieces -> %s" % (len(pieces), C.OUT_DIR))
