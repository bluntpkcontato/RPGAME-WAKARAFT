"""Builds game-ready 8-direction sprite atlases for Scorpion Fox (scorpion_fox)
and Rift Troll (troll) from 4x2 transparent RGBA direction sheets.

Usage:
    python tools/sprites/build_scorpion_troll_atlases.py <scorpion_dir> <troll_originais_dir>
"""
import json
import os
import sys
from PIL import Image


DIRECTIONS = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
STD_ORDER = [0, 1, 2, 3, 4, 5, 6, 7]
# Troll originais layout is: NW, N, NE, E / SE, S, SW, W -> map to S, SW, W, NW, N, NE, E, SE
TROLL_ORDER = [5, 6, 7, 0, 1, 2, 3, 4]


def grid_cells(sheet: Image.Image, order: list[int]):
    """Slices a 4x2 transparent RGBA sheet into 8 cells reordered to DIRECTIONS."""
    w, h = sheet.size
    cw, ch = w / 4.0, h / 2.0
    raw = []
    for r in range(2):
        for c in range(4):
            raw.append(sheet.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch))))
    return [raw[idx] for idx in order]


def drop_specks(img: Image.Image, min_pixels: int = 3) -> Image.Image:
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


def body_bbox_and_anchor(img: Image.Image):
    """Returns bounding box of non-transparent pixels and feet horizontal center."""
    a = img.getchannel("A")
    bbox = a.getbbox()
    if bbox is None:
        return (0, 0, 1, 1), 0.5, 1
    x0, y0, x1, y1 = bbox
    px = a.load()
    band = max(4, int((y1 - y0) * 0.18))
    xs, n = 0, 0
    for y in range(y1 - band, y1):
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
    cell_w: int = 132,
    cell_h: int = 96,
    base: int = 88,
    order: list[int] = STD_ORDER,
):
    os.makedirs(atlas_dir, exist_ok=True)
    idle_path = os.path.join(src_dir, action_files["idle"][0])
    idle_cells = grid_cells(Image.open(idle_path).convert("RGBA"), order)
    idle_bbox, _, _ = body_bbox_and_anchor(idle_cells[0])
    scale = target_h / float(idle_bbox[3] - idle_bbox[1])

    meta = {
        "hero": name,
        "cell": [cell_w, cell_h],
        "baseline": base,
        "height_px": target_h,
        "soft": False,
        "directions": DIRECTIONS,
        "actions": sorted(action_files.keys()),
        "sequences": sequences,
        "rows": {},
    }

    for action in sorted(action_files.keys()):
        files = action_files[action]
        out = Image.new("RGBA", (cell_w * 8, cell_h * len(files)), (0, 0, 0, 0))
        clipped = 0
        for row, fname in enumerate(files):
            sheet = Image.open(os.path.join(src_dir, fname)).convert("RGBA")
            cells = grid_cells(sheet, order)
            for i, cell in enumerate(cells):
                (x0, y0, x1, y1), fx, _ = body_bbox_and_anchor(cell)
                part = cell.crop((x0, y0, x1, y1))
                w = max(1, round(part.width * scale))
                h = max(1, round(part.height * scale))
                small = part.resize((w, h), Image.LANCZOS)
                r, g, b, a = small.split()
                small = drop_specks(Image.merge("RGBA", (r, g, b, a.point(lambda v: 255 if v >= 110 else 0))), min_pixels=3)
                ox = round(cell_w / 2.0 - (fx - x0) * scale)
                oy = base - h
                if ox < 0:
                    ox = 0
                    clipped += 1
                elif ox + w > cell_w:
                    ox = max(0, cell_w - w)
                    clipped += 1
                if oy < 0:
                    oy = 0
                    clipped += 1
                tile = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
                tile.alpha_composite(small.crop((0, 0, min(w, cell_w - ox), min(h, cell_h - oy))), (ox, oy))
                out.alpha_composite(tile, (i * cell_w, row * cell_h))
        out.save(os.path.join(atlas_dir, f"{name}_{action}.png"))
        meta["rows"][action] = len(files)
        if clipped:
            print(f"  [{name}:{action}] adjusted {clipped} wide/tall frames to fit {cell_w}x{cell_h}")

    with open(os.path.join(atlas_dir, f"{name}_atlas.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=1)
    print(f"Built {name} atlases in {atlas_dir}: actions={meta['actions']}, scale={scale:.4f}")


def main():
    scorpion_dir = sys.argv[1]
    troll_dir = sys.argv[2]

    build_mob(
        name="scorpion_fox",
        src_dir=scorpion_dir,
        atlas_dir="ecos-do-ermo/assets/enemies/sprites/scorpion_fox",
        action_files={
            "idle": ["01_raposa_escorpiao_parada_idle.png"],
            "walk": ["02_raposa_escorpiao_andando_passo_1.png"],
            "run": [
                "02_raposa_escorpiao_andando_passo_1.png",
                "04_raposa_escorpiao_correndo_salto.png",
                "03_raposa_escorpiao_andando_passo_2.png",
            ],
            "jump": ["04_raposa_escorpiao_correndo_salto.png"],
            "windup": ["08_raposa_escorpiao_carregando_chamas.png"],
            "attack": ["07_raposa_escorpiao_ataque_ferrao_fogo.png"],
            "hit": ["09_raposa_escorpiao_levando_dano.png"],
            "howl": ["06_raposa_escorpiao_rugindo.png"],
        },
        sequences={"run": [0, 1, 2]},
        target_h=54,
        cell_w=132,
        cell_h=96,
        base=88,
        order=STD_ORDER,
    )

    build_mob(
        name="troll",
        src_dir=troll_dir,
        atlas_dir="ecos-do-ermo/assets/enemies/sprites/troll",
        action_files={
            "idle": ["walk_01.png"],
            "walk": ["walk_02.png"],
            "run": ["walk_02.png", "walk_03.png", "walk_05.png"],
            "windup": ["walk_04.png"],
            "attack": ["walk_06.png"],
        },
        sequences={"run": [0, 1, 2]},
        target_h=160,  # 4.2 m at the hero's pixel density
        cell_w=268,
        cell_h=212,
        base=198,
        order=TROLL_ORDER,
    )


if __name__ == "__main__":
    main()
