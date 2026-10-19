## Clothing library: the bare base bodies and the worn gear of both frames, as assets/gear/clothing/<body>/<id>.glb +
## assets/gear/clothing/manifest.json + assets/gear/clothing/<body>/body_ref.json. tools/convert_clothing_parts.gd then
## skins them into character parts (assets/characters/clothing/<body>/<id>.scn, data/character_parts.json).
##   base layer   base_torso (torso, arms, hands) / base_legs (pelvis with the underwear, legs) / base_feet: the v2 bare
##                base bodies (base_body_lib.py: one neutral body per frame), shown where no gear is worn;
##                body_ref.json carries their skin weights for the converter, which hands them on to every gear piece
##   gear         jackets, vests, shirts, the scrubs smock, trousers (and the Recon Rags whole) made from the frame's own body surface
##                (thick_shell: closed, double-sided, pinned to the body vertices they came from: <id>.pins.json);
##                the other boots from the packs' outfit parts (clothing_lib.py; the scrap-sole boots and the recon wraps are
##                body-made too), refitted to the v2 bodies:
##                pushed out of the body (base_body_lib.fit) before the details go on, the pack skin dropped. Every piece
##                gets the base body's skin wherever it leaves it showing (base_body_lib.covered: bare arms, hands, the
##                neck), so a piece never shows the old pack body
##   starter sets the classes' recruit clothes (Chest / Legs / Boots items), tinted by the creator's starter colours
##                (Cloth_Primary / Cloth_Secondary):
##                  Soldier   Recruit Fatigues: patched work jacket with padded vest pieces, fatigue trousers, scuffed boots
##                  Corpsman  Field Scrubs: stained med smock with an armband, cargo pants, worn boots
##                  Operator  Recon Rags: shirt and open vest, a scarf wrapped round the neck and shoulders, a folded-down
##                            hood, trousers with ragged hems and thigh wraps, worn boots with wrapped shafts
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
                  "soldier_feet": ("Adventurer", "Feet"),
                  "corpsman_feet": ("Worker", "Feet"),
                  "hands": ("Suit", "Body"), "head": ("Casual", "Head")},
    "feminine": {"base_torso": ("Casual", "Body"), "base_legs": ("Casual", "Legs"), "base_feet": ("Casual", "Feet"),
                 "suit_torso": ("Suit", "Body"),
                 "soldier_feet": ("Adventurer", "Feet"),
                 "corpsman_feet": ("Worker", "Feet"),
                 "hands": ("Suit", "Body"), "head": ("Suit", "Head")},
}

pieces = {}
## The piece being built's pinned vertices: a body-made garment vertex (thick_shell) -> the body vertex it was made
## from (positions, rounded), written beside the piece's GLB so the converter gives it exactly that vertex's weights
## (the nearest body vertices can be on the wrong limb: Frame B's thighs overlap)
PINS = {}
## The frame being built (base_body_lib.Body) and its fitted pack parts
BODY = {}
FITTED = {}
## Pack parts used as they are (heads: the scarf's neck, the helmet's dome)
UNFITTED = ("head", "face_ref")
## How far gear cloth stays out of the body (m): boots sit closer
MARGIN = {"Feet": 0.009}         # (v4's thicker legs: 5 mm left the boot cuffs gaping on the shin in Idle)


def part(rig, key):
    """A pack part ({material: polygons}) refitted to the v2 body (or as it is, for UNFITTED)."""
    outfit, suffix = SRC[rig.body][key]
    if key in UNFITTED:
        return rig.part(outfit, suffix)
    k = (rig.body, outfit, suffix)
    if k not in FITTED:
        FITTED[k] = BL.fit(rig.part(outfit, suffix), BODY[rig.body], margin=MARGIN.get(suffix, 0.007))
    return FITTED[k]


