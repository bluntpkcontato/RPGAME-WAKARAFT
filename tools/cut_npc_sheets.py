"""Cut the user's NPC sheets into transparent 8-direction atlases.

usage: python -I cut.py <src_dir> <out_dir>
Sheets: 2 = blacksmith (8 poses in a row), 3 = shopkeeper (row), 4 = dog grid
(8 direction rows x 4 walk frames). Background and the painted ground shadows
are flood-filled away from the edges; sprites are aligned on their feet.
"""
import json
import sys
from collections import deque

import numpy as np
from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
SCALE = 0.5  # sheets are drawn ~2x; halve for a crisper in-game pixel size


def clear_background(rgb: np.ndarray, tol: float) -> np.ndarray:
    """Alpha mask: pixels reachable from the border through light, low-saturation
    colour (paper + soft shadows) become transparent."""
    h, w, _ = rgb.shape
    f = rgb.astype(np.float32)
    lum = f.mean(axis=2)
    sat = f.max(axis=2) - f.min(axis=2)
    # Paper (~245) and painted shadows (~190-225, greyish) are both "ground".
    ground = (lum > 255 - tol) & (sat < 38)
    seen = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if ground[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if ground[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and ground[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    alpha = np.where(seen, 0, 255).astype(np.uint8)
    # Drop specks.
    return alpha


def bbox(alpha: np.ndarray):
    ys, xs = np.nonzero(alpha)
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def columns(alpha: np.ndarray, count: int):
    """Split a band into `count` sprites along x using empty columns."""
    used = alpha.max(axis=0) > 0
    runs, start = [], None
    for x, u in enumerate(used):
        if u and start is None:
            start = x
        elif not u and start is not None:
            runs.append((start, x))
            start = None
    if start is not None:
        runs.append((start, len(used)))
    runs = [r for r in runs if r[1] - r[0] > 12]
    # Merge the closest neighbours until we have `count` (tools stick out).
    while len(runs) > count:
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        i = int(np.argmin(gaps))
        runs[i:i + 2] = [(runs[i][0], runs[i + 1][1])]
    assert len(runs) == count, runs
    return runs


def pack(cells, rows: int, cols: int, name: str, kind: str):
    """cells: list (row-major) of RGBA images. Align each on its feet."""
    cw = max(c.width for c in cells) + 4
    ch = max(c.height for c in cells) + 4
    sheet = Image.new("RGBA", (cw * cols, ch * rows), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        r, k = divmod(i, cols)
        x = k * cw + (cw - c.width) // 2
        y = r * ch + ch - 2 - c.height
        sheet.alpha_composite(c, (x, y))
    sheet.save(f"{OUT}/{name}.png")
    meta = {"cell": [cw, ch], "baseline": ch - 2, "height_px": max(c.height for c in cells),
            "directions": cols, "frames": rows,
            "order": "S,SE,E,NE,N,NW,W,SW"}
    with open(f"{OUT}/{name}.json", "w") as fh:
        json.dump(meta, fh, indent=1)
    print(name, sheet.size, meta)


def crop_rgba(rgb, alpha, box):
    x0, y0, x1, y1 = box
    a = np.dstack([rgb[y0:y1, x0:x1], alpha[y0:y1, x0:x1]])
    img = Image.fromarray(a, "RGBA")
    img = img.resize((max(1, round(img.width * SCALE)), max(1, round(img.height * SCALE))), Image.LANCZOS)
    # Hard alpha for alpha-scissor rendering.
    arr = np.array(img)
    arr[..., 3] = np.where(arr[..., 3] > 110, 255, 0)
    return Image.fromarray(arr, "RGBA")


def row_sheet(file: str, band: tuple, name: str):
    rgb = np.array(Image.open(f"{SRC}/{file}").convert("RGB"))
    y0, y1 = band
    part = rgb[y0:y1]
    alpha = clear_background(part, 70)
    cells = []
    for x0, x1 in columns(alpha, 8):
        sub = alpha[:, x0:x1]
        bx0, by0, bx1, by1 = bbox(sub)
        cells.append(crop_rgba(part, alpha, (x0 + bx0, by0, x0 + bx1, by1)))
    pack(cells, 1, 8, name, "npc")


def dog_sheet(file: str, name: str):
    rgb = np.array(Image.open(f"{SRC}/{file}").convert("RGB"))
    # Grid: 4 columns 224..1120, 8 rows 78..720.
    xs = np.linspace(224, 1120, 5)
    ys = np.linspace(78, 720, 9)
    cells = []
    for r in range(8):
        for k in range(4):
            x0, x1 = int(xs[k]) + 4, int(xs[k + 1]) - 4
            y0, y1 = int(ys[r]) + 4, int(ys[r + 1]) - 4
            part = rgb[y0:y1, x0:x1]
            alpha = clear_background(part, 70)
            bx0, by0, bx1, by1 = bbox(alpha)
            cells.append(crop_rgba(part, alpha, (bx0, by0, bx1, by1)))
    # Transpose: columns = 8 directions, rows = 4 walk frames (like the NPCs).
    cells = [cells[d * 4 + f] for f in range(4) for d in range(8)]
    pack(cells, 4, 8, name, "dog")


row_sheet("2.webp", (250, 548), "blacksmith")
row_sheet("3.webp", (235, 540), "shopkeeper")
dog_sheet("4.webp", "dog")
