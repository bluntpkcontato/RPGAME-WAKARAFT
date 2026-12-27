"""Armaduras do herói, costuradas e forjadas em volta do corpo a partir das folhas de referência
(tools/pintar_armaduras/ref1.webp, ref2.webp, ref_costas.webp). Peças: top, bottom, gloves, feet.
Os elmos continuam sendo os pintados (elmos.py). Placa é presa inteira a um osso; pano e couro
seguem a pele; tabardo e trapo balançam nos ossos "pano_*".

    python tools/alfaiate/armaduras.py [ferro cavaleiro dragao dragao_espiritual carmesim real sombrio
                                         musgo violeta pelagem safira noturno andarilho]"""
from sets import *

# nome do set no jogo -> nome dos arquivos (herança dos GLB antigos, ver hero_appearance.gd)
ARQUIVO = {"sombrio": "safira", "carmesim": "sombrio", "safira": "real", "real": "carmesim"}
BREU = col("#2b2627")
# As cores de cada set saem da pintura do elmo dele (25/12/2026): placa, pano e friso repetem os tons
# de tex/nove_elmos.jpg e tex/placas_*.jpg. Mudou o elmo, remedir aqui.


class Moldes(Moldes):
    """placa pintada: clara em cima e na quina, funda embaixo e na beirada"""
    def grade(self, G, W, C, mat, fecha=True, **k):
        if mat in ("Metal", "Couro") and np.ndim(C) != 2:
            r_, c_ = G.shape[:2]
            q = np.linspace(0, 1, r_)[:, None]
            f = (1.16 - .34 * q ** 1.4) if mat == "Metal" else (1.08 - .20 * q)
            f = f * np.ones((1, c_))
            if not fecha:
                u = np.abs(np.linspace(-1, 1, c_))[None, :]
                f = f * (1.04 - .20 * u ** 3)
            C = np.broadcast_to(np.asarray(C, float), (r_, c_, 3)) * f[..., None]
        return super().grade(G, W, C, mat, fecha, **k)


# ------------------------------------------------------------------ ferragens
def lamina(m, G, W, cor, friso, mat="Metal", centro=None, esp=.009, r=.0062, topo=True):
    """placa aberta com friso na borda; W: um osso só"""
    p = m.grade(G, np.broadcast_to(W[0], G.shape[:2] + (len(m.b.bones),)), cor, mat, False, esp=esp, vinco=44)
    if centro is not None:
        m._confere(p, np.asarray(centro))
    if friso is not None:
        rim = np.concatenate([G[:, 0], G[-1, 1:-1], G[::-1, -1]] + ([G[0, ::-1][1:]] if topo else []))
        m.tubo(rim, r, W, friso, "Metal", seg=6)
    return p


def flange(m, cor, friso, lados="lr", alto=.075, ponta=.0):
    """aba de pé entre a ombreira e o pescoço, que apara o golpe"""
    for s, sg in (("l", 1), ("r", -1)):
        if s not in lados:
            continue
        th = np.linspace(-1, 1, 15)[None, :]
        q = np.linspace(0, 1, 6)[:, None]
        z = -.050 + .118 * th
        x = .150 + .020 * th ** 2 + .020 * q
        y = 1.425 + .030 * (1 - th ** 2) + (alto * (1 - .55 * th ** 2) + ponta * bell(th, .45, .22)) * q
        G = np.stack([sg * x * np.ones_like(q), y, z * np.ones_like(q)], -1)
        W = m.b.osso(1, **{"shoulder_" + s: .55, "chest": .25, "upperarm_" + s: .20})
        lamina(m, G, W, cor, friso, centro=[0, 1.45, -.05])


def manopla(m, metal, friso, couro, asa=.20, barbatana=0, dorso=False):
    """braçadeira de couro com a placa por fora, que sobe em ponta no cotovelo"""
    m.bracadeira(.16, .95, couro, "Couro", folga=.029, abre0=.008, abre1=.0, nervura=0)
    for q in (.36, .70):
        m.bracadeira(q - .024, q + .024, couro * .62, "Couro", folga=.036, abre0=0, nervura=0, linhas=4)
    for s, sg in (("l", 1), ("r", -1)):
        f = m.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        w = m.b.osso(1, **{"lowerarm_" + s: 1})
        out = sg * math.pi / 2
        for t0, t1, meia, fol in ((.10, .74, 1.10, .045), (.66, 1.00, 1.00, .040)):
            u = np.linspace(-1, 1, 15)[None, :]
            q = np.linspace(0, 1, 9)[:, None]
            a = out + u * meia * (1 - .12 * q)
            ini = t0 - (asa if t0 < .5 else .06) * np.clip(1 - np.abs(u) / .8, 0, 1) ** 1.2
            t = ini + (t1 - ini) * q
            e = fol + .012 * (1 - np.abs(u)) + .016 * (1 - q) ** 2 + .008 * q ** 3
            G = f(t, a, e)
            lamina(m, G, w, metal * (1 - .10 * (t0 > .5)), friso, centro=G.mean((0, 1)) - (np.array([sg, 0, 0]) * .1), topo=True)
        for k in range(barbatana):                      # serrilha do dragão
            t = .02 + .20 * k
            p = f(np.array([t + .10]), np.array([out - .2]), np.array([.040]))[0]
            espinho(m, p, [sg * .050, .075, -.030], .024, w, metal * .92)
            espinho(m, p + [sg * .012, .010, 0], [sg * .052, .078, -.032], .010, w, friso)
    if dorso:
        dorso_da_mao(m, metal, friso)


