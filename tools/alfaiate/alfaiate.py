"""Alfaiate: roupa costurada em volta do corpo do herói (os NPCs manequins usam o mesmo corpo).

Lê SK_Hero_Modular.glb (posição de descanso, pesos e formas do corpo) e monta peças com:
  - casca: a própria pele inflada e alisada (camisa, calça): encaixa sem furo no ombro;
  - pano solto: superfícies costuradas em volta da silhueta medida (saia, casaco, capa);
  - placa: lâminas com espessura e rebordo, cada uma presa por inteiro a um osso só.
Cada vértice copia as formas do corpo (magro, pesado, musculoso...), e o pano solto fica
preso aos ossos "pano_*", que o jogo balança (scripts/player/cloth_motion.gd).

Eixos do glTF: x = esquerda do boneco, y = cima, z = frente. Só numpy/scipy, sem Blender.
"""
import json, math, struct, os
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix, diags
from scipy.ndimage import gaussian_filter1d

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
BODY = os.path.join(ROOT, "assets/characters/hero/SK_Hero_Modular.glb")
TAU = math.tau
CT = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
SHAPES = ["body_masculine", "body_feminine", "body_muscular", "body_thin", "body_heavy", "shoulders_wide"]
HEAD, NECK, TORSO, PELVIS, ARM, FORE, HAND, THIGH, CALF, FOOT = range(1, 11)


def col(h):
    """#rrggbb -> linear (é como o glTF guarda a cor dos vértices)"""
    c = np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)])
    return np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)


def grey(v):
    return np.array([v, v, v], float)


