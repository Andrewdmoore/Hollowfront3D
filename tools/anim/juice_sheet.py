"""Folds verify_combat_juice --shots frames (assets/renders/combat_juice/clip_*.png, vfx_*.png) into
sheet_clips.png and sheet_vfx.png there, and deletes the frames. Run after:
  godot --path . --resolution 1920x1080 -s res://tools/verify_combat_juice.gd -- --shots
  python tools/anim/juice_sheet.py"""
import os
from PIL import Image, ImageDraw
D = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "renders", "combat_juice")
CLIPS = ["Cast_Channel", "Cast_Release", "Cast_Enter", "Melee_Sword", "Idle_Blade", "Melee_Jab", "Melee_Cross", "Melee_Push",
         "Shoot_Pistol", "Hit_Chest", "Hit_Head", "Death_Fall", "Dodge_Roll", "Pick_Up"]
VFX = ["muzzle", "muzzle_big", "slash", "nova", "spell", "heal", "shield", "buff", "dash", "beam", "ground"]
def sheet(prefix, names, out, crop, s=0.36):
    W, H = int((crop[2] - crop[0]) * s), int((crop[3] - crop[1]) * s)
    img = Image.new("RGB", (160 + 3 * W, len(names) * H), (16, 16, 20))
    d = ImageDraw.Draw(img)
    for r, n in enumerate(names):
        d.text((8, r * H + H // 2 - 6), n, fill=(230, 200, 120))
        for k in range(3):
            f = os.path.join(D, "%s_%s_%d.png" % (prefix, n, k))
            if os.path.exists(f):
                img.paste(Image.open(f).convert("RGB").crop(crop).resize((W, H)), (160 + k * W, r * H))
    img.save(os.path.join(D, out))
sheet("clip", CLIPS, "sheet_clips.png", (560, 140, 1360, 1000))
sheet("vfx", VFX, "sheet_vfx.png", (260, 120, 1660, 1000))
for f in os.listdir(D):
    if (f.startswith("clip_") or f.startswith("vfx_")) and f.endswith(".png"):
        os.remove(os.path.join(D, f))
print(sorted(os.listdir(D)))