def dorso_da_mao(m, metal, friso):
    """placa nas costas da mão e nós dos dedos; o resto da luva é a mão tingida (hand_color)"""
    for s, sg in (("l", 1), ("r", -1)):
        o = m.b.at["hand." + s]
        S = m.b.S[(m.b.Sreg == HAND) & (m.b.S[:, 0] * sg > 0)] - o
        ax = S.mean(0) / np.linalg.norm(S.mean(0))
        nz = np.array([0, 0, 1.0]) - ax * ax[2]
        nz /= np.linalg.norm(nz)
        up = np.cross(ax, nz)
        up = up * np.sign(up[0] * sg)
        L, Z, H = S @ ax, S @ nz, S @ up
        w = m.b.osso(1, **{"hand_" + s: 1})
        for i, (a0, a1, meia) in enumerate(((.000, .050, .86), (.040, .088, .92))):
            u, q = np.linspace(-1, 1, 11)[None, :], np.linspace(0, 1, 6)[:, None]
            l = (a0 + (a1 - a0) * q) * np.ones_like(u)
            lim = np.array([[np.percentile(Z[np.abs(L - k) < .016], c) for c in (6, 94)] for k in l[:, 0]])
            z = lim.mean(1, keepdims=True) + u * meia * gaussian_filter1d((lim[:, 1:] - lim[:, :1]) / 2, 1, axis=0, mode="nearest")
            kd = cKDTree(np.stack([L, Z], 1))
            h = np.array([H[kd.query_ball_point(c, .014) or [int(kd.query(c)[1])]].max() for c in np.stack([l.ravel(), z.ravel()], 1)]).reshape(l.shape)
            h = gaussian_filter1d(gaussian_filter1d(h, 1.2, 0, mode="nearest"), 1.6, 1, mode="nearest") + .010 + .006 * i - .010 * u ** 4
            G = o + l[..., None] * ax + z[..., None] * nz + h[..., None] * up
            lamina(m, G, w, metal * (1 - .06 * i), friso, centro=G.mean((0, 1)) - up * .1, r=.0045, esp=.006)


def caneleira(m, cor, friso, topo=.10, base=.94, bico=.10, folga=.030):
    for s, sg in (("l", 1), ("r", -1)):
        f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        w = m.b.osso(1, **{"lowerleg_" + s: 1})
        u = np.linspace(-1, 1, 17)[None, :]
        q = np.linspace(0, 1, 11)[:, None]
        ini = topo - bico * np.clip(1 - np.abs(u) / .7, 0, 1) + .10 * np.abs(u) ** 3
        t = ini + (base - ini) * q
        e = folga + .020 * np.clip(1 - np.abs(u) * 2.4, 0, 1) + .012 * (1 - q) ** 2 + .012 * q ** 4 + .007 * np.sin(q * math.pi)
        G = f(np.minimum(t, .92), u * 1.35, e)
        lamina(m, G, w, cor, friso, centro=G.mean((0, 1)) - [0, 0, .08])


def escarpe(m, cor, friso, garras=False):
    """lâminas por cima do pé"""
    for s, sg in (("l", 1), ("r", -1)):
        S = m.b.S[(m.b.Sreg == FOOT) & (m.b.S[:, 0] * sg > 0)]
        for i, (z0, z1) in enumerate(((-.075, .024), (-.030, .062))):
            q = np.linspace(0, 1, 5)[:, None]
            g = np.linspace(-1, 1, 13)[None, :]
            z = z0 + (z1 - z0) * q
            rows = []
            for zz in z[:, 0]:
                c = S[np.abs(S[:, 2] - zz) < .018]
                rows.append((min((c[:, 0].max() - c[:, 0].min()) / 2, .078) + .020, (c[:, 0].max() + c[:, 0].min()) / 2, max(c[:, 1].max(), .07) + .030))
            hw, cx, top = (gaussian_filter1d(np.array(k), 1.2, mode="nearest")[:, None] for k in zip(*rows))
            th = g * 1.30
            G = np.stack([cx + hw * np.sin(th), .020 + (top - .020) * np.cos(th) ** .7, z + .022 * (1 - np.abs(g)) * q], -1)
            w = m.b.osso(1, **{"foot_" + s: 1})
            lamina(m, G, w, cor * (1 - .08 * i), friso, centro=[G[..., 0].mean(), 0, G[..., 2].mean()], topo=False, r=.0055)
        if garras:
            w = m.b.osso(1, **{"toes_" + s: 1})
            cx = S[S[:, 2] > .06][:, 0].mean()
            for k in (-1, 0, 1):
                espinho(m, [cx + k * .048, .050, .110 - .014 * abs(k)], [k * .012, -.004, .078], .024, w, friso, (0, -.034, 0))


# ------------------------------------------------------------------ couro e pano
def cachecol(m, cor, ponta=.10, larg=.040, rolos=2, desce=0.0):
    """gola de pano enrolada no pescoço, com o bico caindo no peito"""
    m.manto(cor, 1.478, 1.385, folga=.026, pregas=7, fundo=.016, ponta=ponta, abre=.018, pele=.050)
    cor = np.asarray(cor)
    b = m.b
    for i in range(rolos + 1):
        t = np.linspace(0, TAU, 41)
        rx, rz = .118 - .006 * i, .112 - .006 * i
        P = np.stack([np.sin(t) * rx, 1.470 + .034 * i - (.030 + desce) * np.cos(t) + .010 * np.sin(t * 2 + i * 2), np.cos(t) * rz - .050], 1)
        m.tubo(P, larg * (.62 - .08 * i) * (1 + .12 * np.sin(t * 3 + i)), b.osso(1, neck=.45, chest=.55), lambda V, c=cor, i=i: np.repeat((c * (.92 - .08 * i))[None], len(V), 0), "Pano", seg=10, tampa=False)


