"""Roupa inicial do herói (aba Roupa do criador): camisas, casacos, calças, botas e sapatos.

    python tools/alfaiate/iniciais.py [bota_cadarco colete_couro ...]

Saída: assets/characters/hero/outfits/<peça>.glb. O que leva "Tinto" no material recebe a cor
escolhida pelo jogador (Cor de cima / Cor de baixo); o resto tem cor própria no vértice.
Conferir com tests/starter_outfit_sheet.gd."""
from npcs import *
from sets import botoes

DESTINO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "characters", "hero", "outfits")
MARROM, CASTANHO, CAFE = col("#68402a"), col("#4e3226"), col("#3a261c")
CREME, FERRO, SOLA = col("#d2be98"), col("#a7a49c"), col("#2a1c15")
CORDAO = col("#2e1f17")
TINTA = grey(1.0)


# ---------------------------------------------------------------- ferragens
def fivela(m, c, n, eixo, W, larg=.026, alt=.022, r=.0036, cor=FERRO):
    """fivela retangular: c no centro, n para fora, eixo = direção em que a tira corre"""
    n = n / np.linalg.norm(n)
    e = eixo - n * eixo.dot(n)
    e /= np.linalg.norm(e)
    u = np.cross(n, e)
    k = [c + e * x * larg / 2 + u * y * alt / 2 + n * .004 for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    for i in range(4):
        m.tubo([k[i], k[(i + 1) % 4]], r, W, cor, "Metal", seg=6)
    m.tubo([c - e * larg * .5 + n * .006, c + e * larg * .42 + n * .007], r * .75, W, cor, "Metal", seg=5)


def tira_perna(m, parte, t0, larg, folga, cor, inclina=0.0, fase=0.0, fiv=.55, esp=.006):
    """cinta em volta da coxa ou da canela, torta se `inclina`; fivela do lado de fora"""
    nx = {"upperleg": ("lowerleg", (THIGH, CALF)), "lowerleg": ("foot", (CALF, FOOT))}[parte]
    for s, sg in (("l", 1), ("r", -1)):
        f = m.membro(parte + "." + s, nx[0] + "." + s, nx[1], 0, 1, 0)
        a = (np.arange(30) * TAU / 30)[None, :]
        q = np.linspace(-1, 1, 5)[:, None]
        t = t0 + inclina * np.cos(a * 1.0 * sg - fase) + q * larg / 2
        G = f(t, a, folga + .003 * (1 - q ** 2))
        w = m.b.osso(1, **{parte + "_" + s: 1})
        m.grade(G, np.broadcast_to(w[0], (5, 30, len(m.b.bones))), np.asarray(cor) * (1 - .22 * np.abs(q))[..., None] * np.ones((1, 30, 1)), "Couro", esp=esp, vinco=50)
        if fiv is not None:
            at = lambda x: f(np.array([t0 + inclina * math.cos(x - fase)]), np.array([x * sg]), np.array([folga + .004]))[0]
            c, d = at(fiv), at(fiv + .12) - at(fiv - .12)
            up = m.b.at[parte + "." + s] - m.b.at[nx[0] + "." + s]
            n = np.cross(d, up) * sg
            fivela(m, c, n if n[2] * math.cos(fiv) + n[0] * sg * math.sin(fiv) > 0 else -n, d, w, .034, .034, .0042)


# ---------------------------------------------------------------- calçado
class Pe:
    """forma do sapato de um pé: gáspea em arco, sola com salto"""
    Z = np.array([-.236, -.229, -.205, -.165, -.12, -.075, -.03, .015, .055, .088, .112, .129, .138])
    LARG = np.array([.030, .044, .056, .059, .055, .054, .056, .063, .067, .064, .055, .038, .014])
    TOPO = np.array([.060, .085, .112, .128, .134, .130, .114, .092, .076, .069, .061, .049, .030])

    def __init__(self, m, s):
        self.m, self.s, self.sg = m, s, 1 if s == "l" else -1
        S = m.b.S[(m.b.Sreg == FOOT) & (m.b.S[:, 0] * self.sg > 0)]
        c = []
        for z in self.Z:
            q = S[np.abs(S[:, 2] - np.clip(z, -.22, .12)) < .016]
            c.append((q[:, 0].max() + q[:, 0].min()) / 2)
        self.cx = gaussian_filter1d(np.array(c), 1.6, mode="nearest")

    def med(self, z):
        return np.interp(z, self.Z, self.cx), np.interp(z, self.Z, self.LARG), np.interp(z, self.Z, self.TOPO)

    def base(self, z):
        """piso da gáspea: o arco sobe entre o salto e a planta"""
        return .012 + .010 * bell(z, -.075, .05)

    def topo(self, z, x, fora=0.0):
        """ponto da gáspea a x metros do meio"""
        cx, hw, top = self.med(z)
        c = np.clip(abs(x) / hw, 0, .999) ** (1 / .82)
        y0 = self.base(z)
        return np.array([cx + x, y0 + (top - y0) * math.sqrt(1 - c * c) ** .90 + fora, z])

    def pesos(self, z):
        k = sm((np.asarray(z, float) - .02) / .06)
        W = np.zeros(np.shape(z) + (len(self.m.b.bones),))
        W[..., self.m.b.bones.index("foot." + self.s)] = 1 - k
        W[..., self.m.b.bones.index("toes." + self.s)] = k
        return W

    def gaspea(self, cor, bico, sola=SOLA, vira=None):
        m = self.m
        zs = np.unique(np.concatenate([np.linspace(self.Z[0], self.Z[-1], 26), [.052, .058]]))
        cx, hw, top = self.med(zs)
        hw, top = gaussian_filter1d(hw, .8, mode="nearest"), gaussian_filter1d(top, .8, mode="nearest")
        n = 24
        g = np.linspace(-.10, math.pi + .10, n - 4)
        g = np.concatenate([g, np.linspace(math.pi + .5, TAU - .5, 4)])
        p = lambda x, k: np.sign(x) * np.abs(x) ** k
        cap = sm((zs - .050) / .008) * .0035               # biqueira é outra peça de couro, por cima
        vinco = .0035 * bell(zs, .022, .008) + .0025 * bell(zs, .002, .007)
        y0 = self.base(zs)
        G = np.stack([cx[:, None] + (hw + cap)[:, None] * p(np.cos(g), .82),
                      np.where(np.sin(g) > 0, y0[:, None] + (top + cap - vinco - y0)[:, None] * np.abs(np.sin(g)) ** .90, y0[:, None] - .010 * np.abs(np.sin(g))),
                      np.repeat(zs[:, None], n, 1)], -1)[::-1]
        zz = G[..., 2]
        C = np.where((zz > .053)[..., None], bico, cor)
        C = np.where((zz < -.185)[..., None], np.asarray(bico) * .95, C)      # contraforte do calcanhar
        sombra = (.70 + .34 * sm(G[..., 1] / .07)) * (1 - .30 * bell(zz, .053, .004)) * (1 - .25 * bell(zz, -.185, .005)) * (1 - .22 * bell(zz, .012, .012))
        m._tampado(G, self.pesos(zz), C * sombra[..., None], "Couro", 60)
        # vira e sola acompanham o contorno; o salto é um bloco à parte
        def placa(za, zb, y1, y2, grow, c, k=18):
            z = np.linspace(za, zb, k)
            ccx, h, _ = self.med(z)
            h = h + grow
            pts = [(1, y1), (1, y2), (.86, y2 + .001), (-.86, y2 + .001), (-1, y2), (-1, y1), (-.86, y1 - .001), (.86, y1 - .001)]
            lift = .010 * bell(z, -.075, .05) if y1 > -.004 else 0 * z
            H = np.stack([np.stack([ccx + h * x, y + lift * (1 if y > -.01 else 0), z], -1) for x, y in pts], 1)[::-1]
            m._tampado(H, self.pesos(H[..., 2]), c, "Couro", 40)
        placa(-.243, .143, .002, .013, .0075, vira if vira is not None else np.asarray(sola) * 1.9, 30)
        placa(-.030, .141, -.018, .003, .0060, sola)
        placa(-.241, -.128, -.018, .004, .0050, sola, 12)


def frente_bota(m, pe, t0, t1, folga, n):
    """caminho do cadarço na frente do cano: centros, para fora, lado"""
    s = pe.s
    f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
    return f, np.linspace(t0, t1, n)


def cano(m, pe, cor, alto, folga=.027, rugas=1.0, ate=1.04, boca=.001):
    """cano da bota: panturrilha solta, tornozelo com rugas, frente aberta com língua"""
    b, s = m.b, pe.s
    f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
    t = np.linspace(alto, ate, 26)[:, None]
    a = (np.arange(36) * TAU / 36)[None, :]
    A = np.angle(np.exp(1j * a))
    anel = ridge(t * 11 + .28 * np.cos(a) + .10 * np.sin(2 * a))
    ruga = rugas * .0075 * (bell(t, .80, .13) + .45 * bell(t, .45, .10)) * (anel - .55)
    e = folga + boca * sm((alto + .16 - t) / .16) + ruga
    e = e + .0045 * sm((np.abs(A) - .20) / .06) * (np.abs(A) < 1.0)      # as abas dos ilhoses por cima da língua
    e = e - .0030 * bell(np.abs(A), 1.02, .05) - .0030 * bell(A, math.pi, .05) - .0030 * bell(A, -math.pi, .05)
    tt = np.minimum(t, .88)
    G = f(tt, a, e) + ((t - tt) * np.ones_like(a))[..., None] * (b.at["foot." + s] - b.at["lowerleg." + s])
    # o tornozelo afina e entra na gáspea
    j = sm((t - .87) / .15)[..., None] * np.ones(G.shape)
    cx = .203 * pe.sg
    alvo = np.stack([cx + .0800 * np.sin(a) * np.ones_like(t) + .022 * pe.sg * np.clip(np.cos(a), 0, 1) ** 2, (.098 + .012 * np.cos(a)) * np.ones_like(t), -.148 + .091 * np.cos(a) * np.ones_like(t)], -1)
    G = G * (1 - j) + alvo * j
    G[..., 1] -= sm((t - .96) / .08) * (.030 + .032 * (.5 - .5 * np.cos(a)))      # atrás desce até o contraforte
    sh = np.clip(1 + ruga * 34, .62, 1.10) * (1 - .18 * sm((t - .78) / .25))
    sh = sh * (1 - .34 * bell(np.abs(A), .22, .045)) * (1 - .26 * bell(np.abs(A), 1.02, .035)) * np.where(np.abs(A) < .20, .72, 1.0)
    k = sm((t - .80) / .22) * np.ones_like(a)
    W = np.zeros(G.shape[:2] + (len(b.bones),))
    W[..., b.bones.index("lowerleg." + s)] = 1 - k
    W[..., b.bones.index("foot." + s)] = k
    m.grade(G, W, np.asarray(cor) * sh[..., None], "Couro", esp=.009, vinco=60)

    def ponto(tq, ang, fora=0.0):
        x = min(tq, .88)
        P = f(np.array([x]), np.array([ang * pe.sg]), np.array([folga + .0045 + fora]))[0]
        return P + (tq - x) * (b.at["foot." + s] - b.at["lowerleg." + s])
    return f, ponto


def peso_cano(m, s, t):
    k = float(sm((t - .80) / .22))
    return m.b.osso(1, **{"lowerleg_" + s: 1 - k, "foot_" + s: k})


def cadarco(m, pares, pesos, cor=CORDAO, r=.0034, ilhos=FERRO, laco=True, sg=1):
    """pares = [(esquerda, direita, para fora)] de cima para baixo: X entre os ilhoses e laço no alto"""
    for i, (A, B, n) in enumerate(pares):
        for P in (A, B):
            m.bola(P + n * .001, .0052, pesos[i], ilhos, "Metal", 8, 5)
        if i + 1 < len(pares):
            C, D, n2 = pares[i + 1]
            nn = (n + n2) / np.linalg.norm(n + n2)
            for P, Q, h in ((A, D, .007), (B, C, .0035)):
                M = (P + Q) / 2 + nn * h
                t = m.tubo([P + n * .003, (P * .75 + Q * .25) + nn * (h * .8), M, (P * .25 + Q * .75) + nn * (h * .8), Q + n2 * .003], r, pesos[i], cor, "Couro", seg=6)
        else:
            m.tubo([A + n * .003, (A + B) / 2 + n * .005, B + n * .003], r, pesos[i], cor, "Couro", seg=6)
    if laco:
        A, B, n = pares[0]
        c, w = (A + B) / 2 + n * .007, pesos[0]
        x = (A - B) / np.linalg.norm(A - B)
        y = np.cross(n, x)
        y = y if y[1] > 0 else -y
        m.bola(c, .0062, w, cor, "Couro", 8, 6)
        for k in (-1, 1):
            m.tubo([c, c + x * k * .017 + y * .010 + n * .006, c + x * k * .031 + y * .002 + n * .005, c + x * k * .020 - y * .009 + n * .004, c], r, w, cor, "Couro", seg=6)
            m.tubo([c, c + x * k * .010 - y * .018 + n * .005, c + x * k * .016 - y * .044 + n * .003], r, w, cor, "Couro", seg=6)


def pares_cano(m, ponto, s, ts, ang=.30):
    out, W = [], []
    ax = m.b.at["foot." + s] - m.b.at["lowerleg." + s]
    for t in ts:
        A, B = ponto(t, ang, .003), ponto(t, -ang, .003)
        n = np.cross(A - B, ax)
        n = n if n[2] > 0 else -n
        out.append((A, B, n / np.linalg.norm(n)))
        W.append(peso_cano(m, s, t))
    return out, W


def desvio(pe, z):
    """o pé aponta para fora e a canela não: o meio do cadarço passa de um para o outro"""
    return -.020 * pe.sg * float(sm((.010 - z) / .06))


def pares_peito(pe, zs, x0=.018, x1=.024):
    """ilhoses no peito do pé"""
    out, W = [], []
    for i, z in enumerate(zs):
        x = x0 + (x1 - x0) * i / max(len(zs) - 1, 1)
        d0 = desvio(pe, z)
        A, B = pe.topo(z, d0 + x * pe.sg, .003), pe.topo(z, d0 - x * pe.sg, .003)
        d = pe.topo(z + .01, d0) - pe.topo(z - .01, d0)
        n = np.cross(d, [1, 0, 0])
        n = n if n[1] > 0 else -n
        out.append((A, B, n / np.linalg.norm(n)))
        W.append(pe.pesos(np.array([z])))
    return out, W


def lingua(m, pe, zs, larg, cor, grossa=.004):
    """tira de couro que assenta no peito do pé (língua ou aba dos ilhoses)"""
    G = np.array([[pe.topo(z, desvio(pe, z) + x * larg(z) * pe.sg, grossa * (1 - .5 * abs(x))) for x in np.linspace(-1, 1, 7)] for z in zs])
    if pe.sg < 0:
        G = G[:, ::-1]
    p = m.grade(G, pe.pesos(G[..., 2]), cor, "Couro", False, esp=.004)
    n = len(p.T) // 3
    if np.cross(p.V[p.T[:n, 1]] - p.V[p.T[:n, 0]], p.V[p.T[:n, 2]] - p.V[p.T[:n, 0]])[:, 1].sum() < 0:
        m.pecas.pop()
        m.grade(G[:, ::-1], pe.pesos(G[..., 2]), cor, "Couro", False, esp=.004)


def canhao(m, pe, cor, t0, t1, folga, ponta=0.0, abre=.016, fenda=True):
    """beira virada para baixo, aberta do lado de fora, com costura"""
    s = pe.s
    f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
    fora = math.pi / 2 * pe.sg
    a = np.linspace(fora + .16, fora + TAU - .16, 40)[None, :] if fenda else (np.arange(40) * TAU / 40)[None, :]
    q = np.linspace(0, 1, 9)[:, None]
    A = np.angle(np.exp(1j * a))
    t = t0 + (t1 - t0) * q + ponta * q * np.exp(-(A / .55) ** 2)
    e = folga + .004 + abre * q ** .8 + .004 * np.sin(q * math.pi) + .0030 * np.cos(3 * a) * q
    G = f(t, a, e)
    C = np.asarray(cor) * np.where((q > .80) & (q < .95), .66, 1.0 - .10 * q)[..., None] * np.ones((1, 40, 1))
    w = m.b.osso(1, **{"lowerleg_" + s: 1})
    m.grade(G, np.broadcast_to(w[0], (9, 40, len(m.b.bones))), C, "Couro", not fenda, esp=.009)
    m.vies(np.asarray(cor) * .70, .0042, "Couro", topo=True)
    if fenda:                                           # tirinhas de couro que amarram a fenda
        for y in (.35, .75):
            c = f(np.array([t0 + (t1 - t0) * y]), np.array([fora]), np.array([folga + abre * .9 + .008]))[0]
            n = np.array([pe.sg, 0, 0.])
            m.bola(c, .0075, w, CORDAO * 1.4, "Couro", 8, 6)
            for k in (-1, 1):
                m.tubo([c, c + n * .012 + [0, -.014, .014 * k], c + n * .009 + [0, -.044, .021 * k]], [.0042, .0042, .0028], w, CORDAO * 1.4, "Couro", seg=6)


def bota_cadarco(b):
    """cadarço de cima a baixo, beira virada, biqueira e salto"""
    m = Moldes(b)
    for s in "lr":
        pe = Pe(m, s)
        pe.gaspea(MARROM, MARROM * .74)
        f, ponto = cano(m, pe, MARROM, .13)
        canhao(m, pe, MARROM * 1.12, .10, .33, .034, abre=.012)
        lingua(m, pe, np.linspace(-.075, .030, 10), lambda z: .030 + .10 * max(0, z + .03), MARROM * .84)
        P, W = pares_cano(m, ponto, s, (.38, .46, .54, .62, .70, .78, .85))
        Q, X = pares_peito(pe, (-.038, -.014, .010))
        cadarco(m, P + Q, W + X)
    return m


def bota_fivela(b):
    """cano liso com cintas tortas e fivelas, joelheira de couro em ponta"""
    m = Moldes(b)
    for s in "lr":
        pe = Pe(m, s)
        pe.gaspea(CASTANHO, CASTANHO * .72)
        cano(m, pe, CASTANHO, .10, rugas=1.15)
        canhao(m, pe, MARROM, .06, .19, .034, ponta=.13, abre=.007, fenda=False)
        # correia do peito do pé
        z = np.linspace(-.064, -.036, 5)
        g = np.linspace(-.97, .97, 17)
        G = np.array([[pe.topo(zz, x * pe.med(zz)[1], .0045) for x in g] for zz in z])
        for t in (G,):
            p = m.grade(t[::-1], pe.pesos(t[..., 2]), MARROM * .9, "Couro", False, esp=.004)
            n = len(p.T) // 3
            if np.cross(p.V[p.T[:n, 1]] - p.V[p.T[:n, 0]], p.V[p.T[:n, 2]] - p.V[p.T[:n, 0]])[:, 1].sum() < 0:
                m.pecas.pop()
                m.grade(t, pe.pesos(t[..., 2]), MARROM * .9, "Couro", False, esp=.004)
        c = pe.topo(-.050, .026 * pe.sg, .008)
        fivela(m, c, np.array([.45 * pe.sg, 1, .35]), np.array([1.0, -.4 * pe.sg, 0]), pe.pesos(np.array([-.05])), .030, .032, .004)
    tira_perna(m, "lowerleg", .40, .075, .036, MARROM, .040, .6)
    tira_perna(m, "lowerleg", .57, .075, .036, MARROM * .92, .040, .6)
    tira_perna(m, "lowerleg", .74, .070, .036, MARROM, .040, .6)
    return m


def sapato(b):
    """sapato baixo de amarrar, gola acolchoada"""
    m = Moldes(b)
    for s in "lr":
        pe = Pe(m, s)
        pe.gaspea(MARROM * 1.05, CASTANHO * .92)
        f, ponto = cano(m, pe, MARROM * 1.05, .815, folga=.020, rugas=.35, boca=.004)
        a = np.linspace(0, TAU, 37)
        ring = f(np.full(37, .815), a, np.full(37, .022))
        m.tubo(ring, .0085, peso_cano(m, s, .815), CASTANHO, "Couro", seg=8, tampa=False)
        lingua(m, pe, np.linspace(-.075, .030, 10), lambda z: .030 + .10 * max(0, z + .03), CASTANHO * .9)
        Q, X = pares_peito(pe, (-.056, -.036, -.014, .010))
        cadarco(m, Q, X, cor=CREME * .75)
    return m


# ---------------------------------------------------------------- partes de cima
def peso_tronco(b):
    return lambda V: b.pesos(np.atleast_2d(V), (TORSO, NECK), 14)


def colarinho(m, cor, mat, alto=1.520, a0=.42, base=1.450, forro=None):
    """gola de pé, aberta na frente, encostada no pescoço"""
    def cai(G, a, q):
        G = G.copy()
        f = np.clip(np.cos(a), 0, 1) ** 2
        G[..., 1] -= .040 * f
        G[..., 2] += .012 * f * q
        return G
    m.torno([(.119, alto), (.117, alto - .024), (.120, alto - .050), (.136, base)], cor, mat, c=(0, 0, -.066), prof=.94, osso={"neck": .45, "chest": .55}, a0=a0, a1=TAU - a0, cols=40, esp=.007, mexe=cai)
    m.vies(np.asarray(cor) * .80 if forro is None else forro, .0045, mat, topo=True)


def cadarco_peito(m, ys, abre, folga, cor=CORDAO, ilhos=FERRO, r=.0038, laco=True):
    b = m.b
    pares, W = [], []
    for y in ys:
        a = abre(y)
        A, B = m.no_tronco(y, a, folga), m.no_tronco(y, -a, folga)
        pares.append((A, B, np.array([0, .10, 1.0]) / math.hypot(1, .10)))
        W.append(b.pesos(np.array([(A + B) / 2]), (TORSO,), 14))
    cadarco(m, pares, W, cor, r, ilhos, laco)


def assentada(m, stops, folga, passos=60):
    """caminho colado no corpo a `folga` metros da pele: stops = (altura, ângulo) no tronco ou (x, y, z)"""
    from scipy.interpolate import PchipInterpolator
    b = m.b
    Q = np.array([m.no_tronco(np.array([q[0]]), np.array([q[1]]), folga * (.5 if q[0] < 1.05 else 1))[0] if len(q) == 2 else q for q in stops], float)
    d = np.append(0, np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1)))
    k = np.linspace(0, d[-1], passos)
    P = np.stack([PchipInterpolator(d, Q[:, i])(k) for i in range(3)], 1)
    sel = np.flatnonzero(np.isin(b.reg, (TORSO, NECK, ARM, PELVIS)) & (np.abs(b.P[:, 0]) < .24))
    tree = cKDTree(b.P[sel])
    cheia = folga
    for it in range(8):
        folga = cheia * (.50 + .50 * sm((P[:, 1] - 1.035) / .06))         # as pontas somem debaixo do cinto
        dd, i = tree.query(P, 12)
        w = 1 / (dd + .02) ** 2
        w = (w / w.sum(1, keepdims=True))[..., None]
        n = (b.N[sel][i] * w).sum(1)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
        falta = folga - ((P - (b.P[sel][i] * w).sum(1)) * n).sum(1)
        falta = np.where(falta > 0, falta, falta * (P[:, 1] > 1.33))      # no peito a tira pula o vale; no ombro encosta
        P = P + n * falta[:, None]
        P[1:-1] = gaussian_filter1d(P, 1.2, axis=0)[1:-1]
    return P, gaussian_filter1d(n, 2.0, axis=0)


