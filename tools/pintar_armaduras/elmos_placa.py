"""Elmos de ferro e de dragão: mesma malha e mesma pintura, com a casca no perfil de crânio de elmos.py.

Cada direção (altura, ângulo) é puxada para o raio do perfil; chifre e orelha andam junto com a casca.
Parte sempre dos originais guardados, então pode rodar quantas vezes quiser.
    python tools/pintar_armaduras/elmos_placa.py
"""
import json
import os
import struct

import numpy as np
from scipy.interpolate import PchipInterpolator, RegularGridInterpolator
from scipy.ndimage import gaussian_filter, median_filter

from elmos import OUT, PERFIL, ROOT, Z0, grava, sm

ORIG = os.path.normpath(os.path.join(ROOT, "..", "backups/elmos-cores-20261225/outfits"))
LARG = PchipInterpolator([1.34, 1.42, 1.48, 1.54, 1.60, 1.66, 1.72, 1.78, 1.82, 1.85, 1.87], [.128, .126, .128, .140, .156, .164, .160, .142, .116, .076, .0])
PER = PchipInterpolator(PERFIL[::-1, 0], PERFIL[::-1, 1:3])


def le(path):
    b = open(path, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); b = b[28 + n:]
    def g(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        return np.frombuffer(b, {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]], a["count"] * c, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, c)
    p = j["meshes"][0]["primitives"][0]
    return g(p["attributes"]["POSITION"]).astype(float), g(p["attributes"]["TEXCOORD_0"]).astype(float), g(p["indices"]).reshape(-1, 3).astype(int)


C = np.array([0, 1.66, Z0])     # centro do crânio
EL, AZ = np.linspace(-1.25, 1.55, 40), np.linspace(-np.pi, np.pi, 73)


def alvo():
    """raio do perfil em cada direção (elevação, azimute)"""
    y = np.linspace(1.38, 1.869, 160)[:, None]
    a = np.linspace(-np.pi, np.pi, 241)[None, :]
    F, B = PER(y[:, 0]).T
    s, c = np.sin(a), np.cos(a)
    P = np.stack([LARG(y) * s, y + 0 * a, np.where(c > 0, F[:, None], B[:, None]) * c], -1) - [0, C[1], 0]
    r = np.linalg.norm(P, axis=-1); el = np.arcsin(P[..., 1] / r); az = np.arctan2(P[..., 0], P[..., 2])
    R = np.zeros((len(EL), len(AZ)))
    for q, z in enumerate(AZ):
        k = np.abs(np.angle(np.exp(1j * (az - z)))) < .05
        o = np.argsort(el[k]); R[:, q] = np.interp(EL, el[k][o], r[k][o])
    return gaussian_filter(R, .8, mode=("nearest", "wrap"))


def atual(P, T):
    """raio da casca de fora de hoje: pontos espalhados nos triângulos, mediana para ignorar chifre"""
    rng = np.random.default_rng(1); u, v = rng.random((2, 24, len(T))); f = u + v > 1; u[f], v[f] = 1 - u[f], 1 - v[f]
    S = (P[T[:, 0]] + u[..., None] * (P[T[:, 1]] - P[T[:, 0]]) + v[..., None] * (P[T[:, 2]] - P[T[:, 0]])).reshape(-1, 3)
    r = np.linalg.norm(S, axis=1); el = np.arcsin(S[:, 1] / r); az = np.arctan2(S[:, 0], S[:, 2])
    R = np.full((len(EL), len(AZ)), np.nan)
    for i, e in enumerate(EL):
        k0 = np.abs(el - e) < .06
        for q, z in enumerate(AZ):
            k = k0 & (np.abs(np.angle(np.exp(1j * (az - z)))) * max(np.cos(e), .15) < .06)
            if k.sum() > 3:
                R[i, q] = np.percentile(r[k], 80)
    m = np.isnan(R)
    from scipy.ndimage import distance_transform_edt
    R = R[tuple(distance_transform_edt(m, return_distances=False, return_indices=True))]
    R = (R + R[:, ::-1]) / 2
    return gaussian_filter(np.minimum(R, median_filter(R, (7, 9), mode="nearest") * 1.03), 1.2, mode=("nearest", "wrap"))


ALVO = alvo()
for n in ("ferro", "cavaleiro", "dragao", "dragao_espiritual"):
    arq = os.path.join(ORIG, f"helm__{n}.glb")
    P, U, T = le(arq)
    D = P - C
    r = np.linalg.norm(D, axis=1); el = np.arcsin(np.clip(D[:, 1] / r, -1, 1)); az = np.arctan2(D[:, 0], D[:, 2])
    k = gaussian_filter(np.clip(ALVO / atual(D, T), .72, 1.30), 2.2, mode=("nearest", "wrap"))
    # na frente a abertura do rosto já está no lugar: ali só a testa muda
    f = RegularGridInterpolator((EL, AZ), k, bounds_error=False, fill_value=None)(np.c_[np.clip(el, EL[0], EL[-1]), az])
    rosto = (1 - sm((np.abs(az) - .75) / .55)) * (1 - sm((P[:, 1] - 1.70) / .06))
    f = f + (1 - f) * rosto
    Q = C + D * f[:, None]
    # a testa acompanha o crânio em vez de avançar como aba de boné (o focinho do dragão fica, mais curto)
    lim = .128 + .012 * (1 - np.abs(Q[:, 0]) / .16).clip(0, 1)
    sobra = np.maximum(Q[:, 2] - lim, 0) * sm((Q[:, 1] - 1.63) / .04)
    Q[:, 2] -= sobra * (.45 if n.startswith("dragao") else .80)
    grava(os.path.join(OUT, f"helm__{n}.glb"), Q, U, T, arq)
    print("%-18s z %.3f..%.3f -> %.3f..%.3f" % (n, P[:, 2].min(), P[:, 2].max(), Q[:, 2].min(), Q[:, 2].max()))
