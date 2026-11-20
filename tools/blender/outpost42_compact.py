## Outpost-42's compact pass (docs/OUTPOST42.md "Compact"): ONE-TIME, on the hand-edited assets/models/zones/outpost42.blend
## (it refuses to run twice: scene["o42_compact"]). The stage-1 city was laid out far too big (1.3 km end to end, wide
## empty floors); this pulls everything in close round the Concourse and packs the streets, keeping every piece:
##   the warp     a planar map W (z untouched): the Concourse at 80%; the quadrants and spokes radially -- the lots
##                (building bands) hard (LOT), the arc streets gently (STREET: 12-14 m streets -> 6.5-8 m), the ring to
##                half its width; the outer modules (Docks, Spire, Leisure Deck, Homestead) pulled in to the ring and
##                compressed along (MOD_ALONG) and across (MOD_ACROSS) their axis; scenery outside slid in
##   what moves how
##     our architecture (walls, floors, vaults, buildings, the dome, the ring, the track): per vertex through W --
##       except its small loose parts (RIGID m and under: counters, kiosks, sign plates, screens, neon), which move
##       whole, at their size; floors' deck / hull UVs re-mapped in metres
##     pack placements (props, doors, lamps, trees, pods): moved whole, at their size; the big ones (over BIG m: hab
##       pods, buildings) squeezed in xy by the local area scale (they're the lots' buildings)
##     markers (NPC_, Sit_, Discovery_, Tram_Station_, ShipPath_, FogVolume_ ...), lights, ships: moved; radii,
##       extents and widths scaled to match
##     the pack floor tiles: removed (they tiled the old floor; the floors carry the deck texture)
##   density      overhead skybridges, cables and hanging neon over every arc street of the four quadrants, and street
##                clutter (vending, crates, planters, kiosks, lamps) along their edges (density())
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_compact.py [-- --dry]
## Then: outpost42_export.py, reimport, tools/bake_o42_nav.gd (docs/OUTPOST42.md).
import bpy, bmesh, math, os, random, sys
from mathutils import Vector, Matrix

exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "o42_lib.py")).read())

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRY = "--dry" in ARGS
SC = bpy.context.scene

# ------------------------------------------------------------------ the warp
CON = 0.8                       # the Concourse (r < 73): stays grand
LOT = 0.30                      # the building bands of the quadrants
STREET = 0.55                   # the arc streets
RING = 0.5                      # the Ring Promenade's band
## old radius breakpoints -> factor for the stretch after it (the quadrant bands of tools/blender/outpost42_city_blocks.py)
SEGS = [(0.0, CON), (73.0, 0.5), (80.0, LOT), (114.0, STREET), (126.0, LOT), (176.0, STREET), (190.0, LOT),
        (238.0, STREET), (251.0, LOT), (284.0, 0.5), (290.0, RING), (320.0, 1.0)]
## the outer modules: axis angle, half width (old m), where they end (old along), factor along beyond the ring
MODULES = {"N": (90.0, 136.0, 600.0, 0.34), "S": (270.0, 146.0, 600.0, 0.34), "E": (0.0, 95.0, 514.0, 0.47),
           "W": (180.0, 100.0, 490.0, 0.47)}
RIGID = 6.0
BIG = 9.0


def f(r):
    """The central city's radius map."""
    out = 0.0
    for i, (r0, k) in enumerate(SEGS):
        r1 = SEGS[i + 1][0] if i + 1 < len(SEGS) else 1e9
        if r <= r0:
            break
        out += (min(r, r1) - r0) * k
    return out


R_OUT2 = f(320.0)
ACROSS = R_OUT2 / 320.0          # (the modules' across factor: continuous with the ring's band at its edge)


def W(x, y):
    """Old plan position -> compact plan position."""
    r = math.hypot(x, y)
    for k, (deg, half, end, along_k) in MODULES.items():
        a = math.radians(deg)
        ax, ay = math.cos(a), math.sin(a)
        along = x * ax + y * ay
        across = -x * ay + y * ax
        if along >= 288.0 and abs(across) <= half:
            if along <= 320.0:
                al = f(along)
            elif along <= end:
                al = R_OUT2 + (along - 320.0) * along_k
            else:
                al = R_OUT2 + (end - 320.0) * along_k + (along - end)
            ac = across * ACROSS
            return (al * ax - ac * ay, al * ay + ac * ax)
    if r < 1e-6:
        return (0.0, 0.0)
    k = f(r) / r
    return (x * k, y * k)


