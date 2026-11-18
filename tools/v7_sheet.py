"""The v7 creator review sheet, from the tiles tools/v7_shots.gd renders.

    python tools/v7_sheet.py [<tile_dir>] [<out.png>]
    python tools/v7_sheet.py --stage2 [<tile_dir>] [<out.png>]

V7_STAGE2.png (--stage2; tiles: tools/v7_shots.gd base / starters / families / details / npcs / random / packgear): the base
look, each class's starter set, each gear family (ours refitted, the pack's three), the face details, the pack's worn
pieces, the NPC lineup and eight random characters.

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
    args = sys.argv[1:]
    stage2 = "--stage2" in args
    args = [a for a in args if a != "--stage2"]
    src = args[0] if len(args) > 0 else os.path.join(ROOT, "assets", "packs", "synty", "v7_work", "tiles")
    out = args[1] if len(args) > 1 else os.path.join(ROOT, "assets", "renders", "characters", "v7", "V7_STAGE2.png" if stage2 else "V7_CREATOR.png")
    g = lambda pat: sorted(glob.glob(os.path.join(src, pat)))
    body_crop = (130, 110, 130, 70)
    head_crop = (130, 230, 130, 250)
    small = font(16)
    if stage2:
        fams = ["scrap", "salvager", "frontier_guard", "cinder_rat", "kessler_containment", "brood_chitin", "scavenger", "trooper", "spacer"]
        sections = [
            ("Base look", "the creator's default per frame: the Civilian cut into a plain worn undersuit (fixed muted colours, no pattern), front / back",
             tiles(g("base/*_m_*.png") + g("base/*_f_*.png"), body_crop, 420)),
            ("Class starters", "Recruit Fatigues (Soldier), Recon Rags (Operator), Field Scrubs (Corpsman), refitted to v7 over the undersuit, both frames",
             tiles(g("starters/starter_soldier_*.png") + g("starters/starter_operator_*.png") + g("starters/starter_corpsman_*.png"), body_crop, 420)),
            ("Gear families", "Field-Tested, both frames: our six refitted to v7, then the pack's Scavenger (5-8), Trooper (9-13) and Spacer (12-14)",
             tiles(sum([g("families/family_%s_*.png" % f) for f in fams], []), body_crop, 360)),
            ("Face details", "our scars, eyepatch, ocular implant, face paint and piercings refitted to the v7 human head (shown bald)",
             tiles(g("details/m_*.png") + g("details/f_*.png"), head_crop, 170)),
            ("The pack's worn pieces", "hats, helmets, masks, visors (NPC headwear and gear), the Field Pack, pauldrons, pouch belts",
             tiles([f for f in g("packgear/*.png") if not f.endswith("_side.png")], (130, 110, 130, 70), 230)),
            ("NPC lineup", "the roster as the game builds it on v7: named NPCs in their own garments, guards in Rifleman fatigues, workers in Scav outfits",
             tiles(g("npcs/*.png"), body_crop, 330)),
            ("8 random characters", "the creator's Randomize on v7 (human faces, the pack's hair and beards, face details, the undersuit)",
             tiles(g("random/*.png"), body_crop, 420)),
        ]
        title = "v7 stage 2: the undersuit, starter sets, every gear family, face details, NPCs"
    else:
        title = "v7 creator, stage 1: the POLYGON Sci-Fi Worlds characters on our skeleton"
    sections = sections if stage2 else [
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
    sheet = Image.new("RGB", (W, 16000), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 14), title, font=font(40), fill=INK)
    y = 80
    for title, note, items in sections:
        if items:
            y = row(sheet, d, y, title, note, items, small)
    sheet = sheet.crop((0, 0, W, y))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, y))


main()
