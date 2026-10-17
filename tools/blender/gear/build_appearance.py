## The character appearance library (heads made fully customizable in the creator), built headless from the
## Quaternius packs (assets/packs/, not in git) plus generated pieces:
##   blender -b --factory-startup --python tools/blender/gear/build_appearance.py [-- --preview <dir>]
## Writes, per frame (masculine = Frame A, feminine = Frame B):
##   assets/gear/appearance/<body>.blend          the source: every piece, marked as an asset (catalog Appearance/<Slot>,
##                                                tags hollowfront-appearance, the slot, the frame, the style)
##   assets/gear/appearance/<body>/<id>.glb       each piece alone (+Y up, flat-shaded, role-named materials)
##   assets/gear/appearance/manifest.json         every piece: body, slot, style, display name, class, the face it is
##                                                fitted to, hides; and how the packs' old outfit heads map to pieces
## then tools/convert_appearance_parts.gd skins them onto the frames (committed parts in assets/characters/appearance/).
##
## Pieces (slot: what):
##   head         bald faces, three face types per frame: the pack face split from its hair (Frame B's open scalp
##                closed with a generated cranium) and two variants shaped from it (jaw, cheekbones, brow, chin); every
##                face type gets its own generated nose (bridge, tip, nostril planes: NOSE) and mouth (tinted lips and a
##                dark mouth line: MOUTH), the pack's loose nose island dropped, its ears' bases sunk into the head and
##                the neck trimmed under the torso's top (repair_face); hair is sealed to the scalp (no light leaks)
##   hair         a library fitted to each frame (buzz cut ... bald = no piece) plus the packs' original styles
##   facial_hair  Frame A, per face type: stubble, full beard, short boxed beard, goatee, mustache, mutton chops,
##                braided beard
##   brows        per face type: the pack's own plus thick, thin, arched, stern, scar-split
##   scar         per face type: cheek, eye, lip            eyewear: eyepatch, ocular implant (glowing lens)
##   face_paint   per face type: decals projected on the face (war stripe, cheek marks, chin lines, brow sigil, half mask)
##   piercing     per face type: ear hoops, ear studs, nose ring, brow bar, full set
##   headwear     the packs' hats and helmets, split off their heads (hides hair / facial hair / the face): NPC looks
##                only -- players get them as Headgear items (build_pack_headgear.py)
import os, sys, json, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector, Matrix, Quaternion

import gear_lib as G
import appearance_lib as A

FRAMES = {
    "masculine": {
        "prefix": "m", "name": "Frame A", "face_source": "Adventurer", "eye_mat": "Eye", "brow_src": ("Adventurer", "Eyebrows"),
        "center": (0.0, -0.052, 1.700), "mouth_z": 1.622, "nose_bottom": 1.637, "chin_z": 1.597,
        # the face's neck below this is trimmed (inside the body; it poked out at the collar)
        "neck_cut": 1.525,
        # hairline height (z) by |azimuth| from the face (degrees): forehead, temples, above the ears, nape
        "hairline": [(0, 1.752), (30, 1.749), (50, 1.739), (70, 1.724), (95, 1.718), (112, 1.695), (130, 1.65), (155, 1.618), (180, 1.612)],
        "pack_hair": {"adventurer": ["Hair"], "beach": ["Hair"], "casual": ["Hair"], "casual2": ["Hair"], "suit": ["Hair"],
                      "punk": ["Red", "Red_Dark"]},
        # NPC looks only (the roster): players wear these as Headgear items (build_pack_headgear.py)
        "headwear": {"worker_hardhat": ("Worker", ["Worker_Yellow"], "npc_only", ["hair"], "Hard Hat"),
                     "farmer_hat": ("Farmer", ["Beige", "Red"], "npc_only", ["hair"], "Straw Hat"),
                     "spacesuit_helmet": ("Spacesuit", None, "npc_only", ["hair", "facial_hair", "face"], "Spacesuit Helmet"),
                     "swat_helmet": ("Swat", None, "npc_only", ["hair", "facial_hair", "face"], "Tactical Helmet")},
        "variants": {"rugged": "Rugged", "lean": "Lean"},
        "beards": True,
    },
    "feminine": {
        "prefix": "f", "name": "Frame B", "face_source": "Casual", "eye_mat": "Brown", "brow_src": ("Casual", "Hair_Brown"),
        "center": (0.0, -0.058, 1.692), "mouth_z": 1.616, "nose_bottom": 1.630, "chin_z": 1.590,
        "neck_cut": 1.535,
        "hairline": [(0, 1.748), (30, 1.745), (50, 1.735), (70, 1.72), (95, 1.714), (112, 1.69), (130, 1.645), (155, 1.612), (180, 1.605)],
        "pack_hair": {"adventurer": ["Hair_Brown"], "casual": ["Hair_Blond"], "formal": ["Red"], "punk": ["Pink"],
                      "scifi": ["Hair_Black"], "soldier": ["Hair_Brown"], "worker": ["DarkBrown"]},
        "headwear": {"worker_hardhat": ("Worker", ["Worker_Yellow"], "npc_only", ["hair"], "Hard Hat"),
                     "scifi_headset": ("SciFi", ["Blue"], "npc_only", [], "Comms Headset")},
        "variants": {"sharp": "Sharp", "soft": "Soft"},
        "beards": False,
    },
}
## Outfits whose old head part ids (m_<outfit>_head) map onto pieces (legacy saves and roster entries).
LEGACY_OUTFITS = {
    "masculine": ["adventurer", "beach", "casual", "casual2", "farmer", "punk", "spacesuit", "suit", "swat", "worker"],
    "feminine": ["adventurer", "casual", "formal", "punk", "scifi", "soldier", "suit", "worker"],
}
HAIR_NAMES = {"buzz": "Buzz Cut", "short_crop": "Short Crop", "slicked_back": "Slicked Back", "mohawk": "Mohawk",
              "top_knot": "Shaved Sides, Top Knot", "ponytail": "Ponytail", "long_tied": "Long, Tied Back",
              "braids": "Braids", "dreadlocks": "Dreadlocks", "bob": "Bob", "messy": "Messy"}
BEARD_NAMES = {"stubble": "Stubble", "full": "Full Beard", "boxed": "Short Boxed Beard", "goatee": "Goatee",
               "mustache": "Mustache", "mutton_chops": "Mutton Chops", "braided": "Braided Beard"}
BROW_NAMES = {"original": "Natural", "thick": "Thick", "thin": "Thin", "arched": "Arched", "stern": "Stern", "split": "Scar-Split"}
SCAR_NAMES = {"cheek": "Cheek Scar", "eye": "Eye Scar", "lip": "Lip Scar"}
EYEWEAR_NAMES = {"eyepatch": "Eyepatch", "ocular_implant": "Ocular Implant"}
PAINT_NAMES = {"war_stripe": "War Stripe", "cheek_marks": "Cheek Marks", "chin_lines": "Chin Tattoo", "brow_sigil": "Brow Sigil",
               "half_mask": "Half Mask"}
PIERCING_NAMES = {"ear_hoops": "Ear Hoops", "ear_studs": "Ear Studs", "nose_ring": "Nose Ring", "brow_bar": "Brow Bar",
                  "full_set": "Full Set"}

APPEARANCE_CATS = {slot: uid for slot, (uid, _) in G.APPEARANCE_CATS.items()}
CAT_TITLES = {slot: title for slot, (_, title) in G.APPEARANCE_CATS.items()}


# ================================================================ faces

def boundary_loops(ob):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    edges = [e for e in bm.edges if e.is_boundary]
    adj = {}
    for e in edges:
        a, b = e.verts
        adj.setdefault(a.index, []).append(b.index)
        adj.setdefault(b.index, []).append(a.index)
    co = {v.index: ob.matrix_world @ v.co for v in bm.verts}
    seen, loops = set(), []
    for start in adj:
        if start in seen:
            continue
        loop, prev, cur = [start], None, start
        seen.add(start)
        while True:
            nxt = [n for n in adj[cur] if n != prev and n not in seen]
            if not nxt:
                break
            prev, cur = cur, nxt[0]
            seen.add(cur)
            loop.append(cur)
        loops.append([co[i] for i in loop])
    bm.free()
    return loops


def fit_ellipsoid(points, c):
    """Axis-aligned ellipsoid radii (a, b, c) about centre c fitted to `points` (least squares on 1/a^2 ...)."""
    M = Matrix(((0.0,) * 3,) * 3)
    rhs = Vector((0.0, 0.0, 0.0))
    for p in points:
        q = p - c
        row = Vector((q.x * q.x, q.y * q.y, q.z * q.z))
        for i in range(3):
            for j in range(3):
                M[i][j] += row[i] * row[j]
            rhs[i] += row[i]
    k = M.inverted() @ rhs
    return Vector(tuple(1.0 / math.sqrt(max(x, 1e-6)) for x in k))


