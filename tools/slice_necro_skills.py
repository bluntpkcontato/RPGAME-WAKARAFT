"""Recorta as folhas de artes do Necromante (grade 3x3) e o brasão (fundo magenta)
em ícones 192x192 prontos para assets/ui/skills/ e assets/ui/art/crest_necromancer.png,
além de montar uma folha de conferência com os nomes dos arquivos.

    python tools/slice_necro_skills.py
"""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SHEETS_DIR = ROOT / "docs" / "art" / "icons" / "folhas"
SKILLS_DIR = ROOT / "assets" / "ui" / "skills"
ART_DIR = ROOT / "assets" / "ui" / "art"

SKILL_SIZE = 192
CREST_SIZE = 128

FOLHA_1 = [
    ["attack"],                    # (0, 0) Toque da Decomposição
    ["special", "plague"],         # (1, 0) Peste Necrótica (Q)
    ["dodge"],                     # (2, 0) Lampejo Sombrio (Shift)
    ["technique"],                 # (0, 1) Pacto de Ossos (T)
    ["necro_warrior"],             # (1, 1) Esqueleto Guerreiro (1)
    ["soul_drain"],                # (2, 1) Drenar Alma (2)
    ["necro_mage"],                # (0, 2) Mago Ósseo (3)
    ["bone_detonate"],             # (1, 2) Detonação Óssea (4)
    ["forgotten_army"],            # (2, 2) Exército dos Esquecidos (5)
]

FOLHA_2 = [
    ["basic_reap"],                # (0, 0) Foice Espectral
    ["basic_bonebolt"],            # (1, 0) Lança de Ossos
    ["basic_blightfan"],           # (2, 0) Sopro Pútrido
    ["basic_skull"],               # (0, 1) Crânio Explosivo
    ["crypt_hands"],               # (1, 1) Mãos da Cripta
    ["soul_spiral"],               # (2, 1) Espiral de Almas
    ["bone_prison"],               # (0, 2) Prisão de Ossos
    ["reaper_scythe"],             # (1, 2) Foice do Ceifador
    ["plague_nova"],               # (2, 2) Nova da Peste
]


