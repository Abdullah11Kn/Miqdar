"""Makes the display's square food photos from the Wikimedia Commons originals.

Each photo is cropped square around its plate and saved at up to 1024 px. Sources and licences are in
photos/CREDITS.md. Usage: python3 tools/prepare_photos.py <folder with the downloaded originals>
"""
import sys
from pathlib import Path

from PIL import Image, ImageOps

HERE = Path(__file__).resolve().parent.parent
RAW = Path(sys.argv[1])

# name: (source file, plate centre x and y as fractions, crop side as a fraction of the short edge)
CROPS = {
    "saleeg": ("saleeg_chicken.jpg", 0.50, 0.47, 0.98),
    "kabsa": ("kabsa_1.jpg", 0.465, 0.47, 0.86),
    "hummus": ("hummus.jpg", 0.50, 0.50, 1.00),
    "harees": ("harees.jpg", 0.52, 0.50, 0.88),
    "mandi": ("mandi.jpg", 0.49, 0.53, 0.93),
    "fattoush": ("fattoush.jpg", 0.50, 0.50, 1.00),
    "kabsa_raisins": ("kabsa_pd.jpg", 0.48, 0.52, 1.00),
    "salad": ("salad.jpg", 0.50, 0.50, 0.92),
}

for name, (file, fx, fy, side) in CROPS.items():
    im = ImageOps.exif_transpose(Image.open(RAW / file)).convert("RGB")
    w, h = im.size
    s = int(min(w, h) * side)
    cx, cy = int(w * fx), int(h * fy)
    left = min(max(cx - s // 2, 0), w - s)
    top = min(max(cy - s // 2, 0), h - s)
    sq = im.crop((left, top, left + s, top + s))
    if s > 1024:
        sq = sq.resize((1024, 1024), Image.LANCZOS)
    sq.save(HERE / "photos" / f"{name}.jpg", quality=86, optimize=True, progressive=True)
    print(name, sq.size)
