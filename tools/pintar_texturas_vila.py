"""Pinta as texturas da vila e do castelo (pedra aparelhada, telha de escama e calçada).
Sem foto: blocos de cor com luz na quina de cima, no mesmo jeito das casas e do herói.
    python tools/pintar_texturas_vila.py
Tudo se repete sem emenda. A cor é clara e neutra: o tom final vem do material."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "world", "vila")
N = 1024
rng = np.random.default_rng(1225)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


def soft(sigma, seed):
    n = np.random.default_rng(seed).standard_normal((N, N)).astype(np.float32)
    n = gaussian_filter(n, sigma, mode="wrap")
    return n / np.abs(n).max()


def save(name, rgb, height, strength):
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_cor.png"))
    h = gaussian_filter(height, 1.6, mode="wrap") * strength
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    n = np.dstack([-dx, dy, np.ones_like(h)])      # verde para cima, como o Godot espera
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_nor.png"))
    print(name, "media", rgb.reshape(-1, 3).mean(0).round(3))


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ashlar():
    """4 m de lado, 8 fiadas de 0,5 m."""
    rows, tall = 8, N // 8
    wob = soft(26, 1) * 7
    rgb = np.zeros((N, N, 3), np.float32)
    high = np.zeros((N, N), np.float32)
    mortar = np.array([0.60, 0.54, 0.48])
    rgb[:] = mortar
    wash, grain = soft(34, 2), soft(5, 3)
    for r in range(rows):
        cuts, x = [], 0
        while N - x > 330:
            w = int(rng.integers(150, 270))
            cuts.append((x, w)); x += w
        cuts += [(x, (N - x) // 2), (x + (N - x) // 2, N - x - (N - x) // 2)] if N - x > 280 else [(x, N - x)]
        shift = int(rng.integers(0, N))
        for x0, w in cuts:
            lx = (xx + wob - x0 - shift) % N
            ly = (yy + np.roll(wob, 300, 1) * 0.6 - r * tall) % N
            cx, cy = w / 2, tall / 2
            px, py = np.abs(((lx - cx + N / 2) % N) - N / 2), np.abs(((ly - cy + N / 2) % N) - N / 2)
            rad = 15
            qx, qy = px - (w / 2 - 4.5 - rad), py - (tall / 2 - 4.5 - rad)
            d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad
            m = step(1.2, -1.2, d)
            if not m.any():
                continue
            v = np.clip(ly / tall, 0, 1)
            tone = rng.uniform(0.83, 0.97)
            hue = rng.choice([[1.0, 0.985, 0.95], [1.0, 0.97, 0.92], [0.985, 0.985, 0.98], [1.0, 0.965, 0.94]])
            col = tone * (1.05 - 0.13 * v) + wash * 0.05 + grain * 0.025
            inside = -d
            top = step(17, 3, inside) * step(0.42, 0.06, v)
            low = step(20, 2, inside) * step(0.60, 0.96, v)
            col = col + top * 0.09 - low * 0.15
            block = col[..., None] * np.array(hue)
            block -= (low[..., None] * np.array([0.00, 0.012, -0.012]))
            rgb = rgb * (1 - m[..., None]) + block * m[..., None]
            high = np.maximum(high, step(0, 15, inside) * (0.86 + 0.14 * tone))
    save("pedra", rgb, high, 9.0)


def scales():
    """2,56 m de lado, 8 x 8 escamas de 0,32 m; a ponta redonda aponta para baixo."""
    k = 8; s = N / k
    rgb = np.zeros((N, N, 3), np.float32); high = np.zeros((N, N), np.float32)
    grain = soft(6, 5)
    for r in range(-1, k + 1):          # de cima para baixo? a de cima cobre a de baixo: pinta de baixo para cima
        row = k - 1 - r
        for c in range(k):
            t = np.random.default_rng((row % k) * 31 + c * 7 + 5)
            tone = t.uniform(0.70, 0.98); cool = t.uniform(-0.05, 0.05)
            cx = (c + 0.5 + 0.5 * (row % 2)) * s
            lx = ((xx - cx + N / 2) % N) - N / 2
            ly = yy - row * s                # 0 no alto da escama; ela desce 1,45 fiada
            half = s * 0.485
            flat = s * 0.86
            d = np.where(ly < flat, np.abs(lx) - half, np.hypot(lx, (ly - flat) * 0.92) - half)
            d = np.where(ly < -2, 99, d)
            m = step(1.0, -1.0, d)
            v = np.clip(ly / (s * 1.4), 0, 1)
            rim = step(11, 3, -d) * step(0.45, 0.9, v)
            col = tone * (0.66 + 0.40 * v) + rim * 0.13 + grain * 0.03
            shade = step(16, 0, d) * step(-2, 6, ly) * (d > 0)      # sombra que a ponta joga na fiada de baixo
            rgb *= (1 - 0.45 * shade[..., None] * (1 - m[..., None]))
            tint = np.array([1.0 - cool, 1.0, 1.0 + cool])
            rgb = rgb * (1 - m[..., None]) + (col[..., None] * tint) * m[..., None]
            high = high * (1 - m) + (0.35 + 0.65 * v) * step(0, 8, -d) * m
    save("escama", rgb, high, 9.0)


def cobbles():
    """4 m de lado, lajotas redondas de ~0,45 m com musgo nas frestas."""
    k = 9; s = N / k
    pts = np.array([[(i + 0.5 + 0.5 * (j % 2) * 0.9 + rng.uniform(-0.24, 0.24)) * s, (j + 0.5 + rng.uniform(-0.22, 0.22)) * s]
                    for j in range(k) for i in range(k)], np.float32) % N
    wx, wy = xx + soft(30, 8) * 11, yy + soft(30, 9) * 11
    f1 = np.full((N, N), 9e9, np.float32); idx = np.zeros((N, N), int)
    alld = []
    for i, (px, py) in enumerate(pts):
        dx = ((wx - px + N / 2) % N) - N / 2; dy = ((wy - py + N / 2) % N) - N / 2
        alld.append((dx, dy))
        d = dx * dx + dy * dy
        near = d < f1
        f1 = np.where(near, d, f1); idx = np.where(near, i, idx)
    edge = np.full((N, N), 999.0, np.float32)      # distância até a divisa das duas pedras
    ax = np.choose(0, [np.take_along_axis(np.stack([a[0] for a in alld]), idx[None], 0)[0]])
    ay = np.take_along_axis(np.stack([a[1] for a in alld]), idx[None], 0)[0]
    for i, (dx, dy) in enumerate(alld):
        ex, ey = dx - ax, dy - ay
        l = np.hypot(ex, ey)
        e = np.where(l > 1, ((dx + ax) * ex + (dy + ay) * ey) * 0.5 / np.maximum(l, 1), 999)
        edge = np.minimum(edge, np.where(idx == i, 999, e))
    tones = rng.uniform(0.76, 0.98, len(pts)); hues = np.array([[1, .97, .91], [1, .94, .86], [.97, .97, .97], [.98, .98, .94]])[rng.integers(0, 4, len(pts))]
    m = step(5.0, 8.5, edge)
    v = np.clip(ay / s + 0.5, 0, 1)
    col = tones[idx] * (1.05 - 0.14 * v) + soft(28, 10) * 0.05 + soft(5, 11) * 0.03
    col += step(24, 9, edge) * step(0.5, 0.15, v) * 0.08 - step(26, 8, edge) * step(0.5, 0.85, v) * 0.13
    moss = step(-0.1, 0.35, soft(48, 12))[..., None]
    joint = np.array([0.47, 0.41, 0.33]) * (1 - moss) + np.array([0.39, 0.45, 0.24]) * moss
    rgb = joint * (1 - m[..., None]) + (col[..., None] * hues[idx]) * m[..., None]
    save("calcada", rgb, step(4, 26, edge), 9.0)


ashlar(); scales(); cobbles()
old = np.asarray(Image.open(os.path.join(OUT, "../../third_party/poly-haven/cobblestone_floor_08_diff_1k.jpg")).convert("RGB")) / 255
print("calcada antiga media", old.reshape(-1, 3).mean(0).round(3))
