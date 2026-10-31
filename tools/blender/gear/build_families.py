## Gear families: the worn pieces of every loot family (tools/blender/gear/families.py) on both frames, built from the
## frame's own body like the rest of the clothing library (build_clothing.py: thick_shell garments pinned to the body
## vertices they came from, plates / bands / bolts conforming to them) -- Headgear (rides the Head bone, fits every face
## of the frame over the buzz cut), Shoulders (each side rides its upper arm), Chest, Gloves, Legs, Boots and a Belt
## (rides the Hips bone, over the chest piece's hem). Every piece carries a Trim strip (its rarity colour in game:
## CharacterBuilder) and its family's colours:
##   salvager            brown leather, riveted steel plates, crossed bandolier straps, brass rivets, a goggled cap
##   frontier_guard      bulky quilted olive padding, blue-grey security plates with hazard stripes, a brimmed helm
##   cinder_rat          charred black scrap, orange war stripes, rust-red rags, spikes, ember seams, a crested helm
##   kessler_containment sleek pale-grey panels on a dark undersuit, amber stripes and glowing amber lines, a visor helm
##   brood_chitin        overlapping purple-black chitin plates, amber resin, faint green glowing seams, a horned crown
##   scrap               (the ragged line of build_clothing.py) its belt
## Writes assets/gear/clothing/<body>/<piece>.glb (+ pins) and assets/gear/clothing/families_manifest.json, which
## tools/convert_clothing_parts.gd skins with the rest.
## Run: blender -b --factory-startup --python tools/blender/gear/build_families.py [-- <family> ...]
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector
import gear_lib as G
import appearance_lib as A
import clothing_lib as C
import base_body_lib as BL
import build_clothing as BC
import build_npc_gear as NG
from families import FAMILIES

UP = Vector((0, 0, 1))
FRONT = Vector((0, -1, 0))
MANIFEST = os.path.join(C.OUT_DIR, "families_manifest.json")
FACES = {"masculine": ["m_head_rugged", "m_head_lean", "m_head_standard"], "feminine": ["f_head_standard", "f_head_sharp", "f_head_soft"]}

C.MATERIALS.update({
    "Salv_Leather": ((0.38, 0.23, 0.12), 0.7, 0.0), "Salv_Leather_Dark": ((0.2, 0.12, 0.07), 0.7, 0.0),
    "Salv_Canvas": ((0.5, 0.44, 0.32), 0.92, 0.0), "Salv_Plate": ((0.46, 0.43, 0.38), 0.5, 0.7),
    "Rivet": ((0.75, 0.57, 0.26), 0.35, 0.9),
    "Guard_Padding": ((0.33, 0.37, 0.28), 0.95, 0.0), "Guard_Padding_Dark": ((0.2, 0.23, 0.17), 0.95, 0.0),
    "Guard_Plate": ((0.36, 0.43, 0.52), 0.45, 0.7), "Guard_Plate_Dark": ((0.2, 0.24, 0.3), 0.5, 0.65),
    "Guard_Stripe": ((0.95, 0.74, 0.12), 0.55, 0.0), "Guard_Webbing": ((0.17, 0.17, 0.15), 0.85, 0.0),
    "Rat_Scrap": ((0.17, 0.15, 0.14), 0.55, 0.65), "Rat_Paint": ((0.96, 0.4, 0.08), 0.75, 0.0),
    "Rat_Paint_Black": ((0.04, 0.04, 0.04), 0.8, 0.0), "Rat_Cloth": ((0.32, 0.11, 0.07), 0.95, 0.0),
    "Rat_Spike": ((0.6, 0.55, 0.5), 0.35, 0.85),
    "Kes_Grey": ((0.66, 0.68, 0.7), 0.3, 0.55), "Kes_Grey_Dark": ((0.26, 0.28, 0.3), 0.4, 0.5),
    "Kes_Amber": ((1.0, 0.62, 0.14), 0.45, 0.1), "Kes_Suit": ((0.13, 0.14, 0.16), 0.75, 0.1),
    "Chitin": ((0.27, 0.15, 0.25), 0.3, 0.15), "Chitin_Dark": ((0.12, 0.07, 0.11), 0.4, 0.1),
    "Resin": ((0.78, 0.46, 0.12), 0.15, 0.0), "Sinew": ((0.36, 0.22, 0.2), 0.8, 0.0),
    "Chitin_Spine": ((0.12, 0.07, 0.11), 0.35, 0.1),          # (designed spikes / horns: verify_gear_fit leaves them out)
})
## glowing materials: name -> (sRGB colour, emission energy)
GLOWS = {"Salv_Lens": ((0.55, 0.85, 0.5), 0.6), "Cinder_Glow": ((1.0, 0.42, 0.1), 1.8), "Kes_Glow": ((1.0, 0.62, 0.2), 2.6),
         "Biolum": ((0.45, 1.0, 0.6), 1.4)}

pieces = {}


def add(groups, name, polys):
    groups.setdefault(name, []).extend(polys)


def build(name, groups, extra):
    for g, (c, e) in GLOWS.items():
        A.material(g, color=A._linear(c), roughness=0.3, metallic=0.0, energy=e)
    return C.build(name, groups, extra)


def publish(rig, pid, slot, display, family, obj, weights="body"):
    """The piece to assets/gear/clothing/<body>/<pid>.glb (+ its pins), into the families manifest. weights: "body"
    (garments: pinned / nearest body weights), "" (the Head bone), "upper_arms" (pauldrons), "bone:Hips" (belts)."""
    path = os.path.join(C.OUT_DIR, rig.body, pid + ".glb")
    A.export_piece(obj, path)
    pins = os.path.join(C.OUT_DIR, rig.body, pid + ".pins.json")
    if BC.PINS:
        with open(pins, "w") as f:
            json.dump([[*g, round(b.x, 6), round(b.y, 6), round(b.z, 6)] for g, b in BC.PINS.items()], f, separators=(",", ":"))
    elif os.path.exists(pins):
        os.remove(pins)
    rel = lambda p: "res://" + os.path.relpath(p, G.REPO).replace("\\", "/")
    pieces["%s_%s" % (rig.body[0], pid)] = {"body": rig.body, "slot": slot, "name": display, "set": family,
                                           "weights_from": weights, "base": False, "glb": rel(path),
                                           "pins": rel(pins) if BC.PINS else ""}
    BC.PINS.clear()
    A.remove(obj)
    print("[families]", rig.body, pid)


# ---------------------------------------------------------------- shared shapes

def cone(p, d, r, length, n=6, bend=None):
    """A closed spike from p along d (bent towards `bend`), base radius r."""
    d = d.normalized()
    tip = p + ((d + bend).normalized() if bend is not None else d) * length
    u = d.orthogonal().normalized()
    v = d.cross(u).normalized()
    ring = [p + (u * math.cos(2 * math.pi * k / n) + v * math.sin(2 * math.pi * k / n)) * r for k in range(n)]
    return [ring[::-1]] + [[ring[k], ring[(k + 1) % n], tip] for k in range(n)]


def spikes(surf, a, b, ts, angs, lift, r, length, front=FRONT, bend=UP * 0.5):
    out = []
    for p, d in C.slab_points(surf, a, b, ts, angs, lift, front=front):
        out += cone(p, d, r, length, bend=bend)
    return out


