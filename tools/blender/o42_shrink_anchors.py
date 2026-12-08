## Outpost-42's shrink pass, its first step (docs/OUTPOST42.md "Shrink pass"): the doorways and narrow ways the
## compact city's navmesh runs through, as anchors for o42_shrink_map.py. The shrink pulls everything towards the middle,
## so round any ring the city gets shorter too (by S2(r) / r): a wall's door hole, a gap between two bulkheads, an alley
## between two shops narrow with it -- and a 2.4 m door that narrows to 2 m closes to the navmesh (its 0.45 m agent
## radius is ceiled to two 0.3 m cells). Around each anchor the shrink moves everything rigidly instead (full size).
## Each navmesh polygon's middle, edge middles and corners (of the compact city's committed nav.res, dumped by tools/navdump.gd) casts rays both
## ways along four plan directions at knee and chest height; walls on both sides closer than MAX_W apart make it a
## narrow way: its middle and width are an anchor. Run on the compact .blend (before outpost42_shrink.py):
##   godot --headless --path . -s res://tools/navdump.gd -- res://assets/models/zones/outpost42/city/nav.res <pts.json>
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/o42_shrink_anchors.py -- <pts.json>
## -> tools/blender/o42_shrink_anchors.json  [[x, y, z, width, nx, ny], ...] (Blender coordinates, the compact layout;
##    n: across the way, wall to wall)
import bpy, json, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "o42_shrink_anchors.json")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
MAX_W = 5.0                      # walls closer than this on both sides: a doorway or an alley
REACH = MAX_W                    # (each ray's length)
MERGE = 1.0                      # anchors closer than this are one
HEIGHTS = (0.5, 1.4)             # m above the floor (a nav polygon lies about 0.4 m above it)
SC = bpy.context.scene
VIEWS = {o.name for o in bpy.data.collections["O42_Views"].all_objects} if "O42_Views" in bpy.data.collections else set()


def solid(ob):
    n = ob.original.name if ob.original else ob.name
    return not ("NoCol" in n or "_Lit" in n or n in VIEWS)


def cast(dg, org, d):
    """Distance to the first solid surface along d (within REACH), or None."""
    left = REACH
    o = org.copy()
    gone = 0.0
    for _ in range(8):
        ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, o, d, distance=left)
        if not ok:
            return None
        step = (loc - o).length
        if solid(ob):
            return gone + step
        gone += step + 0.01
        left -= step + 0.01
        o = loc + d * 0.01
        if left <= 0.0:
            return None
    return None


def main():
    pts = json.load(open(ARGS[0]))
    dg = bpy.context.evaluated_depsgraph_get()
    dirs = [Vector((math.cos(a), math.sin(a), 0.0)) for a in (0.0, math.pi / 4, math.pi / 2, 3 * math.pi / 4)]
    found = []
    for gx, gy, gz in pts:
        base = Vector((gx, -gz, gy - 0.4))
        best = None
        for h in HEIGHTS:
            org = base + Vector((0.0, 0.0, h))
            for d in dirs:
                a = cast(dg, org, d)
                if a is None:
                    continue
                b = cast(dg, org, -d)
                if b is None or a + b > MAX_W:
                    continue
                if best is None or a + b < best[1]:
                    mid = org + d * (a - b) / 2
                    best = (mid, a + b, d)
        if best:
            found.append((best[0].x, best[0].y, base.z, best[1], best[2].x, best[2].y))
    # merge: a grid of MERGE cells, the narrowest width of each
    cells = {}
    for x, y, z, w, nx, ny in found:
        k = (round(x / MERGE), round(y / MERGE), round(z / 3.0))
        if k not in cells:
            cells[k] = [x, y, z, w, 1, nx, ny]
        else:
            c = cells[k]
            c[0] += x
            c[1] += y
            if w < c[3]:
                c[3], c[5], c[6] = w, nx, ny
            c[4] += 1
    out = [[round(c[0] / c[4], 2), round(c[1] / c[4], 2), round(c[2], 2), round(c[3], 2), round(c[5], 3), round(c[6], 3)]
           for c in cells.values()]
    with open(OUT, "w", newline="\n") as fh:
        json.dump(out, fh, separators=(",", ":"))
    print("[o42_anchors] %d nav points, %d in narrow ways -> %d anchors -> %s" % (len(pts), len(found), len(out), OUT))


main()
