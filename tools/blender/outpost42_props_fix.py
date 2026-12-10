## Outpost-42: the audit's last prop findings fixed, one by one (docs/OUTPOST42.md "World integrity"). Runs after
## outpost42_edges.py, from the audit's own report (assets/renders/outpost42/audit/city_spots.json, written by
## tools/verify_world_integrity.gd city): idempotent -- a fixed prop isn't in the next report.
##   PROP_IN_WALL  pushed straight back out of the wall the audit's ray met (its direction, the depth + MARGIN)
##   PROP_SUNK     raised onto the floor that rises round it (the depth the audit measured)
##   PROP_FLOAT    a billboard or sign hanging in the air over a street: two support posts under it, down to the floor
## The prop is found by name and place: a point of a point-cloud instancer (instances_of), an object whose mesh is the
## prop's, or a loose part (island) of a merged object ("Name#n" in the report).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_props_fix.py
import bpy, bmesh, json, math, os
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())                 # (Part)
SPOTS = os.path.join(HERE, "..", "..", "assets", "renders", "outpost42", "audit", "city_spots.json")
SC = bpy.context.scene
STAIRS = json.load(open(os.path.join(HERE, "..", "..", "assets", "models", "zones", "outpost42", "city", "stairs.json"),
                        encoding="utf-8"))["stairs"]
MARGIN = 0.05
REACH = 1.2           # how far a placement's middle may be from the audit's (m)
## Crates pushed back and forth between two walls by earlier runs (before the push count was kept): (prop, Godot spot)
WEDGED = [("O42G_Prop_Crate_01", (-73.8, -11.6, 73.4)), ("O42_Prop_Crate_06", (-69.0, 0.9, 19.0))]
POST = 0.14           # support post side (m)


def bl(v):
    return Vector((v[0], -v[2], v[1]))


def prop_of(what):
    """'O42_Prop_Bench_Seat_01 [RingPromenade_W] ...' -> ('O42_Prop_Bench_Seat_01', island index or None)."""
    name = what.split(" [")[0]
    if "#" in name:
        n, i = name.split("#")
        return n, int(i)
    return name, None


def src_box(me):
    lo = Vector([min(v.co[i] for v in me.vertices) for i in range(3)])
    hi = Vector([max(v.co[i] for v in me.vertices) for i in range(3)])
    return lo, hi


def candidates(name):
    """Every placement of prop `name`: ('point', instancer, index, centre, lo, hi) / ('object', ob, None, centre, lo, hi)."""
    out = []
    bare = name.replace("O42G_", "").replace("O42_", "")
    for o in bpy.data.objects:
        if o.type != "MESH":
            continue
        if o.get("instances_of") == bare and any(m.type == "NODES" for m in o.modifiers):
            src = bpy.data.meshes.get(name) or bpy.data.meshes.get("O42_" + bare) or bpy.data.meshes.get("O42G_" + bare)
            if src is None:
                continue
            slo, shi = src_box(src)
            me = o.data
            for i, v in enumerate(me.vertices):
                rz = me.attributes["rot"].data[i].vector[2]
                sc = Vector(me.attributes["scl"].data[i].vector)
                m = o.matrix_world @ Matrix.Translation(v.co) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Diagonal((*sc, 1.0))
                pts = [m @ Vector((x, y, z)) for x in (slo.x, shi.x) for y in (slo.y, shi.y) for z in (slo.z, shi.z)]
                lo = Vector([min(p[k] for p in pts) for k in range(3)])
                hi = Vector([max(p[k] for p in pts) for k in range(3)])
                out.append(("point", o, i, (lo + hi) / 2, lo, hi))
        elif o.data.name.split(".")[0] in (name, "O42_" + bare) or o.name.split(".")[0] == name:
            pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
            lo = Vector([min(p[k] for p in pts) for k in range(3)])
            hi = Vector([max(p[k] for p in pts) for k in range(3)])
            out.append(("object", o, None, (lo + hi) / 2, lo, hi))
    return out


