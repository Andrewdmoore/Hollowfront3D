## Exports ashen_reaches_terrain.glb from the outpost .blend: the local terrain (Ground: Terrain_Ground, +-200 m), the
## rock outcrops (Desert_Outcrops) and the wastes props round the station (Ashen_Wastes: campfire, road beacons,
## drone wrecks, the sensor tower, the foundry), with their lights and custom properties. Saves the .blend first.
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/terrain_export.py
## Run it (and outpost_export.py) after re-running terrain_desert.py; then re-import in Godot.
import bpy, json, struct

OUT = r"C:\Dev\hollowfront3d\assets\models\ashen_reaches_terrain.glb"
sel = set()
for name in ("Ground", "Desert_Outcrops", "Ashen_Wastes"):
    sel |= set(bpy.data.collections[name].all_objects)
bpy.ops.wm.save_mainfile()
vl = bpy.context.view_layer
for o in vl.objects:
    o.select_set(False)
for o in sel:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_cameras=False,
                          export_lights=True, export_extras=True, export_yup=True)
for o in sel:
    o.select_set(False)
f = open(OUT, 'rb'); f.read(12); ln, = struct.unpack('<I', f.read(4)); f.read(4); j = json.loads(f.read(ln))
print("terrain_export: %d nodes, %d lights" % (len(j['nodes']), len(j.get('extensions', {}).get('KHR_lights_punctual', {}).get('lights', []))))
