"""Builds game-ready 8-direction sprite atlases for Mecawolf and Zoifly
from 4x2 transparent RGBA direction sheets.

Usage:
    python tools/sprites/build_mecawolf_zoifly_atlases.py <mecawolf_dir> <zoifly_dir>
"""
import json
import os
import sys
from PIL import Image


CELL_W = 132
CELL_H = 96
BASE = 88
DIRECTIONS = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]


def grid_cells(sheet: Image.Image):
    """Slices a 4x2 transparent RGBA sheet into 8 cells in reading order."""
    w, h = sheet.size
    cw, ch = w // 4, h // 2
    out = []
    for r in range(2):
        for c in range(4):
            out.append(sheet.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)))
    return out


def drop_specks(img: Image.Image, min_pixels: int = 4) -> Image.Image:
    a = img.getchannel("A")
    w, h = a.size
    px = a.load()
    seen = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            if px[x, y] == 0 or seen[y * w + x]:
                continue
            stack = [(x, y)]
            seen[y * w + x] = 1
            island = []
            while stack:
                cx, cy = stack.pop()
                island.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and px[nx, ny] and not seen[ny * w + nx]:
                        seen[ny * w + nx] = 1
                        stack.append((nx, ny))
            if len(island) < min_pixels:
                for cx, cy in island:
                    px[cx, cy] = 0
    img.putalpha(a)
    return img


def body_bbox_and_anchor(img: Image.Image, use_torso: bool = False):
    """Returns bounding box of non-transparent pixels and horizontal center anchor."""
    a = img.getchannel("A")
    bbox = a.getbbox()
    if bbox is None:
        return (0, 0, 1, 1), 0.5, 1
    x0, y0, x1, y1 = bbox
    px = a.load()
    if use_torso:
        ya = y0 + int((y1 - y0) * 0.25)
        yb = y0 + int((y1 - y0) * 0.65)
    else:
        band = max(4, int((y1 - y0) * 0.18))
        ya = y1 - band
        yb = y1
    xs, n = 0, 0
    for y in range(ya, yb):
        for x in range(x0, x1):
            if px[x, y] > 128:
                xs += x
                n += 1
    cx = xs / n if n else (x0 + x1) / 2.0
    return (x0, y0, x1, y1), cx, y1


