"""Cabelo e barba do herói como volumes esculpidos (SDF), não como pontas soltas.

Cabelo = massa sobre o crânio (cabeça dilatada acima da linha do cabelo) + mechas agrupadas
(cones arredondados curvos) fundidas à massa com transição suave. A malha é a envoltória
externa desse volume, vista do centro da cabeça: uma única superfície limpa, com o contorno
das mechas recortado com precisão (bissecção na borda).

Barba = pele dilatada só na região da barba, com a espessura caindo a zero nas bordas
(integra com bochecha e queixo) e volume extra no queixo.
"""
import math
import random

import numpy as np
from mathutils import Vector

from hero_head import _cone, _smin  # noqa: E402  (mesmo diretório, carregado pelo build)

TAU = math.tau


def _ss(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _interp_angle(alpha, keys):
    """keys: [(graus, valor), ...] de 0 (frente) a 180 (nuca); simétrico."""
    a = np.degrees(np.abs(np.arctan2(np.sin(alpha), np.cos(alpha))))
    xs = [k[0] for k in keys]
    ys = [k[1] for k in keys]
    return np.interp(a, xs, ys)


def azimuth(p):
    # 0 = frente (-Y), pi/2 = lateral, pi = nuca
    return np.arctan2(p[:, 0], -(p[:, 1] - 0.012))


# --------------------------------------------------------------------------------------
# corte de teste: curto bagunçado com volume e franja até a sobrancelha
# --------------------------------------------------------------------------------------
CUT_MESSY = {
    "hairline": [(0, 1.740), (30, 1.732), (55, 1.722), (80, 1.708), (100, 1.680),
                 (125, 1.640), (150, 1.600), (180, 1.588)],
    "thick_side": 0.0045, "thick_top": 0.0105,
    "clumps": 52, "seed": 5,
    "len_front": (0.046, 0.060), "len_side": (0.026, 0.044), "len_back": (0.036, 0.050),
    "len_top": (0.034, 0.046),
    "r_root": (0.0085, 0.0115), "r_tip": 0.0020, "lift": 0.22, "gravity": 0.85,
    "sweep": 0.9,
    "fringe_min_z": 1.704,
    "k_clump": 0.0070,
}


def hair_sdf(head, cut=CUT_MESSY):
    rng = random.Random(cut["seed"])
    keys = cut["hairline"]

    def base(p):
        z = p[:, 2]
        t = cut["thick_side"] + (cut["thick_top"] - cut["thick_side"]) * _ss(z, 1.70, 1.80)
        d = head(p) - t
        region = _interp_angle(azimuth(p), keys) - z      # > 0 abaixo da linha
        return -_smin(-d, -region, 0.004)

    # mechas: raízes espalhadas no couro cabeludo, crescendo a partir da coroa
    crown = np.array([0.0, 0.035, 1.802])
    clumps = []
    tries = 0
    while len(clumps) < cut["clumps"] and tries < 4000:
        tries += 1
        al = rng.uniform(-math.pi, math.pi)
        el = rng.uniform(-0.35, 1.45)
        dirv = np.array([math.sin(al) * math.cos(el), -math.cos(al) * math.cos(el), math.sin(el)])
        c0 = np.array([0.0, 0.012, 1.69])
        ts = np.arange(0.0, 0.16, 0.001)
        pts = c0 + ts[:, None] * dirv
        v = head(pts)
        i = int(np.argmax(v > 0))
        if i == 0:
            continue
        root = pts[i]
        hl = _interp_angle(np.array([al]), keys)[0]
        if root[2] < hl + 0.004:
            continue
        e = 0.0005
        g = np.array([head(np.array([root + [e, 0, 0]]))[0] - head(np.array([root - [e, 0, 0]]))[0],
                      head(np.array([root + [0, e, 0]]))[0] - head(np.array([root - [0, e, 0]]))[0],
                      head(np.array([root + [0, 0, e]]))[0] - head(np.array([root - [0, 0, e]]))[0]])
        n = g / np.linalg.norm(g)
        radial = root - crown
        radial -= n * radial.dot(n)
        if np.linalg.norm(radial) < 1e-4:
            radial = np.array([rng.uniform(-1, 1), -1.0, 0.0])
        radial /= np.linalg.norm(radial)
        jit = np.array([rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)]) * 0.30
        jit -= n * jit.dot(n)
        up_f = max(0.0, min(1.0, (root[2] - 1.70) / 0.09))
        if -math.cos(al) > 0.3:
            # franja penteada para o lado (não forma cortina reta)
            radial = radial + np.array([cut.get("sweep", 0.0), 0.0, 0.0])
            radial -= n * radial.dot(n)
            radial /= np.linalg.norm(radial)
        d = radial + jit + n * cut["lift"] * rng.uniform(0.6, 1.3) * (0.3 + 0.7 * up_f)
        d /= np.linalg.norm(d)
        front = -math.cos(al)
        top = (root[2] - 1.74) / 0.06
        if top > 0.5:
            L = rng.uniform(*cut["len_top"])
        elif front > 0.55:
            L = rng.uniform(*cut["len_front"])
        elif front < -0.4:
            L = rng.uniform(*cut["len_back"])
        else:
            L = rng.uniform(*cut["len_side"])
        thick_here = cut["thick_side"] + (cut["thick_top"] - cut["thick_side"]) * max(0.0, min(1.0, (root[2] - 1.70) / 0.10))
        r0 = rng.uniform(*cut["r_root"])
        p0 = root + n * (thick_here * 0.4)
        grav = np.array([0.0, 0.0, -1.0]) * cut["gravity"]
        p1 = p0 + d * L * 0.5 + grav * L * 0.12
        p2 = p0 + d * L + grav * L * 0.45
        # franja não desce além da sobrancelha: encurta a mecha toda
        for q in (p1, p2):
            pass
        # limite da franja varia por mecha e sobe no lado para onde ela é penteada
        fz = cut["fringe_min_z"] + rng.uniform(0.0, 0.014) + 0.010 * max(0.0, min(1.0, p2[0] / 0.06))
        if front > 0.2 and abs(p2[0]) < 0.085 and p2[2] < fz:
            k = max(0.2, (p0[2] - fz) / max(1e-4, p0[2] - p2[2]))
            p1 = p0 + (p1 - p0) * k
            p2 = p0 + (p2 - p0) * k
        # nada atravessa o rosto/orelha: as pontas ficam fora da pele
        for q in (p1, p2):
            hv = head(np.array([q]))[0]
            if hv < thick_here * 0.6:
                q += n * (thick_here * 0.6 - hv)
        rm = r0 * 0.62
        clumps.append((p0, p1, p2, r0, rm, cut["r_tip"]))

    k = cut["k_clump"]

    def f(p):
        p = np.atleast_2d(np.asarray(p, float))
        d = base(p)
        for p0, p1, p2, r0, rm, rt in clumps:
            a = _cone(p, p0, p1, r0, rm)
            b = _cone(p, p1, p2, rm, rt)
            d = _smin(d, _smin(a, b, 0.003), k)
        return d
    f.clumps = clumps
    return f


