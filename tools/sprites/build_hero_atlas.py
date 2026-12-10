"""Slices a hero's 4x2 direction sheets into a pixel-art atlas for the game.

    python tools/sprites/build_hero_atlas.py runa
    python tools/sprites/build_hero_atlas.py haldor

Input:  docs/art/heroes/<hero>/direction_sheets/<hero>_<action>_8dir_v1.png
Output: assets/characters/sprites/<hero>/<hero>_<action>.png, one row of 8 cells
        (CELL_W x CELL_H), feet on the same baseline, downscaled so the idle pose
        is TARGET_H px tall (1 art pixel = 1 screen pixel at 720p, ortho size 19).
Output column order (screen facing): S, SW, W, NW, N, NE, E, SE.
An action with several sheets (<hero>_run_8dir_v1, _v2, _v3...) becomes several
rows, one per version, and the atlas json lists the playback order ("sequences").

Each hero declares which sheet cell feeds each output column, and whether it is
mirrored: generated sheets do not always contain true left-facing views.
"""
import sys, glob, os, json
from PIL import Image, ImageOps, ImageFilter

CELL_W = 132
CELL_H = 96
BASE = 88
TARGET_H = 68

# (sheet cell index 0..7 counted row by row, mirrored?) for S, SW, W, NW, N, NE, E, SE.
SHEET_ORDER = [(i, False) for i in range(8)]
# Bjorn's axe sheet: S, (wind-up), E, (E), N, NE, E, SE: only right-facing views,
# so the left side mirrors SE/E/NE.
CHOP_RIGHT = [(0, False), (7, True), (6, True), (5, True), (4, False), (5, False), (6, False), (7, False)]
# Haldor's sheets repeat the right-facing views in the left-facing slots:
# keep S/N and the right side, mirror the right side to make the left side.
RIGHT_MIRRORED = [(0, False), (1, True), (2, True), (3, True), (4, False), (3, False), (2, False), (1, False)]
# One row of 8, turning clockwise: S, SE, E, NE, N, NW, W, SW.
ROW_CLOCKWISE = [(0, False), (7, False), (6, False), (5, False), (4, False), (3, False), (2, False), (1, False)]
HEROES = {
    "runa": {"default": SHEET_ORDER, "actions": {},
             # v1 stride A, v3 passing, v2 stride B, v3 passing
             "sequences": {"run": [0, 2, 1, 2]}},
    "haldor": {"default": RIGHT_MIRRORED,
               # v1 stride A, v3 passing (legs together), v2 stride B, v3 passing
               "sequences": {"run": [0, 2, 1, 2]},
               "actions": {
        # attack: cell 1 is a true down-left lunge, cell 6 the clean right profile.
        "attack": [(0, False), (1, False), (6, True), (3, True), (4, False), (3, False), (6, False), (1, True)],
    }},
    # Druid sheets: 1x8 strips (2000x667), clockwise, faint haze on the jump strip,
    # green spell arcs baked into the attack (ignored when finding the feet).
    # The idle staff rises well above his head, so the idle height (staff included)
    # targets 78 px to keep his body as tall as the other heroes'. All six strips
    # share one drawing scale (hair blob area matches within ~10%).
    "druid": {"default": ROW_CLOCKWISE, "actions": {"build": SHEET_ORDER, "mine": SHEET_ORDER, "chop": CHOP_RIGHT}, "layout": "row", "alpha_floor": 64,
              "ignore_green": True, "target_h": 74, "cell": (132, 112, 104),
              "match_area": True, "layouts": {"build": "grid_blobs", "mine": "grid_blobs", "chop": "grid_blobs"}},
    # Sigrid (Ranger): 4x2 grids already in S, SW, W, NW, N, NE, E, SE order, true
    # alpha with a faint glow around each figure (grey on the run sheet, brown on
    # the others) that the alpha floor and haze filter drop. Two walk strides.
    # Attack, three 2000x1333 sheets (canvas_norm keeps her size):
    #   v1 bow drawn, aiming: front aiming right, 3/4 right, right, back-left, back,
    #      back-left, left, front-left. No back view aims right, so NE mirrors the
    #      back-left one (own order in "version_orders").
    #   v2 arrow just released, v3 follow-through: same order as the idle sheet.
    # A shot holds the aim for half the action, then release and follow-through.
    # The generator draws slot 2 (meant as SW) facing right like slot 8 on every
    # sheet but the aim one, so SW mirrors slot 2.
    "sigrid": {"default": [(0, False), (1, True)] + [(i, False) for i in range(2, 8)], "alpha_floor": 64, "haze": True, "sharpen": 70, "canvas_norm": True,
               "actions": {},
               "version_orders": {"attack": {1: [(0, False), (7, False), (6, False), (5, False), (4, False), (3, True), (2, False), (1, False)]}},
               "sequences": {"walk": [0, 1], "attack": [0, 0, 1, 2]}},
    # Orchard Slime (enemy): 2000x1333 4x2 sheets with true alpha, already in
    # S, SW, W, NW, N, NE, E, SE order (no mirror). jump is the airborne hop of
    # its lunge; attack is the acid spit. Small: ~0.9 m. idle v2 = soft round
    # eyes, v3 = asleep ("calm" rows when it stands still).
    "slime": {"src": "docs/art/enemies/slime", "dst": "assets/enemies/sprites/slime",
              "default": [(i, False) for i in range(8)], "actions": {},
              "alpha_floor": 64, "sharpen": 60, "target_h": 34,
              "sequences": {"calm": [1, 2]}},
    # Skeleton Mage (enemy): 2496x1664 4x2 sheets with true alpha; slot 2 faces
    # right like slot 8, so SW mirrors it. Green spell fire is baked into the
    # attack sheet: ignore_green keeps it from moving the feet line. ~1.9 m with
    # the hat (made taller on request so it reads next to the heroes). idle v2 is
    # a relaxed stance, v3 reading the grimoire: "calm" rows shown when it
    # stands still. Read by scripts/enemies/sprite_enemy_visual.gd.
    "skeleton_mage": {"src": "docs/art/enemies/skeleton_mage", "dst": "assets/enemies/sprites/skeleton_mage",
                      "default": [(0, False), (1, True)] + [(i, False) for i in range(2, 8)], "actions": {},
                      "alpha_floor": 64, "sharpen": 70, "ignore_green": True, "target_h": 74,
                      "sequences": {"run": [0, 1], "calm": [1, 2]}},
    # Druid spirits (Summoner): painted, soft glowing alpha kept (no pixel cut),
    # 4x2 grids turning clockwise, two versions per action played as a loop.
    # Sizes: the median walk figure is 44 px (wolf) / 60 px (bear); attack sheets
    # are scaled by canvas width so the creature keeps its size when it strikes.
    "wolf": {"src": "docs/art/spirits/wolf", "layout": "grid_blobs", "default": ROW_CLOCKWISE, "actions": {}, "soft": True,
             "haze": True, "alpha_floor": 24, "anchor_alpha": 200, "reference": "walk", "reference_median": True,
             "target_h": 44, "canvas_norm": True, "cell": (176, 128, 116),
             "sequences": {"walk": [0, 1], "attack": [0, 1]}},
    "bear": {"src": "docs/art/spirits/bear", "layout": "grid_blobs", "default": ROW_CLOCKWISE, "actions": {}, "soft": True,
             "haze": True, "alpha_floor": 24, "anchor_alpha": 200, "reference": "walk", "reference_median": True,
             "target_h": 60, "canvas_norm": True, "cell": (208, 144, 132),
             "sequences": {"walk": [0, 1], "attack": [0, 1]}}
}


