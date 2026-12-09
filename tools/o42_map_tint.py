"""Tint Outpost-42's map render (tools/blender/o42_city_map.py) to the maps' palette when Blender's python has no PIL."""
import os
from PIL import Image, ImageOps
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "ui", "maps", "outpost42_map.png")
im = Image.open(OUT).convert("RGBA")
if im.getchannel("A").getextrema() != (255, 255):
    a = im.getchannel("A")
    g = ImageOps.autocontrast(im.convert("L"), cutoff=1)
    tint = ImageOps.colorize(g, black=(14, 24, 34), white=(170, 214, 226), mid=(62, 92, 108))
    bg = Image.new("RGBA", im.size, (6, 9, 13, 255))
    bg.paste(tint, (0, 0), a)
    bg.convert("RGB").save(OUT)
    print("[o42_map_tint] tinted", OUT)