# --------------------------------------------------------------------------------------
# envoltória: malha da superfície externa vista de um centro
# --------------------------------------------------------------------------------------
def _march_in(sdf, origin, dirs, r_max=0.19, step=0.0010):
    """Primeiro ponto de dentro (sdf < 0) vindo de fora, em cada direção."""
    ts = np.arange(r_max, 0.0, -step)
    n = len(dirs)
    hit = np.full(n, np.nan)
    chunk = 600
    for s in range(0, n, chunk):
        dd = dirs[s:s + chunk]
        pts = origin + dd[:, None, :] * ts[None, :, None]
        vals = sdf(pts.reshape(-1, 3)).reshape(len(dd), len(ts))
        inside = vals < 0
        idx = np.argmax(inside, axis=1)
        ok = inside[np.arange(len(dd)), idx] & (idx > 0)
        i1 = np.maximum(idx, 1)
        v0 = vals[np.arange(len(dd)), i1 - 1]
        v1 = vals[np.arange(len(dd)), i1]
        t = ts[i1 - 1] - step * v0 / np.maximum(v0 - v1, 1e-12)
        hit[s:s + chunk][ok] = t[ok]
    return hit


def envelope(sdf, owner, origin, n_az=168, n_el=84, el_range=(-1.05, 1.555), refine=9):
    """Malha (verts, faces) da casca externa onde owner(p) é verdadeiro.

    owner(p) -> bool[] diz se o ponto atingido pertence à peça (cabelo e não pele, p.ex.).
    Na borda, a direção é bisseccionada até o limite real (contorno limpo).
    """
    origin = np.asarray(origin, float)
    az = np.linspace(-math.pi, math.pi, n_az, endpoint=False)
    el = np.linspace(el_range[0], el_range[1], n_el)
    A, E = np.meshgrid(az, el)
    dirs = np.stack([np.sin(A) * np.cos(E), -np.cos(A) * np.cos(E), np.sin(E)], axis=-1)
    flat = dirs.reshape(-1, 3)
    t = _march_in(sdf, origin, flat)
    pts = origin + flat * np.nan_to_num(t)[:, None]
    valid = ~np.isnan(t)
    valid &= owner(pts)
    valid = valid.reshape(n_el, n_az)
    pts = pts.reshape(n_el, n_az, 3)
    # borda: vértice inválido vizinho de válido desliza até o limite
    fix = []
    for i in range(n_el):
        for j in range(n_az):
            if valid[i, j]:
                continue
            for di, dj in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                ii, jj = i + di, (j + dj) % n_az
                if 0 <= ii < n_el and valid[ii, jj]:
                    fix.append((i, j, ii, jj))
                    break
    if fix:
        lo = np.array([dirs[ii, jj] for (_, _, ii, jj) in fix])   # dentro da peça
        hi = np.array([dirs[i, j] for (i, j, _, _) in fix])       # fora
        for _ in range(refine):
            mid = lo + hi
            mid /= np.linalg.norm(mid, axis=1, keepdims=True)
            tm = _march_in(sdf, origin, mid)
            pm = origin + mid * np.nan_to_num(tm)[:, None]
            okm = ~np.isnan(tm) & owner(pm)
            lo[okm] = mid[okm]
            hi[~okm] = mid[~okm]
        tl = _march_in(sdf, origin, lo)
        pl = origin + lo * np.nan_to_num(tl)[:, None]
        for (i, j, _, _), p in zip(fix, pl):
            pts[i, j] = p
            valid[i, j] = True
    index = -np.ones((n_el, n_az), int)
    verts = []
    for i in range(n_el):
        for j in range(n_az):
            if valid[i, j]:
                index[i, j] = len(verts)
                verts.append(Vector(pts[i, j]))
    faces = []
    for i in range(n_el - 1):
        for j in range(n_az):
            q = [index[i, j], index[i, (j + 1) % n_az], index[i + 1, (j + 1) % n_az],
                 index[i + 1, j]]
            ok = [x for x in q if x >= 0]
            if len(ok) == 4:
                faces.append((q[0], q[3], q[2], q[1]))
            elif len(ok) == 3:
                faces.append(tuple(reversed(ok)))
    # polo de cima
    top = [index[n_el - 1, j] for j in range(n_az)]
    if all(x >= 0 for x in top):
        verts.append(Vector(origin + np.array([0, 0, 1]) * _march_in(
            sdf, origin, np.array([[0, 0, 1.0]]))[0]))
        c = len(verts) - 1
        for j in range(n_az):
            faces.append((top[j], top[(j + 1) % n_az], c))
    # todas as faces viradas para fora (o jogo descarta a face de trás)
    o = Vector(tuple(origin))
    out = []
    for f in faces:
        a, b, c = verts[f[0]], verts[f[1]], verts[f[2]]
        n = (b - a).cross(c - a)
        if len(f) == 4 and n.length < 1e-12:
            n = (c - a).cross(verts[f[3]] - a)
        cen = sum((verts[i] for i in f), Vector()) / len(f)
        out.append(tuple(reversed(f)) if n.dot(cen - o) < 0 else f)
    return verts, out


