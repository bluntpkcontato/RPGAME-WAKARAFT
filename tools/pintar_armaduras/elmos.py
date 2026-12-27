"""Nove elmos/máscaras com volume de crânio, a partir da folha do usuário (roupas/elmos_20261222/<id>.png).

O desenho da frente é o mesmo; o que muda (25/12/2026) é a forma: a casca segue o perfil de uma cabeça
(testa curva, sobrancelha, queixo recuado, osso da nuca saliente, pescoço fino) e o desenho dá a volta nela.
Capuz e fera têm duas camadas: a casca de fora, com a abertura recortada, e o rosto por dentro, em relevo.
    python tools/pintar_armaduras/elmos.py [set ...]            -> outfits/helm__elmo_*.glb + tex/nove_elmos.jpg
O GLB sai direto daqui: o esqueleto é o do próprio arquivo antigo, só a malha é trocada.
Coordenadas das formas: célula de 330 px (x, linha para baixo), a mesma do recorte dividido por 1024/330.
"""
import json
import os
import struct
import sys

import cv2
import numpy as np
from scipy import ndimage
from scipy.interpolate import PchipInterpolator
from scipy.spatial import Delaunay, cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "alfaiate"))
from alfaiate import corta, engrossa, normals, quebra  # noqa: E402

ART = os.path.join(ROOT, "docs/art/hero_creator/roupas/elmos_20261222")
OUT = os.path.join(ROOT, "assets/characters/hero/outfits")
N, CEL = 330, 512
ORDER = "carmesim real sombrio musgo violeta pelagem safira noturno andarilho".split()
Z0 = -.040                      # meio da cabeça do herói (z do glTF, + = frente)
# perfil do crânio: altura (m) -> distância de Z0 na frente, atrás, e meia largura da nuca
PERFIL = np.array([
    # y     frente  atrás  nuca          (atrás: pele do herói + 2 cm no osso da nuca)
    [1.870, .000, .000, .000], [1.862, .048, .046, .046], [1.845, .087, .084, .082], [1.815, .127, .121, .116],
    [1.775, .155, .148, .143], [1.730, .171, .162, .156], [1.690, .177, .165, .160], [1.650, .174, .159, .156],
    [1.610, .172, .143, .146], [1.570, .166, .123, .132], [1.530, .153, .110, .118], [1.490, .134, .108, .112],
    [1.450, .112, .117, .118], [1.400, .102, .127, .124], [1.340, .096, .130, .126]])
# elmo de chapa: a nuca desce quase reta até a gola, em lâminas (seguir o pescoço fazia uma bola atrás)
PERFIL_NUCA = PERFIL.copy()
PERFIL_NUCA[:, 2] = [.000, .044, .080, .114, .141, .155, .159, .157, .152, .145, .139, .137, .140, .142, .142]
PERFIL_NUCA[:, 3] = [.000, .046, .082, .116, .143, .156, .160, .158, .154, .148, .143, .141, .143, .144, .144]
LAMINAS = [1.632, 1.578, 1.524]         # altura da borda de baixo da calota e das lâminas da nuca
# capuz: mesma cabeça por baixo de pano, que cai da nuca para o ombro e avança na testa
PERFIL_PANO = np.array([
    [1.870, .000, .000, .000], [1.862, .042, .052, .044], [1.845, .080, .092, .080], [1.815, .125, .130, .116],
    [1.775, .160, .156, .146], [1.730, .180, .170, .162], [1.690, .184, .173, .170], [1.650, .180, .169, .172],
    [1.610, .174, .160, .170], [1.570, .167, .149, .166], [1.530, .162, .143, .164], [1.490, .162, .147, .170],
    [1.450, .168, .163, .184], [1.400, .168, .176, .196], [1.340, .160, .182, .200]])
CAPUZ = [(20, 0), (24, 18), (32, 34), (60, 62), (100, 80), (150, 92), (190, 101), (212, 115), (235, 128), (330, 132)]


def par(cx, pol):
    """polígono e o espelho dele"""
    return [pol, [(2 * cx - x, y) for x, y in pol]]