def build_mob(
    name: str,
    src_dir: str,
    atlas_dir: str,
    action_files: dict,
    sequences: dict,
    target_h: int,
    hover_px: int = 0,
    use_torso: bool = False,
):
    os.makedirs(atlas_dir, exist_ok=True)
    idle_path = os.path.join(src_dir, action_files["idle"][0])
    idle_cells = grid_cells(Image.open(idle_path).convert("RGBA"))
    idle_bbox, _, _ = body_bbox_and_anchor(idle_cells[0], use_torso=use_torso)
    scale = target_h / float(idle_bbox[3] - idle_bbox[1])

    meta = {
        "hero": name,
        "cell": [CELL_W, CELL_H],
        "baseline": BASE,
        "height_px": target_h + hover_px,
        "soft": False,
        "directions": DIRECTIONS,
        "actions": sorted(action_files.keys()),
        "sequences": sequences,
        "rows": {},
    }

    for action in sorted(action_files.keys()):
        files = action_files[action]
        out = Image.new("RGBA", (CELL_W * 8, CELL_H * len(files)), (0, 0, 0, 0))
        clipped = 0
        for row, fname in enumerate(files):
            sheet = Image.open(os.path.join(src_dir, fname)).convert("RGBA")
            cells = grid_cells(sheet)
            for i, cell in enumerate(cells):
                (x0, y0, x1, y1), fx, _ = body_bbox_and_anchor(cell, use_torso=use_torso)
                part = cell.crop((x0, y0, x1, y1))
                w = max(1, round(part.width * scale))
                h = max(1, round(part.height * scale))
                small = part.resize((w, h), Image.LANCZOS)
                r, g, b, a = small.split()
                small = drop_specks(Image.merge("RGBA", (r, g, b, a.point(lambda v: 255 if v >= 110 else 0))), min_pixels=3)
                ox = round(CELL_W / 2.0 - (fx - x0) * scale)
                oy = BASE - h - hover_px
                # Clamp if slightly outside vertically/horizontally so nothing gets cut off unexpectedly.
                if ox < 0:
                    ox = 0
                    clipped += 1
                elif ox + w > CELL_W:
                    ox = max(0, CELL_W - w)
                    clipped += 1
                if oy < 0:
                    oy = 0
                    clipped += 1
                tile = Image.new("RGBA", (CELL_W, CELL_H), (0, 0, 0, 0))
                tile.alpha_composite(small.crop((0, 0, min(w, CELL_W - ox), min(h, CELL_H - oy))), (ox, oy))
                out.alpha_composite(tile, (i * CELL_W, row * CELL_H))
        out.save(os.path.join(atlas_dir, f"{name}_{action}.png"))
        meta["rows"][action] = len(files)
        if clipped:
            print(f"  [{name}:{action}] adjusted {clipped} wide/tall frames to fit {CELL_W}x{CELL_H}")

    with open(os.path.join(atlas_dir, f"{name}_atlas.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=1)
    print(f"Built {name} atlases in {atlas_dir}: actions={meta['actions']}, scale={scale:.4f}")


def main():
    mecawolf_dir = sys.argv[1]
    zoifly_dir = sys.argv[2]

    build_mob(
        name="mecawolf",
        src_dir=mecawolf_dir,
        atlas_dir="ecos-do-ermo/assets/enemies/sprites/mecawolf",
        action_files={
            "idle": [
                "Gemini_Generated_Image_umakqgumakqgumak.png",      # alert stance
                "Gemini_Generated_Image_bgwk32bgwk32bgwk.png",      # calm 1: inspecting cyan energy in palm
                "Gemini_Generated_Image_bgwk32bgwk32bgwk (1).png",  # calm 2: arms crossed, steam venting
            ],
            "walk": [
                "Gemini_Generated_Image_wpfnqowpfnqowpfn.png",
            ],
            "run": [
                "Gemini_Generated_Image_wpfnqowpfnqowpfn (1).png",
                "Gemini_Generated_Image_wpfnqowpfnqowpfn.png",
            ],
            "windup": [
                "Gemini_Generated_Image_u9k7cdu9k7cdu9k7 (1).png",  # charging electric claw
            ],
            "attack": [
                "Gemini_Generated_Image_u9k7cdu9k7cdu9k7 (2).png",  # huge cyan slash arc
            ],
        },
        sequences={
            "run": [0, 1],
            "calm": [1, 2],
        },
        target_h=74,
        hover_px=0,
        use_torso=False,
    )

    build_mob(
        name="zoifly",
        src_dir=zoifly_dir,
        atlas_dir="ecos-do-ermo/assets/enemies/sprites/zoifly",
        action_files={
            "idle": [
                "Gemini_Generated_Image_qkon9tqkon9tqkon.png",      # neutral hover
                "Gemini_Generated_Image_qkon9tqkon9tqkon (1).png",  # calm wing hover
            ],
            "walk": [
                "Gemini_Generated_Image_qkon9tqkon9tqkon (1).png",  # mid wingbeat
            ],
            "run": [
                "Gemini_Generated_Image_qkon9tqkon9tqkon (1).png",  # mid
                "Gemini_Generated_Image_qkon9tqkon9tqkon (2).png",  # wings down
                "Gemini_Generated_Image_qkon9tqkon9tqkon (3).png",  # wings high up
            ],
            "windup": [
                "Gemini_Generated_Image_qkon9tqkon9tqkon (3).png",  # wings high, gathering gaze
            ],
            "attack": [
                "Gemini_Generated_Image_rh07djrh07djrh07.png",      # fiery gaze / strike
            ],
        },
        sequences={
            "run": [0, 1, 0, 2],
            "calm": [1],
        },
        target_h=46,
        hover_px=14,
        use_torso=True,
    )


if __name__ == "__main__":
    main()
