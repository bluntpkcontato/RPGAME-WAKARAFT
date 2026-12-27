"""Arco do Patrulheiro, passo 1 (Python comum): do desenho ao relevo.

    python tools/blender/ranger_bow_relief.py

Recorta a silhueta de docs/art/hero_creator/armas/arco.png, tira a corda (ela é feita no
jogo, para poder puxar), põe o arco em pé e dá volume. Saída em docs/art/hero_creator/armas:
arco_malha.npz e arco_textura.png, lidos pelo ranger_bow.py no Blender.
Coordenadas já no padrão do Godot: origem no punho, +Y para cima, +X para o lado da corda.
"""
import os

import cv2
import numpy as np
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = os.path.join(ROOT, "docs", "art", "hero_creator", "armas")
LENGTH = 1.30                              # ponta a ponta, em metros
STRING = ((828.0, 170.0), (508.0, 1262.0))  # onde a corda amarra, no desenho
STEP = 3                                   # um vértice a cada 3 pixels

image = cv2.imread(os.path.join(DIR, "arco.png"))
h, w = image.shape[:2]

# silhueta: grabCut separa o arco do fundo escuro
gc = np.zeros((h, w), np.uint8)
background = np.zeros((1, 65))
foreground = np.zeros((1, 65))
cv2.grabCut(image, gc, (160, 15, 730, 1470), background, foreground, 6, cv2.GC_INIT_WITH_RECT)
mask = np.isin(gc, (cv2.GC_FGD, cv2.GC_PR_FGD)).astype(np.uint8)

# apara a sombra do desenho: pixels quase pretos ligados ao lado de fora (sobra um fio
# de contorno, devolvido pela dilatação)
dark = (cv2.cvtColor(image, cv2.COLOR_BGR2HSV)[..., 2] < 62) | (mask == 0)
labels, count = ndimage.label(dark)
outside = labels == labels[0, 0]
solid = ((mask > 0) & ~outside).astype(np.uint8)
mask = cv2.dilate(solid, np.ones((5, 5), np.uint8)) & mask
# fecha as mordidas que o corte abre onde há sombra sobre a madeira
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (25, 25)))

# tira a corda: só o que é fino E está perto da reta entre as duas amarras
thick = cv2.morphologyEx(mask, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (19, 19)))
yy, xx = np.mgrid[0:h, 0:w]
(x0, y0), (x1, y1) = STRING
away = np.abs((x1 - x0) * (yy - y0) - (y1 - y0) * (xx - x0)) / np.hypot(x1 - x0, y1 - y0)
mask[(away < 18) & (thick == 0)] = 0
labels, count = ndimage.label(mask)
mask = (labels == 1 + np.argmax(ndimage.sum(mask, labels, range(1, count + 1)))).astype(np.uint8)
mask = ndimage.binary_fill_holes(mask).astype(np.uint8)