def cruz(m, couro, metal, folga=.040, dupla=True, larg=.040):
    for sg in ((1, -1) if dupla else (1,)):
        fo = folga + (.007 if sg < 0 else 0)
        m.faixa([(1.05, -1.15 * sg), (1.17, -.45 * sg), (1.30, .25 * sg), (1.41, .78 * sg), (1.445, 1.35 * sg), (1.38, 2.2 * sg), (1.20, 2.85 * sg), (1.05, 3.9 * sg)], larg, couro, folga=fo)
    c = m.no_tronco(1.255, 0.0, folga + .018)
    w = m.b.osso(1, chest=1)
    th = np.linspace(0, TAU, 21)
    m.tubo(c + np.stack([np.cos(th) * .026, np.sin(th) * .026, 0 * th], 1), .0062, w, metal, "Metal", seg=7, tampa=False)
    for y, a in ((1.375, .56), (1.375, -.56)):
        p = m.no_tronco(y, a, folga + .016)
        d = np.array([math.cos(a), 0, -math.sin(a)])
        m.tubo(p + d * np.cos(th)[:, None] * .020 + np.array([0, 1, 0]) * np.sin(th)[:, None] * .020, .0055, w, metal, "Metal", seg=6, tampa=False)


def cintura(m, couro, metal, caveira=False, argolas=True):
    """cinto largo com fivelão, segundo cinto frouxo e argolas"""
    m.cinto(couro, None, y=1.010, alt=.046, folga=.048)
    for y in (1.050, .970):
        m.cinto(couro * .60, None, y=y, alt=.007, folga=.054)
    w = m.b.osso(1, hips=1)
    c = m.no_tronco(1.008, 0, .062)
    if caveira:
        osso = metal * 1.1
        m.bola(c + [0, .010, 0], (.048, .044, .026), w, osso, "Metal", 16, 10)
        m.caixa(c + [0, -.036, .004], (.026, .020, .018), w, osso, "Metal", None, .4)
        for sg in (-1, 1):
            m.bola(c + [sg * .019, .006, .022], (.013, .014, .008), w, BREU * .4, "Couro", 10, 6)
        for k in (-1, 0, 1):
            m.tubo([c + [k * .013, -.030, .022], c + [k * .013, -.052, .018]], .0035, w, BREU * .4, "Couro", seg=5)
    else:
        t = np.array([0, 1, 2, 3, 4, 5, 0]) * TAU / 6
        P = c + np.stack([np.cos(t) * .066, np.sin(t) * .062, 0 * t], 1)
        for i in range(6):
            m.tubo([P[i], P[i + 1]], .0095, w, metal, "Metal", seg=8)
        m.bola(c, (.036, .036, .016), w, metal * .72, "Metal", 6, 6)
        m.tubo([c + [-.056, 0, .012], c + [.056, 0, .012]], .0055, w, metal, "Metal", seg=6)
    for a in (-1.5, -.95, .95, 1.5):
        m.bola(m.no_tronco(1.010, a, .058), .0095, w, metal, "Metal", 8, 6)
    if argolas:
        th = np.linspace(0, TAU, 17)
        for a in (-.62, .62):
            p = m.no_tronco(.948, a, .070)
            d = np.array([math.cos(a), 0, -math.sin(a)])
            m.tubo(p + d * np.cos(th)[:, None] * .021 + np.array([0, 1, 0]) * np.sin(th)[:, None] * .021, .0055, w, metal, "Metal", seg=6, tampa=False)


def corrente(m, a0, a1, metal, cai=.10):
    w = m.b.osso(1, hips=1)
    for k in range(13):
        t = k / 12
        a = a0 + (a1 - a0) * t
        p = m.no_tronco(.94 - cai * math.sin(t * math.pi), a, .098)
        d = np.array([math.cos(a), 0, -math.sin(a)])
        th = np.linspace(0, TAU, 11)
        u, v = (d, np.array([0, 1.0, 0])) if k % 2 else (d, np.array([math.sin(a), 0, math.cos(a)]))
        m.tubo(p + u * np.cos(th)[:, None] * .013 + v * np.sin(th)[:, None] * .009, .0034, w, metal, "Metal", seg=5, tampa=False)


def bordado(m, tracos, cor, r=.0065):
    """desenho em cordão sobre a última saia: mesmos pesos, mesmo balanço"""
    G, W, cl, _ = m.ult
    P = G.reshape(-1, 3)
    kd = cKDTree(P[:, :2])
    Wf = W.reshape(-1, W.shape[-1])
    for tr in tracos:
        tr = np.asarray(tr, float)
        s = np.append(0, np.cumsum(np.linalg.norm(np.diff(tr, axis=0), axis=1)))
        k = np.linspace(0, s[-1], max(int(s[-1] / .012), 3))
        xy = np.stack([np.interp(k, s, tr[:, i]) for i in (0, 1)], 1)
        d, i = kd.query(xy, 6)
        w = 1 / (d + .003) ** 2
        w /= w.sum(1, keepdims=True)
        pts = np.column_stack([xy, (P[i][..., 2] * w).sum(1) + .006])
        t = m.tubo(pts, r, m.b.osso(1, hips=1), cor, "Pano", seg=6)
        q = np.concatenate([np.repeat(np.arange(len(pts)), 6), [0, len(pts) - 1]])
        t.W = (Wf[i] * w[..., None]).sum(1)[q]
        t.cloth = {n: (v.reshape(-1)[i] * w).sum(1)[q] for n, v in cl.items()}


def tabardo(m, cor, friso=None, y1=.44, larg=.34, rasgo=0.0, ponta=.07, tras=True, fase=.2):
    for c in ((math.pi, 0.0) if tras else (0.0,)):      # a frente por último: o bordado usa m.ult
        m.saia(cor, 1.0, y1 + (.05 if c else 0), c - larg, c + larg, folga=.050, roda=.100, pregas=7, fundo=.016, ponta=ponta, rasgo=rasgo, fase=fase + c, cols=25, linhas=18, esp=.008)
        if friso is not None:
            m.vies(friso, .0085)


