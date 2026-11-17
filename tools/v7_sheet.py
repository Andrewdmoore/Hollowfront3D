"""The v7 creator review sheet, from the tiles tools/v7_shots.gd renders.

    python tools/v7_sheet.py [<tile_dir>] [<out.png>]

V7_CREATOR.png: the pack's characters as shipped (and the big-rig aliens), both body types front / side / back in the
v7 idle, the face types, eight random creator characters, the hair and beards the creator offers, and the creator
screenshots. The pack's other pieces are gear candidates (docs/V7_GEAR_FROM_PACK.md), not in the creator. Defaults: tiles in assets/packs/synty/v7_work/tiles (ignored), the sheet in
assets/renders/characters/v7.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG = (24, 26, 30)
INK = (232, 232, 226)
DIM = (176, 178, 172)
ACCENT = (120, 190, 232)
W = 3000
PAD = 16


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def tiles(paths, crop, h, labels=None):
    out = []
    for i, p in enumerate(paths):
        im = Image.open(p).convert("RGB")
        l, t, r, b = crop
        im = im.crop((l, t, im.width - r, im.height - b))
        im = im.resize((int(im.width * h / im.height), h), Image.LANCZOS)
        out.append((im, labels[i] if labels else os.path.splitext(os.path.basename(p))[0]))
    return out


def row(sheet, d, y, title, note, items, small):
    d.text((PAD, y), title, font=font(30), fill=ACCENT)
    d.text((PAD + 8 + d.textlength(title, font=font(30)) + 14, y + 8), note, font=font(19), fill=DIM)
    y += 44
    x = PAD
    lh = 0
    for im, label in items:
        if x + im.width > W - PAD:
            x = PAD
            y += lh + 30
            lh = 0
        sheet.paste(im, (x, y))
        d.text((x + 4, y + im.height + 3), label[:34], font=small, fill=INK)
        x += im.width + 8
        lh = max(lh, im.height)
    return y + lh + 40


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "packs", "synty", "v7_work", "tiles")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "renders", "characters", "v7", "V7_CREATOR.png")
    g = lambda pat: sorted(glob.glob(os.path.join(src, pat)))
    body_crop = (130, 110, 130, 70)
    head_crop = (130, 230, 130, 250)
    small = font(16)
    sections = [
        ("The pack's characters", "POLYGON Sci-Fi Worlds v1.01, as shipped: atlas variant + prefab attachments, v7 idle (big-rig aliens: rest pose)",
         tiles(g("pack/*.png"), body_crop, 330)),
        ("Body types", "the creator's default look per frame (Civilian outfit), front / side / back, v7 idle (v6's natural stance clips)",
         tiles(g("bodies/masculine_*.png") + g("bodies/feminine_*.png"), body_crop, 420)),
        ("Face types", "the pack's humans share one head per frame; the suited aliens' is the other",
         tiles(g("faces/*.png"), head_crop, 230)),
        ("8 random creator characters", "the creator's Randomize: face, hair, beard, brows, colours (everyone in the Civilian base layer)",
         tiles(g("random/*.png"), body_crop, 420)),
        ("Hair and beards", "the pack's hair / beard attachments on the Head bone, as the prefabs hang them (every hairstyle on both frames)",
         tiles(g("attach/m_hair_*.png") + g("attach/m_facial_hair_*.png") + g("attach/f_hair_*.png"), head_crop, 190)),
        ("The creator", "the basic creator: BODY (body type, skin, eyes, starter-outfit colours) and HEAD (face, hair, facial hair, brows, hair colours)",
         tiles(g("creator/*.png"), (0, 0, 0, 0), 700)),
    ]
    sheet = Image.new("RGB", (W, 12000), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 14), "v7 creator, stage 1: the POLYGON Sci-Fi Worlds characters on our skeleton", font=font(40), fill=INK)
    y = 80
    for title, note, items in sections:
        if items:
            y = row(sheet, d, y, title, note, items, small)
    sheet = sheet.crop((0, 0, W, y))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, y))


main()
