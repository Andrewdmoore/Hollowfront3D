## Outpost-42 opened up: the few goods the integrity audit finds in a wall or sunk in the floor (a stall shelf's ends
## run into the spoke's curve; a step under one shop's crate) -- taken off. Reads the audit's last city run:
## assets/renders/outpost42/audit/city_spots.json (tools/verify_world_integrity.gd -- city). Run after
## outpost42_open_goods.py; re-runnable (does nothing once the audit's clean of goods).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_goods_tidy.py
import bpy, bmesh, json, os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
AUDIT = os.path.join(HERE, "..", "..", "assets", "renders", "outpost42", "audit", "city_spots.json")


def islands(bm):
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, part = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            part.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        out.append(part)
    return out


def main():
    spots = json.load(open(AUDIT, encoding="utf-8"))
    bad = {}
    for s in spots:
        w = str(s.get("what", ""))
        if s.get("fail") and not s.get("allowed") and "_Goods_NoCol#" in w:
            ob = w.split("#")[0]
            g = s["at"]
            bad.setdefault(ob, []).append(Vector((g[0], -g[2], g[1])))      # (Godot y-up -> Blender z-up)
    n = 0
    for name, pts in bad.items():
        ob = bpy.data.objects.get(name)
        if ob is None:
            continue
        mw = ob.matrix_world
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.faces.ensure_lookup_table()
        drop = []
        for part in islands(bm):
            vs = {v for f in part for v in f.verts}
            c = sum((mw @ v.co for v in vs), Vector()) / len(vs)
            if any((c - p).length < 0.35 for p in pts):
                drop.extend(part)
                n += 1
        bmesh.ops.delete(bm, geom=list(set(drop)), context="FACES")
        bm.to_mesh(ob.data)
        bm.free()
    if n:
        bpy.ops.wm.save_mainfile()
    print("[o42_goods_tidy] %d goods taken off (%d meshes)%s" % (n, len(bad), "; saved" if n else ""))


main()
