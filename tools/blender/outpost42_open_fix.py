## Outpost-42 opened up, fixed (after tools/blender/outpost42_open.py; once, scene["o42_open_fix"]):
##   - the QOL pass's shutter and CLOSED neon in front of every carved shop, gone (the spoke stalls cleared theirs)
##   - the building's old shop-window glass across a carved shop's front, cut away (it closed the new doorway)
##   - the fronts whose street can't be walked to (or a plinth across the door) closed again: a shutter over the new
##     room, "UNDER RENOVATION", their keeper gone
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_fix.py
import bpy, bmesh, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_q = open(os.path.join(HERE, "outpost42_open.py"), encoding="utf-8").read()
exec(_q[:_q.index("\nmain()")])                  # (the open pass's and the QOL pass's helpers)

RECLOSE = ["Door_CivicQuarter_10", "Door_ResidentialRing_11", "Door_ResidentialRing_15"]


def door_frame(d):
    out = d.matrix_world.to_3x3() @ Vector((0, 1, 0))
    out.z = 0.0
    out.normalize()
    o, a = frame(out)
    return flat(d.matrix_world.translation), o, a, float(d.get("width", 6.0))


def cut_glass(district, c, o, a, w):
    """Faces of the district's glass meshes across this front (below the first floor) deleted."""
    n = 0
    for ob in list(coll(district, "Arch").objects) + list(coll(district, "Dress").objects):
        if ob.type != "MESH" or "Glass" not in ob.name or ob.name.startswith("O42Open_"):
            continue
        mw = ob.matrix_world
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        drop = []
        for f in bm.faces:
            p = mw @ f.calc_center_median()
            q = flat(p) - c
            if abs(q.dot(a)) < w / 2 + 0.2 and -2.0 < q.dot(o) < 1.2 and p.z < GF - 0.1:
                drop.append(f)
        if drop:
            bmesh.ops.delete(bm, geom=drop, context="FACES")
            bm.to_mesh(ob.data)
            n += len(drop)
        bm.free()
    return n


def main():
    if SC.get("o42_open_fix"):
        print("[o42_open_fix] already applied")
        return
    opened = [o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith("Door_") and str(o.get("vendor", "")).startswith("NPC_Shopkeeper_O")]
    cleared = glass = 0
    for d in opened:
        district = district_of(d)
        c, o, a, w = door_frame(d)
        if d.get("front") != "spoke":
            cleared += clear_front(district, c, o, a, w)
            glass += cut_glass(district, c, o, a, w)
    print("[o42_open_fix] %d shops: %d shutter / sign meshes cleared, %d glass faces cut" % (len(opened), cleared, glass))
    parts = {}
    for n in RECLOSE:
        d = bpy.data.objects.get(n)
        if d is None:
            continue
        district = district_of(d)
        c, o, a, w = door_frame(d)
        keeper = str(d.get("vendor", ""))
        if keeper in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[keeper], do_unlink=True)
        if district not in parts:
            parts[district] = Part("O42Open_%s_Reclosed" % DCOLL[district])
        shutter(parts[district], c + o * 0.33, o, a, w, 0.02, 3.95)
        d["role"] = "closed"
        d["label"] = "RENOVATION"
        d["locked_text"] = "Plastic sheeting behind the shutter, a half-built counter, and a Kessler permit taped to the door: UNDER RENOVATION."
        for k in ("vendor", "shop"):
            if k in d:
                del d[k]
        print("[o42_open_fix] closed again: %s" % n)
    for district, p in parts.items():
        p.finish(coll(district, "Arch"))
    SC["o42_open_fix"] = True
    bpy.ops.wm.save_mainfile()
    print("[o42_open_fix] saved")


main()