def correia(m, stops, larg, cor, folga, fiv=None, passos=60):
    """tira com beira escura e fivela em `fiv` (0..1 do caminho)"""
    b = m.b
    P, N = assentada(m, stops, folga, passos)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    N = N - T * (N * T).sum(1, keepdims=True)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    S = np.cross(N, T)
    u = np.linspace(-1, 1, 7)
    G = P[:, None] + S[:, None] * (u * larg / 2)[None, :, None] + N[:, None] * (.003 * (1 - u ** 2))[None, :, None]
    C = np.asarray(cor) * np.where(np.abs(u) > .9, .62, 1.0)[None, :, None] * np.ones((passos, 1, 1))
    W = b.pesos(P, (TORSO, PELVIS, NECK), 24)[:, None] * np.ones((1, 7, 1))
    m.grade(G, W, C, "Couro", False, esp=.006)
    p = m.pecas[-1]
    h = len(p.T) // 3
    f = np.cross(p.V[p.T[:, 1]] - p.V[p.T[:, 0]], p.V[p.T[:, 2]] - p.V[p.T[:, 0]])[:(passos - 1) * 12]
    if (f * np.repeat(N[:-1], 6, 0).repeat(2, 0)[:len(f)]).sum() < 0 and (f.sum(0) @ N.sum(0)) < 0:
        m.pecas.pop()
        m.grade(G, W, C, "Couro", False, esp=.006, vira=True)
    if fiv is not None:
        i = int(fiv * (passos - 1))
        fivela(m, P[i] + N[i] * .005, N[i], T[i], W[i:i + 1, 0], larg * 1.05, larg * 1.35, .0044)