# topo/base: altura (m) do primeiro e do último pixel; meia: meia largura (m); corpo: (linha, meia largura px)
# formas: (polígono, altura m, borda px); quilha: (linha0, linha1, altura, largura px); crista: altura m, largura m da crista até a nuca
FORMAS = {
    "carmesim": dict(topo=1.955, base=1.40, meia=.165, cx=164, nuca=1.475,
        corpo=[(50, 0), (54, 12), (62, 28), (85, 54), (120, 72), (160, 80), (200, 80), (230, 74), (262, 60), (300, 40), (330, 34)],
        formas=[(p, -.020, 5) for p in par(164, [(108, 176), (148, 190), (148, 200), (116, 197)])]
             + [(p, .012, 9) for p in par(164, [(98, 140), (150, 172), (158, 190), (118, 172), (92, 160)])]
             + [(p, -.012, 6) for p in par(164, [(118, 212), (134, 216), (142, 246), (126, 240)])]
             + [([(120, 200), (208, 200), (196, 262), (164, 300), (132, 262)], .026, 22), ([(136, 236), (192, 236), (186, 262), (142, 262)], -.010, 5)],
        quilha=[(48, 206, .018, 15), (206, 300, .012, 14)], crista=(.016, .030), limpo=(70, 128, 34), orn=dict(fi=26, ate=196, k=[(0, .95), (118, .95), (135, .40), (330, .40)])),
    "real": dict(topo=1.90, base=1.40, meia=.170, cx=166, nuca=1.470,
        corpo=[(36, 0), (39, 14), (46, 26), (61, 48), (84, 73), (112, 87), (150, 92), (195, 90), (232, 88), (262, 78), (330, 66)],
        formas=[(p, -.022, 4) for p in par(166, [(92, 156), (152, 178), (152, 192), (98, 176)])]
             + [(p, .007, 4) for p in par(166, [(78, 128), (166, 150), (166, 172), (150, 172), (78, 150)])]
             + [(p, .006, 5) for p in par(166, [(80, 192), (150, 200), (150, 312), (80, 240)])]
             + [([(154, 192), (178, 192), (182, 312), (150, 312)], -.020, 4)],
        contorno=[(62, 236), (77, 238), (111, 274), (148, 309), (153, 292), (179, 292), (184, 309), (221, 274), (255, 238), (270, 236)],
        quilha=[(36, 186, .022, 15)], crista=(.020, .030), limpo=(48, 108, 62), friso=(.72, .52, .28)),
    "sombrio": dict(topo=1.95, base=1.40, meia=.172, cx=163, nuca=1.470,
        corpo=[(70, 0), (74, 17), (80, 30), (100, 52), (130, 66), (170, 76), (215, 86), (240, 92), (270, 82), (330, 70)],
        formas=[(p, -.022, 4) for p in par(163, [(112, 172), (150, 200), (150, 212), (118, 194)])]
             + [(p, .009, 5) for p in par(163, [(92, 156), (163, 184), (163, 206), (108, 176)])]
             + [(p, .009, 7) for p in par(163, [(78, 200), (140, 214), (142, 296), (72, 244)])]
             + [([(146, 222), (180, 222), (188, 272), (138, 272)], -.028, 4)],
        quilha=[(70, 215, .018, 15)], crista=(.018, .030), limpo=(92, 146, 48), friso=(.45, .43, .48),
        orn=dict(fi=14, ate=178, k=[(0, 1.0), (330, 1.0)])),
    "musgo": dict(topo=1.90, base=1.375, meia=.222, cx=165, corpo=CAPUZ, pano=True, limpo=(40, 92, 48),
        abertura=[(165, 90), (142, 103), (120, 118), (104, 150), (92, 180), (76, 203), (110, 226), (165, 246), (220, 226), (254, 203), (238, 180), (226, 150), (210, 118), (188, 103)],
        rosto=[(98, 0), (106, 26), (120, 44), (140, 55), (170, 58), (200, 48), (225, 30), (247, 6)], fundo=.130,
        relevo=[(p, -.012, 3) for p in par(165, [(113, 146), (163, 164), (163, 172), (116, 158)])] + [(p, .008, 8) for p in par(165, [(112, 164), (163, 176), (163, 244), (128, 214)])],
        cume=[(98, 162, .012, 26), (172, 246, .016, 20)], quilha=[(20, 90, .012, 24)], crista=(.010, .040)),
    "violeta": dict(topo=1.90, base=1.375, meia=.222, cx=167, corpo=CAPUZ, pano=True, limpo=(40, 84, 52),
        abertura=[(167, 80), (140, 95), (118, 108), (110, 140), (96, 172), (78, 200), (112, 226), (167, 250), (222, 226), (256, 200), (238, 172), (224, 140), (216, 108), (194, 95)],
        rosto=[(84, 0), (90, 26), (102, 40), (122, 50), (150, 52), (162, 53), (176, 46), (200, 42), (222, 32), (238, 17), (246, 4)], fundo=.128, caveira=True,
        relevo=[(p, -.036, 9) for p in par(167, [(119, 128), (134, 125), (155, 136), (156, 148), (140, 156), (120, 151)])]
             + [([(167, 154), (155, 172), (157, 183), (177, 183), (179, 172)], -.026, 5)],
        cume=[(84, 120, .006, 12)], quilha=[(20, 82, .012, 22)], crista=(.010, .040)),
    "pelagem": dict(topo=1.91, base=1.36, meia=.185, cx=167, corpo=[(20, 0), (24, 22), (30, 40), (50, 70), (80, 88), (130, 100), (200, 108), (260, 104), (330, 96)], nuca=1.44,
        formas=[], quilha=[], crista=(.0, .03), limpo=(28, 50, 40), pelo=True, fera=True),
    "safira": dict(topo=1.99, base=1.40, meia=.165, cx=164, nuca=1.522,
        corpo=[(54, 0), (57, 15), (62, 28), (72, 43), (90, 62), (115, 73), (160, 78), (200, 78), (232, 84), (262, 74), (330, 60)],
        formas=[(p, -.022, 4) for p in par(164, [(103, 163), (154, 186), (154, 198), (106, 182)])]
             + [(p, .008, 4) for p in par(164, [(86, 112), (130, 118), (164, 92), (164, 184), (90, 152)])]
             + [(p, .007, 6) for p in par(164, [(82, 172), (152, 206), (154, 306), (76, 236)])]
             + [([(156, 204), (172, 204), (176, 300), (152, 300)], -.022, 3)],
        quilha=[(54, 190, .026, 15)], crista=(.024, .030), limpo=(66, 110, 58), friso=(.74, .54, .29), orn=dict(fi=42, ate=204, k=[(0, .42), (330, .42)])),
    "noturno": dict(topo=1.90, base=1.375, meia=.222, cx=165, corpo=CAPUZ, pano=True, limpo=(40, 84, 52),
        abertura=[(165, 78), (142, 92), (120, 106), (106, 140), (94, 172), (76, 202), (112, 232), (165, 256), (218, 232), (254, 202), (236, 172), (224, 140), (210, 106), (188, 92)],
        rosto=[(88, 0), (96, 30), (110, 46), (135, 54), (160, 56), (190, 50), (220, 34), (248, 8)], fundo=.130,
        relevo=[(p, -.012, 5) for p in par(165, [(116, 126), (152, 136), (150, 148), (120, 144)])] + [([(112, 152), (165, 148), (218, 152), (212, 200), (165, 248), (118, 200)], .008, 8)],
        cume=[(132, 156, .012, 12), (150, 246, .010, 26)], quilha=[(20, 80, .012, 24)], crista=(.010, .040)),
    "andarilho": dict(topo=1.885, base=1.375, meia=.205, cx=169, pano=True, limpo=(30, 100, 60),
        corpo=[(20, 0), (23, 24), (28, 43), (45, 66), (75, 80), (110, 85), (170, 90), (200, 100), (232, 112), (330, 112)],
        abertura=[(169, 104), (130, 108), (106, 124), (100, 150), (98, 190), (108, 218), (136, 244), (169, 254), (204, 244), (230, 218), (238, 190), (236, 150), (230, 124), (206, 108)],
        rosto=[(92, 40), (110, 56), (140, 62), (170, 60), (200, 52), (225, 38), (252, 10)], fundo=.136,
        relevo=[([(169 + s * 34 + 25 * np.cos(a), 141 + 25 * np.sin(a)) for a in np.linspace(0, 6.1, 18)], .022, 3) for s in (-1, 1)]
             + [([(169 + s * 34 + 18 * np.cos(a), 141 + 18 * np.sin(a)) for a in np.linspace(0, 6.1, 18)], -.012, 3) for s in (-1, 1)],
        cume=[(160, 200, .014, 18)], quilha=[], crista=(.0, .04)),
}
# escala (largura, altura) para toda cúpula ter o tamanho da cabeça do herói; base fixa em y=1.45
ESCALA = {"carmesim": (.96, .93), "real": (.94, .95), "sombrio": (.94, .98), "safira": (.97, .92), "pelagem": (.90, .94),
          "musgo": (.88, .95), "violeta": (.88, .95), "noturno": (.88, .95), "andarilho": (.92, .97)}
