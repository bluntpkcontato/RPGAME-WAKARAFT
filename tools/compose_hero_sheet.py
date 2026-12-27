"""Monta a ficha do personagem a partir das capturas de tests/created_hero_capture.gd.

Todas as vistas têm a mesma escala (câmera ortográfica, mesmo tamanho de quadro),
então a ficha só alinha o chão, recorta as sobras e desenha a régua de altura e as
linhas guia (topo da cabeça, olhos, queixo, ombro, cintura, joelho, chão).
Uso: python tools/compose_hero_sheet.py <pasta das capturas>
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SHEET_SIZE = 2.2          # metros de altura do quadro (igual ao teste)
CENTER_Y = SHEET_SIZE * 0.5 - 0.12
ORDER = [("frente", "Frente"), ("tres_quartos", "3/4"), ("perfil", "Perfil"),
         ("costas", "Costas"), ("isometrica", "Câmera do jogo")]
GUIDES = [(1.80, "topo"), (1.68, "olhos"), (1.57, "queixo"), (1.45, "ombro"),
          (1.02, "cintura"), (0.50, "joelho"), (0.0, "chão")]
FACES = ["frente", "tres_quartos", "perfil", "costas"]


def font(size):
    for name in ("segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def main(folder: Path):
    shots = [Image.open(folder / f"ficha_{k}.png").convert("RGB") for k, _ in ORDER]
    w, h = shots[0].size
    px_per_m = h / SHEET_SIZE

    def y_of(m):  # metros -> pixel (vistas laterais; a isométrica não usa as guias)
        return int(h * 0.5 - (m - CENTER_Y) * px_per_m)

    crop_w = int(w * 0.62)
    x0 = (w - crop_w) // 2
    top = 70
    ruler = 90
    face_h = 300
    out = Image.new("RGB", (ruler + crop_w * len(shots), top + h + face_h + 20), "#a3a3a0")
    d = ImageDraw.Draw(out)
    f_title, f_small = font(26), font(16)
    for i, (img, (_, label)) in enumerate(zip(shots, ORDER)):
        ox = ruler + i * crop_w
        out.paste(img.crop((x0, 0, x0 + crop_w, h)), (ox, top))
        d.text((ox + crop_w // 2, top - 38), label, fill="#1b1916", font=f_title, anchor="mm")
        if i:
            d.line([(ox, top), (ox, top + h)], fill="#8c8c88", width=1)
    # linhas guia só sobre as 4 vistas ortogonais à altura (a isométrica é inclinada)
    guide_end = ruler + crop_w * 4
    for m, label in GUIDES:
        y = top + y_of(m)
        for x in range(ruler, guide_end, 12):
            d.line([(x, y), (x + 6, y)], fill="#5f6b78", width=1)
        d.text((ruler - 8, y), f"{label} {m:.2f}", fill="#1b1916", font=f_small, anchor="rm")
    # rostos de perto, mesma regra de luz
    fw = (out.width - ruler) // len(FACES)
    for i, k in enumerate(FACES):
        p = folder / f"rosto_{k}.png"
        if p.exists():
            im = Image.open(p).convert("RGB")
            s = min(im.size)
            im = im.crop(((im.width - s) // 2, (im.height - s) // 2,
                          (im.width + s) // 2, (im.height + s) // 2)).resize((face_h, face_h))
            out.paste(im, (ruler + i * fw + (fw - face_h) // 2, top + h + 10))
    out.save(folder / "ficha_personagem.png")
    print("ficha:", folder / "ficha_personagem.png", out.size)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