def fplate(surf, a, b, t0, t1, ang0, ang1, groups, mat, rim="Trim", bolt=None, lift=0.012, thick=0.006, front=FRONT, seed=0,
           wobble=0.003, nbolts=2):
    """A plate in `mat` with a `rim` strip along its top edge and (optionally) `bolt` heads in its corners."""
    add(groups, mat, C.slab(surf, a, b, t0, t1, ang0, ang1, lift, thick, nt=3, na=3, front=front, wobble=wobble, seed=seed))
    if rim:
        tr = t1 - (t1 - t0) * 0.14
        add(groups, rim, C.slab(surf, a, b, tr, t1, ang0, ang1, lift + thick, 0.003, nt=1, na=3, front=front))
    if bolt:
        da = (ang1 - ang0) * 0.18
        ts = [t0 + (t1 - t0) * 0.2, t0 + (t1 - t0) * 0.7] if nbolts == 2 else [t0 + (t1 - t0) * 0.5]
        add(groups, bolt, C.bolts(C.slab_points(surf, a, b, ts, [ang0 + da, ang1 - da], lift + thick, front=front), 0.008))


def diagonal(surf, a, b, t0, t1, ang0, ang1, width, mat, groups, lift=0.004, thick=0.004, steps=9):
    """A strap / stripe running diagonally from (t0, ang0) to (t1, ang1): overlapping short slabs."""
    for i in range(steps):
        f = i / (steps - 1)
        t = t0 + (t1 - t0) * f
        ang = ang0 + (ang1 - ang0) * f
        dt = (t1 - t0) / steps * 0.75
        add(groups, mat, C.slab(surf, a, b, t - abs(dt), t + abs(dt), ang - width, ang + width, lift, thick, nt=1, na=2, front=FRONT))


def torso_shells(rig, cloth, sleeve, inner=0.011, outer=0.017, under=None, under_sleeve=1.85, notch=None):
    """A chest garment: `cloth` hanging just over the waistband with sleeves to arm fraction `sleeve`, and optionally
    an `under` shirt (tucked, sleeves to under_sleeve). Returns (groups, its surface, the torso axis)."""
    body = BC.BODY[rig.body]
    fr = body.fr
    arms = [p for p, _ in body.pieces["Arms"]]
    groups = {}
    if under:
        groups[under] = BC.thick_shell(body, BC.chest_polys(body, BL.TUCK) + [p for p in arms if 0.05 <= BL.arm_t(fr, BC.centre(p)) < under_sleeve],
                                       0.004, 0.008, level=BC.hem_z(body, BL.TUCK))
    shell = BC.thick_shell(body, BC.chest_polys(body, BL.WAISTBAND, below=0.03 if under else 0.015)
                           + ([p for p in arms if 0.05 <= BL.arm_t(fr, BC.centre(p)) < sleeve] if sleeve > 0 else []),
                           inner, outer, notch=notch, flare=BC.hem_flare(rig), level=BC.hem_z(body, BL.WAISTBAND))
    groups[cloth] = shell
    return groups, C.Surface({"x": shell}), BC.torso_axis(rig)


def legs_shells(rig, cloth, band="Strap"):
    trousers = BC.trouser_shell(rig)
    return {cloth: trousers, band: BC.waistband(rig)}, C.Surface({"x": trousers})


def boot_shells(rig, mat, shaft_t=0.55, inner=0.006, outer=0.012, sole="Sole"):
    body = BC.BODY[rig.body]
    feet_p = [p for p, _ in body.pieces["Feet"]]
    ll = rig.bones["LowerLeg.L"]
    shaft = ll[0].z + (ll[1].z - ll[0].z) * shaft_t
    boot = BC.thick_shell(body, feet_p + [p for p, tag in body.pieces["Legs"] if tag.startswith("leg") and BC.centre(p).z < shaft], inner, outer)
    so = BC.thick_shell(body, [p for p in feet_p if BC.newell(p).z < -0.5], 0.012, 0.025)
    return {mat: boot, sole: so}, C.Surface({"x": boot})


def glove_shells(rig, mat, push=0.0035):
    body = {"Skin": [p for p, _ in BC.BODY[rig.body].pieces["Hands"]]}
    shell = []
    for side in (".L", ".R"):
        h0, h1 = rig.bones["Hand" + side]
        tip = h0 + (h1 - h0).normalized() * 0.3
        wrist_x = abs(h0.x) - 0.012
        shell += C.overlay(body, [(h0, tip, 0.075)], push, keep=lambda c, w=wrist_x: abs(c.x) > w)
    return {mat: shell}, C.Surface({"x": shell})


def shoulder_surface(rig):
    return C.Surface(BC.BODY[rig.body].slot_polys("torso"), BC.part(rig, "suit_torso"))


def helmet_dims(h, pad=0.022):
    z0 = h.brow + 0.004
    ctr = h.c(z0)
    rx = max(h.reach(z0, 90.0), h.reach(z0, -90.0)) + pad
    ry = (h.reach(z0, 0.0) + h.reach(z0, 180.0)) / 2 + pad + 0.002
    ctr.y += (h.reach(z0, 180.0) - h.reach(z0, 0.0)) / 2
    rz = h.hair_top - z0 + pad + 0.002
    return z0, ctr, Vector((rx, ry, rz))


def belt_ring(rig, mat, off=0.022, thick=0.01, width=0.05):
    """A belt round the hips at the belt line, standing clear of any chest piece's hem. Returns (groups, points_at,
    centre, z)."""
    body = BC.BODY[rig.body]
    hips = rig.bones["Hips"][0]
    zb = BL.BELT[rig.body] - 0.012
    # each of the belt's rows hugs the body's own section at its height (a waist tapering into wider hips: one hull for
    # the whole belt left its top edge standing off the waist)
    pts = lambda z: NG.band_points(body, z, 0.008, ("Torso", "Legs"))
    cen = Vector((0, hips.y + 0.01, 0))
    return {mat: NG.ring_shell(pts, zb + width / 2, zb - width / 2, cen, off, off, thick, n=40, rows=3)}, pts, cen, zb


def on_belt(pts, cen, zb, ang, off):
    return NG.on_ring(pts(zb), cen, zb, ang, off)


# ---------------------------------------------------------------- scrap (the ragged line's belt)

def scrap(rig, h, F):
    groups, pts, cen, zb = belt_ring(rig, "Canvas_Dark", width=0.042)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    add(groups, "Scrap_Plate", NG.box(p, (0.07, 0.012, 0.05), NG.tangent_rot(d)))
    add(groups, "Trim", NG.box(p + d * 0.007, (0.05, 0.004, 0.012), NG.tangent_rot(d)))
    add(groups, "Bolt", C.bolts([(p + d * 0.007 + NG.tangent_rot(d) @ Vector((sx * 0.026, 0, 0.014)), d) for sx in (-1, 1)], 0.008))
    for i, ang in enumerate((40, 120, 205, 300)):
        p, d = on_belt(pts, cen, zb, ang, 0.034)
        add(groups, "Tape", NG.box(p, (0.035, 0.01, 0.055), NG.tangent_rot(d)))
    p, d = on_belt(pts, cen, zb - 0.03, -100, 0.038)
    add(groups, "Canvas", NG.box(p, (0.07, 0.026, 0.07), NG.tangent_rot(d)))      # a scrap pouch
    publish(rig, F["armor"]["belt"][2], "waist", F["armor"]["belt"][1], "scrap", build("scrap_waist", {}, groups), "bone:Hips")


