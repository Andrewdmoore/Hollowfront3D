"""Outpost-42: the pack pieces' atlas UVs back (run on the frozen outpost42.blend; safe to re-run).

o42_lib.pack() used to bake each POLYGON Sci-Fi Worlds face to ONE colour sampled from the atlas and drop the UVs,
so in game every ship, crane and tower was a flat pale swatch with none of the atlas's panels, stripes or decals.
This re-imports each piece's FBX (the same merge, in the same order, as pack()), checks the loop count matches, and
writes its UVs back as "UVMap" -- the game's O42_Pack shader samples the pack atlas (a district's colour variant)
with them. pack() keeps the UVs from now on.

    blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_uv_restore.py [-- --dry]
"""
import bpy, bmesh, os, sys
import numpy as np

SFW = r"C:\Dev\hollowfront3d\assets\packs\synty\scifi-worlds\extracted\Assets\PolygonSciFiWorlds"
DRY = "--dry" in sys.argv


def source_uvs(name):
    """Per-loop UVs of pack model `name`, merged as pack() merges it (None if it has no UVs)."""
    path = os.path.join(SFW, "Models", "SM_" + name + ".fbx")
    if not os.path.exists(path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path, use_custom_normals=False)
    objs = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    for o in objs:
        if o.type != "MESH":
            continue
        tmp = bmesh.new()
        tmp.from_mesh(o.data)
        me_tmp = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me_tmp)
        tmp.free()
        bm.from_mesh(me_tmp)
        bpy.data.meshes.remove(me_tmp)
    for o in objs:
        me = o.data if o.type == "MESH" else None
        bpy.data.objects.remove(o, do_unlink=True)
        if me and me.users == 0:
            bpy.data.meshes.remove(me)
    uv = bm.loops.layers.uv.active
    out = None
    if uv is not None:
        out = [(l[uv].uv.x, l[uv].uv.y) for f in bm.faces for l in f.loops]
    bm.free()
    return out


def main():
    cache = {}
    done = skipped = mismatched = 0
    for me in list(bpy.data.meshes):
        src = me.get("sfw_source")
        if not src or me.library is not None:
            continue
        if me.uv_layers.get("UVMap") is not None:
            skipped += 1
            continue
        if src not in cache:
            cache[src] = source_uvs(src)
        uvs = cache[src]
        if uvs is None or len(uvs) != len(me.loops):
            mismatched += 1
            print("[o42_uv] %s (%s): %s" % (me.name, src, "no UVs" if uvs is None else "loops %d != %d" % (len(uvs), len(me.loops))))
            continue
        for layer in list(me.uv_layers):
            me.uv_layers.remove(layer)
        layer = me.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", np.array(uvs, dtype=np.float32).ravel())
        done += 1
    print("[o42_uv] UVs restored on %d pack meshes (%d had them, %d couldn't be matched)" % (done, skipped, mismatched))
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_uv] saved")


main()