def close_scalp(face_polys, c, template, template_c):
    """Frame B's pack face is open over the top and back (its hair covered it): closes the biggest high boundary loop
    with a dome of rings, each ring slerped towards the loop's pole and pushed onto Frame A's skull shape (`template`,
    a HeadSurface about `template_c`) scaled to fit the opening, so the bald head has a clean, round cranium."""
    tmp = A.mesh_object("_scalp_tmp", face_polys)
    loops = boundary_loops(tmp)
    A.remove(tmp)
    loop = max((l for l in loops if sum(p.z for p in l) / len(l) > c.z), key=len)
    dirs = [(p - c).normalized() for p in loop]
    pole = sum(dirs, Vector()).normalized()
    ks = sorted((p - c).length / template.outer(d) for p, d in zip(loop, dirs) if template.outer(d))
    k = ks[len(ks) // 2]

    def target(d):
        r = template.outer(d)
        return k * r if r else None

    N = 6
    rings = [loop]
    for i in range(1, N):
        t = i / N
        ring = []
        for p, d in zip(loop, dirs):
            q = d.rotation_difference(pole)
            dd = Quaternion().slerp(q, t) @ d
            r0 = (p - c).length
            r = r0 + ((target(dd) or r0) - r0) * A.smoothstep(0.0, 0.5, t)
            ring.append(c + dd * r)
        rings.append(ring)
    apex = c + pole * target(pole)
    polys = []
    n = len(loop)
    for i in range(N - 1):
        for j in range(n):
            j2 = (j + 1) % n
            polys.append([rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j]])
    for j in range(n):
        polys.append([rings[-1][j], rings[-1][(j + 1) % n], apex])
    out = {kk: list(v) for kk, v in face_polys.items()}
    out["Skin"] = out["Skin"] + polys
    return out


def push_out(groups, surf, margin=0.003):
    """Moves hair vertices that sit inside the head (a HeadSurface) out to `margin` above its surface."""
    out = {}
    for name, polys in groups.items():
        cache = {}
        new = []
        for pp in polys:
            q = []
            for v in pp:
                key = (round(v.x, 5), round(v.y, 5), round(v.z, 5))
                if key not in cache:
                    d = v - surf.c
                    r = surf.outer(d)
                    cache[key] = surf.c + d.normalized() * (r + margin) if r and d.length < r + margin else v
                q.append(cache[key])
            new.append(q)
        out[name] = new
    return out


def bump_field(bumps):
    """A displacement field: sum of gaussian bumps [(centre, radius, delta(p) -> Vector)]; mirrored bumps listed twice."""
    def F(p):
        d = Vector()
        for centre, radius, delta in bumps:
            w = math.exp(-((p - centre).length / radius) ** 2)
            if w > 1e-4:
                d += delta(p) * w
        return d
    return F


def variant_field(body, kind, lm):
    ex, ez = lm["eye_x"], lm["eye_z"]
    nose = lm["nose"]
    mz, cz = lm["mouth_z"], lm["chin_z"]
    sx = lambda p: 1.0 if p.x >= 0 else -1.0
    b = []
    if kind == "rugged":            # wide square jaw, heavy brow ridge, broad nose, strong chin
        for s in (1, -1):
            b.append((Vector((s * 0.068, -0.085, cz + 0.022)), 0.034, lambda p: Vector((sx(p) * 0.015, -0.003, -0.003))))
            b.append((Vector((s * ex, -0.16, ez + 0.02)), 0.024, lambda p: Vector((0, -0.007, 0.0015))))
        b.append((Vector((0, -0.14, cz + 0.004)), 0.026, lambda p: Vector((0, -0.009, -0.006))))
    elif kind == "lean":            # hollow cheeks, long chin, long sharp nose
        for s in (1, -1):
            b.append((Vector((s * 0.068, -0.11, mz + 0.03)), 0.024, lambda p: Vector((-sx(p) * 0.01, 0.003, 0))))
        b.append((Vector((0, -0.13, cz)), 0.028, lambda p: Vector((0, -0.005, -0.013))))
    elif kind == "sharp":           # high cheekbones, pointed chin, narrow jaw
        for s in (1, -1):
            b.append((Vector((s * 0.07, -0.12, ez - 0.02)), 0.022, lambda p: Vector((sx(p) * 0.008, -0.005, 0.0015))))
            b.append((Vector((s * 0.06, -0.09, cz + 0.02)), 0.03, lambda p: Vector((-sx(p) * 0.009, 0, 0))))
        b.append((Vector((0, -0.13, cz + 0.004)), 0.022, lambda p: Vector((-p.x * 0.3, -0.007, -0.007))))
    elif kind == "soft":            # full round cheeks, soft jaw, small nose
        for s in (1, -1):
            b.append((Vector((s * 0.066, -0.11, mz + 0.012)), 0.03, lambda p: Vector((sx(p) * 0.011, -0.005, 0))))
        b.append((Vector((0, -0.135, cz + 0.006)), 0.026, lambda p: Vector((0, 0.003, 0.004))))
    return bump_field(b)


def deform_polys(groups, F):
    out = {}
    for k, polys in groups.items():
        out[k] = [[v + F(v) for v in p] for p in polys]
    return out


# ================================================================ face repairs, nose, mouth

## Generated noses per face type (m): half-width at the nostril wings, the tip's projection out of the face, the
## bridge's half-width, the tip's height over the nose bottom; round: a blunter, rounder tip (extra points)
NOSE = {"standard": {"masculine": (0.017, 0.024, 0.008, 0.008, False), "feminine": (0.0145, 0.021, 0.0065, 0.007, False)},
        "rugged": (0.021, 0.024, 0.0105, 0.007, False), "lean": (0.0135, 0.026, 0.0062, 0.01, False),
        "sharp": (0.0112, 0.022, 0.005, 0.009, False), "soft": (0.0155, 0.0185, 0.0078, 0.006, True)}
## Mouths per face type: half-width, upper and lower lip heights, how far the lips stand out (m)
MOUTH = {"standard": {"masculine": (0.021, 0.005, 0.0065, 0.0026), "feminine": (0.0195, 0.0058, 0.0075, 0.003)},
         "rugged": (0.023, 0.0045, 0.006, 0.0024), "lean": (0.02, 0.0042, 0.0055, 0.0022),
         "sharp": (0.018, 0.005, 0.0065, 0.0028), "soft": (0.021, 0.0068, 0.0085, 0.0034)}


def _pick(table, kind, body):
    v = table[kind]
    return v[body] if isinstance(v, dict) else v


def hull_polys(points):
    """The convex hull of `points` as polygons (outward), via bmesh."""
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in points]
    bmesh.ops.convex_hull(bm, input=vs)
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    out = [[v.co.copy() for v in f.verts] for f in bm.faces]
    bm.free()
    return out


def _open_edges(polys):
    """{edge key: (a, b) positions} of the edges used by one polygon only."""
    count, pos = {}, {}
    for p in polys:
        for i in range(len(p)):
            a, b = p[i], p[(i + 1) % len(p)]
            k = tuple(sorted((A._key(a), A._key(b))))
            count[k] = count.get(k, 0) + 1
            pos[k] = (a, b)
    return {k: pos[k] for k, n in count.items() if n == 1}


def repair_face(face_groups, cfg, c, lm):
    """The pack face made whole: its nose (an open island resting on the face, a thin sliver that leaks light at its
    edge) is dropped for a generated one (nose()); every other loose island (Frame A's ears) has its open base sunk
    4 mm into the head, so nothing shows between them; the neck below the torso's top (it poked out at the collar) is
    trimmed."""
    skin = face_groups["Skin"]
    isl = sorted(A.islands(skin), key=len, reverse=True)
    main, rest = isl[0], isl[1:]
    keep = list(main)
    for polys in rest:
        vs = [v for p in polys for v in p]
        mid = sum(vs, Vector()) / len(vs)
        if abs(mid.x) < 0.01 and mid.y < c.y - 0.08 and lm["nose_bottom"] - 0.01 < mid.z < lm["eye_z"] + 0.02:
            continue                                            # the pack nose
        sink = {}
        for k, (a, b) in _open_edges(polys).items():
            for v in (a, b):
                sink[A._key(v)] = v + (c - v).normalized() * 0.004
        keep += [[sink.get(A._key(v), v) for v in p] for p in polys]
    face_groups["Skin"] = [p for p in keep if max(v.z for v in p) >= cfg["neck_cut"]]
    return face_groups


def smooth_jaw(ob, c, cfg):
    """The skin under the jaw and the chin (faces turned down) shades like the neck under it: its corners get the
    neck's outward normals (custom normals), so no dark ring shows where the head meets the body's neck column."""
    me = ob.data
    lim = cfg["chin_z"] + 0.012
    normals = []
    for poly in me.polygons:
        mat = ob.material_slots[poly.material_index].name.split(".")[0] if ob.material_slots else "Skin"
        under = mat.startswith("Skin") and poly.normal.z < -0.3 and poly.center.z < lim
        for li in poly.loop_indices:
            if under:
                v = me.vertices[me.loops[li].vertex_index].co
                h = Vector((v.x - c.x, v.y - c.y, 0.0))
                normals.append((h.normalized() * 0.95 + Vector((0, 0, -0.05))).normalized() if h.length > 1e-6 else poly.normal.copy())
            else:
                normals.append(poly.normal.copy())
    me.normals_split_custom_set(normals)


