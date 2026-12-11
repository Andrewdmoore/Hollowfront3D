"""Ashfall Station, world-integrity fixes, second round (tools/verify_world_integrity.gd ashfall). Safe to re-run
(scene["integrity_fix2"]).
  - Two junk piles were wedged between the North walkway stair and the perimeter wall (0.6-0.8 m into each), with no
    clear spot near them (the barricade on one side, the stair's landing on the other): removed.

    blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_integrity_fix2.py
    then: outpost_export.py; Godot --import, tools/bake_navmesh.gd
"""
import bpy

SC = bpy.context.scene
REMOVE = ["Station_Junk_06_rust_NoCol", "Station_Junk_06_ash_grey_dark_NoCol"]


def main():
    if SC.get("integrity_fix2"):
        print("[station_integrity_fix2] already done")
        return
    for n in REMOVE:
        o = bpy.data.objects.get(n)
        if o is None:
            raise SystemExit("missing " + n)
        bpy.data.objects.remove(o, do_unlink=True)
        print("[station_integrity_fix2] removed %s" % n)
    SC["integrity_fix2"] = True
    bpy.ops.wm.save_mainfile()
    print("[station_integrity_fix2] saved")


main()
