"""Acaba os ícones de armadura: recorta, junta luvas/botas, contorno escuro e 128x128.
    godot --path . --script res://tests/item_icon_render.gd -- <pasta_crua>
    python tools/pintar_armaduras/icones.py <pasta_crua> assets/ui/icons
"""
import glob, os, sys
import cv2
import numpy as np
from scipy import ndimage

def bbox(al):
    y, x = np.where(al > 8)
    return y.min(), y.max() + 1, x.min(), x.max() + 1

def crop(a):
    y0, y1, x0, x1 = bbox(a[..., 3])
    return a[y0:y1, x0:x1]

def pair(a):
    """Luvas saem afastadas (uma em cada braço): aproxima as duas, maiores e uma à frente da outra."""
    y0, y1, x0, x1 = bbox(a[..., 3])
    cols = np.where((a[..., 3] > 8).any(0))[0]
    gaps = np.diff(cols)
    cut = cols[gaps.argmax()] + 1
    parts = []
    for p in (a[:, :cut], a[:, cut:]):
        lab, n = ndimage.label(p[..., 3] > 8)   # caquinhos soltos ficam de fora
        big = 1 + np.argmax(ndimage.sum_labels(np.ones_like(lab), lab, range(1, n + 1)))
        q = p.copy(); q[lab != big] = 0
        parts.append(crop(q))
    l, r = parts
    h = max(l.shape[0], r.shape[0]); gap = int(h * .06); drop = int(h * .16)
    out = np.zeros((h + drop, l.shape[1] + r.shape[1] + gap, 4), a.dtype)
    out[:l.shape[0], :l.shape[1]] = l
    out[drop:drop + r.shape[0], l.shape[1] + gap:] = r
    return out

def finish(a, size=128):
    a = a.astype("f4") / 255
    a[..., :3] *= a[..., 3:]
    k = size * 4; m = int(k * .055)
    s = (k - 2 * m) / max(a.shape[:2])
    a = cv2.resize(a, None, fx=s, fy=s, interpolation=cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC).clip(0, 1)
    c = np.zeros((k, k, 4), "f4"); y, x = (k - a.shape[0]) // 2, (k - a.shape[1]) // 2
    c[y:y + a.shape[0], x:x + a.shape[1]] = a
    al = c[..., 3:]; rgb = c[..., :3] / np.maximum(al, 1e-3)
    lum = float(np.median(rgb.max(2)[al[..., 0] > .9]))   # sets escuros sobem um pouco para ler na mochila
    rgb = rgb.clip(0, 1) ** np.clip(1 + (lum - .5) * .9, .72, 1.0)
    line = ndimage.gaussian_filter(cv2.dilate(al[..., 0], cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))), 1.2)[..., None]
    pre = rgb * al + np.array([.05, .06, .09], "f4") * line * (1 - al)
    ta = al + line * (1 - al)
    o = cv2.resize(np.dstack([pre, ta]), (size, size), interpolation=cv2.INTER_AREA)
    return (np.dstack([o[..., :3] / np.maximum(o[..., 3:], 1e-3), o[..., 3:]]).clip(0, 1) * 255 + .5).astype("u1")

if __name__ == "__main__":
    src, dst = sys.argv[1:3]
    for f in sorted(glob.glob(os.path.join(src, "*.png"))):
        a = cv2.imread(f, cv2.IMREAD_UNCHANGED); n = os.path.basename(f)
        cv2.imwrite(os.path.join(dst, n), finish(pair(a) if "_gloves" in n else crop(a)))