GIRO = np.radians(104)          # até este ângulo a pintura é o desenho; dali para trás, a pintura das costas
yy, xx = np.mgrid[0:N, 0:N].astype("f4")


def sm(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def gira(th):
    """ângulo -> posição no desenho (-1..1): quase de frente no meio, sem esticar na lateral"""
    return np.sign(th) * np.sin(np.clip(np.abs(th) / GIRO, 0, 1) * np.pi / 2)


def sinal(mask):
    return ndimage.distance_transform_edt(mask) - ndimage.distance_transform_edt(~mask)


def pinta_pol(pol):
    m = np.zeros((N * 4, N * 4), "u1")
    cv2.fillPoly(m, [np.round(np.array(pol) * 4).astype("i4")], 1)
    return cv2.resize(m.astype("f4"), (N, N), interpolation=cv2.INTER_AREA) > .5


def relevo(lista, suave=1.0):
    H = np.zeros((N, N))
    for pol, h, borda in lista:
        H += h * sm(ndimage.distance_transform_edt(pinta_pol(pol)) / borda)
    return ndimage.gaussian_filter(H, suave)


def amostra(M, x, y):
    return ndimage.map_coordinates(M, [np.clip(y, 0, N - 1), np.clip(x, 0, N - 1)], order=1)


def solda(V, T, ang=32):
    """junta pontos iguais e devolve posição, normal e triângulo por canto (quina onde o relevo vira)"""
    _, i, inv = np.unique(np.round(V / 3e-4).astype(int), axis=0, return_index=True, return_inverse=True)
    V, T = V[i], inv.reshape(-1)[T]
    ar = np.linalg.norm(np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]), axis=1)
    ok = ar > 1e-9
    P, Nn, Tn, _ = quebra(V, T[ok], ang)
    return P, Nn, Tn, ok


def grava(path, V, U, T, molde=None):
    """troca a malha de um elmo (tudo preso ao osso da cabeça) mantendo o esqueleto do GLB molde"""
    b = open(molde or path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    b = b[28 + n:]
    sk = j["skins"][0]
    a = j["accessors"][sk["inverseBindMatrices"]]
    v = j["bufferViews"][a["bufferView"]]
    ibm = b[v.get("byteOffset", 0) + a.get("byteOffset", 0):][:a["count"] * 64]
    osso = [j["nodes"][q]["name"] for q in sk["joints"]].index("head")
    P, Nn, Tn, ok = solda(V, T)
    X = np.hstack([P[Tn.reshape(-1)], Nn[Tn.reshape(-1)], U[T[ok].reshape(-1)]]).astype("<f4")
    X, idx = np.unique(X, axis=0, return_inverse=True)
    m = len(X)
    J = np.zeros((m, 4), "<u2"); J[:, 0] = osso
    W = np.zeros((m, 4), "<f4"); W[:, 0] = 1
    buf, views, accs = bytearray(), [], []
    def add(x, ct, ty, alvo=None, **kw):
        buf.extend(b"\0" * (-len(buf) % 4))
        w = {"buffer": 0, "byteOffset": len(buf), "byteLength": len(bytes(x))}
        if alvo:
            w["target"] = alvo
        views.append(w); buf.extend(bytes(x))
        accs.append(dict(bufferView=len(views) - 1, componentType=ct, type=ty, **kw))
        return len(accs) - 1
    pos, nor, uv = (X[:, q].copy() for q in (slice(0, 3), slice(3, 6), slice(6, 8)))
    pr = j["meshes"][0]["primitives"][0]
    pr["attributes"] = {"POSITION": add(pos.tobytes(), 5126, "VEC3", 34962, count=m, min=pos.min(0).tolist(), max=pos.max(0).tolist()),
                        "NORMAL": add(nor.tobytes(), 5126, "VEC3", 34962, count=m), "TEXCOORD_0": add(uv.tobytes(), 5126, "VEC2", 34962, count=m),
                        "JOINTS_0": add(J.tobytes(), 5123, "VEC4", 34962, count=m), "WEIGHTS_0": add(W.tobytes(), 5126, "VEC4", 34962, count=m)}
    pr["indices"] = add(idx.reshape(-1).astype("<u4").tobytes(), 5125, "SCALAR", 34963, count=len(idx.reshape(-1)))
    sk["inverseBindMatrices"] = add(ibm, 5126, "MAT4", count=a["count"])
    j.update(accessors=accs, bufferViews=views, buffers=[{"byteLength": len(buf)}])
    t = json.dumps(j, separators=(",", ":")).encode(); t += b" " * (-len(t) % 4)
    buf.extend(b"\0" * (-len(buf) % 4))
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(buf)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(buf), b"BIN\0") + bytes(buf))


