## Outpost-42's shrink pass (docs/OUTPOST42.md "Shrink pass"): ONE-TIME, on the committed (compact, polished, stairs,
## signs) assets/models/zones/outpost42.blend; refuses a second run (scene["o42_shrink"]). The compact city still took
## 80-90 s to cross at a run; this pulls it in about 20 % more (o42_shrink_map.py's S2: the Concourse, the ring
## and the streets squeezed, the lots barely, the outer modules pulled in and shortened) so the walk from the arrival to
## the lounge is about 375 m on the navmesh (61-69 s at a run; it was 486). Nothing is scaled whole -- and round every doorway and narrow way the compact city's
## navmesh runs through (o42_shrink_anchors.py: run it first) everything moves rigidly, so openings keep their width:
##   our architecture   walls, floors, vaults, buildings: per vertex through S, its small loose parts (6 m and under:
##                      counters, kiosks, sign plates, screens, neon) moved whole at their size; deck UVs re-mapped
##   pack placements    props, doors, seats, lamps, trees, pods: moved whole at full size; only the big ones (over 9 m:
##                      hab pods, building pieces) squeezed in xy by the local area scale, as the compact pass did
##   the booths         the Docks' control booths (O42Fix_Booth_n) moved whole: the stairs pass lays their flights
##   markers, lights    moved; discovery radii, fog extents, the shield's width and the cranes' rails scaled to match
## Then (same run): the facades re-UV'd (outpost42_polish.py facades(): a window bay keeps its proportions), and the
## scene flag set so outpost42_polish.py composes S into W -- run outpost42_stairs.py (every flight rebuilt full size
## at its shrunk landing, wells and rails re-cut) and outpost42_signs.py next, then export (docs/OUTPOST42.md).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_shrink.py [-- --dry]
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())
exec(open(os.path.join(HERE, "o42_shrink_map.py"), encoding="utf-8").read())
_src = open(os.path.join(HERE, "outpost42_compact.py"), encoding="utf-8").read()
_helpers = _src[_src.index("CON = 0.8"):_src.index("def compact():")]
## One change to warp_mesh: a loose part that is a SURFACE -- flat (a box's bottom cap, a floor plate) or a thin upright
## plate (a wall panel) -- follows the walls and floors per vertex instead of moving whole. Moved whole at full size,
## a jamb's bottom cap lay across its doorway facing down, and the 6 m wall panels flanking the ring gates stuck 0.9 m
## into them (the ring is shorter round about): in both the navmesh stopped at the door.
def _surface(verts):
    if max(v.co.z for v in verts) - min(v.co.z for v in verts) <= 0.05:
        return True
    pts = [(v.co.x, v.co.y) for v in verts]
    long, thin = 0.0, 1e9
    for k in range(12):
        a = math.radians(k * 15.0)
        c, s_ = math.cos(a), math.sin(a)
        d = [x * c + y * s_ for x, y in pts]
        w = max(d) - min(d)
        thin, long = min(thin, w), max(long, w)
    return thin <= 0.25 and long >= 2.0


## And where a part moved whole reaches into a doorway's held zone from one side (a stall counter beside the Backwash
## door), it moves with its point nearest the opening, not its middle: that edge stays where the doorway wants it, and the
## part keeps its size beyond. By the middle, two 5 m counters closed a 1.8 m gap to 0.56 m.
_ANCHOR_GRID = {}
for _a in ANCHORS:
    if _a[3] >= ANCHOR_MIN_W:
        _ANCHOR_GRID.setdefault((math.floor(_a[0] / 6.0), math.floor(_a[1] / 6.0)), []).append(_a)


def _rigid_shift(verts, c):
    z0 = min(v.co.z for v in verts)
    best = None
    for i in range(math.floor(c.x / 6.0) - 2, math.floor(c.x / 6.0) + 3):
        for j in range(math.floor(c.y / 6.0) - 2, math.floor(c.y / 6.0) + 3):
            for ax, ay, az, w, nx, ny in _ANCHOR_GRID.get((i, j), ()):
                if abs(az - z0) > 2.5:             # (another deck)
                    continue
                ss = [(v.co.x - ax) * nx + (v.co.y - ay) * ny for v in verts]
                if min(ss) * max(ss) <= 0.0:       # (across the opening: a lintel, a sign over it -- by the middle)
                    continue
                k = min(range(len(ss)), key=lambda q: abs(ss[q]))
                vv = verts[k]
                if abs(ss[k]) > w / 2 + ANCHOR_HOLD:
                    continue
                if abs(-(vv.co.x - ax) * ny + (vv.co.y - ay) * nx) > ANCHOR_DEPTH:
                    continue
                if best is None or abs(ss[k]) < best[0]:
                    best = (abs(ss[k]), vv.co.copy())
    if best is None:
        return Wv(c) - c
    p = Vector((best[1].x, best[1].y, 0.0))
    return Wv(p) - p