def island_near(o, at):
    """The loose part of merged object `o` whose middle is nearest `at`: (vertex indices, lo, hi)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    seen, best = set(), None
    for v0 in bm.verts:
        if v0.index in seen:
            continue
        stack, isl = [v0], []
        seen.add(v0.index)
        while stack:
            v = stack.pop()
            isl.append(v.index)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w.index not in seen:
                    seen.add(w.index)
                    stack.append(w)
        ps = [o.matrix_world @ bm.verts[i].co for i in isl]
        lo = Vector([min(p[k] for p in ps) for k in range(3)])
        hi = Vector([max(p[k] for p in ps) for k in range(3)])
        d = ((lo + hi) / 2 - at).length
        if best is None or d < best[0]:
            best = (d, isl, lo, hi)
    bm.free()
    return best


def move(c, d):
    kind, o, i = c[0], c[1], c[2]
    if kind == "point":
        local = o.matrix_world.inverted().to_3x3() @ d
        o.data.vertices[i].co += local
        o.data.update()
    else:
        o.matrix_world = Matrix.Translation(d) @ o.matrix_world


def floor_below(p, skip):
    dg = bpy.context.evaluated_depsgraph_get()
    o = p.copy()
    for _ in range(8):
        ok, loc, n, i, ob, m = SC.ray_cast(dg, o, Vector((0, 0, -1)), distance=40.0)
        if not ok:
            return None
        if ob.original == skip or "NoCol" in ob.original.name or ob.original.name.startswith("RO_") or n.z < 0.7:
            o = loc - Vector((0, 0, 0.01))
            continue
        return loc.z
    return None


def posts(c, label):
    """Two support posts under a hanging billboard, at the ends of its long side, down to the floor."""
    lo, hi = c[4], c[5]
    long_x = (hi.x - lo.x) >= (hi.y - lo.y)
    mid = (lo + hi) / 2
    span = (hi.x - lo.x) if long_x else (hi.y - lo.y)
    p = Part("O42Fix_BillboardPosts_%s" % label)
    made = 0
    for s in (-1, 1):
        off = s * span * 0.35
        x = mid.x + (off if long_x else 0.0)
        y = mid.y + (0.0 if long_x else off)
        f = floor_below(Vector((x, y, lo.z - 0.05)), c[1])
        if f is None:
            continue
        h = lo.z - f + 0.05
        p.box((x, y, f + h / 2), (POST, POST, h), "HullDark")
        made += 1
    if made == 0:
        # nothing under it (a sign over a planter bed): hung on two rods from what's over it instead
        dg = bpy.context.evaluated_depsgraph_get()
        for s in (-1, 1):
            off = s * span * 0.35
            x = mid.x + (off if long_x else 0.0)
            y = mid.y + (0.0 if long_x else off)
            o = Vector((x, y, hi.z + 0.05))
            for _ in range(6):
                ok, loc, n, i, ob, m = SC.ray_cast(dg, o, Vector((0, 0, 1)), distance=40.0)
                if not ok:
                    break
                if ob.original == c[1] or "NoCol" in ob.original.name or ob.original.name.startswith("RO_"):
                    o = loc + Vector((0, 0, 0.01))
                    continue
                h = loc.z - hi.z + 0.05
                p.box((x, y, hi.z - 0.05 + h / 2), (0.05, 0.05, h), "HullDark")
                made += 1
                break
    coll = c[1].users_collection[0]
    p.finish(coll)
    return made


## Where a floor is drawn but its collision has a gap (the audit's FALL_VOID over a drawn floor): a collision-only plate
## (Godot spot, size in m).
FLOOR_GAPS = [((-7.0, -12.0, 121.0), 3.0)]


def floor_patches():
    for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_FloorGap_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    for i, (at, size) in enumerate(FLOOR_GAPS):
        c = bl(at)
        p = Part("O42Fix_FloorGap_%d" % i)
        p.box((c.x, c.y, c.z - 0.1), (size, size, 0.2), "HullDark")
        p.finish(bpy.data.collections["Underdecks_Arch"], name="O42Fix_FloorGap_%d_ColOnly" % i)
        print("[o42_props] a collision plate under the drawn floor at %s" % (at,))


def main():
    floor_patches()
    import hashlib
    raw = open(SPOTS, "rb").read()
    sig = hashlib.md5(raw).hexdigest()
    if SC.get("o42_props_report") == sig:
        print("[o42_props] this report was applied already: re-run the audit first")
        return
    spots = json.loads(raw.decode("utf-8"))
    for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_BillboardPosts_")]:
        pass                                            # (posts already made stay: their billboard isn't reported again)
    cache = {}
    used = set()
    done = {"PROP_IN_WALL": 0, "PROP_SUNK": 0, "PROP_FLOAT": 0}
    left = []
    for n, f in enumerate(spots):
        t = f["type"]
        if t not in done or not f.get("fail") or f.get("allowed"):
            continue
        name, isl = prop_of(f["what"])
        at = bl(f["at"])
        if isl is not None:
            o = bpy.data.objects.get(name)
            if o is None:
                left.append(f["what"])
                continue
            hit = island_near(o, at)
            if hit is None or hit[0] > REACH:
                left.append(f["what"])
                continue
            if t == "PROP_SUNK":
                dz = Vector((0, 0, float(f["value"]) + 0.02))
                local = o.matrix_world.inverted().to_3x3() @ dz
                for i in hit[1]:
                    o.data.vertices[i].co += local
                o.data.update()
                done[t] += 1
                print("[o42_props] %s raised %.2f m" % (f["what"].split(" [")[0], dz.z))
            else:
                left.append(f["what"])
            continue
        if name not in cache:
            cache[name] = candidates(name)
        cs = sorted([c for c in cache[name] if (c[1].name, c[2]) not in used], key=lambda c: (c[3] - at).length)
        if not cs or (cs[0][3] - at).length > REACH:
            left.append("%s (nearest %.2f m)" % (f["what"], (cs[0][3] - at).length if cs else -1))
            continue
        c = cs[0]
        used.add((c[1].name, c[2]))                     # (two findings never move one placement)
        if t == "PROP_IN_WALL" and "O42Fix_Stairs_" in f["what"]:
            # into a flight's steps: out sideways from the flight (a world axis slides it along a diagonal flight)
            fl = f["what"].split("O42Fix_Stairs_")[1].replace("_Steps_NoCol", "")
            st = next((x for x in STAIRS if x["name"] == fl), None)
            if st is None:
                left.append(f["what"])
                continue
            foot, top = bl(st["foot"]), bl(st["top"])
            nd = (top - foot)
            nd.z = 0.0
            nd.normalize()
            pp = Vector((-nd.y, nd.x, 0.0))
            rel = c[3] - foot
            side = 1.0 if rel.dot(pp) >= 0.0 else -1.0
            half = max((c[5] - c[4]).x, (c[5] - c[4]).y) / 2
            need = st["width"] / 2 + 0.35 + half - abs(rel.dot(pp))
            if need > 0.0:
                move(c, pp * side * need)
            print("[o42_props] %s moved %.2f m out to the side of flight %s" % (name, max(need, 0.0), fl))
            done[t] += 1
            continue
        pushed = json.loads(SC.get("o42_props_pushed", "{}"))
        pkey = "%s|%s|%s" % (name, c[1].name, c[2])
        wedged = any((c[3] - bl(w[1])).length < 1.5 and w[0] == name for w in WEDGED)
        if t == "PROP_IN_WALL" and any(k in name for k in ("Crate", "Barrel", "Box")) and (pushed.get(pkey, 0) >= 1 or wedged):
            # pushed once and still in a wall: wedged in a gap narrower than itself, with no clear spot -- removed
            if c[0] == "point":
                bm = bmesh.new()
                bm.from_mesh(c[1].data)
                bm.verts.ensure_lookup_table()
                bmesh.ops.delete(bm, geom=[bm.verts[c[2]]], context="VERTS")
                bm.to_mesh(c[1].data)
                bm.free()
                c[1]["instance_count"] = len(c[1].data.vertices)
                cache.pop(name, None)
            else:
                bpy.data.objects.remove(c[1], do_unlink=True)
            print("[o42_props] %s removed: wedged in a gap narrower than itself" % name)
            done[t] += 1
            continue
        if t == "PROP_IN_WALL":
            pushed[pkey] = pushed.get(pkey, 0) + 1
            SC["o42_props_pushed"] = json.dumps(pushed)
            d = f.get("dir") or [0, 0, 0]
            dv = bl(d)
            dv.z = 0.0
            if dv.length < 0.5:
                left.append(f["what"])
                continue
            dv.normalize()
            move(c, -dv * (float(f["value"]) + MARGIN))
            print("[o42_props] %s pushed %.2f m out of %s" % (name, float(f["value"]) + MARGIN, f["what"].split(" into ")[-1]))
        elif t == "PROP_SUNK":
            move(c, Vector((0, 0, float(f["value"]) + 0.02)))
            print("[o42_props] %s raised %.2f m onto its floor" % (name, float(f["value"]) + 0.02))
        elif t == "PROP_FLOAT":
            if not any(k in name for k in ("Billboard", "Symbol", "Sign")):
                left.append(f["what"])
                continue
            k = posts(c, "%s_%d" % (name.replace("O42_", ""), n))
            print("[o42_props] %s: %d support posts down to the floor" % (name, k))
        done[t] += 1
    print("[o42_props] %s; left: %s" % (done, left))
    SC["o42_props_report"] = sig
    bpy.ops.wm.save_mainfile()
    print("[o42_props] saved")


main()