SUSP = [(1.02, .52), (1.16, .47), (1.30, .46), (.098, 1.42, .06), (.108, 1.50, -.045), (.095, 1.42, -.17), (1.28, 2.75), (1.02, 2.72)]
CRUZ = [(1.02, -.95), (1.14, -.52), (1.255, .03), (.080, 1.38, .09), (.118, 1.50, -.045), (.085, 1.40, -.19), (1.24, 3.05), (1.02, 3.75)]


def espelha(stops):
    return [(q[0], -q[1]) if len(q) == 2 else (-q[0], q[1], q[2]) for q in stops]


def cinto_torto(m, cor, y=.985, cai=.045, fase=.9, folga=.062, alt=.017, fiv=None):
    """segundo cinto, frouxo, caído para um lado"""
    a = (np.arange(64) * TAU / 64)[None, :]
    q = np.linspace(-1, 1, 5)[:, None]
    yy = lambda x: y - cai * np.cos(x - fase)
    r = lambda x, h: m.no_tronco(np.maximum(yy(x) - h, .93), x, folga)
    G = r(a, q * alt)
    G[..., 1] = yy(a) - q * alt
    m.grade(G, m._hips(5, 64), np.asarray(cor) * np.where(np.abs(q) > .7, .72, 1.0)[..., None] * np.ones((1, 64, 1)), "Couro", esp=.008, vinco=50)
    x = fase * .25 if fiv is None else fiv
    at = lambda v: np.array([*r(np.array([v]), 0.)[0][[0]], yy(v), r(np.array([v]), 0.)[0][2]])
    c, d = at(x), at(x + .05) - at(x - .05)
    n = np.array([math.sin(x), 0, math.cos(x)])
    fivela(m, c + n * .004, n, d, m.b.osso(1, hips=1), .046, alt * 2.6, .0050)
    m.tubo([c + n * .006 + d / np.linalg.norm(d) * .035, c + n * .010 + d / np.linalg.norm(d) * .060 + [0, -.030, 0], c + n * .008 + d / np.linalg.norm(d) * .068 + [0, -.110, 0]], .012, m.b.osso(1, hips=1), np.asarray(cor) * .9, "Couro", seg=8, achata=(1, .3))