def trapos(m, cor, friso, y1, centros=(-1.0, 1.0), meia=.42, rasgo=.12, ponta=.08, y0=.83):
    for i, c in enumerate(centros):
        m.saia(cor, y0, y1, c - meia, c + meia, folga=.026 + .030 * (y0 < .9), roda=.095, pregas=8, fundo=.024, ponta=ponta, rasgo=rasgo, fase=.13 + i * .31, cols=21, linhas=16)
        if friso is not None:
            m.vies(friso, .0070)


def abas(m, cor, friso, laminas=4, y1=.66, mat="Couro", meia=.56, bico=.040, abre=.118):
    """lâminas de couro do quadril, uma sobre a outra, dos lados e atrás"""
    m.escarcela(cor, friso, centros=(-1.22, 1.22), meia=meia, y0=.985, y1=y1, laminas=laminas, folga=.054, abre=abre, mat=mat, bico=bico)
    m.escarcela(cor * .94, friso, centros=(-2.35, 2.35), meia=meia * .82, y0=.985, y1=y1 + .04, laminas=laminas - 1, folga=.050, abre=abre, mat=mat, bico=bico)


def braco_couro(m, cor, metal, ts=(.62, .80), lados="lr"):
    for t in ts:
        m.bracadeira(t - .055, t + .055, cor, "Couro", parte="upperarm", folga=.030, abre0=.004, nervura=0, linhas=5)


def pele_tufos(m, pontos, dirs, W, cor, r=.022, comp=.075, seed=2):
    rng = np.random.default_rng(seed)
    for p, d in zip(pontos, dirs):
        d = d / np.linalg.norm(d)
        L = comp * (.75 + .5 * rng.random())
        baixo = np.array([0, -1.0, 0])
        m.tubo([p - d * .010, p + d * L * .28 + baixo * L * .22, p + d * L * .42 + baixo * L * .62, p + d * L * .40 + baixo * L * 1.05], [r * .9, r, r * .66, .002], W, np.asarray(cor) * (.72 + .42 * rng.random()), "Pano", seg=5, achata=(1, .55))


def ombro_de_pele(m, cor, s="r"):
    sg = 1 if s == "l" else -1
    c = m.b.at["upperarm.l"] * [sg, 1, 1] + [sg * .012, -.010, -.010]
    m.bola(c, (.128, .118, .128), m.b.osso(1, **{"upperarm_" + s: .55, "shoulder_" + s: .30, "chest": .15}), np.asarray(cor) * .7, "Pano", 18, 11)
    P, D = [], []
    for i, el in enumerate((1.25, .85, .45, .05, -.35)):
        n = (5, 9, 12, 13, 12)[i]
        for k in range(n):
            a = TAU * (k + .5 * (i % 2)) / n
            d = np.array([math.sin(a) * math.cos(el), math.sin(el), math.cos(a) * math.cos(el)])
            if d[0] * sg < -.62:
                continue
            P.append(c + d * [.122, .112, .122]); D.append(d)
    pele_tufos(m, P, D, m.b.osso(1, **{"upperarm_" + s: .55, "shoulder_" + s: .30, "chest": .15}), cor, .030, .088)


def canela_de_pele(m, cor, t=.16, comp=.080):
    for s, sg in (("l", 1), ("r", -1)):
        f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        w = m.b.osso(1, **{"lowerleg_" + s: 1})
        a = np.arange(26) * TAU / 26
        m.tubo(np.vstack([f(np.full(26, t), a, np.full(26, .026)), f(np.array([t]), a[:1], np.array([.026]))]), .024, w, np.asarray(cor) * .75, "Pano", seg=8, tampa=False)
        for j, (tt, e) in enumerate(((t - .03, .034), (t + .05, .034), (t + .14, .030))):
            k = np.arange(15) * TAU / 15 + j * .2
            P = f(np.full(15, tt), k, np.full(15, e))
            C = f(np.full(15, tt), k, np.zeros(15))
            pele_tufos(m, P, P - C, w, cor, .024, comp, seed=j + 3)


def calca_e_bota(p, f, calca, couro, tiras=None, larga=.026):
    p.calca(calca, ate=.10, larga=larga, dobras=1.15)
    f.bota(couro, alto=.14, dobra=couro * .74, tiras=couro * .55 if tiras is None else tiras, rugas=.6)


