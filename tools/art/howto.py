"""How-to-Play images (ART_SPEC §11: howto_1..4, 200×120, "captured from game in M6").

    tools\\screenshot.cmd encounter captures/s_encounter.png
    tools\\screenshot.cmd summoning captures/s_summoning.png
    tools\\screenshot.cmd attack_ready captures/s_attack.png
    tools\\screenshot.cmd shop captures/s_shop.png
    python tools/art/howto.py            # crops, snaps every pixel to Hallow32, writes howto_*.png

The captures are 480×270 viewport images. Each page places whole UI clusters at native pixels
and maps colours to the nearest Hallow32 entry.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import pixelgrid  # noqa: E402
from pixelgrid import ROOT, run  # noqa: E402
from palette import HALLOW32, hex_to_rgb  # noqa: E402

CAPTURES = ROOT / "captures"
PALETTE = [hex_to_rgb(v) for v in HALLOW32.values()]
# page -> (capture, ((source box, destination), ...)). Keep the UI at native pixels.
PAGES = {
    "howto_1": ("s_encounter.png", (
        ((169, 239, 310, 267), (29, 8)),
        ((354, 197, 477, 266), (38, 44)),
    )),
    "howto_2": ("s_summoning.png", (
        ((3, 76, 125, 140), (39, 3)),
        ((211, 196, 266, 238), (73, 74)),
    )),
    "howto_3": ("s_attack.png", (
        ((158, 28, 322, 56), (18, 2)),
        ((29, 124, 107, 138), (61, 32)),
        ((140, 116, 340, 182), (0, 51)),
    )),
    "howto_4": ("s_shop.png", (
        ((161, 39, 220, 142), (10, 7)),
        ((224, 39, 283, 142), (71, 7)),
        ((161, 158, 220, 260), (132, 7)),
    )),
}


def _nearest(c: tuple[int, int, int]) -> tuple[int, int, int]:
    return min(PALETTE, key=lambda p: (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 + (p[2] - c[2]) ** 2)


def page(name: str):
    def draw() -> Image.Image:
        file, crops = PAGES[name]
        src = Image.new("RGB", (200, 120), hex_to_rgb(HALLOW32["N1"]))
        with Image.open(CAPTURES / file) as image:
            used = []
            for box, at in crops:
                x, y = at
                left, top, right, bottom = box
                dest = (x, y, x + right - left, y + bottom - top)
                if not (0 <= left < right <= image.width and 0 <= top < bottom <= image.height
                        and 0 <= dest[0] < dest[2] <= src.width and 0 <= dest[1] < dest[3] <= src.height):
                    raise ValueError(f"{name}: crop {box} clipped at {dest}")
                for other in used:
                    if dest[0] < other[2] and dest[2] > other[0] and dest[1] < other[3] and dest[3] > other[1]:
                        raise ValueError(f"{name}: overlapping panels {dest} and {other}")
                used.append(dest)
                src.paste(image.convert("RGB").crop(box), at)
        cache: dict = {}
        out = Image.new("RGBA", src.size)
        px = out.load()
        for j in range(src.height):
            for i in range(src.width):
                c = src.getpixel((i, j))
                if c not in cache:
                    cache[c] = _nearest(c)
                px[i, j] = (*cache[c], 255)
        return out
    return draw


ASSETS = {name: page(name) for name in PAGES}

if __name__ == "__main__":
    sys.exit(run(ASSETS, sys.argv[1:]))