def Wv(v):
    x, y = W(v.x, v.y)
    return Vector((x, y, v.z))


def area_k(x, y):
    """The local area scale (sqrt of the Jacobian's determinant) at (x, y)."""
    p = Vector(W(x, y))
    dx = Vector(W(x + 1.0, y)) - p
    dy = Vector(W(x, y + 1.0)) - p
    return math.sqrt(max(abs(dx.x * dy.y - dx.y * dy.x), 1e-4))


# ------------------------------------------------------------------ what's in the city
def city_objects():
    seen, out = set(), []
    root = bpy.data.collections["Outpost42_City"]
    for c in [root] + list(root.children_recursive):
        for o in c.objects:
            if o.name not in seen:
                seen.add(o.name)
                out.append(o)
    return out


RIGID_NAMES = ("Sign", "Text", "Title", "Holo", "Screen", "Billboard", "Plaque", "Banner")
KEEP_SIZE = ("LandingPad", "Elevator", "Tram_Car", "Door", "Shuttle", "Launch")


def is_pack(o):
    return o.type == "MESH" and o.data.name.startswith(("O42_", "O42G_")) and o.data.name != o.name


def instancer_of(o):
    return o.type == "MESH" and any(m.type == "NODES" for m in o.modifiers)


def is_identity(m):
    return all(abs(m[i][j] - (1.0 if i == j else 0.0)) < 1e-5 for i in range(4) for j in range(4))


def move_rigid(o, scale_k=1.0):
    """Moves an object (and so its children) by W at its origin; scale_k squeezes its xy."""
    mw = o.matrix_world.copy()
    t = mw.translation
    nt = Wv(t)
    o.matrix_world = Matrix.Translation(nt - t) @ mw
    if scale_k != 1.0:
        o.scale = (o.scale.x * scale_k, o.scale.y * scale_k, o.scale.z)


def warp_mesh(o, stats):
    """Our architecture: small loose parts moved whole, the rest per vertex; deck / hull UVs re-mapped."""
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    seen = set()
    warped_faces = []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            fc = stack.pop()
            isl.append(fc)
            for e in fc.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        verts = {v for fc in isl for v in fc.verts}
        xs = [v.co.x for v in verts]
        ys = [v.co.y for v in verts]
        if max(max(xs) - min(xs), max(ys) - min(ys)) <= RIGID:
            c = Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0.0))
            d = Wv(c) - c
            for v in verts:
                v.co += d
            stats["rigid_parts"] += 1
        else:
            for v in verts:
                v.co = Wv(v.co)
            warped_faces += isl
            stats["warped_parts"] += 1
    # (a vertex shared by two islands can't be: islands are face-connected and a box shares no verts with another)
    uvl = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.active
    if uvl:
        for fc in warped_faces:
            mname = me.materials[fc.material_index].name.replace("O42_", "").split(".")[0] if fc.material_index < len(me.materials) and me.materials[fc.material_index] else ""
            if mname not in TEXTURED or TEXTURED[mname][2]:
                continue
            s = TEXTURED[mname][1] or 4.0
            fc.normal_update()
            n = fc.normal
            axi = max(range(3), key=lambda i: abs(n[i]))
            for l in fc.loops:
                p = l.vert.co
                l[uvl].uv = (p.x / s, p.y / s) if axi == 2 else ((p.y / s, p.z / s) if axi == 0 else (p.x / s, p.z / s))
    bm.to_mesh(me)
    bm.free()
    me.update()


def scale_props(o, k):
    """A marker's sizes to match: radius, extents, width, rails."""
    if "radius" in o.keys():
        o["radius"] = max(6.0, float(o["radius"]) * k)
    if "extents" in o.keys():
        e = list(o["extents"])
        o["extents"] = [e[0] * k, e[1] * k, e[2]]
    if "width" in o.keys():
        o["width"] = float(o["width"]) * ACROSS
    if "rail_x" in o.keys():
        o["rail_x"] = [float(v) * ACROSS for v in o["rail_x"]]


