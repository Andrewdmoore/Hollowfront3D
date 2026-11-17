"""Quick review strip: python tools/v7_strip.py <out.png> <tile.png|dir> ... -- tiles side by side (scaled to a
common height), labelled, wrapped at --cols (default 8). For checking renders by eye, not the review sheet."""
import sys, glob, os
from PIL import Image, ImageDraw

args = sys.argv[1:]
cols = 8
h = 360
if "--cols" in args:
    i = args.index("--cols")
    cols = int(args[i + 1])
    del args[i:i + 2]
if "--h" in args:
    i = args.index("--h")
    h = int(args[i + 1])
    del args[i:i + 2]
out = args[0]
files = []
for a in args[1:]:
    files += sorted(glob.glob(os.path.join(a, "*.png"))) if os.path.isdir(a) else sorted(glob.glob(a))
ims = []
for f in files:
    im = Image.open(f).convert("RGB")
    ims.append((os.path.basename(f)[:-4], im.resize((int(im.width * h / im.height), h))))
w = max(im.width for _, im in ims)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (w * min(cols, len(ims)), (h + 16) * rows), (20, 20, 24))
d = ImageDraw.Draw(sheet)
for i, (name, im) in enumerate(ims):
    x, y = (i % cols) * w, (i // cols) * (h + 16)
    sheet.paste(im, (x, y))
    d.text((x + 3, y + h + 2), name, fill=(230, 230, 230))
sheet.save(out)
print(out, len(ims))