def dress(rig, slot, groups, extra):
    """A gear piece over the v2 body: its pack skin goes and the base body's skin for `slot` comes in wherever the
    piece's cloth (groups + extra) leaves it showing -- as the cloth's own material where it shows through a hole in
    the cloth (base_body_lib.patch_holes). Trousers (a legs piece reaching the belt line: its waistband) leave out the
    pelvis above it (the torso's bottom is there, under it). Changes `groups` in place."""
    for name in [n for n in groups if n.startswith(C.SKIN_NAMES)]:
        del groups[name]
    cloth = [p for g in (groups, extra) for polys in g.values() for p in polys]
    kept = BL.patch_holes(groups, BL.covered(BODY[rig.body], slot, cloth), body=BODY[rig.body])
    belt = BL.BELT[rig.body]
    if slot == "legs" and any(centre(p).z > belt - 0.01 for p in cloth):
        kept = {name: [p for p in polys if centre(p).z < belt] for name, polys in kept.items()}
    for name, polys in kept.items():
        groups.setdefault(name, []).extend(polys)
    return groups


def torso_axis(rig):
    return rig.bones["Hips"][0], rig.bones["Chest"][1]


def add(groups, name, polys):
    groups.setdefault(name, []).extend(polys)


## pieces skinned wholly to the Head bone, and pieces each side of which rides that side's upper arm rigidly (pauldron
## plates: blended torso / arm weights crease them when the arm comes down)
HEAD_BONE = ("ragged_head",)
UPPER_ARMS = ("ragged_shoulders",)