def alforje(m, a, cor, y=.905, tam=(.066, .076, .034), folga=.066, tiras=1):
    """bolsa de aba com correias e fivelas; assenta no quadril"""
    n = np.array([math.sin(a), 0, math.cos(a)])
    B = np.stack([np.array([n[2], 0, -n[0]]), [0, 1, 0], n], 1)
    c = m.no_tronco(max(y, .95), a, folga + tam[2])
    c[1] = y
    s = "l" if math.sin(a) > 0 else "r"
    w = m.b.osso(1, **{"hips": .82, "upperleg_" + s: .18})
    cor = np.asarray(cor)
    m.caixa(c, tam, w, cor, "Couro", B, .42)
    # aba que cobre a frente até o meio, com beira pespontada
    q = np.linspace(0, 1, 12)[:, None]
    u = np.linspace(-1, 1, 11)[None, :]
    h = np.where(q < .35, 1.0, 1 - (q - .35) / .65 * 1.15)
    z = np.where(q < .35, -.8 + q / .35 * 1.85, 1.05 + .05 * np.sin((q - .35) / .65 * math.pi))
    L = np.stack([u * tam[0] * 1.07 * np.ones_like(q), (h * tam[1] + .006) * np.ones_like(u) - .010 * (1 - u ** 2) * q, z * (tam[2] + .005) * np.ones_like(u) - .006 * u ** 4], -1)
    G = c + L[..., :1] * B[:, 0] + L[..., 1:2] * B[:, 1] + L[..., 2:] * B[:, 2]
    C = cor * np.where((np.abs(u) > .86) | (q > .92), .62, .84)[..., None]
    p = m.grade(G, np.broadcast_to(w[0], (12, 11, len(m.b.bones))), C, "Couro", False, esp=.005)
    m._confere(p, c)
    for x in ((0,) if tiras == 1 else (-.5, .5)):
        P = [c + B @ np.array([x * tam[0], yy * tam[1], zz * tam[2]]) for yy, zz in ((1.12, .3), (.95, 1.25), (.3, 1.36), (-.30, 1.30), (-.62, 1.20))]
        m.tubo(P, .0095, w, cor * .55, "Couro", seg=8, achata=(1, .35))
        fivela(m, c + B @ np.array([x * tam[0], -.12 * tam[1], 1.36 * tam[2]]), n, np.array([0, 1., 0]), w, .024, .026, .0036)
    for x in (-.55, .55):                               # passadores que sobem ao cinto
        P = [c + B @ np.array([x * tam[0], .85 * tam[1], -.9 * tam[2]]), c + B @ np.array([x * tam[0], tam[1] + .012, -.6 * tam[2]]), c + B @ np.array([x * tam[0], max(.985 - y, tam[1] + .020), -.95 * tam[2]])]
        m.tubo(P, .010, w, cor * .6, "Couro", seg=8, achata=(1, .35))