def _face_y(surf, x, z):
    p, _ = surf.front(x, z)
    return p.y if p is not None else None


def nose(surf, cfg, kind, body, lm):
    """A nose standing out of the face (a closed faceted solid, its back sunk into the face so no edge shows): root
    between the eyes, a bridge, the tip, the nostril wings and the flat planes under them. Returns (polys, tip)."""
    w, proj, bw, tip_dz, rnd = _pick(NOSE, kind, body)
    nb, ez = lm["nose_bottom"], lm["eye_z"]
    root_z, tip_z = ez - 0.004, nb + tip_dz
    mid_z = (root_z + tip_z) * 0.5
    yf = lambda x, z: _face_y(surf, x, z)
    pts = []
    out = lambda x, z, d: pts.append(Vector((x, yf(x, z) - d, z)))
    sunk = lambda x, z: pts.append(Vector((x, yf(x, z) + 0.006, z)))
    out(0.0, root_z, 0.002)                                     # root
    for s in (1, -1):
        out(s * bw * 0.8, root_z - 0.004, 0.0)
        out(s * bw, mid_z, proj * 0.3)                          # the bridge's sides
        out(s * w * 0.45, tip_z - 0.002, proj * 0.72)           # the tip's sides
        out(s * w, nb + 0.004, 0.004)                           # the nostril wings
        sunk(s * w, nb + 0.004)
        sunk(s * bw, mid_z)
    out(0.0, mid_z, proj * 0.55)                                # the ridge
    out(0.0, tip_z, proj)                                       # the tip
    out(0.0, nb - 0.0015, 0.006)                                # under the tip, between the nostrils
    sunk(0.0, root_z)
    sunk(0.0, nb - 0.0015)
    if rnd:                                                     # a rounder, blunter tip
        out(0.0, tip_z + 0.006, proj * 0.9)
        out(0.0, tip_z - 0.005, proj * 0.86)
        for s in (1, -1):
            out(s * w * 0.7, tip_z - 0.003, proj * 0.55)
    tip = Vector((0.0, yf(0.0, tip_z) - proj, tip_z))
    return hull_polys(pts), tip


def mouth(surf, cfg, kind, body, lm):
    """Lips (a low lens tinted darker than the skin, its back sunk into the face) and the mouth's dark line between
    them: {material: polys}."""
    w, up, lo, out_d = _pick(MOUTH, kind, body)
    mz = lm["mouth_z"]
    yf = lambda x, z: _face_y(surf, x, z)
    pts = []
    for s in (1, -1):
        pts.append(Vector((s * w, yf(s * w, mz) + 0.0005, mz)))                            # the corners
        pts.append(Vector((s * w * 0.55, yf(s * w * 0.55, mz + up * 0.9) - out_d * 0.8, mz + up * 0.9)))
        pts.append(Vector((s * w * 0.6, yf(s * w * 0.6, mz - lo * 0.85) - out_d * 0.85, mz - lo * 0.85)))
        pts.append(Vector((s * w * 0.6, yf(s * w * 0.6, mz) + 0.005, mz)))                  # sunk
    pts.append(Vector((0.0, yf(0.0, mz + up) - out_d, mz + up)))                            # the upper lip
    pts.append(Vector((0.0, yf(0.0, mz - lo) - out_d, mz - lo)))                            # the lower lip
    pts.append(Vector((0.0, yf(0.0, mz) - out_d * 1.05, mz)))
    pts.append(Vector((0.0, yf(0.0, mz) + 0.005, mz)))
    lips = hull_polys(pts)
    # the mouth line: a thin strip just proud of the lips' front, following it
    lob = A.mesh_object("_lips", {"Lip": lips})
    ls = A.HeadSurface([lob], surf.c)
    line = []
    for s in (1, -1):
        for f in (0.0, 0.45, 0.85):
            x = s * w * f
            for dz in (-0.0009, 0.0009):
                y = _face_y(ls, x, mz + dz)
                if y is not None:
                    line.append(Vector((x, y - 0.0005, mz + dz * (1.0 - f * 0.5))))
                    line.append(Vector((x, y + 0.0012, mz + dz * (1.0 - f * 0.5))))
    A.remove(lob)
    return {"Lip": lips, "Mouth": hull_polys(line)}


def landmarks(cfg, eye_polys, skin_polys):
    pts = [v for p in eye_polys for v in p]
    right = [v for v in pts if v.x > 0]
    ex = sum(v.x for v in right) / len(right)
    ez = sum(v.z for v in right) / len(right)
    eye_top = max(v.z for v in pts)
    skin = [v for p in skin_polys for v in p]
    nose = min((v for v in skin if abs(v.x) < 0.004 and ez - 0.08 < v.z < ez), key=lambda v: v.y)
    ear = [v for v in skin if abs(v.x) > max(abs(w.x) for w in skin) - 0.02 and v.z > ez - 0.06 and v.y > -0.095]
    lobe = min(ear, key=lambda v: v.z)
    helix = max(ear, key=lambda v: v.z)
    return {"eye_x": ex, "eye_z": ez, "eye_y": sum(v.y for v in right) / len(right), "eye_top": eye_top, "nose": nose,
            "mouth_z": cfg["mouth_z"], "nose_bottom": cfg["nose_bottom"], "chin_z": cfg["chin_z"],
            "lobe": Vector((abs(lobe.x), lobe.y, lobe.z)), "helix": Vector((abs(helix.x), helix.y, helix.z))}


# ================================================================ hair

class Ctx:
    def __init__(self, body, cfg, surf, lm, faces=None):
        self.body, self.cfg, self.surf, self.lm = body, cfg, surf, lm
        self.c = surf.c
        self.p = cfg["prefix"]
        self.faces = faces

    def hairline(self, az, raise_front=0.0):
        a = abs(math.degrees(az))
        z = A.lerp_table(self.cfg["hairline"], a)
        return z + raise_front * max(0.0, math.cos(az))


def _surface_point(ctx, az, el):
    d = A.direction(az, el)
    r = ctx.surf.outer(d)
    return (ctx.c + d * r, d, r) if r is not None else (None, d, None)


def hairline_el(ctx, az, z, lo=-40.0, hi=80.0):
    """The elevation (radians) at azimuth az where the surface reaches height z (bisection)."""
    a, b = math.radians(lo), math.radians(hi)
    for _ in range(24):
        m = (a + b) / 2
        p, _, _ = _surface_point(ctx, az, m)
        if p is None or p.z < z:
            a = m
        else:
            b = m
    return (a + b) / 2


def wedge(a, b, tip, inward, depth=0.004):
    """A thin triangular prism (two-sided tuft / spike)."""
    s = inward.normalized() * depth
    a2, b2, t2 = a + s, b + s, tip + s
    return [[a, b, tip], [b2, a2, t2], [a, a2, b2, b], [b, b2, t2, tip], [tip, t2, a2, a]]


def fringe(ctx, az_lo, az_hi, n, length, offset, raise_front=0.0, rng=None, jitter=0.4):
    """Tufts hanging from the hairline between two azimuths (degrees)."""
    polys = []
    step = (az_hi - az_lo) / n
    for i in range(n):
        az0 = math.radians(az_lo + step * i)
        az1 = math.radians(az_lo + step * (i + 1))
        pts = []
        for az in (az0, az1):            # (tufts start well inside the shell's edge, so no forehead shows between)
            el = hairline_el(ctx, az, ctx.hairline(az, raise_front) + 0.014)
            p, d, r = _surface_point(ctx, az, el)
            pts.append(ctx.c + d * (r + offset))
        mid_az = (az0 + az1) / 2
        el = hairline_el(ctx, mid_az, ctx.hairline(mid_az, raise_front) + 0.014)
        p, d, r = _surface_point(ctx, mid_az, el)
        ln = length * (1.0 + (rng.uniform(-jitter, jitter) if rng else 0.0)) + 0.01
        tip = ctx.c + d * (r + offset * 0.8) - Vector((0, 0, ln))
        polys += wedge(pts[0], pts[1], tip, ctx.c - p)
    return polys


def shell(ctx, name, offset_fn, raise_front=0.0, mat="Hair", thickness=0.006, region=None, el_lo=-60.0, n_az=28, n_el=24,
          jitter=None):
    def pf(az, el, d, r):
        s = ctx.c + d * r
        if region is not None:
            if not region(az, el, s):
                return None
        elif s.z < ctx.hairline(az, raise_front):
            return None
        off = offset_fn(az, el, s)
        if jitter:
            off += jitter(az, el)
        return ctx.c + d * (r + off)
    return A.radial_shell(name, ctx.surf, pf, n_az=n_az, el_lo=el_lo, el_hi=84.0, n_el=n_el, mat=mat, thickness=thickness)