def publish(rig, pid, slot, display, set_name, obj):
    path = os.path.join(C.OUT_DIR, rig.body, pid + ".glb")
    A.export_piece(obj, path)
    pins = os.path.join(C.OUT_DIR, rig.body, pid + ".pins.json")
    if PINS:
        with open(pins, "w") as f:
            json.dump([[*g, round(b.x, 6), round(b.y, 6), round(b.z, 6)] for g, b in PINS.items()], f, separators=(",", ":"))
    elif os.path.exists(pins):
        os.remove(pins)
    # skin weights: the v2 body's (body_ref.json), exactly for the base pieces, blended from the
    # nearest body vertices for gear; headwear rides the Head bone
    pieces["%s_%s" % (rig.body[0], pid)] = {"body": rig.body, "slot": slot, "name": display, "set": set_name,
                                           "weights_from": "" if pid in HEAD_BONE else "upper_arms" if pid in UPPER_ARMS else "body", "base": set_name == "base",
                                           "glb": "res://" + os.path.relpath(path, G.REPO).replace("\\", "/"),
                                           "pins": ("res://" + os.path.relpath(pins, G.REPO).replace("\\", "/")) if PINS else ""}
    PINS.clear()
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
    """Recruit Fatigues. The jacket is made from the frame's own body surface (thick_shell; Frame B's pack jacket had
    no back of its own, its backpack was the back): short sleeves, a straight hem hanging just over the trousers'
    waistband (chest_polys), a stand collar, padded pieces on the chest and back, a strap round the ribs, patches."""
    body = BODY[rig.body]
    fr = body.fr
    torso = [p for p, _ in body.pieces["Torso"]]
    arms = [p for p, _ in body.pieces["Arms"]]
    jacket = thick_shell(body, chest_polys(body, BL.WAISTBAND, below=0.015)
                         + [p for p in arms if -0.1 <= BL.arm_t(fr, centre(p)) < 0.6], 0.012, 0.017, flare=hem_flare(rig),
                         level=hem_z(body, BL.WAISTBAND))
    collar = thick_shell(body, [p for p in torso if fr.join - 0.04 < centre(p).z < fr.join + 0.025], 0.018, 0.026)
    torso_groups = {"Cloth_Primary_Recruit": jacket, "Cloth_Secondary_Recruit": collar}
    surf = C.Surface({"x": jacket})
    a, b = torso_axis(rig)
    extra = {}
    # padded vest pieces: two chest pads, a back pad, a strap round the ribs
    for i, (g0, g1) in enumerate(((-52, -14), (14, 52))):
        add(extra, "Padding", C.slab(surf, a, b, 0.6, 0.9, g0, g1, 0.003, 0.014, nt=3, na=3, wobble=0.002, seed=i))
    add(extra, "Padding", C.slab(surf, a, b, 0.55, 0.92, 140, 220, 0.003, 0.014, nt=3, na=3, wobble=0.002, seed=5))
    add(extra, "Strap", C.band(surf, a, b, 0.52, 0.03, 0.002, 0.004))
    patches(surf, a, b, [(0.35, 30, 0.08, 22), (0.72, -70, 0.07, 18)], extra)
    for side in (".L", ".R"):
        ua = limb(rig, "UpperArm", side)
        patches(surf, ua[0], ua[1], [(0.55, 10, 0.25, 50)], extra)
    publish(rig, "recruit_torso", "torso", "Recruit Fatigue Jacket", "recruit_fatigues", C.build("recruit_torso", dress(rig, "torso", torso_groups, extra), extra))

    # the trousers: the frame's own legs, waist to ankle (pack trousers folded into shards at the inner thighs)
    trousers = trouser_shell(rig)
    legs = {"Cloth_Secondary_Recruit": trousers, "Strap": leg_bands(rig, (0.62,), 0.012, 0.016) + waistband(rig),
            "Padding": knee_shells(rig, 0.012, 0.024, spread=0.2)}
    surf = C.Surface({"x": trousers})
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        patches(surf, ul[0], ul[1], [(0.45, 25 if side == ".L" else -25, 0.12, 40)], extra)
        out_ang = C.angle_of(ul[0], ul[1], Vector((1 if side == ".L" else -1, 0, 0)))
        add(extra, "Canvas_Dark", C.slab(surf, ul[0], ul[1], 0.5, 0.7, out_ang - 20, out_ang + 20, 0.004, 0.02, nt=2, na=2))  # thigh pouch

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
    """Field Scrubs. The smock is made from the frame's own body surface (thick_shell; the pack shirt it started from
    hung over the hips with no hem to cut level): a loose crew-neck smock, long sleeves on Frame A, short on Frame B, a
    straight hem just over the trousers' waistband; cargo pants, worn boots."""
    body = BODY[rig.body]
    fr = body.fr
    arms = [p for p, _ in body.pieces["Arms"]]
    sleeve = 1.85 if fr.A else 0.5
    smock = thick_shell(body, chest_polys(body, BL.WAISTBAND, below=0.012)
                        + [p for p in arms if 0.05 <= BL.arm_t(fr, centre(p)) < sleeve], 0.009, 0.014, flare=hem_flare(rig),
                        level=hem_z(body, BL.WAISTBAND))
    torso = {"Cloth_Primary_Scrubs": smock}
    surf = C.Surface({"x": smock})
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

    # the cargo pants: the frame's own legs, waist to ankle
    trousers = trouser_shell(rig)
    legs = {"Cloth_Secondary_Scrubs": trousers, "Canvas_Dark": knee_shells(rig, 0.0115, 0.0135) + waistband(rig)}
    surf = C.Surface({"x": trousers})
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        ang = C.angle_of(ul[0], ul[1], Vector((1 if side == ".L" else -1, 0, 0)))
        add(extra, "Canvas_Dark", C.slab(surf, ul[0], ul[1], 0.42, 0.62, ang - 22, ang + 22, 0.003, 0.012, nt=2, na=2))  # cargo pocket
    publish(rig, "scrubs_legs", "legs", "Field Scrubs Cargo Pants", "field_scrubs", C.build("scrubs_legs", dress(rig, "legs", legs, extra), extra))

    src = part(rig, "corpsman_feet")
    feet = C.recolour(src, "Boot_Worn", {"Black": "Sole"})
    surf = C.Surface(src)
    extra = {}
    for side in (".L", ".R"):
        fa = foot_axis(rig, side)
        patches(surf, fa[0], fa[1], [(0.55, 0, 0.25, 50)], extra, name="Scuff", lift=0.0015, thick=0.0015)
    publish(rig, "scrubs_feet", "feet", "Field Scrubs Boots", "field_scrubs", C.build("scrubs_feet", dress(rig, "feet", feet, extra), extra))


# ---------------------------------------------------------------- body-fitted garments

def centre(p):
    return sum(p, Vector()) / len(p)


def newell(p):
    n = Vector()
    for i in range(len(p)):
        a, b = p[i], p[(i + 1) % len(p)]
        n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
    return n.normalized() if n.length > 1e-12 else Vector((0, 0, 1))


