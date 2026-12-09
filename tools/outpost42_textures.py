"""Outpost-42's own textures (docs/OUTPOST42.md), drawn here with PIL -- no pack texture is used:
  assets/models/zones/outpost42/T_O42_Deck.png       deck plating, greyscale (tinted per floor material): 4 x 4 m
  assets/models/zones/outpost42/T_O42_Hull.png       wall panelling, greyscale (tinted per hull material): 4 x 4 m
  assets/models/zones/outpost42/T_O42_FacadeA.png    office / shop facade: 4 bays x 4 floors (12 x 14.4 m), lit windows
  assets/models/zones/outpost42/T_O42_FacadeB.png    apartment facade, warmer, more lit
  assets/models/zones/outpost42/T_O42_Screens.png    the screens' content: 4 x 12 cells of 512 x 288 (16:9)
  assets/models/zones/outpost42/screens.json         cell name -> index (tools/blender/o42_lib.py reads it)
Run: python tools/outpost42_textures.py   (before tools/blender/outpost42_city_build.py)"""
import json, math, os, random
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(REPO, "assets", "models", "zones", "outpost42")
FONTS = r"C:\Windows\Fonts"
rng = random.Random(42)


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, name), size)


F_HEAD = lambda s: font("bahnschrift.ttf", s)
F_MONO = lambda s: font("consolab.ttf", s)
F_BODY = lambda s: font("segoeuib.ttf", s)
CYAN, AMBER, MAGENTA, WHITE, RED, GREEN = (80, 220, 255), (255, 170, 60), (240, 80, 230), (235, 240, 245), (255, 70, 60), (90, 255, 140)