def sm(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def bell(x, c, w):
    return np.exp(-((np.asarray(x) - c) / w) ** 2)


def ridge(x):
    """dobra de pano: crista arredondada, vale estreito (0..1), período 1"""
    s = .5 + .5 * np.cos(TAU * np.asarray(x))
    return s ** .6


def noise1(x, seed=0):
    x = np.asarray(x, float)
    i = np.floor(x).astype(int)
    f = sm(x - i)
    h = lambda k: np.modf(np.abs(np.sin(k * 127.1 + seed * 311.7) * 43758.5453))[0]
    return h(i) * (1 - f) + h(i + 1) * f


# ---------------------------------------------------------------- corpo

class Corpo:
    def __init__(self):
        b = open(BODY, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        j = json.loads(b[20:20 + n])
        self.bin = b[28 + n:]
        self.j = j
        mesh = [m for m in j["meshes"] if m["name"] == "Body_Tripo"][0]
        prim = mesh["primitives"][0]
        at = prim["attributes"]
        P = self.acc(at["POSITION"]).astype(float)
        T = self.acc(prim["indices"]).reshape(-1, 3).astype(int)
        C = self.acc(at["COLOR_0"]).astype(float) / 65535
        reg = ((C > .5) * [1, 2, 4, 8]).sum(1)
        J, W = self.acc(at["JOINTS_0"]).astype(int), self.acc(at["WEIGHTS_0"]).astype(float)
        skin = j["skins"][0]
        self.nodes = [j["nodes"][i] for i in skin["joints"]]
        self.bones = [x["name"] for x in self.nodes]
        ib = self.acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        self.ibm = ib.astype(float)
        self.at = {nm: np.linalg.inv(ib[i])[:3, 3] for i, nm in enumerate(self.bones)}
        dense = np.zeros((len(P), len(self.bones)))
        np.add.at(dense, (np.arange(len(P))[:, None], J), W)
        dense /= dense.sum(1, keepdims=True)
        # dedos e pulso contam como mão: a manga não precisa seguir dedo nenhum
        for i, nm in enumerate(self.bones):
            for s in "lr":
                if nm.endswith("." + s) and nm.split(".")[0] in ("index", "middle", "pinky", "ring", "thumb", "handslot"):
                    dense[:, self.bones.index("hand." + s)] += dense[:, i]
                    dense[:, i] = 0
        names = mesh["extras"]["targetNames"]
        _, first, inv = np.unique(np.round(P, 5), axis=0, return_index=True, return_inverse=True)
        inv = inv.reshape(-1)
        self.P, self.W, self.reg = P[first], dense[first], reg[first]
        t = inv[T]
        self.treg = np.array([np.bincount(r).argmax() for r in reg[T]])
        ok = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
        self.T, self.treg = t[ok], self.treg[ok]
        self.D = {}
        for tg, nm in zip(prim["targets"], names):
            if nm in SHAPES:
                self.D[nm] = self.acc(tg["POSITION"]).astype(float)[first]
        self.N = normals(self.P, self.T)
        self.tree = cKDTree(self.P)
        rng = np.random.default_rng(3)
        a, b_, c = (self.P[self.T[:, k]] for k in range(3))
        area = np.linalg.norm(np.cross(b_ - a, c - a), axis=1)
        pick = rng.choice(len(area), 260000, p=area / area.sum())
        u, v = rng.random((2, len(pick)))
        f = u + v > 1
        u[f], v[f] = 1 - u[f], 1 - v[f]
        self.S = a[pick] + (b_ - a)[pick] * u[:, None] + (c - a)[pick] * v[:, None]
        self.Sreg = self.treg[pick]
        self._torso()

    def acc(self, i):
        a = self.j["accessors"][i]
        n, dt = NC[a["type"]], np.dtype(CT[a["componentType"]])
        out = np.zeros((a["count"], n), dt)
        if "bufferView" in a:
            v = self.j["bufferViews"][a["bufferView"]]
            out = np.frombuffer(self.bin, dt, a["count"] * n, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, n).copy()
        if "sparse" in a:
            s = a["sparse"]
            vi, vv = (self.j["bufferViews"][s[k]["bufferView"]] for k in ("indices", "values"))
            idx = np.frombuffer(self.bin, CT[s["indices"]["componentType"]], s["count"], vi.get("byteOffset", 0) + s["indices"].get("byteOffset", 0))
            out[idx] = np.frombuffer(self.bin, dt, s["count"] * n, vv.get("byteOffset", 0) + s["values"].get("byteOffset", 0)).reshape(-1, n)
        return out

    # silhueta do tronco: raio por (altura, ângulo), sem os braços, esticada como pano
    Y0, DY, NY, NA = .60, .02, 47, 72

    def _torso(self):
        ok = np.isin(self.Sreg, (NECK, TORSO, PELVIS, THIGH))
        S = self.S[ok]
        self.R = np.zeros((self.NY, self.NA))
        self.cz = np.zeros(self.NY)
        ang = np.arange(self.NA) * TAU / self.NA
        d = np.stack([np.sin(ang), np.cos(ang)], 1)
        for i in range(self.NY):
            y = self.Y0 + i * self.DY
            q = S[np.abs(S[:, 1] - y) < .022]
            if len(q) < 30:
                self.R[i], self.cz[i] = self.R[i - 1], self.cz[i - 1]
                continue
            self.cz[i] = (q[:, 2].max() + q[:, 2].min()) / 2
            xz = q[:, [0, 2]] - [0, self.cz[i]]
            sup = (xz @ d.T).max(0)                       # apoio: o pano pula os vales
            # raio do casco convexo: menor distância até as retas de apoio
            cosm = np.cos(ang[:, None] - ang[None, :])
            r = np.where(cosm > .05, sup[None, :] / np.maximum(cosm, .05), 9).min(1)
            self.R[i] = r
        self.cz = gaussian_filter1d(self.cz, 1.5)
        self.R = gaussian_filter1d(gaussian_filter1d(self.R, 1.4, axis=0), 1.2, axis=1, mode="wrap")
        self.R = (self.R + self.R[:, (-np.arange(self.NA)) % self.NA]) / 2     # simétrica

    def tronco(self, y, a):
        """raio do corpo e centro em z, para altura(s) e ângulo(s); ângulo 0 = frente, + = esquerda"""
        y, a = np.broadcast_arrays(np.asarray(y, float), np.asarray(a, float))
        fy = np.clip((y - self.Y0) / self.DY, 0, self.NY - 1.001)
        i = fy.astype(int)
        t = fy - i
        fa = (a / TAU * self.NA) % self.NA
        k = fa.astype(int) % self.NA
        s = fa - np.floor(fa)
        k2 = (k + 1) % self.NA
        r = (self.R[i, k] * (1 - s) + self.R[i, k2] * s) * (1 - t) + (self.R[i + 1, k] * (1 - s) + self.R[i + 1, k2] * s) * t
        return r, self.cz[i] * (1 - t) + self.cz[i + 1] * t

    def pesos(self, V, regs=None, k=6):
        """peso da pele mais próxima (média das k), para o pano dobrar junto"""
        if regs is None:
            d, i = self.tree.query(V, k)
            idx = i
        else:
            sel = np.flatnonzero(np.isin(self.reg, regs))
            d, i = cKDTree(self.P[sel]).query(V, k)
            idx = sel[i]
        w = 1 / (d + .004) ** 2
        w /= w.sum(1, keepdims=True)
        return (self.W[idx] * w[..., None]).sum(1)

    def osso(self, n, **bones):
        w = np.zeros((n, len(self.bones)))
        for nm, v in bones.items():
            w[:, self.bones.index(nm.replace("_", "."))] = v
        return w


def normals(P, T):
    n = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    out = np.zeros_like(P)
    for k in range(3):
        np.add.at(out, T[:, k], n)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)


def vizinhos(n, T):
    e = np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]])
    e = np.vstack([e, e[:, ::-1]])
    A = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)).tocsr()
    A.data[:] = 1
    return diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A


