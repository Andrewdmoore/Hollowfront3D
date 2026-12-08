"""The v7 creator review sheet, from the tiles tools/v7_shots.gd renders.

    python tools/v7_sheet.py [<tile_dir>] [<out.png>]
    python tools/v7_sheet.py --stage2 [<tile_dir>] [<out.png>]
    python tools/v7_sheet.py --audit [<tile_dir>] [<out.png>]

V7_AUDIT.png (--audit; tiles: tools/v7_shots.gd bodies / motion / faces / attach / details / random / creator / starters /
families / npcs / o42 / crowds, and tools/hands_shots.gd hands audit): the character audit -- both body types still
and in motion (idle, walk, run, combat, seated), the creator's options, class starters, gear families, the named NPCs
of Ashfall and Outpost-42, guards and crowds, and the hands relaxed and round each weapon; the issues found are
listed at the foot (ISSUES below).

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
        label = label[:34]
        while len(label) > 4 and d.textlength(label, font=small) > im.width - 6:
            label = label[:-1]                      # (cut to the tile's width: small tiles' labels ran together)
        d.text((x + 4, y + im.height + 3), label, font=small, fill=INK)
        x += im.width + 8
        lh = max(lh, im.height)
    return y + lh + 40


## The audit's findings, printed at the foot of V7_AUDIT.png (kept in step with docs/V7_STAGE2.md "Audit").
ISSUES = [
    "FIXED  verify tool: seated shots sat the model backwards (the anchor was the model's root, which CharacterBuilder turns half round)",
    "OPEN   Frame A undersuit: forearm skin under the long sleeve pokes through at the inner elbow when it bends (Idle, Walk, Sit) -- the pack's Civilian mesh",
    "FIXED  Outpost-42's named NPCs and crowds all wore the suited aliens' head (o42_people.dress drew faces from npc_only, v7's only npc_only face); now human, about one in five alien",
    "OPEN   rifles are held one-handed at arm's length: aim (Idle_Gun_Pointing) and running fire (Run_Shoot) are pistol clips; no two-handed rifle pose",
    "NOTE   Outpost-42 crowds take the creator's full hair palette (pink, blue): loud beside Ashfall's hand-made roster -- a style call",
]


def audit(args):
    src = args[0] if len(args) > 0 else os.path.join(ROOT, "assets", "packs", "synty", "v7_work", "tiles")
    out = args[1] if len(args) > 1 else os.path.join(ROOT, "assets", "renders", "characters", "v7", "V7_AUDIT.png")
    g = lambda pat: sorted(glob.glob(os.path.join(src, pat)))
    body = (130, 110, 130, 70)
    head = (130, 230, 130, 250)
    small = font(16)
    states = ["idle", "walk", "run", "aim", "runfire", "slash", "sit"]
    st_lab = ["idle", "walk", "run", "combat: rifle aimed", "combat: running fire", "combat: blade swing", "seated (0.45 m)"]
    kinds = ["rifle", "pistol", "injector", "baton", "blade", "axe", "rod"]
    fams = ["scrap", "salvager", "frontier_guard", "cinder_rat", "kessler_containment", "brood_chitin", "scavenger", "trooper", "spacer"]
    hand = lambda b: [os.path.join(src, "hands", "audit", n + ".png") for n in ["relaxed_%s_Idle" % b, "relaxed_%s_Walk" % b] + ["grip_%s_%s" % (b, k) for k in kinds]]
    npcs = g("npcs/*.png")
    sections = [
        ("Body types", "the creator's default look per frame, front / side / back, Idle",
         tiles(g("bodies/masculine_*.png") + g("bodies/feminine_*.png"), body, 400)),
        ("Frame A in motion", "three-quarter view, the clip's pose at a fixed point",
         tiles([os.path.join(src, "motion", "m_%s.png" % n) for n in states], body, 400, st_lab)),
        ("Frame B in motion", "the same clips and points",
         tiles([os.path.join(src, "motion", "f_%s.png" % n) for n in states], body, 400, st_lab)),
        ("Hands, Frame A", "right hand relaxed (Idle, Walk) and round one weapon of each kind in its own clip",
         tiles(hand("m"), (0, 120, 0, 120), 300, ["relaxed (Idle)", "relaxed (Walk)"] + kinds)),
        ("Hands, Frame B", "the same",
         tiles(hand("f"), (0, 120, 0, 120), 300, ["relaxed (Idle)", "relaxed (Walk)"] + kinds)),
        ("Creator: faces", "every face type of both frames", tiles(g("faces/*.png"), head, 220)),
        ("Creator: hair and beards", "every hairstyle and beard the creator offers",
         tiles(g("attach/m_hair_*.png") + g("attach/m_facial_hair_*.png") + g("attach/f_hair_*.png"), head, 170)),
        ("Creator: face details", "scars, eyewear, face paint, piercings (shown bald)",
         tiles(g("details/m_*.png") + g("details/f_*.png"), head, 150)),
        ("Creator: 8 random characters", "the creator's Randomize, fixed seeds", tiles(g("random/*.png"), body, 380)),
        ("The creator", "BODY and HEAD tabs", tiles(g("creator/*.png"), (0, 0, 0, 0), 620)),
        ("Class starters", "Soldier, Operator, Corpsman on both frames", tiles(g("starters/*.png"), body, 400)),
        ("Gear families", "Field-Tested armour, both frames",
         tiles(sum([g("families/family_%s_*.png" % f) for f in fams], []), body, 330)),
        ("Ashfall's named NPCs", "the roster as the game builds it", tiles([n for n in npcs if not os.path.basename(n).startswith("Guard_")], body, 290)),
        ("Guards", "the roster's Guard_ sections", tiles([n for n in npcs if os.path.basename(n).startswith("Guard_")], body, 290)),
        ("Outpost-42's named NPCs", "every [O42_*] roster section as o42_people.gd dresses it, in its own idle", tiles(g("o42/*.png"), body, 270)),
        ("Outpost-42 crowds", "the walker pool as built: 6 security troopers, then citizens (Idle / Walk)", tiles(g("crowds/*.png"), body, 330)),
    ]
    sheet = Image.new("RGB", (W, 24000), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 14), "v7 character audit: bodies in motion, hands, the creator, starters, gear, NPCs, guards, crowds", font=font(40), fill=INK)
    y = 80
    for title, note, items in sections:
        if items:
            y = row(sheet, d, y, title, note, items, small)
    d.text((PAD, y), "Issues", font=font(30), fill=ACCENT)
    y += 44
    for line in ISSUES:
        d.text((PAD, y), line, font=font(20), fill=INK)
        y += 30
    sheet = sheet.crop((0, 0, W, y + 20))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, y + 20))


def main():
    args = sys.argv[1:]
    if "--audit" in args:
        return audit([a for a in args if a != "--audit"])
    if "--hands" in args:
        return hands([a for a in args if a != "--hands"])
    if "--slim" in args:
        return slim([a for a in args if a != "--slim"])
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


def slim(args):
    """SLIM_GEAR.png (--slim; tiles: tools/v7_shots.gd starters / families saved before the rebuild in <tiles>/slim_before,
    and starters / families / pack rendered after into <tiles>/slim_after_root): each class starter and gear family on
    both frames, before | after, next to the pack characters its pieces are cut from."""
    src = args[0] if len(args) > 0 else os.path.join(ROOT, "assets", "packs", "synty", "v7_work", "tiles")
    out = args[1] if len(args) > 1 else os.path.join(ROOT, "assets", "renders", "characters", "v7", "SLIM_GEAR.png")
    b = lambda n: os.path.join(src, "slim_before", n + ".png")
    a = lambda n: os.path.join(src, "slim_after_root", n + ".png")
    pk = lambda n: os.path.join(src, "slim_after_root", "pack", n + ".png")
    crop = (130, 110, 130, 70)
    small = font(16)
    # tile name, title, the pack characters (Frame A, Frame B) its torso / legs / feet are cut from
    sets = [
        ("starters/starter_soldier", "Recruit Fatigues (Soldier)", ["Soldier_Male_01", "Soldier_Female_01"]),
        ("starters/starter_operator", "Recon Rags (Operator)", ["Scavenger_01", "Scavenger_02"]),
        ("starters/starter_corpsman", "Field Scrubs (Corpsman)", ["Strider_Male_01", "Scavenger_03"]),
        ("families/family_scrap", "Scrap", ["Scavenger_01", "Scavenger_03"]),
        ("families/family_salvager", "Salvager", ["Strider_Male_01", "Scavenger_02"]),
        ("families/family_frontier_guard", "Frontier Guard", ["Soldier_Male_02", "Soldier_Female_01"]),
        ("families/family_cinder_rat", "Cinder Rat", ["Scavenger_01", "Scavenger_03"]),
        ("families/family_kessler_containment", "Kessler Containment", ["SpaceSuit_Male_01", "SpaceSuit_Female_01"]),
        ("families/family_brood_chitin", "Brood-Chitin", ["Soldier_Male_01", "Soldier_Female_01"]),
        ("families/family_scavenger", "Scavenger (pack family)", ["Scavenger_01", "Scavenger_02"]),
        ("families/family_trooper", "Trooper (pack family)", ["Soldier_Male_01", "Soldier_Female_01"]),
        ("families/family_spacer", "Spacer (pack family)", ["SpaceSuit_Male_01", "SpaceSuit_Female_01"]),
    ]
    sections = []
    for tile, title, packs in sets:
        names = [b(tile + "_m"), a(tile + "_m"), b(tile + "_f"), a(tile + "_f")] + [pk(p) for p in packs]
        labels = ["before, Frame A", "after, Frame A", "before, Frame B", "after, Frame B"] + ["pack %s" % p for p in packs]
        keep = [(n, l) for n, l in zip(names, labels) if os.path.exists(n)]
        sections.append((title, "Field-Tested where it is loot; before: v4 gear refitted over the undersuit | after: the pack's own cut, recoloured",
                         tiles([n for n, _ in keep], crop, 380, [l for _, l in keep])))
    sheet = Image.new("RGB", (W, 20000), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 14), "v7 slim gear: class starters and gear families, before | after, beside the pack characters they're cut from", font=font(40), fill=INK)
    y = 80
    for title, note, items in sections:
        y = row(sheet, d, y, title, note, items, small)
    sheet = sheet.crop((0, 0, W, y))
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, y))


def hands(args):
    """HANDS_PROPORTIONS.png (--hands; tiles: tools/hands_shots.gd body / hands, run as <tag> current before the fix and
    fixed after): the pack character as the FBX ships it | the game's v7 before | after, front and side at one scale,
    and the right hand relaxed and round each kind of weapon, before and after."""
    src = args[0] if len(args) > 0 else os.path.join(ROOT, "assets", "packs", "synty", "v7_work", "tiles", "hands")
    out = args[1] if len(args) > 1 else os.path.join(ROOT, "assets", "renders", "characters", "v7", "HANDS_PROPORTIONS.png")
    c = lambda n: os.path.join(src, "current", n + ".png")
    f = lambda n: os.path.join(src, "fixed", n + ".png")
    crop = (60, 60, 60, 60)
    small = font(16)
    sections = []
    for packs, body, who in [(["Male_01", "Scavenger_01"], "m", "Frame A"), (["Female_01"], "f", "Frame B")]:
        for view in ["front", "side"]:
            sections.append(("%s, %s" % (who, view),
                "the pack's %s as shipped (its own T-pose rest, untouched) | in-game v7 Idle before | after -- every figure 1.80 m, one camera" % " / ".join(packs),
                tiles([c("orig_%s_%s" % (p, view)) for p in packs] + [c("game_%s_Idle_%s" % (body, view)), f("game_%s_Idle_%s" % (body, view)),
                       c("game_%s_Idle_Neutral_%s" % (body, view)), f("game_%s_Idle_Neutral_%s" % (body, view))], crop, 560,
                      ["pack %s (rest)" % p for p in packs] + ["before: Idle", "after: Idle", "before: Idle_Neutral", "after: Idle_Neutral"])))
    kinds = ["rifle", "pistol", "injector", "baton", "blade", "axe", "rod"]
    for body, who in [("m", "Frame A"), ("f", "Frame B")]:
        names = ["relaxed_%s_Idle" % body, "relaxed_%s_Walk" % body] + ["grip_%s_%s" % (body, k) for k in kinds]
        labels = ["relaxed (Idle)", "relaxed (Walk)"] + ["%s" % k for k in kinds]
        sections.append(("%s hands, before" % who, "the shared clips' finger keys on the Synty hand; the v4 fist and grip offsets",
                         tiles([c(n) for n in names], (0, 120, 0, 120), 330, labels)))
        sections.append(("%s hands, after" % who, "the Synty relaxed hand baked into the clips; SyntyHands' fist; grips carried over to the Synty hand",
                         tiles([f(n) for n in names], (0, 120, 0, 120), 330, labels)))
    sheet = Image.new("RGB", (W, 16000), BG)
    d = ImageDraw.Draw(sheet)
    d.text((PAD, 14), "v7 hands + proportions: the pack's character | in-game before | after", font=font(40), fill=INK)
    y = 80
    for title, note, items in sections:
        y = row(sheet, d, y, title, note, items, small)
    sheet = sheet.crop((0, 0, W, y))
    sheet.save(out)
    print("%s (%d x %d)" % (out, W, y))


main()
