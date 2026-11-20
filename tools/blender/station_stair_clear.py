"""Ashfall Station: the East gate's sandbags (Gate_East_Sandbags_A, laid across the foot of Walkway_Stair_East 0.3 m
in front of its first step -- the stair couldn't be walked onto) turned along the stair's west side instead, still
sandbagging the gate's corner. Safe to re-run (scene["stair_clear"]).

    blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_stair_clear.py
    then: outpost_export.py, force reimport hollowfront_outpost.glb, tools/bake_navmesh.gd, tools/verify_stairs.gd
"""
import bpy, math
from mathutils import Matrix, Vector

SC = bpy.context.scene
NAMES = ["Gate_East_Sandbags_A_1_NoCol", "Gate_East_Sandbags_A_2_NoCol", "Gate_East_Sandbags_A_InvisibleCol"]
PIVOT = Vector((27.4, -10.55, 0.0))           # the sandbags' middle
TO = Vector((26.25, -12.0, 0.0))              # beside the stair's west rail (x 27.1), clear of its foot (y -11.2)


def main():
    if SC.get("stair_clear"):
        print("[stair_clear] already done")
        return
    M = Matrix.Translation(TO) @ Matrix.Rotation(math.radians(90.0), 4, "Z") @ Matrix.Translation(-PIVOT)
    for n in NAMES:
        o = bpy.data.objects.get(n)
        if o is None:
            raise SystemExit("missing " + n)
        o.matrix_world = M @ o.matrix_world
        print("[stair_clear] %s -> %s" % (n, tuple(round(c, 2) for c in o.matrix_world.translation)))
    SC["stair_clear"] = True
    bpy.ops.wm.save_mainfile()
    print("[stair_clear] saved")


main()