class Aberta(Moldes):
    """guarda a casca de uma folha só, para achar a beira do corte antes de dar espessura"""
    def casca(self, *a, **k):
        k["vira"] = False
        return super().casca(*a, **k)


def orla(m, p, onde, cor, mat, r=.0065, esp=.006):
    """debrum em cada beira aberta de p cujo centro passa em onde(c); depois dá espessura à peça"""
    e = np.vstack([p.T[:, [0, 1]], p.T[:, [1, 2]], p.T[:, [2, 0]]])
    _, inv, cnt = np.unique(np.sort(e, 1), axis=0, return_inverse=True, return_counts=True)
    prox = {}
    for a, c in e[cnt[inv.reshape(-1)] == 1]:
        prox.setdefault(int(a), []).append(int(c))
    while prox:
        i = next(iter(prox))
        fila = [i]
        while i in prox:
            j = prox[i].pop()
            if not prox[i]:
                del prox[i]
            fila.append(j)
            i = j
        P, W = p.V[fila], p.W[fila]
        if len(fila) < 20 or not onde(P.mean(0)):
            continue
        d = np.append(0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1)))
        k = np.linspace(0, d[-1], 49)
        liso = lambda X: gaussian_filter1d(np.stack([np.interp(k, d, X[:, q]) for q in range(X.shape[1])], 1)[:-1], 1.0, axis=0, mode="wrap")
        L, M = liso(P), liso(W)
        L, M = np.vstack([L, L[:1]]), np.vstack([M, M[:1]])
        t = m.tubo(L, r, m.b.osso(1, chest=1), cor, mat, seg=7, tampa=False)
        t.W = np.repeat(M, 7, 0)
    p.V, p.T, p.W, p.C = engrossa(p.V, p.T, p.W, p.C, esp, 2)