# põe em pé (a corda fica na vertical)
angle = np.degrees(np.arctan2(x0 - x1, y1 - y0))
side = int(np.hypot(w, h)) + 4
m = cv2.getRotationMatrix2D((w / 2, h / 2), angle, 1.0)
m[0, 2] += side / 2 - w / 2
m[1, 2] += side / 2 - h / 2
image = cv2.warpAffine(image, m, (side, side), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
mask = (cv2.warpAffine(mask * 255, m, (side, side), flags=cv2.INTER_LINEAR) > 127).astype(np.uint8)
nocks = [m @ np.array([x, y, 1.0]) for x, y in STRING]

ys, xs = np.nonzero(mask)
box = (xs.min() - 6, ys.min() - 6, xs.max() + 7, ys.max() + 7)
image = image[box[1]:box[3], box[0]:box[2]]
mask = mask[box[1]:box[3], box[0]:box[2]]
nocks = [n - np.array(box[:2]) for n in nocks]
h, w = mask.shape
scale = LENGTH / (ys.max() - ys.min())

# punho = o couro vermelho
hsv = cv2.cvtColor(image, cv2.COLOR_BGR2HSV)
red = (mask > 0) & ((hsv[..., 0] < 8) | (hsv[..., 0] > 172)) & (hsv[..., 1] > 190) & (hsv[..., 2] > 70)
red = ndimage.binary_opening(red, iterations=3)
labels, count = ndimage.label(red)
red = labels == 1 + np.argmax(ndimage.sum(red, labels, range(1, count + 1)))
grip_y, grip_x = (float(v.mean()) for v in np.nonzero(red))

# textura: as cores da borda escorrem para fora, para o fundo não aparecer na beirada
inside = cv2.erode(mask, np.ones((3, 3), np.uint8))
near = ndimage.distance_transform_edt(inside == 0, return_indices=True)[1]
cv2.imwrite(os.path.join(DIR, "arco_textura.png"), image[near[0], near[1]])

# volume: seção arredondada, proporcional à largura de cada trecho
dist = ndimage.distance_transform_edt(mask)
radius = ndimage.maximum_filter(dist, size=55)
radius = ndimage.gaussian_filter(radius, 6)
radius = np.maximum(radius, dist)
half = np.sqrt(np.clip(dist * (2 * radius - dist), 0, None))
half = np.minimum(half * 0.72, 30.0)
half = ndimage.gaussian_filter(half, 2.0)

# malha em grade
gy, gx = np.mgrid[0:h:STEP, 0:w:STEP]
keep = mask[gy, gx] > 0
quad = keep[:-1, :-1] & keep[1:, :-1] & keep[1:, 1:] & keep[:-1, 1:]
index = -np.ones(gy.shape, int)
used = np.zeros(gy.shape, bool)
for dy, dx in ((0, 0), (1, 0), (1, 1), (0, 1)):
    used[dy:dy + quad.shape[0], dx:dx + quad.shape[1]] |= quad
index[used] = np.arange(used.sum())
flat = np.stack([gx[used], gy[used]], 1).astype(float)
rows, cols = np.nonzero(quad)
faces = np.stack([index[rows, cols], index[rows + 1, cols], index[rows + 1, cols + 1], index[rows, cols + 1]], 1)

# borda = arestas usadas uma vez só; alisa o contorno e zera a espessura ali
edges = np.sort(np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 3]], faces[:, [3, 0]]]), 1)
unique, times = np.unique(edges, axis=0, return_counts=True)
rim = unique[times == 1]
border = np.zeros(len(flat), bool)
border[rim.ravel()] = True
for _ in range(8):
    total = np.zeros_like(flat)
    n = np.zeros(len(flat))
    for a, b in ((0, 1), (1, 0)):
        np.add.at(total, rim[:, a], flat[rim[:, b]])
        np.add.at(n, rim[:, a], 1)
    flat[border] = flat[border] * 0.5 + total[border] / n[border, None] * 0.5
depth = half[np.clip(flat[:, 1].astype(int), 0, h - 1), np.clip(flat[:, 0].astype(int), 0, w - 1)]
depth[border] = 0.0

verts = np.stack([(flat[:, 0] - grip_x) * scale, (grip_y - flat[:, 1]) * scale, depth * scale], 1)
# verso: cópia espelhada em Z, dividindo os vértices da borda com a frente
back_index = np.arange(len(verts))
back_index[~border] = len(verts) + np.arange((~border).sum())
back = verts[~border] * np.array([1, 1, -1])
uv = np.stack([flat[:, 0] / w, 1.0 - flat[:, 1] / h], 1)
all_verts = np.concatenate([verts, back])
all_uv = np.concatenate([uv, uv[~border]])
all_faces = np.concatenate([faces, back_index[faces][:, ::-1]])

nock = np.array([[(n[0] - grip_x) * scale, (grip_y - n[1]) * scale, 0.0] for n in nocks])
np.savez(os.path.join(DIR, "arco_malha.npz"), verts=all_verts, uv=all_uv, faces=all_faces, nocks=nock)
print("ARCO vertices=%d faces=%d altura=%.2f amarras=%s" % (len(all_verts), len(all_faces),
      all_verts[:, 1].max() - all_verts[:, 1].min(), np.round(nock, 3).tolist()))
