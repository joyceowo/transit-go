"""Check the V11 comparison assets without modifying any screenshot or verdict.

Run python scripts/check-v11-comparison.py with Pillow and NumPy installed.
Coordinates refer to the stored 390 x 844 images. A successful result only
confirms file consistency. Browser positioning and UI fidelity require review.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops


ROOT = Path(__file__).resolve().parents[1] / "docs" / "v11-android"


def read_data(html, key):
    return json.JSONDecoder().raw_decode(html.split(key, 1)[1])[0]


def rgb(path):
    with Image.open(path) as img:
        if img.size != (390, 844):
            raise ValueError(f"{path}: {img.size}")
        return img.convert("RGB")


def check():
    html = (ROOT / "index.html").read_text(encoding="utf-8")
    rows = read_data(html, "rows=")
    if len(rows) != 116:
        raise ValueError(f"Expected 116 rows, found {len(rows)}")
    revisions = read_data(html, "const revisions=")
    changes = next(reversed(revisions.values()))["pages"]
    errors = []
    for page, row in enumerate(rows, 1):
        reference = rgb(ROOT / "design" / f"{page}.png")
        actual = rgb(ROOT / "android" / f"{page}.png")
        overlay = rgb(ROOT / f"overlay{page}.png")
        blend = Image.blend(reference, actual, 0.5)
        if ImageChops.difference(overlay, blend).getbbox():
            errors.append(f"{page}: incorrect 50% overlay")
        delta = np.abs(np.asarray(reference, dtype=np.int16) - np.asarray(actual))
        metric = round(float((delta.max(axis=2) > 32).mean() * 100), 1)
        if metric != row[5]:
            errors.append(f"{page}: expected {metric}%, found {row[5]}%")
        if row[4] != (str(page) in changes) or (
            row[4] and changes[str(page)] != metric
        ):
            errors.append(f"{page}: latest revision does not match the row")
        if (row[3] == 5) != (not row[9]):
            errors.append(f"{page}: verdict and filters disagree")
    if errors:
        raise SystemExit("\n".join(errors))
    print(f"Verified {len(rows)} image pairs, overlays, metrics and filter states.")


if __name__ == "__main__":
    check()