def load_sheet(path, floor=16):
    """RGBA sheet with near-transparent noise (alpha < floor) cleared."""
    img = Image.open(path).convert("RGBA")
    r, g, b, a = img.split()
    return Image.merge("RGBA", (r, g, b, a.point(lambda v: 0 if v < floor else v)))


def row_cells(sheet):
    """Splits a 1x8 strip into its 8 figures by connected blobs: the 8 biggest
    blobs are the figures, smaller ones (staff tips, sparks, dust) go to the
    nearest figure. Pixels of neighbouring figures never leak into a cell."""
    import numpy as np
    from scipy import ndimage
    alpha = np.array(sheet.getchannel("A"))
    labels, count = ndimage.label(ndimage.binary_dilation(alpha > 64, iterations=2))
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
    boxes = ndimage.find_objects(labels)
    figures = sorted(sorted(range(count), key=lambda i: -sizes[i])[:8], key=lambda i: boxes[i][1].start)
    owner = {}
    for i in range(count):
        if i in figures:
            owner[i] = figures.index(i)
            continue
        cx = (boxes[i][1].start + boxes[i][1].stop) / 2
        owner[i] = min(range(8), key=lambda f: 0 if boxes[figures[f]][1].start <= cx < boxes[figures[f]][1].stop
                       else min(abs(cx - boxes[figures[f]][1].start), abs(cx - boxes[figures[f]][1].stop)))
    rgba = np.array(sheet)
    out = []
    for f in range(8):
        keep = np.isin(labels, [i + 1 for i in range(count) if owner[i] == f])
        piece = rgba.copy()
        piece[..., 3] = np.where(keep, piece[..., 3], 0)
        img = Image.fromarray(piece, "RGBA")
        x0, y0, x1, y1 = img.getchannel("A").getbbox()
        pad = 4
        out.append(img.crop((max(0, x0 - pad), 0, min(img.width, x1 + pad), img.height)))
    return out


