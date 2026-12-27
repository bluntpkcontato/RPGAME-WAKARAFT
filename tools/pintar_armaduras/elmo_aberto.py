"""Elmos de placa com o rosto do herói à mostra. Usado por compose.py.

ferro: abre o vão entre as faces do elmo e encurta o nasal. dragao: o focinho sobe e vira viseira,
o rosto sai pela boca. Os cortes seguem polígonos vistos de frente (x, y em metros), com aresta limpa.
"""
import json
import os
import struct

import numpy as np
from scipy.spatial import cKDTree

CENTRO = np.array([0, 1.64, -.035])
AJUSTE = {"ferro": ((1.05, 1.04, 1.04), (0, .028, 0)), "dragao": ((1.13, 1.13, 1.13), (0, .030, .004))}
# polígonos convexos em sentido anti-horário
CORTE = {"ferro": [[(-.106, 1.640), (-.085, 1.590), (.085, 1.590), (.106, 1.640), (.100, 1.676), (.055, 1.686), (-.055, 1.686), (-.100, 1.676)],
                   [(-.050, 1.35), (.050, 1.35), (.062, 1.50), (.085, 1.5902), (-.085, 1.5902), (-.062, 1.50)]],
         "dragao": [[(-.070, 1.35), (.070, 1.35), (.086, 1.52), (.098, 1.62), (.086, 1.690), (-.086, 1.690), (-.098, 1.62), (-.086, 1.52)]]}
FRENTE = .015   # só corta o que está na frente deste z


