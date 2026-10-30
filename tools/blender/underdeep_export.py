## Exports The Underdeep (assets/models/zones/underdeep.blend, the hand-edited dungeon: tools/blender/underdeep_build.py
## made it once) to assets/models/zones/underdeep.glb: every local object of the Underdeep_* collections (the rock shell
## per section, props, decor, lights, markers, the render cameras), flat, custom properties as glTF extras (atlas tones,
## marker data). Godot imports it with scenes/test/outpost_import.gd; scenes/dungeons/underdeep.tscn instances it.
##   blender -b assets/models/zones/underdeep.blend --python tools/blender/underdeep_export.py [-- <out.glb>]
import bpy, os, sys

REPO = r"C:\Dev\hollowfront3d"
OUT = os.path.join(REPO, "assets", "models", "zones", "underdeep.glb")


def objects():
    seen, out = set(), []
    for c in bpy.data.collections:
        if c.library is None and c.name.startswith("Underdeep_"):
            for o in c.all_objects:
                if o.name not in seen and o.type in {"MESH", "EMPTY", "LIGHT", "CAMERA"}:
                    seen.add(o.name)
                    out.append(o)
    return out


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else OUT
    objs = objects()
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_extras=True, export_lights=True, export_cameras=True, export_animations=False)
    print("[underdeep_export] %d objects -> %s" % (len(objs), out))


main()