# ---------------------------------------------------------------- salvager

def salvager(rig, h, F):
    A_ = F["armor"]
    body = BC.BODY[rig.body]
    # the jerkin: a leather vest over a canvas shirt, riveted plates on the chest, crossed bandolier straps with pouches
    groups, surf, (a, b) = torso_shells(rig, "Salv_Leather", 0.0, 0.011, 0.017, under="Salv_Canvas", under_sleeve=1.0)
    extra = {}
    fplate(surf, a, b, 0.62, 0.86, -48, -10, extra, "Salv_Plate", bolt="Rivet", lift=0.004, seed=1)
    fplate(surf, a, b, 0.6, 0.84, 12, 46, extra, "Salv_Plate", bolt="Rivet", lift=0.004, seed=2)
    diagonal(surf, a, b, 0.92, 0.32, -40, 38, 7, "Salv_Leather_Dark", extra, lift=0.008)
    diagonal(surf, a, b, 0.92, 0.32, 40, -38, 7, "Salv_Leather_Dark", extra, lift=0.009)
    diagonal(surf, a, b, 0.92, 0.32, 140, 218, 7, "Salv_Leather_Dark", extra, lift=0.008)
    for t, ang in ((0.55, 10), (0.45, -22), (0.7, 22)):
        add(extra, "Salv_Canvas", C.slab(surf, a, b, t - 0.04, t + 0.04, ang - 9, ang + 9, 0.014, 0.012, nt=2, na=2))
    add(extra, "Trim", C.band(surf, a, b, 0.97, 0.025, 0.003, 0.004))
    publish(rig, A_["chestplate"][2], "torso", A_["chestplate"][1], "salvager",
            build("salvager_torso", BC.dress(rig, "torso", groups, extra), extra))
    # breeches: leather, thigh straps, riveted knee plates
    groups, surf = legs_shells(rig, "Salv_Leather", "Salv_Leather_Dark")
    add(groups, "Salv_Leather_Dark", BC.leg_bands(rig, (0.35, 0.7), 0.011, 0.016))
    extra = {}
    for i, side in enumerate((".L", ".R")):
        ll = BC.limb(rig, "LowerLeg", side)
        fplate(surf, ll[0], ll[1], -0.03, 0.14, -45, 45, extra, "Salv_Plate", bolt="Rivet", lift=0.008, seed=4 + i)
        ul = BC.limb(rig, "UpperLeg", side)
        ang = C.angle_of(ul[0], ul[1], Vector((1 if side == ".L" else -1, 0, 0)))
        add(extra, "Salv_Canvas", C.slab(surf, ul[0], ul[1], 0.45, 0.62, ang - 20, ang + 20, 0.004, 0.018, nt=2, na=2))
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.82, 0.02, 0.003, 0.004))
    publish(rig, A_["legs"][2], "legs", A_["legs"][1], "salvager", build("salvager_legs", BC.dress(rig, "legs", groups, extra), extra))
    # strap boots: tall leather boots, three buckled straps
    groups, surf = boot_shells(rig, "Salv_Leather_Dark", shaft_t=0.6, outer=0.014)
    extra = {}
    for side in (".L", ".R"):
        ll = BC.limb(rig, "LowerLeg", side)
        for t in (0.68, 0.76, 0.84):
            add(extra, "Salv_Leather", C.band(surf, ll[0], ll[1], t, 0.02, 0.003, 0.004))
            add(extra, "Rivet", C.bolts(C.slab_points(surf, ll[0], ll[1], [t], [70 if side == ".L" else -70], 0.007), 0.009))
        fa = BC.foot_axis(rig, side)
        add(extra, "Trim", C.band(surf, fa[0], fa[1], 0.3, 0.02, 0.003, 0.004, front=UP))
    publish(rig, A_["boots"][2], "feet", A_["boots"][1], "salvager", build("salvager_feet", BC.dress(rig, "feet", groups, extra), extra))
    # work gloves: leather, a rivet on the back, a cuff
    groups, surf = glove_shells(rig, "Salv_Leather")
    extra = {}
    arms = BC.BODY[rig.body].slot_polys("torso")
    for side in (".L", ".R"):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        add(extra, "Salv_Leather_Dark", C.band(C.Surface(arms), la0, la1, 0.9, 0.06, 0.005, 0.004))
        add(extra, "Trim", C.band(C.Surface(arms), la0, la1, 0.87, 0.012, 0.009, 0.003))
        top = C.angle_of(h0, h1, UP)
        add(extra, "Rivet", C.bolts(C.slab_points(surf, h0, h1, [0.55], [top], 0.003), 0.009))
    publish(rig, A_["gloves"][2], "hands", A_["gloves"][1], "salvager", build("salvager_hands", groups, extra))
    # riveted shoulder caps: a rounded cap over a lower lame, a strap
    surf = shoulder_surface(rig)
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        fplate(surf, s0, u1, 0.26, 0.62, top - 75, top + 75, extra, "Salv_Plate", bolt="Rivet", lift=0.024, thick=0.008, seed=20 + i)
        fplate(surf, s0, u1, 0.55, 0.78, top - 65, top + 65, extra, "Salv_Leather", bolt="Rivet", lift=0.016, thick=0.006, seed=24 + i)
        add(extra, "Salv_Leather_Dark", C.band(surf, u0, u1, 0.62, 0.025, 0.006, 0.004))
    publish(rig, A_["shoulders"][2], "shoulders", A_["shoulders"][1], "salvager", build("salvager_shoulders", {}, extra), "upper_arms")
    # goggled cap: a leather cap with ear flaps, goggles pushed up on the brow
    z0, ctr, r = helmet_dims(h, 0.014)
    extra = {"Salv_Leather": C.ellipsoid_shell(ctr, r, 0, 90, 0.006, n_az=22, n_el=5)}
    add(extra, "Salv_Leather_Dark", C.ellipsoid_shell(ctr, r + Vector((0.004, 0.004, 0.004)), 0, 8, 0.005, n_az=22, n_el=1))
    for sx in (1, -1):                                               # ear flaps
        add(extra, "Salv_Leather", NG.head_ring(h, z0 + 0.01, h.ear - 0.04, 0.018, 0.006, a0=90 * sx - 22, a1=90 * sx + 22, n=6))
    gz = z0 + 0.028
    add(extra, "Salv_Leather_Dark", NG.head_ring(h, gz + 0.012, gz - 0.012, 0.018, 0.004, a0=-100, a1=100, n=20))
    for sx in (1, -1):
        gp = Vector((h.cx + sx * 0.034, h.cy - h.reach(gz, 0.0) - 0.02, gz))
        add(extra, "Salv_Plate", NG.cyl(gp + Vector((0, 0.012, 0)), gp - Vector((0, 0.012, 0)), 0.025, 12))
        add(extra, "Salv_Lens", NG.cyl(gp - Vector((0, 0.012, 0)), gp - Vector((0, 0.015, 0)), 0.019, 12))
    add(extra, "Trim", NG.box(Vector((h.cx, h.cy - h.reach(gz, 0.0) - 0.02, gz)), (0.02, 0.012, 0.01)))
    publish(rig, A_["headgear"][2], "headwear", A_["headgear"][1], "salvager", build("salvager_head", {}, extra), "")
    # pouch belt: wide leather, a brass buckle, pouches all round
    groups, pts, cen, zb = belt_ring(rig, "Salv_Leather", width=0.055)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    add(groups, "Rivet", NG.box(p, (0.06, 0.01, 0.048), NG.tangent_rot(d)))
    add(groups, "Trim", NG.box(p + d * 0.006, (0.03, 0.004, 0.02), NG.tangent_rot(d)))
    for i, ang in enumerate((-90, -120, 90, 120, 160, 200)):
        p, d = on_belt(pts, cen, zb - 0.012, ang, 0.029)
        add(groups, "Salv_Canvas" if i % 2 else "Salv_Leather_Dark", NG.box(p, (0.06, 0.018, 0.065), NG.tangent_rot(d)))
    publish(rig, A_["belt"][2], "waist", A_["belt"][1], "salvager", build("salvager_waist", {}, groups), "bone:Hips")