def find_grid_bounds(img: Image.Image, n: int = 3):
    """Encontra os limites internos de cada célula numa grade n x n, descartando bordas/linhas escuras."""
    arr = np.asarray(img.convert("RGB"), dtype=np.float32)
    h, w, _ = arr.shape
    lum = arr.mean(axis=2)
    # Procura faixas escuras (linhas da grade) perto das posições esperadas 1/3 e 2/3
    def split_axis(profile, total):
        cuts = [0]
        for k in range(1, n):
            approx = int(round(total * k / n))
            win = max(6, total // 24)
            lo = max(0, approx - win)
            hi = min(total, approx + win)
            seg = profile[lo:hi]
            best = lo + int(np.argmin(seg))
            cuts.append(best)
        cuts.append(total)
        # Encolhe levemente cada célula para eliminar linha divisória/moldura residual
        bounds = []
        for k in range(n):
            a, b = cuts[k], cuts[k + 1]
            span = b - a
            # Detecta borda escura nas extremidades da célula (até 4% do tamanho)
            pad_max = max(3, int(span * 0.045))
            a0 = a
            while a0 < a + pad_max and profile[a0] < 18.0:
                a0 += 1
            b0 = b
            while b0 > b - pad_max and profile[b0 - 1] < 18.0:
                b0 -= 1
            # Pequena margem de segurança de 2% para cortar filetes de grade
            inset = max(2, int((b0 - a0) * 0.02))
            bounds.append((a0 + inset, b0 - inset))
        return bounds

    col_prof = lum.mean(axis=0)
    row_prof = lum.mean(axis=1)
    return split_axis(col_prof, w), split_axis(row_prof, h)


def add_skill_frame(icon: Image.Image) -> Image.Image:
    """Aplica a moldura fina padrão de assets/ui/skills/ (igual a arcanist_comet.png)."""
    out = icon.resize((SKILL_SIZE, SKILL_SIZE), Image.LANCZOS).convert("RGBA")
    d = ImageDraw.Draw(out)
    # 2px borda externa escura + 1px fio claro sutil interno (padrão dos ícones 192x192)
    d.rectangle([0, 0, SKILL_SIZE - 1, SKILL_SIZE - 1], outline=(16, 20, 18, 255), width=2)
    d.rectangle([2, 2, SKILL_SIZE - 3, SKILL_SIZE - 3], outline=(156, 178, 168, 210), width=1)
    return out


def slice_sheet(path: Path, mapping: list):
    sheet = Image.open(path).convert("RGBA")
    cols, rows = find_grid_bounds(sheet, 3)
    saved = []
    for idx, names in enumerate(mapping):
        c, r = idx % 3, idx // 3
        x0, x1 = cols[c]
        y0, y1 = rows[r]
        cell = sheet.crop((x0, y0, x1, y1))
        # Centraliza em quadrado se houver pequena diferença de proporção
        side = min(cell.width, cell.height)
        dx = (cell.width - side) // 2
        dy = (cell.height - side) // 2
        cell = cell.crop((dx, dy, dx + side, dy + side))
        framed = add_skill_frame(cell)
        for name in names:
            out_path = SKILLS_DIR / f"necromancer_{name}.png"
            framed.save(out_path)
            saved.append((name, framed))
            print(f"  saved {out_path.name}")
    return saved


def key_out_magenta(image: Image.Image) -> Image.Image:
    rgb = np.asarray(image.convert("RGB"), dtype=np.float32)
    corners = np.concatenate([
        rgb[:10, :10].reshape(-1, 3),
        rgb[:10, -10:].reshape(-1, 3),
        rgb[-10:, :10].reshape(-1, 3),
        rgb[-10:, -10:].reshape(-1, 3),
    ], axis=0)
    background = np.median(corners, axis=0)
    magenta = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
    full = max(float(min(background[0], background[2]) - background[1]), 80.0)
    alpha = np.clip(1.0 - (magenta - 22.0) / (full - 50.0), 0.0, 1.0)
    safe = np.maximum(alpha, 0.05)[..., None]
    color = np.clip((rgb - (1.0 - alpha)[..., None] * background) / safe, 0, 255)
    spill = np.clip(np.minimum(color[..., 0], color[..., 2]) - color[..., 1] - 32.0, 0, None)
    color[..., 0] -= spill
    color[..., 2] -= spill
    return Image.fromarray(np.dstack([color, alpha * 255]).astype(np.uint8))


def slice_crest(path: Path) -> Image.Image:
    keyed = key_out_magenta(Image.open(path))
    box = keyed.getchannel("A").point(lambda a: 255 if a > 35 else 0).getbbox()
    art = keyed.crop(box) if box else keyed
    side = round(max(art.size) * 1.10)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(art, ((side - art.width) // 2, (side - art.height) // 2))
    out = sq.resize((CREST_SIZE, CREST_SIZE), Image.LANCZOS)
    out_path = ART_DIR / "crest_necromancer.png"
    out.save(out_path)
    print(f"  saved {out_path.name}")
    return out


def build_preview(items: list, crest: Image.Image) -> Path:
    cols = 6
    rows = 4
    pad = 16
    tile = 160
    label_h = 26
    w = pad + cols * (tile + pad)
    h = pad + rows * (tile + label_h + pad)
    canvas = Image.new("RGBA", (w, h), (18, 22, 22, 255))
    draw = ImageDraw.Draw(canvas)
    entries = [("crest_necromancer", crest.resize((tile, tile), Image.LANCZOS))]
    seen = set()
    for name, img in items:
        if name in seen or name == "plague":
            continue
        seen.add(name)
        entries.append((f"necromancer_{name}", img.resize((tile, tile), Image.LANCZOS)))
    for i, (label, im) in enumerate(entries):
        c, r = i % cols, i // cols
        x = pad + c * (tile + pad)
        y = pad + r * (tile + label_h + pad)
        canvas.alpha_composite(im, (x, y))
        draw.text((x + 2, y + tile + 6), label, fill=(226, 232, 224, 255))
    out = SHEETS_DIR / "necromancer_corte_preview.png"
    canvas.save(out)
    print(f"  saved {out.name}")
    return out


def main():
    SKILLS_DIR.mkdir(parents=True, exist_ok=True)
    ART_DIR.mkdir(parents=True, exist_ok=True)
    items = []
    f1 = SHEETS_DIR / "necromancer_folha1.png"
    f2 = SHEETS_DIR / "necromancer_folha2.png"
    cr = SHEETS_DIR / "necromancer_crest_raw.png"
    if f1.exists():
        print("Slicing Folha 1...")
        items.extend(slice_sheet(f1, FOLHA_1))
    if f2.exists():
        print("Slicing Folha 2...")
        items.extend(slice_sheet(f2, FOLHA_2))
    crest = slice_crest(cr) if cr.exists() else Image.new("RGBA", (CREST_SIZE, CREST_SIZE))
    build_preview(items, crest)


if __name__ == "__main__":
    main()