def punho(m, cor, mat, t0=.80, t1=.95, folga=.017):
    """punho franzido por cima da boca da manga"""
    for s in "lr":
        f = m.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        q = np.linspace(0, 1, 7)[:, None]
        a = (np.arange(28) * TAU / 28)[None, :]
        G = f(t0 + (t1 - t0) * q, a, folga + .004 * np.sin(q * math.pi))
        w = m.b.osso(1, **{"lowerarm_" + s: 1})
        m.grade(G, np.broadcast_to(w[0], (7, 28, len(m.b.bones))), np.asarray(cor) * np.where((q < .2) | (q > .85), .70, .92)[..., None] * np.ones((1, 28, 1)), mat, esp=.010)


CAVA = lambda c: abs(c[0]) > .12


def camisa_linho(m, cor, mat, folga=.012, decote=.030, **k):
    """camisa folgada no braço e franzida no punho"""
    m.camisa(cor, mat, folga=folga, manga=1.90, bufa=.024, gola=1.476, decote=decote + .014, justa=.55, dobras=1.15, **k)
    punho(m, cor, mat)


def suspensorio(b):
    """camisa de amarrar, suspensórios, cinto e bolsas"""
    m = Moldes(b)
    camisa_linho(m, TINTA, "PanoTinto", folga=.015)
    colarinho(m, TINTA * .94, "PanoTinto")
    cadarco_peito(m, (1.405, 1.372, 1.339, 1.306), lambda y: .10 + .55 * max(0, y - 1.33), .020)
    for st in (SUSP, espelha(SUSP)):
        correia(m, st, .036, MARROM, .034, .235)
    m.cinto(MARROM, "#a7a49c", folga=.050, alt=.032, tam=.80)
    cinto_torto(m, CASTANHO, fase=-1.0)
    alforje(m, -1.25, MARROM, tiras=2, tam=(.070, .064, .032), y=.915)
    alforje(m, 1.15, MARROM * .92, tam=(.050, .056, .028), y=.925)
    return m


def colete_couro(b):
    """camisa clara, colete de couro com aba e correias cruzadas"""
    m = Moldes(b)
    camisa_linho(m, CREME, "Pano", folga=.010)
    colarinho(m, CREME * .96, "Pano")
    meia = lambda y: .012 + .13 * np.clip((y - 1.26) / .2, 0, 1)
    v = m.mais(Aberta(b).camisa(TINTA, "CouroTinto", folga=.028, colete=True, gola=1.462, dobras=.45))
    corta_frente(m, v, meia)
    orla(m, v, CAVA, TINTA * .62, "CouroTinto")
    beirada(m, meia, 1.415, 1.0, TINTA * .62, .029, "CouroTinto", .0065)
    cadarco_peito(m, (1.235, 1.200, 1.165, 1.130, 1.095, 1.060), lambda y: .125, .034, cor=CREME * .6)
    m.saia(TINTA * .92, 1.03, .835, .13, TAU - .13, folga=.032, roda=.075, pregas=5, fundo=.006, mat="CouroTinto", ponta=-.020, solta=.8)
    m.vies(TINTA * .60, .0060, "CouroTinto")
    X = CRUZ
    correia(m, X, .040, MARROM, .042, .33)
    correia(m, espelha(X), .040, MARROM * .92, .049, .12)
    m.cinto(MARROM, "#a7a49c", folga=.056, alt=.034, tam=.74)
    cinto_torto(m, CASTANHO, fase=1.0, folga=.070)
    alforje(m, -1.20, MARROM, tiras=1, tam=(.056, .062, .032), folga=.076)
    alforje(m, 1.35, MARROM * .9, tiras=2, tam=(.066, .072, .034), folga=.076, y=.895)
    return m


def pesponto(m, v, angulos, cor, y0=1.40, y1=1.0):
    """costuras de cima a baixo, assentadas na própria peça v"""
    N = normals(v.V, v.T)
    tronco = np.flatnonzero(np.abs(v.V[:, 0]) < .21)
    tree = cKDTree(v.V[tronco])
    for a in angulos:
        topo = 1.27 if .9 < a < 2.2 else y0               # debaixo do braço a costura para na cava
        for sg in (-1, 1):
            y = np.linspace(topo, y1, 30)
            P = m.no_tronco(y, np.full(30, a * sg), .030)
            _, i = tree.query(P, 8)
            Q, n, W = v.V[tronco][i].mean(1), N[tronco][i].mean(1), v.W[tronco][i].mean(1)
            Q = gaussian_filter1d(P + n * ((Q - P) * n).sum(1, keepdims=True), 1.0, axis=0, mode="nearest") + n * .0010
            t = m.tubo(Q, .0021, m.b.osso(1, chest=1), cor, "PanoTinto", seg=6, tampa=False)
            t.W = np.repeat(W, 6, 0)


