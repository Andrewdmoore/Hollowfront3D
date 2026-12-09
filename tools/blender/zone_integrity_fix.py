"""Ashen Reaches, world-integrity fixes (tools/verify_world_integrity.gd ashfall / reaches). Safe to re-run
(scene["integrity_fix"]). Props set onto their hard floors (heights measured in Godot / by the audit): the Worker Camp's
crate stack hung 1.4 m over the ground; the Supply Camp crate, the Sensor Array hut, the clinic's warning light and
decon showers, the Pump Station smokestack, the Foundry crucible and a road beacon were 0.25-0.71 m into their pads,
floors and roofs.

    blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_integrity_fix.py
    then: zone_export.py; Godot --import, tools/bake_navmesh.gd, tools/build_outpost_test.gd
"""
import bpy

SC = bpy.context.scene
MOVES = {
    "WorkerCamp_Crates": -1.42,
    "SupplyCamp_Crate_04": 0.71,
    "SensorArray_ControlHut": 0.32, "SensorArray_ControlHut_Door": 0.32,
    "QuarantineClinic_WarningLight": 0.30, "QuarantineClinic_Decon_Showers": 0.45,
    "PumpStation_Smokestack": 0.25,
    "Foundry_Crucible": 0.35,
    "Zone_RoadBeacon_19": 0.33,
}


def main():
    if SC.get("integrity_fix"):
        print("[zone_integrity_fix] already done")
        return
    for n, dz in MOVES.items():
        o = bpy.data.objects.get(n)
        if o is None:
            raise SystemExit("missing " + n)
        p = o.parent
        while p is not None and p.name not in MOVES:
            p = p.parent
        if p is not None:                       # (moves with its parent)
            print("[zone_integrity_fix] %s rides on %s" % (n, p.name))
            continue
        m = o.matrix_world.copy()
        m.translation.z += dz
        o.matrix_world = m
        print("[zone_integrity_fix] %s %+.2f m" % (n, dz))
    SC["integrity_fix"] = True
    bpy.ops.wm.save_mainfile()
    print("[zone_integrity_fix] saved")


main()