def finish(name, obs, extra=None):
    """Merges objects (and extra {material: polys}) into one flat-shaded object named `name`."""
    groups = {}
    for o in obs:
        if o is None:
            continue
        groups = A.merge_groups(groups, A.object_polys(o))
        A.remove(o)
    if extra:
        groups = A.merge_groups(groups, extra)
    return A.mesh_object(name, groups, merge=0)


def seal_to_scalp(groups, surf, reach=0.025, seat=0.003):
    """{material: polys} of a pack hairstyle with its open edges near the head (within `reach` of it: the hairline,
    the nape, round the ears) closed down to `seat` under the scalp, each in its own polygon's material -- so no gap
    between hair and head shows the hair's inside or the background."""
    count, info = {}, {}
    for mat, polys in groups.items():
        for poly in polys:
            for i in range(len(poly)):
                a, b = poly[i], poly[(i + 1) % len(poly)]
                k = tuple(sorted((A._key(a), A._key(b))))
                count[k] = count.get(k, 0) + 1
                info[k] = (mat, a, b)

    def scalp(v):
        d = (v - surf.c).normalized()
        r = surf.outer(d)
        if r is None or (v - surf.c).length - r > reach:
            return None
        return surf.c + d * (r - seat)
    out = {k: list(v) for k, v in groups.items()}
    for k, n in count.items():
        if n != 1:
            continue
        mat, a, b = info[k]
        sa, sb = scalp(a), scalp(b)
        if sa is not None and sb is not None:
            out[mat].append([a, b, sb, sa])
    return out


def double_sided(groups, gap=0.0002):
    """{material: polys} with every polygon doubled by a reversed copy `gap` behind it: the packs' hair and beards are
    single-sided sheets (strands, locks), invisible from behind -- light leaked through them."""
    out = {}
    for mat, polys in groups.items():
        both = []
        for poly in polys:
            # (triangles first: a warped or non-convex n-gon and its reversed copy would be triangulated differently,
            # leaving slivers with no back)
            for tri in ([poly[0], poly[i], poly[i + 1]] for i in range(1, len(poly) - 1)):
                n = (tri[1] - tri[0]).cross(tri[2] - tri[0])
                if n.length < 1e-12:
                    continue
                n.normalize()
                both.append(tri)
                both.append([v - n * gap for v in reversed(tri)])
        out[mat] = both
    return out


def hair_style(ctx, style):
    p, c, lm = ctx.p, ctx.c, ctx.lm
    name = "%s_hair_%s" % (p, style)
    rng = random.Random(hash((p, style)) & 0xffff)
    top = lambda el: A.smoothstep(math.radians(20), math.radians(80), el)
    if style == "buzz":
        return finish(name, [shell(ctx, name + "_s", lambda az, el, s: 0.0048, mat="Hair_Shaved", thickness=0.003)])
    if style == "short_crop":
        sh = shell(ctx, name + "_s", lambda az, el, s: 0.008 + 0.006 * top(el))
        return finish(name, [sh], {"Hair": fringe(ctx, -40, 40, 8, 0.012, 0.009, rng=rng)})
    if style == "slicked_back":
        off = lambda az, el, s: 0.006 + 0.011 * max(0.0, -math.cos(az)) * (0.5 + 0.5 * top(el)) + 0.004 * top(el)
        return finish(name, [shell(ctx, name + "_s", off, raise_front=0.006)])
    if style == "mohawk":
        shaved = shell(ctx, name + "_s", lambda az, el, s: 0.0025, mat="Hair_Shaved", thickness=0.002)
        polys = []
        el0 = hairline_el(ctx, 0.0, ctx.hairline(0.0)) + math.radians(4)
        el1 = hairline_el(ctx, math.pi, ctx.hairline(math.pi)) + math.radians(10)
        n = 9
        thetas = [el0 + (math.pi - el1 - el0) * i / n for i in range(n + 1)]
        base = []
        for th in thetas:
            d = Vector((0.0, -math.cos(th), math.sin(th)))
            r = ctx.surf.outer(d)
            base.append((c + d * (r + 0.002), d))
        for i in range(n):
            (b0, d0), (b1, d1) = base[i], base[i + 1]
            w = 0.014
            x = Vector((1, 0, 0))
            t = 0.5 + 0.5 * math.sin(math.pi * (i + 0.5) / n)
            h = (0.03 + 0.04 * t) * (1.15 if i % 2 == 0 else 0.9)
            mid = (b0 + b1) / 2
            back = (b1 - b0).normalized()
            tip = mid + (d0 + d1).normalized() * h + back * 0.012
            l0, r0, l1, r1 = b0 - x * w, b0 + x * w, b1 - x * w, b1 + x * w
            polys += [[l0, r0, tip], [r0, r1, tip], [r1, l1, tip], [l1, l0, tip], [l0, l1, r1, r0]]
        return finish(name, [shaved], {"Hair": polys})
    if style == "top_knot":
        shaved = shell(ctx, name + "_s", lambda az, el, s: 0.0025, mat="Hair_Shaved", thickness=0.002)
        band = shell(ctx, name + "_t", lambda az, el, s: 0.008,
                     region=lambda az, el, s: s.z >= ctx.hairline(az) and abs(s.x) < 0.042 and s.z > c.z + 0.03)
        d = A.direction(math.pi, math.radians(58))
        r = ctx.surf.outer(d)
        k = c + d * (r + 0.026)
        extra = {"Hair": A.blob(k, (0.026, 0.026, 0.022)) + A.blob(k + d * 0.026 + Vector((0, 0.006, 0)), (0.014, 0.014, 0.012)),
                 "Tie": A.torus(c + d * (r + 0.009), d, 0.014, 0.004, seg=8)}
        return finish(name, [shaved, band], extra)
    if style in ("ponytail", "long_tied"):
        sh = shell(ctx, name + "_s", lambda az, el, s: 0.009 + 0.003 * top(el) + 0.003 * max(0.0, -math.cos(az)))
        el = math.radians(14 if style == "ponytail" else -22)
        d = A.direction(math.pi, el)
        r = ctx.surf.outer(d)
        b = c + d * (r + 0.012)
        if style == "ponytail":
            pts = [b, b + Vector((0, 0.03, -0.012)), b + Vector((0, 0.052, -0.055)), b + Vector((0, 0.058, -0.11)),
                   b + Vector((0, 0.054, -0.165))]
            radii = [0.019, 0.024, 0.02, 0.014, 0.006]
        else:
            pts = [b, b + Vector((0, 0.022, -0.045)), b + Vector((0, 0.036, -0.12)), b + Vector((0, 0.046, -0.2)),
                   b + Vector((0, 0.05, -0.27))]
            radii = [0.022, 0.026, 0.022, 0.016, 0.007]
        extra = {"Hair": A.tube(pts, radii, sides=7), "Tie": A.torus(b + (pts[1] - b) * 0.25, pts[1] - b, 0.019, 0.004, seg=8)}
        return finish(name, [sh], extra)
    if style == "braids":
        sh = shell(ctx, name + "_s", lambda az, el, s: 0.008 + 0.004 * top(el))
        polys, ties = [], []
        for s in (1, -1):
            d = A.direction(s * math.radians(128), math.radians(-12))
            r = ctx.surf.outer(d)
            b = c + d * (r + 0.008)
            n = 9
            for i in range(n):
                t = i / (n - 1)
                pos = b + Vector((s * 0.012 * t, 0.028 * t + 0.01, -0.21 * t))
                rad = 0.017 - 0.006 * t
                rot = Matrix.Rotation(math.radians(28 if i % 2 else -28), 3, "Y")
                polys += A.blob(pos, (rad, rad, rad * 1.25), rot=rot)
            end = b + Vector((s * 0.012, 0.038, -0.225))
            ties += A.torus(end, Vector((0, 0, 1)), 0.009, 0.003, seg=8)
            polys += A.blob(end - Vector((0, 0, 0.014)), (0.009, 0.009, 0.014))
        return finish(name, [sh], {"Hair": polys, "Tie": ties})
    if style == "dreadlocks":
        sh = shell(ctx, name + "_s", lambda az, el, s: 0.011 + 0.004 * top(el))
        polys = []
        for i in range(20):
            az = math.radians(rng.choice([-1, 1]) * rng.uniform(55, 178))
            el = math.radians(rng.uniform(-8, 25))
            d = A.direction(az, el)
            r = ctx.surf.outer(d)
            s0 = c + d * (r + 0.008)
            out = Vector((d.x, d.y, 0)).normalized()
            L = rng.uniform(0.11, 0.19)
            pts = [s0, s0 + out * 0.016 - Vector((0, 0, 0.03)), s0 + out * 0.026 - Vector((0, 0, L * 0.6)),
                   s0 + out * 0.03 - Vector((0, 0, L))]
            polys += A.tube(pts, [0.009, 0.009, 0.008, 0.006], sides=5)
        return finish(name, [sh], {"Hair": polys})
    if style == "bob":
        bang_z = lm["eye_top"] + 0.015
        rh = {}

        def region(az, el, s):
            a = abs(math.degrees(az))
            if a < 38:
                return s.z >= bang_z
            if a < 58:
                return s.z >= bang_z + (lm["chin_z"] + 0.012 - bang_z) * (a - 38) / 20
            return s.z >= lm["chin_z"] + 0.006

        def pf(az, el, d, r):
            s = c + d * r
            if not region(az, el, s):
                return None
            p = c + d * (r + 0.012)
            if el < math.radians(12):
                key = round(az, 4)
                if key not in rh:
                    vals = []
                    for e in (0, 6, 12):
                        dd = A.direction(az, math.radians(e))
                        rr = ctx.surf.outer(dd)
                        if rr:
                            vals.append(rr * math.cos(math.radians(e)))
                    rh[key] = max(vals) + 0.012
                h = Vector((p.x - c.x, p.y - c.y, 0))
                want = rh[key] * (1.0 + 0.12 * A.smoothstep(math.radians(5), math.radians(-45), el))
                if h.length < want:
                    h = h.normalized() * want
                    p = Vector((c.x + h.x, c.y + h.y, p.z))
            return p
        ob = A.radial_shell(name + "_s", ctx.surf, pf, n_az=26, el_lo=-58.0, el_hi=84.0, n_el=24, mat="Hair", thickness=0.008)
        return finish(name, [ob])
    if style == "messy":
        noise = lambda az, el: rng.uniform(0.0, 0.009)
        sh = shell(ctx, name + "_s", lambda az, el, s: 0.01 + 0.004 * top(el), jitter=noise)
        polys = fringe(ctx, -50, 50, 9, 0.016, 0.011, rng=rng, jitter=0.6)
        for i in range(11):
            az = rng.uniform(-math.pi, math.pi)
            el = math.radians(rng.uniform(35, 80))
            d = A.direction(az, el)
            r = ctx.surf.outer(d)
            b = c + d * (r + 0.012)
            t = d.orthogonal().normalized() * 0.011
            polys += wedge(b - t, b + t, b + d * rng.uniform(0.018, 0.032) + Vector((0, 0.008, 0)), -d)
        return finish(name, [sh], {"Hair": polys})
    raise ValueError(style)