def capuz_caido(m, cor, mat, folga=.0):
    """capuz arriado: rolo em volta do pescoço que pende nas costas"""
    b = m.b
    q = np.linspace(0, 1, 16)[:, None]
    n = 56
    ab = .34
    a = np.linspace(ab, TAU - ab, n)[None, :]
    tras = (.5 - .5 * np.cos(a)) ** 1.5
    from scipy.interpolate import PchipInterpolator
    k = [0, .22, .45, .72, 1]
    r = PchipInterpolator(k, [.120, .133, .168, .198, .190])(q)
    y = PchipInterpolator(k, [1.462, 1.505, 1.512, 1.462, 1.400])(q)
    dob = ridge(q * 2.6 + .22 * np.cos(a * 2) + .1) - .5
    r = r + .010 * dob * sm(q * 4) + folga
    y = y * np.ones_like(a) - .050 * (1 - tras) - .070 * tras * sm((q - .35) / .5) + .022 * tras * bell(q, .35, .2)
    z = np.cos(a) * r * .92 - .062 - .055 * tras * sm((q - .15) / .5) + .028 * (1 - tras) * sm((q - .2) / .5)
    G = np.stack([np.sin(a) * r * np.ones_like(q), y, z], -1)
    alto = G[:6].copy()
    for _ in range(3):                                  # longe do ombro e sem bico: empurra e alisa
        G[4:] = m.afasta(G[4:], .054)
        G = gaussian_filter1d(gaussian_filter1d(G, 1.0, axis=0, mode="nearest"), 2.2, axis=1, mode="nearest")
        G[:4] = alto[:4]
    # bico do capuz no meio das costas
    bico = np.exp(-((a - math.pi) / .42) ** 2) * sm((q - .55) / .45)
    G[..., 1] -= .090 * bico
    G[..., 2] -= .012 * bico
    W = b.pesos(G.reshape(-1, 3), (TORSO, NECK), 24) * .4 + b.osso(16 * n, chest=1) * .6
    m.grade(G, W, np.asarray(cor) * np.clip(1 + dob * .55, .62, 1.08)[..., None], mat, False, esp=.010)
    m.vies(np.asarray(cor) * .72, .0070, mat, topo=True)


def tunica_capuz(b):
    """túnica verde da estrada: capuz arriado, manga larga até o cotovelo, bandoleira"""
    m = Moldes(b)
    camisa_linho(m, CREME, "Pano", folga=.008, fica=lambda P, V: np.where(np.abs(P[:, 0]) > .2, 1.0, np.minimum(.12 - np.abs(V[:, 0]), P[:, 2] + .06)))
    colarinho(m, CREME * .96, "Pano", alto=1.512)
    meia = lambda y: .016 + .16 * np.clip((y - 1.24) / .2, 0, 1)
    m.camisa(TINTA, "PanoTinto", folga=.024, manga=.98, bufa=.016, gola=1.450)
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.42, 1.0, CREME * .70, .028)
    cadarco_peito(m, (1.330, 1.295, 1.260, 1.225), lambda y: .14 + .5 * max(0, y - 1.25), .030, cor=MARROM * .8)
    for s, sg in (("l", 1), ("r", -1)):                 # boca da manga
        f = m.membro("upperarm." + s, "lowerarm." + s, (ARM, FORE), 0, 1, 0)
        q = np.linspace(0, 1, 9)[:, None]
        a = (np.arange(32) * TAU / 32)[None, :]
        d = ridge(a * 6 / TAU) - .5
        G = f(.70 + .42 * q, a, .030 + .020 * q + .010 * d * q)
        W = b.pesos(G.reshape(-1, 3), (ARM, FORE), 24)
        C = np.where((q > .80)[..., None], TINTA * .55, TINTA * np.clip(1 + d * .4 * q, .7, 1.05)[..., None])
        m.grade(G, W, C, "PanoTinto", esp=.008)
        m.vies(CREME * .70, .0055)
    m.saia(TINTA * .95, 1.03, .62, .16, TAU - .16, folga=.030, roda=.115, pregas=9, fundo=.016, mat="PanoTinto", abre=.10)
    m.vies(CREME * .70, .0060)
    capuz_caido(m, TINTA, "PanoTinto")
    X = CRUZ
    correia(m, X, .044, MARROM, .042, .32)
    m.cinto(MARROM, "#a7a49c", folga=.054, alt=.034, tam=.74)
    cinto_torto(m, CASTANHO, fase=-.9, folga=.066)
    p = m.saia(col("#7b3f2b"), 1.0, .52, .62, .98, folga=.074, roda=.070, pregas=14, fundo=.012, ponta=-.05, cols=13)
    m.saia(col("#6b3526"), 1.0, .62, .84, 1.16, folga=.082, roda=.075, pregas=14, fundo=.012, ponta=.05, cols=13)
    alforje(m, -1.35, MARROM, tiras=2, tam=(.066, .070, .034), folga=.074, y=.90)
    return m


def casaco_longo(b):
    """casaco comprido aberto, capuz arriado, camisa escura e correias em X"""
    m = Moldes(b)
    escura = col("#4a423e")
    m.camisa(escura, "Pano", folga=.010, manga=1.92, bufa=.010, gola=1.462, justa=.6, dobras=.8)
    colarinho(m, escura * 1.1, "Pano", alto=1.530, a0=.20)
    botoes(m, (1.36, 1.30, 1.24, 1.18), FERRO, .014)
    meia = lambda y: .072 + .10 * np.clip((y - 1.32) / .12, 0, 1)
    m.camisa(TINTA, "PanoTinto", folga=.026, manga=1.25, bufa=.012, gola=1.452, dobras=.9)
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.42, 1.0, TINTA * .70, .030, "PanoTinto")
    m.manga_solta(TINTA * .86, "PanoTinto", .0, .62, .026, .072, cai=.040, pregas=7, viés=MARROM * .9)
    barra = lambda y, a: np.where((y < .42)[..., None], TINTA * .58, TINTA)
    m.saia(barra, 1.03, .34, .40, TAU - .40, folga=.032, roda=.165, pregas=11, fundo=.028, mat="PanoTinto", abre=.18, ponta=.05, linhas=26, cols=84, esp=.008)
    m.vies(TINTA * .50, .0075, "PanoTinto")
    capuz_caido(m, TINTA * .97, "PanoTinto", .006)
    X = CRUZ
    correia(m, X, .034, MARROM, .044, .20)
    correia(m, espelha(X), .034, MARROM, .050, .20)
    m.bola(m.no_tronco(1.262, 0, .060), (.017, .017, .008), b.pesos(m.no_tronco(np.array([1.262]), np.array([0.]), .06), (TORSO,), 14), FERRO, "Metal", 14, 7)
    m.cinto(MARROM, "#a7a49c", folga=.058, alt=.030, tam=.80)
    cinto_torto(m, CASTANHO, fase=1.0, folga=.072)
    alforje(m, -1.25, MARROM, tiras=1, tam=(.072, .084, .036), folga=.080, y=.885)
    return m