# ------------------------------------------------------------------ placas completas: ferro e dragão
def placa_completa(b, aco, esc, friso, couro, forro, dragao=False, chifre=None):
    t, p, g, f = (Moldes(b) for _ in range(4))
    t.camisa(forro, "Malha", folga=.012, manga=1.93, bufa=.004, barra=1.0, dobras=.35)
    t.couraca(aco, friso=friso, folga=.028, quilha=.022, peito=.030)
    for y, dv in (((1.185, .040),) if not dragao else ((1.200, .045), (1.135, .040), (1.080, .035))):   # friso em V
        a = np.linspace(-1.45, 1.45, 33)
        t.tubo(t.no_tronco(y - dv * np.clip(1 - np.abs(a) / 1.0, 0, 1), a, .040 + .012 * np.exp(-(a / .2) ** 2)), .0072, lambda V: b.osso(len(V), chest=.6, spine=.4), friso, "Metal", seg=6)
    t.gorjal(esc, y1=1.425, friso=friso)
    flange(t, aco, friso, alto=.090, ponta=.020)
    t.ombreira(aco, friso, 4, r=.150, largo=1.32, sobe=.012, fora=.012, crista=.012, dentes=.10 if dragao else .04)
    t.copa("lowerarm", aco * .94, .094, frente=(.80, 0, -.60))
    braco_couro(t, couro, friso, (.90,))
    w = b.osso(1, chest=1)
    if dragao:
        for s, sg in (("l", 1), ("r", -1)):
            W = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
            espinho(t, [sg * .275, 1.440, -.010], [sg * .075, .105, 0], .034, W, chifre, (-sg * .015, .03, 0))
            espinho(t, [sg * .225, 1.450, .070], [sg * .030, .070, .040], .024, W, chifre)
            c = t.no_tronco(1.375, .74 * sg, .050)
            t.bola(c, (.030, .032, .015), w, friso, "Metal", 6, 6)
            t.bola(c + [0, 0, .010], (.018, .020, .012), w, aco * 1.1, "Brilho", 6, 6)
            asa = [t.no_tronco(y, a * sg, .056) for y, a in ((1.285, .0), (1.315, .20), (1.350, .52), (1.310, .42), (1.300, .30), (1.265, .22), (1.235, .0))]
            t.tubo(asa, .0095, w, friso, "Metal", seg=7)
        for i, y in enumerate(np.linspace(1.40, 1.12, 6)):   # espinha nas costas
            q = t.no_tronco(y, math.pi, .036)
            espinho(t, q + [0, .02, .01], [0, .030, -.052], .026, b.osso(1, chest=.7, spine=.3), aco * .9)
    else:
        for sg in (-1, 1):
            t.faixa([(1.36, .42 * sg), (1.42, .62 * sg), (1.445, .95 * sg)], .036, couro, folga=.052, passos=14)
        c = t.no_tronco(1.330, 0, .064)
        t.caixa(c, (.017, .030, .008), w, couro, "Couro", None, .3)
        t.caixa(c + [0, .010, .007], (.013, .011, .006), w, friso, "Metal", None, .3)

    p.calca(BREU * 1.05, ate=.10, larga=.004, dobras=.5)
    p.escarcela(aco, friso, centros=(math.pi,), meia=.46, y0=.985, y1=.76, laminas=2, folga=.046, abre=.070, bico=.045)
    p.escarcela(aco, friso, centros=(-1.02, 1.02), meia=.56, y0=.985, y1=.70, laminas=3 if dragao else 2, folga=.044, abre=.110, bico=.030)
    p.escarcela(aco * 1.03, friso, centros=(0.0,), meia=.34, y0=.985, y1=.76, laminas=2, folga=.054, abre=.066, bico=.055)
    p.cinto(couro, None if dragao else "#b9bcc2", folga=.058, alt=.036, tam=1.15)
    if dragao:
        cinto_fivela(p, friso)
        for sg in (-1, 1):
            espinho(p, p.no_tronco(.90, 1.45 * sg, .110), [sg * .060, .020, .010], .022, b.osso(1, **{"hips": .62, "upperleg_" + ("l" if sg > 0 else "r"): .38}), chifre)
    for s, sg in (("l", 1), ("r", -1)):                 # coxote: placa na frente, tiras atrás
        fm = p.membro("upperleg." + s, "lowerleg." + s, (THIGH, CALF), 0, 1, 0)
        W = b.osso(1, **{"upperleg_" + s: 1})
        u, q = np.linspace(-1, 1, 17)[None, :], np.linspace(0, 1, 9)[:, None]
        tt = .24 - .05 * np.clip(1 - np.abs(u), 0, 1) + (.62 + .02 * np.abs(u)) * q
        G = fm(tt, sg * .25 + u * 1.45, .026 + .016 * np.clip(1 - np.abs(u) * 2, 0, 1) + .008 * np.sin(q * math.pi))
        lamina(p, G, W, aco * .97, friso, centro=G.mean((0, 1)) - [0, 0, .08])
        for k in (.38, .56, .74):
            a = np.linspace(1.3, TAU - 1.3, 21)
            p.tubo(fm(np.full(21, k), a + sg * .25, np.full(21, .020)), .020, W, couro, "Couro", seg=8, achata=(1, .35))
    joelheira(p, aco, friso, .096, .030, folga=.012)

    manopla(g, aco, friso, couro, .22, 3 if dragao else 0, True)

    f.bota(esc, alto=.12, folga=.014, mat="Metal", rugas=0, bico=aco)
    f.bracadeira(.12, .90, aco * .95, parte="lowerleg", folga=.024, abre0=.012, abre1=.008, nervura=.0)
    caneleira(f, aco, friso, .10, .92, .06, .034)
    escarpe(f, aco, friso, dragao)
    return dict(top=t, bottom=p, gloves=g, feet=f)


def cinto_fivela(p, friso):
    c = p.no_tronco(1.010, 0, .070)
    w = p.b.osso(1, hips=1)
    t = np.linspace(0, TAU, 25)
    p.tubo(c + np.stack([np.cos(t) * .042, np.sin(t) * .036, 0 * t], 1), .0085, w, friso, "Metal", seg=8, tampa=False)
    p.tubo([c + [-.036, 0, .006], c + [.040, 0, .008]], .006, w, friso, "Metal", seg=6)
    p.tubo([c + [.075, .0, -.012], c + [.085, -.06, -.004], c + [.080, -.125, .004]], .017, w, col("#5b3c28"), "Couro", seg=8, achata=(1, .35))


# ------------------------------------------------------------------ os nove
def base_couro(b, manga, peito, couro, metal, calca, bota, malha_peito="Couro", dobras=1.0):
    t, p, g, f = (Moldes(b) for _ in range(4))
    t.camisa(manga, folga=.016, manga=1.93, bufa=.014, gola=1.462, dobras=dobras)
    if peito is not None:
        t.couraca(peito, folga=.034, quilha=.008, peito=.014, mat=malha_peito)
    calca_e_bota(p, f, calca, bota)
    return t, p, g, f


def fecha(t, p, g, f):
    return dict(top=t, bottom=p, gloves=g, feet=f)


