"""The "v6" stage 1 review sheets, from the tiles tools/v6_stage1_shots.gd renders (sets review / deform / audit).

    python tools/v6_stage1_sheet.py [<tile_dir>] [<out_dir>]

V6_STAGE1.png         both frames' default looks, front / side / back / 3/4, v4 beside v6; six creator combinations (the
                      same look built from each library), figure and head
V6_STAGE1_DEFORM.png  v6, both frames, in the clips the game plays (idle, walk, run, combat idles, attacks, casting,
                      sitting, emotes)
V6_STAGE1_PIECES.png  every refitted head piece on the v6 heads (hair from the front and behind)
Defaults: tiles in assets/packs/synty/v6_work/tiles1 (ignored), sheets in assets/renders/characters/v6.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BG = (24, 26, 30)
INK = (232, 232, 226)
OLD = (214, 150, 96)
NEW = (128, 200, 132)
PAD = 10
GAP = 30
HEAD = 70
CAPTION = 34
BODIES = [("masculine", "Frame A"), ("feminine", "Frame B")]
VIEWS = [("front", "front"), ("side", "side"), ("back", "back"), ("q34", "3/4")]
COMBOS = 6
DEFORM = [("idle_front", "Idle"), ("idle_side", "Idle"), ("idle_back", "Idle"), ("walk_side", "Walk"), ("walk_front", "Walk"),
          ("run_side", "Run"), ("run_q34", "Run"), ("combat_gun", "Idle_Gun"), ("combat_sword", "Idle_Sword"),
          ("slash", "Sword_Slash"), ("shoot", "Gun_Shoot"), ("cast", "cast (Interact)"), ("sit_side", "sitting"),
          ("sit_q34", "sitting"), ("wave", "Wave"), ("dance_a", "/dance"), ("dance_b", "/dance"), ("roll", "Roll"),
          ("death", "Death")]
SLOTS = [("hair", "Hair (front, behind)", ("f", "b")), ("facial_hair", "Facial hair", ("q",)), ("brows", "Brows", ("q",)),
         ("scar", "Scars", ("q",)), ("eyewear", "Eyewear", ("q",)), ("face_paint", "Face paint", ("q",)),
         ("piercing", "Piercings", ("q",))]


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


BIG, MID, SMALL, TINY = font(34), font(24), font(19), font(15)


def tile(path, crop, scale):
    im = Image.open(path).convert("RGB")
    im = im.crop((crop, 0, im.width - crop, im.height))
    return im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)


def tag(d, x, y, text, tint, f=SMALL):
    box = d.textbbox((0, 0), text, font=f)
    d.rectangle((x, y, x + box[2] + 12, y + box[3] + 8), fill=tint)
    d.text((x + 6, y + 3), text, font=f, fill=(20, 20, 20))


def review(src, out):
    src = os.path.join(src, "review")
    t = tile(os.path.join(src, "v4_masculine_front.png"), 130, 0.7)
    tw, th = t.size
    block = 4 * tw + 3 * PAD
    c = tile(os.path.join(src, "combo0_v4_body.png"), 130, 0.5)
    cw, ch = c.size
    combo_w = 4 * cw + 3 * PAD
    W = max(2 * PAD + 2 * block + GAP, 2 * PAD + 3 * combo_w + 2 * GAP)
    H = HEAD + 2 * (CAPTION + th + PAD) + GAP + CAPTION + 2 * (CAPTION + ch + PAD) + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 stage 1: the Synty bodies coloured and headed by the creator, beside v4   (Idle, same studio, camera and scale; preview only, the game still builds v4)", font=BIG, fill=INK)
    for r, (body, bname) in enumerate(BODIES):
        y = HEAD + r * (CAPTION + th + PAD)
        for k, (version, tint, label) in enumerate((("v4", OLD, "v4 (current)"), ("v6", NEW, "v6 (Synty body)"))):
            x = PAD + k * (block + GAP)
            d.text((x, y + 4), "%s, default look: %s" % (bname, label), font=MID, fill=INK)
            for i, (v, vname) in enumerate(VIEWS):
                tx = x + i * (tw + PAD)
                sheet.paste(tile(os.path.join(src, "%s_%s_%s.png" % (version, body, v)), 130, 0.7), (tx, y + CAPTION))
                tag(d, tx, y + CAPTION, vname, tint)
    y0 = HEAD + 2 * (CAPTION + th + PAD) + GAP
    d.text((PAD, y0 + 2), "Six creator combinations (Randomize): the same look built from each library   --   skin tone, hair and its colour, beard, brows, eye colour, details, underwear (starter outfit: secondary)", font=MID, fill=INK)
    for i in range(COMBOS):
        x = PAD + (i % 3) * (combo_w + GAP)
        y = y0 + CAPTION + (i // 3) * (CAPTION + ch + PAD)
        d.text((x, y + 6), "combination %d" % (i + 1), font=SMALL, fill=INK)
        for k, (version, kind, tint, label) in enumerate((("v4", "body", OLD, "v4"), ("v4", "head", OLD, "v4"),
                                                           ("v6", "body", NEW, "v6"), ("v6", "head", NEW, "v6"))):
            tx = x + k * (cw + PAD)
            sheet.paste(tile(os.path.join(src, "combo%d_%s_%s.png" % (i, version, kind)), 130, 0.5), (tx, y + CAPTION))
            tag(d, tx, y + CAPTION, label, tint)
    sheet.save(os.path.join(out, "V6_STAGE1.png"))
    print("V6_STAGE1.png (%d x %d)" % (W, H))


def deform(src, out):
    src = os.path.join(src, "deform")
    t = tile(os.path.join(src, "masculine_idle_front.png"), 90, 0.42)
    tw, th = t.size
    cols = 10
    rows = (len(DEFORM) + cols - 1) // cols
    W = 2 * PAD + cols * tw + (cols - 1) * PAD
    H = HEAD + len(BODIES) * (CAPTION + rows * (th + PAD)) + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 stage 1: deformation in the shared clips (default looks)", font=BIG, fill=INK)
    for b, (body, bname) in enumerate(BODIES):
        y0 = HEAD + b * (CAPTION + rows * (th + PAD))
        d.text((PAD, y0 + 4), "%s (v6)" % bname, font=MID, fill=INK)
        for i, (name, label) in enumerate(DEFORM):
            x = PAD + (i % cols) * (tw + PAD)
            y = y0 + CAPTION + (i // cols) * (th + PAD)
            sheet.paste(tile(os.path.join(src, "%s_%s.png" % (body, name)), 90, 0.42), (x, y))
            tag(d, x, y, label, NEW, TINY)
    sheet.save(os.path.join(out, "V6_STAGE1_DEFORM.png"))
    print("V6_STAGE1_DEFORM.png (%d x %d)" % (W, H))


def pieces(src, out):
    src = os.path.join(src, "audit")
    files = sorted(os.listdir(src))
    size = 190
    cols = 14
    rows_needed = []
    for body, bname in BODIES:
        p = body[0]
        for slot, title, views in SLOTS:
            ids = sorted({f[len(slot) + 1:-6] for f in files if f.startswith("%s_%s_" % (slot, p))})
            if ids:
                rows_needed.append((bname, title, slot, ids, views))
    H = HEAD
    for _, _, _, ids, views in rows_needed:
        H += CAPTION + ((len(ids) * len(views) + cols - 1) // cols) * (size + 22 + PAD)
    W = 2 * PAD + cols * size + (cols - 1) * PAD
    sheet = Image.new("RGB", (W, H + PAD), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 stage 1: the creator's head library refitted to the Synty heads (every piece; default skin, buzz cut under face pieces)", font=BIG, fill=INK)
    y = HEAD
    for bname, title, slot, ids, views in rows_needed:
        d.text((PAD, y + 4), "%s: %s" % (bname, title), font=MID, fill=INK)
        y += CAPTION
        i = 0
        for pid in ids:
            for v in views:
                x = PAD + (i % cols) * (size + PAD)
                yy = y + (i // cols) * (size + 22 + PAD)
                im = Image.open(os.path.join(src, "%s_%s_%s.png" % (slot, pid, v))).convert("RGB")
                im = im.crop((90, 40, im.width - 90, im.height - 140)).resize((size, size), Image.LANCZOS)
                sheet.paste(im, (x, yy))
                if v == views[0]:
                    label = pid.split("_", 1)[1].replace(slot + "_", "").replace("_standard", "")
                    d.text((x + 2, yy + size + 2), label, font=TINY, fill=INK)
                i += 1
        y += ((len(ids) * len(views) + cols - 1) // cols) * (size + 22 + PAD)
    sheet.save(os.path.join(out, "V6_STAGE1_PIECES.png"))
    print("V6_STAGE1_PIECES.png (%d x %d)" % (W, H + PAD))


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "packs", "synty", "v6_work", "tiles1")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "renders", "characters", "v6")
    os.makedirs(out, exist_ok=True)
    review(src, out)
    deform(src, out)
    pieces(src, out)


main()