def hair_mesh(head, cut=CUT_MESSY):
    sdf = hair_sdf(head, cut)

    def owner(p):
        # pertence ao cabelo se não é pele exposta: o cabelo está acima da pele
        return head(p) > 0.0008
    return envelope(sdf, owner, (0.0, 0.012, 1.672))


# --------------------------------------------------------------------------------------
# barba
# --------------------------------------------------------------------------------------
BEARD_FULL = {
    "thick": 0.0055, "chin": 0.0085, "chin_drop": 0.010,
    "top_side": 1.716, "top_front": 1.617, "fade": 0.016,
    "back_y": 0.028,
    # contorno de baixo acompanha o maxilar: (y, z) do queixo para trás
    "bottom": [(-0.095, 1.552), (-0.060, 1.556), (-0.020, 1.575), (0.010, 1.598), (0.040, 1.620)],
    "mouth_w": 0.0245, "mouth_h": 0.0085,
}


def beard_sdf(head, spec=BEARD_FULL, mouth=(0.0, -0.090, 1.6045)):
    mo = np.asarray(mouth, float)

    def amount(p):
        x, y, z = p[:, 0], p[:, 1], p[:, 2]
        # linha da bochecha: sobe na diagonal do canto da boca até a costeleta
        side = np.clip((np.abs(x) - 0.020) / 0.065, 0.0, 1.0)
        top = spec["top_front"] + (spec["top_side"] - spec["top_front"]) * side ** 1.25
        fade = spec["fade"]
        a = 1.0 - _ss(z, top - fade, top)                       # afina até sumir na bochecha
        a *= 1.0 - _ss(y, spec["back_y"] - 0.015, spec["back_y"])  # costeleta
        bys = [b[0] for b in spec["bottom"]]
        bzs = [b[1] for b in spec["bottom"]]
        zb = np.interp(y, bys, bzs)
        a *= _ss(z, zb - 0.004, zb + 0.012)                      # termina sob o maxilar
        # boca livre: elipse larga (lábios aparecem), bigode acima volta a ter pelo
        dm = np.sqrt(((x - mo[0]) / spec["mouth_w"]) ** 2 + ((z - mo[2] + 0.001) / spec["mouth_h"]) ** 2)
        clear = _ss(dm, 0.85, 1.25)
        a = a * clear
        # bigode: cobre o lábio de cima e desce nos cantos até encontrar a barba
        ax = np.abs(x)
        zc = mo[2] + 0.0105 - 0.012 * _ss(ax, 0.012, 0.026)
        must = (1.0 - _ss(np.abs(z - zc), 0.0035, 0.0060)) * (1.0 - _ss(ax, 0.026, 0.031)) \
            * (y < -0.06)
        return np.maximum(a, must)

    def f(p):
        p = np.atleast_2d(np.asarray(p, float))
        a = amount(p)
        x, z = p[:, 0], p[:, 2]
        chin = np.exp(-((x / 0.030) ** 2 + ((z - 1.575) / 0.022) ** 2))
        t = spec["thick"] + spec["chin"] * chin
        d = head(p) - t * a
        # volume do queixo caindo (barba cheia)
        drop = _cone(p, (0.0, -0.083, 1.582), (0.0, -0.078, 1.582 - spec["chin_drop"]), 0.021, 0.014)
        d = np.where(a > 0.05, _smin(d, drop + (1 - a) * 0.03, 0.010), d)
        return d
    f.amount = amount
    return f


def beard_mesh(head, spec=BEARD_FULL):
    sdf = beard_sdf(head, spec)

    def owner(p):
        return (sdf.amount(p) > 0.04) & (head(p) > 0.0004)
    return envelope(sdf, owner, (0.0, 0.010, 1.615), n_az=160, n_el=70,
                    el_range=(-1.25, 0.55))