# ---------------------------------------------------------------- frontier guard

def frontier_guard(rig, h, F):
    A_ = F["armor"]
    # quilted vest: thick padding (horizontal quilting), a security chest plate and a back plate, a hazard stripe
    groups, surf, (a, b) = torso_shells(rig, "Guard_Padding", 0.35, 0.016, 0.028, under="Guard_Padding_Dark", under_sleeve=1.85)
    extra = {}
    for t in (0.22, 0.36, 0.5, 0.64):
        add(extra, "Guard_Padding_Dark", C.band(surf, a, b, t, 0.012, 0.0, 0.003))
    fplate(surf, a, b, 0.58, 0.92, -42, 42, extra, "Guard_Plate", bolt="Guard_Plate_Dark", lift=0.005, thick=0.01, seed=3, nbolts=1)
    fplate(surf, a, b, 0.55, 0.92, 145, 215, extra, "Guard_Plate", lift=0.005, thick=0.01, seed=4)
    add(extra, "Guard_Stripe", C.slab(surf, a, b, 0.66, 0.71, -38, 38, 0.016, 0.003, nt=1, na=4))
    add(extra, "Guard_Webbing", C.band(surf, a, b, 0.45, 0.03, 0.004, 0.005))
    add(extra, "Trim", C.band(surf, a, b, 0.985, 0.03, 0.004, 0.006))
    publish(rig, A_["chestplate"][2], "torso", A_["chestplate"][1], "frontier_guard",
            build("guard_torso", BC.dress(rig, "torso", groups, extra), extra))
    # padded leggings: knee pads, shin plates with a stripe
    groups, surf = legs_shells(rig, "Guard_Padding", "Guard_Webbing")
    add(groups, "Guard_Padding_Dark", BC.knee_shells(rig, 0.012, 0.03, spread=0.15))
    add(groups, "Guard_Padding_Dark", BC.leg_bands(rig, (0.3, 0.55, 0.8), 0.0105, 0.0125, width=0.006))
    extra = {}
    for i, side in enumerate((".L", ".R")):
        ll = BC.limb(rig, "LowerLeg", side)
        fplate(surf, ll[0], ll[1], 0.2, 0.62, -40, 40, extra, "Guard_Plate", lift=0.008, thick=0.008, seed=6 + i)
        add(extra, "Guard_Stripe", C.slab(surf, ll[0], ll[1], 0.4, 0.45, -36, 36, 0.016, 0.003, nt=1, na=3))
        add(extra, "Trim", C.slab(surf, ll[0], ll[1], 0.58, 0.62, -38, 38, 0.017, 0.003, nt=1, na=3))
    publish(rig, A_["legs"][2], "legs", A_["legs"][1], "frontier_guard", build("guard_legs", BC.dress(rig, "legs", groups, extra), extra))
    # patrol boots: heavy, a toe cap plate, a striped cuff
    groups, surf = boot_shells(rig, "Guard_Webbing", shaft_t=0.6, outer=0.014)
    extra = {}
    for side in (".L", ".R"):
        fa = BC.foot_axis(rig, side)
        top = C.angle_of(fa[0], fa[1], UP, front=UP)
        fplate(surf, fa[0], fa[1], 0.68, 0.98, top - 55, top + 55, extra, "Guard_Plate", lift=0.004, thick=0.006, front=UP, seed=8)
        ll = BC.limb(rig, "LowerLeg", side)
        add(extra, "Guard_Stripe", C.band(surf, ll[0], ll[1], 0.88, 0.02, 0.003, 0.004))
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.8, 0.012, 0.003, 0.004))
    publish(rig, A_["boots"][2], "feet", A_["boots"][1], "frontier_guard", build("guard_feet", BC.dress(rig, "feet", groups, extra), extra))
    # gauntlets: a deep cuff, a knuckle plate
    groups, surf = glove_shells(rig, "Guard_Webbing", 0.004)
    extra = {}
    arms = BC.BODY[rig.body].slot_polys("torso")
    for i, side in enumerate((".L", ".R")):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        add(extra, "Guard_Plate", C.band(C.Surface(arms), la0, la1, 0.91, 0.07, 0.007, 0.007))
        add(extra, "Trim", C.band(C.Surface(arms), la0, la1, 0.86, 0.012, 0.015, 0.003))
        top = C.angle_of(h0, h1, UP)
        fplate(surf, h0, h1, 0.5, 0.92, top - 40, top + 40, extra, "Guard_Plate", rim=None, lift=0.002, thick=0.005, seed=10 + i)
    publish(rig, A_["gloves"][2], "hands", A_["gloves"][1], "frontier_guard", build("guard_hands", groups, extra))
    # shoulder plates: broad flat square plates with a stripe
    surf = shoulder_surface(rig)
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        fplate(surf, s0, u1, 0.2, 0.74, top - 95, top + 95, extra, "Guard_Plate", bolt="Guard_Plate_Dark", lift=0.03, thick=0.011,
               seed=12 + i, wobble=0.0)
        add(extra, "Guard_Stripe", C.slab(surf, s0, u1, 0.42, 0.5, top - 90, top + 90, 0.042, 0.003, nt=1, na=4))
        add(extra, "Guard_Padding_Dark", C.slab(surf, s0, u1, 0.24, 0.7, top - 80, top + 80, 0.018, 0.012, nt=2, na=3))
    publish(rig, A_["shoulders"][2], "shoulders", A_["shoulders"][1], "frontier_guard", build("guard_shoulders", {}, extra), "upper_arms")
    # brimmed helm: a dome with a brim all round, cheek guards, a nose bar, a stripe
    z0, ctr, r = helmet_dims(h, 0.024)
    extra = {"Guard_Plate": C.ellipsoid_shell(ctr, r, 0, 90, 0.008, n_az=24, n_el=6)}
    add(extra, "Guard_Plate_Dark", C.ellipsoid_shell(ctr, r + Vector((0.035, 0.035, 0.0)), -3, 2, 0.006, n_az=28, n_el=1))     # the brim
    add(extra, "Guard_Stripe", C.ellipsoid_shell(ctr, r + Vector((0.003, 0.003, 0.003)), 30, 88, 0.004, n_az=2, n_el=5, az0=-6, az1=6))
    add(extra, "Trim", C.ellipsoid_shell(ctr, r + Vector((0.002, 0.002, 0.002)), 6, 11, 0.004, n_az=24, n_el=1))
    for sx in (1, -1):
        add(extra, "Guard_Plate", NG.head_ring(h, z0 + 0.005, h.mouth + 0.01, 0.026, 0.007, a0=sx * 60 - 22, a1=sx * 60 + 22, n=5))
    add(extra, "Guard_Plate_Dark", NG.box(Vector((h.cx, h.front(h.eye) - 0.03, h.eye - 0.01)), (0.016, 0.012, 0.075)))
    publish(rig, A_["headgear"][2], "headwear", A_["headgear"][1], "frontier_guard", build("guard_head", {}, extra), "")
    # duty belt: webbing, a plate buckle, ammo pouches and a radio
    groups, pts, cen, zb = belt_ring(rig, "Guard_Webbing", width=0.05)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    add(groups, "Guard_Plate", NG.box(p, (0.07, 0.012, 0.05), NG.tangent_rot(d)))
    add(groups, "Guard_Stripe", NG.box(p + d * 0.007, (0.035, 0.004, 0.012), NG.tangent_rot(d)))
    add(groups, "Trim", NG.box(p + d * 0.007 + Vector((0, 0, 0.018)), (0.05, 0.004, 0.006), NG.tangent_rot(d)))
    for i, ang in enumerate((-85, -110, 85, 110, 155, 180, 205)):
        p, d = on_belt(pts, cen, zb - 0.01, ang, 0.029)
        add(groups, "Guard_Padding_Dark" if i % 2 else "Guard_Webbing", NG.box(p, (0.05, 0.018, 0.06), NG.tangent_rot(d)))
    publish(rig, A_["belt"][2], "waist", A_["belt"][1], "frontier_guard", build("guard_waist", {}, groups), "bone:Hips")


