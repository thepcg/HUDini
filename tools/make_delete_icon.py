"""Draw Media/DeleteGray.tga, the icon of the delete button by your bags
(TICK-0279, TICK-0281, D-060): a pale trash can behind a red no-sign, a
red ring with one slash from top left to bottom right, drawn over the can.
HUDini's own drawing.

Python 3, standard library only. Every shape is math on a 64-unit square,
with 4x4 samples a pixel for smooth edges. It uses only + - * / and sqrt,
which give the same result on every machine, so every run writes the same
bytes.

Usage, from the repo root:
    python tools/make_delete_icon.py
        writes Media/DeleteGray.tga: 64x64, uncompressed 32-bit BGRA with
        alpha, bottom-left origin and the TGA 2.0 footer, like
        Media/CursorRing.tga.
    python tools/make_delete_icon.py --preview OUT.png [--scale N] [--size S]
        also writes a PNG to look at: the icon drawn at S px (default 64)
        over a dark gray like a bag window, each pixel N times (default 1).
        Keep previews out of the repo.
"""

import argparse
import math
import pathlib
import struct
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "Media" / "DeleteGray.tga"
SIZE = 64      # the .tga, in pixels
SAMPLES = 4    # 4x4 samples a pixel
U = 64.0       # the drawing's own units: (0, 0) top left, y down

# Colors (r, g, b) in 0-255.
RED = (222, 34, 30)
OUTLINE = (14, 12, 14)
INSIDE_MID = (52, 54, 66)    # the disc inside the ring, at its middle
INSIDE_EDGE = (24, 24, 32)   # and at the ring
CAN = (240, 243, 250)
CAN_SHADE = (196, 204, 224)  # its lower part
RIB = (58, 62, 80)
BACKDROP = (38, 38, 40)      # the previews only: a bag window's dark gray

# The no-sign. The ring's outer edge is 1 unit inside the square, so the
# game's scaling does not cut it.
CX, CY = 32.0, 32.0
R_EDGE = 31.0    # the dark outline around the ring, to here
R_OUT = 29.0     # the red ring
R_IN = 22.0
SLASH = 3.3      # half the slash's width
SLASH_EDGE = 1.3  # the dark line along each side of the slash

# The trash can, on the middle line x = CAN_X: a handle on a lid, a thin
# dark gap, and a body a little narrower at the bottom than at the top,
# with three dark ribs. The lid sticks out past the body on both sides.
# The slash crosses the body; the lid and handle are above it on the right.
CAN_X = 32.0
HANDLE_TOP, HANDLE_HW, HANDLE_BAR = 12.0, 5.5, 2.5  # its top, half width, bar
LID_TOP, LID_BOT, LID_HW, LID_ROUND = 16.5, 21.0, 14.0, 1.5
BODY_TOP, BODY_BOT = 23.2, 48.0
BODY_HW_TOP, BODY_HW_BOT = 12.0, 9.0  # half the body's width, top and bottom
BODY_ROUND = 2.5  # the round of its bottom corners
RIB_TOP, RIB_BOT, RIB_HW = 26.2, 45.0, 1.45
RIBS = (-0.5, 0.0, 0.5)  # where each rib is, in half widths of the body


def in_box(x, y, left, top, right, bottom, round_):
    """Inside a box with round corners of radius round_."""
    if x < left or x > right or y < top or y > bottom:
        return False
    nx = min(max(x, left + round_), right - round_)
    ny = min(max(y, top + round_), bottom - round_)
    dx, dy = x - nx, y - ny
    return dx * dx + dy * dy <= round_ * round_


def body_hw(y):
    """Half the body's width at y."""
    t = (y - BODY_TOP) / (BODY_BOT - BODY_TOP)
    return BODY_HW_TOP + (BODY_HW_BOT - BODY_HW_TOP) * t


def in_handle(x, y):
    if not in_box(x, y, CAN_X - HANDLE_HW, HANDLE_TOP, CAN_X + HANDLE_HW, LID_TOP + 1.0, 1.5):
        return False
    # The hole under the bar.
    hole = HANDLE_HW - HANDLE_BAR
    return not (abs(x - CAN_X) < hole and y > HANDLE_TOP + HANDLE_BAR)


def in_body(x, y):
    if y < BODY_TOP or y > BODY_BOT:
        return False
    dx = abs(x - CAN_X)
    if dx > body_hw(y):
        return False
    cy = BODY_BOT - BODY_ROUND
    cx = body_hw(cy) - BODY_ROUND
    if y > cy and dx > cx:
        ex, ey = dx - cx, y - cy
        return ex * ex + ey * ey <= BODY_ROUND * BODY_ROUND
    return True