def carmesim(b):
    couro, metal, rubro = col("#4b393b"), col("#7d6e71"), col("#8c2d31")
    t, p, g, f = base_couro(b, BREU, couro * .92, couro, metal, BREU * 1.05, couro * .8)
    cruz(t, couro * 1.35, metal, .049)
    cachecol(t, col("#3d2f32"), .11)
    t.ombreira(metal * .82, metal * 1.15, 4, r=.146, sobe=.010, fora=.010, lados="l", dentes=.14)
    flange(t, metal * .82, metal * 1.15, "l", .085, .045)
    # ombro de pano rubro, esfarrapado
    f_ = t.membro("upperarm.r", "lowerarm.r", (ARM, FORE), 0, 1, 0)
    t.ombreira(rubro, None, 2, r=.134, mat="Pano", lados="r", rebites=False, dentes=.22, fim=2.2)
    braco_couro(t, couro, metal)
    trapos(p, rubro, None, .50, (-1.13, 1.13), .46, .14, .06)
    trapos(p, rubro, None, .50, (math.pi,), .40, .14, .06, 1.0)
    tabardo(p, couro * .75, rubro * .8, .42, .30, .10, tras=False)
    abas(p, couro * .95, metal * .75)
    cintura(p, couro * 1.35, metal * 1.1)
    p.bolsa(-1.75, couro * 1.2, folga=.075)
    manopla(g, metal * .85, metal * 1.2, couro * 1.2)
    caneleira(f, metal * .82, metal * 1.15, .08, .46, .05, .056)
    escarpe(f, metal * .80, metal * 1.1)
    return fecha(t, p, g, f)


def real(b):
    creme, couro, bronze = col("#dbd6cc"), col("#6f523d"), col("#b8894f")
    t, p, g, f = base_couro(b, creme, None, couro, bronze, BREU * 1.1, couro)
    t.camisa(creme * .97, folga=.026, colete=True, gola=1.45, dobras=1.2)
    cruz(t, couro, bronze, .047, False)
    t.manto(couro * 1.15, 1.475, 1.350, folga=.030, ponta=.095, pregas=6, fundo=.010, abre=.03, pele=.056)
    t.vies(bronze, .0080)
    cachecol(t, col("#57453a"), .02, .030, 0, .034)     # abaixo do queixo do elmo
    t.ombreira(couro * 1.1, bronze, 3, r=.140, mat="Couro", dentes=.10, lados="l")
    t.ombreira(creme * .92, bronze, 2, r=.140, mat="Pano", dentes=.10, lados="r", rebites=False)
    braco_couro(t, couro, bronze)
    trapos(p, creme, bronze * .9, .42, (-1.10, 1.10), .42, .09, .10)
    trapos(p, creme * .95, bronze * .9, .46, (2.45, -2.45), .36, .09, .08)
    tabardo(p, creme, bronze, .40, .30, .05, .08)
    abas(p, couro, bronze, 3, .72)
    cintura(p, couro * 1.05, bronze * 1.1)
    manopla(g, couro * 1.05, bronze, couro * .8)
    joelheira(p, couro * 1.05, bronze, .078, .024)
    caneleira(f, couro * 1.0, bronze, .16, .90, .06, .050)
    escarpe(f, creme * .85, bronze)
    return fecha(t, p, g, f)


def sombrio(b):
    aco, fio, roxo = col("#6a6061"), col("#a59d9d"), col("#443a40")
    t, p, g, f = base_couro(b, BREU, None, BREU * 1.3, aco, BREU, BREU * 1.4)
    t.couraca(aco, friso=fio, folga=.028, quilha=.026, peito=.026)
    for y, dv in ((1.225, .055), (1.160, .050), (1.095, .045)):
        a = np.linspace(-1.9, 1.9, 41)
        t.tubo(t.no_tronco(y - dv * np.clip(1 - np.abs(a) / 1.1, 0, 1), a, .038 + .020 * np.exp(-(a / .17) ** 2)), .0060, lambda V: b.osso(len(V), chest=.6, spine=.4), fio * .85, "Metal", seg=6)
    t.gorjal(aco * .9, y1=1.425, friso=fio)
    flange(t, aco, fio, alto=.095, ponta=.055)
    t.ombreira(aco, fio, 4, r=.152, sobe=.012, fora=.014, crista=.016, dentes=.18)
    for s, sg in (("l", 1), ("r", -1)):
        W = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
        espinho(t, [sg * .290, 1.425, -.010], [sg * .070, .070, 0], .026, W, aco * 1.1)
    t.copa("lowerarm", aco, .094, frente=(.80, 0, -.60))
    abas(p, aco, fio * .9, 4, .62, "Metal", .56, .050, .105)
    tabardo(p, roxo, fio * .80, .36, .30, 0, .10)
    c = .56
    bordado(p, [[(0, c + .10), (0, c - .13)], [(-.045, c), (-.030, c - .030), (0, c - .035), (.030, c - .030), (.045, c)], [(-.030, c + .045), (0, c + .025), (.030, c + .045)],
                [(-.028, c - .085), (0, c - .070), (.028, c - .085)]], fio * 1.2)
    cintura(p, BREU * 1.5, fio)
    manopla(g, aco, fio, BREU * 1.4, .26, 1, True)
    joelheira(p, aco, fio, .094, .044, .05)
    f.bracadeira(.12, .90, aco * .9, parte="lowerleg", folga=.022, abre0=.010, abre1=.006, nervura=0)
    caneleira(f, aco, fio, .10, .92, .09, .036)
    escarpe(f, aco, fio)
    return fecha(t, p, g, f)


def musgo(b):
    couro, metal, verde = col("#5c4536"), col("#96765f"), col("#69664c")
    t, p, g, f = base_couro(b, col("#454232"), couro, couro, metal, col("#393127"), couro * .9)
    cruz(t, couro * 1.25, metal * 1.2, .047)
    t.faixa([(1.13, 1.55), (1.21, .75), (1.32, -.10), (1.415, -.80), (1.445, -1.45), (1.40, -2.3), (1.25, -2.9), (1.13, -3.7), (1.10, -4.4)], .120, verde, "Pano", folga=.050, esp=.010)
    cachecol(t, verde * .9, .07, .046, 1)
    t.ombreira(couro * 1.15, metal * 1.15, 4, r=.146, sobe=.010, fora=.010, lados="l", dentes=.12, mat="Metal")
    t.ombreira(couro * 1.05, metal, 2, r=.134, lados="r", dentes=.10, mat="Couro")
    flange(t, couro * 1.15, metal * 1.15, "l", .080, .035)
    braco_couro(t, couro, metal)
    tabardo(p, col("#7a7058"), None, .44, .28, .16)
    abas(p, couro, metal * .85)
    cintura(p, couro * 1.2, metal * 1.35)
    p.bolsa(1.75, couro * 1.2, folga=.078, tam=(.056, .064, .034))
    manopla(g, couro * 1.2, metal * 1.2, couro)
    joelheira(p, couro * 1.2, metal * 1.1, .082, .032)
    f.bracadeira(.18, .34, couro * 1.15, "Couro", parte="lowerleg", folga=.040, abre0=.010, abre1=.012, nervura=0, linhas=5)
    escarpe(f, couro * 1.1, metal)
    return fecha(t, p, g, f)


