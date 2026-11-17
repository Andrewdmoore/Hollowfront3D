"""The "v6" (Synty POLYGON Starter) evaluation sheets, from the tiles tools/v6_synty_shots.gd renders.

    python tools/v6_compare_sheet.py [<tile_dir>] [<out_dir>]

V6_COMPARE.png  the reference (docs/Reference/Target_Body.jpg) | our v4 bodies | every Synty starter character, all in
                the Idle stance from the front / side / back / 3/4, same studio, camera and scale; below them the
                pack's four static "bean" figures, the rigged figure on the pack's four atlases, and a geared v4 player
                and an NPC for the style comparison.
V6_ACTION.png   v4 Frame A and both Synty figures running, attacking and casting with our shared clips.
Defaults: tiles in assets/packs/synty/v6_work/tiles (ignored), sheets in assets/renders/characters/v6.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFERENCE = os.path.join(ROOT, "docs", "Reference", "Target_Body.jpg")
VIEWS = [("front", "front"), ("side", "side"), ("back", "back"), ("q34", "3/4")]
BG = (24, 26, 30)
INK = (232, 232, 226)
DIM = (170, 172, 168)
OURS = (214, 150, 96)
SYNTY = (120, 170, 232)
PAD = 12
GAP = 28
HEAD = 74
CAPTION = 36
SCALE = 0.6


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


BIG, MID, SMALL = font(34), font(24), font(19)


def tile(src, name, crop, scale=SCALE):
    im = Image.open(os.path.join(src, name + ".png")).convert("RGB")
    im = im.crop((crop, 0, im.width - crop, im.height))
    return im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)


def tag(d, x, y, text, tint):
    box = d.textbbox((0, 0), text, font=SMALL)
    d.rectangle((x, y, x + box[2] + 14, y + 27), fill=tint)
    d.text((x + 7, y + 3), text, font=SMALL, fill=(20, 20, 20))


def compare(src, out):
    subjects = [("v4_A", "v4 (current), Frame A", OURS), ("v4_B", "v4 (current), Frame B", OURS),
                ("synty_male", "Synty SM_Character_Male_01", SYNTY), ("synty_female", "Synty SM_Character_Female_01", SYNTY)]
    t = tile(src, "v4_A_front", 130)
    tw, th = t.size
    block_w = len(VIEWS) * tw + (len(VIEWS) - 1) * PAD
    ref_w = 2 * th + CAPTION + PAD - 150
    strip = [("synty_bean_cop_front", "SM_Bean_Cop_01", SYNTY, 40), ("synty_bean_cowboy_front", "SM_Bean_Cowboy_01", SYNTY, 40),
             ("synty_bean_female_front", "SM_Bean_Female_01", SYNTY, 40), ("synty_bean_town_female_front", "SM_Bean_Town_Female_01", SYNTY, 40),
             ("synty_male_c2_front", "Male_01, atlas 02", SYNTY, 130), ("synty_male_c3_front", "atlas 03", SYNTY, 130),
             ("synty_male_c4_front", "atlas 04", SYNTY, 130),
             ("v4_A_gear_front", "v4 + ragged gear", OURS, 130), ("npc_hollis_front", "NPC (Hollis)", OURS, 130)]
    strip_tiles = [tile(src, n, c) for n, _, _, c in strip]
    strip_w = sum(im.width for im in strip_tiles) + (len(strip) - 1) * PAD
    W = max(PAD + ref_w + GAP + 2 * block_w + GAP + PAD, strip_w + 2 * PAD)
    row_h = CAPTION + th
    H = HEAD + 2 * (row_h + PAD) + GAP + CAPTION + th + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 evaluation: the reference | our v4 bodies | the Synty POLYGON Starter characters   (Idle, our shared clips; same studio, camera and scale; preview only, nothing is in the game)", font=BIG, fill=INK)
    ref = Image.open(REFERENCE).convert("RGB")
    ref = ref.resize((ref_w, int(ref.height * ref_w / ref.width)), Image.LANCZOS)
    d.text((PAD, HEAD + 4), "Target: docs/Reference/Target_Body.jpg", font=MID, fill=INK)
    sheet.paste(ref, (PAD, HEAD + CAPTION))
    x0 = PAD + ref_w + GAP
    for i, (sid, label, tint) in enumerate(subjects):
        x = x0 + (i % 2) * (block_w + GAP)
        y = HEAD + (i // 2) * (row_h + PAD)
        d.text((x, y + 4), label, font=MID, fill=INK)
        for c, (v, vname) in enumerate(VIEWS):
            tx = x + c * (tw + PAD)
            sheet.paste(tile(src, "%s_%s" % (sid, v), 130), (tx, y + CAPTION))
            tag(d, tx, y + CAPTION, vname, tint)
    y = HEAD + 2 * (row_h + PAD) + GAP
    d.text((PAD, y - 2), "Also in the pack: four static \"bean\" figures (no skeleton) and three more atlases (the figure's one colour changes)      |      for style: our player in gear, and an NPC", font=MID, fill=INK)
    x = PAD
    for (name, label, tint, _), im in zip(strip, strip_tiles):
        sheet.paste(im, (x, y + CAPTION))
        tag(d, x, y + CAPTION, label, tint)
        x += im.width + PAD
    sheet.save(os.path.join(out, "V6_COMPARE.png"))
    print("%s (%d x %d)" % (os.path.join(out, "V6_COMPARE.png"), W, H))


def action(src, out):
    shots = [("run_side_a", "Run, side"), ("run_side_b", "Run, half a stride on"), ("run_front", "Run, front"), ("run_q34", "Run, 3/4"),
             ("slash_windup", "Sword_Slash, wind-up"), ("slash_hit", "Sword_Slash, swing"), ("punch", "Punch_Right"),
             ("shoot", "Gun_Shoot"), ("cast", "cast (Interact)")]
    rows = [("v4_A", "v4 (current), Frame A", OURS), ("synty_male", "Synty Male_01", SYNTY), ("synty_female", "Synty Female_01", SYNTY)]
    t = tile(src, "v4_A_run_side_a", 60, 0.55)
    tw, th = t.size
    W = 2 * PAD + len(shots) * tw + (len(shots) - 1) * PAD
    H = HEAD + CAPTION + len(rows) * (th + PAD) + PAD
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 16), "v6 evaluation: the Synty characters playing our shared animation library (res://assets/animations/humanoid_base.res), beside v4 at the same moments", font=BIG, fill=INK)
    for c, (s, label) in enumerate(shots):
        d.text((PAD + c * (tw + PAD), HEAD + 4), label, font=MID, fill=INK)
    for r, (sid, label, tint) in enumerate(rows):
        y = HEAD + CAPTION + r * (th + PAD)
        for c, (s, _) in enumerate(shots):
            x = PAD + c * (tw + PAD)
            sheet.paste(tile(src, "%s_%s" % (sid, s), 60, 0.55), (x, y))
            if c == 0:
                tag(d, x, y, label, tint)
    sheet.save(os.path.join(out, "V6_ACTION.png"))
    print("%s (%d x %d)" % (os.path.join(out, "V6_ACTION.png"), W, H))


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets", "packs", "synty", "v6_work", "tiles")
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "assets", "renders", "characters", "v6")
    os.makedirs(out, exist_ok=True)
    compare(src, out)
    action(src, out)


main()