class Elmo:
    def __init__(self, n):
        self.n, self.f = n, FORMAS[n]
        f = self.f
        self.im = cv2.imread(os.path.join(ART, n + ".png"), cv2.IMREAD_UNCHANGED)
        al = cv2.resize(self.im[..., 3], (N, N), interpolation=cv2.INTER_AREA) > 127
        self.al = ndimage.binary_opening(al, iterations=1)
        self.cor = cv2.resize(self.im[..., :3], (N, N), interpolation=cv2.INTER_AREA).astype("f4") / 255
        self.lum = self.cor.max(2)
        r = np.where(self.al.any(1))[0]
        self.r0, self.r1 = r[0], r[-1]
        self.sy = (f["topo"] - f["base"]) / (self.r1 - self.r0) * ESCALA[n][1]
        c = np.array(f["corpo"], float)
        self.W = PchipInterpolator(c[:, 0], c[:, 1], extrapolate=True)
        self.sx = f["meia"] / c[:, 1].max() * ESCALA[n][0]
        self.cr = c[0, 0]
        self.chapa = not (f.get("pano") or f.get("pelo"))
        p = PERFIL_NUCA if self.chapa else PERFIL_PANO
        self.per = PchipInterpolator(p[::-1, 0], p[::-1, 1:])
        self.V, self.U, self.T, self.q = [], [], [], 0

    def y(self, r):
        return 1.45 + (self.f["topo"] - (np.asarray(r, float) - self.r0) * (self.sy / ESCALA[self.n][1]) - 1.45) * ESCALA[self.n][1]

    def perfil(self, y):
        """perfil na altura y, com o topo deste elmo levado ao topo do perfil"""
        topo = float(self.y(self.cr))
        q = np.where(y > 1.66, 1.66 + (y - 1.66) * (.21 / (topo - 1.66)), y)
        return self.per(np.clip(q, 1.34, 1.87))

    def limite(self, y):
        """ângulo (graus) onde a placa da frente termina: curva atrás da orelha, não uma linha reta"""
        return np.interp(y, [1.46, 1.52, 1.60, 1.70, 1.78, 1.84, 1.87], [80, 86, 95, 96, 90, 80, 76])

    def lamina(self, y, aa):
        """nuca em lâminas: (0 no alto da peça .. 1 na borda, distância em m até a borda mais próxima, peça)"""
        bico = .024 * sm((aa - np.radians(95)) / np.radians(85))
        e = [1.72] + [q for q in LAMINAS] + [self.f["nuca"] - .03]
        t, dist, peca = np.zeros_like(y), np.full_like(y, 9.0), np.zeros(y.shape, int)
        for i in range(len(e) - 1):
            a, b = e[i] - bico, e[i + 1] - bico
            d = (y <= a) & (y > b)
            t = np.where(d, (a - y) / (a - b), t)
            peca = np.where(d, i, peca)
            if i < len(e) - 2:
                dist = np.where(np.abs(y - b) < np.abs(dist), y - b, dist)
        return t, dist, peca

    def mais(self, V, T, U):
        self.V.append(V); self.U.append(U); self.T.append(T + self.q); self.q += len(V)

    # célula i do atlas: 0-1 = volta inteira, 2 = desenho de frente
    def uv(self, a, b, plano):
        i = ORDER.index(self.n)
        c, l = (i % 2) * 3 + (2 if plano else 0), i // 2
        return np.stack([(c + a) / 6, (l + b) / 5], -1)

    def casca(self):
        f, n = self.f, self.n
        cx = f["cx"]
        fim = min(self.r1 + 2, N - 1)
        t = np.linspace(0, 1, 96 if self.chapa else 74)
        R = self.cr + (fim - self.cr) * (t - .10 * np.sin(np.pi * t) * (1 - t))   # mais linhas perto do topo
        R[0] = self.cr + .15
        a = np.concatenate([np.linspace(-GIRO, GIRO, 71), np.linspace(GIRO, 2 * np.pi - GIRO, 41)[1:-1]])
        a = np.where(a > np.pi, a - 2 * np.pi, a)
        nr, nc = len(R), len(a)
        A, Rr = np.meshgrid(a, R)
        aa = np.abs(A)
        y = self.y(Rr)
        F, B, Wn = np.moveaxis(self.perfil(y), -1, 0)
        if f.get("pelo"):
            F, B = F * .80, B + .026 * sm((1.60 - y) / .08)
        W = self.W(Rr) * self.sx
        w = W + (np.minimum(W, Wn) - W) * sm((aa - np.radians(60)) / np.radians(65))
        e = .95
        s, c = np.sin(A), np.cos(A)
        P = np.stack([w * np.sign(s) * np.abs(s) ** e, y, Z0 + np.where(c > 0, F, B) * np.sign(c) * np.abs(c) ** e], -1)
        u = cx + gira(A) * self.W(Rr) * .985
        # relevo do desenho + crista que segue até a nuca
        H = relevo(f.get("formas", []), 1.2)
        esc = ndimage.gaussian_filter(np.clip((.13 - self.lum) / .10, 0, 1) * self.al, 1.6)
        if not f.get("pano") and not f.get("pelo"):
            H = H - .007 * esc
        h = amostra(H, u, Rr) * (1 - sm((aa - np.radians(66)) / np.radians(30)))
        for r0, r1, alt, larg in f["quilha"]:
            h += alt * np.clip(1 - np.abs(P[..., 0]) / (larg * self.sx), 0, 1) * (c > 0) * np.clip((r1 - Rr) / 8, 0, 1) * (Rr >= r0 - 1)
        alt, larg = f["crista"]
        h += alt * np.clip(1 - np.abs(P[..., 0]) / larg, 0, 1) * (c <= 0) * sm((y - 1.52) / .14)
        if self.chapa:          # placa da frente por cima; atrás, cada peça cobre a de baixo
            g, lim = np.degrees(aa), self.limite(y)
            h += .007 * sm((g - lim + 22) / 18) * (1 - sm((g - lim) / 2.5)) * sm((Rr - self.cr - 16) / 34)
            h += (.001 + .010 * self.lamina(y, aa)[0] ** 1.5) * sm((g - lim - 1) / 4) * (c <= .15)
        if f.get("pano"):       # dobras do pano, e o cachecol enrolado embaixo
            h += .0045 * np.sin(A * 5 + Rr * .045 + .6) * sm((aa - .9) / .5) * sm((Rr - 60) / 60)
            k = 214 if n == "andarilho" else 226
            h += .020 * np.sin(np.clip((Rr - k) / 34, 0, 1) * np.pi) ** .7 + .016 * np.sin(np.clip((Rr - k - 30) / 40, 0, 1) * np.pi) ** .7
        if f.get("pelo"):       # juba em mechas
            h += .017 * np.abs(np.sin(A * 9 + np.floor(Rr / 17) * 1.7)) * (.35 + .65 * ((Rr / 17) % 1)) * sm((Rr - 30) / 40) * sm((aa - 1.0) / .4)
        V = P.reshape(-1, 3)
        i, k = np.meshgrid(np.arange(nr - 1), np.arange(nc), indexing="ij")
        q, d, q2, d2 = i * nc + k, (i + 1) * nc + k, i * nc + (k + 1) % nc, (i + 1) * nc + (k + 1) % nc
        T = np.concatenate([np.stack([q, d, q2], -1).reshape(-1, 3), np.stack([q2, d, d2], -1).reshape(-1, 3)])
        Nn = normals(V, T).reshape(nr, nc, 3)
        Nn[0] = [0, 1, 0]
        V = (P + Nn * h[..., None]).reshape(-1, 3)
        V[:nc] = V[:nc].mean(0)
        # contorno: a frente segue o desenho, as costas param na nuca
        if f.get("contorno"):
            m = pinta_pol(f["contorno"] + [(329, 0), (0, 0)])
        else:
            m = self.al.copy(); m[:200] = True
        corte = ndimage.gaussian_filter(sinal(m).astype("f4"), 1.0)
        frente = amostra(corte, u, Rr) - 1.0
        if f.get("pano"):       # a barra do cachecol dá a volta: atrás usa o desenho espelhado
            uu = cx + np.sin(A) * self.W(Rr) * .985
            fc = np.where(c > 0, frente, amostra(corte, uu, Rr) - 1.0)
        else:
            tras = (y - f["nuca"]) / self.sy
            fc = frente + (tras - frente) * sm((aa - np.radians(62)) / np.radians(26))
        X = np.column_stack([V, A.reshape(-1), Rr.reshape(-1), u.reshape(-1)])
        # a coluna do fundo (±180°) precisa de uv contínuo: ângulo desenrolado por triângulo
        X, T = corta(X, T, fc.reshape(-1))
        if f.get("abertura"):
            ab = ndimage.gaussian_filter(-sinal(pinta_pol(f["abertura"])).astype("f4"), 1.0)
            X, T = corta(X, T, np.where(np.abs(X[:, 3]) < GIRO, amostra(ab, X[:, 5], X[:, 4]), 9.0))
        E, T, X2, _ = engrossa(X[:, :3], T, X[:, 3:5], np.ones((len(X), 1)), .010 if f.get("pano") else .008, 3)
        A3 = X2[T][:, :, 0]
        vira = (A3.max(1) - A3.min(1)) > np.pi
        V3, X3 = E[T].copy(), X2[T].copy()
        X3[vira, :, 0] = np.where(X3[vira, :, 0] > 3.0, -np.pi, X3[vira, :, 0])
        uvs = self.uv(np.clip((X3[..., 0] + np.pi) / (2 * np.pi), .001, .999) * 2, X3[..., 1] / N, False)
        V3 = V3.reshape(-1, 3)
        self.mais(V3, np.arange(len(V3)).reshape(-1, 3), uvs.reshape(-1, 2))

    def campo(self, mask, z, passo):
        """superfície de frente z(x, linha) sobre a máscara, pintada direto pelo desenho"""
        g = np.arange(2, N - 2, passo)
        gx, gy = np.meshgrid(g, g)
        m = len(g)
        i, k = np.meshgrid(np.arange(m - 1), np.arange(m - 1), indexing="ij")
        a = i * m + k
        T = np.concatenate([np.stack([a, a + m, a + 1], -1).reshape(-1, 3), np.stack([a + 1, a + m, a + m + 1], -1).reshape(-1, 3)])
        x, r = gx.reshape(-1).astype(float), gy.reshape(-1).astype(float)
        X = np.column_stack([(x - self.f["cx"]) * self.sx, self.y(r), amostra(z, x, r), x, r])
        X, T = corta(X, T, amostra(ndimage.gaussian_filter(sinal(mask).astype("f4"), .8), x, r))
        return X, T

    def rosto(self):
        """máscara dentro do capuz: cabeça em relevo, saindo do escuro"""
        f = self.f
        c = np.array(f["rosto"], float)
        W = np.interp(yy, c[:, 0], c[:, 1], left=0, right=0)
        X = np.abs(xx - f["cx"])
        dome = np.sqrt(np.clip(1 - (X / np.maximum(W, 1)) ** 2.1, 0, 1)) * (W > 0)
        # perfil visto de lado: testa curva, queixo recuado
        t = (yy - c[0, 0]) / (c[-1, 0] - c[0, 0])
        lado = np.interp(t, [0, .10, .25, .45, .65, .85, 1.0], [.45, .74, .93, 1.0, .97, .88, .74])
        z = f["fundo"] * dome * lado + Z0 + .010
        H = relevo(f["relevo"], 1.0)
        for r0, r1, alt, larg in f["cume"]:
            H += alt * np.clip(1 - X / larg, 0, 1) * sm((yy - r0) / 8) * sm((r1 - yy) / 8)
        if f.get("caveira"):    # ossos: sobrancelha, maçã do rosto, dente, queixo, têmpora e bochecha fundas
            g = lambda x0, r0, a, b, h: h * np.exp(-((X - x0) / a) ** 2 - ((yy - r0) / b) ** 2)
            H += g(26, 122, 20, 6, .014) + g(43, 160, 10, 8, .020) + g(0, 146, 7, 12, .014) + g(0, 199, 26, 15, .017)
            H += g(0, 234, 14, 9, .012) + g(39, 192, 9, 15, -.022) + g(50, 118, 8, 14, -.012)
            H -= .006 * ndimage.gaussian_filter(np.clip((.22 - self.lum) / .16, 0, 1) * (np.abs(yy - 200) < 16) * (X < 27), .8)
        z = ndimage.gaussian_filter(z + H * np.clip(dome * 2.2, 0, 1), .8)
        fe = Z0 + .010 + .120 * sm((yy - 194 + .35 * np.clip(X - 30, 0, None)) / 34)   # fecha embaixo: a gola da armadura não aparece no vão
        F = self.perfil(self.y(yy[:, 0]))[:, 0][:, None]
        dentro = Z0 + F * np.sqrt(np.clip(1 - (X / np.maximum(self.W(np.maximum(yy, self.cr)), 1)) ** 2, 0, 1)) - .026
        z = np.where(dome > .35, np.maximum(z, np.minimum(fe, dentro)), np.minimum(np.maximum(z, fe), dentro))
        z = ndimage.gaussian_filter(z, .7)
        mask = ndimage.binary_dilation(pinta_pol(f["abertura"]), iterations=16)
        V, T = self.campo(mask, z, 3)
        self.mais(V[:, :3], T, self.uv(V[:, 3] / N, V[:, 4] / N, True))

    def fera(self):
        """crânio de fera por cima da juba: testa curva para trás, focinho para a frente, presas e chifres"""
        cx = self.f["cx"]
        X = np.abs(xx - cx)
        osso = ndimage.binary_opening((self.cor[..., 2] > .42) & self.al & (yy > 28) & (yy < 268), iterations=1)
        pol = [(cx, 78), (cx - 20, 70), (cx - 48, 76), (cx - 62, 108), (cx - 80, 122), (cx - 74, 146), (cx - 86, 162), (cx - 62, 180), (cx - 46, 186), (cx - 40, 212), (cx - 28, 264), (cx - 22, 226), (cx, 230)]
        pol = pol + [(2 * cx - x, r) for x, r in pol[::-1]]
        osso = pinta_pol(pol) | (osso & (X < 88) & (yy > 70) & (yy < 215))
        osso = ndimage.binary_fill_holes(ndimage.binary_closing(osso, iterations=2)) & self.al
        larg = np.interp(yy, [66, 90, 125, 160, 185, 215, 266], [60, 74, 88, 92, 74, 58, 50])
        dome = np.sqrt(np.clip(1 - (X / larg) ** 2.2, 0, 1))
        lado = np.interp(yy, [66, 85, 110, 135, 160, 185, 210, 235, 266], [.105, .150, .180, .190, .196, .200, .196, .182, .168])
        z = Z0 + lado * (.42 + .58 * dome)
        g = lambda x0, r0, a, b, h: h * np.exp(-((X - x0) / a) ** 2 - ((yy - r0) / b) ** 2)
        H = g(0, 188, 30, 26, .022) + g(34, 128, 24, 8, .016) + g(66, 166, 16, 9, .014) + g(0, 160, 10, 18, .010) + g(0, 92, 5, 26, -.007) + g(40, 196, 10, 14, -.010)
        H += relevo([(p, -.034, 8) for p in par(cx, [(103, 134), (122, 136), (149, 156), (146, 164), (120, 165), (106, 156)])] + [([(cx, 178), (cx - 14, 184), (cx - 14, 198), (cx, 206), (cx + 14, 198), (cx + 14, 184)], -.024, 5)], 1.0)
        z = ndimage.gaussian_filter(z + H, .9)
        V, T = self.campo(osso, z, 3)
        E, T, U, _ = engrossa(V[:, :3], T, V[:, 3:5], np.ones((len(V), 1)), .012, 2)
        self.mais(E, T, self.uv(U[:, 0] / N, U[:, 1] / N, True))
        # chifres (cones de verdade) e as presas amarradas do lado
        for s in (-1, 1):
            for (x0, r0, z0), (x1, r1, z1), (x2, r2, z2), raio, (u0, u1) in (
                    ((56, 100, .085), (76, 78, .070), (94, 48, .040), 15, ((58, 92), (92, 50))),
                    ((68, 186, .080), (72, 222, .082), (70, 292, .076), 11, ((70, 186), (68, 286)))):
                q = np.linspace(0, 1, 12)[:, None]
                p0, p1, p2 = (np.array([s * a_ * self.sx, float(self.y(b_)), c_]) for a_, b_, c_ in ((x0, r0, z0), (x1, r1, z1), (x2, r2, z2)))
                C = (1 - q) ** 2 * p0 + 2 * q * (1 - q) * p1 + q * q * p2
                th = np.arange(10) * 2 * np.pi / 10
                tg = np.gradient(C, axis=0); tg /= np.linalg.norm(tg, axis=1, keepdims=True)
                e1 = np.cross(tg, [0, 0, 1.0]); e1 /= np.linalg.norm(e1, axis=1, keepdims=True)
                e2 = np.cross(tg, e1)
                rr = raio * self.sx * (1 - q ** 1.6) + .001
                G = C[:, None] + rr[..., None] * (np.cos(th)[None, :, None] * e1[:, None] + np.sin(th)[None, :, None] * e2[:, None])
                uu = np.array(u0) + (np.array(u1) - np.array(u0)) * q
                Uv = np.stack([cx + s * (uu[:, :1] + np.cos(th)[None] * raio * .45 * (1 - q)), np.repeat(uu[:, 1:], 10, 1) + 0 * th], -1)
                i, k = np.meshgrid(np.arange(11), np.arange(10), indexing="ij")
                a, b = i * 10 + k, i * 10 + (k + 1) % 10
                T = np.concatenate([np.stack([a, b, a + 10], -1).reshape(-1, 3), np.stack([b, b + 10, a + 10], -1).reshape(-1, 3)])
                V = G.reshape(-1, 3)
                nn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
                if (nn * (V[T].mean(1) - np.repeat(C[:-1], 10, 0)[np.r_[:110, :110]])).sum() < 0:
                    T = T[:, ::-1]
                self.mais(V, T, self.uv(Uv[..., 0].reshape(-1) / N, Uv[..., 1].reshape(-1) / N, True))

    def enfeites(self):
        """chifres, asas e pontas: volume pela distância à borda, varridos para trás"""
        o = self.f["orn"]
        cx = self.f["cx"]
        We = self.W(np.maximum(yy, self.cr)) * (yy >= self.cr)
        X = xx - cx
        for s in (-1, 1):
            m = self.al & (X * s > We * .90) & (X * s > 30)
            fora = np.where(self.al & (X * s > 0), X * s - We, -99).max(1)      # quanto sai em cada linha
            sai = ndimage.binary_dilation(ndimage.maximum_filter1d((fora > 14).astype("u1"), 3) > 0, iterations=1)
            m &= sai[:, None] & (yy < o.get("ate", 330))
            m = ndimage.binary_opening(m, iterations=1)
            dt = ndimage.distance_transform_edt(m)
            topo = (dt == ndimage.maximum_filter(dt, 5)) & m & (dt > 1)
            py, px = np.nonzero(topo)
            raio = ndimage.gaussian_filter(dt[py, px][cKDTree(np.c_[py, px]).query(np.c_[yy.ravel(), xx.ravel()])[1]].reshape(N, N), 2)
            k = np.interp(yy, *np.array(o["k"], float).T)
            puff = np.sqrt(np.clip(dt * (2 * np.maximum(raio, dt) - dt), 0, None)) * self.sx * k + .0012
            cs, _ = cv2.findContours(m.astype("u1"), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
            pts = []
            for c in cs:
                if len(c) < 14:
                    continue
                c = cv2.approxPolyDP(c, .8, True)[:, 0].astype(float)
                for i in range(len(c)):
                    a, b = c[i], c[(i + 1) % len(c)]
                    q = max(1, int(np.hypot(*(b - a)) // 7))
                    pts += [a + (b - a) * t / q for t in range(q)]
            pts = np.array(pts)
            gy, gx = np.mgrid[0:N:5, 0:N:5]
            g = np.c_[gx.ravel() + (gy.ravel() // 5 % 2) * 2.5, gy.ravel()].astype(float)
            g = g[amostra(dt.astype("f4"), g[:, 0], g[:, 1]) > 2.2]
            rid = np.c_[px, py][dt[py, px] > 2.5][::3].astype(float)
            P = [q for q in pts]
            for q in np.vstack([rid, g]):
                if min(np.hypot(*(np.array(P) - q).T)) > 3.4:
                    P.append(q)
            P = np.array(P)
            T = Delaunay(P).simplices
            ce = P[T].mean(1)
            T = T[amostra(m.astype("f4"), ce[:, 0], ce[:, 1]) > .5]
            zz = amostra(puff.astype("f4"), P[:, 0], P[:, 1])
            zz[:len(pts)] = 0
            r = np.maximum(P[:, 1], self.cr + 1)
            we = np.where(P[:, 1] > self.cr + 14, self.W(r), self.W(self.cr + 14))
            dx = (P[:, 0] - cx) * s - we
            fi = np.radians(o["fi"]) * sm(dx / 22 + .2)
            x = s * (we + dx * np.cos(fi)) * self.sx
            z = Z0 - np.maximum(dx, 0) * np.sin(fi) * self.sx
            U = self.uv(P[:, 0] / N, P[:, 1] / N, True)
            for lado in (1, -1):
                V = np.stack([x, self.y(P[:, 1]), z + lado * zz], 1)
                e1, e2 = P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]
                cruz = -(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]) * lado
                t = T.copy(); t[cruz < 0] = t[cruz < 0][:, ::-1]
                self.mais(V, t, U)

    def monta(self):
        self.casca()
        if self.f.get("rosto"):
            self.rosto()
        if self.f.get("fera"):
            self.fera()
        if self.f.get("orn"):
            self.enfeites()
        V, U, T = np.vstack(self.V), np.vstack(self.U), np.vstack(self.T)
        grava(os.path.join(OUT, f"helm__elmo_{self.n}.glb"), V, U, T)
        print("%-10s %5d tri  x %.3f  y %.3f..%.3f  z %.3f..%.3f" % (self.n, len(T), V[:, 0].max(), V[:, 1].min(), V[:, 1].max(), V[:, 2].min(), V[:, 2].max()))

    # ---------------------------------------------------------------- pintura
    def desenho(self, size):
        big = cv2.resize(self.im, (size, size), interpolation=cv2.INTER_AREA).astype("f4") / 255
        a = ndimage.binary_erosion(big[..., 3] > .9, iterations=size // 75)
        if self.n != "noturno":         # contorno preto do alto da cúpula não vira mancha
            r = np.arange(size)[:, None] * N / size
            esc = ndimage.binary_dilation(big[..., :3].max(2) < .17, iterations=2)
            a &= ~(esc & (r < self.cr + 42))
        return big[..., :3][tuple(ndimage.distance_transform_edt(~a, return_distances=False, return_indices=True))]

    def pinta(self, size):
        f, n = self.f, self.n
        fr = self.desenho(size)
        k = size / N
        r, a = np.mgrid[0:size, 0:2 * size].astype("f4")
        r, a = r / k, (a + .5) / size * np.pi - np.pi
        aa = np.abs(a)
        W = np.maximum(self.W(np.clip(r, self.cr, N)), 1)
        pega = lambda x, y: cv2.remap(fr, (x * k).astype("f4"), (y * k).astype("f4"), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        frente = pega(f["cx"] + gira(a) * W * .94, r)
        # costas: facetas com as cores da cúpula do desenho, claras em cima
        l0, l1, meia = f["limpo"]
        z = self.cor[l0:l1, int(f["cx"] - meia):int(f["cx"] + meia)]
        x = np.abs(np.arange(z.shape[1]) - z.shape[1] / 2)
        z = z[:, x > (18 if f["quilha"] else 0)].reshape(-1, 3)
        z = z[(z.max(1) > np.percentile(z.max(1), 25))]
        if n in ("real", "safira"):     # só a chapa, sem o dourado do desenho
            sat = z[:, 2] - z[:, 0]
            z = z[sat < np.percentile(sat, 55)]
        z = z[np.argsort(z.sum(1))]
        z = np.stack([ndimage.uniform_filter1d(z[:, i], max(len(z) // 8, 1), mode="nearest") for i in range(3)], 1)
        rng = np.random.default_rng(ORDER.index(n) + 4)
        d = 62 if f.get("pano") else 44
        gy, gx = np.mgrid[-20:N + 40:d, 0:660:d * 1.18]
        S = np.c_[(gx + (np.arange(len(gx))[:, None] % 2) * d * .59).ravel(), gy.ravel()] + rng.uniform(-.24, .24, (gx.size, 2)) * d
        S = np.vstack([S, S + [660, 0], S - [660, 0]])
        tri = Delaunay(S)
        qx = (a + np.pi) / (2 * np.pi) * 660
        i = tri.find_simplex(np.c_[qx.ravel()[::1], r.ravel()]).reshape(r.shape)
        base = len(S) // 3
        cha = np.sort(tri.simplices % base, 1)
        val = np.modf(np.abs(np.sin(cha @ [12.9898, 78.233, 37.719]) * 43758.5453))[0]
        alto = np.clip((r - self.cr) / (N * .82 - self.cr), 0, 1)
        q = np.clip(.72 - .50 * alto + (val[i] - .5) * .42, 0, 1)
        q = ndimage.gaussian_filter(q, .7)
        costas = z[(q * (len(z) - 1)).astype(int)]
        costas = costas * (1.05 - .28 * alto[..., None])
        if f.get("pelo"):
            costas = self.pelos(fr, k, r.shape)
        if n == "andarilho":            # turbante: as faixas do desenho dão a volta
            t = np.abs(((r - 24) / 74 + 1) % 2 - 1)
            rr = 26 + (1 - t) * 68
            costas = pega(f["cx"] + np.sin(a) * self.W(rr) * .84, rr) * (1.02 - .16 * alto[..., None])
        # crista e barra com friso
        if f.get("friso"):
            B = self.perfil(self.y(r))[..., 1]
            dx = np.abs(np.sin(a)) * np.maximum(B, .01) / .030
            y = self.y(r)
            cr = (dx < 1) & (aa > np.radians(55)) & (y > 1.50)     # no alto a crista encontra a do desenho
            ouro = np.array(f["friso"][::-1], "f4")
            luz = np.where(a > 0, 1.12, .82) * (1.1 - .35 * alto)
            costas = np.where(cr[..., None], ouro * luz[..., None], costas)
            barra = np.abs(y - f["nuca"] - .012) < .013
            costas = np.where(barra[..., None], ouro * (1.05 - .25 * (y < f["nuca"] + .008))[..., None], costas)
            tinta = np.maximum(np.exp(-((dx - 1) / .10) ** 2) * (aa > np.radians(55)) * (y > 1.50), np.exp(-((y - f["nuca"] - .026) / .0016) ** 2))
            costas = costas * (1 - .72 * np.clip(tinta, 0, 1))[..., None]
        if f.get("pano"):               # o cachecol é o mesmo atrás
            ini = 214 if n == "andarilho" else 230
            volta = pega(f["cx"] + np.sin(a) * W * .92, np.maximum(r, 266 + (r - ini) * .55))
            t = sm((r - ini - 6 * np.cos(a)) / 7)[..., None]
            costas = costas * (1 - t) + volta * t
        # na lateral o desenho cede lugar às costas
        if f.get("pano") or f.get("pelo"):
            t = sm((aa - np.radians(70)) / np.radians(18))[..., None]
            return np.clip(frente * (1 - t) + costas * t, 0, 1), fr
        y, g = self.y(r), np.degrees(aa)
        lim = self.limite(y)
        # o claro/escuro das costas começa igual ao da borda do desenho e só depois segue sozinho
        L = lambda q: q.max(2)
        borda = (g > lim - 24) & (g < lim - 5)
        m0 = (L(frente) * borda).sum(1) / np.maximum(borda.sum(1), 1)
        atras = g > lim + 4
        m1 = (L(costas) * atras).sum(1) / np.maximum(atras.sum(1), 1)
        raz = np.clip(ndimage.gaussian_filter1d(m0, size * .07) / np.maximum(ndimage.gaussian_filter1d(m1, size * .07), .02), .62, 1.35)[:, None]
        costas = costas * (1 + (raz - 1) * np.exp(-np.clip(g - lim, 0, None) / 30))[..., None]
        # lâminas da nuca: traço escuro sob a borda, fio claro (ou o friso) em cima dela
        tt, dist, peca = self.lamina(y, aa)
        atr = sm((g - lim) / 3)
        costas = costas * (1 + atr * (.10 - .20 * (1 - tt)) * (y < 1.70))[..., None]
        fio = np.array(f.get("friso", (.50, .46, .49))[::-1], "f4")
        larg = .0085 if n in ("real", "safira") else .0045
        fx = np.clip((larg - np.abs(dist - larg)) / .0012, 0, 1) * atr
        costas = costas * (1 - fx[..., None]) + fio * (1.12 - .25 * (dist < larg * .8))[..., None] * fx[..., None]
        tr = np.exp(-(np.where(dist < 0, dist / .0055, dist / .0012)) ** 2) + .8 * np.exp(-((dist - 2 * larg - .001) / .0014) ** 2)
        # costura da calota: um gomo de cada lado
        gomo = np.exp(-((g - 128 - 6 * sm((1.80 - y) / .15)) / 1.0) ** 2) * (dist > 2 * larg) * (y > 1.61) * sm((1.855 - y) / .02)
        costas = costas * (1 - .70 * np.clip(np.maximum(tr, .8 * gomo), 0, 1) * atr)[..., None]
        t = sm((g - lim) / 1.5)[..., None]
        out = frente * (1 - t) + costas * t
        d, v = g - lim, sm((r - self.cr - 18) / 30)
        out = out * (1 + .22 * np.exp(-((d + 2.6) / 1.3) ** 2) * v)[..., None]
        out = out * (1 - .66 * np.exp(-(np.where(d > 1, (d - 1) / 3.0, (d - 1) / .9)) ** 2) * v)[..., None]
        return np.clip(out, 0, 1), fr

    def pelos(self, fr, k, forma):
        """mechas largas em cima e com ponta embaixo, com o pelo da lateral do desenho"""
        rng = np.random.default_rng(5)
        out = np.zeros(forma + (3,), "f4") + np.array([.10, .13, .19], "f4")
        w, h = int(34 * k), int(66 * k)
        gy, gx = np.mgrid[0:h, 0:w].astype("f4")
        u, v = gx / w * 2 - 1, gy / h
        m = np.clip((np.clip(1 - v, 0, 1) ** .6 - np.abs(u)) * 8, 0, 1)[..., None]
        for q, y0 in enumerate(np.arange(310, -40, -17)):
            for x0 in np.arange(-10 + (q % 2) * 10, 670, 20):
                sx0, sy0 = int(rng.uniform(42, 50) * k), int(rng.uniform(140, 200) * k)
                t = cv2.resize(fr[sy0:sy0 + h, sx0:sx0 + int(26 * k)], (w, h))
                t = (t[:, ::-1] if rng.random() < .5 else t) * rng.uniform(.8, 1.15) * (1.12 - .45 * v[..., None])
                a0, b0 = int((y0 + rng.uniform(-4, 4)) * k), int((x0 + rng.uniform(-3, 3)) * k)
                ya, yb, xa, xb = max(a0, 0), min(a0 + h, forma[0]), max(b0, 0), min(b0 + w, forma[1])
                if yb <= ya or xb <= xa:
                    continue
                g = m[ya - a0:yb - a0, xa - b0:xb - b0]
                out[ya:yb, xa:xb] = out[ya:yb, xa:xb] * (1 - g) + t[ya - a0:yb - a0, xa - b0:xb - b0] * g
        return out


if __name__ == "__main__":
    dest = os.path.join(ROOT, "assets/characters/hero/outfits/tex/nove_elmos.jpg")
    quais = sys.argv[1:] or ORDER
    atlas = np.zeros((CEL * 5, CEL * 6, 3), "f4")
    if len(quais) < 9:              # refaz só alguns: aproveita o resto do atlas
        velho = cv2.imread(dest)
        if velho is not None and velho.shape == atlas.shape:
            atlas = velho.astype("f4") / 255
    for n in quais:
        e = Elmo(n)
        e.monta()
        volta, plano = e.pinta(CEL)
        i = ORDER.index(n)
        l, c = i // 2 * CEL, (i % 2) * 3 * CEL
        t = lambda q: np.clip(np.clip(q, 0, 1) ** .88 * 1.08, 0, 1)
        atlas[l:l + CEL, c:c + 2 * CEL] = t(volta)
        atlas[l:l + CEL, c + 2 * CEL:c + 3 * CEL] = t(plano)
    cv2.imwrite(dest, (atlas * 255 + .5).astype("u1"), [cv2.IMWRITE_JPEG_QUALITY, 95])
