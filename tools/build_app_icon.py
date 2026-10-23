"""App icon for Hollowfront 3D: python tools/build_app_icon.py
Writes assets/ui/app/app_icon.png (256 px, project icon) and app_icon.ico (16-256 px, Windows exe icon)."""
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "app")
S = 1024


def build() -> Image.Image:
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # rusted steel plate with a bevelled rim
    d.rounded_rectangle((40, 40, S - 40, S - 40), 170, fill=(46, 40, 36, 255), outline=(150, 98, 52, 255), width=36)
    d.rounded_rectangle((110, 110, S - 110, S - 110), 120, outline=(28, 24, 22, 255), width=14)
    # ash glow behind the letter
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((230, 260, S - 230, S - 180), fill=(230, 120, 40, 150))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(90)))
    d = ImageDraw.Draw(img)
    # the H: two pillars and a broken crossbar (the hollow front)
    amber = (240, 176, 82, 255)
    shade = (120, 70, 30, 255)
    for x0 in (270, 620):
        d.rectangle((x0 + 14, 254, x0 + 148, 784), fill=shade)
        d.rectangle((x0, 240, x0 + 134, 770), fill=amber)
    d.polygon([(404, 452), (500, 452), (470, 560), (404, 560)], fill=amber)
    d.polygon([(620, 452), (530, 452), (556, 500), (520, 560), (620, 560)], fill=amber)
    # rivets
    for cx, cy in ((150, 150), (S - 150, 150), (150, S - 150), (S - 150, S - 150)):
        d.ellipse((cx - 22, cy - 22, cx + 22, cy + 22), fill=(170, 112, 60, 255))
    return img


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    img = build()
    img.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "app_icon.png"))
    img.save(os.path.join(OUT, "app_icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("app icon written to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
