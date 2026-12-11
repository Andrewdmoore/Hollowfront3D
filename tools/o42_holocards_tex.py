"""The Gambit Lounge's holo-card faces (scripts/world/o42_places.gd shows them over each card table): eight cards of
the house deck (HoloCards: 1-10 in cyan / amber / magenta / green), each a dark glass card with a lit rim, its number
big in the middle and small in two corners, and the colour's pip. A 4 x 2 atlas of 128 x 192 cells.
    python tools/o42_holocards_tex.py   ->  assets/models/zones/outpost42/T_O42_HoloCards.png
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "models", "zones", "outpost42", "T_O42_HoloCards.png")
FONT = os.path.join(HERE, "..", "assets", "ui", "fonts", "ChakraPetch-Bold.ttf")
W, H = 128, 192
COL = {"cyan": (90, 225, 255), "amber": (255, 176, 70), "magenta": (245, 95, 230), "green": (110, 255, 140)}
CARDS = [(7, "cyan"), (10, "amber"), (3, "magenta"), (9, "green"), (5, "amber"), (1, "cyan"), (8, "magenta"), (4, "green")]


def pip(d, cx, cy, r, colour, kind):
    if kind == "cyan":
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=colour)
    elif kind == "amber":
        d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=colour)
    elif kind == "magenta":
        d.polygon([(cx, cy - r), (cx + r, cy + r * 0.8), (cx - r, cy + r * 0.8)], fill=colour)
    else:
        d.rectangle((cx - r * 0.8, cy - r * 0.8, cx + r * 0.8, cy + r * 0.8), fill=colour)


def main():
    img = Image.new("RGBA", (W * 4, H * 2), (0, 0, 0, 0))
    big = ImageFont.truetype(FONT, 76)
    small = ImageFont.truetype(FONT, 26)
    for i, (n, kind) in enumerate(CARDS):
        x0, y0 = (i % 4) * W, (i // 4) * H
        c = COL[kind]
        card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(card)
        d.rounded_rectangle((4, 4, W - 5, H - 5), radius=12, fill=(10, 22, 34, 205), outline=c + (255,), width=4)
        d.rounded_rectangle((12, 12, W - 13, H - 13), radius=8, outline=c + (110,), width=2)
        t = str(n)
        bb = d.textbbox((0, 0), t, font=big)
        d.text(((W - (bb[2] - bb[0])) / 2 - bb[0], (H - (bb[3] - bb[1])) / 2 - bb[1] - 8), t, font=big, fill=(235, 250, 255, 255))
        pip(d, W / 2, H - 38, 11, c + (255,), kind)
        d.text((18, 14), t, font=small, fill=c + (255,))
        pip(d, 26, 56, 7, c + (255,), kind)
        img.alpha_composite(card, (x0, y0))
    img.save(OUT)
    print("wrote", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