# ================================================================ facial hair

def beard(ctx, style, face_id):
    lm, c = ctx.lm, ctx.c
    mz, nb, cz = lm["mouth_z"], lm["nose_bottom"], lm["chin_z"]
    name = "%s_facial_hair_%s_%s" % (ctx.p, style, face_id)
    full_top = [(0, nb), (10, nb - 0.002), (16, mz + 0.012), (28, 1.652), (48, 1.664), (70, 1.684), (88, 1.716), (96, 1.716)]
    box_top = [(0, nb), (10, nb - 0.002), (16, mz + 0.01), (28, 1.645), (50, 1.652), (72, 1.672), (88, 1.7), (96, 1.7)]

    def mouth(s):
        return abs(s.x) < 0.019 and abs(s.z - mz) < 0.0055 and s.y < c.y - 0.06

    def under(s, lo):
        return s.z >= lo

    def mustache(s):
        return abs(s.x) < 0.031 and mz + 0.003 < s.z < nb and s.y < c.y - 0.07

    def reg_full(az, el, s, table=full_top, lo=None):
        a = abs(math.degrees(az))
        if a > 96 or mouth(s):
            return False
        lo = lo if lo is not None else (1.572 if a < 40 else 1.585 + 0.012 * (a - 40) / 56)
        return lo <= s.z <= A.lerp_table(table, a)

    regions = {
        "stubble": lambda az, el, s: reg_full(az, el, s),
        "full": lambda az, el, s: reg_full(az, el, s),
        "braided": lambda az, el, s: reg_full(az, el, s),
        "boxed": lambda az, el, s: reg_full(az, el, s, box_top),
        "goatee": lambda az, el, s: (abs(s.x) < 0.027 and s.z <= mz + 0.011 and s.z >= cz - 0.012 and not mouth(s)
                                     and s.y < c.y - 0.05) or mustache(s),
        "mustache": lambda az, el, s: mustache(s),
        "mutton_chops": lambda az, el, s: (reg_full(az, el, s) and (abs(s.x) > 0.042 or s.z > mz + 0.002)
                                           and not (abs(s.x) < 0.042 and s.z < mz + 0.002)) or mustache(s),
    }
    offs = {
        "stubble": lambda az, el, s: 0.0022,
        "full": lambda az, el, s: 0.0075 + 0.013 * A.smoothstep(mz + 0.01, cz - 0.01, s.z) * max(0.0, math.cos(az)),
        "braided": lambda az, el, s: 0.0068 + 0.006 * A.smoothstep(mz + 0.01, cz - 0.01, s.z) * max(0.0, math.cos(az)),
        "boxed": lambda az, el, s: 0.0072,
        "goatee": lambda az, el, s: 0.0075 + 0.008 * A.smoothstep(mz, cz - 0.01, s.z),
        "mustache": lambda az, el, s: 0.008,
        "mutton_chops": lambda az, el, s: 0.008,
    }
    mat = "FacialHair_Stubble" if style == "stubble" else "FacialHair"
    thick = 0.0015 if style == "stubble" else 0.005
    region, off = regions[style], offs[style]

    def pf(az, el, d, r):
        s = c + d * r
        if not region(az, el, s):
            return None
        return c + d * (r + off(az, el, s))
    sh = A.radial_shell(name + "_s", ctx.surf, pf, n_az=54, az_lo=-108.0, az_hi=108.0, el_lo=-82.0, el_hi=10.0, n_el=46,
                        mat=mat, thickness=thick, cap=False)
    extra = None
    if style == "braided":
        p, _ = ctx.surf.front(0.0, cz + 0.004)
        b = p + Vector((0, -0.012, -0.004))
        polys = []
        for i in range(6):
            t = i / 5
            pos = b + Vector((0, 0.006 * t, -0.012 - 0.08 * t))
            rad = 0.012 - 0.004 * t
            polys += A.blob(pos, (rad, rad, rad * 1.3), rot=Matrix.Rotation(math.radians(30 if i % 2 else -30), 3, "Y"))
        extra = {"FacialHair": polys, "Metal_Gold": A.torus(b + Vector((0, 0.006, -0.095)), Vector((0, 0, 1)), 0.008, 0.0025, seg=8)}
    if style == "mustache":       # a fuller bar with drooping ends
        polys = []
        for s in (1, -1):
            p0, n0 = ctx.surf.front(s * 0.03, mz + 0.003)
            if p0 is not None:
                tip = p0 + n0 * 0.004 - Vector((0, 0, 0.012))
                q0, _ = ctx.surf.front(s * 0.022, mz + 0.008)
                polys += wedge(q0 + n0 * 0.007, p0 + n0 * 0.007, tip, -n0, 0.005)
        extra = {"FacialHair": polys}
    return finish(name, [sh], extra)


# ================================================================ brows, scars, eyewear, paint, piercings

def brow_curves(style, ex, ez):
    """(points [(x, z)], widths) for the right brow (x > 0); mirrored for the left."""
    def path(inner, mid, outer, n=6):
        out = []
        for i in range(n + 1):
            t = i / n
            a = (1 - t) * (1 - t)
            b = 2 * (1 - t) * t
            cc = t * t
            out.append((a * inner[0] + b * mid[0] + cc * outer[0], a * inner[1] + b * mid[1] + cc * outer[1]))
        return out
    if style == "thick":
        pts = path((ex - 0.024, ez + 0.016), (ex, ez + 0.024), (ex + 0.026, ez + 0.017))
        w = [0.0085, 0.01, 0.0105, 0.0105, 0.0095, 0.008, 0.006]
    elif style == "thin":
        pts = path((ex - 0.022, ez + 0.017), (ex, ez + 0.023), (ex + 0.025, ez + 0.017))
        w = [0.0035, 0.004, 0.004, 0.004, 0.0035, 0.003, 0.0025]
    elif style == "arched":
        pts = path((ex - 0.021, ez + 0.014), (ex + 0.006, ez + 0.03), (ex + 0.026, ez + 0.015))
        w = [0.006, 0.0065, 0.0065, 0.006, 0.0055, 0.0045, 0.0035]
    elif style == "stern":
        pts = path((ex - 0.024, ez + 0.011), (ex + 0.002, ez + 0.017), (ex + 0.026, ez + 0.023))
        w = [0.0085, 0.008, 0.0075, 0.007, 0.0065, 0.0055, 0.0045]
    else:
        raise ValueError(style)
    return pts, w


