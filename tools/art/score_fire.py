"""Bake the score fire into two strips. Eight frames at each of three heat levels."""
from __future__ import annotations

from math import cos, sin, tau
import sys

import pixelgrid as pg

WIDTH = 48
HEIGHT = 11
FRAMES = 8
LEVELS = 3


def flame(heat: int, frame: int, seed: int, colours: tuple[str, str, str]):
    image = pg.canvas(WIDTH, HEIGHT)
    phase = tau * frame / FRAMES
    tops = []
    for x in range(WIDTH):
        edge = min(x, WIDTH - 1 - x)
        base = 1.3 + (3.0 + heat * 1.4) * (0.5 + 0.5 * cos(x * 0.72 + sin(phase + x * 0.18 + seed)))
        pulse = sin(phase + x * 0.30 + seed) * 0.8 + 0.5 * cos(2 * phase + x * 0.47)
        tops.append(max(0, min(edge - 2, round(base + pulse))))
    for x, height in enumerate(tops):
        edge = min(x, WIDTH - 1 - x)
        if edge < 2:
            continue
        image.putpixel((x, HEIGHT - 1), pg.rgba(colours[0]))
        left = tops[x - 1]
        right = tops[x + 1]
        for y in range(1, height + 1):
            key = "N0" if y == height or y > min(left, right) else colours[0]
            if key != "N0" and y == 1 and height >= 4:
                key = colours[2]
            elif key != "N0" and y <= 3 and height >= 4:
                key = colours[1]
            image.putpixel((x, HEIGHT - 1 - y), pg.rgba(key))
    return image


def strip(seed: int, colours: tuple[str, str, str]):
    return pg.sheet([flame(heat, frame, seed, colours) for heat in range(LEVELS) for frame in range(FRAMES)])


ASSETS = {
    "vfx_score_power": lambda: strip(2, ("I1", "I2", "N7")),
    "vfx_score_bulk": lambda: strip(5, ("R1", "F1", "F2")),
}

if __name__ == "__main__":
    sys.exit(pg.run(ASSETS, sys.argv[1:]))