_mid = "            d = Wv(c) - c\n            for v in verts:\n                v.co += d\n"
assert _mid in _helpers
_helpers = _helpers.replace(_mid, _mid.replace("d = Wv(c) - c", "d = _rigid_shift(list(verts), c)"))
_rule = "if max(max(xs) - min(xs), max(ys) - min(ys)) <= RIGID:"
assert _rule in _helpers
_helpers = _helpers.replace(_rule, "if max(max(xs) - min(xs), max(ys) - min(ys)) <= RIGID and not _surface(verts):")
exec(_helpers)     # (the compact pass's helpers: warp_mesh, move_rigid...)
_pol = open(os.path.join(HERE, "outpost42_polish.py"), encoding="utf-8").read()
exec(_pol[_pol.index("BAY_PER_STOREY = "):_pol.index("# ------------------------------------------------------------------ stairs")])  # (facades())

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRY = "--dry" in ARGS
SC = bpy.context.scene

# the compact helpers read these globals: point them at the shrink map (S: S2 with the doorways held)
W = S
ACROSS = ACROSS2


def Wv(v):
    x, y = S(v.x, v.y)
    return Vector((x, y, v.z))


def area_k(x, y):
    p = Vector(S(x, y))
    dx = Vector(S(x + 1.0, y)) - p
    dy = Vector(S(x, y + 1.0)) - p
    return math.sqrt(max(abs(dx.x * dy.y - dx.y * dy.x), 1e-4))


## Big pack pieces set by hand after their move: (dx, dy) m, then a y squeeze about their middle. The Concourse squeeze
## left this hab pod's corner 0.4 m from a Concourse pillar, on the only way from the S spoke into the Residential
## quadrant (and its stairs down to the Backwash); a stair sign stands 1.1 m behind it, so it gives a little of its depth.
ADJUST = {"Residential_Pod_001_0": ((0.0, -1.0), 0.92)}


## Markers set by hand after their move (dx, dy m). Secret_2's way out lands where its marker is (the bake links the
## two by the navmesh nearest each): moved with the city it sat 6 cm outside the secret corridor's last pod, whose floor
## stands 0.6 m above the Backwash's -- the link landed on that and the Black Market was cut off. On the corridor now.
MARKER_ADJUST = {"Secret_2_Exit": (0.3, 1.0)}


## Moved whole by their middle (built from absolute coordinates by the polish: the stairs pass finds their doors there).
WHOLE = ("O42Fix_Booth_",)


def move_whole_mesh(o):
    """An identity-matrix mesh moved as one piece: every vertex by S of its bounding box's middle."""
    vs = o.data.vertices
    if not len(vs):
        return
    xs = [v.co.x for v in vs]
    ys = [v.co.y for v in vs]
    c = Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, 0.0))
    d = Wv(c) - c
    for v in vs:
        v.co += d
    o.data.update()


def _turns_over(f, mapped):
    """Would face f, its vertices put through S, face the other way?"""
    n0 = f.normal
    if f.calc_area() < 1e-3:                      # (a collinear sliver: no floor, and halving it makes more)
        return False
    vs = [mapped(v) for v in f.verts]
    n1 = Vector()
    for a in range(len(vs)):                      # (Newell's normal: right for a bent quad as well)
        p, q = vs[a], vs[(a + 1) % len(vs)]
        n1 += Vector(((p.y - q.y) * (p.z + q.z), (p.z - q.z) * (p.x + q.x), (p.x - q.x) * (p.y + q.y)))
    if len(vs) > 3:                               # (and each triangle of it, however the export cuts it)
        for o in range(len(vs) if len(vs) == 4 else 1):
            for a in range(1, len(vs) - 1):
                p, q, r = vs[o], vs[(o + a) % len(vs)], vs[(o + a + 1) % len(vs)]
                t = (q - p).cross(r - p)
                if t.length > 1e-6 and t.dot(n0) < 0.0:
                    return True
    return n1.length > 1e-9 and n1.dot(n0) < 0.0


