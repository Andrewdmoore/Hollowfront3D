## NPC gear: every named NPC's own garments and rigid accessories, built on that NPC's frame like the clothing library
## (build_clothing.py: pack character space, metres, +Z up, facing -Y, T-pose rest) -- assets/gear/npc/<body>/<id>.glb +
## assets/gear/npc/manifest.json. tools/convert_clothing_parts.gd skins them into character parts of class "npc_gear"
## (never player loot: no catalog item, the creator never offers them):
##   garments     jackets, coats, vests, shirts, aprons, trousers: made from the frame's own body surface
##                (build_clothing.thick_shell: closed, double-sided, pinned to the body vertices) -- weights from the
##                body, like the starter sets; slots torso / legs
##   accessories  rigid pieces on one humanoid bone (weights_from "bone:<Bone>", the SkeletonProfileHumanoid name), so
##                they ride that bone on any body with the profile: headsets, caps, visors, goggles, buns (Head), belts,
##                holsters, pouches, ladles, coat tails, aprons (Hips), slung rifles, rods, backpacks, towels
##                (UpperChest), pauldrons (LeftShoulder), a tablet (LeftHand); coat tails and aprons are skirts
##                ("skirt:Hips": on the Hips at the waistband, following the legs towards the hem); slot "accessory" (CharacterAppearance
##                accessories). Head pieces are fitted to the NPC's own face and hair (their GLBs in
##                assets/gear/appearance/), body pieces to the frame's body (support distances round its cross-sections)
## Materials are fixed colours by name (the clothing roles still apply: Skin*, Hair* takes the hair colour -- the bun --,
## Trim, Patch); a few glow (screens, lenses, a lantern).
## Run (the packs must be in assets/packs/):
##   blender -b --factory-startup --python tools/blender/gear/build_npc_gear.py [-- <npc> ...]
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/convert_clothing_parts.gd
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector
import gear_lib as G
import appearance_lib as A
import clothing_lib as C
import base_body_lib as BL
import build_clothing as BC

NPC_DIR = os.path.join(G.GEAR_DIR, "npc")
MANIFEST = os.path.join(NPC_DIR, "manifest.json")
UP = Vector((0, 0, 1))

## NPC gear colours: name -> (base colour sRGB, roughness, metallic)
C.MATERIALS.update({
    # Mira: technician
    "Tech_Jacket": ((0.24, 0.35, 0.4), 0.85, 0.0), "Tech_Jacket_Dark": ((0.14, 0.19, 0.22), 0.85, 0.0),
    "HiVis": ((0.95, 0.62, 0.12), 0.6, 0.0), "Work_Trousers": ((0.2, 0.21, 0.24), 0.9, 0.0),
    "Tool_Belt": ((0.32, 0.22, 0.13), 0.7, 0.0), "Tool_Steel": ((0.55, 0.56, 0.58), 0.35, 0.85),
    "Headset": ((0.12, 0.12, 0.13), 0.5, 0.2), "Tablet": ((0.2, 0.21, 0.22), 0.5, 0.4),
    # Kael: warden
    "Warden_Coat": ((0.27, 0.24, 0.18), 0.8, 0.0), "Warden_Leather": ((0.2, 0.14, 0.1), 0.65, 0.0),
    "Armor_Plate": ((0.3, 0.31, 0.32), 0.45, 0.75), "Armor_Dark": ((0.16, 0.17, 0.18), 0.5, 0.7),
    "Warden_Trousers": ((0.18, 0.18, 0.16), 0.9, 0.0), "Gun_Metal": ((0.12, 0.12, 0.13), 0.4, 0.8),
    # Iri: field medic
    "Medic_Coat": ((0.8, 0.82, 0.76), 0.85, 0.0), "Medic_Coat_Dark": ((0.2, 0.36, 0.3), 0.85, 0.0),
    "Medic_Cross": ((0.16, 0.62, 0.3), 0.7, 0.0), "Scrub_Trousers": ((0.18, 0.3, 0.3), 0.9, 0.0),
    "Med_Pouch": ((0.3, 0.32, 0.27), 0.8, 0.0),
    # Cyrus: recon marksman
    "Recon_Shirt": ((0.26, 0.29, 0.24), 0.88, 0.0), "Webbing": ((0.36, 0.33, 0.24), 0.85, 0.0),
    "Recon_Trousers": ((0.45, 0.4, 0.3), 0.9, 0.0), "Rifle_Wood": ((0.36, 0.22, 0.12), 0.6, 0.0),
    # Pip: old fisherman
    "Pip_Shirt": ((0.33, 0.4, 0.5), 0.9, 0.0), "Fishing_Vest": ((0.48, 0.46, 0.3), 0.92, 0.0),
    "Vest_Pocket": ((0.4, 0.38, 0.24), 0.92, 0.0), "Pip_Trousers": ((0.32, 0.25, 0.17), 0.92, 0.0),
    "Cap_Canvas": ((0.55, 0.24, 0.16), 0.95, 0.0), "Lure_Red": ((0.85, 0.15, 0.1), 0.4, 0.2),
    "Lure_Yellow": ((0.95, 0.78, 0.15), 0.4, 0.2), "Lure_Blue": ((0.15, 0.45, 0.85), 0.4, 0.3),
    "Rod_Carbon": ((0.1, 0.1, 0.1), 0.4, 0.3), "Cork": ((0.62, 0.48, 0.3), 0.9, 0.0),
    # Tamsin: cook
    "Cook_Blouse": ((0.62, 0.42, 0.42), 0.9, 0.0), "Apron": ((0.86, 0.83, 0.75), 0.92, 0.0),
    "Apron_Stain": ((0.6, 0.48, 0.34), 0.95, 0.0), "Cook_Trousers": ((0.27, 0.22, 0.2), 0.9, 0.0),
    "Ladle_Steel": ((0.7, 0.7, 0.72), 0.3, 0.9), "Hair_Bun": ((0.5, 0.5, 0.5), 0.85, 0.0), "Hairpin": ((0.25, 0.16, 0.1), 0.6, 0.0),
    # Hollis: barkeep
    "Bar_Shirt": ((0.82, 0.8, 0.74), 0.9, 0.0), "Bar_Vest": ((0.3, 0.11, 0.1), 0.8, 0.0),
    "Button_Brass": ((0.75, 0.58, 0.25), 0.35, 0.9), "Bar_Trousers": ((0.14, 0.14, 0.15), 0.9, 0.0),
    "Towel": ((0.88, 0.86, 0.8), 0.95, 0.0), "Bar_Apron": ((0.11, 0.1, 0.1), 0.85, 0.0), "Towel_Stripe": ((0.25, 0.4, 0.55), 0.95, 0.0),
    # Sol: trader
    "Trader_Coat": ((0.55, 0.3, 0.16), 0.88, 0.0), "Trader_Scarf": ((0.15, 0.45, 0.45), 0.92, 0.0),
    "Trader_Sash": ((0.78, 0.6, 0.2), 0.9, 0.0), "Trader_Shirt": ((0.6, 0.55, 0.45), 0.9, 0.0),
    "Trader_Trousers": ((0.26, 0.2, 0.15), 0.92, 0.0), "Pack_Canvas": ((0.45, 0.4, 0.3), 0.92, 0.0),
    "Pack_Frame": ((0.3, 0.22, 0.14), 0.7, 0.0), "Brass": ((0.72, 0.52, 0.22), 0.35, 0.85),
    "Copper": ((0.62, 0.32, 0.18), 0.4, 0.85), "Rug_Red": ((0.6, 0.15, 0.12), 0.95, 0.0),
    "Rug_Blue": ((0.18, 0.28, 0.5), 0.95, 0.0), "Goggle_Lens": ((0.12, 0.2, 0.18), 0.1, 0.6),
    # Pip v2: coolant tech
    "Coverall": ((0.2, 0.38, 0.42), 0.88, 0.0), "Coverall_Dark": ((0.11, 0.2, 0.22), 0.85, 0.0),
    "Coverall_Patch": ((0.5, 0.36, 0.2), 0.92, 0.0), "Name_Tape": ((0.85, 0.83, 0.76), 0.9, 0.0),
    "Rebreather": ((0.1, 0.1, 0.11), 0.6, 0.1), "Filter_Teal": ((0.16, 0.5, 0.5), 0.5, 0.4),
    "Goggle_Frame": ((0.16, 0.15, 0.14), 0.5, 0.5), "Harness": ((0.25, 0.2, 0.14), 0.75, 0.0),
    "Gauge_Face": ((0.85, 0.85, 0.8), 0.4, 0.0), "Line_Coil": ((0.55, 0.85, 0.75), 0.6, 0.0),
    # Ashfall Security
    "Sec_Suit": ((0.14, 0.17, 0.21), 0.85, 0.0), "Sec_Suit_Dark": ((0.09, 0.1, 0.12), 0.85, 0.0),
    "Sec_Plate": ((0.42, 0.45, 0.48), 0.45, 0.7), "Sec_Plate_Dark": ((0.2, 0.22, 0.25), 0.5, 0.65),
    "Sec_Stripe": ((0.95, 0.6, 0.12), 0.55, 0.0),
    # Kassius
    "Kassius_Coat": ((0.3, 0.17, 0.12), 0.9, 0.0), "Kassius_Coat_Dark": ((0.16, 0.09, 0.07), 0.88, 0.0),
    "Kassius_Patch": ((0.36, 0.33, 0.24), 0.92, 0.0), "Kassius_Shirt": ((0.17, 0.17, 0.18), 0.9, 0.0),
    "Kassius_Trousers": ((0.15, 0.14, 0.13), 0.92, 0.0), "Harness_Leather": ((0.18, 0.12, 0.08), 0.7, 0.0),
    "Cable_Black": ((0.05, 0.05, 0.05), 0.55, 0.0), "Cable_Red": ((0.5, 0.08, 0.06), 0.55, 0.0),
    "Hair_Mane": ((0.5, 0.5, 0.5), 0.85, 0.0),
})
## Glowing materials: name -> (sRGB colour, emission energy)
GLOWS = {"Screen_Cyan": ((0.3, 0.85, 0.95), 2.2), "Lens_Red": ((1.0, 0.18, 0.12), 3.0), "Led_Green": ((0.3, 1.0, 0.4), 3.0),
         "Goggle_Tint": ((0.35, 0.75, 0.3), 0.6), "Sec_Visor": ((0.32, 0.2, 0.06), 0.35), "Visor_Amber": ((1.0, 0.62, 0.2), 2.5),
         "Lantern_Amber": ((1.0, 0.65, 0.25), 2.5), "Scope_Lens": ((0.45, 0.8, 1.0), 1.5)}

pieces = {}


def build(name, groups, extra):
    for g, (c, e) in GLOWS.items():
        A.material(g, color=A._linear(c), roughness=0.3, metallic=0.0, energy=e)
    return C.build(name, groups, extra)


def publish(rig, pid, slot, display, obj, bone="", skirt=False):
    """The piece to assets/gear/npc/<body>/<id>.glb (+ its pins), into the manifest. `bone`: a rigid accessory on that
    humanoid bone (`skirt`: only at its top, following the legs more and more towards its hem); else body weights
    (garments)."""
    path = os.path.join(NPC_DIR, rig.body, pid + ".glb")
    A.export_piece(obj, path)
    pins = os.path.join(NPC_DIR, rig.body, pid + ".pins.json")
    if BC.PINS:
        with open(pins, "w") as f:
            json.dump([[*g, round(b.x, 6), round(b.y, 6), round(b.z, 6)] for g, b in BC.PINS.items()], f, separators=(",", ":"))
    elif os.path.exists(pins):
        os.remove(pins)
    rel = lambda p: "res://" + os.path.relpath(p, G.REPO).replace("\\", "/")
    pieces["%s_%s" % (rig.body[0], pid)] = {"body": rig.body, "slot": slot, "name": display, "set": "npc",
                                            "weights_from": (("skirt:" if skirt else "bone:") + bone) if bone else "body", "base": False,
                                            "glb": rel(path), "pins": rel(pins) if BC.PINS else ""}
    BC.PINS.clear()
    A.remove(obj)
    print("[npc_gear]", rig.body, pid, bone)


