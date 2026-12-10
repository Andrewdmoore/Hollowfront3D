## Outpost-42: the audit's last open spots closed (docs/OUTPOST42.md "Edges pass"). Runs after outpost42_settle.py on
## every rebuild (idempotent: its own pieces are rebuilt, its moves keyed on scene flags).
##   backing  the districts' ceiling lattices (*_Ceiling: tiles with sky between them) get a continuous deck 0.4 m over
##            them; then every view ray still escaping the city (tools/verify_world_integrity.gd city --voids ->
##            assets/renders/outpost42/audit/city_void_rays.json): rings of rays round it find the gap's rim; where the rim
##            is the building's skin (shell, glass, bulkheads, walls) at one depth, a panel in the rim's own material goes
##            just behind it, where the ray crosses it, sized to the gap (O42Fix_Backing_<collection>_NoCol)
##   rails    the walkable edges with nothing under them -- the six openings the settle pass reported and the audit's
##            FALL_VOID edges: a grid of rays maps floor and drop round each spot, and every unguarded floor-drop edge
##            gets a guard rail (posts, mid and top rails, a glass infill, collision) and a trim skirt down its face (O42Fix_EdgeRail_n)
##   palms    the ring's palms still in the window ribs (Ring_Palm_144 and 288, and 072 / 216 / 336), each with its
##            planter, moved out from the ring's inner (window) wall until clear; benches and crates a new rail runs
##            through are moved back off the edge
##   trees    the Commerce plazas' trees stood on their planters' rims, 0.4 m over the soil: set into it
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_edges.py
import bpy, bmesh, json, math, os, re
from collections import Counter, defaultdict
from mathutils import Vector, Quaternion

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())                 # (Part, mat)
AUDIT = os.path.join(HERE, "..", "..", "assets", "renders", "outpost42", "audit")
SC = bpy.context.scene
SKIP = ("RO_", "Tram_Car_")          # fog volumes, the moving trams: neither stops a view nor holds a floor
# the settle pass's six HOLE reports (Godot): the Arrival Docks tram platform's track edge (two), a Concourse gallery
# edge, the deck edge by Tram_2's stair top; the two Concourse ground-floor ones are solid floor (its rays met the
# fog volumes) and are left alone
OPENINGS = [(4.0, 11.3, -117.0), (0.0, 11.3, -117.0), (-11.0, 9.3, -42.0), (78.0, 11.2, -90.0)]
PALMS = {"072": 1.02, "144": 1.54, "216": 1.23, "288": 1.44, "336": 0.38}     # (the settle pass's LEFT depths)
RING = (0.08, 1.5, 4.0, 9.0)          # degrees: the rings of rays round an escaping one


def bl(v):
    return Vector((v[0], -v[2], v[1]))


_dg = None


def cast(o, d, dist=900.0, skip_nocol=False):
    for _ in range(12):
        ok, loc, n, i, ob, m = SC.ray_cast(_dg, o, d, distance=dist)
        if ok and (ob.original.name.startswith(SKIP) or (skip_nocol and "NoCol" in ob.original.name)):
            dist -= (loc - o).length + 0.01
            o = loc + d * 0.01
            continue
        return (ok, loc, n, i, ob) if ok else (False, None, None, None, None)
    return (False, None, None, None, None)


def clear(prefix):
    for o in [o for o in bpy.data.objects if o.name.startswith(prefix)]:
        bpy.data.objects.remove(o, do_unlink=True)


# ------------------------------------------------------------------ backing

def material_of(ob, idx):
    try:
        poly = ob.data.polygons[idx]
        return ob.material_slots[poly.material_index].material if ob.material_slots else None
    except Exception:
        return None


RIM = ("Shell", "Glass", "Bulkhead", "Ceiling", "Roof", "Skylight", "Wall", "Facade", "Dome", "Vault", "Backing")
DECK_CELL = 3.0


