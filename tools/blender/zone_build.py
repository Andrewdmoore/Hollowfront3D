## Rebuilds the Ashen Reaches zone in assets/models/zones/ashen_reaches.blend in the order in tools/blender/README.md,
## saves the .blend only if every step ran, then exports ashen_reaches.glb (zone_export.py):
##   blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_build.py
## Steps: zone_terrain.py (the ring of terrain chunks, canyons, POI floors) -> cave_underdeep.py (cuts the cave mouth into
## the chunks, builds the tunnel and cavern) -> zone_pois.py (roads, beacons, ridges, the points of interest on the new
## ground, markers, boundary) -> zone_buildings.py (the four enterable buildings, the paths to them, the secret canyon
## cave, the hidden echo logs / caches / verses, the easter eggs, the Discovery_ empties) -> zone_field_hubs.py (the
## Worker Camp's people and Waystation Four: the two field quest hubs).
import bpy, os, sys, traceback

HERE = os.path.dirname(os.path.abspath(__file__))
STEPS = ["zone_terrain.py", "cave_underdeep.py", "zone_pois.py", "zone_buildings.py", "zone_field_hubs.py"]


def main():
    for step in STEPS:
        path = os.path.join(HERE, step)
        print("[zone_build] ---- %s" % step)
        try:
            exec(compile(open(path, encoding="utf-8").read(), path, "exec"), {"__name__": "__main__", "__file__": path})
        except Exception:
            traceback.print_exc()
            print("[zone_build] FAILED in %s: the .blend is not saved" % step)
            sys.exit(1)
    bpy.ops.wm.save_mainfile()
    print("[zone_build] saved %s" % bpy.data.filepath)
    path = os.path.join(HERE, "zone_export.py")
    exec(compile(open(path, encoding="utf-8").read(), path, "exec"), {"__name__": "__main__", "__file__": path})


main()