# ---------------------------------------------------------------- peça

class Peca:
    """malha + pesos (56 ossos do herói + ossos de pano) + cor por vértice"""

    def __init__(self, V, T, W, C, mat, vinco=62, cloth=None):
        self.V, self.T, self.W, self.mat, self.vinco = np.asarray(V, float), np.asarray(T, int), W, mat, vinco
        C = np.asarray(C, float)
        self.C = np.broadcast_to(C, (len(V), 3)).copy() if C.ndim == 1 else C.copy()
        self.cloth = cloth if cloth is not None else {}      # osso de pano -> pesos (n)

    def pinta(self, fn):
        self.C = fn(self.V, self.C)
        return self


class Roupa:
    def __init__(self, corpo):
        self.b = corpo
        self.pecas = []

    def mais(self, p):
        self.pecas.append(p)
        return p

    # ------------ casca: a pele vira pano
    def casca(self, regs, folga, cortes=(), alisa=14, dobra=None, cor=None, mat="Pano", escala=None, esp=.006, vira=True, riscas=None):
        """regs: regiões do corpo; folga(P) em metros; cortes: funções f(P) (mantém f>0)."""
        b = self.b
        keep = np.isin(b.treg, regs)
        T = b.T[keep]
        used, inv = np.unique(T, return_inverse=True)
        T = inv.reshape(-1, 3)
        P0, N0, W = b.P[used], b.N[used], b.W[used]
        A = vizinhos(len(P0), T)
        ease = folga(P0) if callable(folga) else np.full(len(P0), folga)
        # borda do recorte: não pode encolher ao alisar
        cnt = np.zeros(len(P0))
        e = np.sort(np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]]), 1)
        ue, c = np.unique(e, axis=0, return_counts=True)
        bor = np.unique(ue[c == 1])
        n = N0.copy()
        for _ in range(10):
            n = A @ n
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        P = P0 + n * ease[:, None]
        for it in range(alisa):
            Q = P + .6 * (A @ P - P)
            Q = Q - .30 * (A @ Q - Q) if it % 2 else Q
            Q[bor] = P[bor]
            P = Q
            # o pano nunca entra na pele
            gap = ((P - P0) * n).sum(1)
            low = np.maximum(ease * .72 - gap, 0)
            P = P + n * low[:, None]
        P = P + .5 * (A @ P - P)
        Wn = W
        for _ in range(3):
            Wn = .5 * Wn + .5 * (A @ Wn)
        if escala is not None:
            P = escala(P)
        # volume das dobras primeiro; o corte vem depois, reto na peça pronta (barra sem serrilha)
        n = normals(P, T)
        shade = np.ones(len(P))
        if dobra is not None:
            h, shade = dobra(P0, n)
            P = P + n * h[:, None]
        N = normals(P, T)
        nb = W.shape[1]
        attr = np.hstack([P, N, Wn, shade[:, None], P0])
        for f in cortes:                               # f(pele, pano): a máscara olha a pele, a linha olha o pano
            attr, T = corta(attr, T, f(attr[:, -3:], attr[:, :3]))
        P, Wn, shade, P0 = attr[:, :3], attr[:, 6:6 + nb], attr[:, -4], attr[:, -3:]
        C = cor(P0) if callable(cor) else np.broadcast_to(cor, (len(P), 3))
        C = C * shade[:, None]
        if riscas is not None:
            # listras de pano: a malha é cortada na linha exata, uma cor de cada lado
            s_, cores = riscas(P0, P), riscas.cores
            X = np.hstack([P, Wn, (shade * (.80 + .20 * sm((P0[:, 1] - .99) / .14)))[:, None], s_[:, None]])
            nb = Wn.shape[1]
            for k in range(int(np.floor(s_.min())), int(np.ceil(s_.max()))):
                x, t = corta(X, T, X[:, -1] - k) if (X[:, -1] > k).any() else (X[:0], T[:0])
                if len(t) == 0:
                    continue
                x, t = corta(x, t, k + 1 - x[:, -1])
                if len(t) == 0:
                    continue
                self.mais(Peca(x[:, :3], t, x[:, 3:3 + nb], cores[k % 2] * x[:, -2:-1], mat))
            return None
        if vira:
            P, T, Wn, C = engrossa(P, T, Wn, C, esp, 2)
        return self.mais(Peca(P, T, Wn, C, mat))

    # ------------ superfície em grade (linhas x colunas)
    def grade(self, G, W, C, mat, fecha=True, esp=.007, vinco=62, cloth=None, dentro=True, borda=0.0, vira=False):
        """G[linhas, colunas, 3], normais para fora quando as linhas descem e o ângulo cresce p/ a esquerda"""
        r, c = G.shape[:2]
        cc = c if fecha else c - 1
        i, k = np.meshgrid(np.arange(r - 1), np.arange(cc), indexing="ij")
        a, d = i * c + k, (i + 1) * c + k
        a2, d2 = i * c + (k + 1) % c, (i + 1) * c + (k + 1) % c
        T = np.concatenate([np.stack([a, d, a2], -1).reshape(-1, 3), np.stack([a2, d, d2], -1).reshape(-1, 3)])
        if vira:
            T = T[:, ::-1]
        V = G.reshape(-1, 3)
        C = np.broadcast_to(np.asarray(C, float), (r, c, 3)).reshape(-1, 3) if np.ndim(C) != 2 else C
        W = np.asarray(W).reshape(r * c, -1)
        cl = {k_: v.reshape(-1) for k_, v in (cloth or {}).items()}
        self.ult = (G, W.reshape(r, c, -1), cloth or {}, fecha)
        if dentro:
            m = len(V)
            keys = list(cl)
            X = np.hstack([W] + [cl[k_][:, None] for k_ in keys]) if keys else W
            V, T, X, C = engrossa(V, T, X, C, esp)
            W = X[:, :len(self.b.bones)]
            cl = {k_: X[:, len(self.b.bones) + q] for q, k_ in enumerate(keys)}
        return self.mais(Peca(V, T, W, C, mat, vinco, cl))

    # ------------ tubo por uma linha (cordão, alça, haste)
    def tubo(self, pts, r, W, C, mat, seg=10, achata=None, tampa=True, vinco=62):
        pts = np.asarray(pts, float)
        n = len(pts)
        r = np.broadcast_to(np.asarray(r, float), (n,))
        t = np.gradient(pts, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        up = np.array([0, 0, 1.0]) if abs(t[0][2]) < .8 else np.array([1.0, 0, 0])
        rows = []
        u = np.cross(t[0], up)
        for i in range(n):
            u = u - t[i] * u.dot(t[i])
            if np.linalg.norm(u) < .05 and i:          # curva de 90 graus: o lado antigo virou a direção
                u = np.cross(t[i], v)
            u /= np.linalg.norm(u)
            v = np.cross(t[i], u)
            a = np.arange(seg) * TAU / seg
            ax = achata if achata is not None else (1, 1)
            rows.append(pts[i] + r[i] * (np.cos(a)[:, None] * u * ax[0] + np.sin(a)[:, None] * v * ax[1]))
        G = np.array(rows)
        V = G.reshape(-1, 3)
        T = []
        for i in range(n - 1):
            for k in range(seg):
                a, b_, c, d = i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + k, (i + 1) * seg + (k + 1) % seg
                T += [(a, b_, c), (b_, d, c)]
        if tampa:
            V = np.vstack([V, pts[0], pts[-1]])
            m = n * seg
            for k in range(seg):
                T += [(m, (k + 1) % seg, k), (m + 1, (n - 1) * seg + k, (n - 1) * seg + (k + 1) % seg)]
        W = W(V) if callable(W) else np.broadcast_to(np.asarray(W).reshape(-1, len(self.b.bones))[0], (len(V), len(self.b.bones))).copy()
        return self.mais(Peca(V, np.array(T), W, C(V) if callable(C) else C, mat, vinco))

    def bola(self, c, r, W, C, mat, seg=14, rows=9, base=None):
        """elipsoide; base = matriz 3x3 com os eixos nas colunas"""
        r = np.broadcast_to(np.asarray(r, float), (3,))
        base = np.eye(3) if base is None else base
        th = np.linspace(.02, math.pi - .02, rows)
        a = np.arange(seg) * TAU / seg
        G = np.stack([np.sin(th)[:, None] * np.sin(a), np.broadcast_to(np.cos(th)[:, None], (rows, seg)), np.sin(th)[:, None] * np.cos(a)], -1) * r
        G = G @ base.T + c
        W = np.broadcast_to(np.asarray(W).reshape(-1, len(self.b.bones))[0], (rows, seg, len(self.b.bones)))
        return self.grade(G, W, C, mat, True, dentro=False)

    def caixa(self, c, half, W, C, mat, base=None, raio=.3):
        """caixa de cantos arredondados (superelipse)"""
        base = np.eye(3) if base is None else base
        half = np.asarray(half, float)
        th = np.linspace(.001, math.pi - .001, 13)
        a = (np.arange(28)) * TAU / 28
        p = lambda x: np.sign(x) * np.abs(x) ** raio
        G = np.stack([p(np.sin(th))[:, None] * p(np.sin(a)), np.broadcast_to(p(np.cos(th))[:, None], (13, 28)), p(np.sin(th))[:, None] * p(np.cos(a))], -1) * half
        G = G @ base.T + c
        W = np.broadcast_to(np.asarray(W).reshape(-1, len(self.b.bones))[0], (13, 28, len(self.b.bones)))
        return self.grade(G, W, C, mat, True, dentro=False, vinco=40)

    # ------------ gravação
    def grava(self, path, nome):
        b = self.b
        nb = len(b.bones)
        extra = sorted({k for p in self.pecas for k in p.cloth})
        nodes = [dict(name=x["name"]) for x in b.nodes]
        wrote = Glb()
        prims, mats = [], []
        total = 0
        for mat in dict.fromkeys(p.mat for p in self.pecas):
            Vs, Ns, Ts, Ws, Cs, As, off = [], [], [], [], [], [], 0
            for p in [q for q in self.pecas if q.mat == mat]:
                W = np.hstack([p.W, np.zeros((len(p.V), len(extra)))])
                for k, w in p.cloth.items():
                    W[:, nb + extra.index(k)] += w
                V, N, T, keep = quebra(p.V, p.T, p.vinco)
                Vs.append(V); Ns.append(N); Ts.append(T + off); Ws.append(W[keep]); Cs.append(p.C[keep]); As.append(traco(V, N))
                off += len(V)
            V, N, T, W, C = np.vstack(Vs), np.vstack(Ns), np.vstack(Ts), np.vstack(Ws), np.vstack(Cs)
            top = np.argsort(-W, axis=1)[:, :4]
            w4 = np.take_along_axis(W, top, 1)
            w4 /= np.maximum(w4.sum(1, keepdims=True), 1e-9)
            top = np.where(w4 > 0, top, 0)
            # formas do corpo: deslocamento da pele mais próxima
            d, i = b.tree.query(V, 8)
            k = 1 / (d + .02) ** 2
            k /= k.sum(1, keepdims=True)
            tg = []
            headish = W[:, b.bones.index("head")].copy()
            for nm in extra:                           # brinco e pena do chapéu são da cabeça
                if PANO[nm][0] == "head":
                    headish += W[:, nb + extra.index(nm)]
            for nm in SHAPES:
                D = (b.D[nm][i] * k[..., None]).sum(1) * (1 - headish)[:, None]
                tg.append({"POSITION": wrote.add(D.astype("<f4"), "VEC3", 34962, True)})
            prims.append({"attributes": {"POSITION": wrote.add(V.astype("<f4"), "VEC3", 34962, True),
                                         "NORMAL": wrote.add(N.astype("<f4"), "VEC3", 34962),
                                         "COLOR_0": wrote.add(np.hstack([np.clip(C, 0, 1), np.concatenate(As)[:, None]]).astype("<f4"), "VEC4", 34962),
                                         "JOINTS_0": wrote.add(top.astype("<u2"), "VEC4", 34962),
                                         "WEIGHTS_0": wrote.add(w4.astype("<f4"), "VEC4", 34962)},
                          "indices": wrote.add(T.reshape(-1, 1).astype("<u4"), "SCALAR", 34963), "material": len(mats), "targets": tg})
            mats.append({"name": "Mat_" + mat, "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 1}})
            total += len(T)
        # esqueleto: o do herói mais os ossos de pano
        src = [i for i in b.j["skins"][0]["joints"]]
        for q, i in enumerate(src):
            n = b.j["nodes"][i]
            for key in ("translation", "rotation", "scale"):
                if key in n:
                    nodes[q][key] = n[key]
            ch = [src.index(c) for c in n.get("children", []) if c in src]
            if ch:
                nodes[q]["children"] = ch
        ibm = [m for m in b.ibm]
        glob = {nm: np.linalg.inv(b.ibm[q]) for q, nm in enumerate(b.bones)}
        for nm in extra:
            par, pos = PANO[nm]
            M = np.eye(4)
            M[:3, 3] = pos
            L = np.linalg.inv(glob[par]) @ M
            glob[nm] = M
            nodes.append({"name": nm, "matrix": [float(x) for x in L.T.reshape(-1)]})
            pi = (b.bones + extra).index(par)
            nodes[pi].setdefault("children", []).append(nb + extra.index(nm))
            ibm.append(np.linalg.inv(M))
        ibmA = wrote.add(np.array(ibm).transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4", None)
        kids = {c for n in nodes for c in n.get("children", [])}
        roots = [q for q in range(len(nodes)) if q not in kids]
        nodes.append({"name": nome, "mesh": 0, "skin": 0})
        nodes.append({"name": "Rig", "children": roots + [len(nodes) - 1]})
        doc = {"asset": {"version": "2.0", "generator": "alfaiate"}, "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes,
               "meshes": [{"name": nome, "primitives": prims, "weights": [0.0] * len(SHAPES), "extras": {"targetNames": SHAPES}}],
               "skins": [{"joints": list(range(nb + len(extra))), "inverseBindMatrices": ibmA, "skeleton": roots[0]}], "materials": mats}
        wrote.save(path, doc)
        print("%-34s %6d tri  %s" % (os.path.basename(path), total, " ".join(m["name"][4:] for m in mats)))


class Glb:
    def __init__(self):
        self.b, self.views, self.accs = bytearray(), [], []

    def add(self, a, kind, target, minmax=False):
        v = {"buffer": 0, "byteOffset": len(self.b), "byteLength": a.nbytes}
        if target:
            v["target"] = target
        self.b += a.tobytes()
        self.b += b"\0" * (-len(self.b) % 4)
        self.views.append(v)
        ct = {"<f4": 5126, "<u2": 5123, "<u4": 5125}[a.dtype.str]
        acc = {"bufferView": len(self.views) - 1, "componentType": ct, "count": len(a), "type": kind}
        if minmax:
            acc["min"], acc["max"] = a.min(0).tolist(), a.max(0).tolist()
        self.accs.append(acc)
        return len(self.accs) - 1

    def save(self, path, doc):
        doc.update(accessors=self.accs, bufferViews=self.views, buffers=[{"byteLength": len(self.b)}])
        s = json.dumps(doc, separators=(",", ":")).encode()
        s += b" " * (-len(s) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(s) + len(self.b)) + struct.pack("<I4s", len(s), b"JSON") + s
                    + struct.pack("<I4s", len(self.b), b"BIN\0") + bytes(self.b))


def corta(X, T, f):
    """mantém f>0, cortando os triângulos na linha exata"""
    f = np.where(np.abs(f) < 1e-7, 1e-7, f)
    ins = f > 0
    c = ins[T].sum(1)
    out = [T[c == 3]]
    newX, cache, base = [], {}, len(X)

    def mid(a, b):
        k = (min(a, b), max(a, b))
        if k not in cache:
            t = f[a] / (f[a] - f[b])
            cache[k] = base + len(newX)
            newX.append(X[a] * (1 - t) + X[b] * t)
        return cache[k]
    extra = []
    for t in T[(c == 1) | (c == 2)]:
        s = ins[t]
        if s.sum() == 1:
            k = int(np.flatnonzero(s)[0])
            a, b, d = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
            extra.append((a, mid(a, b), mid(a, d)))
        else:
            k = int(np.flatnonzero(~s)[0])
            a, b, d = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
            m1, m2 = mid(a, b), mid(a, d)
            extra += [(m1, b, d), (m1, d, m2)]
    X = np.vstack([X] + ([np.array(newX)] if newX else []))
    T = np.vstack(out + ([np.array(extra)] if extra else []))
    used, inv = np.unique(T, return_inverse=True)
    return X[used], inv.reshape(-1, 3)


def engrossa(V, T, W, C, esp, aneis=None):
    """dá espessura: avesso para dentro e a borda costurada"""
    N = normals(V, T)
    n = len(V)
    e = np.vstack([T[:, [0, 1]], T[:, [1, 2]], T[:, [2, 0]]])
    key = np.sort(e, 1)
    _, inv, cnt = np.unique(key, axis=0, return_inverse=True, return_counts=True)
    b = e[cnt[inv.reshape(-1)] == 1]
    rim = np.vstack([np.stack([b[:, 1], b[:, 0], b[:, 0] + n], 1), np.stack([b[:, 1], b[:, 0] + n, b[:, 1] + n], 1)])
    back = T
    if aneis is not None:                              # só o avesso perto da borda aparece
        near = np.zeros(n, bool)
        near[b.reshape(-1)] = True
        for _ in range(aneis):
            near[T[near[T].any(1)].reshape(-1)] = True
        back = T[near[T].any(1)]
    T = np.vstack([T, back[:, ::-1] + n, rim])
    used, inv = np.unique(T, return_inverse=True)
    return (np.vstack([V, V - N * esp])[used], inv.reshape(-1, 3), np.vstack([W, W])[used], np.vstack([C, C * .55])[used])


def traco(V, N):
    """alfa da cor: quanto o traço preto da peça (shaders/gear_ink.gdshader) pode se aproximar da
    câmera sem furar a própria peça, medido pela espessura. alfa = 1 - metros / .024, nunca <= .5
    (o bit de região do contorno lê .5 para cima como 1)."""
    tree = cKDTree(V)
    fundo = np.full(len(V), np.inf)
    falta = np.arange(len(V))
    for k in (32, 160):                                       # malha densa: o outro lado está mais longe na lista
        d, i = tree.query(V[falta], min(k, len(V)))
        oposto = np.einsum("ij,ikj->ik", N[falta], N[i]) < -.3
        fundo[falta] = np.where(oposto, d, np.inf).min(1)
        falta = np.flatnonzero(~np.isfinite(fundo))
        if len(falta) == 0:
            break
    fundo[fundo > .020] = .003                                    # pano de uma folha só, ou volume grande
    # o meio de uma chapa não sobe: furava a peça colada por cima (pena no manto, gola na placa).
    # Beirada, debrum e pedra têm, bem perto, um vértice virado de lado.
    d, i = tree.query(V, min(32, len(V)))
    lado = np.abs(np.einsum("ij,ikj->ik", N, N[i])) < .55
    beira = (lado & (d < np.maximum(fundo * 1.6, .004)[:, None])).any(1)
    return 1 - np.where(beira, np.clip(fundo * .5, .0002, .0065), .0002) / .024


def quebra(V, T, ang):
    """normais suaves, com quina onde a dobra passa de `ang` graus"""
    fn = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    ar = np.linalg.norm(fn, axis=1)
    ok = ar > 1e-12
    T, fn, ar = T[ok], fn[ok], ar[ok]
    u = fn / ar[:, None]
    cos = math.cos(math.radians(ang))
    corners = T.reshape(-1)
    order = np.argsort(corners, kind="stable")
    start = np.searchsorted(corners[order], np.arange(len(V) + 1))
    newV, newN, keep, out = [], [], [], np.zeros(len(corners), int)
    for v in range(len(V)):
        cs = order[start[v]:start[v + 1]]
        if len(cs) == 0:
            continue
        f = cs // 3
        same = u[f] @ u[f].T > cos
        n = same @ fn[f]
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        groups = []
        for q, c in enumerate(cs):
            for g in groups:
                if n[q] @ newN[g] > .9995:
                    out[c] = g
                    break
            else:
                groups.append(len(newV))
                out[c] = len(newV)
                newV.append(V[v]); newN.append(n[q]); keep.append(v)
    return np.array(newV), np.array(newN), out.reshape(-1, 3), np.array(keep)


# ---------------------------------------------------------------- ossos de pano
# Sempre os mesmos lugares, para qualquer roupa: trocar de peça não mexe no esqueleto.
SAIA_Y = [1.00, .74, .48]
SAIA_FIM = .22
SAIA_N = 8
CAPA_Y = [1.36, 1.10, .82, .54]
CAPA_FIM = .26
CAPA_X = [-.17, 0.0, .17]
PANO = {}
for _k in range(SAIA_N):
    _a = _k * TAU / SAIA_N
    for _j, _y in enumerate(SAIA_Y):
        _r = .16 + (1.00 - _y) * .20
        PANO["pano_saia%d_%d" % (_k, _j)] = ("hips" if _j == 0 else "pano_saia%d_%d" % (_k, _j - 1),
                                             np.array([math.sin(_a) * _r * 1.12, _y, math.cos(_a) * _r * .95 - .015]))
for _k, _x in enumerate(CAPA_X):
    for _j, _y in enumerate(CAPA_Y):
        PANO["pano_capa%d_%d" % (_k, _j)] = ("chest" if _j == 0 else "pano_capa%d_%d" % (_k, _j - 1),
                                             np.array([_x * (1 + .35 * _j / 3), _y, -.185 - .035 * _j]))


def trilho(y, ys, fim):
    """pesos de cada altura nos elos da corrente, com passagem suave"""
    y = np.asarray(y, float)
    out = []
    lim = list(ys) + [fim]
    for j in range(len(ys)):
        up = 1.0 if j == 0 else sm((lim[j] + .07 - y) / .14)
        dn = 0.0 if j == len(ys) - 1 else sm((lim[j + 1] + .07 - y) / .14)
        out.append(np.broadcast_to(up - dn, y.shape))
    return out


def peso_saia(corpo, y, a, solta=1.0):
    """saia: presa no quadril em cima, nos ossos de pano para baixo"""
    y, a = np.broadcast_arrays(y, a)
    s = sm((1.0 - y) / .10) * solta
    W = np.zeros(y.shape + (len(corpo.bones),))
    W[..., corpo.bones.index("hips")] = 1 - s
    f = (a / TAU * SAIA_N) % SAIA_N
    k = np.floor(f).astype(int) % SAIA_N
    t = f - np.floor(f)
    cl = {}
    for j, w in enumerate(trilho(y, SAIA_Y, SAIA_FIM)):
        for c in range(SAIA_N):
            v = w * s * (np.where(k == c, 1 - t, 0) + np.where((k + 1) % SAIA_N == c, t, 0))
            if v.max() > 1e-4:
                cl["pano_saia%d_%d" % (c, j)] = v
    return W, cl


def peso_capa(corpo, x, y):
    x, y = np.broadcast_arrays(x, y)
    s = sm((1.38 - y) / .10)
    W = np.zeros(y.shape + (len(corpo.bones),))
    W[..., corpo.bones.index("chest")] = 1 - s
    wide = 1 + .35 * np.clip((1.36 - y) / .82, 0, 1)
    f = np.clip((x / wide + .17) / .17, 0, 2)
    cl = {}
    for j, w in enumerate(trilho(y, CAPA_Y, CAPA_FIM)):
        for c in range(3):
            v = w * s * np.clip(1 - np.abs(f - c), 0, 1)
            if v.max() > 1e-4:
                cl["pano_capa%d_%d" % (c, j)] = v
    return W, cl