def compact():
    stats = {"rigid": 0, "pack": 0, "squeezed": 0, "warped_meshes": 0, "rigid_parts": 0, "warped_parts": 0,
             "markers": 0, "lights": 0, "tiles_removed": 0, "instancers": 0}
    objs = city_objects()
    # the pack floor tiles go (they tiled the old floors)
    for o in list(objs):
        if instancer_of(o) and "FloorTiles" in o.name:
            objs.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)
            stats["tiles_removed"] += 1
    # the empties first, root to leaf, each to W of where it was (a child's world position too: ship path points)
    empties = [o for o in objs if o.type == "EMPTY"]
    world = {o.name: o.matrix_world.copy() for o in empties}
    def depth(o):
        d = 0
        while o.parent:
            o, d = o.parent, d + 1
        return d
    for o in sorted(empties, key=depth):
        mw = world[o.name]
        nt = Wv(mw.translation)
        o.matrix_world = Matrix.Translation(nt - mw.translation) @ mw
        scale_props(o, area_k(mw.translation.x, mw.translation.y))
        if any(c.type == "MESH" for c in o.children) and o.name.startswith("Docks_Bay"):
            o.scale = o.scale * 0.6                  # (the docked freighter: the bays are closer now)
        stats["markers"] += 1
    for o in objs:
        if o.type == "EMPTY" or (o.parent and o.parent.type in ("EMPTY", "MESH")):
            continue                                 # (children follow their parents)
        if o.type == "LIGHT":
            move_rigid(o)
            stats["lights"] += 1
        elif instancer_of(o):                        # railings, gallery lamps: their points moved
            for v in o.data.vertices:
                v.co = Wv(o.matrix_world @ v.co) if is_identity(o.matrix_world) else v.co
            stats["instancers"] += 1
        elif o.type == "MESH" and is_pack(o):
            dims = o.dimensions
            big = max(dims.x, dims.y) > BIG and not any(s in o.name for s in KEEP_SIZE)
            k = area_k(o.matrix_world.translation.x, o.matrix_world.translation.y) if big else 1.0
            move_rigid(o, min(1.0, max(0.35, k)))
            stats["squeezed" if big else "pack"] += 1
        elif o.type == "MESH":
            if not is_identity(o.matrix_world) or any(s in o.name for s in RIGID_NAMES) and max(o.dimensions.x, o.dimensions.y) < 40:
                move_rigid(o)
                stats["rigid"] += 1
            else:
                warp_mesh(o, stats)
                stats["warped_meshes"] += 1
    # the views outside: everything there slid in with the city (ships' lanes, the outer ring)
    for o in bpy.data.collections["O42_Views"].all_objects:
        if o.parent is None and o.type in ("MESH", "LIGHT") and o.name not in [x.name for x in objs]:
            move_rigid(o)
    print("[o42_compact] %s" % stats)


# ------------------------------------------------------------------ density
QUADS = {"CommerceRing": (0.0, 90.0, "Commerce"), "CivicQuarter": (90.0, 180.0, "Civic"),
         "ResidentialRing": (180.0, 270.0, "Residential"), "AcademyWing": (270.0, 360.0, "Academy")}
ARC_STREETS = [(120.0, 12.0), (183.0, 14.0), (245.0, 12.0)]       # (old radius, old width)
RADIALS = [(-22.0, 10.0), (0.0, 14.0), (22.0, 10.0)]
CLUTTER = ["Prop_Vending_Machine_01", "Prop_Crate_04", "Prop_Hydroponic_Planter_01", "Prop_Crate_08", "Bld_Light_01",
           "Prop_Vending_Machine_02", "Prop_Crate_02"]


def _free_angle(a, a_from, a_to, r_old, margin=2.0):
    """Clear of the spokes at the quadrant's edges and of its radial streets."""
    edge = math.degrees(math.asin(min(1.0, 26.0 / r_old)))
    if a < a_from + edge + margin or a > a_to - edge - margin:
        return False
    mid = (a_from + a_to) / 2
    for off, w in RADIALS:
        h = math.degrees((w / 2 + 2.0) / r_old)
        if abs(a - (mid + off)) < h + margin:
            return False
    return True


