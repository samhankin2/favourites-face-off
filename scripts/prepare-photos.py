#!/usr/bin/env python3
"""Turn photos of the chocolates into the app's wrapper images.

    pip install pillow
    python scripts/prepare-photos.py path/to/photos/*.jpg

Name each photo after the chocolate's id in data/config.json (cherry-ripe.jpg,
dairy-milk.png, ...). For each one this script:

  1. trims a plain border (white/near-white or transparent) around the bar,
  2. scales it to 360 px wide (the size the cards are laid out for),
  3. saves it as public/chocolates/<id>.webp,
  4. points that chocolate's "image" in data/config.json at the new file.

Photos with no matching id are skipped and listed. The hand-drawn SVGs stay
in public/chocolates/ as the fallback; delete them once every photo is in.
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageOps

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "data" / "config.json"
OUT_DIR = ROOT / "public" / "chocolates"
WIDTH = 360


def trim(im: Image.Image) -> Image.Image:
    """Crop away a transparent or near-white border."""
    rgba = im.convert("RGBA")
    alpha_box = rgba.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    if alpha_box and alpha_box != (0, 0, *rgba.size):
        return rgba.crop(alpha_box)
    rgb = rgba.convert("RGB")
    bg = Image.new("RGB", rgb.size, (255, 255, 255))
    diff = ImageChops.difference(rgb, bg).convert("L").point(lambda v: 255 if v > 24 else 0)
    box = diff.getbbox()
    return rgba.crop(box) if box else rgba


def main(paths):
    config = json.loads(CONFIG.read_text(encoding="utf-8"))
    by_id = {b["id"]: b for b in config["biscuits"]}
    done, skipped = [], []
    for raw in paths:
        path = Path(raw)
        cid = path.stem.lower().replace(" ", "-").replace("_", "-")
        if cid not in by_id:
            skipped.append(path.name)
            continue
        im = ImageOps.exif_transpose(Image.open(path))
        im = trim(im)
        if im.width < im.height:  # a bar photographed upright: lay it down
            im = im.rotate(90, expand=True)
        h = round(im.height * WIDTH / im.width)
        im = im.resize((WIDTH, h), Image.LANCZOS)
        out = OUT_DIR / f"{cid}.webp"
        im.save(out, "WEBP", quality=88, method=6)
        by_id[cid]["image"] = f"chocolates/{cid}.webp"
        done.append(f"{path.name} -> {out.relative_to(ROOT)} ({WIDTH}x{h})")
    CONFIG.write_text(json.dumps(config, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    for line in done:
        print("ok  ", line)
    for name in skipped:
        print("skip", name, "(no chocolate with that id)")
    missing = [b["id"] for b in config["biscuits"] if not b["image"].endswith(".webp")]
    if missing:
        print("still using the drawn SVG:", ", ".join(missing))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1:])
