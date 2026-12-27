"""Acerta a cor das fotos de cima (assets/ui/map/bruto/*.png, tiradas por tests/bake_satellite_map.gd)
e grava as imagens do minimapa e do mapa M (assets/ui/map/*_satellite.png). Continua sendo a foto:
só tira pontinhos soltos, clareia, dá contraste e desfaz a beirada.

  python tools/tratar_mapa.py [world] [snow] [azhar]
"""
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import cv2
import numpy as np

MAP = Path(__file__).resolve().parent.parent / "assets/ui/map"


def soft(mask, sigma):
    return cv2.GaussianBlur(mask.astype(np.float32), (0, 0), sigma)


def no_specks(img, size=5, gap=26):
    """Pontos claros menores que `size` viram o que está em volta."""
    calm = cv2.medianBlur(img, size + 2)
    top = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.int16)
    low = cv2.morphologyEx(top.astype(np.uint8), cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (size, size)))
    k = soft(cv2.dilate((top - low > gap).astype(np.uint8), np.ones((3, 3), np.uint8)), .7)[..., None]
    return (img * (1 - k) + calm * k).astype(np.uint8)


def tone(img, gamma=1.0, contrast=1.0, colour=1.0, pivot=128):
    f = 255 * (np.arange(256) / 255) ** gamma
    out = cv2.LUT(img, np.clip((f - pivot) * contrast + pivot, 0, 255).astype(np.uint8)).astype(np.float32)
    grey = out @ np.array([.114, .587, .299], np.float32)
    return np.clip(grey[..., None] + (out - grey[..., None]) * colour, 0, 255)


def sharpen(img, amount=.45):
    return np.clip(img + (img - cv2.GaussianBlur(img, (0, 0), 1.6)) * amount, 0, 255)


def world(img):
    hsv = cv2.cvtColor(cv2.medianBlur(img, 5), cv2.COLOR_BGR2HSV)
    H, S, V = [hsv[..., i].astype(int) for i in range(3)]
    water = cv2.morphologyEx(((H > 78) & (H < 104) & (S > 90) & (V > 90)).astype(np.uint8), cv2.MORPH_OPEN, np.ones((9, 9), np.uint8))
    water = cv2.morphologyEx(water, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8))
    clean = no_specks(img)
    # Água lisa: o brilho pontilhado some, fica o degradê da profundidade.
    calm = cv2.GaussianBlur(cv2.medianBlur(cv2.medianBlur(img, 21), 21), (0, 0), 2)
    k = soft(cv2.erode(water, np.ones((7, 7), np.uint8)), 2)[..., None] * .82
    out = clean * (1 - k) + calm * k
    # Chão da mata: as manchas marrons se fundem ao verde; estrada (mais clara) e copa ficam.
    lab = cv2.cvtColor(cv2.medianBlur(img, 5), cv2.COLOR_BGR2LAB).astype(int)
    red = lab[..., 1] - 128
    dirt = ((red > -7) & (red < 9) & (H < 40) & (S > 50) & (V > 38) & (V < 112)).astype(np.uint8)
    # A estrada tem miolo claro: ela e a beirada dela não são mancha.
    road = cv2.morphologyEx(((red > 3) & (V > 104) & (S > 60)).astype(np.uint8), cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
    n, parts, stats, _ = cv2.connectedComponentsWithStats(road)
    road = (stats[:, cv2.CC_STAT_AREA] > 900)[parts] & (parts > 0)
    dirt[cv2.dilate(road.astype(np.uint8), np.ones((9, 9), np.uint8)) > 0] = 0
    dirt = cv2.morphologyEx(dirt, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    moss = (red <= -7) & (H < 80) & (V < 110) & (S > 60)
    weight = soft(moss, 30)[..., None] + 1e-3
    green = cv2.GaussianBlur(np.where(moss[..., None], out, 0).astype(np.float32), (0, 0), 30) / weight
    forest = np.clip((soft(moss | (dirt > 0), 24) - .40) * 4, 0, 1)
    k = (soft(cv2.dilate(dirt, np.ones((5, 5), np.uint8)), 2.5) * forest * .80)[..., None]
    out = out * (1 - k) + (green * 1.08 + (out - cv2.GaussianBlur(out, (0, 0), 6)) * .6) * k
    lit = tone(np.clip(out, 0, 255).astype(np.uint8), .68, 1.10, 1.16, 105)
    # Só a parte escura ganha a luz inteira; vila, areia e neve já estão claras.
    k = np.clip((150 - cv2.GaussianBlur(cv2.cvtColor(clean, cv2.COLOR_BGR2GRAY).astype(np.float32), (0, 0), 12)) / 60, 0, 1)[..., None]
    out = lit * k + tone(np.clip(out, 0, 255).astype(np.uint8), .96, 1.04, 1.02) * (1 - k)
    # Rocha em volta: menos azulada, com mais relevo.
    rock = soft((S < 70) & (V > 70) & (V < 215) & (H > 95), 6)[..., None]
    warm = tone(np.clip(out, 0, 255).astype(np.uint8), 1.12, 1.35, .45, 150) * np.array([.90, .95, .98], np.float32)
    out = out * (1 - rock * .8) + warm * rock * .8
    # O mar escurece com a distância da areia.
    sea = np.zeros_like(water)
    sea[3300:] = water[3300:]
    far = np.clip(cv2.distanceTransform(sea, cv2.DIST_L2, 5) / 620, 0, 1)[..., None] ** .8
    out = out * (1 - far * np.array([.34, .46, .75], np.float32))
    return sharpen(out)


def snow(img):
    return sharpen(tone(no_specks(img, 3, 40), 1.0, 1.36, .66, 168))


def azhar(img):
    lab = cv2.cvtColor(tone(img, 1.25, 1.05, .92, 150).astype(np.float32) / 255, cv2.COLOR_BGR2LAB)
    lab[..., 0] = np.where(lab[..., 0] > 68, 68 + (lab[..., 0] - 68) * .72, lab[..., 0])
    lab[..., 2] = np.where(lab[..., 2] > 26, 26 + (lab[..., 2] - 26) * .55, lab[..., 2])
    return sharpen(np.clip(cv2.cvtColor(lab, cv2.COLOR_LAB2BGR), 0, 1) * 255)


def edge(img, fade):
    """A beirada some aos poucos: fora do mundo o mapa M mostra o fundo escuro."""
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy)) / fade
    a = np.clip(d, 0, 1)
    return np.dstack([img, a * a * (3 - 2 * a) * 255]).astype(np.uint8)


JOBS = {"world": (world, 60), "snow": (snow, 48), "azhar": (azhar, 30)}


def make(name):
    fn, fade = JOBS[name]
    img = cv2.imdecode(np.fromfile(MAP / f"bruto/{name}.png", np.uint8), cv2.IMREAD_COLOR)
    cv2.imencode(".png", edge(fn(img), fade))[1].tofile(MAP / f"{name}_satellite.png")
    return f"{name}_satellite.png {img.shape[1]}x{img.shape[0]}"


if __name__ == "__main__":
    with ThreadPoolExecutor(3) as pool:
        for line in pool.map(make, sys.argv[1:] or list(JOBS)):
            print(line)