# ---------------------------------------------------------------- cinder rats

def cinder_rat(rig, h, F):
    A_ = F["armor"]
    rough = BC.ragged(41)
    fr = BC.BODY[rig.body].fr
    groups, surf, (a, b) = torso_shells(rig, "Rat_Scrap", 0.0, 0.011, 0.017, under="Rat_Cloth", under_sleeve=0.45,
                                        notch=lambda v: rough(v) * 0.6)
    extra = {}
    diagonal(surf, a, b, 0.9, 0.42, -50, 10, 6, "Rat_Paint", extra, lift=0.0, thick=0.003)       # war stripes
    diagonal(surf, a, b, 0.84, 0.38, -30, 30, 4, "Rat_Paint_Black", extra, lift=0.0, thick=0.0035)
    diagonal(surf, a, b, 0.9, 0.5, 30, 55, 5, "Rat_Paint", extra, lift=0.0, thick=0.003)
    fplate(surf, a, b, 0.55, 0.78, 150, 210, extra, "Rat_Scrap", bolt="Rat_Spike", lift=0.006, seed=5)
    add(extra, "Rat_Spike", spikes(surf, a, b, [0.85, 0.7], [165, 195], 0.012, 0.012, 0.07, bend=UP * 0.8))    # back spikes
    for t, ang in ((0.62, -60), (0.45, 50)):
        add(extra, "Cinder_Glow", C.slab(surf, a, b, t, t + 0.04, ang, ang + 12, 0.0015, 0.002, nt=1, na=1))    # ember seams
    add(extra, "Trim", C.band(surf, a, b, 0.3, 0.025, 0.003, 0.004))
    publish(rig, A_["chestplate"][2], "torso", A_["chestplate"][1], "cinder_rat",
            build("cinder_torso", BC.dress(rig, "torso", groups, extra), extra))
    groups, surf = legs_shells(rig, "Rat_Cloth", "Rat_Paint_Black")
    add(groups, "Rat_Paint", BC.leg_bands(rig, (0.3, 0.62), 0.0105, 0.0125, width=0.008))
    extra = {}
    for i, side in enumerate((".L", ".R")):
        ll = BC.limb(rig, "LowerLeg", side)
        fplate(surf, ll[0], ll[1], -0.03, 0.15, -40, 40, extra, "Rat_Scrap", bolt="Rat_Spike", lift=0.008, seed=7 + i)
        add(extra, "Rat_Spike", spikes(surf, ll[0], ll[1], [0.04], [0], 0.016, 0.014, 0.07, bend=UP * 0.3))      # spiked knee
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.55, 0.015, 0.003, 0.004))
    publish(rig, A_["legs"][2], "legs", A_["legs"][1], "cinder_rat", build("cinder_legs", BC.dress(rig, "legs", groups, extra), extra))
    groups, surf = boot_shells(rig, "Rat_Scrap", shaft_t=0.55)
    extra = {}
    for side in (".L", ".R"):
        fa = BC.foot_axis(rig, side)
        add(extra, "Rat_Spike", spikes(surf, fa[0], fa[1], [0.95], [0], 0.004, 0.012, 0.05, front=UP, bend=UP * 0.4))   # toe spike
        ll = BC.limb(rig, "LowerLeg", side)
        add(extra, "Rat_Paint", C.band(surf, ll[0], ll[1], 0.75, 0.025, 0.003, 0.003))
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.86, 0.015, 0.003, 0.004))
    publish(rig, A_["boots"][2], "feet", A_["boots"][1], "cinder_rat", build("cinder_feet", BC.dress(rig, "feet", groups, extra), extra))
    groups, surf = glove_shells(rig, "Rat_Paint_Black")
    extra = {}
    arms = BC.BODY[rig.body].slot_polys("torso")
    for i, side in enumerate((".L", ".R")):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        add(extra, "Rat_Cloth", C.band(C.Surface(arms), la0, la1, 0.91, 0.065, 0.006, 0.005))
        add(extra, "Trim", C.band(C.Surface(arms), la0, la1, 0.87, 0.01, 0.011, 0.003))
        top = C.angle_of(h0, h1, UP)
        add(extra, "Rat_Spike", spikes(surf, h0, h1, [0.78], [top - 20, top + 20], 0.003, 0.007, 0.03, bend=(h1 - h0).normalized() * 0.4))
        add(extra, "Rat_Paint", C.slab(surf, h0, h1, 0.4, 0.55, top - 30, top + 30, 0.0012, 0.002, nt=1, na=2))
    publish(rig, A_["gloves"][2], "hands", A_["gloves"][1], "cinder_rat", build("cinder_hands", groups, extra))
    surf = shoulder_surface(rig)
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        fplate(surf, s0, u1, 0.26, 0.7, top - 80, top + 80, extra, "Rat_Scrap", bolt="Rat_Spike", lift=0.022, thick=0.008, seed=30 + i)
        add(extra, "Rat_Paint", C.slab(surf, s0, u1, 0.5, 0.58, top - 75, top + 75, 0.031, 0.003, nt=1, na=4))
        out = Vector((1 if side == ".L" else -1, 0, 0))
        add(extra, "Rat_Spike", spikes(surf, s0, u1, [0.34, 0.5], [top - 35, top, top + 35], 0.03, 0.024, 0.16, bend=UP * 0.7 + out * 0.45))
        add(extra, "Strap", C.band(surf, u0, u1, 0.62, 0.03, 0.006, 0.004))
    publish(rig, A_["shoulders"][2], "shoulders", A_["shoulders"][1], "cinder_rat", build("cinder_shoulders", {}, extra), "upper_arms")
    # crest helm: a charred pot, a crest of spikes front to back, a striped face guard under the eyes
    z0, ctr, r = helmet_dims(h, 0.02)
    extra = {"Rat_Scrap": C.ellipsoid_shell(ctr, r, 0, 90, 0.008, n_az=20, n_el=5)}
    add(extra, "Rat_Paint", C.ellipsoid_shell(ctr, r + Vector((0.003, 0.003, 0.003)), 20, 90, 0.003, n_az=2, n_el=5, az0=-8, az1=8))
    add(extra, "Trim", C.ellipsoid_shell(ctr, r + Vector((0.004, 0.004, 0.0)), -1, 6, 0.005, n_az=20, n_el=1))
    for k in range(5):
        el = math.radians(35 + 12 * k)
        az = math.radians(0 + (k - 2) * 0.0)
        pz = 60 - 25 * (k - 2)
        a_, e_ = math.radians(-50 + 50 * k), math.radians(70 - abs(k - 2) * 12)
        dvec = Vector((0.0, -math.cos(a_) * math.cos(e_), math.sin(e_)))
        p = ctr + Vector((0, dvec.y * r.y, dvec.z * r.z))
        add(extra, "Rat_Spike", cone(p, dvec, 0.018, 0.12 if k == 2 else 0.085, bend=Vector((0, 0.4, 0.3))))
    add(extra, "Rat_Paint_Black", NG.head_ring(h, h.eye - 0.02, h.mouth - 0.015, 0.03, 0.006, a0=-70, a1=70, n=14))
    add(extra, "Cinder_Glow", NG.head_ring(h, h.eye - 0.04, h.eye - 0.046, 0.0365, 0.002, a0=-50, a1=50, n=10))
    publish(rig, A_["headgear"][2], "headwear", A_["headgear"][1], "cinder_rat", build("cinder_head", {}, extra), "")
    # trophy belt: a chain-wrapped belt, a skull-ish plate buckle, hanging tags and drone bits
    groups, pts, cen, zb = belt_ring(rig, "Rat_Paint_Black", width=0.045)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    rot = NG.tangent_rot(d)
    add(groups, "Rat_Scrap", NG.box(p, (0.07, 0.012, 0.06), rot))
    add(groups, "Rat_Paint", NG.box(p + d * 0.007, (0.04, 0.004, 0.012), rot))
    add(groups, "Cinder_Glow", NG.box(p + d * 0.008 + rot @ Vector((0, 0, 0.016)), (0.03, 0.003, 0.006), rot))
    add(groups, "Trim", NG.box(p + d * 0.007 - rot @ Vector((0, 0, 0.02)), (0.05, 0.004, 0.006), rot))
    for i, ang in enumerate((-50, -100, 50, 100, 140, 220)):
        p, d = on_belt(pts, cen, zb - 0.05, ang, 0.038)
        add(groups, "Rat_Spike" if i % 2 else "Rat_Scrap", NG.box(p, (0.02, 0.006, 0.07 + 0.01 * (i % 3)), NG.tangent_rot(d)))
    publish(rig, A_["belt"][2], "waist", A_["belt"][1], "cinder_rat", build("cinder_waist", {}, groups), "bone:Hips")