def ceilings():
    """A dark deck DECK_OVER above each district's ceiling lattice (*_Ceiling), over every DECK_CELL square the
    lattice reaches into: its gaps show the deck, not the sky."""
    global _dg
    n = 0
    for c in [o for o in bpy.data.objects if o.type == "MESH" and re.match(r"^[A-Za-z]+_Ceiling$", o.name)]:
        vs = [c.matrix_world @ v.co for v in c.data.vertices]
        if not vs:
            continue
        top = max(v.z for v in vs)
        cells = set()
        for v in vs:
            cells.add((math.floor(v.x / DECK_CELL), math.floor(v.y / DECK_CELL)))
        # (a cell between two lattice cells, in a gap: filled too)
        grow = set(cells)
        for (i, j) in cells:
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                k = (i + di, j + dj)
                if (k[0] + di, k[1] + dj) in cells:
                    grow.add(k)
        bm = bmesh.new()
        z = top + 0.4
        for (i, j) in grow:
            x0, y0 = i * DECK_CELL, j * DECK_CELL
            q = [bm.verts.new((x0, y0, z)), bm.verts.new((x0, y0 + DECK_CELL, z)),
                 bm.verts.new((x0 + DECK_CELL, y0 + DECK_CELL, z)), bm.verts.new((x0 + DECK_CELL, y0, z))]
            f = bm.faces.new(q)
            if f.normal.z > 0:
                f.normal_flip()                    # (facing down, at the people under it)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
        me = bpy.data.meshes.new("O42Fix_Backing_%s_Deck" % c.name)
        bm.to_mesh(me)
        bm.free()
        if c.material_slots and c.material_slots[0].material:
            me.materials.append(c.material_slots[0].material)
        ob = bpy.data.objects.new("O42Fix_Backing_%s_Deck_NoCol" % c.name, me)
        (c.users_collection[0] if c.users_collection else SC.collection).objects.link(ob)
        n += 1
        print("[o42_edges] %s: a deck over %d m2 at %.1f m" % (c.name, int(len(grow) * DECK_CELL ** 2), z))
    _dg = bpy.context.evaluated_depsgraph_get()
    return n