def thick_shell(body, polys, inner, outer, notch=None, flare=None, level=None):
    """A closed garment layer made from the v2 body's own polygons `polys` (so it follows this frame's chest, hips and
    limbs exactly, not a pack outfit fitted from outside): the outer skin `outer` m out along the body's vertex normals
    (wound like the body: facing out), the inner skin `inner` m out (reversed: facing the body) and a rim joining them
    along every open edge (hems, sleeve ends, the neckline). Closed and double-sided: no hole, no edge or back face to
    see through. `flare` (vertex position -> m): extra offset out (a trouser hem flaring over a boot's shaft).
    `notch` (vertex position -> m): a ragged edge -- each open-edge vertex is moved back into the garment
    along the surface by that much (small notches along hems and sleeve ends, never holes or spikes). `level` (a
    height): a level hem there -- its vertices go out horizontally (along a sloping hip the normal would lift the hem
    off its ring, the body under it showing)."""
    keyed = {}
    edges = {}
    for poly in polys:
        for i in range(len(poly)):
            a, b = BL.key(poly[i]), BL.key(poly[(i + 1) % len(poly)])
            keyed[a] = poly[i]
            e = (a, b) if a < b else (b, a)
            edges.setdefault(e, []).append((poly, a, b))
    rim = [(p, a, b) for uses in edges.values() if len(uses) == 1 for (p, a, b) in uses]
    normal = {}
    for k, v in keyed.items():
        d = body.verts.get(k)
        normal[k] = d["normal"] if d else Vector((0, 0, 1))
        if level is not None and abs(v.z - level) < 1e-4:
            h = Vector((normal[k].x, normal[k].y, 0.0))
            if h.length > 1e-3:
                normal[k] = h.normalized()
    base = dict(keyed)
    if notch:
        inward = {}
        for poly, a, b in rim:
            c = centre(poly)
            for k in (a, b):
                inward.setdefault(k, Vector())
                inward[k] += c - keyed[k]
        for k, d in inward.items():
            n = normal[k]
            t = d - n * d.dot(n)
            depth = notch(keyed[k])
            if depth > 0.0 and t.length > 1e-6:
                base[k] = keyed[k] + t.normalized() * min(depth, t.length * 0.8)
    more = {k: flare(keyed[k]) if flare else 0.0 for k in keyed}
    # the legs' cloth never crosses the midline: where the thighs meet (LEG_INNER from it), a vertex whose normal points
    # at the other leg is offset only as far as the midline (both layers in proportion) -- each trouser leg's inner
    # wall stays out of the other's, so they can't poke through each other as the legs part
    scale = {}
    for k, v in keyed.items():
        d = body.verts.get(k)
        toward = -normal[k].x * math.copysign(1.0, v.x)
        reach = outer + more[k]
        if d and d["piece"] == "Legs" and abs(v.x) > 1e-6 and toward > 1e-3 and reach > 1e-6:
            scale[k] = min(1.0, max(0.0, abs(v.x) - 0.0005) / toward / reach)
        else:
            scale[k] = 1.0
    out_p = {k: base[k] + normal[k] * (outer + more[k]) * scale[k] for k in keyed}
    in_p = {k: base[k] + normal[k] * (inner + more[k]) * scale[k] for k in keyed}
    for k in keyed:
        PINS[BL.key(out_p[k])] = keyed[k]
        PINS[BL.key(in_p[k])] = keyed[k]
    faces = []
    for poly in polys:
        ks = [BL.key(v) for v in poly]
        faces.append([out_p[k] for k in ks])
        faces.append([in_p[k] for k in reversed(ks)])
    for poly, a, b in rim:
        q = [out_p[b], out_p[a], in_p[a], in_p[b]]
        away = (out_p[a] + out_p[b]) * 0.5 - centre([out_p[BL.key(v)] for v in poly])
        if newell(q).dot(away) < 0:
            q.reverse()
        faces.append(q)
    return faces


def chest_polys(body, hem, below=0.012):
    """A chest garment's body polygons: the torso from `below` under the neck join down to `hem` under the belt line
    (BL.BELT), and the pelvis as far down -- a straight, level hem (the pelvis has a ring there), never between the
    legs. hem BL.WAISTBAND: hanging just over the trousers' waistband (with hem_flare); BL.TUCK: tucked into it."""
    fr = body.fr
    lo = BL.BELT[fr.body] - hem
    return ([p for p, _ in body.pieces["Torso"] if lo < centre(p).z < fr.join - below]
            + [p for p, tag in body.pieces["Legs"] if tag == "pelvis" and centre(p).z > lo])


def hem_z(body, hem):
    """The height of a chest garment's level hem `hem` under the belt line (chest_polys): thick_shell's `level`."""
    return round(BL.BELT[body.fr.body] - hem, 4)


