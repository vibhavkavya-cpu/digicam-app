#!/usr/bin/env python3
"""Draws Digicam/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024x1024, RGB).

Uses only the Python standard library. Run from the repository root:

    python3 tools/make_icon.py

The GitHub Actions workflow runs this before the Xcode build.
"""
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "Digicam" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"

S = 1024
WHITE = (245, 245, 247)
DARK = (24, 24, 26)
YELLOW = (255, 204, 0)
BG_TOP = (60, 60, 66)
BG_BOTTOM = (8, 8, 10)


def circle(cx, cy, r, color, x0, y0, x1, y1):
    return ("circle", cx, cy, r, color, x0, y0, x1, y1)


def rbox(x0, y0, x1, y1, radius, color):
    return ("rbox", x0, y0, x1, y1, radius, color)


# Painted back to front. Each tuple carries a bounding box to skip far pixels.
SHAPES = [
    rbox(402, 252, 622, 352, 36, WHITE),            # viewfinder hump
    rbox(172, 322, 852, 762, 84, WHITE),            # camera body
    circle(774, 398, 26, DARK, 740, 364, 808, 432),  # flash dot
    circle(512, 572, 160, DARK, 340, 400, 684, 744),  # lens ring
    circle(512, 572, 120, WHITE, 380, 440, 644, 704),  # lens glass
    circle(512, 572, 60, YELLOW, 440, 500, 584, 644),  # lens core
]


def coverage_shape(shape, x, y):
    """Returns how much of pixel (x, y) is inside the shape (0.0 to 1.0)."""
    if shape[0] == "circle":
        _, cx, cy, r, _, bx0, by0, bx1, by1 = shape
        if x < bx0 - 1 or x > bx1 + 1 or y < by0 - 1 or y > by1 + 1:
            return 0.0
        d = math.hypot(x + 0.5 - cx, y + 0.5 - cy) - r
    else:
        _, sx0, sy0, sx1, sy1, radius, _ = shape
        if x < sx0 - 1 or x > sx1 + 1 or y < sy0 - 1 or y > sy1 + 1:
            return 0.0
        px = x + 0.5
        py = y + 0.5
        qx = abs(px - (sx0 + sx1) / 2) - ((sx1 - sx0) / 2 - radius)
        qy = abs(py - (sy0 + sy1) / 2) - ((sy1 - sy0) / 2 - radius)
        outside = math.hypot(max(qx, 0.0), max(qy, 0.0))
        d = outside + min(max(qx, qy), 0.0) - radius
    return max(0.0, min(1.0, 0.5 - d))


def build_rows():
    colors = [s[4] if s[0] == "circle" else s[6] for s in SHAPES]
    rows = []
    for y in range(S):
        t = y / (S - 1)
        row = bytearray()
        row.append(0)  # PNG filter type: none
        bg = [BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i]) * t for i in range(3)]
        for x in range(S):
            r, g, b = bg
            for shape, col in zip(SHAPES, colors):
                a = coverage_shape(shape, x, y)
                if a > 0.0:
                    r += (col[0] - r) * a
                    g += (col[1] - g) * a
                    b += (col[2] - b) * a
            row += bytes((int(r + 0.5), int(g + 0.5), int(b + 0.5)))
        rows.append(bytes(row))
    return b"".join(rows)


def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def main():
    raw = build_rows()
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(png)
    print(f"Wrote {OUT} ({len(png)} bytes)")


if __name__ == "__main__":
    main()