def blob_cells(sheet, grid=True, solid_level=200):
    """Splits a sheet into its 8 figures: the 8 biggest solid blobs are the
    figures (ordered row by row for a 4x2 grid, left to right for a strip) and
    every other visible pixel (glow, sparks, leaves) joins the nearest figure."""
    import numpy as np
    from scipy import ndimage
    rgba = np.array(sheet)
    alpha = rgba[..., 3]
    core = ndimage.binary_opening(alpha >= solid_level, iterations=2)
    labels, count = ndimage.label(ndimage.binary_dilation(core, iterations=3))
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
    boxes = ndimage.find_objects(labels)
    biggest = sorted(range(count), key=lambda i: -sizes[i])[:8]
    h = sheet.height

    def key(i):
        cy = (boxes[i][0].start + boxes[i][0].stop) / 2
        cx = boxes[i][1].start
        return ((0 if cy < h / 2 else 1) if grid else 0, cx)

    figures = sorted(biggest, key=key)
    fig_map = np.zeros(labels.shape, dtype=np.int32)
    for n, i in enumerate(figures):
        fig_map[labels == i + 1] = n + 1
    # nearest figure for every pixel
    _, (iy, ix) = ndimage.distance_transform_edt(fig_map == 0, return_indices=True)
    nearest = fig_map[iy, ix]
    out = []
    for n in range(8):
        piece = rgba.copy()
        piece[..., 3] = np.where(nearest == n + 1, alpha, 0)
        img = Image.fromarray(piece)
        x0, y0, x1, y1 = img.getchannel("A").getbbox()
        out.append(img.crop((max(0, x0 - 4), 0, min(img.width, x1 + 4), img.height)))
    return out


def body_mask(img):
    """Alpha without bright green spell arcs, so VFX do not move the feet line."""
    r, g, b, a = img.split()
    rp, gp, bp, ap = r.load(), g.load(), b.load(), a.copy()
    out = ap.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if out[x, y] and gp[x, y] > 150 and gp[x, y] > rp[x, y] + 50 and gp[x, y] > bp[x, y] + 50:
                out[x, y] = 0
    m = img.copy()
    m.putalpha(ap)
    return m


def drop_specks(img, min_pixels=8):
    """Clears opaque islands smaller than min_pixels (stray marks from generation)."""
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


def median_height(sheet_cells):
    hs = sorted(c.getchannel("A").getbbox()[3] - c.getchannel("A").getbbox()[1] for c in sheet_cells)
    return (hs[3] + hs[4]) / 2


def cells(sheet):
    w, h = sheet.size
    cw, ch = w / 4, h / 2
    for i in range(8):
        c, r = i % 4, i // 4
        yield sheet.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch)))


