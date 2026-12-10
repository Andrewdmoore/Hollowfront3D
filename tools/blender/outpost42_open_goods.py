## Outpost-42 opened up: the goods on the opened shops' shelves and crates (their own materials) split off each
## O42Open_*_Shell into O42Open_*_Goods_NoCol -- drawn, never collided with. Jolt builds a chunk's collision shapes as
## it streams in, so every collision triangle costs frame time there. Re-runnable: a shell already split has no goods
## left to move (run it again after a pass opens more shops).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open_goods.py
import bpy, bmesh

GOODS = {"Cloth_Red", "Cloth_Blue", "Gold", "Bronze", "MedGreen", "White"}


def goods_faces(ob):
    names = [(s.material.name.split(".")[0] if s.material else "") for s in ob.material_slots]
    idx = {i for i, n in enumerate(names) if n.replace("O42_", "") in GOODS}
    return idx


def main():
    sc = bpy.context.scene
    empty = [o for o in bpy.data.objects if o.type == "MESH" and "_Goods_NoCol" in o.name and len(o.data.polygons) == 0]
    for ob in empty:
        bpy.data.objects.remove(ob, do_unlink=True)          # (an empty split an earlier run left)
    moved = tris = 0
    for ob in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("O42Open_") and o.name.endswith("_Shell")]:
        idx = goods_faces(ob)
        if not idx or not any(p.material_index in idx for p in ob.data.polygons):
            continue                          # (no goods, or already split: the slots stay, the faces are gone)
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
    if moved or empty:
        bpy.ops.wm.save_mainfile()
    print("[o42_open_goods] %d shops' goods split off (%d triangles out of collision), %d empty leftovers removed" % (moved, tris, len(empty)))


main()
