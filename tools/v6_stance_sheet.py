"""The v6 stance fix sheet, from the tiles tools/v6_stance_shots.gd renders.

    python tools/v6_stance_sheet.py [<tile_dir>] [<out.png>]

STANCE_FIX.png: the Synty preview pose | the v6 body in the game before the fix | after it, front and side at a level
camera, and the in-game screenshot from the game's own camera beside them.
Defaults: tiles in assets/packs/synty/v6_work/stance (ignored), the sheet in assets/renders/characters/v6.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG = (24, 26, 30)
INK = (232, 232, 226)
DIM = (176, 178, 172)
TINTS = {"preview": (120, 170, 232), "before": (214, 150, 96), "fixed": (128, 200, 132)}
PAD = 12
GAP = 30
HEAD = 74
CAPTION = 96
COLUMNS = [
    ("preview", "Synty preview pose",
     ["the pack figure, uniform scale,", "the shared Idle clip (v4's stance baked in)"]),
    ("before", "in-game v6, before",
     ["bone for bone the same pose as the preview:", "arms 19 deg out, feet 40 cm apart, hips low"]),
    ("fixed", "in-game v6, fixed",
     ["v6's own clips: arms 7 deg out, legs straight", "under the hips, trunk upright"]),
]


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "packs", "synty", "v6_work", "stance")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "renders", "characters", "v6", "STANCE_FIX.png")
    big, mid, small = font(34), font(26), font(19)

    def tile(name):
        im = Image.open(os.path.join(src, name + ".png")).convert("RGB")
        im = im.crop((150, 40, im.width - 150, im.height - 40))
        return im

    t = tile("fixed_front")
    tw, th = t.size
    col_w = 2 * tw + PAD
    game = Image.open(os.path.join(src, "ingame.png")).convert("RGB")
    gh = th
    gw = int(game.width * gh / game.height)
    game = game.resize((gw, gh), Image.LANCZOS)
    W = 2 * PAD + len(COLUMNS) * col_w + len(COLUMNS) * GAP + gw
    H = HEAD + CAPTION + th + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 stance fix: the standing pose, front and side at a level camera (hip height, no tilt), and the game's own camera", font=big, fill=INK)
    x = PAD
    for key, title, notes in COLUMNS:
        d.rectangle((x, HEAD, x + col_w, HEAD + 34), fill=TINTS[key])
        d.text((x + 8, HEAD + 3), title, font=mid, fill=(20, 20, 20))
        for i, line in enumerate(notes):
            d.text((x + 2, HEAD + 40 + i * 24), line, font=small, fill=DIM)
        sheet.paste(tile(key + "_front"), (x, HEAD + CAPTION))
        sheet.paste(tile(key + "_side"), (x + tw + PAD, HEAD + CAPTION))
        x += col_w + GAP
    d.rectangle((x, HEAD, x + gw, HEAD + 34), fill=TINTS["fixed"])
    d.text((x + 8, HEAD + 3), "in the game, fixed (the game's camera, the test outpost, starter gear)", font=mid, fill=(20, 20, 20))
    d.text((x + 2, HEAD + 40), "the test character standing idle four seconds after loading", font=small, fill=DIM)
    sheet.paste(game, (x, HEAD + CAPTION))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, H))


main()