def density():
    rng = random.Random(4242)
    stats = {"bridges": 0, "cables": 0, "signs": 0, "clutter": 0}
    cells = neon_cells()
    clutter_ok = []
    for n in CLUTTER:
        try:
            size_of(n)
            clutter_ok.append(n)
        except Exception as e:                       # (a model the pack doesn't have: left out)
            print("[o42_compact] no pack model %s (%s)" % (n, e))
    for district, (a_from, a_to, prefix) in QUADS.items():
        X = bpy.data.collections[district + "_Dress"]
        over = Part(prefix + "_Overhead")
        neon = Part(prefix + "_HangingNeon")
        for r_old, w_old in ARC_STREETS:
            rc = f(r_old)
            hw = w_old / 2 * STREET
            a = a_from + 1.0
            n = 0
            while a < a_to - 1.0:
                a += rng.uniform(2.2, 3.6)
                if not _free_angle(a, a_from, a_to, r_old):
                    continue
                n += 1
                ar = math.radians(a)
                rad = Vector((math.cos(ar), math.sin(ar), 0.0))
                tan = Vector((-rad.y, rad.x, 0.0))
                inner, outer = rad * (rc - hw - 0.4), rad * (rc + hw + 0.4)
                if n % 5 == 0:                       # a skybridge across the street, glass sides, a lit strip under
                    z = rng.choice((11.0, 13.5, 16.0))
                    c = (inner + outer) / 2
                    L = (outer - inner).length
                    over.box((c.x, c.y, z), (L, 3.2, 0.4), "HullDark", yaw=ar)
                    over.box((c.x, c.y, z + 2.8), (L, 3.2, 0.3), "HullMid", yaw=ar)
                    for s in (-1, 1):
                        q = c + tan * s * 1.55
                        over.box((q.x, q.y, z + 1.4), (L, 0.08, 2.4), "Glass", yaw=ar)
                        over.box((q.x, q.y, z + 0.25), (L, 0.12, 0.1), "Strip_Cyan" if s > 0 else "Strip_Magenta", yaw=ar)
                    stats["bridges"] += 1
                elif n % 2 == 0:                     # cables, sagging, two or three at different heights
                    for _ in range(rng.randint(2, 3)):
                        z = rng.uniform(6.5, 12.0)
                        da = rng.uniform(-0.8, 0.8)
                        p0 = Vector((inner.x, inner.y, z))
                        q = math.radians(a + da)
                        p1 = Vector((math.cos(q) * (rc + hw + 0.4), math.sin(q) * (rc + hw + 0.4), z + rng.uniform(-1.0, 1.0)))
                        pts = [p0.lerp(p1, t) - Vector((0, 0, math.sin(t * math.pi) * rng.uniform(0.6, 1.4))) for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
                        for i in range(4):
                            over.beam(pts[i], pts[i + 1], 0.05, "HullDark")
                        stats["cables"] += 1
                else:                                # a neon sign hung over the street, both faces
                    z = rng.uniform(5.5, 8.5)
                    c = rad * rc + Vector((0, 0, z))
                    neon.neon(c.to_tuple(), tan.to_tuple(), rng.uniform(2.4, 3.6), rng.choice(cells), m=rng.choice(("Neon", "NeonFlicker")), double=True)
                    over.beam(c + Vector((0, 0, 0.7)), c + Vector((0, 0, 3.5)), 0.04, "HullDark")
                    stats["signs"] += 1
                # street clutter along both edges (not every step: room to walk)
                if clutter_ok and rng.random() < 0.55:
                    side = rng.choice((-1, 1))
                    p = rad * (rc + side * (hw - 0.6))
                    nm = rng.choice(clutter_ok)
                    yaw = math.degrees(ar) + (90.0 if side < 0 else -90.0)
                    place(nm, X, (p.x, p.y, 0.0), yaw, label="%s_Clutter_%d" % (prefix, stats["clutter"]), nocol=nm.startswith("Bld_Light"))
                    stats["clutter"] += 1
        over.finish(X, nocol=True)
        neon.finish(X, nocol=True)
    print("[o42_compact] density: %s" % stats)


def main():
    if SC.get("o42_compact"):
        raise SystemExit("outpost42.blend is already compact (scene['o42_compact']): this pass runs once.")
    compact()
    density()
    SC["o42_compact"] = True
    print("[o42_compact] the city's N-S extent: %.0f m (was 1200); a few points: concourse r 72 -> %.1f, ring %.1f, docks' end %.1f" % (
        2 * (R_OUT2 + 280 * 0.34), f(72), R_OUT2, R_OUT2 + 280 * 0.34))
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_compact] saved")


main()