def brows(ctx, style, face_id, F, orig_polys):
    lm = ctx.lm
    name = "%s_brows_%s_%s" % (ctx.p, style, face_id)
    if style == "original":
        return A.mesh_object(name, {"Brow": [[v + F(v) for v in p] for p in orig_polys]})
    polys = []
    for s in (1, -1):
        if style == "split":
            pts, w = brow_curves("thick", lm["eye_x"], lm["eye_z"])
            if s == 1:          # the scar splits the right brow
                polys += A.decal_strip(ctx.surf, [(p[0], p[1]) for p in pts[:3]], w[:3], lift=0.0008, height=0.0035)
                polys += A.decal_strip(ctx.surf, [(p[0], p[1]) for p in pts[4:]], w[4:], lift=0.0008, height=0.0035)
                continue
        else:
            pts, w = brow_curves(style, lm["eye_x"], lm["eye_z"])
        polys += A.decal_strip(ctx.surf, [(s * p[0], p[1]) for p in pts], w, lift=0.0008, height=0.0035)
    groups = {"Brow": polys}
    if style == "split":
        ex, ez = lm["eye_x"], lm["eye_z"]
        groups["Scar"] = A.decal_strip(ctx.surf, [(ex + 0.004, ez + 0.034), (ex + 0.001, ez + 0.02), (ex - 0.001, ez + 0.009)],
                                       [0.0025, 0.003, 0.0025], lift=0.0005, height=0.0012)
    return A.mesh_object(name, groups)


def scar(ctx, style, face_id):
    lm = ctx.lm
    ex, ez, mz = lm["eye_x"], lm["eye_z"], lm["mouth_z"]
    name = "%s_scar_%s_%s" % (ctx.p, style, face_id)
    if style == "cheek":
        pts = [(-0.04, ez - 0.022), (-0.05, ez - 0.034), (-0.058, ez - 0.047), (-0.064, ez - 0.06)]
        w = [0.0025, 0.0035, 0.0035, 0.0022]
        polys = A.decal_strip(ctx.surf, pts, w, lift=0.0004, height=0.0016)
        for (x, z) in pts[1:3]:     # stitch marks
            polys += A.decal_strip(ctx.surf, [(x - 0.004, z - 0.003), (x + 0.004, z + 0.003)], [0.0012, 0.0012], lift=0.0005, height=0.0018)
    elif style == "eye":
        x = -ex - 0.002
        pts = [(x + 0.006, ez + 0.036), (x + 0.003, ez + 0.02), (x, ez - 0.004), (x - 0.003, ez - 0.024), (x - 0.005, ez - 0.036)]
        polys = A.decal_strip(ctx.surf, pts, [0.0022, 0.003, 0.003, 0.003, 0.002], lift=0.0005, height=0.0016)
    elif style == "lip":
        pts = [(0.013, mz + 0.013), (0.015, mz + 0.004), (0.016, mz - 0.006), (0.017, mz - 0.014)]
        polys = A.decal_strip(ctx.surf, pts, [0.0022, 0.003, 0.003, 0.002], lift=0.0004, height=0.0014)
    else:
        raise ValueError(style)
    return A.mesh_object(name, {"Scar": polys})


def eyewear(ctx, style, face_id):
    lm, c = ctx.lm, ctx.c
    ex, ez = lm["eye_x"], lm["eye_z"]
    name = "%s_eyewear_%s_%s" % (ctx.p, style, face_id)
    if style == "eyepatch":
        cx, cz = -ex, ez + 0.001
        outline = [(cx + 0.024 * math.cos(2 * math.pi * k / 12), cz + 0.019 * math.sin(2 * math.pi * k / 12) - 0.002 * (math.sin(2 * math.pi * k / 12) < 0))
                   for k in range(12)]
        patch = A.decal_patch(ctx.surf, outline, lift=0.004, height=0.003)
        # the strap: around the head, low at the patch and rising over the forehead / round the back
        pa = math.atan2(cx - c.x, -(lm["eye_y"] - c.y))
        pts = []
        for k in range(48):
            az = pa + math.radians(18 + (360 - 36) * k / 47)
            dz = (az - pa + math.pi) % (2 * math.pi) - math.pi
            el = math.radians(-1 + 21 * (1 - math.exp(-(dz / math.radians(55)) ** 2)))
            d = A.direction(az, el)
            r = ctx.surf.outer(d)
            pts.append(c + d * (r + 0.0035))
        strap = []
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            n = ((a + b) / 2 - c).normalized()
            up = n.cross(b - a).normalized() * 0.0045
            strap.append([a - up, b - up, b + up, a + up])
            strap.append([a + up, b + up, b + up + n * 0.0015, a + up + n * 0.0015])
            strap.append([a - up + n * 0.0015, b - up + n * 0.0015, b - up, a - up])
            strap.append([a - up + n * 0.0015, a + up + n * 0.0015, b + up + n * 0.0015, b - up + n * 0.0015])
        return A.mesh_object(name, {"Leather": patch + strap})
    if style == "ocular_implant":
        cx, cz = ex, ez + 0.001
        ring_o, ring_i = [], []
        for k in range(8):
            a = 2 * math.pi * k / 8 + math.pi / 8
            for R, out in ((0.021, ring_o), (0.014, ring_i)):
                p, n = ctx.surf.front(cx + R * math.cos(a), cz + R * 0.85 * math.sin(a))
                out.append((p, n))
        polys = []
        lift_o, lift_i = 0.004, 0.009
        for k in range(8):
            k2 = (k + 1) % 8
            (po, no), (po2, no2) = ring_o[k], ring_o[k2]
            (pi, ni), (pi2, ni2) = ring_i[k], ring_i[k2]
            ao, ao2 = po + no * lift_o, po2 + no2 * lift_o
            ai, ai2 = pi + ni * lift_i, pi2 + ni2 * lift_i
            polys.append([ao, ao2, ai2, ai])
            polys.append([po - no * 0.001, po2 - no2 * 0.001, ao2, ao])
        lens_c, lens_n = ctx.surf.front(cx, cz)
        lens_ring = [p + n * (lift_i - 0.002) for p, n in ring_i]
        lc = lens_c + lens_n * (lift_i - 0.001)
        lens = [[lens_ring[k], lens_ring[(k + 1) % 8], lc] for k in range(8)]
        inner_wall = [[ring_i[k][0] + ring_i[k][1] * lift_i, ring_i[(k + 1) % 8][0] + ring_i[(k + 1) % 8][1] * lift_i,
                       lens_ring[(k + 1) % 8], lens_ring[k]] for k in range(8)]
        # a temple plate with two bolts
        plate = A.decal_patch(ctx.surf, [(ex + 0.028, ez + 0.012), (ex + 0.045, ez + 0.008), (ex + 0.047, ez - 0.012), (ex + 0.03, ez - 0.016)],
                              lift=0.0015, height=0.003)
        bolts = []
        for (x, z) in ((ex + 0.036, ez + 0.003), (ex + 0.04, ez - 0.008)):
            p, n = ctx.surf.front(x, z)
            if p is not None:
                bolts += A.octa(p + n * 0.0048, 0.0022)
        return A.mesh_object(name, {"Implant_Metal": polys + inner_wall + plate, "Metal_Silver": bolts, "Glow": lens})
    raise ValueError(style)


def face_paint(ctx, style, face_id):
    lm, c = ctx.lm, ctx.c
    ex, ez, mz, cz = lm["eye_x"], lm["eye_z"], lm["mouth_z"], lm["chin_z"]
    name = "%s_face_paint_%s_%s" % (ctx.p, style, face_id)
    L, H = 0.0007, 0.0006
    if style == "war_stripe":
        xs = [-0.074 + 0.0185 * i for i in range(9)]
        pts = [(x, ez - 0.017 + 0.004 * (abs(x) / 0.074) ** 2) for x in xs]
        return A.mesh_object(name, {"Paint_Red": A.decal_strip(ctx.surf, pts, [0.011] * len(pts), lift=L, height=H)})
    if style == "cheek_marks":
        polys = []
        for s in (1, -1):
            for i in range(3):
                x0 = s * (0.037 + 0.008 * i)
                polys += A.decal_strip(ctx.surf, [(x0, ez - 0.026), (x0 + s * 0.004, ez - 0.036), (x0 + s * 0.008, ez - 0.046)],
                                       [0.0032, 0.0032, 0.0026], lift=L, height=H)
        return A.mesh_object(name, {"Paint_White": polys})
    if style == "chin_lines":
        polys = []
        for x in (-0.013, 0.0, 0.013):
            polys += A.decal_strip(ctx.surf, [(x, mz - 0.008), (x * 1.1, mz - 0.017), (x * 1.2, cz - 0.004)],
                                   [0.003, 0.0035, 0.003], lift=L, height=H)
        return A.mesh_object(name, {"Paint_Ink": polys})
    if style == "brow_sigil":
        z0 = ez + 0.042
        outline = [(0.0, z0 + 0.011), (0.008, z0), (0.0, z0 - 0.011), (-0.008, z0)]
        polys = A.decal_patch(ctx.surf, outline, lift=L, height=H)
        polys += A.decal_strip(ctx.surf, [(0.0, z0 - 0.015), (0.0, z0 - 0.022)], [0.0028, 0.0028], lift=L, height=H)
        return A.mesh_object(name, {"Paint_Teal": polys})
    if style == "half_mask":
        def pf(az, el, d, r):
            s = c + d * r
            if not (s.x < -0.002 and ez - 0.03 < s.z < lm["eye_top"] + 0.028 and abs(math.degrees(az)) < 80):
                return None
            return c + d * (r + 0.0012)
        ob = A.radial_shell(name, ctx.surf, pf, n_az=24, az_lo=-90.0, az_hi=10.0, el_lo=-25.0, el_hi=35.0, n_el=16,
                            mat="Paint_Ink", thickness=0.0008, cap=False)
        return ob
    raise ValueError(style)