# ---------------------------------------------------------------- kessler containment

def kessler_containment(rig, h, F):
    A_ = F["armor"]
    body = BC.BODY[rig.body]
    fr = body.fr
    # the cuirass: a smooth plate shell over a dark undersuit, dark side panels, an amber stripe, glowing lines
    groups, surf, (a, b) = torso_shells(rig, "Kes_Grey", 0.0, 0.012, 0.02, under="Kes_Suit", under_sleeve=1.85)
    extra = {}
    for ang0, ang1 in ((60, 120), (-120, -60)):
        add(extra, "Kes_Grey_Dark", C.slab(surf, a, b, 0.2, 0.86, ang0, ang1, 0.001, 0.004, nt=3, na=2))
    add(extra, "Kes_Amber", C.slab(surf, a, b, 0.5, 0.56, -55, 55, 0.001, 0.003, nt=1, na=5))
    for ang in (-24, 24):
        add(extra, "Kes_Glow", C.slab(surf, a, b, 0.6, 0.9, ang - 2, ang + 2, 0.001, 0.002, nt=2, na=1))
    add(extra, "Kes_Glow", C.slab(surf, a, b, 0.7, 0.88, 178, 182, 0.001, 0.002, nt=2, na=1))
    add(extra, "Trim", C.band(surf, a, b, 0.985, 0.025, 0.003, 0.005))
    publish(rig, A_["chestplate"][2], "torso", A_["chestplate"][1], "kessler_containment",
            build("kessler_torso", BC.dress(rig, "torso", groups, extra), extra))
    groups, surf = legs_shells(rig, "Kes_Suit", "Kes_Grey_Dark")
    extra = {}
    for i, side in enumerate((".L", ".R")):
        ul = BC.limb(rig, "UpperLeg", side)
        ll = BC.limb(rig, "LowerLeg", side)
        add(extra, "Kes_Grey", C.slab(surf, ul[0], ul[1], 0.25, 0.8, -50, 50, 0.004, 0.008, nt=3, na=3))
        add(extra, "Kes_Grey", C.slab(surf, ll[0], ll[1], 0.05, 0.65, -45, 45, 0.004, 0.008, nt=3, na=3))
        add(extra, "Kes_Glow", C.slab(surf, ll[0], ll[1], 0.12, 0.55, -2, 2, 0.012, 0.002, nt=2, na=1))
        add(extra, "Kes_Amber", C.slab(surf, ul[0], ul[1], 0.62, 0.66, -48, 48, 0.012, 0.002, nt=1, na=3))
        add(extra, "Trim", C.slab(surf, ll[0], ll[1], 0.6, 0.65, -44, 44, 0.012, 0.002, nt=1, na=3))
    publish(rig, A_["legs"][2], "legs", A_["legs"][1], "kessler_containment", build("kessler_legs", BC.dress(rig, "legs", groups, extra), extra))
    groups, surf = boot_shells(rig, "Kes_Grey", shaft_t=0.62, outer=0.011)
    extra = {}
    for side in (".L", ".R"):
        ll = BC.limb(rig, "LowerLeg", side)
        add(extra, "Kes_Grey_Dark", C.band(surf, ll[0], ll[1], 0.85, 0.03, 0.002, 0.004))
        add(extra, "Kes_Glow", C.band(surf, ll[0], ll[1], 0.8, 0.006, 0.002, 0.002))
        fa = BC.foot_axis(rig, side)
        add(extra, "Trim", C.band(surf, fa[0], fa[1], 0.35, 0.015, 0.002, 0.004, front=UP))
    publish(rig, A_["boots"][2], "feet", A_["boots"][1], "kessler_containment", build("kessler_feet", BC.dress(rig, "feet", groups, extra), extra))
    groups, surf = glove_shells(rig, "Kes_Suit")
    extra = {}
    arms = body.slot_polys("torso")
    for i, side in enumerate((".L", ".R")):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        add(extra, "Kes_Grey", C.band(C.Surface(arms), la0, la1, 0.91, 0.065, 0.006, 0.006))
        add(extra, "Kes_Glow", C.band(C.Surface(arms), la0, la1, 0.9, 0.006, 0.013, 0.002))
        add(extra, "Trim", C.band(C.Surface(arms), la0, la1, 0.87, 0.01, 0.013, 0.002))
        top = C.angle_of(h0, h1, UP)
        add(extra, "Kes_Grey", C.slab(surf, h0, h1, 0.45, 0.9, top - 35, top + 35, 0.002, 0.004, nt=2, na=2))
    publish(rig, A_["gloves"][2], "hands", A_["gloves"][1], "kessler_containment", build("kessler_hands", groups, extra))
    surf = shoulder_surface(rig)
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        add(extra, "Kes_Grey", C.slab(surf, s0, u1, 0.3, 0.66, top - 62, top + 62, 0.02, 0.006, nt=3, na=4))
        add(extra, "Kes_Grey_Dark", C.slab(surf, s0, u1, 0.6, 0.72, top - 55, top + 55, 0.016, 0.005, nt=1, na=4))
        add(extra, "Kes_Glow", C.slab(surf, s0, u1, 0.45, 0.48, top - 58, top + 58, 0.0265, 0.002, nt=1, na=4))
        add(extra, "Trim", C.slab(surf, s0, u1, 0.3, 0.34, top - 60, top + 60, 0.0265, 0.002, nt=1, na=4))
    publish(rig, A_["shoulders"][2], "shoulders", A_["shoulders"][1], "kessler_containment", build("kessler_shoulders", {}, extra), "upper_arms")
    # visor helm: a full smooth helmet down past the ears, a glowing amber visor band, a dark chin guard, a crest line
    z0, ctr, r = helmet_dims(h, 0.026)
    extra = {"Kes_Grey": C.ellipsoid_shell(ctr, r, 0, 90, 0.008, n_az=28, n_el=7)}
    add(extra, "Kes_Grey", NG.head_ring(h, z0 + 0.006, h.mouth - 0.01, 0.026, 0.008, a0=62, a1=298, n=26))     # the skirt
    add(extra, "Kes_Grey_Dark", NG.head_ring(h, z0 - 0.004, h.mouth - 0.02, 0.028, 0.006, a0=-62, a1=62, n=16))
    add(extra, "Kes_Glow", NG.head_ring(h, h.eye + 0.012, h.eye - 0.012, 0.0345, 0.003, a0=-58, a1=58, n=16))
    add(extra, "Kes_Amber", C.ellipsoid_shell(ctr, r + Vector((0.003, 0.003, 0.003)), 25, 88, 0.004, n_az=2, n_el=5, az0=-5, az1=5))
    add(extra, "Trim", NG.head_ring(h, h.mouth + 0.004, h.mouth - 0.006, 0.0345, 0.003, a0=66, a1=294, n=22))
    publish(rig, A_["headgear"][2], "headwear", A_["headgear"][1], "kessler_containment", build("kessler_head", {}, extra), "")
    groups, pts, cen, zb = belt_ring(rig, "Kes_Grey_Dark", width=0.045)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    rot = NG.tangent_rot(d)
    add(groups, "Kes_Grey", NG.box(p, (0.08, 0.012, 0.05), rot))
    add(groups, "Kes_Glow", NG.box(p + d * 0.007, (0.05, 0.003, 0.008), rot))
    add(groups, "Trim", NG.box(p + d * 0.007 - rot @ Vector((0, 0, 0.017)), (0.06, 0.004, 0.006), rot))
    for i, ang in enumerate((-95, 95, 155, 205)):
        p, d = on_belt(pts, cen, zb - 0.006, ang, 0.029)
        add(groups, "Kes_Grey", NG.box(p, (0.06, 0.018, 0.055), NG.tangent_rot(d)))
        add(groups, "Kes_Amber", NG.box(p + d * 0.0095, (0.04, 0.003, 0.008), NG.tangent_rot(d)))
    publish(rig, A_["belt"][2], "waist", A_["belt"][1], "kessler_containment", build("kessler_waist", {}, groups), "bone:Hips")


