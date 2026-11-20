## Outpost-42's signs, whole (docs/OUTPOST42.md "Colour and stairs"): every neon sign and holo logo (faces wearing
## O42_Neon / NeonV / NeonFlicker / NeonFlickerV / HoloLogo -- islands of the districts' merged lit objects) is sampled
## on a grid; a short ray from each sample out of its face finds anything covering it (the compact pass squeezed the
## facades: signs sank into pillars and side walls -- "RETRO DINER" read "RO DIN"). A covered sign is nudged off its
## wall (up to 0.3 m) or, if that doesn't clear it, shrunk about its middle (to 55 % at the least) until every sample
## shows. Safe to re-run: signs that show whole are left alone.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_signs.py [-- --dry]
import bpy, bmesh, math, sys
from mathutils import Vector

DRY = "--dry" in sys.argv
SC = bpy.context.scene
SIGN_MATS = ("O42_Neon", "O42_NeonV", "O42_NeonFlicker", "O42_NeonFlickerV", "O42_HoloLogo")
REACH = 1.2                       # how far in front of a sign a covering surface counts (m): a pillar a stride in
                                  # front of it cuts it off as surely as the wall it sinks into
GRID = (9, 3)
SKIP = ("RO_", "O42Fix_StairRamp_")


def islands(bm, faces):
    seen, out = set(), []
    fs = set(faces)
    for f0 in faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            fc = stack.pop()
            isl.append(fc)
            for e in fc.edges:
                for g in e.link_faces:
                    if g in fs and g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        out.append(isl)
    return out


def frame(isl, mw):
    """The island's middle, normal, in-plane axes and half sizes (world)."""
    n = Vector()
    for f in isl:
        n += (mw.to_3x3() @ f.normal) * f.calc_area()
    n.normalize()
    vs = [mw @ v.co for f in isl for v in f.verts]
    c = sum(vs, Vector()) / len(vs)
    up = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((0, 1, 0))
    u = up.cross(n).normalized()
    v = n.cross(u).normalized()
    us = [(p - c).dot(u) for p in vs]
    ws = [(p - c).dot(v) for p in vs]
    c = c + u * ((max(us) + min(us)) / 2) + v * ((max(ws) + min(ws)) / 2)
    return c, n, u, v, (max(us) - min(us)) / 2, (max(ws) - min(ws)) / 2


def covered(dg, c, n, u, v, hu, hv, own):
    """How many grid samples of the sign (centre c, normal n) something covers within REACH in front."""
    k = 0
    for i in range(GRID[0]):
        for j in range(GRID[1]):
            p = c + u * (hu * 0.9 * (2 * i / (GRID[0] - 1) - 1)) + v * (hv * 0.8 * (2 * j / (GRID[1] - 1) - 1))
            org = p + n * 0.01
            for _ in range(4):
                ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, org, n, distance=max(0.01, REACH - (org - p).length))
                if not ok:
                    break
                o = ob.original
                if o == own or o.name.startswith(SKIP) or any(m and m.name.startswith(SIGN_MATS + ("O42_Glass", "O42_Holo", "O42_Strip", "O42_Steam")) for m in o.data.materials[:1]) \
                        or "Glass" in o.name or "Holo" in o.name or "Steam" in o.name or "Fog" in o.name:
                    org = loc + n * 0.01
                    continue
                k += 1
                break
    return k


def main():
    dg = bpy.context.evaluated_depsgraph_get()
    fixed = 0
    seen = 0
    for o in list(bpy.data.objects):
        if o.type != "MESH" or o.name.startswith(SKIP) or not o.data.materials or o.library is not None:
            continue
        idxs = [i for i, m in enumerate(o.data.materials) if m and m.name.split(".")[0] in SIGN_MATS]
        if not idxs or o.data.users > 1:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        faces = [f for f in bm.faces if f.material_index in idxs]
        changed = False
        mw = o.matrix_world
        inv = mw.inverted()
        for isl in islands(bm, faces):
            seen += 1
            c, n, u, v, hu, hv = frame(isl, mw)
            if hu < 0.2 or hv < 0.05:
                continue
            k = covered(dg, c, n, u, v, hu, hv, o)
            if k == 0:
                continue
            k2 = covered(dg, c, -n, u, v, hu, hv, o)           # (its face may be the other side: the wall behind)
            if k2 == 0:
                continue
            if k2 < k:
                n, k = -n, k2
            verts = {vv for f in isl for vv in f.verts}
            # the least change that shows it whole: off its wall, then slid along it, then smaller (in that order)
            tries = [(off, 0.0, 1.0) for off in (0.06, 0.12, 0.2, 0.3, 0.45, 0.6)]
            tries += [(0.06, s * d, 1.0) for d in (0.25, 0.5, 0.75, 1.0) for s in (1, -1)]
            tries += [(0.06, s * d, sc) for sc in (0.9, 0.8, 0.7, 0.6, 0.5, 0.45) for d in (0.0, 0.4, 0.8) for s in ((1, -1) if d else (1,))]
            done = None
            for off, slide, sc in tries:
                if covered(dg, c + n * off + u * slide, n, u, v, hu * sc, hv * sc, o) == 0:
                    done = (off, slide, sc)
                    break
            if done is None:
                print("[o42_signs] %s: a sign at %s still covered (%d of %d samples) -- left as is" % (o.name, tuple(round(x, 1) for x in c), k, GRID[0] * GRID[1]))
                continue
            off, slide, sc = done
            for vv in verts:
                w = mw @ vv.co
                w = c + (w - c) * sc + n * off + u * slide
                vv.co = inv @ w
            changed = True
            fixed += 1
            print("[o42_signs] %s: a sign %.1f m wide at %s off its wall %.2f m, slid %.2f m, %d %% size (%d samples were covered)" % (
                o.name, hu * 2, tuple(round(x, 1) for x in c), off, slide, round(sc * 100), k))
        if changed:
            bm.to_mesh(o.data)
            o.data.update()
            dg = bpy.context.evaluated_depsgraph_get()
            dg.update()
        bm.free()
    print("[o42_signs] %d signs checked, %d moved off their walls" % (seen, fixed))
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_signs] saved")


main()
