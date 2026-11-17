"""The v5 base body's comparison sheet: the reference beside both frames, each view as the current v4 body | v5.

    python tools/v5_compare_sheet.py <tile_dir> <out.png>

Called by tools/blender/build_base_bodies_v5.py with the tiles it rendered (<tile_dir>/<A|B>_<v4|v5>_<view>.png,
view = front / side / back / q34; a missing v4 tile leaves its place empty). The reference is
docs/Reference/Target_Body.jpg.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFERENCE = os.path.join(ROOT, "docs", "Reference", "Target_Body.jpg")
VIEWS = [("front", "front"), ("side", "side"), ("back", "back"), ("q34", "3/4")]
FRAMES = [("A", "Frame A"), ("B", "Frame B")]
CROP = 40                        # px trimmed off each side of a tile (the figures are narrow)
PAD = 10
GAP = 26                         # between views
HEAD = 70
CAPTION = 34
REF_W = 1240
BG = (24, 26, 30)
INK = (232, 232, 226)
OLD = (214, 150, 96)
NEW = (128, 200, 132)


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def main():
    src, out = sys.argv[1], sys.argv[2]
    tiles = {}
    for f, _ in FRAMES:
        for kind in ("v4", "v5"):
            for v, _ in VIEWS:
                p = os.path.join(src, "%s_%s_%s.png" % (f, kind, v))
                if os.path.exists(p):
                    im = Image.open(p).convert("RGB")
                    tiles[(f, kind, v)] = im.crop((CROP, 0, im.width - CROP, im.height))
    tw, th = next(iter(tiles.values())).size
    view_w = 2 * tw + PAD
    grid_w = len(VIEWS) * view_w + (len(VIEWS) - 1) * GAP
    row_h = CAPTION + th
    W = PAD + REF_W + GAP + grid_w + PAD
    H = HEAD + len(FRAMES) * (row_h + PAD) + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    big, mid, small = font(34), font(24), font(20)
    d.text((PAD, 14), "Base body v5, stage 1: the reference | the current v4 body | v5   (both in the same stance, default heads; not rigged, not in the game)", font=big, fill=INK)
    ref = Image.open(REFERENCE).convert("RGB")
    ref = ref.resize((REF_W, int(ref.height * REF_W / ref.width)), Image.LANCZOS)
    y_ref = HEAD + CAPTION
    sheet.paste(ref, (PAD, y_ref))
    d.text((PAD, HEAD + 4), "Target: docs/Reference/Target_Body.jpg", font=mid, fill=INK)
    notes = ["level wide shoulders", "a clear trapezius slope, neck to shoulder", "a thick short neck",
             "a broad chest tapering to the waist", "arms straight down beside the torso, a small gap at the waist",
             "hands beside the thighs, upright, feet forward"]
    for i, t in enumerate(notes):
        d.text((PAD + 8, y_ref + ref.height + 18 + i * 30), "-  " + t, font=mid, fill=INK)
    x0 = PAD + REF_W + GAP
    for r, (f, fname) in enumerate(FRAMES):
        y = HEAD + r * (row_h + PAD)
        for c, (v, vname) in enumerate(VIEWS):
            x = x0 + c * (view_w + GAP)
            d.text((x, y + 4), "%s, %s" % (fname, vname), font=mid, fill=INK)
            for k, (kind, tint, label) in enumerate((("v4", OLD, "v4 (current)"), ("v5", NEW, "v5"))):
                tx = x + k * (tw + PAD)
                if (f, kind, v) in tiles:
                    sheet.paste(tiles[(f, kind, v)], (tx, y + CAPTION))
                box = d.textbbox((0, 0), label, font=small)
                d.rectangle((tx, y + CAPTION, tx + box[2] + 14, y + CAPTION + 28), fill=tint)
                d.text((tx + 7, y + CAPTION + 3), label, font=small, fill=(20, 20, 20))
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, H))


main()