def torso_anchor(img):
    """Horizontal centre of the torso band: steady across run strides."""
    a = img.getchannel("A")
    x0, y0, x1, y1 = a.getbbox()
    xs, n = 0, 0
    px = a.load()
    for y in range(y0 + int((y1 - y0) * 0.25), y0 + int((y1 - y0) * 0.6)):
        for x in range(x0, x1):
            if px[x, y] > 128:
                xs += x
                n += 1
    return xs / n if n else (x0 + x1) / 2


def feet_anchor(img):
    a = img.getchannel("A")
    x0, y0, x1, y1 = a.getbbox()
    band = max(4, int((y1 - y0) * 0.18))
    xs, n = 0, 0
    px = a.load()
    for y in range(y1 - band, y1):
        for x in range(x0, x1):
            if px[x, y] > 128:
                xs += x
                n += 1
    return (x0, y0, x1, y1), (xs / n if n else (x0 + x1) / 2), y1


def clear_haze(img):
    """Drops greyish background haze (low saturation, partly transparent)."""
    import numpy as np
    px = np.array(img).astype(int)
    sat = px[..., :3].max(axis=2) - px[..., :3].min(axis=2)
    haze = (sat < 30) & (px[..., 3] < 160)
    px[..., 3] = np.where(haze, 0, px[..., 3])
    return Image.fromarray(px.astype("uint8"))


def solid(img, level):
    """Copy whose alpha keeps only the solid body (for anchoring soft art)."""
    m = img.copy()
    m.putalpha(img.getchannel("A").point(lambda v: 255 if v >= level else 0))
    return m


# How much bigger an action's silhouette is than the idle one on a hero drawn at
# one consistent scale (measured on Haldor and Runa): poses that spread the limbs
# cover a little more area.
POSE_SPREAD = {"walk": 1.0, "run": 1.05, "attack": 1.04, "jump": 1.05, "dodge_roll": 1.07, "dodge_blink": 1.1,
              "build": 1.07, "mine": 1.12, "chop": 1.12}


def body_area(cells, view):
    """Median solid body area (px) of a sheet's figures, VFX excluded."""
    import numpy as np
    return float(np.median([(np.array(view(c).getchannel("A")) >= 110).sum() for c in cells]))