def hem_flare(rig, amount=0.005):
    """A chest garment hanging over the trousers' waistband: its extra offset (thick_shell flare), none above the belt
    line, `amount` from it down, so the hem clears the waistband."""
    belt = BL.BELT[rig.body]
    return lambda v: amount * BL.smooth(belt + 0.015, belt, v.z)


def trouser_polys(body, lo=-1.0):
    """The legs' and pelvis' polygons from `lo` up to the waistband's bottom (BL.BELT - BL.WAISTBAND)."""
    top = BL.BELT[body.fr.body] - BL.WAISTBAND
    return [p for p, _ in body.pieces["Legs"] if lo < centre(p).z < top]


def trouser_shell(rig):
    """Trousers from the frame's own legs and pelvis, from the waistband (waistband()) to the ankle, the last 12 cm
    flaring out over the boots' shafts (so the hem hangs over the boot, not through it)."""
    body = BODY[rig.body]
    ll = rig.bones["LowerLeg.L"]
    ankle = ll[1].z
    return thick_shell(body, trouser_polys(body), 0.006, 0.01, flare=lambda v: 0.012 * BL.smooth(ankle + 0.12, ankle, v.z))


def waistband(rig, inner=0.002, outer=0.013):
    """The trousers' waistband: a band of the pelvis' own surface from the belt line (BL.BELT) down BL.WAISTBAND,
    standing a little proud of the trousers -- a clear line at the waist, every chest garment's hem on or over it."""
    body = BODY[rig.body]
    belt = BL.BELT[rig.body]
    return thick_shell(body, [p for p, tag in body.pieces["Legs"] if tag == "pelvis" and belt - BL.WAISTBAND < centre(p).z < belt],
                       inner, outer)


def knee_shells(rig, inner, outer, half=0.06, spread=0.35):
    """Panels over both knees, front only: shells of the legs' own surface (they bend with the knee, no corner lifts)."""
    body = BODY[rig.body]
    knee = rig.bones["LowerLeg.L"][0].z
    return thick_shell(body, [p for p, tag in body.pieces["Legs"] if tag.startswith("leg") and abs(centre(p).z - knee) < half
                              and newell(p).y < -spread], inner, outer)


def leg_bands(rig, ts, inner, outer, width=0.015):
    """Bands round both thighs at fractions `ts` of the upper leg: shells of the legs' own surface (a band cast round
    one leg bridges to the other where the thighs meet)."""
    body = BODY[rig.body]
    ul = rig.bones["UpperLeg.L"]
    zs = [ul[0].z + (ul[1].z - ul[0].z) * t for t in ts]
    return thick_shell(body, [p for p, tag in body.pieces["Legs"] if tag.startswith("leg") and any(abs(centre(p).z - z) < width for z in zs)],
                       inner, outer)


def ragged(seed, every=0.55, lo=0.004, hi=0.015):
    """A notch depth per vertex: a seeded scatter of small notches (some vertices none)."""
    rnd = __import__("random").Random(seed)
    memo = {}

    def depth(v):
        k = BL.key(v)
        if k not in memo:
            memo[k] = rnd.uniform(lo, hi) if rnd.random() < every else 0.0
        return memo[k]
    return depth


def front_angle(c, hips):
    return math.degrees(math.atan2(c.x - hips.x, -(c.y - hips.y)))


