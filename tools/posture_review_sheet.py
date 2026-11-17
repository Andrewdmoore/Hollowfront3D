"""The posture review sheet: tools/posture_shots.gd's "before" and "after" sets side by side, one image.

    python tools/posture_review_sheet.py [<shot_dir>]

Reads <shot_dir>/before_<shot>.png and after_<shot>.png (default assets/renders/characters/posture_fix) and writes
<shot_dir>/POSTURE_REVIEW.png: two shots a row, each as BEFORE | AFTER (both frames in every picture, Frame A on the
right; in the hollis_* shots Barkeep Hollis Crane stands on the left beside the Frame A player). docs/POSTURE.md.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "renders", "characters", "posture_fix")
# (shot, caption), in reading order
SHOTS = [
    ("idle_bare_front", "Idle, bare: front"), ("idle_bare_side", "Idle, bare: side"),
    ("idle_bare_back", "Idle, bare: back"), ("idle_bare_q34", "Idle, bare: 3/4"),
    ("idle_outfit_front", "Idle, starter outfit: front"), ("idle_outfit_side", "Idle, starter outfit: side"),
    ("idle_outfit_back", "Idle, starter outfit: back"), ("idle_outfit_q34", "Idle, starter outfit: 3/4"),
    ("hollis_front", "Hollis (left, Idle_Neutral) and the player (Idle): front"), ("hollis_side", "Hollis and the player: side"),
    ("walk_side", "Walk: side"), ("walk_front", "Walk: front"),
    ("run_side", "Run: side"), ("run_front", "Run: front"),
    ("idle_armed_front", "Idle, rifle in hand: front"), ("idle_armed_side", "Idle, rifle in hand: side"),
    ("combat_rifle", "Combat idle: rifle"), ("combat_pistol", "Combat idle: pistol"),
    ("combat_blade", "Combat idle: blade"), ("combat_injector", "Combat idle: injector"),
    ("seated_side", "Seated"), ("npc_stances", "NPC stances: Mira (tablet), Cyrus (hand on hip)"),
]
BOX = (520, 150, 1400, 1000)        # the pair of figures in a 1920x1080 shot
SCALE = 0.5
PAD = 8
CAPTION = 34
HEAD = 64
BG = (24, 26, 30)
INK = (232, 232, 226)
BEFORE = (214, 120, 96)
AFTER = (128, 200, 132)


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def crop(tag, shot, size):
    path = os.path.join(SRC, "%s_%s.png" % (tag, shot))
    if not os.path.exists(path):
        im = Image.new("RGB", size, (60, 60, 64))
        ImageDraw.Draw(im).text((12, 12), "missing: " + os.path.basename(path), fill=INK)
        return im
    return Image.open(path).convert("RGB").crop(BOX).resize(size, Image.LANCZOS)


def main():
    w = int((BOX[2] - BOX[0]) * SCALE)
    h = int((BOX[3] - BOX[1]) * SCALE)
    cell_w = 2 * w + PAD                # before | after
    rows = (len(SHOTS) + 1) // 2
    sheet = Image.new("RGB", (2 * cell_w + 3 * PAD, HEAD + rows * (CAPTION + h + PAD) + PAD), BG)
    draw = ImageDraw.Draw(sheet)
    big, small = font(26), font(17)
    draw.text((PAD, 8), "Posture review: before | after  (each picture: Frame B left, Frame A right)", font=big, fill=INK)
    draw.text((PAD, 40), "targets: upper arm vertical beside the torso, hands beside the thighs, chest up, head level, "
              "feet shoulder-width with toes forward  --  docs/POSTURE.md", font=small, fill=(170, 172, 176))
    for i, (shot, caption) in enumerate(SHOTS):
        x = PAD + (i % 2) * (cell_w + PAD)
        y = HEAD + (i // 2) * (CAPTION + h + PAD)
        draw.text((x, y + 6), caption, font=small, fill=INK)
        for k, (tag, tint) in enumerate((("before", BEFORE), ("after", AFTER))):
            px = x + k * (w + PAD // 2)
            sheet.paste(crop(tag, shot, (w, h)), (px, y + CAPTION))
            draw.rectangle((px, y + CAPTION, px + 74, y + CAPTION + 24), fill=tint)
            draw.text((px + 6, y + CAPTION + 2), tag.upper(), font=small, fill=(20, 20, 20))
    out = os.path.join(SRC, "POSTURE_REVIEW.png")
    sheet.save(out)
    print("wrote %s (%dx%d, %d shots)" % (out, sheet.width, sheet.height, len(SHOTS)))


if __name__ == "__main__":
    main()