def backing():
    ceilings()
    # every escaping ray the audit has dumped so far, kept (a ray a panel closed drops out of the next dump; the panel
    # is rebuilt from here each run)
    path = os.path.join(AUDIT, "city_void_rays.json")
    keep = os.path.join(HERE, "o42_void_rays.json")
    rays = json.load(open(keep, encoding="utf-8")) if os.path.exists(keep) else []
    seen = {tuple(round(v, 2) for v in r) for r in rays}
    if os.path.exists(path):
        for r in json.load(open(path, encoding="utf-8")):
            k = tuple(round(v, 2) for v in r)
            if k not in seen:
                seen.add(k)
                rays.append([round(v, 3) for v in r])
    json.dump(rays, open(keep, "w", encoding="utf-8"))
    panels = defaultdict(list)                     # collection -> [(centre, normal, size, material)]
    placed, through, open_sky = 0, 0, 0
    why = Counter()
    for r in rays:
        eye, d = bl(r[0:3]), Vector((r[3], -r[5], r[4])).normalized()
        if cast(eye, d)[0]:
            through += 1                           # (the views, or something the audit doesn't draw: not a gap here)
            continue
        t1 = d.orthogonal().normalized()
        t2 = d.cross(t1).normalized()
        found = None
        for ang in RING[1:]:
            hits = []
            for k in range(8):
                ax = (t1 * math.cos(k * math.pi / 4) + t2 * math.sin(k * math.pi / 4)).normalized()
                q = Quaternion(ax, math.radians(ang)) @ d
                ok, loc, n, i, ob = cast(eye, q)
                if ok:
                    hits.append((loc, n, i, ob))
            if len(hits) >= 6:
                found = (ang, hits)
                break
        if not found:
            open_sky += 1
            continue
        ang, hits = found
        # the rim: the building's skin (not a sign, banner or lamp in front of the gap), at its farthest one depth
        hits = [h for h in hits if any(k in h[3].original.name for k in RIM)]
        if len(hits) < 5:
            why["rim not the building's skin"] += 1
            open_sky += 1
            continue
        ds = sorted((h[0] - eye).length for h in hits)
        dist = ds[len(ds) // 2]
        hits = [h for h in hits if abs((h[0] - eye).length - dist) < max(3.0, dist * 0.3)]
        if len(hits) < 4 or dist < 3.0:
            why["rim at mixed depths"] += 1
            open_sky += 1
            continue
        nrm = Vector((0, 0, 0))
        for h in hits:
            nn = h[1] if h[1].dot(d) < 0 else -h[1]
            nrm += nn
        nrm = nrm.normalized() if nrm.length > 1e-6 else -d
        den = d.dot(nrm)
        if abs(den) < 0.3:
            nrm = -d                               # (a seam seen edge-on: the panel faces the eye)
            den = -1.0
        # the plane just behind the rim, met by the ray
        p0 = eye + d * dist - nrm * 0.3
        tt = (p0 - eye).dot(nrm) / den
        c = eye + d * tt
        size = min(12.0, max(1.2, 2.6 * tt * math.tan(math.radians(ang))))
        owners = Counter(h[3].original for h in hits)
        owner = owners.most_common(1)[0][0]
        mats = Counter(material_of(h[3].original, h[2]) for h in hits if h[3].original == owner)
        m = mats.most_common(1)[0][0]
        coll = owner.users_collection[0] if owner.users_collection else SC.collection
        # (already backed by a panel close by, facing the same way)
        if any((c - pc).length < ps * 0.35 and pn.dot(nrm) > 0.9 for pc, pn, ps, _ in panels[coll.name]):
            continue
        panels[coll.name].append((c, nrm, size, m))
        placed += 1
    for cname, ps in panels.items():
        coll = bpy.data.collections.get(cname) or SC.collection
        bm = bmesh.new()
        mats = []
        for c, n, s, m in ps:
            u = n.orthogonal().normalized()
            v = n.cross(u).normalized()
            vs = [bm.verts.new(c + (u * a + v * b) * (s / 2)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            f = bm.faces.new(vs)
            if f.normal.dot(n) < 0:
                f.normal_flip()
            if m not in mats:
                mats.append(m)
            f.material_index = mats.index(m)
        me = bpy.data.meshes.new("O42Fix_Backing_%s" % cname)
        bm.to_mesh(me)
        bm.free()
        for m in mats:
            me.materials.append(m)
        ob = bpy.data.objects.new("O42Fix_Backing_%s_NoCol" % cname, me)
        coll.objects.link(ob)
    print("[o42_edges] backing: %d of %d escaping rays see something here already, %d panels over the rest's gaps, %d open "
          "to the sky (no clean rim: left) %s" % (through, len(rays), placed, open_sky, dict(why)))


# ------------------------------------------------------------------ rails

CELL = 0.25


def floor_at(x, y, h):
    ok, loc, n, i, ob = cast(Vector((x, y, h + 0.9)), Vector((0, 0, -1)), dist=1.3, skip_nocol=True)
    return loc.z if ok and n.z > 0.7 and abs(loc.z - h) < 0.35 else None


def drop_at(x, y, h):
    ok, loc, n, i, ob = cast(Vector((x, y, h + 0.3)), Vector((0, 0, -1)), dist=80.0, skip_nocol=True)
    return (not ok) or (h - loc.z > 1.0)


def guarded(a, b, h):
    d = Vector((b.x - a.x, b.y - a.y, 0.0)).normalized()
    for z in (0.5, 1.0):
        ok = cast(Vector((a.x, a.y, h + z)), d, dist=0.45, skip_nocol=True)[0]
        if ok:
            return True
    return False


def edge_sides(spots, R):
    """Unguarded floor -> drop cell sides round the spots: {(ix, iy, dx, dy): h}."""
    sides = {}
    for (gx, gy, gz) in spots:
        cx, cy = gx, -gz
        H = None
        for r in range(0, 13):                 # (up to 3 m: an opening's spot may be over the gap itself)
            for dx, dy in ((0, 0), (r, 0), (-r, 0), (0, r), (0, -r), (r, r), (-r, r), (r, -r), (-r, -r)):
                # (the audit's spots stand up to 0.4 m over their floor: its walkable samples' height)
                H = floor_at(cx + dx * CELL, cy + dy * CELL, gy) or floor_at(cx + dx * CELL, cy + dy * CELL, gy - 0.4)
                if H is not None:
                    break
            if H is not None:
                break
        if H is None:
            print("[o42_edges] no floor at (%.1f, %.1f, %.1f)" % (gx, gy, gz))
            continue
        n = int(R / CELL)
        i0, j0 = round(cx / CELL), round(cy / CELL)
        fl = {}
        for i in range(i0 - n, i0 + n + 1):
            for j in range(j0 - n, j0 + n + 1):
                fl[(i, j)] = floor_at(i * CELL, j * CELL, H)
        # a small hole wholly inside the floor (no more than HOLE_MAX m2, not reaching the grid's rim) is filled, not railed
        seen = set()
        for c0, z0 in fl.items():
            if z0 is not None or c0 in seen or not drop_at(c0[0] * CELL, c0[1] * CELL, H):
                continue
            reg, todo, rim = [], [c0], False
            seen.add(c0)
            while todo:
                c = todo.pop()
                reg.append(c)
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    k = (c[0] + dx, c[1] + dy)
                    if k not in fl:
                        rim = True
                    elif fl[k] is None and k not in seen:
                        seen.add(k)
                        todo.append(k)
            if not rim and len(reg) * CELL * CELL <= HOLE_MAX:
                for c in reg:
                    fl[c] = H
                    _fills[c] = H
        for (i, j), z in fl.items():
            if z is None:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                k = (i + dx, j + dy)
                if k not in fl or fl[k] is not None:
                    continue
                if not drop_at(k[0] * CELL, k[1] * CELL, H):
                    continue
                if guarded(Vector((i * CELL, j * CELL)), Vector((k[0] * CELL, k[1] * CELL)), z):
                    continue
                sides[(i, j, dx, dy)] = z
    return sides


HOLE_MAX = 8.0
_fills = {}


def fill_holes():
    if not _fills:
        return
    p = Part("O42Fix_EdgeRailHoleFill")
    rows = defaultdict(list)                       # (one box per run of cells along x)
    for (i, j), h in _fills.items():
        rows[(j, round(h, 2))].append(i)
    for (j, h), xs in rows.items():
        xs.sort()
        a = b = xs[0]
        for x in xs[1:] + [None]:
            if x is not None and x == b + 1:
                b = x
                continue
            p.box(((a + b) * 0.5 * CELL, j * CELL, h - 0.15), ((b - a + 1) * CELL + 0.02, CELL + 0.02, 0.3), "Floor")
            if x is not None:
                a = b = x
    i, j = next(iter(_fills))
    ok, loc, n, ii, owner = cast(Vector((i * CELL + 1.0, j * CELL, 2.0)), Vector((0, 0, -1)), dist=4.0)
    coll = owner.original.users_collection[0] if ok and owner.original.users_collection else SC.collection
    p.finish(coll)
    print("[o42_edges] %d m2 of small floor holes filled" % int(len(_fills) * CELL * CELL))


def runs(sides):
    """Collinear neighbouring sides merged: [(a, b, h, outward)]."""
    out = []
    byline = defaultdict(list)
    for (i, j, dx, dy), h in sides.items():
        if dx:
            byline[("x", i, dx)].append((j, h))
        else:
            byline[("y", j, dy)].append((i, h))
    for (axis, line, sgn), cells in byline.items():
        cells.sort()
        start = prev = cells[0][0]
        hs = [cells[0][1]]
        for c, h in cells[1:] + [(None, None)]:
            if c is not None and c == prev + 1:
                prev = c
                hs.append(h)
                continue
            edge = (line + 0.5 * sgn) * CELL
            lo, hi = (start - 0.5) * CELL, (prev + 0.5) * CELL
            hm = sum(hs) / len(hs)
            if axis == "x":
                out.append((Vector((edge, lo)), Vector((edge, hi)), hm, Vector((sgn, 0))))
            else:
                out.append((Vector((lo, edge)), Vector((hi, edge)), hm, Vector((0, sgn))))
            if c is not None:
                start = prev = c
                hs = [h]
    return out


def clear_props(a, b, h, out):
    """Benches, crates and planters the new rail runs through: moved back onto the floor, clear of it."""
    ab = b - a
    L2 = max(ab.length_squared, 1e-6)
    for o in bpy.data.objects:
        if o.type != "MESH" or o.name.startswith("O42Fix_") or not re.search(r"Bench|Crate|Planter|Seat", o.name):
            continue
        p = o.matrix_world.translation
        if abs(p.z - h) > 0.8:
            continue
        t = max(0.0, min(1.0, (p.xy - a).dot(ab) / L2))
        q = a + ab * t
        ext = max(o.dimensions.x, o.dimensions.y) * 0.5
        back = (p.xy - q).dot(out)                  # (+: past the edge)
        if (p.xy - q).length > ext + 0.1:
            continue
        need = back + ext + 0.15
        if need > 0.8:
            print("[o42_edges] %s stands %.2f m past the edge: left (look at it)" % (o.name, back))
            continue
        m = o.matrix_world.copy()
        m.translation.x -= out.x * need
        m.translation.y -= out.y * need
        o.matrix_world = m
        print("[o42_edges] %s moved %.2f m back off the edge" % (o.name, need))


STAIRS = json.load(open(os.path.join(HERE, "..", "..", "assets", "models", "zones", "outpost42", "city", "stairs.json"),
                        encoding="utf-8"))["stairs"]


def beside_stair(a, b, h):
    """A rail run alongside a flight, inside its walking width (an open side of its well): the run moved out to clear
    it -- (a, b) or None if it doesn't run alongside one."""
    for st in STAIRS:
        foot, top = bl(st["foot"]), bl(st["top"])
        nd = top - foot
        nd.z = 0.0
        R = nd.length
        if R < 0.1:
            continue
        nd.normalize()
        pp = Vector((-nd.y, nd.x, 0.0))
        a3, b3 = Vector((a[0], a[1], 0.0)), Vector((b[0], b[1], 0.0))
        run = b3 - a3
        if run.length < 0.1 or abs(run.normalized().dot(nd)) < 0.8:
            continue
        f2 = Vector((foot.x, foot.y, 0.0))
        m = (a3 + b3) / 2
        x, y = (m - f2).dot(nd), (m - f2).dot(pp)
        surf = foot.z + (top.z - foot.z) * min(max(x / R, 0.0), 1.0)
        clear = st["width"] / 2 + 0.25
        if -0.5 < x < R + 0.5 and abs(y) < clear and abs(h - surf) < 2.5:
            shift = pp * (math.copysign(clear, y if y != 0 else 1.0) - y)
            return (Vector((a[0] + shift.x, a[1] + shift.y)) if len(a) == 2 else a + shift,
                    Vector((b[0] + shift.x, b[1] + shift.y)) if len(b) == 2 else b + shift)
    return None


def crosses_stair(a, b, h):
    """True if a rail from a to b at height h would cut across a flight's walking space or its landing (a flight
    arrives over the very edge a rail would close: outpost42_stairs.py's side landings, the catwalk tops)."""
    for st in STAIRS:
        foot, top = bl(st["foot"]), bl(st["top"])
        nd = top - foot
        nd.z = 0.0
        R = nd.length
        if R < 0.1:
            continue
        nd.normalize()
        pp = Vector((-nd.y, nd.x, 0.0))
        f2 = Vector((foot.x, foot.y, 0.0))
        run = Vector((b[0] - a[0], b[1] - a[1], 0.0))
        if run.length > 0.1 and abs(run.normalized().dot(nd)) >= 0.8:
            continue                               # (alongside a flight: beside_stair moves it out instead)
        for k in range(11):
            q = a + (b - a) * (k / 10.0)
            q = Vector((q[0], q[1], 0.0))
            x = (q - f2).dot(nd)
            y = abs((q - f2).dot(pp))
            if x < -0.5 or x > R + 1.5:
                continue
            surf = foot.z + (top.z - foot.z) * min(max(x / R, 0.0), 1.0)
            half = st["width"] / 2 + (1.6 if x > R - 2.0 else 0.3)
            if y < half and abs(h - surf) < 1.2:
                return True
    return False


def rails():
    clear("O42Fix_EdgeRail")
    spots = list(OPENINGS) + [tuple(v) for v in json.load(open(os.path.join(HERE, "o42_edge_spots.json"), encoding="utf-8"))["spots"]]
    sides = edge_sides(spots, 3.0)
    fill_holes()
    rs = runs(sides)
    total = 0.0
    for k, (a, b, h, out) in enumerate(rs):
        L = (b - a).length
        if L < 0.45:
            continue                               # (a notch, not an edge)
        if crosses_stair(a, b, h):
            continue                               # (where a flight arrives: its own rails and landing guard it)
        moved = beside_stair(a, b, h)
        if moved:
            a, b = moved                           # (an open side of a flight's well: the rail just clear of the flight)
        a2, b2 = a - out * 0.05, b - out * 0.05    # (just on the floor)
        mid = (a2 + b2) / 2
        ok, loc, n, i, ob = cast(Vector((mid.x - out.x * 0.3, mid.y - out.y * 0.3, h + 0.5)), Vector((0, 0, -1)), dist=1.0)
        owner = ob.original if ok else None
        coll = owner.users_collection[0] if owner and owner.users_collection else SC.collection
        hazard = "Docks" in coll.name or "Ring" in coll.name
        m = "Hazard" if hazard else "Bronze"
        p = Part("O42Fix_EdgeRailing_%d" % k)
        p.beam((a2.x, a2.y, h + 1.0), (b2.x, b2.y, h + 1.0), 0.06, m)
        p.beam((a2.x, a2.y, h + 0.5), (b2.x, b2.y, h + 0.5), 0.04, m)
        steps = max(1, int(math.ceil(L / 1.5)))
        for s in range(steps + 1):
            c = a2 + (b2 - a2) * (s / steps)
            p.box((c.x, c.y, h + 0.5), (0.08, 0.08, 1.0), m)
        # a glass infill between the posts (nothing small slips through)
        ic = (a2 + b2) / 2
        iext = (abs(b2.x - a2.x), 0.03, 0.85) if abs(out.y) > 0 else (0.03, abs(b2.y - a2.y), 0.85)
        p.box((ic.x, ic.y, h + 0.525), iext, "Glass")
        # the trim: a skirt down the edge's face, closing its raw end
        sk = (a + b) / 2 + out * 0.02
        ext = (abs(b.x - a.x) + 0.04, 0.04, 0.8) if abs(out.y) > 0 else (0.04, abs(b.y - a.y) + 0.04, 0.8)
        p.box((sk.x, sk.y, h - 0.35), ext, "Floor")
        p.finish(coll)
        clear_props(a2, b2, h, out)
        total += L
    print("[o42_edges] rails: %d unguarded edge runs (%.0f m) round %d spots" % (len([r for r in rs if (r[1] - r[0]).length >= 0.45]), total, len(spots)))


# ------------------------------------------------------------------ palms and trees

def palms():
    # the ribs are on the ring's inner (window) wall: the palms go out, away from it. (A blend the first version of
    # this pass moved them in on is moved back past where they were.)
    if SC.get("o42_edges_palms_out"):
        return
    k_in = 2.0 if SC.get("o42_edges_palms") else 1.0
    for k, depth in PALMS.items():
        objs = [bpy.data.objects.get("Ring_Palm_%s_NoCol" % k), bpy.data.objects.get("Ring_Planter_%s_NoCol" % k)]
        objs = [o for o in objs if o]
        if not objs:
            continue
        p = objs[0].matrix_world.translation
        out = Vector((p.x, p.y, 0)).normalized() * (depth + 0.35)
        for o in objs:
            m = o.matrix_world.copy()
            m.translation += out * k_in
            o.matrix_world = m
        print("[o42_edges] Ring_Palm_%s and its planter %.2f m out from the window wall" % (k, out.length))
    SC["o42_edges_palms_out"] = True


def trees():
    n = 0
    for t in [o for o in bpy.data.objects if re.match(r"Commerce_.*_Tree_\d+_NoCol$", o.name)]:
        pl = bpy.data.objects.get(t.name.replace("_Tree_", "_Planter_"))
        if not pl:
            continue
        p = t.matrix_world.translation
        org = Vector((p.x, p.y, p.z + 0.3))
        soil = None
        for _ in range(4):
            ok, loc, nn, i, ob = cast(org, Vector((0, 0, -1)), dist=2.0)
            if not ok:
                break
            if ob.original == pl:
                soil = loc.z
                break
            org = loc - Vector((0, 0, 0.002))
        if soil is None or p.z - soil < 0.1:
            continue
        m = t.matrix_world.copy()
        m.translation.z = soil - 0.02
        t.matrix_world = m
        n += 1
    print("[o42_edges] %d Commerce trees set into their planters' soil" % n)


def main():
    global _dg
    # (the fog boxes' faces lie on the floors: out of the rays' way while this runs; never saved hidden)
    hidden = [o for o in bpy.data.objects if o.name.startswith(SKIP) and not o.hide_viewport]
    for o in hidden:
        o.hide_viewport = True
    clear("O42Fix_Backing_")
    palms()
    _dg = bpy.context.evaluated_depsgraph_get()
    trees()
    # (the rails follow what you walk on: the no-collision dressing -- benches standing on the floor, face on face --
    # is out of the rays' way too while they're traced)
    nocol = [o for o in bpy.data.objects if "NoCol" in o.name and not o.hide_viewport]
    for o in nocol:
        o.hide_viewport = True
    _dg = bpy.context.evaluated_depsgraph_get()
    rails()
    for o in nocol:
        o.hide_viewport = False
    _dg = bpy.context.evaluated_depsgraph_get()
    backing()
    for o in hidden:
        o.hide_viewport = False
    bpy.ops.wm.save_mainfile()


main()
