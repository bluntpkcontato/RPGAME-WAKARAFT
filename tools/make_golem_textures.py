"""Pedra rachada, musgo e âmbar do golem das runas (texturas que se repetem sem emenda).
    python tools/make_golem_textures.py   -> assets/enemies/textures/golem_*.png
"""
import cv2, numpy as np
from scipy.spatial import cKDTree

N, OUT = 512, "assets/enemies/textures/golem_"
rng = np.random.default_rng(11)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N


def noise(freq, seed, octaves=4, gain=.5):
    """Ruído de valor periódico, de -1 a 1."""
    r, out, amp, tot = np.random.default_rng(seed), np.zeros((N, N), np.float32), 1., 0.
    for _ in range(octaves):
        g = r.uniform(-1, 1, (freq, freq)).astype(np.float32)
        g = np.pad(g, ((2, 3), (2, 3)), mode="wrap")
        big = cv2.warpAffine(g, np.float32([[N / freq, 0, -2 * N / freq], [0, N / freq, -2 * N / freq]]), (N, N), flags=cv2.INTER_CUBIC)
        out += big * amp
        tot += amp
        amp, freq = amp * gain, freq * 2
    return out / tot


def cells(n, seed, warp=.03):
    """Distância à divisa entre células (rachaduras) e o número da célula."""
    p = np.random.default_rng(seed).uniform(0, 1, (n, 2))
    tiled = np.concatenate([p + (i, j) for i in (-1, 0, 1) for j in (-1, 0, 1)])
    q = np.stack([xx + warp * noise(6, seed + 1), yy + warp * noise(6, seed + 2)], -1).reshape(-1, 2)
    d, k = cKDTree(tiled).query(q, k=2)
    return (d[:, 1] - d[:, 0]).reshape(N, N), (k[:, 0] % n).reshape(N, N)


def normal(h, power):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * power
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * power
    n = np.dstack([-dx, dy, np.ones_like(h)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5


def save(name, rgb):
    cv2.imwrite(OUT + name + ".png", (np.clip(rgb, 0, 1)[..., ::-1] * 255).astype(np.uint8))


sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

# --- pedra: placas de tom diferente, poucas rachaduras fundas, muitas finas falhadas, lascas e ferrugem ---
d1, k1 = cells(7, 3, .05)
d2, _ = cells(26, 9, .035)
broken = sm(-.05, .30, noise(5, 21))                       # as rachaduras finas somem em trechos
deep = (1 - sm(.004, .016, d1)) * sm(-.35, .05, noise(4, 5))
thin = (1 - sm(.002, .009, d2)) * broken
lip = np.clip((1 - sm(.012, .034, d1)) * sm(-.35, .05, noise(4, 5)) - deep, 0, 1)
tone = np.random.default_rng(4).uniform(-.10, .10, 7)[k1]
rough = noise(10, 31, 5, .6)
pits = sm(.42, .60, noise(40, 41, 2))
h = .5 + .22 * noise(5, 51) + .10 * rough + tone * .5 - .9 * deep - .45 * thin - .22 * pits
v = .80 + tone + .13 * noise(5, 51) + .10 * rough - .50 * deep - .30 * thin - .16 * pits + .20 * lip
patina, rust = sm(.02, .45, noise(4, 61)), sm(.12, .5, noise(7, 71)) * .8
rgb = v[..., None] * np.float32([1, 1, 1])
rgb = rgb * (1 + patina[..., None] * (np.float32([.93, 1.05, .95]) - 1)) * (1 + rust[..., None] * (np.float32([1.16, 1.0, .82]) - 1))
save("stone", rgb)
save("stone_n", normal(h, 5.0))

# --- musgo: tufos de folhinhas em três alturas ---
leaf, bright = np.zeros((N, N), np.float32), np.zeros((N, N), np.float32)
for layer, (count, size) in enumerate(((1500, 13), (1300, 11), (900, 9))):
    for x, y, a, c in np.random.default_rng(80 + layer).uniform(0, 1, (count, 4)):
        for ox in (0, N) if x * N < 20 else ((0, -N) if x * N > N - 20 else (0,)):
            for oy in (0, N) if y * N < 20 else ((0, -N) if y * N > N - 20 else (0,)):
                at = (int(x * N + ox), int(y * N + oy))
                cv2.ellipse(leaf, at, (size, size // 2), a * 360, 0, 360, .35 + layer * .22 + c * .2, -1)
                cv2.ellipse(leaf, at, (size, size // 2), a * 360, 0, 360, .10 + layer * .12, 1)
bright = cv2.GaussianBlur(leaf, (0, 0), .8) + .12 * noise(5, 91)
save("moss", np.dstack([.56 + .50 * bright, .56 + .50 * bright, .48 + .42 * bright]))
save("moss_n", normal(cv2.GaussianBlur(leaf, (0, 0), 1.2), 3.0))

# --- âmbar: veias claras num fundo de brasa ---
e1, _ = cells(16, 101, .06)
vein = 1 - sm(.0, .07, e1)
glow = np.clip(.62 + .30 * noise(5, 111) + .55 * vein, 0, 1.2)
save("amber", np.dstack([.82 + .30 * glow, .50 + .56 * glow * glow, .10 + .66 * glow ** 4]))