# ------------------------------------------------------------------ tiling materials
def deck():
    S = 512
    im = Image.new("L", (S, S), 200)
    d = ImageDraw.Draw(im)
    for i in range(2):
        for j in range(2):
            x0, y0 = i * S // 2, j * S // 2
            base = rng.randint(188, 214)
            d.rectangle([x0, y0, x0 + S // 2 - 1, y0 + S // 2 - 1], fill=base)
            d.line([x0 + 3, y0 + 3, x0 + S // 2 - 4, y0 + 3], fill=min(255, base + 22), width=3)
            d.line([x0 + 3, y0 + 3, x0 + 3, y0 + S // 2 - 4], fill=min(255, base + 22), width=3)
            for (cx, cy) in ((14, 14), (S // 2 - 15, 14), (14, S // 2 - 15), (S // 2 - 15, S // 2 - 15)):
                d.ellipse([x0 + cx - 4, y0 + cy - 4, x0 + cx + 4, y0 + cy + 4], fill=base - 60)
            if (i + j) % 2 == 0:                       # a fine anti-slip groove pattern on two of the four
                for k in range(40, S // 2 - 40, 16):
                    d.line([x0 + 40, y0 + k, x0 + S // 2 - 40, y0 + k], fill=base - 14, width=2)
    for k in (0, S // 2):
        d.line([k, 0, k, S], fill=70, width=5)
        d.line([0, k, S, k], fill=70, width=5)
    noise = Image.effect_noise((S, S), 10).filter(ImageFilter.GaussianBlur(1))
    im = Image.blend(im, noise, 0.08)
    im.convert("RGB").save(os.path.join(OUT, "T_O42_Deck.png"))


def hull():
    S = 512
    im = Image.new("L", (S, S), 205)
    d = ImageDraw.Draw(im)
    for i in range(4):
        x0 = i * S // 4
        base = rng.randint(196, 216)
        d.rectangle([x0, 0, x0 + S // 4 - 1, S], fill=base)
        d.line([x0 + 2, 0, x0 + 2, S], fill=min(255, base + 18), width=2)
        d.line([x0, 0, x0, S], fill=90, width=4)
    for y in (S // 2 - 18, S // 2 + 18):
        d.line([0, y, S, y], fill=120, width=3)
    d.rectangle([0, S // 2 - 15, S, S // 2 + 15], fill=170)
    for i in range(4):
        for y in (30, S - 30, S // 2 - 60, S // 2 + 60):
            d.ellipse([i * S // 4 + 16, y - 4, i * S // 4 + 24, y + 4], fill=110)
    im.convert("RGB").save(os.path.join(OUT, "T_O42_Hull.png"))


def facade(name, warm_share, cool_share, frame=(38, 42, 50), slab=(150, 152, 158), small=False, lit=None):
    S = 512
    im = Image.new("RGB", (S, S), frame)
    d = ImageDraw.Draw(im)
    bw, fh = S / 4, S / 4
    for f in range(4):
        y0 = f * fh
        d.rectangle([0, y0 + fh - 14, S, y0 + fh], fill=slab)             # the floor slab band
        for b in range(4):
            x0 = b * bw
            mx = 18 if small else 8
            r = rng.random()
            if lit and r < warm_share + cool_share:
                top = rng.choice(lit)
                bot = tuple(int(c * 0.6) for c in top)
            elif r < warm_share:
                top, bot = (255, 196, 120), (220, 140, 70)
            elif r < warm_share + cool_share:
                top, bot = (200, 230, 255), (120, 170, 220)
            else:
                top, bot = (26, 36, 52), (12, 16, 24)
            px0, py0, px1, py1 = x0 + mx, y0 + 16, x0 + bw - mx, y0 + fh - 22
            for yy in range(int(py0), int(py1)):
                t = (yy - py0) / max(1, py1 - py0)
                c = tuple(int(top[k] * (1 - t) + bot[k] * t) for k in range(3))
                d.line([px0, yy, px1, yy], fill=c)
            if r < warm_share + cool_share:                                  # blinds, a plant, a figure: life inside
                kind = rng.random()
                if kind < 0.3:
                    for yy in range(int(py0) + 4, int(py0) + 26, 5):
                        d.line([px0, yy, px1, yy], fill=tuple(int(c * 0.75) for c in top), width=2)
                elif kind < 0.5:
                    cx = rng.uniform(px0 + 15, px1 - 15)
                    d.ellipse([cx - 9, py1 - 52, cx + 9, py1 - 34], fill=(40, 30, 30))
                    d.rectangle([cx - 12, py1 - 34, cx + 12, py1], fill=(40, 30, 30))
                elif kind < 0.65:
                    cx = rng.uniform(px0 + 15, px1 - 15)
                    d.ellipse([cx - 14, py1 - 30, cx + 14, py1 - 2], fill=(40, 90, 40))
            else:
                d.line([px0 + 6, py1 - 8, px1 - 30, py0 + 6], fill=(60, 80, 100), width=3)   # a reflection
            d.line([(px0 + px1) / 2, py0, (px0 + px1) / 2, py1], fill=frame, width=4)        # the mullion
            if small:
                d.rectangle([px0 - 4, py1, px1 + 4, py1 + 6], fill=(90, 92, 98))           # sill
    im.save(os.path.join(OUT, name))


# ------------------------------------------------------------------ screens
CW, CH, COLS = 512, 288, 4
CELLS = []


def cell(name):
    def deco(fn):
        CELLS.append((name, fn))
        return fn
    return deco


def frame(d, col, title=None, bg=(8, 14, 24)):
    d.rectangle([0, 0, CW, CH], fill=bg)
    for y in range(0, CH, 4):                                    # scanlines
        d.line([0, y, CW, y], fill=tuple(min(255, c + 6) for c in bg))
    d.rectangle([2, 2, CW - 3, CH - 3], outline=col, width=3)
    if title:
        d.rectangle([2, 2, CW - 3, 44], fill=tuple(int(c * 0.35) for c in col))
        d.text((16, 8), title, font=F_HEAD(28), fill=col)


def fit(d, xy, text, name, size, maxw, col):
    """Text at xy, its font shrunk until it fits maxw pixels."""
    while size > 10 and d.textlength(text, font=font(name, size)) > maxw:
        size -= 1
    d.text(xy, text, font=font(name, size), fill=col)


def center(d, y, text, f, col):
    w = d.textlength(text, font=f)
    d.text(((CW - w) / 2, y), text, font=f, fill=col)


def logo(d, cx, cy, r, col):
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=max(2, r // 8))
    d.ellipse([cx - r * 0.45, cy - r * 0.45, cx + r * 0.45, cy + r * 0.45], outline=col, width=max(2, r // 10))
    d.line([cx - r * 1.3, cy, cx + r * 1.3, cy], fill=col, width=max(2, r // 10))
    d.line([cx, cy - r * 1.15, cx, cy - r * 0.45], fill=col, width=max(2, r // 10))


def kessler(d, cx, cy, r, col):
    pts = [(cx, cy - r), (cx + r * 0.87, cy + r * 0.5), (cx - r * 0.87, cy + r * 0.5)]
    d.polygon(pts, outline=col, width=max(3, r // 7))
    d.line([cx, cy - r * 0.3, cx, cy + r * 0.5], fill=col, width=max(3, r // 7))
    d.line([cx - r * 0.35, cy + r * 0.05, cx + r * 0.35, cy + r * 0.05], fill=col, width=max(3, r // 7))


def board(d, title, rows, col):
    frame(d, col, title)
    d.text((16, 52), "FLIGHT   FROM / TO          GATE  STATUS", font=F_MONO(18), fill=(150, 170, 190))
    for i, (a, b, c, s, sc) in enumerate(rows):
        y = 80 + i * 32
        d.text((16, y), "%-8s %-18s %-5s" % (a, b, c), font=F_MONO(20), fill=WHITE)
        d.text((400, y), s, font=F_MONO(20), fill=sc)


@cell("arrivals")
def _(d):
    board(d, "ARRIVALS", [("AF-001", "ASHFALL STATION", "PAD", "LANDED", GREEN), ("KD-114", "DEEPWORKS RIG 7", "B2", "ON TIME", CYAN),
                          ("FR-208", "VESTA BELT", "B1", "DELAYED", AMBER), ("CR-033", "OUTER RELAY", "B3", "ON TIME", CYAN),
                          ("KD-402", "KESSLER PRIME", "B2", "EN ROUTE", CYAN), ("HL-090", "CERES YARDS", "B1", "HOLDING", AMBER)], CYAN)


@cell("departures")
def _(d):
    board(d, "DEPARTURES", [("AF-002", "ASHFALL STATION", "PAD", "BOARDING", GREEN), ("KD-115", "DEEPWORKS RIG 7", "B2", "ON TIME", CYAN),
                            ("FR-209", "VESTA BELT", "B1", "ON TIME", CYAN), ("XX-???", "OTHER WORLDS", "G1", "SOON", MAGENTA),
                            ("XX-???", "OTHER WORLDS", "G2", "SOON", MAGENTA), ("HL-091", "CERES YARDS", "B1", "CANCELLED", RED)], AMBER)


@cell("logo")
def _(d):
    frame(d, CYAN, bg=(6, 12, 22))
    logo(d, 120, 144, 70, CYAN)
    fit(d, (215, 92), "OUTPOST-42", "bahnschrift.ttf", 58, 280, WHITE)
    fit(d, (218, 160), "ORBITAL CAPITAL - ASHFALL SYSTEM", "bahnschrift.ttf", 20, 280, CYAN)


@cell("welcome")
def _(d):
    frame(d, AMBER, bg=(18, 10, 6))
    center(d, 40, "WELCOME TO", F_HEAD(34), AMBER)
    center(d, 86, "OUTPOST-42", F_HEAD(72), WHITE)
    center(d, 180, "SANCTUARY ZONE - WEAPONS STAY HOLSTERED", F_HEAD(22), AMBER)
    center(d, 216, "CUSTOMS AHEAD  >>  CITY  >>  TRAM", F_HEAD(22), CYAN)


for nm, line1, line2 in (("kessler_dig", "WE DIG DEEP", "SO THE STARS STAY WITHIN REACH"),
                         ("kessler_prosper", "PROSPERITY", "THROUGH INDUSTRY"),
                         ("kessler_loyal", "LOYALTY", "IS ALWAYS REWARDED"),
                         ("kessler_ashfall", "ASHFALL ENDURES", "THANK YOU, DEFENDERS")):
    def _mk(nm=nm, line1=line1, line2=line2):
        @cell(nm)
        def _(d):
            frame(d, AMBER, bg=(24, 18, 8))
            kessler(d, 90, 150, 60, AMBER)
            fit(d, (180, 60), line1, "bahnschrift.ttf", 50, 310, WHITE)
            fit(d, (182, 130), line2, "bahnschrift.ttf", 30, 310, AMBER)
            d.text((182, 222), "KESSLER DEEPWORKS", font=F_HEAD(22), fill=(200, 150, 80))
    _mk()


ADS = [("ad_novabrew", "NOVABREW", "COFFEE AS DARK AS SPACE", (40, 20, 10), AMBER),
       ("ad_noodles", "ORBITAL NOODLES", "HOT. FAST. ZERO-G SAFE.", (40, 8, 8), RED),
       ("ad_starlane", "STARLANE TRAVEL", "THE OUTER WORLDS AWAIT", (6, 10, 40), CYAN),
       ("ad_halo", "HALO FITNESS", "STAY STRONG AT 1.0 G", (8, 30, 12), GREEN),
       ("ad_deepcore", "DEEPCORE ENERGY", "MINED FOR YOUR MIND", (30, 6, 34), MAGENTA),
       ("ad_lumen", "LUMEN RESIDENCES", "A HOME WITH A VIEW OF ASHFALL", (20, 22, 30), WHITE)]
for nm, title, tag, bg, col in ADS:
    def _mk(nm=nm, title=title, tag=tag, bg=bg, col=col):
        @cell(nm)
        def _(d):
            frame(d, col, bg=bg)
            for i in range(9):
                d.ellipse([360 + i * 6, 40 + i * 6, 500 - i * 6, 180 - i * 6], outline=tuple(int(c * (0.3 + i * 0.07)) for c in col), width=3)
            fit(d, (24, 70), title, "bahnschrift.ttf", 46, 330, WHITE)
            d.text((26, 140), tag, font=F_HEAD(22), fill=col)
            d.text((26, 228), "AVAILABLE ON THE COMMERCE RING", font=F_BODY(16), fill=(180, 180, 190))
    _mk()


@cell("ad_eventhorizon")
def _(d):
    frame(d, MAGENTA, bg=(20, 4, 24))
    d.ellipse([340, 50, 480, 190], fill=(0, 0, 0), outline=MAGENTA, width=6)
    d.ellipse([320, 108, 500, 132], outline=CYAN, width=3)
    d.text((24, 50), "THE EVENT", font=F_HEAD(46), fill=WHITE)
    d.text((24, 104), "HORIZON", font=F_HEAD(46), fill=WHITE)
    d.text((26, 170), "LIVE MUSIC TONIGHT", font=F_HEAD(26), fill=MAGENTA)
    d.text((26, 214), "LEISURE DECK  -  TRAM STOP 5", font=F_BODY(18), fill=CYAN)


@cell("ad_gambit")
def _(d):
    frame(d, CYAN, bg=(6, 18, 22))
    for i in range(8):
        for j in range(4):
            if (i + j) % 2:
                d.rectangle([330 + i * 20, 60 + j * 20, 350 + i * 20, 80 + j * 20], fill=CYAN)
    d.text((24, 60), "THE GAMBIT", font=F_HEAD(44), fill=WHITE)
    d.text((24, 112), "LOUNGE", font=F_HEAD(44), fill=WHITE)
    d.text((26, 180), "CHESS - HOLO-CARDS - ARCADE", font=F_HEAD(22), fill=CYAN)


@cell("district_map")
def _(d):
    frame(d, CYAN, "CITY DIRECTORY", bg=(6, 10, 18))
    mp = os.path.join(REPO, "assets", "renders", "outpost42", "00_overview_map.png")
    if os.path.exists(mp):
        m = Image.open(mp).convert("RGB")
        m = m.crop((int(m.width * 0.08), int(m.height * 0.1), int(m.width * 0.92), int(m.height * 0.97))).resize((228, 228))
        d._image.paste(m, (16, 52))
    for i, t in enumerate(("1 ARRIVAL DOCKS", "2 GRAND CONCOURSE", "3 COMMERCE RING", "4 ACADEMY WING", "5 LEISURE DECK",
                           "6 KESSLER SPIRE", "7 RESIDENTIAL RING", "8 CIVIC QUARTER", "  YOU ARE HERE: *")):
        d.text((258, 54 + i * 25), t, font=F_HEAD(18), fill=WHITE if i < 8 else AMBER)


@cell("tram_map")
def _(d):
    frame(d, CYAN, "MAGLEV - RING LINE", bg=(6, 10, 18))
    cx, cy, r = 140, 166, 92
    d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=CYAN, width=6)
    names = ["DOCKS", "COMMERCE", "SPIRE GATE", "ACADEMY", "LEISURE", "RESIDENTIAL", "HOMESTEAD", "CIVIC"]
    for i, n in enumerate(names):
        a = math.radians(90 - i * 45)
        x, y = cx + r * math.cos(a), cy - r * math.sin(a)
        d.ellipse([x - 9, y - 9, x + 9, y + 9], fill=WHITE, outline=CYAN, width=3)
        d.text((280, 50 + i * 25), "%d  %s" % (i + 1, n), font=F_HEAD(18), fill=WHITE)
    d.text((420, 52), "EVERY 90 S", font=F_HEAD(14), fill=AMBER)


WARN = [("warn_gravity", "ARTIFICIAL GRAVITY", "1.00 G  -  STABLE", AMBER), ("warn_atmos", "ATMOSPHERE", "101.3 kPa  -  NOMINAL", GREEN),
        ("warn_airlock", "AIRLOCK", "CYCLE BEFORE ENTRY", RED), ("warn_shield", "SHIELD BOUNDARY", "DO NOT CROSS - VACUUM BEYOND", CYAN),
        ("warn_traffic", "CAUTION", "SHIP TRAFFIC - KEEP TO WALKWAYS", AMBER), ("warn_security", "STATION SECURITY", "REPORT SUSPICIOUS ACTIVITY", RED)]
for nm, t1, t2, col in WARN:
    def _mk(nm=nm, t1=t1, t2=t2, col=col):
        @cell(nm)
        def _(d):
            frame(d, col, bg=(14, 12, 8))
            for i in range(0, CW + 60, 40):                              # hazard chevrons, top and bottom
                d.polygon([(i, 0), (i + 20, 0), (i - 10, 30), (i - 30, 30)], fill=col)
                d.polygon([(i, CH - 30), (i + 20, CH - 30), (i - 10, CH), (i - 30, CH)], fill=col)
            d.polygon([(70, 90), (120, 180), (20, 180)], outline=col, width=6)
            d.text((63, 118), "!", font=F_HEAD(50), fill=col)
            fit(d, (150, 92), t1, "bahnschrift.ttf", 40, 340, WHITE)
            fit(d, (152, 146), t2, "bahnschrift.ttf", 22, 340, col)
    _mk()


@cell("customs")
def _(d):
    frame(d, CYAN, "CUSTOMS & IMMIGRATION")
    for i, t in enumerate(("1. HAVE YOUR TRANSIT PAPERS READY", "2. STEP THROUGH THE SCANNER", "3. DECLARE SALVAGE AND SPECIMENS",
                           "4. WEAPONS STAY HOLSTERED", "   WELCOME, VISITOR FROM ASHFALL")):
        d.text((24, 64 + i * 40), t, font=F_HEAD(22), fill=WHITE if i < 4 else AMBER)


for n in (1, 2, 3):
    def _mk(n=n):
        @cell("bay_%d" % n)
        def _(d):
            frame(d, AMBER, bg=(16, 12, 6))
            d.text((30, 40), "BAY", font=F_HEAD(70), fill=AMBER)
            d.text((200, 10), str(n), font=F_HEAD(220), fill=WHITE)
            d.text((32, 220), ("HEAVY FREIGHT", "SHUTTLE / TRANSPORT", "COURIER")[n - 1], font=F_HEAD(24), fill=AMBER)
    _mk()


@cell("control_radar")
def _(d):
    frame(d, GREEN, "APPROACH CONTROL", bg=(4, 14, 8))
    cx, cy = 150, 166
    for r in (30, 60, 90, 115):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(30, 120, 60), width=2)
    d.line([cx, cy, cx + 100, cy - 60], fill=GREEN, width=3)
    for (x, y) in ((cx + 40, cy - 70), (cx - 80, cy + 20), (cx + 70, cy + 50), (cx - 20, cy - 95)):
        d.rectangle([x - 4, y - 4, x + 4, y + 4], fill=AMBER)
    for i, t in enumerate(("KD-114  VECTOR 042  ON GLIDE", "CR-033  HOLD AT BEACON 3", "HL-090  CLEARED BAY 1", "SHIELD  98%  STABLE")):
        fit(d, (290, 70 + i * 40), t, "consolab.ttf", 15, 210, GREEN if i < 3 else CYAN)


@cell("control_status")
def _(d):
    frame(d, CYAN, "BAY STATUS")
    for i, (b, s, col, pct) in enumerate((("BAY 1", "FUELLING", AMBER, 0.62), ("BAY 2", "UNLOADING", CYAN, 0.35), ("BAY 3", "READY", GREEN, 1.0),
                                          ("PAD", "AF-001 LANDED", GREEN, 1.0), ("SHIELD", "98%", CYAN, 0.98))):
        y = 60 + i * 44
        d.text((20, y), b, font=F_HEAD(22), fill=WHITE)
        d.rectangle([120, y + 4, 380, y + 26], outline=(70, 90, 110), width=2)
        d.rectangle([122, y + 6, 122 + int(256 * pct), y + 24], fill=col)
        fit(d, (392, y + 2), s, "consolab.ttf", 15, 112, col)


@cell("news")
def _(d):
    frame(d, AMBER, "STATION NEWS")
    for i, t in enumerate(("ASHFALL SAVED: DEFENDERS TO BE HONOURED", "KESSLER SHARES UP 4% ON DEEPWORKS NEWS", "TRAM RING LINE: ALL STATIONS OPEN",
                           "ARBORETUM POND RESTOCKED - FISH BITING", "EVENT HORIZON: A NEW ACT THIS CYCLE")):
        d.text((20, 62 + i * 42), "> " + t, font=F_HEAD(19), fill=WHITE if i else AMBER)


def shop(d, wall, items, light):
    d.rectangle([0, 0, CW, CH], fill=wall)
    for y in range(0, CH, 2):                                       # warm light falling off from the top
        t = y / CH
        d.line([0, y, CW, y], fill=tuple(int(wall[k] * (1.25 - 0.5 * t)) for k in range(3)))
    for s, sy in enumerate((70, 150)):
        d.rectangle([20, sy, CW - 20, sy + 8], fill=(70, 60, 50))
        x = 30
        while x < CW - 40:
            w = rng.randint(18, 40)
            h = rng.randint(24, 60)
            d.rectangle([x, sy - h, x + w, sy], fill=rng.choice(items))
            x += w + rng.randint(4, 12)
    d.rectangle([60, 200, CW - 60, CH], fill=(60, 44, 30))           # the counter
    d.rectangle([60, 196, CW - 60, 204], fill=light)
    for x in (120, CW - 120):                                       # a figure behind it
        if rng.random() < 0.6:
            d.ellipse([x - 14, 150, x + 14, 178], fill=(50, 36, 30))
            d.rectangle([x - 20, 178, x + 20, 200], fill=(50, 36, 30))


for nm, wall, items, light in (("shop_armor", (110, 80, 60), [(90, 100, 110), (140, 120, 90), (60, 70, 80), (150, 60, 40)], AMBER),
                               ("shop_goods", (120, 96, 70), [(200, 60, 50), (60, 140, 200), (230, 200, 80), (80, 170, 90), (220, 220, 220)], AMBER),
                               ("shop_food", (130, 80, 50), [(220, 160, 60), (200, 80, 40), (240, 220, 160), (120, 160, 60)], (255, 200, 120)),
                               ("shop_tech", (50, 70, 100), [(80, 200, 255), (40, 50, 60), (200, 220, 230), (240, 80, 230)], CYAN)):
    def _mk(nm=nm, wall=wall, items=items, light=light):
        @cell(nm)
        def _(d):
            shop(d, wall, items, light)
    _mk()

for n, (bg, col, title) in enumerate((((4, 4, 30), MAGENTA, "VOID RACER"), ((0, 20, 0), GREEN, "ROCK HOPPER"), ((30, 6, 0), AMBER, "DEEP DRILL"))):
    def _mk(n=n, bg=bg, col=col, title=title):
        @cell("arcade_%d" % (n + 1))
        def _(d):
            d.rectangle([0, 0, CW, CH], fill=bg)
            for i in range(30):
                x, y = rng.randint(0, CW), rng.randint(0, CH)
                d.point((x, y), fill=WHITE)
            for i in range(6):
                x, y = rng.randint(40, CW - 60), rng.randint(70, CH - 40)
                d.rectangle([x, y, x + 24, y + 14], fill=col)
            d.polygon([(250, 250), (270, 210), (290, 250)], fill=CYAN)
            center(d, 16, title, F_HEAD(40), col)
            d.text((16, 250), "SCORE 004210", font=F_MONO(18), fill=WHITE)
            d.text((380, 250), "INSERT CREDIT", font=F_MONO(14), fill=col)
    _mk()


def menu(name, title, items, col, bg=(14, 10, 6)):
    @cell(name)
    def _(d):
        frame(d, col, title, bg=bg)
        for i, (a, p) in enumerate(items):
            y = 60 + i * 36
            d.text((24, y), a, font=F_HEAD(22), fill=WHITE)
            d.text((400, y), p, font=F_MONO(20), fill=col)


menu("bar_menu", "THE EVENT HORIZON", [("SINGULARITY SOUR", "12c"), ("ASHFALL DUST ALE", "6c"), ("RED GIANT", "9c"), ("COLD VACUUM", "8c"),
                                       ("KESSLER RESERVE", "40c"), ("SPORELEAF TEA", "4c")], MAGENTA, (18, 4, 22))
menu("shop_weapons_menu", "KESSLER ARMS EXCHANGE", [("SIDEARMS", "IN STOCK"), ("RIFLES", "IN STOCK"), ("MELEE", "IN STOCK"),
                                                    ("SCOPES & MODS", "NEW"), ("AMMUNITION", "BULK")], AMBER)
menu("shop_armor_menu", "AEGIS OUTFITTERS", [("FIELD JACKETS", "NEW"), ("PLATE CARRIERS", "IN STOCK"), ("HELMETS", "IN STOCK"),
                                             ("GLOVES & BOOTS", "SALE"), ("REPAIRS", "FAST")], CYAN)
menu("shop_food_menu", "STARLIGHT PROVISIONS", [("FIELD RATIONS", "3c"), ("MEDKITS", "15c"), ("STIM PACKS", "22c"), ("FRESH BREAD", "2c"),
                                                ("HYDROPONIC GREENS", "4c")], GREEN, (6, 16, 8))
menu("academy_notice", "ACADEMY WING - NOTICES", [("SOLDIER DRILL", "0600"), ("FIELD MEDICINE 101", "0900"), ("RANGE QUALIFIERS", "1300"),
                                                  ("GUILD OPEN DAY", "1600")], CYAN)
menu("civic_notice", "STATION COUNCIL", [("PERMITS & LICENCES", "HALL 2"), ("HOUSING REGISTRY", "SOON"), ("EMBASSY ENQUIRIES", "HALL 3"),
                                         ("LOST & FOUND", "SEC HQ")], AMBER)
menu("residential_notice", "RESIDENTS' BOARD", [("QUIET HOURS", "2200-0600"), ("PARK CLEAN-UP", "DAY 3"), ("ROOFTOP GARDEN", "OPEN"),
                                                ("NEW PLOTS - TERRACES", "SOON")], GREEN, (6, 14, 8))


@cell("backwash")
def _(d):
    d.rectangle([0, 0, CW, CH], fill=(30, 26, 20))
    for i in range(400):
        x, y = rng.randint(0, CW), rng.randint(0, CH)
        d.point((x, y), fill=(50, 44, 34))
    d.text((40, 60), "THE BACKWASH", font=F_HEAD(60), fill=(255, 140, 40))
    d.text((44, 140), "NO NAMES. NO KESSLER.", font=F_HEAD(28), fill=(220, 220, 200))
    d.text((44, 190), "--->", font=F_HEAD(50), fill=(255, 60, 40))


@cell("medbay")
def _(d):
    frame(d, GREEN, bg=(6, 18, 12))
    d.rectangle([60, 90, 160, 120], fill=GREEN)
    d.rectangle([95, 55, 125, 155], fill=GREEN)
    d.text((200, 70), "MED BAY", font=F_HEAD(56), fill=WHITE)
    d.text((202, 140), "TRIAGE - WALK-INS WELCOME", font=F_HEAD(20), fill=GREEN)


@cell("ceremony")
def _(d):
    frame(d, AMBER, bg=(20, 12, 4))
    logo(d, 256, 110, 62, AMBER)
    center(d, 186, "HEROES OF ASHFALL", F_HEAD(40), WHITE)
    center(d, 236, "OUTPOST-42 HONOURS ITS DEFENDERS", F_HEAD(20), AMBER)


@cell("spire_gate")
def _(d):
    frame(d, RED, bg=(20, 6, 6))
    kessler(d, 90, 150, 60, (255, 120, 80))
    d.text((180, 70), "RESTRICTED", font=F_HEAD(48), fill=WHITE)
    d.text((182, 140), "KESSLER EXECUTIVE LEVEL", font=F_HEAD(22), fill=(255, 120, 80))
    d.text((182, 190), "AUTHORIZED PERSONNEL ONLY", font=F_HEAD(20), fill=RED)


@cell("karaoke_lyrics")
def _(d):
    # Starlight Karaoke's screen (outpost42_qol.py): the song, its lyric line lit as it's sung
    frame(d, VIOLET if "VIOLET" in globals() else (170, 80, 255), bg=(14, 6, 26))
    d.text((24, 22), "STARLIGHT KARAOKE", font=F_HEAD(26), fill=(255, 60, 170))
    d.text((24, 58), "NOW SINGING: \"UP THE WELL\"", font=F_HEAD(18), fill=CYAN)
    lines = [("Ash on the wind and a light in the hold,", (120, 110, 150)), ("we climbed up the Well when the", WHITE),
             ("night ran cold --", (255, 200, 90)), ("and the stars said: stay.", (120, 110, 150))]
    for i, (t, col) in enumerate(lines):
        d.text((40, 110 + i * 38), t, font=F_HEAD(24), fill=col)
    d.rectangle([40, 250, 40 + 300, 258], fill=(255, 60, 170))
    d.rectangle([340, 250, 472, 258], fill=(60, 40, 80))


@cell("diner_menu")
def _(d):
    # The Retro Diner's menu board (outpost42_qol.py)
    frame(d, RED, bg=(24, 8, 8))
    d.text((24, 20), "THE RETRO DINER", font=F_HEAD(30), fill=(255, 90, 80))
    d.text((24, 60), "ALL-CYCLE BREAKFAST  -  SINCE BEFORE THE WELL", font=F_HEAD(14), fill=(255, 200, 120))
    for i, (it, pr) in enumerate((("ASTRO BURGER", "6c"), ("COMET FRIES", "3c"), ("NEBULA SHAKE", "4c"), ("STARLIGHT TEA", "2c"),
                                  ("RATION PACK (DON'T)", "3c"))):
        d.text((40, 100 + i * 34), it, font=F_HEAD(22), fill=WHITE)
        d.text((420, 100 + i * 34), pr, font=F_HEAD(22), fill=(255, 200, 90))


# ------------------------------------------------------------------ neon (stage 1c): glowing signs on transparency
PINK, VIOLET, LIME, ORANGE, ICE = (255, 60, 170), (170, 80, 255), (150, 255, 90), (255, 130, 30), (170, 220, 255)
NEON_H = [  # name, text, colour, font -- every brand Outpost-42's own
    ("noodles", "NOODLES", PINK, "agencyb"), ("ramen", "RAMEN 24/7", AMBER, "agencyb"), ("open", "OPEN", RED, "bahnschrift"),
    ("bar", "BAR", PINK, "agencyb"), ("hotel", "HOTEL", CYAN, "agencyb"), ("cyberware", "CYBERWARE", CYAN, "bahnschrift"),
    ("implants", "IMPLANTS", VIOLET, "bahnschrift"), ("pawn", "PAWN & LOAN", AMBER, "bahnschrift"), ("dumplings", "DUMPLINGS", ORANGE, "agencyb"),
    ("tattoo", "INK & CHROME", PINK, "agencyb"), ("karaoke", "KARAOKE", VIOLET, "agencyb"), ("diner", "RETRO DINER", RED, "agencyb"),
    ("lucky", "LUCKY STAR", AMBER, "agencyb"), ("zerog", "ZERO-G CLUB", CYAN, "agencyb"), ("pixel", "PIXEL DEN", LIME, "consolab"),
    ("void", "VOID LOUNGE", VIOLET, "agencyb"), ("repairs", "REPAIRS", CYAN, "bahnschrift"), ("clinic", "CLINIC", LIME, "bahnschrift"),
    ("drinks", "DRINKS", PINK, "agencyb"), ("arcade", "ARCADE", MAGENTA, "agencyb"), ("eventhorizon", "EVENT HORIZON", MAGENTA, "agencyb"),
    ("gambit", "GAMBIT", CYAN, "agencyb"), ("backwash", "BACKWASH", RED, "agencyb"), ("synthsake", "SYNTH-SAKE", PINK, "agencyb"),
    ("noodlebar", "SLURP STATION", ORANGE, "agencyb"), ("rooms", "ROOMS", ORANGE, "bahnschrift"), ("credits", "CREDITS EXCHANGED", LIME, "bahnschrift"),
    ("arrivals", "ARRIVALS", CYAN, "bahnschrift"), ("outpost", "OUTPOST-42", ICE, "bahnschrift"), ("kessler", "KESSLER", ICE, "bahnschrift"),
    ("security", "SECURITY", ICE, "bahnschrift"), ("council", "COUNCIL", ICE, "bahnschrift"),
]
# after the two holo-logos (cells 34, 35: the cells before them keep their places): the closed fronts' signs (outpost42_qol.py)
NEON_H_LATE = [("closed", "CLOSED", RED, "bahnschrift"), ("private", "PRIVATE", ORANGE, "bahnschrift")]
NEON_V = [("v_ramen", "RAMEN", AMBER), ("v_hotel", "HOTEL", CYAN), ("v_bar", "BAR", PINK), ("v_noodle", "NOODLE", PINK),
          ("v_clinic", "CLINIC", LIME), ("v_chrome", "CHROME", VIOLET), ("v_lucky", "LUCKY", AMBER), ("v_open", "OPEN", RED),
          ("v_dive", "DIVE", MAGENTA), ("v_sake", "SAKE", ORANGE), ("v_pawn", "PAWN", AMBER), ("v_club", "CLUB", CYAN)]


def glow_text(size, draw_fn, col):
    """A neon element: its glow (blurred, wide) under its tube (bright core) -> RGBA."""
    w, h = size
    tube = Image.new("L", (w, h), 0)
    draw_fn(ImageDraw.Draw(tube))
    halo = tube.filter(ImageFilter.GaussianBlur(9))
    halo2 = tube.filter(ImageFilter.GaussianBlur(3))
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = out.load()
    t, a1, a2 = tube.load(), halo.load(), halo2.load()
    for y in range(h):
        for x in range(w):
            g = min(255, int(a1[x, y] * 1.6 + a2[x, y] * 0.8))
            core = t[x, y] / 255.0
            if g == 0 and core == 0:
                continue
            r = int(col[0] * (1 - core) + 255 * core * 0.85 + col[0] * core * 0.15)
            gg = int(col[1] * (1 - core) + 255 * core * 0.85 + col[1] * core * 0.15)
            b = int(col[2] * (1 - core) + 255 * core * 0.85 + col[2] * core * 0.15)
            px[x, y] = (r, gg, b, max(g, int(core * 255)))
    return out


def neon():
    NW, NH, NC = 512, 192, 4
    rows = math.ceil((len(NEON_H) + 2 + len(NEON_H_LATE)) / NC)
    atlas = Image.new("RGBA", (NW * NC, NH * rows), (0, 0, 0, 0))
    index = {}
    for i, (name, text, col, fnt) in enumerate(NEON_H):
        fname = {"agencyb": "AGENCYB.TTF", "bahnschrift": "bahnschrift.ttf", "consolab": "consolab.ttf"}[fnt]

        def draw(d, text=text, fname=fname):
            size = 120
            while size > 20 and d.textlength(text, font=font(fname, size)) > NW - 60:
                size -= 4
            f = font(fname, size)
            tw = d.textlength(text, font=f)
            d.text(((NW - tw) / 2, (NH - size * 1.15) / 2), text, font=f, fill=255)
            d.rounded_rectangle([12, 12, NW - 12, NH - 12], radius=22, outline=170, width=5)    # the sign's tube border
        atlas.alpha_composite(glow_text((NW, NH), draw, col), ((i % NC) * NW, (i // NC) * NH))
        index[name] = i
    # the holo-logos: Kessler's triangle, Outpost-42's ring
    for j, (name, col, fn) in enumerate((("logo_kessler", ICE, kessler), ("logo_outpost", CYAN, logo))):
        i = len(NEON_H) + j

        def draw(d, fn=fn):
            fn(d, NW // 2, NH // 2 + (8 if fn is kessler else 0), 70, 255)
        atlas.alpha_composite(glow_text((NW, NH), draw, col), ((i % NC) * NW, (i // NC) * NH))
        index[name] = i
    for j, (name, text, col, fnt) in enumerate(NEON_H_LATE):
        i = len(NEON_H) + 2 + j
        fname = {"agencyb": "AGENCYB.TTF", "bahnschrift": "bahnschrift.ttf", "consolab": "consolab.ttf"}[fnt]

        def draw(d, text=text, fname=fname):
            size = 120
            while size > 20 and d.textlength(text, font=font(fname, size)) > NW - 60:
                size -= 4
            f = font(fname, size)
            tw = d.textlength(text, font=f)
            d.text(((NW - tw) / 2, (NH - size * 1.15) / 2), text, font=f, fill=255)
            d.rounded_rectangle([12, 12, NW - 12, NH - 12], radius=22, outline=170, width=5)
        atlas.alpha_composite(glow_text((NW, NH), draw, col), ((i % NC) * NW, (i // NC) * NH))
        index[name] = i
    atlas.save(os.path.join(OUT, "T_O42_Neon.png"))
    # vertical signs: letters stacked, 8 per row of 128 x 512
    VW, VH, VC = 128, 512, 6
    vrows = math.ceil(len(NEON_V) / VC)
    vat = Image.new("RGBA", (VW * VC, VH * vrows), (0, 0, 0, 0))
    vindex = {}
    for i, (name, text, col) in enumerate(NEON_V):
        def draw(d, text=text):
            n = len(text)
            step = (VH - 40) / n
            f = font("bahnschrift.ttf", int(min(84, step * 0.9)))
            for k, ch in enumerate(text):
                tw = d.textlength(ch, font=f)
                d.text(((VW - tw) / 2, 20 + k * step), ch, font=f, fill=255)
            d.rounded_rectangle([8, 8, VW - 8, VH - 8], radius=16, outline=170, width=4)
        vat.alpha_composite(glow_text((VW, VH), draw, col), ((i % VC) * VW, (i // VC) * VH))
        vindex[name] = i
    vat.save(os.path.join(OUT, "T_O42_NeonV.png"))
    with open(os.path.join(OUT, "neon.json"), "w") as f:
        json.dump({"h": {"cols": NC, "rows": rows, "cells": index}, "v": {"cols": VC, "rows": vrows, "cells": vindex}}, f, indent=1)
    print("neon: %d horizontal, %d vertical" % (len(index), len(vindex)))


def screens():
    rows = math.ceil(len(CELLS) / COLS)
    atlas = Image.new("RGB", (CW * COLS, CH * rows), (0, 0, 0))
    index = {}
    for i, (name, fn) in enumerate(CELLS):
        im = Image.new("RGB", (CW, CH), (0, 0, 0))
        d = ImageDraw.Draw(im)
        d._image = im
        fn(d)
        atlas.paste(im, ((i % COLS) * CW, (i // COLS) * CH))
        index[name] = i
    atlas.save(os.path.join(OUT, "T_O42_Screens.png"))
    with open(os.path.join(OUT, "screens.json"), "w") as f:
        json.dump({"cols": COLS, "rows": rows, "cells": index}, f, indent=1)
    print("screens: %d cells, %d x %d" % (len(CELLS), atlas.width, atlas.height))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    if "--neon" in __import__("sys").argv:          # (the neon atlas alone: outpost42_qol.py's CLOSED / PRIVATE cells)
        neon()
        raise SystemExit

    deck()
    hull()
    facade("T_O42_FacadeA.png", 0.40, 0.25)
    facade("T_O42_FacadeB.png", 0.55, 0.10, frame=(70, 58, 50), slab=(170, 160, 146), small=True)
    facade("T_O42_FacadeC.png", 0.45, 0.25, frame=(30, 28, 40), slab=(90, 86, 104), small=True,
           lit=[(255, 90, 190), (190, 110, 255), (90, 210, 255), (255, 170, 90), (255, 196, 120), (120, 255, 200)])
    screens()
    neon()
    print("wrote", OUT)