def unfold_faces(o, stats):
    """S folds nowhere, but it maps vertices: a big face with one corner in a doorway's stretch (a 7 m floor quad
    with a vertex in the door's middle) can come out bent over -- a floor facing down, which the navmesh won't stand
    on. Such faces are cut into triangles and halved until none turns over."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cache = {}

    def mapped(v):
        k = (v.co.x, v.co.y, v.co.z)
        if k not in cache:
            cache[k] = Wv(v.co)
        return cache[k]
    n0 = len(bm.faces)
    left = 0
    for it in range(8):
        bm.normal_update()
        bad = [f for f in bm.faces if _turns_over(f, mapped)]
        left = len(bad)
        if not bad:
            break
        polys = [f for f in bad if len(f.verts) > 3]
        if polys:
            bmesh.ops.triangulate(bm, faces=polys)
            continue                               # (the cut alone may do it: look again)
        edges = list({e for f in bad for e in f.edges})
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=False)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3 and any(e in edges for e in f.edges)])
    if os.environ.get("O42_FLIPS") and left:
        for f in [f for f in bm.faces if _turns_over(f, mapped)][:3]:
            print("[o42_shrink] stays over: %s n %s verts %s -> %s" % (o.name, tuple(round(c, 2) for c in f.normal),
                  [tuple(round(c, 2) for c in v.co) for v in f.verts], [tuple(round(c, 2) for c in mapped(v)) for v in f.verts]))
    stats["split_faces"] += len(bm.faces) - n0
    stats["flipped_left"] += left
    if len(bm.faces) != n0:
        bm.to_mesh(o.data)
        o.data.update()
    bm.free()


def flipped(o, before):
    """Faces (of a warped mesh) whose normal turned over: floors now facing down and the like."""
    n = 0
    for p in o.data.polygons:
        b = before.get(p.index)
        if b is not None and p.area > 1e-3 and b.dot(p.normal) < -0.2:
            n += 1
            if n <= 4 and os.environ.get("O42_FLIPS"):
                c = p.center
                print("[o42_shrink] turned over: %s (%.1f, %.1f, %.1f) area %.3f" % (o.name, c.x, c.y, c.z, p.area))
    return n


def shrink():
    stats = {"rigid": 0, "pack": 0, "squeezed": 0, "warped_meshes": 0, "rigid_parts": 0, "warped_parts": 0,
             "markers": 0, "lights": 0, "instancers": 0, "whole": 0, "split_faces": 0, "flipped_left": 0, "flipped_faces": 0}
    objs = city_objects()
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
        if o.name in MARKER_ADJUST:
            dx, dy = MARKER_ADJUST[o.name]
            o.matrix_world = Matrix.Translation(Vector((dx, dy, 0.0))) @ o.matrix_world
        stats["markers"] += 1
    for o in objs:
        if o.type == "EMPTY" or (o.parent and o.parent.type in ("EMPTY", "MESH")):
            continue
        if o.type == "LIGHT":
            move_rigid(o)
            stats["lights"] += 1
        elif instancer_of(o):
            for v in o.data.vertices:
                v.co = Wv(o.matrix_world @ v.co) if is_identity(o.matrix_world) else v.co
            stats["instancers"] += 1
        elif o.type == "MESH" and o.name.startswith(WHOLE):
            move_whole_mesh(o)
            stats["whole"] += 1
        elif o.type == "MESH" and is_pack(o):
            dims = o.dimensions
            big = max(dims.x, dims.y) > BIG and not any(s in o.name for s in KEEP_SIZE)
            k = area_k(o.matrix_world.translation.x, o.matrix_world.translation.y) if big else 1.0
            move_rigid(o, min(1.0, max(0.35, k)))
            if o.name in ADJUST:
                (dx, dy), ky = ADJUST[o.name]
                c = o.matrix_world.translation.copy()
                o.matrix_world = (Matrix.Translation(c + Vector((dx, dy, 0.0))) @ Matrix.Diagonal((1.0, ky, 1.0, 1.0))
                                  @ Matrix.Translation(-c) @ o.matrix_world)
            stats["squeezed" if big else "pack"] += 1
        elif o.type == "MESH":
            if not is_identity(o.matrix_world) or any(s in o.name for s in RIGID_NAMES) and max(o.dimensions.x, o.dimensions.y) < 40:
                move_rigid(o)
                stats["rigid"] += 1
            else:
                unfold_faces(o, stats)
                before = {p.index: p.normal.copy() for p in o.data.polygons}
                warp_mesh(o, stats)
                stats["flipped_faces"] += flipped(o, before)
                stats["warped_meshes"] += 1
    names = {x.name for x in objs}
    for o in bpy.data.collections["O42_Views"].all_objects:
        if o.parent is None and o.type in ("MESH", "LIGHT") and o.name not in names:
            move_rigid(o)
    print("[o42_shrink] %s" % stats)


def main():
    if SC.get("o42_shrink"):
        raise SystemExit("outpost42.blend is already shrunk (scene['o42_shrink']): this pass runs once.")
    if not ANCHORS:
        raise SystemExit("no tools/blender/o42_shrink_anchors.json: run o42_shrink_anchors.py first")
    if not SC.get("o42_stairs"):
        raise SystemExit("run on the committed .blend (compact, polished, stairs and signs passes applied)")
    shrink()
    facades()
    SC["o42_shrink"] = 1
    spawn = bpy.data.objects.get("Spawn_Arrival")
    print("[o42_shrink] ring outer edge %.1f -> %.1f m; the Docks end %.1f, the Leisure Deck end %.1f; Spawn_Arrival y %.1f" % (
        RING_OUT, R_OUT_S, g2(RING_OUT) + (MOD2["N"][2] - RING_OUT) * MOD2["N"][3],
        g2(RING_OUT) + (MOD2["S"][2] - RING_OUT) * MOD2["S"][3], spawn.matrix_world.translation.y if spawn else 0.0))
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_shrink] saved")


main()