def _s(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def _corpo():
    """Pontos da pele do herói (malha Body, pose de descanso)."""
    f = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets/characters/hero/SK_Hero_Modular.glb")
    b = open(f, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; j = json.loads(b[20:20 + n]); b = b[28 + n:]
    out = []
    for nd in j["nodes"]:
        if nd.get("name") == "Body" and "mesh" in nd:
            for p in j["meshes"][nd["mesh"]]["primitives"]:
                a = j["accessors"][p["attributes"]["POSITION"]]; v = j["bufferViews"][a["bufferView"]]
                out.append(np.frombuffer(b, "<f4", a["count"] * 3, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3))
    return np.vstack(out).astype("f8")


def _cabeca():
    q = _corpo(); return q[q[:, 1] > 1.55]


def por_fora(P, folga=.024):
    c = np.array([0, 1.66, -.035]); H = _cabeca() - c; rh = np.linalg.norm(H, axis=1); kd = cKDTree(H / rh[:, None])
    D = P - c; r = np.linalg.norm(D, axis=1); d, i = kd.query(D / r[:, None], k=6)
    alvo = rh[i].max(1) + folga
    w = np.where((P[:, 1] > 1.60) & ((P[:, 2] < .05) | (P[:, 1] > 1.72)), 1.0, 0.0)
    return c + D * (1 + np.maximum(alvo / r - 1, 0) * w)[:, None]


def molda(n, P):
    esc, desl = AJUSTE[n]
    P = (P - CENTRO) * esc + CENTRO + desl
    if n == "dragao":   # focinho -> viseira
        x, y, z = P.T.copy()
        w = (1 - _s(.085, .150, np.abs(x))) * _s(-.01, .06, z) * _s(1.49, 1.54, y)
        alvo = 1.700 + (np.clip(y, 1.53, 1.90) - 1.53) * (.195 / .37)
        P[:, 1] = y + (alvo - y) * w
        P[:, 2] = z + .012 * w
    return por_fora(P)


def corta(n, V):
    """V: (triângulos, 3, atributos) com x,y,z primeiro. Devolve os triângulos fora do vão."""
    fica = []
    V = [t for t in V]
    for poly in CORTE[n]:
        prox = []
        for t in V:
            if t[:, 2].mean() < FRENTE:
                prox.append(t); continue
            dentro = t; fora = []
            for i in range(len(poly)):
                a, b = np.array(poly[i]), np.array(poly[(i + 1) % len(poly)]); e = b - a
                d = e[0] * (dentro[:, 1] - a[1]) - e[1] * (dentro[:, 0] - a[0])   # >0 = dentro
                A, B = [], []
                for k in range(len(dentro)):
                    p, q, dp, dq = dentro[k], dentro[(k + 1) % len(dentro)], d[k], d[(k + 1) % len(dentro)]
                    (A if dp >= 0 else B).append(p)
                    if (dp >= 0) != (dq >= 0):
                        m = p + (q - p) * (dp / (dp - dq)); A.append(m); B.append(m)
                if len(B) > 2:
                    fora.append(np.array(B))
                if len(A) < 3:
                    dentro = None; break
                dentro = np.array(A)
            if dentro is None:
                prox.append(t); continue
            for f in fora:
                prox += [f[[0, i, i + 1]] for i in range(1, len(f) - 1)]
        V = prox
    V = np.array(V)
    area = np.linalg.norm(np.cross(V[:, 1, :3] - V[:, 0, :3], V[:, 2, :3] - V[:, 0, :3]), axis=1)
    return V[area > 1e-8]


def aplica(j, b, n):
    """Troca a malha do elmo (glTF em j/b) pela versão aberta; tudo preso ao osso da cabeça como antes."""
    p = j["meshes"][0]["primitives"][0]
    CT = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
    def g(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
        return np.frombuffer(bytes(b), CT[a["componentType"]], a["count"] * NC[a["type"]], v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, NC[a["type"]])
    P, Nn, U = (g(p["attributes"][k]).astype("f8") for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
    T = g(p["indices"]).reshape(-1, 3); J0, W0 = g(p["attributes"]["JOINTS_0"]), g(p["attributes"]["WEIGHTS_0"])
    assert (J0[W0 > 0] == J0[0][W0[0] > 0][0]).all(), "elmo com mais de um osso"
    V = corta(n, np.concatenate([molda(n, P), Nn, U], 1)[T]).astype("f4")
    fn = np.cross(V[:, 1, :3] - V[:, 0, :3], V[:, 2, :3] - V[:, 0, :3]); fn /= np.linalg.norm(fn, axis=1, keepdims=True)
    if n == "dragao":   # a viseira mudou de inclinação
        s = np.sign((fn[:, None] * V[:, :, 3:6]).sum(2).mean(1)); s[s == 0] = 1; V[:, :, 3:6] = V[:, :, 3:6] * .3 + (fn * s[:, None])[:, None] * .7
    V[:, :, 3:6] /= np.maximum(np.linalg.norm(V[:, :, 3:6], axis=2, keepdims=True), 1e-6)
    V = V.reshape(-1, 8); at = {}
    def add(x, ct, ty, alvo, **kw):
        b.extend(b"\0" * (-len(b) % 4)); j["bufferViews"].append({"buffer": 0, "byteOffset": len(b), "byteLength": x.nbytes, "target": alvo}); b.extend(x.tobytes())
        j["accessors"].append(dict(bufferView=len(j["bufferViews"]) - 1, componentType=ct, count=len(x), type=ty, **kw)); return len(j["accessors"]) - 1
    q = V[:, :3].copy(); at["POSITION"] = add(q, 5126, "VEC3", 34962, min=q.min(0).tolist(), max=q.max(0).tolist())
    at["NORMAL"] = add(V[:, 3:6].copy(), 5126, "VEC3", 34962); at["TEXCOORD_0"] = add(V[:, 6:8].copy(), 5126, "VEC2", 34962)
    for k, x in (("JOINTS_0", J0), ("WEIGHTS_0", W0)):
        a = j["accessors"][p["attributes"][k]]; kw = {"normalized": True} if a.get("normalized") else {}
        at[k] = add(np.repeat(x[:1], len(V), 0), a["componentType"], "VEC4", 34962, **kw)
    j["meshes"][0]["primitives"] = [{"attributes": at, "indices": add(np.arange(len(V), dtype="<u4"), 5125, "SCALAR", 34963), "material": p.get("material", 0)}]
    j["buffers"][0]["byteLength"] = len(b)
    print("elmo aberto", n, len(T), "->", len(V) // 3)