def violeta(b):
    couro, metal, roxo = col("#483a43"), col("#87767f"), col("#5c4460")
    t, p, g, f = base_couro(b, BREU, couro, couro, metal, BREU * 1.05, couro)
    cruz(t, couro * 1.4, metal * 1.1, .047)
    t.manto(roxo, 1.476, 1.300, folga=.030, pregas=8, fundo=.020, ponta=.050, abre=.018, pele=.052)
    cachecol(t, col("#46344a"), .05, .042, 1)
    # ponta rasgada caindo no peito
    w = lambda V: b.pesos(V, (TORSO,), 12)
    for x, y1 in ((-.105, 1.10), (-.080, 1.05), (-.055, 1.13)):
        y = np.linspace(1.32, y1, 9)
        P = np.array([t.no_tronco(q, x / .16, .058) for q in y])
        t.tubo(P, np.linspace(.020, .004, 9) + .004, w, roxo * (.85 + 2 * abs(x + .08)), "Pano", seg=7, achata=(1, .4))
    t.ombreira(metal * .72, metal * 1.2, 4, r=.148, sobe=.010, fora=.010, dentes=.14)
    flange(t, metal * .72, metal * 1.2, "lr", .085, .045)
    for s, sg in (("l", 1), ("r", -1)):
        espinho(t, [sg * .300, 1.420, -.010], [sg * .062, .040, 0], .024, b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), metal, (0, .055, 0))
    braco_couro(t, couro, metal)
    trapos(p, roxo * .85, None, .46, (-.62, .62), .16, .10, .12, 1.0)
    tabardo(p, roxo * .92, None, .30, .26, .18, .10)
    abas(p, couro, metal * .75)
    cintura(p, couro * 1.35, metal * 1.35, True)
    corrente(p, .62, 1.75, metal * 1.2)
    corrente(p, -.62, -1.2, metal * 1.2, .07)
    manopla(g, metal * .75, metal * 1.2, couro * 1.1)
    joelheira(p, metal * .75, metal * 1.2, .088, .036, .045)
    caneleira(f, metal * .70, metal * 1.1, .14, .60, .05, .054)
    escarpe(f, metal * .72, metal * 1.1)
    return fecha(t, p, g, f)


def pelagem(b):
    couro, metal, pelo, rubro = col("#5d4639"), col("#bda68e"), col("#6d5546"), col("#7d3a33")
    t, p, g, f = base_couro(b, col("#4a382e"), couro, couro, metal, BREU * 1.2, couro * .85)
    cruz(t, couro * 1.2, metal * 1.2, .047)
    gola_alta(t, couro * .9, couro * 1.3, .34, 1.525)
    ombro_de_pele(t, pelo, "r")
    t.ombreira(couro * 1.1, metal * 1.15, 3, r=.142, sobe=.008, fora=.008, lados="l", dentes=.12)
    flange(t, couro * 1.1, metal * 1.15, "l", .080, .040)
    braco_couro(t, couro, metal, (.70, .88))
    trapos(p, pelo * .85, None, .62, (-1.15, 1.15, 2.6, -2.6), .44, .13, .05)
    tabardo(p, rubro, metal * .8, .40, .24, .12, .08)
    abas(p, couro, metal * .85, 3, .74)
    cintura(p, couro * 1.15, metal * 1.3)
    p.bolsa(1.75, couro * 1.2, folga=.078)
    manopla(g, couro * 1.15, metal * 1.2, couro * .9)
    for s, sg in (("l", 1), ("r", -1)):                 # punho de pele no cotovelo
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        k = np.arange(13) * TAU / 13
        P, C = fm(np.full(13, .20), k, np.full(13, .030)), fm(np.full(13, .20), k, np.zeros(13))
        pele_tufos(g, P, P - C, b.osso(1, **{"lowerarm_" + s: 1}), pelo, .021, .050)
    canela_de_pele(f, pelo, .10, .095)
    escarpe(f, couro * 1.05, metal)
    return fecha(t, p, g, f)


