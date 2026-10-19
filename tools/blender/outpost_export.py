## Exports hollowfront_outpost.glb from the outpost .blend: the Hollowfront_Outpost collection (all but its Ground: that
## is ashen_reaches_terrain.glb) and the NPC_Spawns, with cameras, lights and custom properties (extras). Saves the
## .blend first. blender -b assets/models/hollowfront_outpost.blend --python tools/blender/outpost_export.py
## Then re-import in Godot (scenes/test/outpost_import.gd) and rebuild the test scene (tools/build_outpost_test.gd).
import bpy, json, struct

OUT = r"C:\Dev\hollowfront3d\assets\models\hollowfront_outpost.glb"


def objs(c):
    s = set(c.objects)
    for ch in c.children:
        if ch.name != "Ground":
            s |= objs(ch)
    return s


sel = objs(bpy.data.collections["Hollowfront_Outpost"]) | set(bpy.data.collections["NPC_Spawns"].objects)
bpy.ops.wm.save_mainfile()
vl = bpy.context.view_layer
for o in vl.objects:
    o.select_set(False)
for o in sel:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_cameras=True,
                          export_lights=True, export_extras=True, export_yup=True)
for o in sel:
    o.select_set(False)
f = open(OUT, 'rb'); f.read(12); ln, = struct.unpack('<I', f.read(4)); f.read(4); j = json.loads(f.read(ln))
print("outpost_export: %d nodes, %d lights, terrain in glb: %s" % (len(j['nodes']),
      len(j.get('extensions', {}).get('KHR_lights_punctual', {}).get('lights', [])), any(n['name'] == "Terrain_Ground" for n in j['nodes'])))