# ---------------------------------------------------------------- brood chitin

def scales(surf, a, b, rows, angs, mat, groups, lift0=0.004, step=0.003, thick=0.006, front=FRONT, seed=0):
    """Overlapping plates: rows (t0, t1) bottom to top, each a little prouder, split at the angles `angs`."""
    for i, (t0, t1) in enumerate(rows):
        for j in range(len(angs) - 1):
            off = (angs[j + 1] - angs[j]) * 0.5 * (i % 2)
            add(groups, mat, C.slab(surf, a, b, t0, t1, angs[j] + off - 3, angs[j + 1] + off + 3, lift0 + step * (len(rows) - i), thick,
                                    nt=2, na=2, front=front, wobble=0.003, seed=seed + 10 * i + j))


def brood_chitin(rig, h, F):
    A_ = F["armor"]
    body = BC.BODY[rig.body]
    groups, surf, (a, b) = torso_shells(rig, "Chitin_Dark", 0.0, 0.01, 0.015, under="Sinew", under_sleeve=0.9)
    extra = {}
    scales(surf, a, b, [(0.25, 0.42), (0.4, 0.58), (0.56, 0.75), (0.72, 0.92)], [-80, -40, 0, 40, 80], "Chitin", extra, seed=1)
    scales(surf, a, b, [(0.3, 0.55), (0.52, 0.8)], [120, 160, 200, 240], "Chitin", extra, seed=40)
    for t in (0.42, 0.58, 0.75):
        add(extra, "Biolum", C.slab(surf, a, b, t - 0.008, t + 0.004, -78, 78, 0.0055, 0.0015, nt=1, na=6))
    add(extra, "Resin", C.slab(surf, a, b, 0.86, 0.95, -18, 18, 0.02, 0.01, nt=2, na=2))
    add(extra, "Chitin_Spine", spikes(surf, a, b, [0.88, 0.72, 0.56], [180], 0.016, 0.014, 0.07, bend=UP * 0.9))     # spine ridges
    add(extra, "Trim", C.band(surf, a, b, 0.22, 0.02, 0.003, 0.004))
    publish(rig, A_["chestplate"][2], "torso", A_["chestplate"][1], "brood_chitin",
            build("chitin_torso", BC.dress(rig, "torso", groups, extra), extra))
    groups, surf = legs_shells(rig, "Chitin_Dark", "Sinew")
    extra = {}
    for i, side in enumerate((".L", ".R")):
        ll = BC.limb(rig, "LowerLeg", side)
        ul = BC.limb(rig, "UpperLeg", side)
        for t0, t1 in ((0.44, 0.62), (0.24, 0.41), (0.04, 0.21)):
            add(extra, "Chitin", C.slab(surf, ll[0], ll[1], t0, t1, -42, 42, 0.006, 0.006, nt=2, na=3))
        for t0, t1 in ((0.58, 0.8), (0.33, 0.55)):
            add(extra, "Chitin", C.slab(surf, ul[0], ul[1], t0, t1, -45, 45, 0.006, 0.006, nt=2, na=3))
        add(extra, "Resin", C.slab(surf, ll[0], ll[1], -0.02, 0.06, -20, 20, 0.022, 0.01, nt=1, na=2))
        add(extra, "Biolum", C.slab(surf, ll[0], ll[1], 0.24, 0.5, -1.5, 1.5, 0.017, 0.0015, nt=2, na=1))
    add(groups, "Trim", BC.leg_bands(rig, (0.88,), 0.011, 0.014, width=0.006))     # (a leg-surface shell: a band cast round the thigh bridges to the other)
    publish(rig, A_["legs"][2], "legs", A_["legs"][1], "brood_chitin", build("chitin_legs", BC.dress(rig, "legs", groups, extra), extra))
    groups, surf = boot_shells(rig, "Chitin_Dark", shaft_t=0.6)
    extra = {}
    for side in (".L", ".R"):
        fa = BC.foot_axis(rig, side)
        top = C.angle_of(fa[0], fa[1], UP, front=UP)
        scales(surf, fa[0], fa[1], [(0.75, 0.98), (0.52, 0.78)], [top - 50, top, top + 50], "Chitin", extra, front=UP, seed=140)
        add(extra, "Chitin_Spine", spikes(surf, fa[0], fa[1], [0.96], [top], 0.004, 0.01, 0.045, front=UP, bend=-UP * 0.3))    # a claw toe
        ll = BC.limb(rig, "LowerLeg", side)
        add(extra, "Biolum", C.band(surf, ll[0], ll[1], 0.84, 0.005, 0.002, 0.002))
        add(extra, "Trim", C.band(surf, ll[0], ll[1], 0.9, 0.012, 0.002, 0.004))
    publish(rig, A_["boots"][2], "feet", A_["boots"][1], "brood_chitin", build("chitin_feet", BC.dress(rig, "feet", groups, extra), extra))
    groups, surf = glove_shells(rig, "Chitin_Dark")
    extra = {}
    arms = body.slot_polys("torso")
    for i, side in enumerate((".L", ".R")):
        h0, h1 = rig.bones["Hand" + side]
        la0, la1 = rig.bones["LowerArm" + side]
        top = C.angle_of(h0, h1, UP)
        scales(surf, h0, h1, [(0.62, 0.95), (0.35, 0.66)], [top - 40, top, top + 40], "Chitin", extra, lift0=0.002, step=0.002, thick=0.004, seed=160 + i)
        add(extra, "Resin", C.band(C.Surface(arms), la0, la1, 0.9, 0.06, 0.005, 0.005))
        add(extra, "Biolum", C.band(C.Surface(arms), la0, la1, 0.87, 0.005, 0.01, 0.002))
        add(extra, "Trim", C.band(C.Surface(arms), la0, la1, 0.95, 0.008, 0.01, 0.002))
    publish(rig, A_["gloves"][2], "hands", A_["gloves"][1], "brood_chitin", build("chitin_hands", groups, extra))
    # the mantle: three overlapping plates down each shoulder, hooked spines sweeping back
    surf = shoulder_surface(rig)
    extra = {}
    for i, side in enumerate((".L", ".R")):
        u0, u1 = rig.bones["UpperArm" + side]
        s0 = rig.bones["Shoulder" + side][0]
        top = C.angle_of(u0, u1, UP)
        for k, (t0, t1) in enumerate(((0.22, 0.48), (0.4, 0.64), (0.56, 0.8))):
            add(extra, "Chitin", C.slab(surf, s0, u1, t0, t1, top - 78 + 6 * k, top + 78 - 6 * k, 0.03 - 0.005 * k, 0.008, nt=2, na=4,
                                        wobble=0.004, seed=200 + 3 * i + k))
            add(extra, "Biolum", C.slab(surf, s0, u1, t1 - 0.03, t1 - 0.015, top - 70, top + 70, 0.038 - 0.005 * k, 0.0015, nt=1, na=4))
        back = Vector((0, 1, 0.9))
        add(extra, "Chitin_Spine", spikes(surf, s0, u1, [0.3], [top - 30, top + 10], 0.034, 0.016, 0.1, bend=back))
        add(extra, "Resin", C.slab(surf, s0, u1, 0.78, 0.84, top - 60, top + 60, 0.02, 0.005, nt=1, na=3))
        add(extra, "Trim", C.slab(surf, s0, u1, 0.22, 0.25, top - 75, top + 75, 0.039, 0.002, nt=1, na=4))
    publish(rig, A_["shoulders"][2], "shoulders", A_["shoulders"][1], "brood_chitin", build("chitin_shoulders", {}, extra), "upper_arms")
    # the crown: overlapping plates over the head, two horns sweeping back, glowing seams
    z0, ctr, r = helmet_dims(h, 0.02)
    extra = {}
    for k, (e0, e1) in enumerate(((0, 32), (24, 60), (52, 90))):
        add(extra, "Chitin", C.ellipsoid_shell(ctr, r + Vector((0.008, 0.008, 0.008)) * (2 - k), e0, e1, 0.007, n_az=20, n_el=3))
        add(extra, "Biolum", C.ellipsoid_shell(ctr, r + Vector((0.008, 0.008, 0.008)) * (2 - k) + Vector((0.001, 0.001, 0.001)), e1 - 4, e1 - 2,
                                               0.002, n_az=20, n_el=1))
    for sx in (1, -1):
        base = ctr + Vector((sx * r.x * 0.62, -r.y * 0.25, r.z * 0.62))
        pts = [base + Vector((sx * 0.02 * k, 0.05 * k, 0.045 * k - 0.006 * k * k)) for k in range(6)]
        add(extra, "Chitin_Spine", A.tube(pts, [0.022 - 0.0038 * k for k in range(6)], sides=7, cap_ends=True))
    add(extra, "Resin", C.ellipsoid_shell(ctr, r + Vector((0.02, 0.02, 0.02)), 4, 14, 0.006, n_az=3, n_el=1, az0=-12, az1=12))
    add(extra, "Trim", C.ellipsoid_shell(ctr, r + Vector((0.017, 0.017, 0.0)), -1, 3, 0.004, n_az=20, n_el=1))
    publish(rig, A_["headgear"][2], "headwear", A_["headgear"][1], "brood_chitin", build("chitin_head", {}, extra), "")
    groups, pts, cen, zb = belt_ring(rig, "Sinew", width=0.05)
    p, d = on_belt(pts, cen, zb, 0, 0.032)
    rot = NG.tangent_rot(d)
    add(groups, "Resin", NG.box(p, (0.065, 0.016, 0.055), rot))
    add(groups, "Biolum", NG.box(p + d * 0.009, (0.025, 0.004, 0.025), rot))
    add(groups, "Trim", NG.box(p + d * 0.009 - rot @ Vector((0, 0, 0.022)), (0.05, 0.004, 0.006), rot))
    for i, ang in enumerate((-40, -80, -120, 40, 80, 120, 180)):
        p, d = on_belt(pts, cen, zb, ang, 0.033)
        add(groups, "Chitin", NG.box(p, (0.055, 0.01, 0.055), NG.tangent_rot(d)))
    publish(rig, A_["belt"][2], "waist", A_["belt"][1], "brood_chitin", build("chitin_waist", {}, groups), "bone:Hips")


BUILDERS = {"scrap": scrap, "salvager": salvager, "frontier_guard": frontier_guard, "cinder_rat": cinder_rat,
            "kessler_containment": kessler_containment, "brood_chitin": brood_chitin}


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            pieces.update(json.load(f).get("pieces", {}))
    for body in ("masculine", "feminine"):
        BC.BODY[body] = BL.Body(BL.Frame(body))          # (resets the scene)
        rig = C.Rig(body)
        rig.part("Casual", "Body")
        h = NG.Head(body, FACES[body], body[0] + "_hair_buzz")
        for fam, fn in BUILDERS.items():
            if only and fam not in only:
                continue
            for k in [k for k, v in pieces.items() if v.get("set") == fam and v.get("body") == body]:
                del pieces[k]
            fn(rig, h, FAMILIES[fam])
    with open(MANIFEST, "w") as f:
        json.dump({"_about": "Gear family pieces built by tools/blender/gear/build_families.py (pack character space); "
                   "tools/convert_clothing_parts.gd skins them with the clothing library's (class gear).", "pieces": pieces},
                  f, indent="\t", sort_keys=True)
    print("[families] %d pieces -> %s" % (len(pieces), MANIFEST))


main()
