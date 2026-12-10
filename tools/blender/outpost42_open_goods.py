## Outpost-42 opened up: the goods on the opened shops' shelves and crates (their own materials) split off each
## O42Open_*_Shell into O42Open_*_Goods_NoCol -- drawn, never collided with. Jolt builds a chunk's collision shapes as
## it streams in, so every collision triangle costs frame time there (once, scene["o42_open_goods"]).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_goods.py
import bpy, bmesh

GOODS = {"Cloth_Red", "Cloth_Blue", "Gold", "Bronze", "MedGreen", "White"}


def goods_faces(ob):
    names = [(s.material.name.split(".")[0] if s.material else "") for s in ob.material_slots]
    idx = {i for i, n in enumerate(names) if n.replace("O42_", "") in GOODS}
    return idx


def main():
    sc = bpy.context.scene
    if sc.get("o42_open_goods"):
        print("[o42_open_goods] already applied")
        return
    moved = tris = 0
    for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("O42Open_") and o.name.endswith("_Shell")]:
        idx = goods_faces(ob)
        if not idx:
            continue
        dup = ob.copy()
        dup.data = ob.data.copy()
        dup.name = ob.name[:-len("_Shell")] + "_Goods_NoCol"
        for c in ob.users_collection:
            c.objects.link(dup)
        for target, keep_goods in ((ob, False), (dup, True)):
            bm = bmesh.new()
            bm.from_mesh(target.data)
            drop = [f for f in bm.faces if (f.material_index in idx) != keep_goods]
            if keep_goods:
                tris += sum(len(f.verts) - 2 for f in bm.faces if f.material_index in idx)
            bmesh.ops.delete(bm, geom=drop, context="FACES")
            bm.to_mesh(target.data)
            bm.free()
        moved += 1
    sc["o42_open_goods"] = True
    bpy.ops.wm.save_mainfile()
    print("[o42_open_goods] %d shops' goods split off (%d triangles out of collision); saved" % (moved, tris))


main()