def operator_set(rig):
    """Recon Rags, made from the frame's own body surface (thick_shell): a short-sleeved shirt, an open vest over it, a
    scarf wrapped close round the neck and shoulders (the neckline under it), a hood folded down on the upper back;
    trousers to mid-shin with ragged hems and wraps; worn boots with wrapped shafts. "Torn" only ever as small notches
    along hems and sleeve ends."""
    body = BODY[rig.body]
    fr = body.fr
    hips = rig.bones["Hips"][0]
    torso = [p for p, _ in body.pieces["Torso"]]
    arms = [p for p, _ in body.pieces["Arms"]]
    rough = ragged(11)
    # the shirt tucked into the trousers' waistband, the vest's ragged hem just over it
    shirt = thick_shell(body, chest_polys(body, BL.TUCK) + [p for p in arms if 0.05 <= BL.arm_t(fr, centre(p)) < 0.55],
                        0.004, 0.008, notch=lambda v: rough(v) if fr.join - 0.08 > v.z > BL.BELT[rig.body] + 0.05 else 0.0,
                        level=hem_z(body, BL.TUCK))
    # the vest: open down the front below the scarf, no sleeves
    vest = thick_shell(body, [p for p in chest_polys(body, BL.WAISTBAND, below=0.035)
                              if not (abs(front_angle(centre(p), hips)) < 20 and centre(p).z < fr.join - 0.06)], 0.011, 0.016,
                       notch=lambda v: rough(v) * 0.8, flare=hem_flare(rig), level=hem_z(body, BL.WAISTBAND))
    scarf = thick_shell(body, [p for p in torso if fr.join - 0.075 < centre(p).z < fr.join + 0.045], 0.018, 0.032)
    groups = {"Cloth_Secondary_Recon": shirt, "Cloth_Primary_Recon": vest, "Scarf": scarf}
    surf = C.Surface({"x": vest})
    a, b = torso_axis(rig)
    extra = {}
    # the scarf's loose end down the chest and the hood folded down on the upper back, lying on the vest
    add(extra, "Scarf", C.slab(surf, a, b, 0.66, 0.9, -24, -6, 0.004, 0.01, nt=3, na=2, wobble=0.003, seed=7))
    add(extra, "Scarf", C.slab(surf, a, b, 0.72, 0.93, 140, 220, 0.004, 0.024, nt=3, na=4, wobble=0.004, seed=11))
    # utility pouches and a patch on the vest
    add(extra, "Strap", C.slab(surf, a, b, 0.42, 0.52, 30, 55, 0.003, 0.018, nt=1, na=2))
    add(extra, "Strap", C.slab(surf, a, b, 0.42, 0.52, -55, -30, 0.003, 0.018, nt=1, na=2))
    patches(surf, a, b, [(0.3, 180, 0.1, 30)], extra)
    publish(rig, "recon_torso", "torso", "Recon Rags Jacket", "recon_rags", C.build("recon_torso", dress(rig, "torso", groups, extra), extra))

    legs = [p for p, _ in body.pieces["Legs"]]
    ll = rig.bones["LowerLeg.L"]
    cut = ll[0].z + (ll[1].z - ll[0].z) * 0.62                # mid-shin
    trousers = thick_shell(body, trouser_polys(body, cut), 0.005, 0.009,
                           notch=lambda v: rough(v) if v.z < cut + 0.03 else 0.0)
    groups = {"Canvas_Dark": trousers, "Wrap": leg_bands(rig, (0.62,), 0.010, 0.014, width=0.018),     # a wrap round each thigh
              "Strap": waistband(rig)}
    surf = C.Surface({"x": trousers})
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        patches(surf, ul[0], ul[1], [(0.3, 0, 0.1, 35)], extra)
    publish(rig, "recon_legs", "legs", "Recon Rags Trousers", "recon_rags", C.build("recon_legs", dress(rig, "legs", groups, extra), extra))

    feet = [p for p, _ in body.pieces["Feet"]]
    boot = thick_shell(body, feet + [p for p in legs if centre(p).z < cut + 0.06], 0.003, 0.007)
    sole = thick_shell(body, [p for p in feet if newell(p).z < -0.5], 0.007, 0.02)
    # wraps round the boot shafts: bands of the shin's own surface
    lo = rig.bones["LowerLeg.L"]
    zs = [lo[0].z + (lo[1].z - lo[0].z) * t for t in (0.72, 0.8, 0.88)]
    wraps = thick_shell(body, [p for p in legs if any(abs(centre(p).z - z) < 0.013 for z in zs)], 0.008, 0.012)
    groups = {"Boot_Worn": boot, "Sole": sole, "Wrap": wraps}
    extra = {}
    publish(rig, "recon_feet", "feet", "Recon Rags Wraps", "recon_rags", C.build("recon_feet", dress(rig, "feet", groups, extra), extra))


# ---------------------------------------------------------------- the ragged line (levels 1-10)