def safira(b):
    azul, aco, ouro, creme, couro = col("#444d69"), col("#7d879e"), col("#bb8e54"), col("#d8d0c4"), col("#5e4638")
    t, p, g, f = base_couro(b, azul, None, couro, ouro, BREU * 1.1, azul * .75)
    t.couraca(azul * 1.05, folga=.034, quilha=.006, peito=.016, mat="Couro")
    a = np.linspace(-.40, .40, 17)[None, :]             # peitilho claro
    y = np.linspace(1.400, 1.03, 16)[:, None]
    G = t.no_tronco(y, a * (.75 + .5 * sm((y - 1.10) / .25)), .060 + .006 * np.cos(a * 4))
    t.grade(G, b.pesos(G.reshape(-1, 3), (TORSO,), 16), creme, "Pano", False, esp=.008)
    for j in (0, -1):
        t.tubo(G[:, j], .0080, lambda V: b.pesos(V, (TORSO,), 12), ouro, "Metal", seg=6)
    cruz(t, couro, ouro, .067)
    gola_alta(t, aco, ouro, .30, 1.515)
    flange(t, aco, ouro, alto=.090, ponta=.045)
    t.ombreira(aco, ouro, 3, r=.152, sobe=.010, fora=.012, crista=.014, dentes=.12)
    t.copa("lowerarm", aco, .094, frente=(.80, 0, -.60))
    trapos(p, azul, ouro, .50, (-1.14, 1.14), .47, 0, .06)
    trapos(p, azul, ouro, .54, (2.45, -2.45), .36, 0, .05)
    tabardo(p, creme, ouro, .34, .30, 0, .10)
    c = .58
    bordado(p, [[(0, c + .13), (0, c - .16)], [(-.050, c + .02), (.050, c + .02)], [(-.050, c + .040), (-.050, c)], [(.050, c + .040), (.050, c)],
                [(-.030, c - .10), (0, c - .07), (.030, c - .10)]], couro * 1.1, .0085)
    bordado(p, [[(-.070, .90), (0, .80), (.070, .90)], [(-.070, .87), (0, .77), (.070, .87)], [(-.070, .84), (0, .74), (.070, .84)]], azul * 1.3, .014)
    abas(p, azul * .9, ouro, 3, .74)
    cintura(p, couro * 1.15, ouro * 1.15)
    manopla(g, aco, ouro, couro, dorso=True)
    joelheira(p, aco, ouro, .092, .036)
    caneleira(f, aco * .95, ouro, .12, .92, .07, .050)
    escarpe(f, aco * .8, ouro)
    return fecha(t, p, g, f)


def noturno(b):
    couro, metal = col("#463b3c"), col("#766d6e")
    t, p, g, f = base_couro(b, BREU, couro * .9, couro, metal, BREU, couro * .85)
    cruz(t, couro * 1.4, metal * 1.1, .047, False)
    t.manto(col("#3f3738"), 1.475, 1.320, folga=.028, pregas=8, fundo=.016, ponta=.060, abre=.02, pele=.050)
    cachecol(t, col("#393233"), .04, .042, 1)
    t.ombreira(metal * .70, metal * 1.05, 3, r=.142, sobe=.008, fora=.008, dentes=.13)
    flange(t, metal * .70, metal * 1.05, "lr", .075, .040)
    braco_couro(t, couro * 1.2, metal, (.70, .86))
    tabardo(p, col("#4a4142"), None, .46, .28, .14)
    abas(p, couro, metal * .7)
    cintura(p, couro * 1.35, metal * 1.35)
    p.bolsa(-1.8, couro * 1.3, folga=.078); p.bolsa(1.8, couro * 1.3, folga=.078, tam=(.044, .052, .030))
    manopla(g, metal * .72, metal * 1.1, couro)
    joelheira(p, metal * .75, metal * 1.1, .086, .034)
    f.bracadeira(.18, .40, couro * 1.2, "Couro", parte="lowerleg", folga=.036, abre0=.008, abre1=.010, nervura=0, linhas=5)
    escarpe(f, metal * .62, metal)
    return fecha(t, p, g, f)


def andarilho(b):
    creme, couro, metal = col("#c3ab95"), col("#715543"), col("#a37a5c")
    t, p, g, f = base_couro(b, col("#594437"), None, couro, metal, col("#5a463a"), couro)
    t.camisa(creme * .92, folga=.028, manga=.72, bufa=.020, gola=1.45, dobras=1.3)
    t.manto(creme, 1.476, 1.255, folga=.036, pregas=7, fundo=.028, ponta=.090, abre=.040, pele=.074)
    cachecol(t, creme * .92, .08, .046, 1)
    t.faixa([(1.05, -1.0), (1.18, -.38), (1.27, .10)], .040, couro, folga=.046, passos=18)
    braco_couro(t, couro, metal, (.94,))
    trapos(p, creme, None, .52, (-1.05, 1.02), .78, .10, .06, 1.0)
    trapos(p, creme * .95, None, .54, (2.55, -2.55), .52, .10, .05, 1.0)
    tabardo(p, couro * .7, None, .56, .18, .06, tras=False)
    cintura(p, couro * 1.05, metal * 1.1)
    p.bolsa(1.25, couro * 1.15, folga=.095, tam=(.064, .076, .040))
    p.bolsa(-1.45, couro, folga=.090, tam=(.046, .054, .032))
    manopla(g, couro * 1.25, metal * 1.1, couro)
    canela_de_pele(f, creme * .95, .10, .070)
    f.bracadeira(.44, .52, creme * .8, "Couro", parte="lowerleg", folga=.026, abre0=0, nervura=0, linhas=4)
    escarpe(f, couro * 1.1, metal)
    return fecha(t, p, g, f)


BRONZE = col("#8d6c4c")
MALHA = col("#363331")
ARMADURAS = dict(
    ferro=lambda b: placa_completa(b, col("#727472"), col("#525350"), BRONZE, col("#5b4536"), MALHA),
    cavaleiro=lambda b: placa_completa(b, col("#637289"), col("#475160"), col("#93806c"), col("#4f4038"), MALHA),
    dragao=lambda b: placa_completa(b, col("#98382d"), col("#5e231f"), col("#b98d58"), col("#54392b"), col("#372b2a"), True, col("#b0927a")),
    dragao_espiritual=lambda b: placa_completa(b, col("#45958b"), col("#28574f"), col("#b89a6c"), col("#52402f"), col("#26302f"), True, col("#b0927a")),
    carmesim=carmesim, real=real, sombrio=sombrio, musgo=musgo, violeta=violeta, pelagem=pelagem, safira=safira, noturno=noturno, andarilho=andarilho)

if __name__ == "__main__":
    corpo = Corpo()
    for nome in sys.argv[1:] or ARMADURAS:
        arq = ARQUIVO.get(nome, nome)
        for peca, m in ARMADURAS[nome](corpo).items():
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, arq)), "%s__%s" % (peca, arq))
