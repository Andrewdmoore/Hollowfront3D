"""Ashen Reaches, world-integrity fixes, second round (tools/verify_world_integrity.gd reaches). Safe to re-run
(scene["integrity_fix2"]).
  - Foundry furnace 1 stood over one of the annex's pillars (the pillar ran up through it): moved 1.85 m clear, its
    mouth and Kessler plate with it.
  - The clinic's IV stands stood 0.45 m inside the corners of their beds: moved out beside them.
  - The relay mast is an open lattice: its antenna stood on nothing at the top -- a cap plate under it.

    blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_integrity_fix2.py
    then: zone_export.py; Godot --import, tools/bake_navmesh.gd
"""
import bpy, bmesh
from mathutils import Vector

SC = bpy.context.scene
MOVES = {
    ("Foundry_Furnace_1", "Foundry_Furnace_1_Mouth_NoCol", "Kessler_Foundry_Furnace_1_Chevron_NoCol",
     "Kessler_Foundry_Furnace_1_Plate_NoCol"): Vector((0.0, -1.85, 0.0)),
    ("QuarantineClinic_IVStands",): Vector((-0.2, -0.6, 0.0)),
}


def main():
    if SC.get("integrity_fix2"):
        print("[zone_integrity_fix2] already done")
        return
    for names, d in MOVES.items():
        for n in names:
            o = bpy.data.objects.get(n)
            if o is None:
                raise SystemExit("missing " + n)
            o.matrix_world.translation += d
            print("[zone_integrity_fix2] %s moved %s" % (n, tuple(d)))
    mast = bpy.data.objects["RelayStation_Mast"]
    ant = bpy.data.objects["RelayStation_Mast_Antenna_NoCol"]
    lo = [min((ant.matrix_world @ Vector(c))[i] for c in ant.bound_box) for i in range(3)]
    hi = [max((ant.matrix_world @ Vector(c))[i] for c in ant.bound_box) for i in range(3)]
    top = max((mast.matrix_world @ Vector(c)).z for c in mast.bound_box)
    cx, cy = (lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2
    me = bpy.data.meshes.new("RelayStation_Mast_TopPlate")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((cx + v.co.x * 0.9, cy + v.co.y * 0.9, top - 0.06 + v.co.z * 0.12))
    bm.to_mesh(me)
    bm.free()
    for m in mast.data.materials:
        me.materials.append(m)
    plate = bpy.data.objects.new("RelayStation_Mast_TopPlate", me)
    mast.users_collection[0].objects.link(plate)
    print("[zone_integrity_fix2] a cap plate on the mast top at %.2f m" % top)
    SC["integrity_fix2"] = True
    bpy.ops.wm.save_mainfile()
    print("[zone_integrity_fix2] saved")


main()