def piercing(ctx, style, face_id):
    lm = ctx.lm
    lobe, helix, nose = lm["lobe"], lm["helix"], lm["nose"]
    ex, ez = lm["eye_x"], lm["eye_z"]
    name = "%s_piercing_%s_%s" % (ctx.p, style, face_id)
    silver, gold = [], []

    def lobe_point(s):
        p = Vector((s * lobe.x, lobe.y, lobe.z))
        hit = ctx.surf.nearest(p)
        return hit[0] if hit else p

    def hoops():
        for s in (1, -1):
            p = lobe_point(s)
            gold.extend(A.torus(p + Vector((s * 0.002, 0, -0.008)), Vector((0, 1, 0)), 0.0085, 0.0016, seg=10))

    def studs():
        for s in (1, -1):
            p = lobe_point(s)
            silver.extend(A.octa(p + Vector((s * 0.003, -0.002, 0.001)), 0.0028))
            h = Vector((s * helix.x, helix.y, helix.z))
            hit = ctx.surf.nearest(h)
            silver.extend(A.octa((hit[0] if hit else h) + Vector((s * 0.002, 0, -0.004)), 0.0022))

    def nose_ring():
        p, n = ctx.surf.front(0.011, nose.z - 0.004)
        if p is not None:
            silver.extend(A.torus(p + Vector((0.003, -0.002, -0.004)), Vector((1, 0.4, 0)), 0.0055, 0.0012, seg=10))

    def brow_bar():
        for (x, z) in ((ex + 0.024, ez + 0.024), (ex + 0.027, ez + 0.012)):
            p, n = ctx.surf.front(x, z)
            if p is not None:
                silver.extend(A.blob(p + n * 0.003, (0.0024, 0.0024, 0.0024), seg=6, rings=3))
        a, _ = ctx.surf.front(ex + 0.024, ez + 0.022)
        b, _ = ctx.surf.front(ex + 0.027, ez + 0.014)
        if a is not None and b is not None:
            silver.extend(A.tube([a + (a - ctx.c).normalized() * 0.002, b + (b - ctx.c).normalized() * 0.002], [0.0009, 0.0009], sides=4))

    {"ear_hoops": hoops, "ear_studs": studs, "nose_ring": nose_ring, "brow_bar": brow_bar}.get(style, lambda: None)()
    if style == "full_set":
        hoops(); studs(); nose_ring(); brow_bar()
    groups = {}
    if silver:
        groups["Metal_Silver"] = silver
    if gold:
        groups["Metal_Gold"] = gold
    return A.mesh_object(name, groups)


# ================================================================ build

def pack_material_groups(head, names, prefix_map):
    """{role name: polys} from pack material groups, renamed (prefix_map: pack name -> our name) with pack colours."""
    out = {}
    for n in names:
        if n in head:
            our = prefix_map(n)
            A.material(our, color=head[n]["color"])
            out.setdefault(our, []).extend(head[n]["polys"])
    return out


def build_frame(body, cfg, manifest, preview_dir=None):
    p = cfg["prefix"]
    c = Vector(cfg["center"])
    outfits = set([cfg["face_source"], cfg["brow_src"][0]] + [o.capitalize() if o != "scifi" else "SciFi" for o in cfg["pack_hair"]]
                  + [v[0] for v in cfg["headwear"].values()])
    outfits = {o if o != "Casual2" else "Casual2" for o in outfits}
    heads = {}
    for o in sorted(outfits):
        heads[o.lower()] = A.import_pack_head(body, o)
    src = heads[cfg["face_source"].lower()]
    eye_polys = src[cfg["eye_mat"]]["polys"]
    eye_top = max(v.z for pp in eye_polys for v in pp)
    eye_only = [pp for pp in eye_polys if max(v.z for v in pp) <= eye_top + 0.001 and min(v.y for v in pp) < -0.12]
    if cfg["eye_mat"] == "Brown":       # Frame B's eyes share their colour with nothing else in the Casual head
        eye_only = [pp for pp in eye_polys]
    face_groups = {"Skin": list(src["Skin"]["polys"]), "Eye": eye_only}
    A.material("Skin", color=src["Skin"]["color"])
    lm = landmarks(cfg, eye_only, face_groups["Skin"])
    face_groups = repair_face(face_groups, cfg, c, lm)
    # ---- pack hair (their originals) -> also what Frame B's new cranium must fit under
    pack_hair, pack_beards = {}, {}
    for outfit, mats in cfg["pack_hair"].items():
        h = heads[outfit]
        groups = {}
        for mname in mats:
            if mname not in h:
                continue
            hair, _ = A.split_brows(h[mname]["polys"], lm["eye_top"])
            face_hair = [pp for pp in hair if sum(v.z for v in pp) / len(pp) < lm["eye_z"] - 0.012
                         and sum(v.y for v in pp) / len(pp) < c.y - 0.035]
            if len(face_hair) >= 20 and min(v.z for pp in face_hair for v in pp) < lm["mouth_z"] - 0.004:
                ids = set(id(pp) for pp in face_hair)
                hair = [pp for pp in hair if id(pp) not in ids]
                pack_beards[outfit] = face_hair
            our = ("Hair_Dark_%s" if "Dark" in mname else "Hair_%s") % outfit
            A.material(our, color=h[mname]["color"])
            groups.setdefault(our, []).extend(hair)
        pack_hair[outfit] = groups
    if body == "feminine":
        mh = A.import_pack_head("masculine", FRAMES["masculine"]["face_source"])
        tob = A.mesh_object("_skull_template", {"Skin": mh["Skin"]["polys"]})
        tc = Vector(FRAMES["masculine"]["center"])
        face_groups = close_scalp(face_groups, c, A.HeadSurface([tob], tc), tc)
        A.remove(tob)
        fob = A.mesh_object("_closed_face", face_groups)
        fs = A.HeadSurface([fob], c)
        pack_hair = {o: push_out(g, fs) for o, g in pack_hair.items()}
        A.remove(fob)
    # brows from the brow source head
    bh = heads[cfg["brow_src"][0].lower()]
    _, orig_brows = A.split_brows(bh[cfg["brow_src"][1]]["polys"], lm["eye_top"])
    # ---- faces: the pack face + variants
    faces = {"standard": (face_groups, lambda v: Vector())}
    for kind in cfg["variants"]:
        F = variant_field(body, kind, lm)
        faces[kind] = (deform_polys(face_groups, F), F)
    face_objs = {}
    tips = {}
    pieces = []
    for fid, (groups, F) in list(faces.items()):
        bare = A.mesh_object("_bare_%s" % fid, {"Skin": groups["Skin"]})
        bs = A.HeadSurface([bare], c)
        npolys, tips[fid] = nose(bs, cfg, fid, body, lm)
        m = mouth(bs, cfg, fid, body, lm)
        A.remove(bare)
        groups = dict(groups)
        groups["Skin"] = groups["Skin"] + npolys
        groups["Lip"], groups["Mouth"] = m["Lip"], m["Mouth"]
        faces[fid] = (groups, F)
        ob = A.mesh_object("%s_head_%s" % (p, fid), groups)
        smooth_jaw(ob, c, cfg)
        face_objs[fid] = ob
        name = "Standard" if fid == "standard" else cfg["variants"][fid]
        pieces.append((ob, {"slot": "head", "style": fid, "name": name}))
    # ---- hair (fitted over every face of the frame)
    hsurf = A.HeadSurface(list(face_objs.values()), c)
    hctx = Ctx(body, cfg, hsurf, lm)
    for style in HAIR_NAMES:
        ob = hair_style(hctx, style)
        pieces.append((ob, {"slot": "hair", "style": style, "name": HAIR_NAMES[style]}))
    for outfit, groups in pack_hair.items():
        if outfit == "suit" and body == "feminine":
            continue
        ob = A.mesh_object("%s_hair_pack_%s" % (p, outfit), double_sided(seal_to_scalp(groups, hsurf)), recalc=False)
        pieces.append((ob, {"slot": "hair", "style": "pack_" + outfit, "name": "%s (Classic)" % outfit.capitalize().replace("2", " II")}))
    # ---- headwear (pack hats / helmets)
    for hid, (outfit, mats, cls, hides, label) in cfg["headwear"].items():
        h = heads[outfit.lower()]
        names = mats if mats else list(h.keys())
        groups = {}
        for mname in names:
            our = "HW_%s_%s" % (hid, mname)
            A.material(our, color=h[mname]["color"])
            groups[our] = h[mname]["polys"]
        ob = A.mesh_object("%s_headwear_%s" % (p, hid), groups)
        meta = {"slot": "headwear", "style": hid, "name": label, "class": cls, "hides": hides}
        if "hair" in hides and "face" not in hides:
            meta["hair_under"] = "%s_hair_buzz" % p
        pieces.append((ob, meta))
    # ---- per face: facial hair, brows, scars, eyewear, paint, piercings
    for fid, (groups, F) in faces.items():
        surf = A.HeadSurface([face_objs[fid]], c)
        flm = dict(lm)
        flm["nose"] = tips[fid]
        ctx = Ctx(body, cfg, surf, flm)
        if cfg["beards"]:
            for style in BEARD_NAMES:
                pieces.append((beard(ctx, style, fid), {"slot": "facial_hair", "style": style, "name": BEARD_NAMES[style], "face": fid}))
            for outfit, polys in pack_beards.items():
                ob = A.mesh_object("%s_facial_hair_pack_%s_%s" % (p, outfit, fid),
                                   double_sided({"FacialHair": [[v + F(v) for v in pp] for pp in polys]}), recalc=False)
                pieces.append((ob, {"slot": "facial_hair", "style": "pack_" + outfit, "name": "%s (Classic)" % outfit.capitalize(), "face": fid}))
        for style in BROW_NAMES:
            pieces.append((brows(ctx, style, fid, F, orig_brows), {"slot": "brows", "style": style, "name": BROW_NAMES[style], "face": fid}))
        for style in SCAR_NAMES:
            pieces.append((scar(ctx, style, fid), {"slot": "scar", "style": style, "name": SCAR_NAMES[style], "face": fid}))
        for style in EYEWEAR_NAMES:
            pieces.append((eyewear(ctx, style, fid), {"slot": "eyewear", "style": style, "name": EYEWEAR_NAMES[style], "face": fid}))
        for style in PAINT_NAMES:
            pieces.append((face_paint(ctx, style, fid), {"slot": "face_paint", "style": style, "name": PAINT_NAMES[style], "face": fid}))
        for style in PIERCING_NAMES:
            pieces.append((piercing(ctx, style, fid), {"slot": "piercing", "style": style, "name": PIERCING_NAMES[style], "face": fid}))
    # ---- export
    out_dir = os.path.join(A.OUT_DIR, body)
    os.makedirs(out_dir, exist_ok=True)
    for ob, meta in pieces:
        pid = ob.name
        ob.data.name = pid
        path = os.path.join(out_dir, pid + ".glb")
        A.export_piece(ob, path)
        entry = {"body": body, "slot": meta["slot"], "style": meta["style"], "name": meta["name"],
                 "class": meta.get("class", "player"), "glb": "res://" + os.path.relpath(path, G.REPO).replace("\\", "/"),
                 "verts": len(ob.data.vertices)}
        for k in ("face", "hides", "hair_under"):
            if k in meta:
                entry[k] = meta[k] if k != "face" else "%s_head_%s" % (p, meta[k])
        manifest["pieces"][pid] = entry
        ob.asset_mark()
        ad = ob.asset_data
        ad.catalog_id = APPEARANCE_CATS[meta["slot"]]
        ad.description = "%s: %s (%s)" % (CAT_TITLES[meta["slot"]], meta["name"], cfg["name"])
        ad.author = "Hollowfront"
        for t in ["hollowfront-appearance", meta["slot"], body, meta["style"]]:
            ad.tags.new(t)
    # ---- the packs' old outfit heads -> pieces
    for outfit in LEGACY_OUTFITS[body]:
        m = {"head": "%s_head_standard" % p, "hair": "", "brows": "%s_brows_original_standard" % p, "facial_hair": "", "headwear": ""}
        ho = "casual" if (outfit == "suit" and body == "feminine") else outfit
        if ho in cfg["pack_hair"]:
            m["hair"] = "%s_hair_pack_%s" % (p, ho)
        for hid, hw in cfg["headwear"].items():
            if hw[0].lower() == outfit:
                m["headwear"] = "%s_headwear_%s" % (p, hid)
        if outfit in ("worker", "farmer") and body == "masculine":
            m["hair"] = "%s_hair_buzz" % p
        if outfit == "worker" and body == "masculine":
            m["facial_hair"] = "%s_facial_hair_mustache_standard" % p
        if outfit in pack_beards and cfg["beards"]:
            m["facial_hair"] = "%s_facial_hair_pack_%s_standard" % (p, outfit)
        manifest["legacy_heads"]["%s_%s_head" % (p, outfit)] = m
    if preview_dir:
        preview(body, face_objs, pieces, preview_dir)
    return pieces