def gibao_acolchoado(b):
    """gibão de gomos costurados, cadarço na frente, camisa de linho por baixo"""
    m = Moldes(b)
    camisa_linho(m, CREME, "Pano", folga=.008, fica=lambda P, V: np.where(np.abs(P[:, 0]) > .17, 1.0, np.minimum(.12 - np.abs(V[:, 0]), P[:, 2] + .06)))
    meia = lambda y: .010 + .05 * np.clip((y - 1.34) / .1, 0, 1)

    v = m.mais(Aberta(b).camisa(TINTA, "PanoTinto", folga=.028, manga=.50, bufa=.030, gola=1.476, dobras=.35))
    corta_frente(m, v, meia)
    pesponto(m, v, (.30, .58, .88, 1.20, 1.60, 2.00, 2.35, 2.70, 3.02), TINTA * .62)
    orla(m, v, CAVA, MARROM, "Couro", .0075)
    beirada(m, meia, 1.425, 1.0, MARROM, .032, "Couro", .0075)
    colarinho(m, TINTA * .92, "PanoTinto", alto=1.516, a0=.30, forro=TINTA * .6)
    cadarco_peito(m, (1.375, 1.330, 1.285, 1.240, 1.195, 1.150, 1.105, 1.060), lambda y: .15, .040, cor=CREME * .7)
    m.saia(TINTA * .95, 1.03, .80, .10, TAU - .10, folga=.034, roda=.070, pregas=1, fundo=.0, mat="PanoTinto", matelasse=18, solta=.8)
    m.vies(MARROM, .0070, "Couro")
    m.cinto(MARROM, "#a7a49c", folga=.056, alt=.034, tam=.78)
    alforje(m, -1.15, MARROM, tiras=1, tam=(.052, .056, .028), folga=.074, y=.92)
    return m


# ---------------------------------------------------------------- partes de baixo
def base_calca(m, ate=.10):
    m.calca(TINTA, "CalcaTinta", folga=.012, larga=.015, ate=ate, dobras=1.1, canela=.2)
    m.cinto(CASTANHO, "#a7a49c", folga=.024, alt=.020, tam=1.1)


def viagem(b):
    """calça de viagem, folgada na coxa e franzida no joelho"""
    m = Moldes(b)
    base_calca(m)
    return m


def cintas(b):
    """calça com cintas na coxa e joelheira de couro"""
    m = Moldes(b)
    base_calca(m)
    tira_perna(m, "upperleg", .52, .070, .030, MARROM, .030, .4)
    tira_perna(m, "upperleg", .66, .070, .031, MARROM * .9, .030, .4)
    for s, sg in (("l", 1), ("r", -1)):                 # joelheira: escudo de couro com duas tiras atrás
        f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT, THIGH), 0, 1, 0)
        w = b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5})
        for t0 in (-.05, .10):
            q = np.linspace(-1, 1, 5)[:, None]
            a = (np.arange(30) * TAU / 30)[None, :]
            m.grade(f(t0 + q * .030, a, .026), np.broadcast_to(w[0], (5, 30, len(b.bones))), CASTANHO, "Couro", esp=.005)
        v = np.linspace(-1, 1, 15)[:, None]
        u = np.linspace(-1, 1, 17)[None, :]
        largo = np.sqrt(np.clip(1 - np.abs(v) ** 2.6, 0, 1)) * .72 + .16
        cume = np.exp(-(u / .16) ** 2)
        G = f(.025 + v * .125, u * largo, .034 + .018 * (1 - u ** 2) * (1 - v ** 2) + .005 * cume)
        C = MARROM * np.where((np.abs(u) > .82) | (np.abs(v) > .82), .62, 1.0 + .10 * cume)[..., None]
        if sg < 0:
            G, C = G, C
        m.grade(G, np.broadcast_to(w[0], (15, 17, len(b.bones))), C, "Couro", False, esp=.007)
        m.vies(CASTANHO, .0050, "Couro", topo=True)
    return m


def curta(b):
    """calção até o joelho, com barra virada"""
    m = Moldes(b)
    m.calca(TINTA, "CalcaTinta", folga=.012, larga=.026, ate=.545, dobras=1.0)
    m.cinto(CASTANHO, "#a7a49c", folga=.024, alt=.020, tam=1.1)
    for s in "lr":
        f = m.membro("upperleg." + s, "lowerleg." + s, (THIGH, CALF), 0, 1, 0)
        q = np.linspace(0, 1, 7)[:, None]
        a = (np.arange(36) * TAU / 36)[None, :]
        G = f(.76 + .13 * q, a, .034 + .007 * np.sin(q * math.pi) + .002 * np.sin(a * 7))
        m.grade(G, b.pesos(G.reshape(-1, 3), (THIGH, CALF), 16), TINTA * (.70 + .10 * np.sin(q * math.pi))[..., None] * np.ones((1, 36, 1)), "CalcaTinta", esp=.012)
    return m


def tiras(b):
    """braçadeiras de couro com três fivelas"""
    m = Moldes(b)
    m.bracadeira(.36, .93, CASTANHO, "Couro", folga=.022, abre0=.008, abre1=.003, nervura=0, rigido=True)
    for s, sg in (("l", 1), ("r", -1)):
        f = m.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        w = b.osso(1, **{"lowerarm_" + s: 1})
        for t0 in (.45, .64, .83):
            q = np.linspace(-1, 1, 5)[:, None]
            a = (np.arange(24) * TAU / 24)[None, :]
            m.grade(f(t0 + q * .045, a, .033 - .004 * t0 + .003 * (1 - q ** 2)), np.broadcast_to(w[0], (5, 24, len(b.bones))), MARROM * (1 - .2 * np.abs(q))[..., None] * np.ones((1, 24, 1)), "Couro", esp=.005)
            fora = .75 * sg
            at = lambda x: f(np.array([t0]), np.array([x]), np.array([.039]))[0]
            c = at(fora)
            fivela(m, c, c - f(np.array([t0]), np.array([fora]), np.array([0.]))[0], at(fora + .1) - at(fora - .1), w, .026, .030, .0036)
    return m


PECAS = dict(top__suspensorio=suspensorio, top__colete_couro=colete_couro, top__tunica_capuz=tunica_capuz, top__casaco_longo=casaco_longo,
             top__gibao_acolchoado=gibao_acolchoado, bottom__viagem=viagem, bottom__cintas=cintas, bottom__curta=curta, gloves__tiras=tiras, feet__cadarco=bota_cadarco, feet__fivela=bota_fivela, feet__sapato=sapato)

if __name__ == "__main__":
    corpo = Corpo()
    for nome in sys.argv[1:] or PECAS:
        PECAS[nome](corpo).grava(os.path.join(DESTINO, nome + ".glb"), nome)