def in_can(x, y):
    return (in_handle(x, y) or in_body(x, y)
            or in_box(x, y, CAN_X - LID_HW, LID_TOP, CAN_X + LID_HW, LID_BOT, LID_ROUND))


def in_rib(x, y):
    """On a rib: a line with round ends from RIB_TOP to RIB_BOT that leans
    in with the body's sides."""
    for k in RIBS:
        ax, ay = CAN_X + k * body_hw(RIB_TOP), RIB_TOP
        bx, by = CAN_X + k * body_hw(RIB_BOT), RIB_BOT
        vx, vy = bx - ax, by - ay
        t = ((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy)
        t = min(max(t, 0.0), 1.0)
        dx, dy = x - (ax + vx * t), y - (ay + vy * t)
        if dx * dx + dy * dy <= RIB_HW * RIB_HW:
            return True
    return False


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def sample(x, y):
    """The color (r, g, b, alpha 0..1) at one point of the drawing."""
    dx, dy = x - CX, y - CY
    r = math.sqrt(dx * dx + dy * dy)
    if r > R_EDGE:
        return (0.0, 0.0, 0.0, 0.0)
    # Distance from the slash's middle line, top left to bottom right.
    across = abs(dx - dy) / math.sqrt(2.0)
    if r > R_OUT:
        return OUTLINE + (1.0,)
    if r >= R_IN or across <= SLASH:
        return RED + (1.0,)
    if across <= SLASH + SLASH_EDGE:
        return OUTLINE + (1.0,)
    if in_rib(x, y):
        return RIB + (1.0,)
    if in_can(x, y):
        t = (y - HANDLE_TOP) / (BODY_BOT - HANDLE_TOP)
        t = min(max(t, 0.0), 1.0)
        return mix(CAN, CAN_SHADE, t * t) + (1.0,)
    return mix(INSIDE_MID, INSIDE_EDGE, r / R_IN) + (1.0,)


def draw(size):
    """Rows top to bottom of (r, g, b, a) in 0-255: the icon at size px."""
    step = U / size
    rows = []
    for py in range(size):
        row = []
        for px in range(size):
            pr = pg = pb = pa = 0.0
            for sy in range(SAMPLES):
                y = (py + (sy + 0.5) / SAMPLES) * step
                for sx in range(SAMPLES):
                    x = (px + (sx + 0.5) / SAMPLES) * step
                    r, g, b, a = sample(x, y)
                    pr += r * a
                    pg += g * a
                    pb += b * a
                    pa += a
            n = SAMPLES * SAMPLES
            if pa > 0.0:
                # Straight (not premultiplied) color, as the game reads it.
                px_color = (pr / pa, pg / pa, pb / pa)
            else:
                px_color = (0.0, 0.0, 0.0)
            row.append(tuple(int(c + 0.5) for c in px_color) + (int(pa / n * 255.0 + 0.5),))
        rows.append(row)
    return rows


def tga(rows):
    height, width = len(rows), len(rows[0])
    # Image type 2 (true color, uncompressed), 32 bits, descriptor 8: eight
    # alpha bits, bottom-left origin.
    out = bytearray(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 8))
    for row in reversed(rows):
        for r, g, b, a in row:
            out += bytes((b, g, r, a))
    out += b"\0" * 8 + b"TRUEVISION-XFILE.\0"
    return bytes(out)


def png(rows, scale):
    """A PNG of the rows over BACKDROP, each pixel scale x scale."""
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    raw = bytearray()
    for row in rows:
        line = bytearray()
        for r, g, b, a in row:
            t = a / 255.0
            rgb = tuple(int(BACKDROP[i] + ((r, g, b)[i] - BACKDROP[i]) * t + 0.5) for i in range(3))
            line += bytes(rgb) * scale
        for _ in range(scale):
            raw += b"\0" + line
    height, width = len(rows) * scale, len(rows[0]) * scale
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))


def main():
    p = argparse.ArgumentParser(description="Draw Media/DeleteGray.tga.")
    p.add_argument("--preview", help="also write a PNG preview to this path")
    p.add_argument("--scale", type=int, default=1, help="preview: each pixel N times")
    p.add_argument("--size", type=int, default=SIZE, help="preview: draw the icon at S px")
    args = p.parse_args()
    OUT.write_bytes(tga(draw(SIZE)))
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}")
    if args.preview:
        pathlib.Path(args.preview).write_bytes(png(draw(args.size), args.scale))
        print(f"wrote {args.preview}")


if __name__ == "__main__":
    main()
