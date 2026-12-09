"""Outpost-42's map image (the minimap, the M map and the directory kiosks): a top-down orthographic render of the city
cut at walking height -- everything above CUT m left out (the decks, the dome, the towers' upper floors), so the streets,
the plazas and the rooms read as a floor plan -- tinted to the maps' palette.

Run: blender -b assets/models/zones/outpost42.blend --python tools/blender/o42_city_map.py
Writes assets/ui/maps/outpost42_map.png (RECT: city-space x / z, metres; scripts/ui/map_markers.gd CITY_RECT).
"""
import bpy, os, math
from mathutils import Vector

RECT = (-180.0, -180.0, 360.0, 360.0)        # x0, z0 (Godot city space), width, depth
PX = 1800
CUT = 6.5
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "ui", "maps", "outpost42_map.png")

sc = bpy.context.scene
for o in bpy.data.objects:
    if o.name.startswith(("RO_", "Tram_Car_", "Light_")) or "Views" in (o.users_collection[0].name if o.users_collection else ""):
        o.hide_render = True
for c in bpy.data.collections:
    if "Views" in c.name or c.name.endswith("_Markers"):
        c.hide_render = True
cam_data = bpy.data.cameras.new("MapCam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = RECT[2]
cam_data.clip_start = 0.05
cam_data.clip_end = CUT + 20.0
cam = bpy.data.objects.new("MapCam", cam_data)
sc.collection.objects.link(cam)
cx = RECT[0] + RECT[2] / 2
cz = RECT[1] + RECT[3] / 2
cam.location = (cx, -cz, CUT)              # (Blender y = -Godot z; looking straight down, Godot north (-z) up)
cam.rotation_euler = (0, 0, 0)
sc.camera = cam
try:
    sc.render.engine = "BLENDER_WORKBENCH"
except TypeError:
    sc.render.engine = "BLENDER_EEVEE_NEXT"
sh = sc.display.shading
sh.light = "FLAT"
sh.color_type = "MATERIAL"
sh.show_shadows = False
sh.show_cavity = False
sh.show_object_outline = True
sh.object_outline_color = (0.0, 0.0, 0.0)
sc.render.resolution_x = PX
sc.render.resolution_y = PX
sc.render.resolution_percentage = 100
sc.render.film_transparent = True
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("[o42_city_map] ->", OUT)

# the maps' palette: the render's brightness, dark navy to a pale cyan, on the station's black
try:
    from PIL import Image, ImageOps
    im = Image.open(OUT).convert("RGBA")
    a = im.getchannel("A")
    g = ImageOps.autocontrast(im.convert("L"), cutoff=1)
    tint = ImageOps.colorize(g, black=(14, 24, 34), white=(170, 214, 226), mid=(62, 92, 108))
    bg = Image.new("RGBA", im.size, (6, 9, 13, 255))
    bg.paste(tint, (0, 0), a)
    bg.convert("RGB").save(OUT)
    print("[o42_city_map] tinted")
except ImportError:
    print("[o42_city_map] (no PIL in Blender's python: run tools/o42_map_tint.py)")
