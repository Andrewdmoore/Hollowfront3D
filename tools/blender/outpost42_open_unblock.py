## Outpost-42 opened up: the Datachips stall on the south boulevard (Door_Boulevards_32, outpost42_open.py's Stall40)
## stood on the Underdecks public stair's top landing -- taken out again, the bay shuttered (once, scene["o42_open_unblock"]).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_unblock.py
import bpy, os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_q = open(os.path.join(HERE, "outpost42_open.py"), encoding="utf-8").read()
exec(_q[:_q.index("\nmain()")])

DOOR, STALL, KEEPER = "Door_Boulevards_32", "Stall40", "NPC_Shopkeeper_O40"


def unblock():
    if SC.get("o42_open_unblock"):
        print("[o42_open_unblock] already applied")
        return
    for nm in ("O42Open_%s_Shell" % STALL, "O42Open_%s_Lit_NoCol" % STALL, KEEPER):
        if nm in bpy.data.objects:
            bpy.data.objects.remove(bpy.data.objects[nm], do_unlink=True)
    d = bpy.data.objects[DOOR]
    district = district_of(d)
    out = d.matrix_world.to_3x3() @ Vector((0, 1, 0))
    out.z = 0.0
    out.normalize()
    o, a = frame(out)
    c = flat(d.matrix_world.translation) + o * 0.62
    p = Part("O42Open_%s_Reclosed_NoCol" % DCOLL[district])
    shutter(p, c, o, a, 11.6, 0.02, 4.3)
    neon_quad(p, c + o * 0.04, o, 1.5, "closed", 2.3)
    p.finish(coll(district, "Arch"), nocol=True)
    d["role"] = "closed"
    d["label"] = "BACK SOON"
    d["display"] = "Shop"
    d["locked_text"] = "A handwritten card on the shutter: BACK SOON -- moving the stock off the stairwell, Kessler's orders."
    for k in ("vendor", "shop"):
        if k in d:
            del d[k]
    SC["o42_open_unblock"] = True
    bpy.ops.wm.save_mainfile()
    print("[o42_open_unblock] %s shut again, saved" % DOOR)


unblock()
