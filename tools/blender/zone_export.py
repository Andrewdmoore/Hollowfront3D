## Exports the Ashen Reaches zone (assets/models/zones/ashen_reaches.blend) to assets/models/zones/ashen_reaches.glb:
## every local object of the Zone_* and POI_* collections (terrain chunks and floors, pads, roads, beacons, ridges, the
## points of interest, the Underdeep cave, markers, lights), flat (no hierarchy), custom properties as glTF extras (atlas
## tones, emission tiers: scenes/test/outpost_import.gd reads them), lights on, cameras off. The outpost's own Terrain_Ground
## is linked from hollowfront_outpost.blend and exported with it, not here. Build order: tools/blender/README.md.
##   blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_export.py [-- <out.glb>]
import bpy, os, sys

REPO = r"C:\Dev\hollowfront3d"
OUT = os.path.join(REPO, "assets", "models", "zones", "ashen_reaches.glb")


def zone_objects():
    seen, out = set(), []
    def walk(coll):
        for o in coll.objects:
            if o.name not in seen and o.library is None and o.type in {"MESH", "EMPTY", "LIGHT"}:
                seen.add(o.name)
                out.append(o)
        for c in coll.children:
            walk(c)
    for c in bpy.data.collections:
        if c.library is None and c.name.startswith(("Zone_", "POI_")):
            walk(c)
    return out


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else OUT
    objs = zone_objects()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_extras=True, export_lights=True, export_cameras=False, export_animations=False)
    print("[zone_export] %d objects -> %s" % (len(objs), out))


main()
