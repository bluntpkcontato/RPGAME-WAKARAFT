"""Converts generated 4x2 wolf JPG sheets to clean RGBA PNG direction sheets
and builds game-ready 8-direction atlases in assets/enemies/sprites/wolf/.

Usage:
    python tools/sprites/build_wolf_atlas.py
"""
from collections import deque
import glob
import json
import os
from PIL import Image

ARTIFACT_DIR = r"C:\Users\blunt\.gemini\antigravity\brain\e92b1d13-83d6-497d-b959-81af85ddb61d"
SOURCES = {
    "idle": "wolf_idle_8dir_v1_fixed_1796879560719.jpg",
    "walk": "wolf_walk_8dir_v2_1796879671781.jpg",
    "run_v1": "wolf_run_ext_8dir_v2_1796879698933.jpg",
    "run_v2": "wolf_run_gathered_8dir_v3_1796879722889.jpg",
    "windup": "wolf_windup_8dir_v2_1796879714538.jpg",
    "bite": "wolf_bite_8dir_v2_1796879720202.jpg",
    "hit": "wolf_hit_8dir_v1_1796879658598.jpg",
    "howl": "wolf_howl_8dir_v1_1796879651029.jpg",
}

DIR_SHEETS = "ecos-do-ermo/docs/art/enemies/wolf/direction_sheets"
ATLAS_DIR = "ecos-do-ermo/assets/enemies/sprites/wolf"

CELL_W = 132
CELL_H = 96
BASE = 88
# Hero idle is 68 px (1.78 m). Wolf standing height ~1.15 m -> ~46 px tall.
TARGET_H = 46


def remove_white_bg(img: Image.Image) -> Image.Image:
    """Flood-fills exterior near-white background to transparent RGBA,
    preserving interior highlights (fangs, silver fur) sealed by dark outlines.
    """
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()
    visited = bytearray(w * h)
    q = deque()

    def is_bg(r: int, g: int, b: int) -> bool:
        return min(r, g, b) >= 232 and (max(r, g, b) - min(r, g, b)) <= 20

    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                visited[y * w + x] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_bg(r, g, b):
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
            if 0 <= nx < w and 0 <= ny < h:
                nidx = ny * w + nx
                if not visited[nidx]:
                    r, g, b, _ = px[nx, ny]
                    if is_bg(r, g, b):
                        visited[nidx] = 1
                        q.append((nx, ny))

    # Clear enclosed interior neutral-white pockets (e.g. between tucked legs)
    # while keeping small fangs/teeth (< 40 px) intact.
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0 or visited[y * w + x] or not is_bg(r, g, b):
                continue
            pq = deque([(x, y)])
            visited[y * w + x] = 1
            pts = []
            while pq:
                cx, cy = pq.popleft()
                pts.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        nidx = ny * w + nx
                        if not visited[nidx]:
                            nr, ng, nb, na = px[nx, ny]
                            if na > 0 and is_bg(nr, ng, nb):
                                visited[nidx] = 1
                                pq.append((nx, ny))
            if len(pts) >= 40:
                for cx, cy in pts:
                    px[cx, cy] = (0, 0, 0, 0)

    # 1px anti-fringe pass for bright neutral pixels bordering transparent bg
    to_fade = []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if min(r, g, b) >= 200 and (max(r, g, b) - min(r, g, b)) <= 18:
                if any(px[nx, ny][3] == 0 for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))):
                    to_fade.append((x, y, r, g, b))
    for x, y, r, g, b in to_fade:
        lum = (r + g + b) / 3.0
        if lum >= 225:
            px[x, y] = (0, 0, 0, 0)
        else:
            px[x, y] = (r, g, b, 140)
    return rgba


def drop_specks(img: Image.Image, min_pixels: int = 8) -> Image.Image:
    a = img.getchannel("A")
    w, h = a.size
    px = a.load()
    seen = set()
    for y in range(h):
        for x in range(w):
            if px[x, y] == 0 or (x, y) in seen:
                continue
            stack, island = [(x, y)], []
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop()
                island.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and px[nx, ny] and (nx, ny) not in seen:
                        seen.add((nx, ny))
                        stack.append((nx, ny))
            if len(island) < min_pixels:
                for cx, cy in island:
                    px[cx, cy] = 0
    img.putalpha(a)
    return img


def cells(sheet: Image.Image):
    """Extracts the 8 wolf sprites from the 4x2 sheet by connected components,
    avoiding any tail/muzzle clipping at fixed quarter boundaries.
    """
    a = sheet.getchannel("A")
    w, h = a.size
    px = a.load()
    seen = bytearray(w * h)
    components = []
    for y in range(h):
        for x in range(w):
            if px[x, y] == 0 or seen[y * w + x]:
                continue
            stack = [(x, y)]
            seen[y * w + x] = 1
            x0, y0, x1, y1 = x, y, x, y
            area = 0
            pts = []
            while stack:
                cx, cy = stack.pop()
                area += 1
                pts.append((cx, cy))
                if cx < x0: x0 = cx
                if cy < y0: y0 = cy
                if cx > x1: x1 = cx
                if cy > y1: y1 = cy
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and px[nx, ny] and not seen[ny * w + nx]:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if area >= 200:
                components.append((area, (x0, y0, x1 + 1, y1 + 1), pts))
    # Keep the 8 largest components (one per direction)
    components.sort(key=lambda c: c[0], reverse=True)
    top8 = components[:8]
    # Sort into 2 rows (top row cy < h/2, bottom row cy >= h/2), left-to-right
    top_row = sorted([c for c in top8 if (c[1][1] + c[1][3]) * 0.5 < h * 0.5], key=lambda c: (c[1][0] + c[1][2]) * 0.5)
    bot_row = sorted([c for c in top8 if (c[1][1] + c[1][3]) * 0.5 >= h * 0.5], key=lambda c: (c[1][0] + c[1][2]) * 0.5)
    ordered = top_row + bot_row
    s_px = sheet.load()
    for _, (x0, y0, x1, y1), pts in ordered:
        tile = Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0))
        t_px = tile.load()
        for px_x, px_y in pts:
            t_px[px_x - x0, px_y - y0] = s_px[px_x, px_y]
        yield tile


