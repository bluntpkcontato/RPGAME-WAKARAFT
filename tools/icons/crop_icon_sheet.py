"""Crop the framed icons out of a painted icon board into 128x128 PNGs.

usage: python tools/icons/crop_icon_sheet.py <board.png> <name1,name2,...> [out_dir] [--grid=x0,y0,side,dx,dy,cols,rows]

Tiles are found automatically (large square blobs, read left to right, top to
bottom), so the board's size and layout do not matter. The painted frame and
any label plaque inside it are cut off: only the art in the middle is kept.
Names map to tiles in reading order; "-" skips a tile.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


def _runs(profile, threshold, min_len):
    on = np.r_[False, profile > threshold, False]
    edges = np.flatnonzero(on[1:] != on[:-1])
    return [(a, b) for a, b in zip(edges[::2], edges[1::2]) if b - a >= min_len]


def _framed_tiles(mask, w):
    """Each framed tile is one big blob; a plaque hanging below only makes it
    taller, so the square is the blob's width taken from its top edge.
    Titles are separate, short blobs and are ignored."""
    labels, count = ndimage.label(ndimage.binary_closing(mask, iterations=3))
    found = []
    for sl in ndimage.find_objects(labels):
        ys, xs = sl
        bw, bh = xs.stop - xs.start, ys.stop - ys.start
        if bw > w * 0.08 and bh >= bw * 0.8:
            found.append((xs.start, ys.start, xs.stop, ys.start + bw))
    if not found:
        return []
    side = np.median([b[2] - b[0] for b in found])
    found = [b for b in found if abs((b[2] - b[0]) - side) < side * 0.2]
    # Reading order: rows by top edge (within half a tile), then left to right.
    found.sort(key=lambda b: (round(b[1] / (side * 0.5)), b[0]))
    return found


def tiles(im):
    a = np.asarray(im.convert("RGB")).astype(int)
    h, w, _ = a.shape
    m = int(min(w, h) * 0.06)  # drop the board's outer border
    bg = np.median(a[m:m + 40, m:m + 40].reshape(-1, 3), axis=0)
    mask = np.abs(a - bg).sum(2) > 70
    mask[:m] = mask[-m:] = False
    mask[:, :m] = mask[:, -m:] = False
    # The boards fade from near-black edges to a teal glow in the middle, so a
    # single background colour fails there; frames are simply much brighter.
    bright = a.max(2) > 85
    bright[:m] = bright[-m:] = False
    bright[:, :m] = bright[:, -m:] = False
    found = _framed_tiles(bright, w)
    if not found:
        # Rows of tiles: long vertical runs with art; titles and plaques are short.
        for y0, y1 in _runs(ndimage.uniform_filter1d(mask.mean(1), 9), 0.08, int(h * 0.15)):
            cols = ndimage.uniform_filter1d(mask[y0:y1].mean(0), 9)
            for x0, x1 in _runs(cols, 0.2, int(w * 0.08)):
                found.append((x0, y0, x1, y1))
    # Every tile on a board has the same size: square them up on the median.
    side = int(np.median([max(b[2] - b[0], b[3] - b[1]) for b in found])) if found else 0
    out = []
    for b in found:
        cx, cy = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
        out.append((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2))
    return out


def crop(box, im, plaque):
    x0, y0, x1, y1 = box
    side = x1 - x0
    ins = int(side * 0.115)
    if plaque:
        # Label plaque on the bottom edge: keep a square above it.
        top = y0 + ins
        bottom = y0 + int((y1 - y0) * 0.80)
        s = bottom - top
        cx = (x0 + x1) // 2
        return im.crop((cx - s // 2, top, cx + s // 2, bottom))
    # A name plaque hanging over the bottom of the frame: stop above it and
    # keep the crop square by trimming the sides as much.
    a = np.asarray(im.crop((x0 + side // 3, y0, x1 - side // 3, y1))).astype(int)
    parchment = (a.min(2) > 150) & (a[..., 0] - a[..., 2] > 15)
    bottom = side - ins
    while bottom > side // 2 and parchment[bottom - 6:bottom].mean() > 0.08:
        bottom -= 2
    cut = side - ins - bottom
    return im.crop((x0 + ins + cut // 2, y0 + ins, x1 - ins - (cut - cut // 2), y0 + bottom))


def has_plaque(im, box):
    # A light parchment band in the lower fifth means the label is inside.
    x0, y0, x1, y1 = box
    band = np.asarray(im.convert("RGB").crop((x0 + (x1 - x0) // 3, y1 - (y1 - y0) // 7, x1 - (x1 - x0) // 3, y1 - 4))).astype(int)
    return band.mean() > 150


def grid(spec):
    """--grid=x0,y0,side,dx,dy,cols,rows: tiles laid on a regular grid (top-left
    of the first frame, frame side, step between frames). For boards whose
    dark frames melt into the background."""
    x0, y0, side, dx, dy, cols, rows = (int(v) for v in spec.split(","))
    return [(x0 + c * dx, y0 + r * dy, x0 + c * dx + side, y0 + r * dy + side) for r in range(rows) for c in range(cols)]


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--grid=")]
    spec = next((a[7:] for a in sys.argv[1:] if a.startswith("--grid=")), "")
    board, names = Path(args[0]), args[1].split(",")
    out = Path(args[2] if len(args) > 2 else "assets/ui/icons")
    im = Image.open(board).convert("RGB")
    found = grid(spec) if spec else tiles(im)
    print(f"{board.name}: {len(found)} tiles, {len(names)} names")
    if len(found) != len(names):
        sys.exit("tile count does not match the names; nothing written")
    for name, box in zip(names, found):
        if name == "-":
            continue
        crop(box, im, has_plaque(im, box)).resize((128, 128), Image.LANCZOS).save(out / f"{name}.png")
        print("  ", name, box)


if __name__ == "__main__":
    main()