def write_catalogs():
    G.write_asset_catalogs()                  # (gear and appearance catalogs: gear_lib.APPEARANCE_CATS)


# ================================================================ previews (Workbench, for iterating)

def preview(body, face_objs, pieces, out_dir):
    sc = bpy.context.scene
    os.makedirs(out_dir, exist_ok=True)
    for ob, _ in pieces:
        ob.hide_render = True
    groups = {}
    for ob, meta in pieces:
        if meta["slot"] == "head":
            continue
        groups.setdefault(meta["slot"], []).append((ob, meta))
    cam = bpy.data.objects.new("pcam", bpy.data.cameras.new("pcam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    for slot, items in groups.items():
        items = [it for it in items if it[1].get("face", "%s_head_standard" % FRAMES[body]["prefix"]).endswith("standard")]
        for angle, tag in ((25, "front"), (150, "back")):
            temp = []
            for i, (ob, meta) in enumerate(items):
                off = Vector(((i % 8) * 0.34, 0, -(i // 8) * 0.5))
                for src in (face_objs["standard"], ob):
                    cp = src.copy()
                    sc.collection.objects.link(cp)
                    cp.hide_render = False
                    cp.matrix_world = Matrix.Translation(off) @ Matrix.Translation(Vector((0, -0.05, 1.7))) @ Matrix.Rotation(math.radians(angle), 4, "Z") @ Matrix.Translation(-Vector((0, -0.05, 1.7)))
                    temp.append(cp)
            rows = (len(items) + 7) // 8
            cam.data.ortho_scale = 2.9
            cam.location = (1.19, -3, 1.62 - (rows - 1) * 0.25)
            cam.rotation_euler = (math.radians(90), 0, 0)
            sc.render.resolution_x, sc.render.resolution_y = 1800, max(380, 280 * rows)
            sc.render.filepath = os.path.join(out_dir, "%s_%s_%s.png" % (body, slot, tag))
            bpy.ops.render.render(write_still=True)
            for t in temp:
                bpy.data.objects.remove(t, do_unlink=True)
    # faces
    temp = []
    for i, (fid, ob) in enumerate(face_objs.items()):
        for k, angle in enumerate((0, 35, 90)):
            cp = ob.copy()
            sc.collection.objects.link(cp)
            cp.hide_render = False
            cp.matrix_world = Matrix.Translation(Vector((k * 0.3 + i * 1.0, 0, 0))) @ Matrix.Translation(Vector((0, -0.05, 1.7))) @ Matrix.Rotation(math.radians(angle), 4, "Z") @ Matrix.Translation(-Vector((0, -0.05, 1.7)))
            temp.append(cp)
    cam.data.ortho_scale = 3.0
    cam.location = (1.3, -3, 1.66)
    sc.render.resolution_x, sc.render.resolution_y = 1800, 420
    sc.render.filepath = os.path.join(out_dir, "%s_faces.png" % body)
    bpy.ops.render.render(write_still=True)
    for t in temp:
        bpy.data.objects.remove(t, do_unlink=True)
    bpy.data.objects.remove(cam, do_unlink=True)
    for ob, _ in pieces:
        ob.hide_render = False


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = args[args.index("--preview") + 1] if "--preview" in args else None
    only = args[args.index("--only") + 1].split(",") if "--only" in args else list(FRAMES)
    manifest_path = os.path.join(A.OUT_DIR, "manifest.json")
    manifest = {"_about": "Character appearance pieces, written by tools/blender/gear/build_appearance.py; "
                          "tools/convert_appearance_parts.gd turns them into parts (data/character_parts.json).",
                "pieces": {}, "legacy_heads": {}}
    if os.path.exists(manifest_path) and only != list(FRAMES):
        with open(manifest_path, encoding="utf-8") as f:
            old = json.load(f)
        manifest["pieces"] = {k: v for k, v in old["pieces"].items() if v["body"] not in only}
        manifest["legacy_heads"] = {k: v for k, v in old["legacy_heads"].items() if not any(k.startswith(FRAMES[b]["prefix"] + "_") for b in only)}
    for body in only:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        build_frame(body, FRAMES[body], manifest, preview_dir)
        for o in list(bpy.data.objects):
            if not o.asset_data:
                bpy.data.objects.remove(o, do_unlink=True)
        G.save_blend(os.path.join(A.OUT_DIR, body + ".blend"))
    write_catalogs()
    with open(manifest_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
    counts = {}
    for v in manifest["pieces"].values():
        counts[v["body"] + "/" + v["slot"]] = counts.get(v["body"] + "/" + v["slot"], 0) + 1
    print("[appearance] %d pieces %s -> %s" % (len(manifest["pieces"]), counts, manifest_path))


main()