def feet_anchor(img: Image.Image):
    a = img.getchannel("A")
    bbox = a.getbbox()
    if bbox is None:
        return (0, 0, 1, 1), 0.5, 1
    x0, y0, x1, y1 = bbox
    band = max(4, int((y1 - y0) * 0.18))
    xs, n = 0, 0
    px = a.load()
    for y in range(y1 - band, y1):
        for x in range(x0, x1):
            if px[x, y] > 128:
                xs += x
                n += 1
    return (x0, y0, x1, y1), (xs / n if n else (x0 + x1) / 2), y1


def torso_anchor(img: Image.Image) -> float:
    a = img.getchannel("A")
    bbox = a.getbbox()
    if bbox is None:
        return 0.5
    x0, y0, x1, y1 = bbox
    xs, n = 0, 0
    px = a.load()
    for y in range(y0 + int((y1 - y0) * 0.25), y0 + int((y1 - y0) * 0.65)):
        for x in range(x0, x1):
            if px[x, y] > 128:
                xs += x
                n += 1
    return xs / n if n else (x0 + x1) / 2


def median_height(sheet_cells) -> float:
    hs = sorted(c.getchannel("A").getbbox()[3] - c.getchannel("A").getbbox()[1] for c in sheet_cells)
    return (hs[3] + hs[4]) / 2


def convert_sources():
    os.makedirs(DIR_SHEETS, exist_ok=True)
    for key, filename in SOURCES.items():
        src_path = os.path.join(ARTIFACT_DIR, filename)
        if key.startswith("run_v"):
            ver = key.split("_")[1]
            out_name = f"wolf_run_8dir_{ver}.png"
        else:
            out_name = f"wolf_{key}_8dir_v1.png"
        out_path = os.path.join(DIR_SHEETS, out_name)
        img = remove_white_bg(Image.open(src_path))
        img.save(out_path)
        print("Saved transparent sheet:", out_path, img.size)


def build_atlases():
    os.makedirs(ATLAS_DIR, exist_ok=True)
    idle = list(cells(Image.open(f"{DIR_SHEETS}/wolf_idle_8dir_v1.png").convert("RGBA")))
    bbox, _, _ = feet_anchor(idle[0])
    scale = TARGET_H / (bbox[3] - bbox[1])
    meta = {
        "enemy": "wolf",
        "cell": [CELL_W, CELL_H],
        "baseline": BASE,
        "height_px": TARGET_H,
        "directions": ["S", "SW", "W", "NW", "N", "NE", "E", "SE"],
        "actions": [],
        "sequences": {"run": [0, 1]},
        "rows": {},
    }

    groups = {}
    for path in sorted(glob.glob(f"{DIR_SHEETS}/wolf_*_8dir_v*.png")):
        stem = os.path.basename(path)[len("wolf_"):-4]
        action, version = stem.rsplit("_8dir_v", 1)
        groups.setdefault(action, []).append((int(version), path))

    for action, versions in sorted(groups.items()):
        versions.sort()
        multi = len(versions) > 1
        out = Image.new("RGBA", (CELL_W * 8, CELL_H * len(versions)), (0, 0, 0, 0))
        reference = None
        for row, (_, path) in enumerate(versions):
            source = list(cells(Image.open(path).convert("RGBA")))
            row_scale = scale
            if multi:
                reference = reference or median_height(source)
                row_scale = scale * reference / median_height(source)
            for i in range(8):
                cell = drop_specks(source[i].copy(), min_pixels=80)
                (x0, y0, x1, y1), fx, _ = feet_anchor(cell)
                if multi:
                    fx = torso_anchor(cell)
                part = cell.crop((x0, y0, x1, y1))
                w = max(1, round(part.width * row_scale))
                h = max(1, round(part.height * row_scale))
                small = part.resize((w, h), Image.LANCZOS)
                r, g, b, a = small.split()
                small = drop_specks(Image.merge("RGBA", (r, g, b, a.point(lambda v: 255 if v >= 110 else 0))))
                ox = round(CELL_W / 2 - (fx - x0) * row_scale)
                oy = BASE - h
                if ox < 0 or oy < 0 or ox + w > CELL_W:
                    print("  clipped", action, row, i, f"ox={ox} oy={oy} w={w} h={h}")
                tile = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
                tile.alpha_composite(small.crop((max(0, -ox), max(0, -oy), w, h)), (max(ox, 0), max(oy, 0)))
                out.alpha_composite(tile, (i * CELL_W, row * CELL_H))

        rgb = out.convert("RGB").quantize(colors=48, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")
        rgb.putalpha(out.getchannel("A"))
        rgb.save(f"{ATLAS_DIR}/wolf_{action}.png")
        meta["actions"].append(action)
        meta["rows"][action] = len(versions)

    with open(f"{ATLAS_DIR}/wolf_atlas.json", "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=1)
    print("Built wolf atlases:", meta["actions"], "scale:", round(scale, 4))


if __name__ == "__main__":
    convert_sources()
    build_atlases()