def main(hero):
    spec = HEROES[hero]
    src = spec.get("src", f"docs/art/heroes/{hero}") + "/direction_sheets"
    dst = spec.get("dst", f"assets/characters/sprites/{hero}")
    os.makedirs(dst, exist_ok=True)
    cell_w, cell_h, base = spec.get("cell", (CELL_W, CELL_H, BASE))
    soft = spec.get("soft", False)
    floor = spec.get("alpha_floor", 16)
    def splitter(layout):
        if layout == "row":
            return row_cells
        if layout == "grid_blobs":
            return lambda sh: blob_cells(sh, grid=True)
        return lambda sh: list(cells(sh))

    split = splitter(spec.get("layout", "grid"))

    def load(path):
        img = load_sheet(path, floor)
        return clear_haze(img) if spec.get("haze") else img

    def anchor_view(img):
        if spec.get("ignore_green"):
            img = body_mask(img)
        if spec.get("anchor_alpha"):
            img = solid(img, spec["anchor_alpha"])
        return img

    ref_path = f"{src}/{hero}_{spec.get('reference', 'idle')}_8dir_v1.png"
    ref_sheet = load(ref_path)
    ref_cells = split(ref_sheet)
    if spec.get("reference_median"):
        ref_h = median_height([anchor_view(c) for c in ref_cells])
    else:
        bbox, _, _ = feet_anchor(ref_cells[0])
        ref_h = bbox[3] - bbox[1]
    scale = spec.get("target_h", TARGET_H) / ref_h
    ref_area = body_area(ref_cells, anchor_view) if spec.get("match_area") else 0.0
    meta = {"hero": hero, "cell": [cell_w, cell_h], "baseline": base, "height_px": spec.get("target_h", TARGET_H),
            "soft": soft, "actions": [], "sequences": spec.get("sequences", {})}
    prefix = len(hero) + 1
    groups = {}
    for path in sorted(glob.glob(f"{src}/{hero}_*_8dir_v*.png")):
        stem = os.path.basename(path)[prefix:-4]          # e.g. run_8dir_v2
        action, version = stem.rsplit("_8dir_v", 1)
        groups.setdefault(action, []).append((int(version), path))
    for action, versions in sorted(groups.items()):
        versions.sort()
        multi = len(versions) > 1
        order = spec["actions"].get(action, spec["default"])
        # Some actions of one hero come in another sheet layout (Bjorn: 1x8 strips
        # and, for build and mine, 4x2 grids).
        action_split = splitter(spec["layouts"][action]) if action in spec.get("layouts", {}) else split
        out = Image.new("RGBA", (cell_w * 8, cell_h * len(versions)), (0, 0, 0, 0))
        reference = None
        for row, (version, path) in enumerate(versions):
            # A version can come in its own cell order (Sigrid's aim sheet).
            order = spec.get("version_orders", {}).get(action, {}).get(version, spec["actions"].get(action, spec["default"]))
            sheet = load(path)
            source = action_split(sheet)
            row_scale = scale
            # Sheets drawn at different sizes: match each action's body area to the
            # reference pose (the druid's strips each came at their own scale).
            if ref_area and row == 0 and path != ref_path:
                action_scale = (ref_area / body_area(source, anchor_view)) ** 0.5 * POSE_SPREAD.get(action, 1.0)
                print("  %s %s area scale %.2f" % (hero, action, action_scale))
            if ref_area and path != ref_path:
                row_scale *= action_scale
            # Sheets of one creature can come at different canvas sizes.
            if spec.get("canvas_norm"):
                row_scale *= ref_sheet.width / sheet.width
            # Versions of one action can be drawn at slightly different sizes:
            # match each to the first version's median figure height.
            if multi:
                current = median_height([anchor_view(c) for c in source]) * (ref_sheet.width / sheet.width if spec.get("canvas_norm") else 1)
                reference = reference or current
                row_scale *= reference / current
            for i, (idx, mirror) in enumerate(order):
                cell = ImageOps.mirror(source[idx]) if mirror else source[idx]
                probe = anchor_view(cell)
                (bx0, by0, bx1, by1), fx, _ = feet_anchor(probe)
                if multi:
                    fx = torso_anchor(probe)
                # Crop the whole drawing (VFX included) but place it by the body.
                x0, y0, x1, y1 = cell.getchannel("A").getbbox()
                y1 = max(y1, by1)
                part = cell.crop((x0, y0, x1, y1))
                drop = y1 - by1   # VFX below the feet hang under the baseline
                w, h = max(1, round(part.width * row_scale)), max(1, round(part.height * row_scale))
                small = part.resize((w, h), Image.LANCZOS)
                if spec.get("sharpen"):
                    # Painted (not pixel) sources lose their ink lines when shrunk ~7x.
                    small = small.filter(ImageFilter.UnsharpMask(radius=1, percent=spec["sharpen"], threshold=2))
                if not soft:
                    r, g, b, a = small.split()
                    small = drop_specks(Image.merge("RGBA", (r, g, b, a.point(lambda v: 255 if v >= 110 else 0))))
                ox = round(cell_w / 2 - (fx - x0) * row_scale)
                oy = base - h + round(drop * row_scale)
                if ox < 0 or oy < 0 or ox + w > cell_w:
                    print("  clipped", action, row, i)
                tile = Image.new("RGBA", (cell_w, cell_h), (0, 0, 0, 0))
                tile.alpha_composite(small.crop((max(0, -ox), max(0, -oy), w, h)), (max(ox, 0), max(oy, 0)))
                out.alpha_composite(tile, (i * cell_w, row * cell_h))
        if soft:
            out.save(f"{dst}/{hero}_{action}.png")
        else:
            rgb = out.convert("RGB").quantize(colors=48, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")
            rgb.putalpha(out.getchannel("A"))
            rgb.save(f"{dst}/{hero}_{action}.png")
        meta["actions"].append(action)
        meta.setdefault("rows", {})[action] = len(versions)
    json.dump(meta, open(f"{dst}/{hero}_atlas.json", "w"), indent=1)
    print(hero, "scale", round(scale, 4), "actions", meta["actions"])


for name in (sys.argv[1:] or list(HEROES)):
    main(name)