def ragged_set(rig):
    """The ragged line. The vest is made from the frame's own body surface (thick_shell): a short-sleeved shirt tucked
    into the trousers' waistband under a vest whose slightly ragged hem hangs just over it, scrap plates bolted on,
    tape, a strap, patches."""
    body = BODY[rig.body]
    fr = body.fr
    arms_p = [p for p, _ in body.pieces["Arms"]]
    rough = ragged(23)
    shirt = thick_shell(body, chest_polys(body, BL.TUCK) + [p for p in arms_p if 0.05 <= BL.arm_t(fr, centre(p)) < 0.5],
                        0.004, 0.008, notch=lambda v: rough(v) if fr.join - 0.08 > v.z > BL.BELT[rig.body] + 0.05 else 0.0,
                        level=hem_z(body, BL.TUCK))
    vest = thick_shell(body, chest_polys(body, BL.WAISTBAND, below=0.05), 0.011, 0.016,
                       notch=lambda v: rough(v) * 0.8, flare=hem_flare(rig), level=hem_z(body, BL.WAISTBAND))
    torso = {"Canvas_Dark": shirt, "Canvas": vest}
    surf = C.Surface({"x": vest})
    a, b = torso_axis(rig)
    extra = {}
    plate(surf, a, b, 0.62, 0.88, -46, -8, extra, lift=0.004, seed=1)
    plate(surf, a, b, 0.55, 0.8, 10, 44, extra, lift=0.004, seed=2, plate_mat="Scrap_Rust")
    plate(surf, a, b, 0.5, 0.9, 150, 210, extra, lift=0.004, seed=3)
    for i, t in enumerate((0.42, 0.66)):
        add(extra, "Tape", C.slab(surf, a, b, t, t + 0.04, -60 + 70 * i, -20 + 70 * i, 0.011, 0.0015, nt=1, na=2))
    add(extra, "Strap", C.band(surf, a, b, 0.36, 0.035, 0.002, 0.004))
    patches(surf, a, b, [(0.25, -30, 0.08, 20), (0.3, 60, 0.07, 16)], extra)
    publish(rig, "ragged_torso", "torso", "Scrap Plate Vest", "ragged", C.build("ragged_torso", dress(rig, "torso", torso, extra), extra))

    # the leg guards' trousers: the frame's own legs, waist to ankle; tape round the thighs and a shin
    trousers = trouser_shell(rig)
    ll = rig.bones["LowerLeg.L"]
    shin = ll[0].z + (ll[1].z - ll[0].z) * 0.45
    tape = leg_bands(rig, (0.5, 0.78), 0.012, 0.016) + thick_shell(body, [p for p, tag in body.pieces["Legs"]
                                                                          if tag.startswith("leg") and abs(centre(p).z - shin) < 0.015], 0.012, 0.016)
    legs = {"Canvas": trousers, "Tape": tape, "Strap": waistband(rig)}
    surf = C.Surface({"x": trousers})
    extra = {}
    for side in (".L", ".R"):
        ul = limb(rig, "UpperLeg", side)
        ll = limb(rig, "LowerLeg", side)
        plate(surf, ll[0], ll[1], -0.02, 0.16, -40, 40, extra, lift=0.008, seed=4, rim=True, bolts_at=[0.04, 0.12])
        patches(surf, ul[0], ul[1], [(0.52, 15, 0.12, 40)], extra)
    publish(rig, "ragged_legs", "legs", "Taped Leg Guards", "ragged", C.build("ragged_legs", dress(rig, "legs", legs, extra), extra))

    # the boots: made from the frame's own feet and lower shins (thick_shell: closed, no collar for the shin to show
    # through -- the pack boot it started from left a crack inside its cuff), a thick sole, the shaft to the lower shin
    feet_p = [p for p, _ in body.pieces["Feet"]]
    ll = rig.bones["LowerLeg.L"]
    shaft = ll[0].z + (ll[1].z - ll[0].z) * 0.55            # (the bone runs to the ground: ~25 cm up the shin)
    boot = thick_shell(body, feet_p + [p for p, tag in body.pieces["Legs"] if tag.startswith("leg") and centre(p).z < shaft],
                       0.006, 0.012)
    sole = thick_shell(body, [p for p in feet_p if newell(p).z < -0.5], 0.012, 0.025)
    feet = {"Boot_Worn": boot, "Sole": sole}
    surf = C.Surface({"x": boot})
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
    surf = C.Surface(torso, part(rig, "suit_torso"))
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


def main():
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


# (tools/blender/gear/build_npc_gear.py imports this file for its garment helpers)
if __name__ == "__main__":
    main()