def add(groups, name, polys):
    groups.setdefault(name, []).extend(polys)


# ---------------------------------------------------------------- primitives

def box(c, size, rot=None):
    """Polygons of a box centred at c, size (x, y, z) along rot's columns (identity: world axes)."""
    rot = rot or Matrix.Identity(3)
    h = Vector(size) * 0.5
    k = [c + rot @ Vector((sx * h.x, sy * h.y, sz * h.z)) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    return [[k[i] for i in f] for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]


def cyl(a, b, r, sides=8, r2=None):
    return A.tube([a, b], [r, r if r2 is None else r2], sides=sides)


def frame(fwd, up_hint):
    """A rotation whose columns are right, forward, up for a piece pointing along fwd."""
    f = fwd.normalized()
    r = f.cross(up_hint).normalized()
    u = r.cross(f).normalized()
    return Matrix((r, f, u)).transposed()


def d_at(a):
    """The horizontal direction at angle a (degrees round the body from the front, -Y; +90 = the character's left, +X)."""
    r = math.radians(a)
    return Vector((math.sin(r), -math.cos(r), 0.0))


def support(points, centre, a):
    """How far the points reach from centre towards angle a (the support distance of their convex hull)."""
    d = d_at(a)
    return max((p - centre).dot(d) for p in points)


def band_points(body, z, half=0.012, pieces_=("Torso", "Legs", "Arms")):
    """The body's vertices of `pieces_` within `half` of height z (the band widens until it holds a section's worth)."""
    while True:
        pts = [d["pos"] for d in body.verts.values() if d["piece"] in pieces_ and abs(d["pos"].z - z) < half]
        if len(pts) >= 12 or half > 0.2:
            return pts
        half *= 1.6


def ring_shell(points_at, z0, z1, centre, off0, off1, thick, a0=0.0, a1=360.0, n=36, rows=1):
    """A closed shell round a body section between heights z0 (top) .. z1: at each row the convex hull of points_at(z)
    pushed out by off (off0 at the top .. off1 at the bottom), `thick` deep inwards; open between angles a1 .. a0 when
    the range isn't the whole way round (coat fronts, aprons)."""
    full = abs(a1 - a0) >= 359.9
    cols = n if full else n + 1
    outer, inner = [], []
    for i in range(rows + 1):
        f = i / rows
        z = z0 + (z1 - z0) * f
        pts = points_at(z)
        off = off0 + (off1 - off0) * f
        ro, ri = [], []
        for j in range(cols):
            a = a0 + (a1 - a0) * j / n
            h = support(pts, Vector((centre.x, centre.y, z)), a) if pts else 0.15
            d = d_at(a)
            base = Vector((centre.x, centre.y, z))
            ro.append(base + d * (h + off))
            ri.append(base + d * (h + off - thick))
        outer.append(ro)
        inner.append(ri)
    polys = []
    for i in range(rows):
        for j in range(cols if full else cols - 1):
            j2 = (j + 1) % cols
            polys.append([outer[i][j], outer[i][j2], outer[i + 1][j2], outer[i + 1][j]])
            polys.append([inner[i][j], inner[i + 1][j], inner[i + 1][j2], inner[i][j2]])
    for j in range(cols if full else cols - 1):
        j2 = (j + 1) % cols
        polys.append([outer[0][j], inner[0][j], inner[0][j2], outer[0][j2]])
        polys.append([outer[rows][j], outer[rows][j2], inner[rows][j2], inner[rows][j]])
    if not full:
        for i in range(rows):
            polys.append([outer[i][0], outer[i + 1][0], inner[i + 1][0], inner[i][0]])
            polys.append([outer[i][-1], inner[i][-1], inner[i + 1][-1], outer[i + 1][-1]])
    return polys


def on_ring(points, centre, z, a, off):
    """(point, outward direction) on a body section's hull at angle a, `off` out."""
    d = d_at(a)
    return Vector((centre.x, centre.y, z)) + d * (support(points, Vector((centre.x, centre.y, z)), a) + off), d


def tangent_rot(d):
    """Columns: along the ring (tangent), outward (d), up -- a pouch / holster on a belt facing out."""
    t = UP.cross(d).normalized()
    return Matrix((t, d, UP)).transposed()


# ---------------------------------------------------------------- the frame's body, garments

def centre(p):
    return BC.centre(p)


def body_parts(rig):
    body = BC.BODY[rig.body]
    hips = rig.bones["Hips"][0]
    return (body, body.fr, hips, [p for p, _ in body.pieces["Torso"]], [p for p, _ in body.pieces["Arms"]],
            [p for p, tag in body.pieces["Legs"] if tag == "pelvis"])


def top_shell(rig, sleeve, inner, outer, tuck=False, below=0.015, open_front=0.0, notch=None, keep=None):
    """A shirt / jacket / coat top from the body: the torso below the neck join, the arms out to `sleeve` (arm_t: 1
    elbow, 2 wrist), down to a level hem just over the trousers' waistband (build_clothing.chest_polys; `tuck`: tucked
    into it; a coat's skirt is its tails, a Hips skirt outside both legs); `open_front` (degrees): open down the front below the collar; `keep` (polygon centre -> bool): a further
    filter (a vest's armholes)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    polys = BC.chest_polys(body, BL.TUCK if tuck else BL.WAISTBAND, below) + [p for p in arms if 0.05 <= BL.arm_t(fr, centre(p)) < sleeve]
    if open_front:
        polys = [p for p in polys if not (abs(BC.front_angle(centre(p), hips)) < open_front and centre(p).z < fr.join - 0.06)]
    if keep:
        polys = [p for p in polys if keep(centre(p))]
    return BC.thick_shell(body, polys, inner, outer, notch=notch, flare=None if tuck else BC.hem_flare(rig),
                          level=BC.hem_z(body, BL.TUCK if tuck else BL.WAISTBAND))


def vest_shell(rig, inner, outer, tuck=False, open_front=0.0, below=0.04):
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    polys = BC.chest_polys(body, BL.TUCK if tuck else BL.WAISTBAND, below)
    if open_front:
        polys = [p for p in polys if not (abs(BC.front_angle(centre(p), hips)) < open_front and centre(p).z < fr.join - 0.06)]
    return BC.thick_shell(body, polys, inner, outer, flare=None if tuck else BC.hem_flare(rig),
                          level=BC.hem_z(body, BL.TUCK if tuck else BL.WAISTBAND))


def collar(rig, inner, outer, lo=0.04, hi=0.025):
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    return BC.thick_shell(body, [p for p in torso if fr.join - lo < centre(p).z < fr.join + hi], inner, outer)


def front_shell(rig, z0, z1, spread, inner, outer):
    """A shell of the torso's front between heights z0..z1 (an apron's bib): polygons facing forward more than `spread`."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    return BC.thick_shell(body, [p for p in torso + pelvis if z0 < centre(p).z < z1 and BC.newell(p).y < -spread], inner, outer)


def arm_band(rig, side, t, width, inner, outer):
    """A band round an arm at arm_t t (a cuff, an armband): a shell of the arm's own surface."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    sx = 1 if side == ".L" else -1
    return BC.thick_shell(body, [p for p in arms if centre(p).x * sx > 0 and abs(BL.arm_t(fr, centre(p)) - t) < width], inner, outer)


def legs_points(body):
    return lambda z: band_points(body, z, 0.015, ("Legs",))


def skirt(rig, z0, z1, off0, off1, a0=0.0, a1=360.0, thick=0.008, rows=6):
    """Coat tails / an apron's skirt round both legs from z0 down to z1 (rigid on the Hips: it stays out of the legs)."""
    body = BC.BODY[rig.body]
    hips = rig.bones["Hips"][0]
    return ring_shell(legs_points(body), z0, z1, Vector((0.0, hips.y + 0.01, 0)), off0, off1, thick, a0, a1, n=40, rows=rows)


def trousers(rig):
    """Trousers from the waistband down (the waistband itself: BC.waistband, its own material)."""
    return BC.trouser_shell(rig)


# ---------------------------------------------------------------- the head (the NPC's own face and hair)

def glb_points(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    pts = []
    for o in [o for o in bpy.data.objects if o not in before]:
        if o.type == "MESH":
            mw = o.matrix_world
            pts.extend(mw @ v.co for v in o.data.vertices)
        bpy.data.objects.remove(o, do_unlink=True)
    return pts


class Head:
    """The NPC's head as worn: the face's skin and the hair (their appearance GLBs), and where things sit on it."""

    def __init__(self, body, face, hair):
        d = os.path.join(G.GEAR_DIR, "appearance", body)
        # (a list of faces: a piece several looks share -- the guards' helmet -- fits round all of them)
        self.skin = [v for f in ([face] if isinstance(face, str) else face) for v in glb_points(os.path.join(d, f + ".glb"))]
        self.hair = glb_points(os.path.join(d, hair + ".glb")) if hair else []
        self.top = max(v.z for v in self.skin)
        self.hair_top = max([v.z for v in self.hair] + [self.top])
        upper = [v for v in self.skin if v.z > self.top - 0.2]
        self.cx = (min(v.x for v in upper) + max(v.x for v in upper)) / 2
        self.cy = (min(v.y for v in upper) + max(v.y for v in upper)) / 2
        self.eye = self.top - 0.105
        self.brow = self.top - 0.08
        self.ear = self.top - 0.12
        self.mouth = self.top - 0.175

    def c(self, z):
        return Vector((self.cx, self.cy, z))

    def at(self, z, half=0.01, hair=True):
        return [v for v in self.skin + (self.hair if hair else []) if abs(v.z - z) < half]

    def reach(self, z, a, hair=True):
        pts = self.at(z, hair=hair) or self.at(z, 0.03, hair)
        return support(pts, self.c(z), a)

    def front(self, z):
        return self.cy - self.reach(z, 0.0, hair=False)


def head_ring(h, z0, z1, off, thick, a0=0.0, a1=360.0, n=32):
    return ring_shell(lambda z: h.at(z) or h.at(z, 0.03), z0, z1, h.c(0), off, off, thick, a0, a1, n=n, rows=1)


def arc_over(h, z, off, r, n=12, depth=0.0):
    """A headband over the crown from ear to ear (radius r tube), `off` out from the hair."""
    pts = []
    for i in range(n + 1):
        th = -math.pi / 2 + math.pi * i / n
        side = h.reach(z, 90.0) + off
        up = (h.hair_top - z) + off
        pts.append(Vector((h.cx + math.sin(th) * side, h.cy + depth, z + math.cos(th) * up)))
    return A.tube(pts, [r] * len(pts), sides=6, cap_ends=True)


# ---------------------------------------------------------------- the NPCs

def mira(rig, h):
    """Tech-Adept Mira Sennit: a technician jacket (stand collar, hi-vis bands, chest pockets), work trousers, a tool belt
    with pouches and a wrench, a comms headset with a boom mic, a data tablet in her left hand."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    jacket = top_shell(rig, 1.92, 0.012, 0.017)
    groups = {"Tech_Jacket": jacket, "Tech_Jacket_Dark": collar(rig, 0.018, 0.026)}
    surf = C.Surface({"x": jacket})
    a, b = BC.torso_axis(rig)
    extra = {}
    for i, (g0, g1) in enumerate(((-50, -16), (16, 50))):
        add(extra, "Tech_Jacket_Dark", C.slab(surf, a, b, 0.66, 0.8, g0, g1, 0.003, 0.01, nt=2, na=2, seed=i))    # chest pockets
    add(extra, "HiVis", C.band(surf, a, b, 0.58, 0.025, 0.002, 0.003))
    for side in (".L", ".R"):
        add(extra, "HiVis", arm_band(rig, side, 0.6, 0.06, 0.019, 0.022))
        add(extra, "HiVis", arm_band(rig, side, 1.55, 0.05, 0.019, 0.022))
        add(extra, "Tech_Jacket_Dark", arm_band(rig, side, 1.86, 0.06, 0.019, 0.024))                         # cuffs
    publish(rig, "npc_mira_jacket", "torso", "Technician Jacket", build("npc_mira_jacket", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    groups = {"Work_Trousers": tr, "Strap": BC.waistband(rig), "Tech_Jacket_Dark": BC.knee_shells(rig, 0.012, 0.022, spread=0.2)}
    publish(rig, "npc_mira_trousers", "legs", "Work Trousers", build("npc_mira_trousers", BC.dress(rig, "legs", groups, {}), {}))

    # the tool belt (Hips): over the jacket's hem
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    zb = hips.z + 0.06
    cen = Vector((0, hips.y + 0.01, 0))
    extra = {"Tool_Belt": ring_shell(pts, zb + 0.022, zb - 0.022, cen, 0.026, 0.026, 0.009)}
    p, d = on_ring(pts(zb), cen, zb, 0, 0.035)
    add(extra, "Tool_Steel", box(p, (0.05, 0.012, 0.04), tangent_rot(d)))                                    # buckle
    for i, ang in enumerate((62, 100, 140, -70, -110)):
        p, d = on_ring(pts(zb - 0.03), cen, zb - 0.03, ang, 0.05)
        add(extra, "Tool_Belt" if i % 2 else "Tech_Jacket_Dark", box(p, (0.07, 0.04, 0.085), tangent_rot(d)))
    p, d = on_ring(pts(zb - 0.1), cen, zb - 0.1, -35, 0.045)                                              # a wrench on the right
    add(extra, "Tool_Steel", box(p, (0.014, 0.008, 0.17), tangent_rot(d)))
    add(extra, "Tool_Steel", box(p + Vector((0, 0, -0.095)), (0.045, 0.01, 0.03), tangent_rot(d)))
    p, d = on_ring(pts(zb - 0.08), cen, zb - 0.08, 35, 0.048)                                             # a screwdriver
    add(extra, "HiVis", cyl(p + Vector((0, 0, 0.02)), p + Vector((0, 0, -0.04)), 0.011))
    add(extra, "Tool_Steel", cyl(p + Vector((0, 0, -0.04)), p + Vector((0, 0, -0.11)), 0.0035))
    publish(rig, "npc_mira_toolbelt", "accessory", "Tool Belt", build("npc_mira_toolbelt", {}, extra), "Hips")

    # the headset (Head): a band over her short crop, ear cups, a boom mic to her mouth from the left cup
    extra = {"Headset": arc_over(h, h.ear + 0.02, 0.008, 0.007)}
    side = h.reach(h.ear, 90.0, hair=False) + 0.012
    for sx in (1, -1):
        cx = h.cx + sx * side
        add(extra, "Headset", cyl(Vector((cx - sx * 0.006, h.cy + 0.004, h.ear)), Vector((cx + sx * 0.022, h.cy + 0.004, h.ear)), 0.034, 10))
    add(extra, "Led_Green", cyl(Vector((h.cx + side + 0.022, h.cy + 0.004, h.ear + 0.012)), Vector((h.cx + side + 0.027, h.cy + 0.004, h.ear + 0.012)), 0.006, 6))
    mouth_y = h.front(h.mouth)
    boom = [Vector((h.cx + side + 0.012, h.cy - 0.02, h.ear - 0.005)), Vector((h.cx + side - 0.005, h.cy - 0.06, h.mouth + 0.02)),
            Vector((h.cx + 0.05, mouth_y - 0.022, h.mouth)), Vector((h.cx + 0.02, mouth_y - 0.024, h.mouth))]
    add(extra, "Headset", A.tube(boom, [0.004] * len(boom), sides=6))
    add(extra, "Headset", A.blob(boom[-1], (0.011, 0.011, 0.011)))
    publish(rig, "npc_mira_headset", "accessory", "Comms Headset", build("npc_mira_headset", {}, extra), "Head")

    # the tablet (LeftHand): under the palm in the rest pose (palm down), so it lies on her palm with the hand turned up
    h0, h1 = rig.bones["Hand.L"]
    c = h0.lerp(h1, 0.55) + Vector((0, 0, -0.03))
    rot = Matrix.Identity(3)
    extra = {"Tablet": box(c, (0.15, 0.21, 0.012), rot)}
    add(extra, "Screen_Cyan", box(c + Vector((0, 0, -0.0065)), (0.128, 0.18, 0.002), rot))
    add(extra, "HiVis", box(c + Vector((0, 0.1, 0)), (0.155, 0.016, 0.016), rot))
    publish(rig, "npc_mira_tablet", "accessory", "Data Tablet", build("npc_mira_tablet", {}, extra), "LeftHand")


def kael(rig, h):
    """Warden Kael Drauggr: a long-sleeved warden coat with a steel chest plate and gorget, armoured trousers with knee
    plates, a heavy layered pauldron on his left shoulder, a holstered sidearm on his right hip."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    coat = top_shell(rig, 1.9, 0.012, 0.018)
    groups = {"Warden_Coat": coat, "Armor_Dark": collar(rig, 0.02, 0.034, lo=0.05, hi=0.03)}
    surf = C.Surface({"x": coat})
    a, b = BC.torso_axis(rig)
    extra = {}
    BC.plate(surf, a, b, 0.48, 0.86, -48, 48, extra, lift=0.004, thick=0.012, seed=3, plate_mat="Armor_Plate")
    BC.plate(surf, a, b, 0.32, 0.46, -40, 40, extra, lift=0.004, thick=0.01, seed=4, plate_mat="Armor_Plate")
    add(extra, "Warden_Leather", C.slab(surf, a, b, 0.4, 0.95, 120, 240, 0.003, 0.008, nt=3, na=3, seed=5))     # back panel
    add(extra, "Warden_Leather", C.band(surf, a, b, 0.62, 0.04, 0.014, 0.004))                                # a strap round
    for side in (".L", ".R"):
        add(extra, "Warden_Leather", arm_band(rig, side, 1.82, 0.08, 0.02, 0.028))                            # bracers
    publish(rig, "npc_kael_coat", "torso", "Warden Coat", build("npc_kael_coat", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    groups = {"Warden_Trousers": tr, "Strap": BC.waistband(rig), "Armor_Plate": BC.knee_shells(rig, 0.012, 0.028, spread=0.15)}
    publish(rig, "npc_kael_trousers", "legs", "Warden Trousers", build("npc_kael_trousers", BC.dress(rig, "legs", groups, {}), {}))

    # the pauldron (LeftShoulder): three lames over the left shoulder, rivets, a Trim edge
    s0 = rig.bones["Shoulder.L"][0]
    u0, u1 = rig.bones["UpperArm.L"]
    top = max(v.z for v in band_points(body, u0.z + 0.06, 0.04, ("Torso", "Arms")) if abs(v.x - u0.x) < 0.05)
    extra = {}
    for i, (dx, dz, rx, ry, rz) in enumerate(((0.02, 0.0, 0.13, 0.13, 0.11), (0.07, -0.035, 0.11, 0.125, 0.095), (0.11, -0.07, 0.09, 0.115, 0.08))):
        c = Vector((u0.x + dx, u0.y, top - 0.06 + dz))
        add(extra, "Armor_Plate" if i != 1 else "Armor_Dark", C.ellipsoid_shell(c, Vector((rx, ry, rz)), -25, 90, 0.008, n_az=20, n_el=5))
        add(extra, "Trim", C.ellipsoid_shell(c, Vector((rx + 0.004, ry + 0.004, rz + 0.004)), -25, -15, 0.006, n_az=20, n_el=1))
    pts = []
    for az in (20, 70, 110, 160, 200, 250, 290, 340):
        r_, e_ = math.radians(az), math.radians(5)
        dd = Vector((math.sin(r_) * math.cos(e_), -math.cos(r_) * math.cos(e_), math.sin(e_)))
        c = Vector((u0.x + 0.02, u0.y, top - 0.06))
        pts.append((c + Vector((dd.x * 0.13, dd.y * 0.13, dd.z * 0.11)), dd))
    add(extra, "Bolt", C.bolts(pts, 0.012))
    publish(rig, "npc_kael_pauldron", "accessory", "Warden Pauldron", build("npc_kael_pauldron", {}, extra), "LeftShoulder")

    # the gun belt (Hips): a belt with a buckle, a holster on the right thigh, the sidearm's grip out of it
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    zb = hips.z + 0.04
    cen = Vector((0, hips.y + 0.01, 0))
    extra = {"Warden_Leather": ring_shell(pts, zb + 0.024, zb - 0.024, cen, 0.024, 0.024, 0.01)}
    p, d = on_ring(pts(zb), cen, zb, 0, 0.034)
    add(extra, "Brass", box(p, (0.06, 0.012, 0.045), tangent_rot(d)))
    legp = lambda z: band_points(body, z, 0.015, ("Legs",))
    zh = zb - 0.13
    p, d = on_ring(legp(zh), cen, zh, -92, 0.03)
    rot = tangent_rot(d)
    add(extra, "Warden_Leather", box(p, (0.07, 0.045, 0.2), rot))                                    # holster
    add(extra, "Warden_Leather", box(p + Vector((0, 0, 0.12)), (0.02, 0.02, 0.06), rot))            # its strap to the belt
    grip = p + Vector((0, 0, 0.12)) + rot @ Vector((-0.025, 0.0, 0.0))
    add(extra, "Gun_Metal", box(grip, (0.08, 0.032, 0.05), rot))                                     # the slide's back end
    add(extra, "Gun_Metal", box(grip + rot @ Vector((-0.04, 0.0, 0.025)), (0.03, 0.03, 0.08), rot @ Matrix.Rotation(math.radians(-15), 3, "Y")))
    publish(rig, "npc_kael_holster", "accessory", "Holstered Sidearm", build("npc_kael_holster", {}, extra), "Hips")


def iri(rig, h):
    """Lifewright Iri Calloway: a field-medic coat to the knees (open below the waist, a green cross on a white armband),
    scrub trousers, a med pouch on her belt; the Corpsman's nanite bracer is the class prop (roster cast_emitter)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    coat = top_shell(rig, 1.75, 0.013, 0.019)
    groups = {"Medic_Coat": coat, "Medic_Coat_Dark": collar(rig, 0.02, 0.03)}
    surf = C.Surface({"x": coat})
    a, b = BC.torso_axis(rig)
    extra = {}
    add(extra, "Medic_Coat_Dark", C.slab(surf, a, b, 0.25, 0.95, -4, 4, 0.003, 0.004, nt=4, na=1))      # the placket
    add(extra, "Medic_Coat_Dark", C.slab(surf, a, b, 0.68, 0.8, 20, 46, 0.003, 0.008, nt=2, na=2))      # a chest pocket
    add(extra, "Medic_Cross", C.slab(surf, a, b, 0.72, 0.76, 29, 37, 0.011, 0.002, nt=1, na=1))
    add(extra, "Armband", arm_band(rig, ".L", 0.55, 0.12, 0.021, 0.026))
    u0, u1 = rig.bones["UpperArm.L"]
    asurf = C.Surface({"x": arm_band(rig, ".L", 0.55, 0.12, 0.021, 0.026)})
    top_ang = C.angle_of(u0, u1, Vector((0, -1, 0.3)).normalized())
    add(extra, "Medic_Cross", C.slab(asurf, u0, u1, 0.5, 0.6, top_ang - 9, top_ang + 9, 0.001, 0.002, nt=1, na=1))
    add(extra, "Medic_Cross", C.slab(asurf, u0, u1, 0.535, 0.565, top_ang - 26, top_ang + 26, 0.001, 0.002, nt=1, na=2))
    for side in (".L", ".R"):
        add(extra, "Medic_Coat_Dark", arm_band(rig, side, 1.7, 0.06, 0.021, 0.026))                 # turned-back cuffs
    publish(rig, "npc_iri_coat", "torso", "Field-Medic Coat", build("npc_iri_coat", BC.dress(rig, "torso", groups, extra), extra))

    # the coat's skirt (Hips): open at the front, to just below the knee
    knee = rig.bones["LowerLeg.L"][0].z
    extra = {"Medic_Coat": skirt(rig, hips.z + 0.1, knee - 0.06, 0.036, 0.11, a0=24, a1=336)}
    publish(rig, "npc_iri_coat_tails", "accessory", "Field-Medic Coat (tails)", build("npc_iri_coat_tails", {}, extra), "Hips", skirt=True)

    tr = trousers(rig)
    publish(rig, "npc_iri_trousers", "legs", "Scrub Trousers", build("npc_iri_trousers", BC.dress(rig, "legs", {"Scrub_Trousers": tr, "Strap": BC.waistband(rig)}, {}), {}))

    # the med pouch (Hips): a belt over the coat, a pouch on the right hip with a green cross
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    zb = hips.z + 0.07
    cen = Vector((0, hips.y + 0.01, 0))
    extra = {"Medic_Coat_Dark": ring_shell(pts, zb + 0.018, zb - 0.018, cen, 0.03, 0.03, 0.008)}
    p, d = on_ring(pts(zb - 0.04), cen, zb - 0.04, -105, 0.06)
    rot = tangent_rot(d)
    add(extra, "Med_Pouch", box(p, (0.12, 0.06, 0.1), rot))
    add(extra, "Medic_Coat_Dark", box(p + Vector((0, 0, 0.045)), (0.124, 0.064, 0.02), rot))
    add(extra, "Medic_Cross", box(p + rot @ Vector((0, 0.031, -0.005)), (0.05, 0.004, 0.015), rot))
    add(extra, "Medic_Cross", box(p + rot @ Vector((0, 0.031, -0.005)), (0.015, 0.004, 0.05), rot))
    publish(rig, "npc_iri_medpouch", "accessory", "Med Pouch", build("npc_iri_medpouch", {}, extra), "Hips")


def cyrus(rig, h):
    """Deadeye Cyrus Vane: a light recon shirt with a chest rig (crossed webbing, magazine pouches), trousers with thigh
    straps, a long rifle slung on his back (barrel over his left shoulder), a targeting visor over his right eye."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    shirt = top_shell(rig, 1.5, 0.006, 0.011, tuck=True)
    groups = {"Recon_Shirt": shirt}
    surf = C.Surface({"x": shirt})
    a, b = BC.torso_axis(rig)
    extra = {}
    for i, g in enumerate((-36, -12, 12)):
        add(extra, "Webbing", C.slab(surf, a, b, 0.48, 0.64, g - 10, g + 10, 0.004, 0.022, nt=2, na=2, seed=i))  # mag pouches
    add(extra, "Webbing", C.band(surf, a, b, 0.42, 0.035, 0.003, 0.005))
    for side in (".L", ".R"):
        add(extra, "Recon_Shirt", arm_band(rig, side, 1.45, 0.06, 0.012, 0.018))                       # rolled sleeves
    publish(rig, "npc_cyrus_shirt", "torso", "Recon Shirt", build("npc_cyrus_shirt", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    groups = {"Recon_Trousers": tr, "Strap": BC.waistband(rig), "Webbing": BC.leg_bands(rig, (0.45, 0.62), 0.012, 0.017, width=0.014)}
    publish(rig, "npc_cyrus_trousers", "legs", "Recon Trousers", build("npc_cyrus_trousers", BC.dress(rig, "legs", groups, {}), {}))

    # the rifle (UpperChest): across the back from the right hip up over the left shoulder; a strap across the chest
    tpts = lambda z: band_points(body, z, 0.02, ("Torso",))
    cen = Vector((0, hips.y + 0.01, 0))
    back = lambda z: hips.y + 0.01 + support(tpts(z), Vector((0, hips.y + 0.01, z)), 180)
    lo = Vector((-0.2, back(1.05 if rig.body == "masculine" else 1.12) + 0.06, 1.0 if rig.body == "masculine" else 1.08))
    hi = Vector((0.24, back(1.4) + 0.06, h.top + 0.1))
    fwd = (hi - lo).normalized()
    rot = frame(fwd, Vector((0, 1, 0)))           # x: across, y: along the barrel, z: out of the back
    L = (hi - lo).length
    extra = {}
    add(extra, "Rifle_Wood", box(lo + fwd * 0.12, (0.045, 0.26, 0.11), rot))                               # stock
    add(extra, "Gun_Metal", box(lo + fwd * 0.38, (0.05, 0.28, 0.08), rot))                                 # receiver
    add(extra, "Gun_Metal", box(lo + fwd * 0.42 + rot @ Vector((0.0, 0.0, -0.06)), (0.03, 0.05, 0.08), rot))  # magazine
    add(extra, "Rifle_Wood", box(lo + fwd * 0.62, (0.048, 0.22, 0.06), rot))                               # fore-end
    add(extra, "Gun_Metal", cyl(lo + fwd * 0.5, lo + fwd * (L + 0.18), 0.011, 8))                         # barrel
    add(extra, "Gun_Metal", cyl(lo + fwd * (L + 0.12), lo + fwd * (L + 0.2), 0.017, 8))                   # muzzle brake
    sc = rot @ Vector((0.0, 0.0, 0.065))
    add(extra, "Gun_Metal", cyl(lo + fwd * 0.3 + sc, lo + fwd * 0.6 + sc, 0.019, 10))                    # scope
    add(extra, "Scope_Lens", cyl(lo + fwd * 0.6 + sc, lo + fwd * 0.605 + sc, 0.016, 10))
    add(extra, "Gun_Metal", box(lo + fwd * 0.45 + rot @ Vector((0, 0, 0.04)), (0.015, 0.1, 0.03), rot))
    # the sling: from the stock round his right side, up across the chest, over the left shoulder to the fore-end
    fy = lambda z: hips.y + 0.01 - support(tpts(z), Vector((0, hips.y + 0.01, z)), 0)
    sy = lambda z, a_: hips.y + 0.01 + d_at(a_).y * support(tpts(z), Vector((0, hips.y + 0.01, z)), a_)
    sling = [lo + fwd * 0.08, Vector((-0.2, sy(1.08, -130) + 0.02, lo.z + 0.06)), Vector((-0.17, fy(1.12) - 0.02, lo.z + 0.12)),
             Vector((0.02, fy(1.28) - 0.022, 1.3)), Vector((0.12, fy(1.42) - 0.02, 1.43)), Vector((0.13, -0.05, fr.join - 0.02 + 0.03)),
             Vector((0.13, back(1.42) + 0.02, 1.42)), lo + fwd * 0.66 + rot @ Vector((0, 0, -0.03))]
    add(extra, "Webbing", A.tube(sling, [0.008] * len(sling), sides=4))
    publish(rig, "npc_cyrus_rifle", "accessory", "Long Rifle", build("npc_cyrus_rifle", {}, extra), "UpperChest")

    # the visor (Head): a thin band round the head, a red lens over the right eye on a short arm, an antenna
    extra = {"Gun_Metal": head_ring(h, h.brow + 0.012, h.brow - 0.008, 0.006, 0.005)}
    ex = h.cx - 0.034
    ey = h.front(h.eye) - 0.022
    add(extra, "Gun_Metal", box(Vector((ex, ey + 0.002, h.eye)), (0.058, 0.012, 0.042)))
    add(extra, "Lens_Red", box(Vector((ex, ey - 0.005, h.eye)), (0.046, 0.004, 0.032)))
    side = h.reach(h.eye, -90.0)
    add(extra, "Gun_Metal", A.tube([Vector((h.cx - side - 0.006, h.cy - 0.02, h.brow)), Vector((h.cx - side + 0.004, ey, h.eye + 0.01)),
                                    Vector((ex - 0.02, ey + 0.002, h.eye + 0.01))], [0.005] * 3, sides=4))
    add(extra, "Gun_Metal", cyl(Vector((h.cx - side - 0.006, h.cy, h.brow)), Vector((h.cx - side - 0.012, h.cy + 0.01, h.brow + 0.08)), 0.003, 4))
    add(extra, "Lens_Red", A.blob(Vector((h.cx - side - 0.012, h.cy + 0.01, h.brow + 0.082)), (0.005, 0.005, 0.005)))
    publish(rig, "npc_cyrus_visor", "accessory", "Targeting Visor", build("npc_cyrus_visor", {}, extra), "Head")


def pip(rig, h):
    """Pip, the station's coolant tech turned fisherman: patched coolant-tech coveralls (teal, hazard bands on the
    sleeves, a name tape, knee pads, patches everywhere), a rebreather hung round his neck, tinted goggles over his eyes
    under the wild gray hair, a tool harness across the chest (a gauge, a wrench, a coolant canister) and a tool belt
    with sample vials. His fishing rig is a held prop (assets/props/npc/pip_rod.glb)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    top = top_shell(rig, 1.62, 0.011, 0.017)
    groups = {"Coverall": top, "Coverall_Dark": collar(rig, 0.02, 0.032, lo=0.05, hi=0.03)}
    surf = C.Surface({"x": top})
    a, b = BC.torso_axis(rig)
    extra = {}
    add(extra, "Coverall_Dark", C.slab(surf, a, b, 0.3, 0.95, -4, 4, 0.003, 0.004, nt=4, na=1))                 # the zip
    add(extra, "Coverall_Dark", C.slab(surf, a, b, 0.66, 0.8, 18, 44, 0.003, 0.009, nt=2, na=2, seed=2))       # chest pocket
    add(extra, "Name_Tape", C.slab(surf, a, b, 0.82, 0.86, -40, -16, 0.004, 0.002, nt=1, na=2))
    BC.patches(surf, a, b, [(0.42, -36, 0.1, 26), (0.62, 150, 0.12, 30), (0.3, 205, 0.08, 22), (0.55, 60, 0.07, 18)], extra,
               name="Coverall_Patch")
    for side in (".L", ".R"):
        add(extra, "HiVis", arm_band(rig, side, 0.5, 0.05, 0.018, 0.021))
        add(extra, "Coverall_Dark", arm_band(rig, side, 1.58, 0.06, 0.017, 0.024))                       # rolled cuffs
    publish(rig, "npc_pip_coveralls", "torso", "Patched Coolant Coveralls", build("npc_pip_coveralls", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    surf = C.Surface({"x": tr})
    extra = {}
    for side in (".L", ".R"):
        ul = BC.limb(rig, "UpperLeg", side)
        ll = BC.limb(rig, "LowerLeg", side)
        BC.patches(surf, ul[0], ul[1], [(0.5, 25 if side == ".L" else -35, 0.12, 40)], extra, name="Coverall_Patch")
        BC.patches(surf, ll[0], ll[1], [(0.75, 180, 0.12, 40)], extra, name="Coverall_Patch")
    groups = {"Coverall": tr, "Strap": BC.waistband(rig), "Coverall_Dark": BC.knee_shells(rig, 0.012, 0.03, spread=0.15),
              "HiVis": BC.leg_bands(rig, (0.3,), 0.012, 0.016, width=0.012)}
    publish(rig, "npc_pip_coverall_legs", "legs", "Patched Coolant Coveralls (legs)", build("npc_pip_coverall_legs", BC.dress(rig, "legs", groups, extra), extra))

    # the rebreather (UpperChest): a half mask hung under his chin on its strap, two filter canisters, a hose
    tpts = lambda z: band_points(body, z, 0.02, ("Torso",))
    front = lambda z: hips.y + 0.01 - support(tpts(z), Vector((0, hips.y + 0.01, z)), 0)
    back = lambda z: hips.y + 0.01 + support(tpts(z), Vector((0, hips.y + 0.01, z)), 180)
    zm = fr.join - 0.045
    mc = Vector((0.0, front(zm) - 0.035, zm))
    extra = {"Rebreather": A.blob(mc, (0.05, 0.032, 0.042), seg=10, rings=5)}
    for sx in (1, -1):
        c0 = mc + Vector((sx * 0.045, -0.012, -0.012))
        add(extra, "Filter_Teal", cyl(c0, c0 + Vector((sx * 0.03, -0.022, -0.012)), 0.022, 10))
        add(extra, "Tool_Steel", cyl(c0 + Vector((sx * 0.03, -0.022, -0.012)), c0 + Vector((sx * 0.034, -0.025, -0.014)), 0.018, 10))
    add(extra, "Tool_Steel", cyl(mc + Vector((0, -0.03, -0.004)), mc + Vector((0, -0.038, -0.006)), 0.014, 8))       # valve
    strap = [mc + Vector((0.05, 0.01, 0.0)), Vector((0.075, front(fr.join) + 0.01, fr.join + 0.01)),
             Vector((0.07, -0.03, fr.join + 0.035)), Vector((0.0, back(fr.join - 0.02) + 0.012, fr.join + 0.03)),
             Vector((-0.07, -0.03, fr.join + 0.035)), Vector((-0.075, front(fr.join) + 0.01, fr.join + 0.01)), mc + Vector((-0.05, 0.01, 0.0))]
    add(extra, "Strap", A.tube(strap, [0.006] * len(strap), sides=4))
    hose = [mc + Vector((-0.02, 0.0, -0.04)), Vector((-0.06, front(1.38) - 0.03, 1.38)), Vector((-0.11, front(1.3) - 0.035, 1.3)),
            Vector((-0.16, front(1.28) - 0.0, 1.27))]
    add(extra, "Rebreather", A.tube(hose, [0.011] * len(hose), sides=6))
    publish(rig, "npc_pip_rebreather", "accessory", "Rebreather", build("npc_pip_rebreather", {}, extra), "UpperChest")

    # the goggles (Head): tinted lenses over his eyes, a padded frame, the strap round the back through his hair
    extra = {"Strap": head_ring(h, h.eye + 0.016, h.eye - 0.006, 0.006, 0.006, a0=60, a1=300)}
    fy = h.front(h.eye)
    for sx in (1, -1):
        c = Vector((h.cx + sx * 0.034, fy - 0.016, h.eye + 0.004))
        ax = Vector((sx * 0.12, -1, 0)).normalized()
        add(extra, "Goggle_Frame", cyl(c - ax * 0.012, c + ax * 0.01, 0.025, 12))
        add(extra, "Goggle_Tint", cyl(c + ax * 0.01, c + ax * 0.013, 0.02, 12))
        side = Vector((h.cx + sx * (h.reach(h.eye, 90.0 * sx) + 0.006), h.cy - 0.005, h.eye + 0.005))
        add(extra, "Strap", A.tube([c + Vector((sx * 0.024, 0.0, 0.0)), side], [0.006, 0.006], sides=4))
    add(extra, "Goggle_Frame", box(Vector((h.cx, fy - 0.02, h.eye + 0.006)), (0.022, 0.012, 0.012)))
    publish(rig, "npc_pip_goggles", "accessory", "Tinted Goggles", build("npc_pip_goggles", {}, extra), "Head")

    # the tool harness (UpperChest): two straps over the shoulders crossing on a ring plate, a pressure gauge, a
    # wrench, a coolant canister on the back strap
    ring = Vector((0.0, front(1.28) - 0.022, 1.28))
    extra = {"Tool_Steel": cyl(ring + Vector((0, 0.004, 0)), ring + Vector((0, -0.008, 0)), 0.028, 10)}
    for sx in (1, -1):
        st = [ring + Vector((sx * 0.02, 0.0, 0.015)), Vector((sx * 0.1, front(1.38) - 0.016, 1.38)),
              Vector((sx * 0.12, front(fr.join - 0.04) - 0.014, fr.join - 0.04)), Vector((sx * 0.125, -0.05, fr.join + 0.012)),
              Vector((sx * 0.12, back(fr.join - 0.05) + 0.014, fr.join - 0.05)), Vector((-sx * 0.02, back(1.25) + 0.016, 1.22)),
              Vector((-sx * 0.16, back(1.1) + 0.012, 1.08))]
        add(extra, "Harness", A.tube(st, [0.012] * len(st), sides=4))
        low = [ring + Vector((sx * 0.02, 0.0, -0.015)), Vector((sx * 0.13, front(1.16) - 0.014, 1.14)),
               Vector((sx * 0.19, front(1.08) - 0.0, 1.06))]
        add(extra, "Harness", A.tube(low, [0.011] * len(low), sides=4))
    g = Vector((0.12, front(1.34) - 0.03, 1.34))                                                          # the gauge
    add(extra, "Tool_Steel", cyl(g + Vector((0, 0.012, 0)), g + Vector((0, -0.01, 0)), 0.028, 12))
    add(extra, "Gauge_Face", cyl(g + Vector((0, -0.01, 0)), g + Vector((0, -0.012, 0)), 0.023, 12))
    add(extra, "Lens_Red", box(g + Vector((0.006, -0.0135, 0.006)), (0.003, 0.001, 0.018), Matrix.Rotation(math.radians(-35), 3, "Y")))
    w = Vector((-0.11, front(1.2) - 0.03, 1.2))                                                           # the wrench
    add(extra, "Tool_Steel", box(w, (0.014, 0.008, 0.17), Matrix.Rotation(math.radians(20), 3, "Y")))
    add(extra, "Tool_Steel", box(w + Vector((-0.03, 0, 0.08)), (0.045, 0.01, 0.03), Matrix.Rotation(math.radians(20), 3, "Y")))
    cn = Vector((-0.09, back(1.3) + 0.05, 1.3))                                                            # the canister
    add(extra, "Filter_Teal", cyl(cn + Vector((0, 0, -0.1)), cn + Vector((0, 0, 0.1)), 0.04, 10))
    add(extra, "Tool_Steel", cyl(cn + Vector((0, 0, 0.1)), cn + Vector((0, 0, 0.13)), 0.018, 8))
    add(extra, "Led_Green", cyl(cn + Vector((0, -0.04, 0.02)), cn + Vector((0, -0.043, 0.02)), 0.008, 6))
    publish(rig, "npc_pip_harness", "accessory", "Tool Harness", build("npc_pip_harness", {}, extra), "UpperChest")

    # the tool belt (Hips): pouches, a vial holder with three glowing sample vials, a coil of spare line
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    zb = hips.z + 0.05
    cen = Vector((0, hips.y + 0.01, 0))
    extra = {"Harness": ring_shell(pts, zb + 0.024, zb - 0.024, cen, 0.028, 0.028, 0.009)}
    p, d = on_ring(pts(zb), cen, zb, 0, 0.038)
    add(extra, "Tool_Steel", box(p, (0.055, 0.012, 0.045), tangent_rot(d)))
    for i, ang in enumerate((55, 120, -125)):
        p, d = on_ring(pts(zb - 0.035), cen, zb - 0.035, ang, 0.055)
        add(extra, "Coverall_Dark" if i % 2 else "Harness", box(p, (0.08, 0.045, 0.09), tangent_rot(d)))
    p, d = on_ring(pts(zb - 0.04), cen, zb - 0.04, -62, 0.05)
    rot = tangent_rot(d)
    add(extra, "Harness", box(p, (0.085, 0.03, 0.05), rot))
    for k in range(3):
        v = p + rot @ Vector((-0.026 + 0.026 * k, 0.012, 0.03))
        add(extra, "Led_Green", cyl(v + Vector((0, 0, -0.02)), v + Vector((0, 0, 0.045)), 0.008, 6))
        add(extra, "Tool_Steel", cyl(v + Vector((0, 0, 0.045)), v + Vector((0, 0, 0.055)), 0.009, 6))
    p, d = on_ring(pts(zb - 0.06), cen, zb - 0.06, 95, 0.05)
    add(extra, "Line_Coil", A.torus(p, d, 0.04, 0.012, seg=12, sides=4))
    publish(rig, "npc_pip_toolbelt", "accessory", "Tool Belt", build("npc_pip_toolbelt", {}, extra), "Hips")


def guard(rig, h):
    """Ashfall Security: a padded slate undersuit with armour plates (chest, abdomen, back, shoulder caps, bracers),
    an amber unit stripe across the chest and round the left arm, armoured trousers with knee plates and thigh straps,
    a duty belt (pouches, a holstered sidearm), a helmet with a tinted visor (down, or raised: two pieces) and a radio
    pack some of them wear on the back. Built on both frames; the faces under the helmet vary (the helmet is fitted to
    every face of the frame with a buzz cut under it). The rifle is a held prop (assets/props/npc/security_rifle.glb)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    suit = top_shell(rig, 1.92, 0.011, 0.016)
    groups = {"Sec_Suit": suit, "Sec_Plate_Dark": collar(rig, 0.026, 0.044, lo=0.055, hi=0.035)}
    surf = C.Surface({"x": suit})
    a, b = BC.torso_axis(rig)
    extra = {}
    BC.plate(surf, a, b, 0.52, 0.9, -52, 52, extra, lift=0.004, thick=0.014, seed=11, plate_mat="Sec_Plate")
    BC.plate(surf, a, b, 0.33, 0.5, -42, 42, extra, lift=0.004, thick=0.011, seed=12, plate_mat="Sec_Plate_Dark")
    BC.plate(surf, a, b, 0.46, 0.9, 130, 230, extra, lift=0.004, thick=0.012, seed=13, plate_mat="Sec_Plate")
    add(extra, "Sec_Stripe", C.slab(surf, a, b, 0.76, 0.8, -50, 50, 0.0185, 0.003, nt=1, na=5))
    add(extra, "Sec_Stripe", C.slab(surf, a, b, 0.64, 0.71, 22, 36, 0.0185, 0.003, nt=1, na=1))             # the badge
    add(extra, "Sec_Plate_Dark", C.slab(surf, a, b, 0.25, 0.32, -60, 60, 0.004, 0.006, nt=1, na=6))         # the belt line
    for side in (".L", ".R"):
        add(extra, "Sec_Plate", arm_band(rig, side, 0.16, 0.1, 0.024, 0.038))                               # shoulder caps
        add(extra, "Sec_Plate_Dark", arm_band(rig, side, 1.72, 0.12, 0.02, 0.03))                           # bracers
        add(extra, "Sec_Suit_Dark", arm_band(rig, side, 1.0, 0.05, 0.018, 0.026))                           # elbow pads
    add(extra, "Sec_Stripe", arm_band(rig, ".L", 0.5, 0.03, 0.019, 0.024))
    publish(rig, "npc_guard_armor", "torso", "Ashfall Security Armour", build("npc_guard_armor", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    groups = {"Sec_Suit_Dark": tr, "Strap": BC.waistband(rig), "Sec_Plate": BC.knee_shells(rig, 0.012, 0.03, spread=0.12),
              "Webbing": BC.leg_bands(rig, (0.4, 0.62), 0.012, 0.017, width=0.013)}
    publish(rig, "npc_guard_trousers", "legs", "Ashfall Security Trousers", build("npc_guard_trousers", BC.dress(rig, "legs", groups, {}), {}))

    # the duty belt (Hips): over the armour's hem; pouches, a radio clip, a holstered sidearm on the right thigh
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    zb = hips.z + 0.055
    cen = Vector((0, hips.y + 0.01, 0))
    extra = {"Webbing": ring_shell(pts, zb + 0.025, zb - 0.025, cen, 0.03, 0.03, 0.01)}
    p, d = on_ring(pts(zb), cen, zb, 0, 0.041)
    add(extra, "Sec_Plate", box(p, (0.06, 0.012, 0.045), tangent_rot(d)))
    add(extra, "Sec_Stripe", box(p + d * 0.007, (0.03, 0.004, 0.012), tangent_rot(d)))
    for i, ang in enumerate((28, 58, 128, 160, 200, 232)):
        p, d = on_ring(pts(zb - 0.03), cen, zb - 0.03, ang, 0.055)
        add(extra, "Webbing" if i % 2 else "Sec_Suit_Dark", box(p, (0.065, 0.04, 0.08), tangent_rot(d)))
    legp = lambda z: band_points(body, z, 0.015, ("Legs",))
    zh = zb - 0.14
    p, d = on_ring(legp(zh), cen, zh, -92, 0.032)
    rot = tangent_rot(d)
    add(extra, "Sec_Suit_Dark", box(p, (0.07, 0.045, 0.19), rot))
    add(extra, "Webbing", box(p + Vector((0, 0, 0.115)), (0.02, 0.02, 0.06), rot))
    grip = p + Vector((0, 0, 0.11)) + rot @ Vector((-0.025, 0.0, 0.0))
    add(extra, "Gun_Metal", box(grip, (0.08, 0.032, 0.05), rot))
    publish(rig, "npc_guard_belt", "accessory", "Duty Belt", build("npc_guard_belt", {}, extra), "Hips")

    # the helmet (Head): a dome over the buzz cut, a skirt round the sides and back, a crest ridge, ear guards with a
    # lamp, an amber stripe; the visor down over the eyes, or raised onto the brow
    z0 = h.brow + 0.004
    ctr = h.c(z0)
    rx = max(h.reach(z0, 90.0), h.reach(z0, -90.0)) + 0.022
    ry = (h.reach(z0, 0.0) + h.reach(z0, 180.0)) / 2 + 0.024
    ctr.y += (h.reach(z0, 180.0) - h.reach(z0, 0.0)) / 2
    rz = h.hair_top - z0 + 0.024
    shell = {"Sec_Plate": C.ellipsoid_shell(ctr, Vector((rx, ry, rz)), 0, 90, 0.008, n_az=24, n_el=6)}
    add(shell, "Sec_Plate", head_ring(h, z0 + 0.006, z0 - 0.105, 0.022, 0.008, a0=78, a1=282, n=28))
    add(shell, "Sec_Plate_Dark", C.ellipsoid_shell(ctr, Vector((rx + 0.006, ry + 0.006, rz + 0.008)), 8, 88, 0.006, n_az=2, n_el=6, az0=-7, az1=7))
    add(shell, "Sec_Plate_Dark", C.ellipsoid_shell(ctr, Vector((rx + 0.003, ry + 0.003, rz)), 0, 6, 0.006, n_az=24, n_el=1))     # the rim
    add(shell, "Sec_Stripe", C.ellipsoid_shell(ctr, Vector((rx + 0.002, ry + 0.002, rz + 0.002)), 18, 24, 0.004, n_az=24, n_el=1))
    for sx in (1, -1):
        ec = Vector((h.cx + sx * (h.reach(h.ear, 90.0 * sx) + 0.02), h.cy, h.ear))
        add(shell, "Sec_Plate_Dark", cyl(ec - Vector((sx * 0.012, 0, 0)), ec + Vector((sx * 0.014, 0, 0)), 0.04, 12))
    lamp = Vector((h.cx + h.reach(h.ear, 90.0) + 0.04, h.cy - 0.02, h.ear + 0.03))
    add(shell, "Sec_Plate_Dark", box(lamp, (0.02, 0.05, 0.025)))
    add(shell, "Visor_Amber", box(lamp + Vector((0, -0.0255, 0)), (0.016, 0.002, 0.018)))
    for variant, (vt, vb, off) in (("down", (h.brow + 0.008, h.eye - 0.04, 0.03)), ("up", (z0 + 0.075, z0 + 0.02, rz * 0.0))):
        extra = {k: list(v) for k, v in shell.items()}
        if variant == "down":
            add(extra, "Sec_Visor", head_ring(h, vt, vb, off, 0.005, a0=-82, a1=82, n=24))
            add(extra, "Visor_Amber", head_ring(h, h.eye + 0.004, h.eye, off + 0.0015, 0.002, a0=-40, a1=40, n=12))
        else:
            vis = C.ellipsoid_shell(ctr, Vector((rx + 0.01, ry + 0.012, rz + 0.012)), 26, 52, 0.005, n_az=12, n_el=3, az0=-80, az1=80)
            add(extra, "Sec_Visor", vis)
        pid = "npc_guard_helmet" if variant == "down" else "npc_guard_helmet_open"
        publish(rig, pid, "accessory", "Security Helmet" + (" (visor up)" if variant == "up" else ""), build(pid, {}, extra), "Head")

    # the radio pack (UpperChest): a box on the back plate, a whip antenna over the left shoulder, a handset cable
    tpts = lambda z: band_points(body, z, 0.02, ("Torso",))
    back = lambda z: hips.y + 0.01 + support(tpts(z), Vector((0, hips.y + 0.01, z)), 180)
    zc = 1.26 if rig.body == "masculine" else 1.3
    by = back(zc) + 0.035
    extra = {"Sec_Suit_Dark": box(Vector((0.0, by + 0.05, zc)), (0.24, 0.1, 0.28))}
    add(extra, "Sec_Plate_Dark", box(Vector((0.0, by + 0.102, zc + 0.04)), (0.18, 0.006, 0.12)))
    add(extra, "Led_Green", box(Vector((0.06, by + 0.106, zc + 0.08)), (0.014, 0.004, 0.008)))
    add(extra, "Visor_Amber", box(Vector((0.03, by + 0.106, zc + 0.08)), (0.014, 0.004, 0.008)))
    add(extra, "Gun_Metal", cyl(Vector((0.09, by + 0.05, zc + 0.14)), Vector((0.11, by + 0.07, h.top + 0.42)), 0.005, 5))
    add(extra, "Gun_Metal", cyl(Vector((0.09, by + 0.05, zc + 0.13)), Vector((0.09, by + 0.05, zc + 0.17)), 0.014, 6))
    publish(rig, "npc_guard_radio", "accessory", "Radio Pack", build("npc_guard_radio", {}, extra), "UpperChest")


def kassius(rig, h):
    """Kassius Vol, the musician who has been taping the hum for years: a long worn coat (high collar, patched, open
    below the chest, tails to the shin) over a dark shirt, worn trousers, a harness on his back carrying a small
    transceiver and three little antennae with signal cables running over his shoulders and down the coat, and a big
    mane of long dark curls (a Head piece over a short base cut: the roster's hair colour). His instrument and amp are
    props (assets/props/npc/kassius_instrument.glb, kassius_amp.glb)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    shirt = top_shell(rig, 1.7, 0.004, 0.008, tuck=True)
    coat = top_shell(rig, 1.78, 0.013, 0.02, open_front=14)
    groups = {"Kassius_Shirt": shirt, "Kassius_Coat": coat, "Kassius_Coat_Dark": collar(rig, 0.03, 0.05, lo=0.06, hi=0.06)}
    surf = C.Surface({"x": coat})
    a, b = BC.torso_axis(rig)
    extra = {}
    for sx in (1, -1):                                                                                  # lapels
        add(extra, "Kassius_Coat_Dark", C.slab(surf, a, b, 0.68, 0.93, sx * 14, sx * 34, 0.003, 0.006, nt=3, na=2, wobble=0.002, seed=4 + sx))
    BC.patches(surf, a, b, [(0.45, 150, 0.12, 30), (0.66, 210, 0.08, 22), (0.38, -50, 0.08, 20), (0.58, 48, 0.07, 16)], extra,
               name="Kassius_Patch")
    add(extra, "Kassius_Coat_Dark", C.slab(surf, a, b, 0.35, 0.47, 40, 62, 0.003, 0.012, nt=2, na=2, seed=8))     # a pocket
    for side in (".L", ".R"):
        add(extra, "Kassius_Coat_Dark", arm_band(rig, side, 1.72, 0.09, 0.02, 0.03))                         # wide cuffs
    add(extra, "Kassius_Patch", arm_band(rig, ".R", 0.75, 0.06, 0.02, 0.026))
    publish(rig, "npc_kassius_coat", "torso", "Long Signal Coat", build("npc_kassius_coat", BC.dress(rig, "torso", groups, extra), extra))

    knee = rig.bones["LowerLeg.L"][0].z
    extra = {"Kassius_Coat": skirt(rig, hips.z + 0.08, knee - 0.2, 0.04, 0.14, a0=20, a1=340, rows=8)}
    publish(rig, "npc_kassius_coat_tails", "accessory", "Long Signal Coat (tails)", build("npc_kassius_coat_tails", {}, extra), "Hips", skirt=True)

    tr = trousers(rig)
    surf = C.Surface({"x": tr})
    extra = {}
    for side in (".L", ".R"):
        ul = BC.limb(rig, "UpperLeg", side)
        BC.patches(surf, ul[0], ul[1], [(0.6, 10 if side == ".L" else -20, 0.1, 36)], extra, name="Kassius_Patch")
    publish(rig, "npc_kassius_trousers", "legs", "Worn Trousers", build("npc_kassius_trousers", BC.dress(rig, "legs", {"Kassius_Trousers": tr, "Strap": BC.waistband(rig)}, extra), extra))

    # the signal harness (UpperChest): shoulder straps to a back frame, a transceiver box, three antennae with lit tips,
    # cables over the shoulders down the coat's front
    tpts = lambda z: band_points(body, z, 0.02, ("Torso",))
    back = lambda z: hips.y + 0.01 + support(tpts(z), Vector((0, hips.y + 0.01, z)), 180)
    front = lambda z: hips.y + 0.01 - support(tpts(z), Vector((0, hips.y + 0.01, z)), 0)
    zc = 1.25
    by = back(zc) + 0.045
    extra = {"Harness_Leather": box(Vector((0.0, by + 0.012, zc)), (0.26, 0.018, 0.3))}
    add(extra, "Gun_Metal", box(Vector((0.0, by + 0.05, zc - 0.02)), (0.16, 0.06, 0.13)))                     # transceiver
    for k, col in enumerate(("Led_Green", "Lens_Red", "Screen_Cyan")):
        add(extra, col, box(Vector((-0.05 + 0.05 * k, by + 0.081, zc + 0.02)), (0.012, 0.003, 0.008)))
    for x, top_z, col in ((-0.1, h.top + 0.16, "Lens_Red"), (0.02, h.top + 0.3, "Screen_Cyan"), (0.11, h.top + 0.08, "Led_Green")):
        base = Vector((x, by + 0.03, zc + 0.15))
        tip = Vector((x * 1.4, by + 0.07, top_z))
        add(extra, "Tool_Steel", cyl(base, base.lerp(tip, 0.45), 0.006, 5))
        add(extra, "Tool_Steel", cyl(base.lerp(tip, 0.45), tip, 0.0035, 5))
        add(extra, "Tool_Steel", cyl(base.lerp(tip, 0.45) - Vector((0, 0, 0.01)), base.lerp(tip, 0.45) + Vector((0, 0, 0.01)), 0.009, 6))
        add(extra, col, A.blob(tip, (0.011, 0.011, 0.011)))
    for sx in (1, -1):
        st = [Vector((sx * 0.1, by + 0.01, zc + 0.14)), Vector((sx * 0.105, back(fr.join - 0.04) + 0.018, fr.join - 0.01)),
              Vector((sx * 0.11, -0.05, fr.join + 0.022)), Vector((sx * 0.115, front(fr.join - 0.06) - 0.024, fr.join - 0.06)),
              Vector((sx * 0.13, front(1.3) - 0.026, 1.3)), Vector((sx * 0.17, front(1.2) + 0.01, 1.2))]
        add(extra, "Harness_Leather", A.tube(st, [0.012] * len(st), sides=4))
        cab = [Vector((sx * 0.05, by + 0.08, zc - 0.05)), Vector((sx * 0.14, by + 0.05, zc + 0.1)),
               Vector((sx * 0.16, back(fr.join - 0.03) + 0.03, fr.join + 0.0)), Vector((sx * 0.16, -0.05, fr.join + 0.045)),
               Vector((sx * 0.16, front(fr.join - 0.05) - 0.038, fr.join - 0.05)), Vector((sx * 0.15, front(1.34) - 0.045, 1.34)),
               Vector((sx * 0.13, front(1.22) - 0.05, 1.2)), Vector((sx * 0.1, front(1.12) - 0.04, 1.1))]
        add(extra, "Cable_Red" if sx > 0 else "Cable_Black", A.tube(cab, [0.006] * len(cab), sides=5))
    publish(rig, "npc_kassius_harness", "accessory", "Signal Harness", build("npc_kassius_harness", {}, extra), "UpperChest")

    # the mane (Head): a voluminous shell over the scalp and long curls round the sides and back to the shoulders,
    # the face left clear; Hair_* takes the roster's hair colour
    rng = __import__("random").Random(1977)
    z_line = h.brow + 0.02
    vol = lambda z, a_: h.reach(z, a_) + 0.03 + 0.012 * max(0.0, -math.cos(math.radians(a_)))
    zc0 = h.c(0)
    extra = {"Hair_Mane": C.ellipsoid_shell(Vector((h.cx, h.cy + 0.012, z_line)),
                                           Vector((h.reach(z_line, 90.0) + 0.055, (h.reach(z_line, 0) + h.reach(z_line, 180)) / 2 + 0.055,
                                                   h.hair_top - z_line + 0.06)), 0, 90, 0.012, n_az=24, n_el=6)}
    polys = []
    curls = 0
    zs = [z_line - 0.02 - 0.035 * i for i in range(9)]
    for i, z in enumerate(zs):
        lo_a = 62 if z > h.eye - 0.02 else 78 + 6 * i                     # the face stays clear; lower curls further back
        for k in range(18):
            a_ = lo_a + (360 - 2 * lo_a) * (k + rng.uniform(-0.3, 0.3)) / 17
            pts = h.at(z) or h.at(z, 0.03)
            r = support(pts, h.c(z), a_) if pts else 0.09
            r = max(r, 0.07) + 0.045 + 0.04 * (i / len(zs)) + rng.uniform(-0.006, 0.012)
            d = d_at(a_)
            c = Vector((h.cx, h.cy, z)) + d * r
            s = rng.uniform(0.028, 0.042) * (1.0 - 0.2 * i / len(zs))
            polys += A.blob(c, (s, s, s * 1.3), rot=Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, "Z"), seg=6, rings=4)
            if rng.random() < 0.35:
                polys += A.torus(c + d * s * 0.5, d, s * 0.7, s * 0.3, seg=7, sides=3)
            curls += 1
    for k in range(40):                                                 # curls over the crown and the hairline
        az = rng.uniform(-180, 180)
        el = math.radians(rng.uniform(15, 80))
        dd = Vector((math.sin(math.radians(az)) * math.cos(el), -math.cos(math.radians(az)) * math.cos(el), math.sin(el)))
        c = Vector((h.cx, h.cy + 0.012, z_line)) + Vector((dd.x * (h.reach(z_line, 90.0) + 0.06), dd.y * ((h.reach(z_line, 0) + h.reach(z_line, 180)) / 2 + 0.06),
                                                          dd.z * (h.hair_top - z_line + 0.065)))
        s = rng.uniform(0.026, 0.038)
        polys += A.blob(c, (s, s, s), seg=6, rings=4)
    add(extra, "Hair_Mane", polys)
    publish(rig, "npc_kassius_mane", "accessory", "Mane of Curls", build("npc_kassius_mane", {}, extra), "Head")


def tamsin(rig, h):
    """Old Tamsin: a blouse with sleeves rolled to the elbow, a long apron (bib, ties, a skirt to the knee with a pocket
    and stains), trousers, a ladle at her hip, her gray hair pulled back into a bun."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    blouse = top_shell(rig, 1.2, 0.005, 0.009, tuck=True)
    bust = rig.bones["Chest"][0].z
    groups = {"Cook_Blouse": blouse, "Apron": front_shell(rig, hips.z + 0.04, bust + 0.04, 0.35, 0.015, 0.02)}
    surf = C.Surface({"x": blouse})
    a, b = BC.torso_axis(rig)
    extra = {}
    for side in (".L", ".R"):
        add(extra, "Cook_Blouse", arm_band(rig, side, 1.15, 0.07, 0.01, 0.022))                         # rolled sleeves
    add(extra, "Apron", C.band(surf, a, b, 0.33, 0.025, 0.012, 0.004))                                    # the waist tie
    s0 = Vector((0.0, rig.bones["Neck"][0].y, fr.join - 0.01))
    for sx in (1, -1):                                                                                  # the neck strap
        strap = [Vector((sx * 0.065, s0.y - 0.06, bust + 0.03)), Vector((sx * 0.06, s0.y - 0.055, fr.join - 0.02)),
                 Vector((sx * 0.055, s0.y + 0.0, fr.join + 0.005)), Vector((0, s0.y + 0.055, fr.join - 0.005))]
        add(extra, "Apron", A.tube(strap, [0.006] * 4, sides=4))
    publish(rig, "npc_tamsin_blouse", "torso", "Cook's Blouse and Apron", build("npc_tamsin_blouse", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    publish(rig, "npc_tamsin_trousers", "legs", "Cook's Trousers", build("npc_tamsin_trousers", BC.dress(rig, "legs", {"Cook_Trousers": tr, "Strap": BC.waistband(rig)}, {}), {}))

    # the apron's skirt (Hips): the front, waist to knee, a pocket, stains
    knee = rig.bones["LowerLeg.L"][0].z
    z0 = hips.z + 0.05
    z1, o0, o1 = knee - 0.04, 0.045, 0.11
    extra = {"Apron": skirt(rig, z0, z1, o0, o1, a0=-80, a1=80)}
    off = lambda z: o0 + (o1 - o0) * (z0 - z) / (z0 - z1) + 0.004
    legp = legs_points(body)
    cen = Vector((0, hips.y + 0.01, 0))
    zp = z0 - 0.14
    p, d = on_ring(legp(zp), cen, zp, 12, off(zp))
    add(extra, "Apron", box(p, (0.13, 0.008, 0.1), tangent_rot(d)))
    for i, (zz, ang, w) in enumerate(((z0 - 0.08, -30, 0.05), (z0 - 0.25, 20, 0.04), (z0 - 0.33, -10, 0.035))):
        p, d = on_ring(legp(zz), cen, zz, ang, off(zz))
        add(extra, "Apron_Stain", box(p, (w, 0.004, w * 0.8), tangent_rot(d)))
    publish(rig, "npc_tamsin_apron", "accessory", "Apron", build("npc_tamsin_apron", {}, extra), "Hips", skirt=True)

    # the ladle at her left hip, hung from the apron tie
    extra = {}
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    p, d = on_ring(pts(z0), cen, z0, 90, 0.05)
    rot = tangent_rot(d)
    add(extra, "Ladle_Steel", A.torus(p + Vector((0, 0, 0.01)), d.cross(UP), 0.012, 0.003, seg=8, sides=3))
    bowl = p + Vector((0, 0, -0.25)) + d * 0.02
    add(extra, "Ladle_Steel", cyl(p, bowl + Vector((0, 0, 0.035)), 0.005, 6))
    add(extra, "Ladle_Steel", C.ellipsoid_shell(bowl, Vector((0.042, 0.042, 0.035)), -90, 0, 0.003, n_az=12, n_el=3))
    publish(rig, "npc_tamsin_ladle", "accessory", "Ladle", build("npc_tamsin_ladle", {}, extra), "Hips")

    # the bun (Head): her pulled-back hair gathered at the back of the head, two pins through it
    bz = h.top - 0.012                       # (high on the crown: it shows over her head from the front too)
    by = h.cy + h.reach(bz, 180.0) * 0.55
    c = Vector((h.cx, by, bz))
    extra = {"Hair_Bun": A.blob(c, (0.052, 0.045, 0.045), seg=10, rings=6)}
    add(extra, "Hair_Bun", A.torus(c + Vector((0, -0.012, 0)), Vector((0, 1, 0.3)), 0.036, 0.012, seg=10, sides=5))
    for sx in (1, -1):
        add(extra, "Hairpin", cyl(c + Vector((-sx * 0.06, 0.01, -0.02)), c + Vector((sx * 0.06, 0.01, 0.03)), 0.003, 4))
    publish(rig, "npc_tamsin_bun", "accessory", "Hair Bun", build("npc_tamsin_bun", {}, extra), "Head")


def hollis(rig, h):
    """Barkeep Hollis Crane: a shirt with the sleeves rolled up, a buttoned bar vest, dark trousers, a dark half apron
    with a rag in its pocket, a striped bar towel over his right shoulder."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    shirt = top_shell(rig, 1.25, 0.004, 0.008, tuck=True)
    vest = vest_shell(rig, 0.012, 0.018, open_front=0.0, below=0.06)
    groups = {"Bar_Shirt": shirt, "Bar_Vest": vest, "Bar_Shirt_Collar": collar(rig, 0.01, 0.018, lo=0.03, hi=0.03)}
    C.MATERIALS["Bar_Shirt_Collar"] = C.MATERIALS["Bar_Shirt"]
    surf = C.Surface({"x": vest})
    a, b = BC.torso_axis(rig)
    extra = {}
    pts = C.slab_points(surf, a, b, [0.32, 0.45, 0.58, 0.71, 0.84], [-3], 0.0)
    add(extra, "Button_Brass", C.bolts(pts, 0.011))
    for i, g in enumerate((-40, 40)):
        add(extra, "Bar_Vest", C.slab(surf, a, b, 0.36, 0.42, g - 10, g + 10, 0.002, 0.005, nt=1, na=2, seed=i))  # welt pockets
    for side in (".L", ".R"):
        add(extra, "Bar_Shirt", arm_band(rig, side, 1.2, 0.07, 0.01, 0.022))                            # rolled sleeves
    publish(rig, "npc_hollis_vest", "torso", "Bar Vest", build("npc_hollis_vest", BC.dress(rig, "torso", groups, extra), extra))

    tr = trousers(rig)
    publish(rig, "npc_hollis_trousers", "legs", "Bar Trousers", build("npc_hollis_trousers", BC.dress(rig, "legs", {"Bar_Trousers": tr, "Strap": BC.waistband(rig)}, {}), {}))

    # the towel (UpperChest): folded over the right shoulder, hanging down the chest and the back
    vs = C.Surface({"x": vest + shirt})
    sh = rig.bones["Shoulder.R"][0]
    ax0 = Vector((-0.03, sh.y + 0.005, sh.z + 0.03))
    ax1 = Vector((-0.3, sh.y + 0.005, sh.z + 0.03))
    extra = {"Towel": C.slab(vs, ax0, ax1, 0.28, 0.6, -78, 250, 0.003, 0.014, nt=2, na=16, wobble=0.002, seed=3)}
    for t in (0.33, 0.55):
        add(extra, "Towel_Stripe", C.slab(vs, ax0, ax1, t - 0.015, t + 0.015, -79, 251, 0.0035, 0.0145, nt=1, na=16))
    publish(rig, "npc_hollis_towel", "accessory", "Bar Towel", build("npc_hollis_towel", {}, extra), "UpperChest")

    # the bar apron (Hips): a dark half apron, waist to above the knee, with a tie and a pocket holding a rag
    knee = rig.bones["LowerLeg.L"][0].z
    z0, z1, o0, o1 = BL.BELT[rig.body] - BL.WAISTBAND / 2, knee + 0.06, 0.035, 0.09
    extra = {"Bar_Apron": skirt(rig, z0, z1, o0, o1, a0=-70, a1=70)}
    pts = lambda z: band_points(body, z, 0.015, ("Torso", "Legs"))
    cen = Vector((0, hips.y + 0.01, 0))
    extra["Bar_Apron"] += ring_shell(pts, z0 + 0.012, z0 - 0.012, cen, 0.03, 0.03, 0.006)
    zp = z0 - 0.12
    p, d = on_ring(legs_points(body)(zp), cen, zp, -25, o0 + (o1 - o0) * 0.12 / (z0 - z1) + 0.005)
    add(extra, "Bar_Apron", box(p, (0.12, 0.01, 0.09), tangent_rot(d)))
    add(extra, "Towel", box(p + Vector((0.01, 0, 0.06)) + d * 0.004, (0.05, 0.012, 0.05), tangent_rot(d)))
    publish(rig, "npc_hollis_apron", "accessory", "Bar Apron", build("npc_hollis_apron", {}, extra), "Hips", skirt=True)


def sol(rig, h):
    """Trader Sol: a layered trader coat (long sleeves, wide cuffs, a scarf, a sash), coat tails to the shin, trousers,
    goggles pushed up on her forehead and a huge frame pack hung with wares (pots, a lantern, rolled rugs, cups)."""
    body, fr, hips, torso, arms, pelvis = body_parts(rig)
    shirt = top_shell(rig, 1.7, 0.004, 0.008, tuck=True)
    coat = top_shell(rig, 1.62, 0.013, 0.02, open_front=10)
    groups = {"Trader_Shirt": shirt, "Trader_Coat": coat, "Trader_Scarf": collar(rig, 0.024, 0.04, lo=0.08, hi=0.035)}
    surf = C.Surface({"x": coat})
    a, b = BC.torso_axis(rig)
    extra = {}
    add(extra, "Trader_Sash", C.band(surf, a, b, 0.3, 0.05, 0.002, 0.006))
    add(extra, "Trader_Scarf", C.slab(surf, a, b, 0.6, 0.86, 12, 30, 0.004, 0.01, nt=3, na=2, wobble=0.003, seed=9))  # scarf end
    BC.patches(surf, a, b, [(0.5, 140, 0.1, 30), (0.7, -60, 0.07, 18)], extra)
    for side in (".L", ".R"):
        add(extra, "Trader_Sash", arm_band(rig, side, 1.56, 0.08, 0.022, 0.034))                         # wide cuffs
    publish(rig, "npc_sol_coat", "torso", "Layered Trader Coat", build("npc_sol_coat", BC.dress(rig, "torso", groups, extra), extra))

    knee = rig.bones["LowerLeg.L"][0].z
    extra = {"Trader_Coat": skirt(rig, hips.z + 0.06, knee - 0.15, 0.04, 0.13, a0=18, a1=342, rows=7)}
    publish(rig, "npc_sol_coat_tails", "accessory", "Layered Trader Coat (tails)", build("npc_sol_coat_tails", {}, extra), "Hips", skirt=True)

    tr = trousers(rig)
    publish(rig, "npc_sol_trousers", "legs", "Trader Trousers", build("npc_sol_trousers", BC.dress(rig, "legs", {"Trader_Trousers": tr, "Strap": BC.waistband(rig)}, {}), {}))

    # the goggles (Head): a strap round the head over the brows, two lenses pushed up on the forehead
    zf = h.brow + 0.035
    extra = {"Strap": head_ring(h, zf + 0.012, zf - 0.012, 0.006, 0.005)}
    fy = h.front(zf)
    for sx in (1, -1):
        c = Vector((h.cx + sx * 0.033, fy - 0.012, zf + 0.004))
        ax = Vector((0, -1, 0.55)).normalized()
        add(extra, "Brass", cyl(c - ax * 0.004, c + ax * 0.02, 0.024, 10))
        add(extra, "Goggle_Lens", cyl(c + ax * 0.02, c + ax * 0.023, 0.019, 10))
    add(extra, "Brass", box(Vector((h.cx, fy - 0.014, zf + 0.004)), (0.02, 0.012, 0.01)))
    publish(rig, "npc_sol_goggles", "accessory", "Pushed-Up Goggles", build("npc_sol_goggles", {}, extra), "Head")

    # the pack (UpperChest): a frame pack on her back, a bedroll on top, frame poles above her head, wares hung off it,
    # straps over the shoulders
    tpts = lambda z: band_points(body, z, 0.02, ("Torso",))
    back = lambda z: hips.y + 0.01 + support(tpts(z), Vector((0, hips.y + 0.01, z)), 180)
    front = lambda z: hips.y + 0.01 - support(tpts(z), Vector((0, hips.y + 0.01, z)), 0)
    by = back(1.3) + 0.03
    zc = 1.22
    extra = {"Pack_Canvas": box(Vector((0, by + 0.15, zc)), (0.4, 0.28, 0.5))}
    add(extra, "Pack_Canvas", box(Vector((0, by + 0.31, zc - 0.08)), (0.3, 0.06, 0.26)))                   # front pocket
    add(extra, "Strap", box(Vector((0, by + 0.295, zc + 0.12)), (0.42, 0.012, 0.03)))
    add(extra, "Rug_Red", cyl(Vector((-0.27, by + 0.14, zc + 0.31)), Vector((0.27, by + 0.14, zc + 0.31)), 0.07, 10))  # bedroll
    add(extra, "Strap", A.torus(Vector((0.14, by + 0.14, zc + 0.31)), Vector((1, 0, 0)), 0.073, 0.006, seg=10, sides=3))
    add(extra, "Strap", A.torus(Vector((-0.14, by + 0.14, zc + 0.31)), Vector((1, 0, 0)), 0.073, 0.006, seg=10, sides=3))
    for sx in (1, -1):
        add(extra, "Pack_Frame", cyl(Vector((sx * 0.21, by + 0.06, zc - 0.3)), Vector((sx * 0.21, by + 0.06, h.top + 0.28)), 0.012, 6))
    add(extra, "Pack_Frame", cyl(Vector((-0.27, by + 0.06, h.top + 0.22)), Vector((0.27, by + 0.06, h.top + 0.22)), 0.011, 6))  # crossbar
    ztop = h.top + 0.22
    # hung from the crossbar: a lantern and a kettle; on the sides: a pot, cups, a rolled rug
    add(extra, "Strap", cyl(Vector((0.25, by + 0.06, ztop)), Vector((0.25, by + 0.06, ztop - 0.14)), 0.003, 4))
    add(extra, "Brass", box(Vector((0.25, by + 0.06, ztop - 0.19)), (0.07, 0.07, 0.1)))
    add(extra, "Lantern_Amber", box(Vector((0.25, by + 0.06, ztop - 0.19)), (0.074, 0.05, 0.075)))
    add(extra, "Strap", cyl(Vector((-0.24, by + 0.06, ztop)), Vector((-0.24, by + 0.06, ztop - 0.1)), 0.003, 4))
    add(extra, "Copper", A.blob(Vector((-0.24, by + 0.06, ztop - 0.15)), (0.055, 0.055, 0.045), seg=8, rings=4))
    add(extra, "Copper", cyl(Vector((-0.2, by + 0.06, ztop - 0.15)), Vector((-0.16, by + 0.06, ztop - 0.12)), 0.008, 5))
    add(extra, "Gun_Metal", cyl(Vector((0.25, by + 0.15, zc - 0.05)), Vector((0.33, by + 0.15, zc - 0.05)), 0.08, 10))     # pot
    add(extra, "Gun_Metal", cyl(Vector((0.33, by + 0.15, zc - 0.05)), Vector((0.42, by + 0.15, zc - 0.05)), 0.012, 4))
    for i, zz in enumerate((zc + 0.12, zc + 0.02)):
        add(extra, "Brass" if i else "Copper", cyl(Vector((-0.235, by + 0.1 + 0.08 * i, zz)), Vector((-0.235, by + 0.1 + 0.08 * i, zz - 0.07)), 0.03, 8))
    add(extra, "Rug_Blue", cyl(Vector((-0.27, by + 0.2, zc - 0.28)), Vector((-0.27, by + 0.2, zc + 0.24)), 0.055, 8))
    # the shoulder straps: from the pack's top over each shoulder, down the front to under the arm
    for sx in (1, -1):
        st = [Vector((sx * 0.1, by + 0.01, zc + 0.2)), Vector((sx * 0.1, back(fr.join - 0.04) + 0.01, fr.join - 0.01)),
              Vector((sx * 0.105, -0.05, fr.join + 0.01)), Vector((sx * 0.11, front(fr.join - 0.06) - 0.014, fr.join - 0.06)),
              Vector((sx * 0.13, front(1.3) - 0.016, 1.3)), Vector((sx * 0.16, front(1.2) + 0.03, 1.2))]
        add(extra, "Pack_Frame", A.tube(st, [0.011] * len(st), sides=4))
    publish(rig, "npc_sol_pack", "accessory", "Trader's Frame Pack", build("npc_sol_pack", {}, extra), "UpperChest")


## npc id -> [(frame, face (or faces), hair, builder)]: the faces and hair must match the NPC's roster look (data/npc_roster.cfg),
## so the head pieces fit them
NPCS = {
    "mira": [("feminine", "f_head_sharp", "f_hair_short_crop", mira)],
    "kael": [("masculine", "m_head_rugged", "m_hair_short_crop", kael)],
    "iri": [("feminine", "f_head_soft", "f_hair_ponytail", iri)],
    "cyrus": [("masculine", "m_head_lean", "m_hair_slicked_back", cyrus)],
    "pip": [("masculine", "m_head_rugged", "m_hair_messy", pip)],
    "tamsin": [("feminine", "f_head_standard", "f_hair_slicked_back", tamsin)],
    "hollis": [("masculine", "m_head_standard", "m_hair_top_knot", hollis)],
    "sol": [("feminine", "f_head_standard", "f_hair_braids", sol)],
    "kassius": [("masculine", "m_head_lean", "", kassius)],
    # Ashfall Security: both frames, every face of the frame under the helmet (a buzz cut)
    "guard": [("masculine", ["m_head_rugged", "m_head_lean", "m_head_standard"], "m_hair_buzz", guard),
              ("feminine", ["f_head_standard", "f_head_sharp", "f_head_soft"], "f_hair_buzz", guard)],
}


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            pieces.update(json.load(f).get("pieces", {}))
    for body in ("masculine", "feminine"):
        todo = [(n, spec) for n, specs in NPCS.items() for spec in specs if spec[0] == body and (not only or n in only)]
        if not todo:
            continue
        BC.BODY[body] = BL.Body(BL.Frame(body))          # (resets the scene)
        rig = C.Rig(body)
        rig.part("Casual", "Body")
        for n, (_, face, hair, fn) in todo:
            for k in [k for k in pieces if k.startswith("%s_npc_%s_" % (body[0], n))]:
                del pieces[k]
            fn(rig, Head(body, face, hair))
    os.makedirs(NPC_DIR, exist_ok=True)
    with open(MANIFEST, "w") as f:
        json.dump({"_about": "NPC gear built by tools/blender/gear/build_npc_gear.py (pack character space): each named NPC's own "
                   "garments (weights_from \"body\") and rigid accessories (weights_from \"bone:<Bone>\"); "
                   "tools/convert_clothing_parts.gd turns them into character parts of class npc_gear.", "pieces": pieces},
                  f, indent="\t", sort_keys=True)
    print("[npc_gear] %d pieces -> %s" % (len(pieces), NPC_DIR))


# (tools/blender/gear/build_families.py imports this file for its head and belt helpers)
if __name__ == "__main__":
    main()
