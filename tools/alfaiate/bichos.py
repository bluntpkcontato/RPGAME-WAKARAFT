"""Sets de bicho do Druida: um para cada forma (urso, tigre, águia e golfinho).
Peças: helm, top, bottom, gloves, feet. Usa o kit de classes.py mais pelo, garras, listras e conchas.

    python tools/alfaiate/bichos.py [urso tigre aguia golfinho] [--so=helm]

Regra de arte: o bicho aparece na cabeça e nos ombros, e a marca do espírito (espiral verde, a mesma
das formas em assets/druid) acende no peito, na cintura e no painel."""
from classes import *

ALMA = col("#6ff2a6")
OSSO = col("#e9dcbd")


# ------------------------------------------------------------------ kit dos bichos
def amostra(sup, Q, U):
    """lê um pano (m.ult) em coordenadas contínuas: Q 0..1 de cima para baixo, U 0..1 na volta"""
    G, W, cl, fecha = sup
    n0, n1 = G.shape[:2]
    y, x = np.clip(Q, 0, 1) * (n0 - 1), np.asarray(U, float) * (n1 if fecha else n1 - 1)
    i, j = np.clip(np.floor(y).astype(int), 0, n0 - 2), np.floor(x).astype(int)
    if not fecha:
        j = np.clip(j, 0, n1 - 2)
    fy, fx = y - i, x - j
    j0, j1 = j % n1, (j + 1) % n1

    def le(A):
        k = (..., None) if A.ndim == 3 else (...,)
        a, c = fy[k], fx[k]
        return (A[i, j0] * (1 - c) + A[i, j1] * c) * (1 - a) + (A[i + 1, j0] * (1 - c) + A[i + 1, j1] * c) * a
    return le(G), le(normals_grade(G)), le(W), {k: le(v) for k, v in cl.items()}


def metros(sup):
    """largura e altura do pano, em metros"""
    G = sup[0]
    return np.linalg.norm(np.diff(G, axis=1), axis=-1).sum(1).mean(), np.linalg.norm(np.diff(G, axis=0), axis=-1).sum(0).mean()


def cola(m, sup, Q, U, cor, mat, e, fecha=False):
    P, N, W, cl = amostra(sup, Q, U)
    p = m.grade(P + N * e, W, np.broadcast_to(np.asarray(cor, float), P.shape), mat, fecha, esp=.004, cloth=cl)
    m._confere(p, P.reshape(-1, 3).mean(0) - N.reshape(-1, 3).mean(0) * .1)
    m.ult = sup


def listra(m, sup, pts, larg, cor, mat="Pano", e=.0055, n=15, perfil=None):
    """faixa que afina, colada no pano: pts = [(u, q)]"""
    lu, lq = metros(sup)
    P = curva(pts, n) * [lu, lq]
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    t = np.linspace(0, 1, n)
    w = larg / 2 * (np.maximum(1 - t ** 1.8, 0) ** .7 * (.72 + .28 * np.sin(math.pi * np.clip(t * 1.4, 0, 1))) if perfil is None else perfil(t)) + .0004
    k = np.linspace(-1, 1, 5)
    X = P[:, None] + np.stack([-T[:, 1], T[:, 0]], 1)[:, None] * (w[:, None] * k)[..., None]
    cola(m, sup, X[..., 1] / lq, X[..., 0] / lu, cor, mat, e)


def mancha(m, sup, u, q, ru, rq, cor, mat="Pano", e=.0055, gira=0.0, n=20, sulco=0.0):
    """oval colado no pano, medidas em metros"""
    lu, lq = metros(sup)
    r, a = np.linspace(.02, 1, 5)[:, None], (np.arange(n) * TAU / n)[None]
    x, y = r * np.cos(a) * ru * (1 + sulco * np.sin(a)), r * np.sin(a) * rq
    x, y = x * math.cos(gira) - y * math.sin(gira), x * math.sin(gira) + y * math.cos(gira)
    cola(m, sup, q + y / lq, u + x / lu, cor, mat, e, True)


def pata(m, sup, u, q, R, cor, mat="Pano", unhas=None):
    """pegada: almofada, quatro dedos e as unhas"""
    lu, lq = metros(sup)
    mancha(m, sup, u, q + R * .30 / lq, R * .62, R * .50, cor, mat, sulco=.18)
    for x, y, g in ((-.72, -.22, -.35), (-.27, -.62, -.12), (.27, -.62, .12), (.72, -.22, .35)):
        mancha(m, sup, u + x * R / lu, q + y * R / lq, R * .20, R * .28, cor, mat, gira=g, n=14)
        if unhas is not None:
            A = np.array([u + x * R * 1.10 / lu, q + (y * R - R * .34) / lq])
            listra(m, sup, [A, A + [x * R * .10 / lu, -R * .16 / lq], A + [x * R * .16 / lu, -R * .32 / lq]], R * .16, unhas, mat, n=6)


def espiral(cx, cy, r, sg=1, voltas=1.7, a0=0.0, n=34):
    k = np.linspace(0, 1, n)
    a = a0 + sg * k * voltas * TAU
    return np.stack([cx + np.sin(a) * r * (1 - .86 * k), cy + np.cos(a) * r * (1 - .86 * k)], 1)


def garra(m, p, d, L, r, W, cor=OSSO, cai=(0, -1, 0), curvo=.35, ponta=None, mat="Couro", n=9):
    p, d, c = np.asarray(p, float), un(d), un(cai)
    q = np.linspace(0, 1, n)[:, None]
    t = m.tubo(p + d * L * q + c * L * curvo * q ** 2, r * (1 - q[:, 0] ** 1.7) + .0010, W, cor, mat, seg=8, achata=(1, .82))
    k = np.concatenate([np.repeat(q[:, 0] ** 1.5, 8), [0, 1]])[:, None]
    t.C = np.asarray(cor) * (.66 + .40 * k) if ponta is None else np.asarray(cor) * (1 - k) + np.asarray(ponta) * k
    return t


def mecha(m, p, d, n, comp, larg, cor, W, ponta=None, cai=.0):
    folha(m, p, d, n, comp, larg, cor, W, mat="Pano", forma="lamina", quilha=.42, linhas=6, cols=3, esp=.004, dobra=cai, ponta=ponta)


def pelagem_em(m, sup, filas, comp, larg, cores, ponta=None, volta=False, seed=3, sai=.14, **k):
    """mechas de pelo por cima de um pano"""
    camadas(m, sup, filas, comp, larg, cores, forma="lamina", ponta=ponta, sai=sai, dobra=.006, varia=.40, linhas=6, cols=3, quilha=.42, volta=volta, seed=seed, **k)
    m.ult = sup


def rolo_de_pelo(m, parte, prox, regs, W_, t, folga, cores, comp=.075, n=17, larg=.040, filas=2, ponta=None, cresce=1):
    """anel de pelo em volta do braço ou da perna"""
    rng = np.random.default_rng(9)
    for s, sg in (("l", 1), ("r", -1)):
        fm = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0)
        W = m.b.osso(1, **{W_ + "_" + s: 1})
        ax = un(m.b.at[prox + "." + s] - m.b.at[parte + "." + s]) * cresce
        a = np.linspace(0, TAU, 25)
        m.tubo(fm(np.full(25, t), a, np.full(25, folga)), .018, W, np.asarray(cores[0]) * .7, "Pano", seg=8, tampa=False)
        for f in range(filas):
            for k in range(n):
                a_ = TAU * (k + .5 * f) / n
                P, C = (fm(np.array([t + .030 * f * cresce]), np.array([a_]), np.array([x]))[0] for x in (folga + .012 - .004 * f, 0.0))
                o = un(P - C)
                mecha(m, P, ax + o * .28, o, comp * (.80 + .45 * rng.random()), larg, np.asarray(cores[(k + f) % len(cores)]) * (.9 + .2 * rng.random()), W, ponta)


def garras_da_mao(g, cor, L=.070, r=.0125, engaste=None, n=4):
    """garras nos nós dos dedos: seguem a mão, não os dedos"""
    b = g.b
    for s, sg in (("l", 1), ("r", -1)):
        o = b.at["hand." + s]
        S = b.S[(b.Sreg == HAND) & (b.S[:, 0] * sg > 0)] - o
        ax = un(S.mean(0))
        nz = un(np.array([0, 0, 1.0]) - ax * ax[2])
        up = np.cross(ax, nz)
        up = up * np.sign(up[0] * sg)
        W = b.osso(1, **{"hand_" + s: 1})
        l, z, h = S @ ax, S @ nz, S @ up
        ok = np.abs(l - .075) < .014
        z0, z1 = np.percentile(z[ok], 8), np.percentile(z[ok], 92)
        for k in np.linspace(.08, .92, n):
            zz = z0 + (z1 - z0) * k
            H = h[ok & (np.abs(z - zz) < .012)]
            P = o + ax * .066 + nz * zz + up * ((H.max() if len(H) else h[ok].max()) + .015)
            garra(g, P, ax + up * .38, L * (1 - .25 * abs(k - .45)), r, W, cor, cai=-up, curvo=.42)
            if engaste is not None:
                g.bola(P, r * 1.25, W, engaste, "Metal", 9, 6)


def gorro(h, cor, mat="Pano", folga=.026, frente=1.768, cai=.10):
    """touca justa no crânio, aberta no rosto; devolve no(dir, e) -> ponto na casca"""
    h.casca((HEAD,), folga, (lambda P, V: V[:, 1] - frente + cai * np.clip(.055 - V[:, 2], 0, .28),), alisa=10, cor=cor, mat=mat)
    V = h.pecas[-1].V
    O = np.array([0, 1.755, -.035])
    D = V - O
    R = np.linalg.norm(D, axis=1)
    U = D / R[:, None]

    def no(d, e=0.0):
        d = un(d)
        i = np.argsort(-(U @ d))[:5]
        return O + d * (np.median(R[i]) + e)
    no.V, no.U = V, U
    return no


def pelo_do_gorro(h, no, cores, n=150, comp=.075, larg=.036, ponta=None, so=None):
    """mechas penteadas para trás e para baixo"""
    w = h.b.osso(1, head=1)
    rng = np.random.default_rng(4)
    for i in range(n):
        y = 1 - 1.75 * (i + .5) / n
        a = i * 2.39996
        d = np.array([math.sqrt(max(1 - y * y, 0)) * math.sin(a), y, math.sqrt(max(1 - y * y, 0)) * math.cos(a)])
        if (no.U @ d).max() < .9985 or (so is not None and not so(d)):
            continue
        u = np.array([d[0] * .35, -.55 - .4 * max(d[1], 0) * (d[2] < 0), -1.0 if d[2] > -.55 else -.15])
        u = un(u - d * u.dot(d))
        mecha(h, no(d, -.004), u + d * .24, d, comp * (.8 + .45 * rng.random()), larg, np.asarray(cores[i % len(cores)]) * (.88 + .24 * rng.random()), w, ponta)


def concha(m, o, v, n, R, W, cor, borda, costela=None, abre=1.12, fundo=.34, gomos=9):
    """vieira: gomos que abrem em leque a partir do bico"""
    ult = getattr(m, "ult", None)
    o, v = np.asarray(o, float), un(v)
    n = un(np.asarray(n, float) - v * np.dot(n, v))
    s = np.cross(v, n)
    cols = gomos * 4 + 1
    k = np.linspace(-1, 1, cols)
    a = k * abre
    g = np.abs(np.cos(k * gomos * math.pi / 2))
    q = np.linspace(.05, 1, 9)[:, None]
    L = R * (1 - .16 * k ** 2) * (1 + .035 * g)
    P = o + (np.sin(a)[None] * L * q)[..., None] * s + (np.cos(a)[None] * L * q)[..., None] * v \
        + (R * fundo * np.sin(math.pi * np.clip(q * .80 + .06, 0, 1)) * (1 - .55 * k ** 2) + R * .055 * g * q)[..., None] * n
    f = q[..., None] ** 1.3
    C = (np.asarray(cor) * (1 - f) + np.asarray(borda) * f) * (.74 + .30 * g)[None, :, None]
    p = m.grade(P, np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], P.shape[:2] + (len(m.b.bones),)), C, "Metal", False, esp=.006, vinco=70)
    m._confere(p, o + v * R * .5 - n * .2)
    if costela is not None:
        m.tubo(P[-1], .0050, W, costela, "Metal", seg=6)
        m.bola(o + n * R * .10, (R * .22, R * .22, R * .16), W, np.asarray(cor) * .8, "Metal", 14, 8)
    m.ult = ult


def perolas(m, P, r, W, cor, sup=None):
    a = len(m.pecas)
    for p in P:
        m.bola(p, r, W, cor, "Metal", 10, 7)
    if sup is not None:
        gruda(m.pecas[a:], sup)


def quadro(n, up=(0, 1, 0)):
    """eixos de um enfeite: lado, cima, frente"""
    n = un(n)
    up = un(np.asarray(up, float) - n * np.dot(up, n))
    return np.stack([np.cross(up, n), up, n])


def cabeca_tigre(m, c, n, T, W, pelo, creme, preto, up=(0, 1, 0), orelhas=True, presas=1.0):
    """cabeça de tigre esculpida; T = meia largura"""
    ult = getattr(m, "ult", None)
    M = quadro(n, up)
    B = M.T

    def L(x, y, z):
        return np.asarray(c, float) + np.array([x, y, z]) * T @ M
    m.bola(L(0, .02, 0), (T, T * .86, T * .72), W, pelo, "Pano", 22, 13, B)
    m.bola(L(0, .30, .42), (T * .62, T * .34, T * .44), W, pelo * 1.06, "Pano", 16, 9, B)          # testa
    m.bola(L(0, .02, .74), (T * .24, T * .30, T * .40), W, pelo * 1.10, "Pano", 14, 9, B)          # ponte do focinho
    for sg in (-1, 1):
        m.bola(L(sg * .24, -.24, .82), (T * .32, T * .26, T * .34), W, creme, "Pano", 14, 9, B)    # bochecha do focinho
        m.bola(L(sg * .72, -.22, .26), (T * .40, T * .46, T * .36), W, creme * .94, "Pano", 14, 9, B)
        m.bola(L(sg * .42, .16, .74), (T * .155, T * .095, T * .09), W, ALMA, "Brilho", 10, 6, B)
        folha(m, L(sg * .16, .24, .84), L(sg * .74, .52, .58) - L(sg * .16, .24, .84), M[2], T * .66, T * .22, preto, W, mat="Pano", forma="folha", quilha=.5, linhas=6, cols=5)
        for i, (x, y, z, dx, dy) in enumerate(((.92, .28, .30, -.55, .10), (.98, .00, .22, -.55, .02), (.90, -.30, .26, -.50, -.06))):
            folha(m, L(sg * x, y, z), L(sg * (x + dx), y + dy, z + .40) - L(sg * x, y, z), M[0] * sg + M[2] * .6, T * .56, T * .16, preto, W, mat="Pano", forma="lamina", quilha=.3, linhas=6, cols=3, dobra=-T * .06)
        garra(m, L(sg * .26, -.36, .94), -M[1] + M[2] * .12, T * .74 * presas, T * .105, W, OSSO, cai=-M[2], curvo=.20)
        if orelhas:
            folha(m, L(sg * .58, .56, -.06), M[1] + M[0] * sg * .42, M[2], T * .80, T * .74, pelo * .9, W, mat="Pano", forma="folha", quilha=-.35, linhas=8, cols=7, ponta=preto)
            folha(m, L(sg * .60, .62, .02), M[1] + M[0] * sg * .42, M[2], T * .52, T * .42, creme, W, mat="Pano", forma="folha", quilha=-.30, linhas=7, cols=5)
    for x, L_ in ((0, .50), (.20, .40), (-.20, .40)):
        folha(m, L(x, .42, .74), M[1] - M[2] * .8 + M[0] * x * .8, M[2] + M[1] * .5, T * L_, T * .13, preto, W, mat="Pano", forma="lamina", quilha=.3, linhas=6, cols=3)
    m.bola(L(0, -.04, 1.12), (T * .17, T * .11, T * .10), W, preto * .8, "Couro", 10, 7, B)
    m.ult = ult


def marca(m, sup, x, y, R, cor=ALMA, r=.0036, frente=1, mat="Brilho", e=.007):
    """a marca do espírito: duas espirais que se dão as costas"""
    for sg in (-1, 1):
        risca(m, sup, [espiral(x + sg * R * 1.05, y, R, sg, 1.6, math.pi * .5 * -sg)], cor, r, mat, e, frente, .006)


# ------------------------------------------------------------------ URSO: Urso-Ancião
def urso(b):
    pel, esc, mel = col("#6a452b"), col("#3a2519"), col("#c98a34")
    grisa = col("#c7a071")                             # ponta clara do pelo de urso velho
    couro, ferro, linho = col("#7a4c2a"), col("#9a8f7f"), col("#e0c48c")
    fios = [pel, pel * 1.30, pel * .72, esc * 1.35]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- couro batido, colar de garras e pele nos ombros
    t.camisa(mel * .62, folga=.016, manga=1.93, bufa=.018, gola=1.462, dobras=1.2)
    t.couraca(couro, folga=.036, quilha=.008, peito=.024, mat="Couro", abdomen=True)
    placa = t.ult
    for tr in espelho(curva([(.012, 1.215), (.070, 1.190), (.125, 1.150), (.160, 1.120)], 18)):
        risca(t, placa, [tr], esc, .0062, "Couro", .004)
    for tr in espelho(curva([(.012, 1.150), (.062, 1.128), (.112, 1.092), (.145, 1.070)], 18)):
        risca(t, placa, [tr], esc, .0050, "Couro", .004)
    marca(t, placa, 0, 1.105, .026)
    t.capa(esc, y0=1.42, y1=.42, larga=.38, mat="Pano", longe=.084, fundo=.030)
    pano = t.ult
    pelagem_em(t, pano, [(.965, 16), (.88, 16), (.79, 15), (.70, 15), (.61, 14), (.52, 14), (.43, 13), (.34, 13), (.25, 12)], .165, .060, fios, grisa * .62, a0=.02, a1=.98, sai=.09)
    t.manto(esc, 1.475, 1.262, folga=.036, pregas=8, fundo=.010, ponta=.026, abre=.050, pele=.080)
    manto = t.ult
    pelagem_em(t, manto, [(.95, 42), (.76, 42), (.57, 38), (.38, 34), (.19, 30)], .110, .038, [pel * 1.25, pel, pel * 1.5], grisa, volta=True, sai=.20)
    q = np.linspace(-1, 1, 9)                          # colar: cordão e garras por cima do pelo
    F = manto[0][(manto[0][..., 2] > 0)]

    def frente(x, y):
        k = np.argsort((F[:, 0] - x) ** 2 + (F[:, 1] - y) ** 2)[:4]
        return np.array([x, y, F[k, 2].max() + .030])
    C = np.array([frente(.135 * u, 1.352 + .062 * u ** 2) for u in np.linspace(-1.05, 1.05, 21)])
    n0 = len(t.pecas)
    t.tubo(C, .0075, peito, couro * .8, "Couro", seg=7)
    for u in q:
        if abs(u) < .1:
            continue
        P = frente(.135 * u, 1.352 + .062 * u ** 2) + [0, -.004, .006]
        garra(t, P, [u * .30, -1, .16], .088 - .022 * abs(u), .0145, peito, cai=(0, 0, -1), curvo=.22)
        t.tubo(np.array([P + [-.013, .002, 0], P + [0, .002, .009], P + [.013, .002, 0]]), .0060, peito, ferro, "Metal", seg=6)
    P = frente(0, 1.352) + [0, -.004, .010]
    gema(t, P, [0, .1, 1], (.026, .026), peito, ferro, ALMA, aro=.0080)
    for an in (-1.9, -1.2, 1.2, 1.9):
        folha(t, P, [math.sin(an), math.cos(an), -.2], [0, 0, 1], .050, .026, ferro, peito, forma="lamina", quilha=.4, linhas=6, cols=5)
    solta(t, n0, "urso", frente(0, 1.425), frente(0, 1.300), "pende", .7)
    # ombros: a pata do urso agarrada ao ombro
    S, c0 = ombro_nobre(t, couro * 1.05, ferro, None, rr=.176, largo=1.30, laminas=3, sobe=.012, fora=.016, aba=.10, mat="Couro", dentes=.05)
    rng = np.random.default_rng(6)
    for s, sg in (("l", 1), ("r", -1)):
        W = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
        for i, ph in enumerate((-.02, .20, .42, .62)):  # dorso peludo
            n_ = (7, 11, 12, 10)[i]
            for k in range(n_):
                psi = -1.02 + 2.04 * (k + .5) / n_
                A, B_ = S(sg, ph, psi, .186 + (.026 if i == 0 else .010)), S(sg, ph + .30, psi * 1.04, .186)
                nn = un(A - c0 * [sg, 1, 1])
                mecha(t, A, B_ - A + nn * .030, nn, .100 * (.85 + .4 * rng.random()), .042, fios[(i + k) % 4], W, grisa * .8)
        for k, psi in enumerate((-.72, -.25, .25, .72)):  # dedos e garras
            A, B_ = S(sg, .80, psi, .186), S(sg, 1.12, psi * 1.06, .198)
            nn = un(A - c0 * [sg, 1, 1])
            t.bola(A + nn * .010, (.040, .038, .040), W, pel * 1.35, "Pano", 14, 9)
            garra(t, A + nn * .022 + un(B_ - A) * .014, un(B_ - A) + nn * .52, .138 - .012 * abs(k - 1.5), .0225, W, cai=-nn, curvo=.42)

    # --- saia de pele, pano mel com a pegada
    p.calca(col("#43301f"), ate=.10)
    p.saia(esc, 1.03, .50, .32, TAU - .32, folga=.034, roda=.125, pregas=9, fundo=.016, abre=.10, esp=.008)
    pelagem_em(p, p.ult, [(.95, 38), (.80, 38), (.65, 36), (.50, 34), (.35, 32), (.20, 30)], .130, .046, fios, grisa * .62, a0=.01, a1=.99, sai=.10)
    p.saia(mel, 1.03, .31, -.28, .28, folga=.056, roda=.130, pregas=4, fundo=.007, ponta=.080, cols=27, linhas=26)
    pano = p.ult
    p.vies(couro * .8, .0095)
    margem(p, pano, 2, linho, .0040)
    pata(p, pano, .5, .56, .062, esc * .9, unhas=esc * .9)
    marca(p, pano, 0, .395, .024)
    for y in (.78, .755):
        risca(p, pano, [[(-.060, y), (0, y - .018), (.060, y)]], esc * 1.2, .0045, "Pano", .005)
    p.cinto(esc * .9, None, folga=.068, alt=.052)
    for s in (-1, 1):
        p.cinto(couro * 1.1, None, folga=.072, y=1.012 + s * .046, alt=.009)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .092)
    p.bola(c, (.056, .056, .016), w, ferro * .8, "Metal", 26, 8)
    a = np.linspace(0, TAU, 33)
    p.tubo(c + np.stack([np.cos(a) * .056, np.sin(a) * .056, 0 * a + .006], 1), .0085, w, ferro, "Metal", seg=8, tampa=False)
    gema(p, c + [0, -.008, .014], [0, 0, 1], (.022, .019), w, ferro, ALMA, aro=.0055)
    for x in (-.030, -.010, .010, .030):
        garra(p, c + [x, .016 + .010 * (1 - abs(x) / .03), .016], [x * 6, 1, .2], .030, .0070, w, cai=(0, 0, 1), curvo=.1)
    for a_, L in ((.62, .085), (.80, .070), (-.62, .085), (-.80, .070)):   # presas penduradas no cinto
        P = p.no_tronco(.985, a_, .094)
        garra(p, P, [0, -1, 0], L, .0135, w, cai=(math.sin(a_), 0, math.cos(a_)), curvo=-.15)
        p.bola(P + [0, .004, 0], .0145, w, ferro, "Metal", 10, 6)
    p.bolsa(1.45, couro * .95, folga=.080)
    joelheira(p, couro * 1.1, ferro, .092, .014, 0, folga=.016)

    # --- munhequeira de pele com garras; botas de pele com garras
    g.bracadeira(.16, .95, couro * .95, "Couro", folga=.030, abre0=.010, nervura=0)
    for q_ in (.42, .60, .78):
        g.bracadeira(q_ - .018, q_ + .018, esc, "Couro", folga=.036, abre0=0, nervura=0, linhas=4)
    rolo_de_pelo(g, "lowerarm", "hand", (FORE, HAND), "lowerarm", .13, .034, fios, .088, 19, .036, ponta=grisa)
    dorso_da_mao(g, couro * .95, ferro)
    garras_da_mao(g, OSSO, .072, .0130, ferro)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        c = fm(np.array([.60]), np.array([sg * math.pi / 2]), np.array([.046]))[0]
        gema(g, c, [sg, .1, .05], (.017, .017), b.osso(1, **{"lowerarm_" + s: 1}), ferro, ALMA, aro=.0062)
    f.bota(couro * .72, alto=.10, tiras=esc * 1.2, rugas=.6, bico=esc * 1.2)
    rolo_de_pelo(f, "lowerleg", "foot", (CALF, FOOT), "lowerleg", .16, .032, fios, .125, 23, .042, 3, grisa * .8)
    escarpe(f, couro * .95, ferro, garras=True)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        c = fm(np.array([.66]), np.array([0.0]), np.array([.042]))[0]
        gema(f, c, [0, .1, 1], (.016, .018), b.osso(1, **{"lowerleg_" + s: 1}), ferro, ALMA, aro=.0060)

    # --- capuz: a cabeça do urso por cima da testa
    h = Moldes(b)
    w = b.osso(1, head=1)
    no = gorro(h, esc, folga=.024)
    pelo_do_gorro(h, no, fios, 340, .092, .032, grisa * .7)
    fc = no([0, .22, 1])
    o, E_ = np.array([0, fc[1] + .030, fc[2] - .030]), 1.28                                          # E_: tamanho da cabeça
    n0 = len(h.pecas)
    h.bola([0, .010, -.004], (.092, .056, .064), w, pel, "Pano", 24, 13)                            # testa
    h.tubo(np.array([[0, .004, .010], [0, .000, .060], [0, -.010, .098], [0, -.012, .112]]), np.array([.060, .050, .039, .022]), w, pel * 1.35, "Pano", seg=18, achata=(1, .74))
    h.bola([0, -.014, .088], (.041, .025, .036), w, grisa, "Pano", 16, 9)
    h.bola([0, .014, .120], (.021, .014, .013), w, esc * .35, "Couro", 12, 8)
    for sg in (-1, 1):
        E = np.array([sg * .046, .022, .050])
        h.bola(E, (.0135, .0100, .0090), w, ALMA, "Brilho", 10, 7)
        mecha(h, E + [-sg * .018, .010, .010], [sg, .22, -.30], [0, .6, 1], .072, .030, esc, w)
        for k in range(6):                             # bochechas peludas
            mecha(h, [sg * .066, .010 - .009 * k, .040 - .004 * k], [sg * (.9 - .06 * k), -.25 - .12 * k, -.75], [sg * .5, .2, .8], .070, .026, fios[k % 3], w, grisa)
        for x, z, L in ((.026, .090, .040), (.036, .064, .026), (.043, .040, .022), (.012, .104, .018)):
            garra(h, [sg * x, -.028, z], [sg * .06, -1, .05], L, .0075, w, cai=(0, 0, -1), curvo=.12)
        P = np.array([sg * .074, .050, -.022])         # orelha redonda
        M = quadro([sg * .30, .10, 1])
        h.bola(P + [0, .010, 0], (.037, .037, .016), w, pel * .85, "Pano", 18, 10, M.T)
        h.bola(P + M[2] * .012 + [0, .008, 0], (.023, .023, .009), w, grisa * .9, "Pano", 14, 8, M.T)
        for k in range(7):
            a_ = -1.2 + 2.4 * k / 6
            mecha(h, P + M[0] * math.sin(a_) * .029 + M[1] * (math.cos(a_) * .029 + .010), M[0] * math.sin(a_) + M[1] * math.cos(a_) - M[2] * .5, M[2], .030, .018, fios[k % 4], w)
    for q_ in h.pecas[n0:]:
        q_.V = q_.V * E_ + o
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ TIGRE: Tigre da Clareira
def rajada(m, sup, cor, n, larg, fundo=.40, meio=.5, seed=2, q0=.05, q1=.95, e=.0055):
    """listras de tigre: entram dos dois lados em direção ao meio, desencontradas"""
    rng = np.random.default_rng(seed)
    for i in range(n):
        for lado in (0, 1):
            q = q0 + (q1 - q0) * (i + .25 + .5 * lado * .7) / n
            L = fundo * (.72 + .5 * rng.random())
            s = 1 if lado == 0 else -1
            u0 = 0.004 if lado == 0 else .996
            d = .025 + .03 * rng.random()
            listra(m, sup, [(u0, q), (u0 + s * L * .45, q + d * .3), (u0 + s * L, q + d * 1.8)], larg * (.8 + .4 * rng.random()), cor, e=e)


def tigre(b):
    lar, creme, preto = col("#e07f2a"), col("#f3e4c4"), col("#231a18")
    jade, bronze, couro = col("#1f7a5a"), col("#c79a4e"), col("#4a2f22")
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- colete rajado, peito claro, faixa de jade
    t.camisa(preto * 1.5, "Malha", folga=.014, manga=1.93, bufa=.004, gola=1.462, dobras=.6)
    t.couraca(lar, folga=.032, quilha=.006, peito=.020, mat="Couro", abdomen=True)
    placa = t.ult
    mancha(t, placa, 0.0, .42, .072, .155, creme, "Couro", .004, n=28)
    for sg in (-1, 1):
        for i, (q, u0, u1, la) in enumerate(((.20, .215, .105, .030), (.34, .235, .100, .032), (.48, .235, .095, .032), (.62, .230, .100, .030), (.76, .225, .110, .028), (.27, .30, .43, .030), (.45, .30, .45, .032), (.63, .30, .44, .030))):
            listra(t, placa, [(sg * u0, q), (sg * (u0 * .5 + u1 * .5), q + .010), (sg * u1, q + .045)], la, preto, "Couro", .0055)
    marca(t, placa, 0, 1.245, .024)
    for tr in espelho(curva([(.0, 1.196), (.034, 1.215), (.062, 1.255), (.070, 1.310)], 18)):
        risca(t, placa, [tr], bronze, .0046, "Metal", .007)
    # capa: a pele inteira do tigre
    t.capa(lar, y0=1.42, y1=.56, larga=.35, mat="Pano", longe=.076, fundo=.022)
    pano = t.ult
    rajada(t, pano, preto, 8, .040, .40, q0=.10, q1=.90)
    for q in (.22, .40, .58, .76):
        listra(t, pano, [(.5, q), (.505, q + .05), (.5, q + .11)], .026, preto, perfil=lambda x: np.sin(math.pi * x) ** .7)
    pelagem_em(t, pano, [(.975, 15)], .075, .048, [creme, lar, creme * .92], a0=.02, a1=.98, sai=.05)
    t.manto(creme * .9, 1.480, 1.372, folga=.034, pregas=8, fundo=.008, ponta=.020, abre=.030, pele=.060)
    pelagem_em(t, t.ult, [(.92, 32), (.58, 30), (.26, 26)], .078, .040, [creme, creme * .88, lar * 1.15], volta=True, sai=.24)
    t.faixa([(1.03, -.9), (1.16, -.35), (1.30, .30), (1.42, 1.0), (1.40, 2.0), (1.20, 2.9), (1.03, 3.7)], .034, jade, folga=.050, friso=bronze)
    # ombro esquerdo: a cabeça do tigre; direito: couro com garras
    W = b.osso(1, upperarm_l=.36, shoulder_l=.44, chest=.20)
    c = b.at["upperarm.l"] + np.array([.036, .052, .004])
    rng = np.random.default_rng(8)
    t.bola(c + [.0, -.022, -.004], (.122, .104, .124), W, lar * .72, "Pano", 22, 13)
    for i, (el, n_) in enumerate(((.10, 15), (-.22, 15), (-.48, 13))):
        for k in range(n_):
            a = TAU * (k + .5 * (i % 2)) / n_
            d = np.array([math.sin(a) * math.cos(el), math.sin(el), math.cos(a) * math.cos(el)])
            if d[0] < -.55:
                continue
            mecha(t, c + [0, -.022, -.004] + d * [.118, .100, .120], np.array([d[0] * .5, -1, d[2] * .5]), d, .095 * (.85 + .4 * rng.random()), .050, (creme, lar, lar * .85, preto * 1.6)[(k + i) % 4], W)
    nn = un([.50, .30, .82])
    cabeca_tigre(t, c + [.012, .036, .030], nn, .092, W, lar, creme, preto, presas=1.15)
    S, c0 = ombro_nobre(t, couro * 1.25, bronze, lar, rr=.166, largo=1.26, laminas=3, sobe=.012, fora=.014, lados="r", aba=.18, mat="Couro", dentes=.07)
    W = b.osso(1, upperarm_r=.40, shoulder_r=.42, chest=.18)
    for i, ph in enumerate((.46, .98)):
        for psi in (-.62, 0, .62):
            A = S(-1, ph, psi, .178 + .006 * i)
            n_ = un(A - c0 * [-1, 1, 1])
            T_ = un(S(-1, ph + .1, psi, .178) - S(-1, ph, psi, .178))
            garra(t, A, T_ + n_ * .75, .078, .0150, W, cai=-n_, curvo=.35)
            t.bola(A, .0165, W, bronze, "Metal", 10, 6)

    # --- quadril: abas rajadas, pano claro, faixa de jade e a cauda
    p.calca(preto * 1.7, ate=.10, larga=.010, dobras=.8)
    for a0, a1, fs in ((.44, 1.92, 0), (-1.92, -.44, 1)):
        p.saia(lar, 1.02, .55, a0, a1, folga=.040, roda=.112, pregas=4, fundo=.008, ponta=.07, cols=27, linhas=18, esp=.008)
        pano = p.ult
        rajada(p, pano, preto, 6, .036, .46, seed=5 + fs)
        pelagem_em(p, pano, [(.965, 10)], .080, .046, [creme, lar, creme * .9], a0=.02, a1=.98, sai=.05)
    p.saia(creme, 1.03, .36, -.25, .25, folga=.054, roda=.120, pregas=4, fundo=.008, ponta=.090, cols=25, linhas=24)
    pano = p.ult
    p.vies(jade, .0090)
    margem(p, pano, 2, bronze, .0036)
    marca(p, pano, 0, .600, .030, jade, .0044, mat="Pano")
    pata(p, pano, .5, .78, .040, preto * 1.4, unhas=preto * 1.4)
    for i, y in enumerate((.86, .80, .74)):
        for tr in espelho(curva([(.066, y), (.036, y - .006), (.010, y - .022)], 10)):
            risca(p, pano, [tr], preto, .0062 - .0008 * i, "Pano", .004)
    q = np.linspace(0, TAU, 65)
    p.cinto(jade * .8, None, folga=.062, alt=.040, mat="Pano")
    for k in range(2):
        P = p.no_tronco(1.012 + .016 * np.sin(q * 8 + k * math.pi), q, .072 + .008 * np.cos(q * 8 + k * math.pi))
        p.tubo(P, .0120, b.osso(1, hips=1), (jade, bronze)[k], ("Pano", "Metal")[k], seg=8, tampa=False)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .090)
    gema(p, c + [0, 0, .006], [0, 0, 1], (.025, .025), w, bronze, ALMA, aro=.0080)
    for sg in (-1, 1):
        garra(p, c + [sg * .034, .014, .004], [sg * .55, -1, .1], .078, .0130, w, cai=(-sg, 0, 0), curvo=.40)
    P0 = p.no_tronco(1.000, math.pi, .060)             # cauda
    pts = curva([P0 - [0, 0, -.02], P0 + [.006, -.10, -.020], P0 + [.020, -.30, -.050], P0 + [.045, -.50, -.100], P0 + [.095, -.64, -.180], P0 + [.165, -.66, -.250], P0 + [.205, -.58, -.290]], 40)
    r = .0260 * (1 - .22 * np.linspace(0, 1, 40)) * np.append(np.ones(37), [.85, .6, .25])
    cauda = p.tubo(pts, r, w, lar, "Pano", seg=12)
    i = np.concatenate([np.repeat(np.arange(40), 12), [0, 39]])
    faixa = ((i % 6) < 2) | (i > 34)
    cauda.C = np.where(faixa[:, None], preto, lar)
    Wc, cl = peso_saia(b, pts[:, 1:2], np.full((40, 1), math.pi))
    k = sm(np.linspace(0, 1, 40) / .35)[:, None]
    cauda.W = (Wc.reshape(40, -1) * k + w * (1 - k))[i]
    cauda.cloth = {n: (v.reshape(-1) * k[:, 0])[i] for n, v in cl.items()}
    joelheira(p, lar * .9, bronze, .088, .016, 0, folga=.014)

    # --- garras e perneiras rajadas
    def rajas(m, parte, prox, regs, W_, ts, fol, cor, meia=1.0, larg=.050, gira=0.0):
        for s, sg in (("l", 1), ("r", -1)):
            fm = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0)
            W = b.osso(1, **{W_ + "_" + s: 1})
            for i, tt in enumerate(ts):
                for lado in (-1, 1):
                    k = np.linspace(0, 1, 13)[:, None]
                    v = np.linspace(-1, 1, 5)[None]
                    A = sg * gira + math.pi * (1 if lado > 0 else 0) + (.18 + meia * k) * lado + 0 * v
                    T_ = tt + .03 * lado + .05 * k ** 2 + v * larg / 2 * (1 - k ** 1.8) ** .7
                    G = fm(T_.ravel(), A.ravel(), np.full(T_.size, fol)).reshape(13, 5, 3)
                    q_ = m.grade(G, np.broadcast_to(W[0], (13, 5, len(b.bones))), cor, "Couro", False, esp=.004)
                    m._confere(q_, fm(np.array([tt]), np.array([0.0]), np.array([-.05]))[0])
    g.bracadeira(.18, .95, lar, "Couro", folga=.028, abre0=.010, nervura=0)
    rajas(g, "lowerarm", "hand", (FORE, HAND), "lowerarm", (.36, .56, .76), .0335, preto, 1.15, .075, .6)
    rolo_de_pelo(g, "lowerarm", "hand", (FORE, HAND), "lowerarm", .15, .030, [creme, creme * .88, lar], .062, 15, .038)
    g.bracadeira(.90, .97, jade, "Pano", folga=.036, abre0=0, nervura=0, linhas=4)
    dorso_da_mao(g, lar * .95, bronze)
    garras_da_mao(g, col("#d9d4c6"), .092, .0120, bronze)
    f.bota(couro * .9, alto=.10, tiras=None, rugas=.5, bico=preto * 2)
    f.bracadeira(.16, .82, lar, "Couro", parte="lowerleg", folga=.028, abre0=.010, nervura=0)
    rajas(f, "lowerleg", "foot", (CALF, FOOT), "lowerleg", (.30, .46, .62), .0335, preto, 1.15, .070, .3)
    rolo_de_pelo(f, "lowerleg", "foot", (CALF, FOOT), "lowerleg", .13, .030, [creme, creme * .88, lar], .085, 17, .046)
    f.bracadeira(.80, .87, jade, "Pano", parte="lowerleg", folga=.034, abre0=0, nervura=0, linhas=4)
    escarpe(f, lar * .95, bronze, garras=True)

    # --- tiara: máscara do tigre erguida na testa, orelhas e presas
    h = Moldes(b)
    w = b.osso(1, head=1)
    na = aro_cabeca(h, couro, "Couro", 1.742, 1.774)
    a = np.linspace(0, TAU, 73)
    for y in (1.743, 1.774):
        h.tubo(na(a, y, .006), .0048, w, bronze, "Metal", seg=6, tampa=False)
    cabeca_tigre(h, na(0, 1.782, .018), [0, .22, 1], .046, w, lar, creme, preto, orelhas=False, presas=.9)
    for sg in (-1, 1):
        for i, (aa, L, cor) in enumerate(((.42, .060, lar), (.62, .066, creme), (.84, .070, lar), (1.08, .068, creme), (1.34, .066, lar), (1.62, .060, creme))):
            P = na(aa * sg, 1.762, .010)
            mecha(h, P, [sg * math.sin(aa + .9), -.10 + .25 * (i % 2), math.cos(aa + .9)], [sg * math.sin(aa), .3, math.cos(aa)], L, .036, cor, w, preto if cor is lar else None)
        P = na(.86 * sg, 1.778, .016)                  # orelhas em pé, viradas para a frente
        up, n = [sg * .40, 1, -.10], [sg * .42, .10, 1]
        folha(h, P, up, n, .105, .086, lar, w, mat="Pano", forma="folha", quilha=-.42, linhas=10, cols=7, ponta=preto)
        folha(h, P + un(n) * .010, up, n, .074, .052, creme, w, mat="Pano", forma="folha", quilha=-.34, linhas=8, cols=5)
        for k in (-1, 0, 1):
            mecha(h, P + un(n) * .012 + [k * .010, .004, 0], [sg * .30 + k * .30, 1, .15], n, .048, .016, creme * .95, w)
        P = na(1.02 * sg, 1.752, .012)                 # presas ao lado do rosto
        garra(h, P, [sg * .10, -1, .16], .118, .0145, w, cai=(-sg * .2, 0, -1), curvo=-.16)
        h.bola(P + [0, .004, 0], .0175, w, bronze, "Metal", 12, 8)
        gema(h, P + [sg * .010, .006, .012], [sg, .1, .7], (.0085, .0085), w, bronze, ALMA, aro=.0030)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ ÁGUIA: Águia do Cume
def aguia(b):
    branco, castanho, noz = col("#f2ede0"), col("#6b4a30"), col("#3c2a20")
    ouro, ceu, garra_ = col("#e2ac3c"), col("#3f7fb5"), col("#33302e")
    asas = [castanho, castanho * 1.25, noz * 1.3]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- peito de penas brancas sob arreio dourado
    t.camisa(ceu * .55, folga=.015, manga=1.93, bufa=.010, gola=1.462)
    t.couraca(castanho, folga=.032, quilha=.008, peito=.020, mat="Couro", abdomen=False)
    placa = t.ult
    camadas(t, placa, [(.97, 26), (.87, 26), (.77, 26), (.67, 26), (.57, 28), (.47, 28), (.37, 28)], .074, .052, [branco, branco * .92, branco * .97], forma="pena", ponta=branco * .80, sai=.10, dobra=.0, varia=.08, linhas=5, cols=3, quilha=.24, volta=True, topo=.002)
    t.ult = placa
    for tr in espelho(curva([(.0, 1.170), (.052, 1.215), (.108, 1.290), (.140, 1.380)], 22)):
        risca(t, placa, [tr], ouro, .0095, "Metal", .012)
    for tr in espelho(curva([(.0, 1.170), (.060, 1.150), (.120, 1.140), (.165, 1.140)], 22)):
        risca(t, placa, [tr], ouro, .0075, "Metal", .012)
    c, n, _ = ponto(placa, 1.190, 0.0)
    c = c + n * .016
    for sg in (-1, 1):                                 # broche: águia de asas abertas
        for i, (an, L) in enumerate(((.72, .110), (.98, .112), (1.24, .104), (1.50, .088), (1.78, .066))):
            folha(t, c + [sg * .008, -.003 * i, .001 * i], [sg * math.sin(an), math.cos(an), -.30], n, L, .024, ouro * (1.08 - .07 * i), peito, forma="pena", quilha=.36, linhas=8, cols=5)
    folha(t, c, [0, -1, 0], n, .070, .036, ouro * .9, peito, forma="pena", quilha=.35, linhas=7, cols=5)
    gema(t, c + n * .012, n, (.019, .023), peito, ouro, ALMA, aro=.0056)
    # capa: as asas fechadas, penas longas embaixo
    t.capa(noz, y0=1.365, y1=.40, larga=.40, mat="Pano", longe=.088, fundo=.018, pregas=4)
    pano = t.ult
    for filas, comp, larg, cores, pt in (([(.90, 11)], .270, .096, [noz * 1.2, castanho], noz * .7), ([(.72, 12), (.58, 12)], .210, .084, asas, noz), ([(.45, 12), (.33, 12)], .160, .074, [castanho * 1.3, castanho], branco * .8), ([(.22, 13), (.13, 13), (.045, 13)], .120, .062, [branco, branco * .9], None)):
        camadas(t, pano, filas, comp, larg, cores, forma="pena", ponta=pt, nervo=ouro * .8 if comp > .2 else None, r=.0026, a0=.02, a1=.98, sai=.045, dobra=.004, varia=.08, linhas=7, seed=len(filas) + 3)
        t.ult = pano
    colarinho(t, castanho, ouro, y0=1.452, r=.110)
    t.manto(branco * .9, 1.482, 1.340, folga=.040, pregas=8, fundo=.006, ponta=.030, abre=.045, pele=.088)
    camadas(t, t.ult, [(.93, 28), (.60, 26), (.28, 22)], .098, .050, [branco, branco * .92], forma="pena", ponta=ouro * .9, sai=.20, dobra=-.004, varia=.12, linhas=6, cols=3, quilha=.30, volta=True)
    # ombros: asas que sobem
    S, c0 = ombro_nobre(t, castanho, ouro, None, rr=.168, largo=1.28, laminas=3, sobe=.014, fora=.016, aba=.14, mat="Couro", dentes=.08)
    for s, sg in (("l", 1), ("r", -1)):
        A = wombro(b, s, True)
        o = S(sg, .36, .0, .180)
        n0 = len(t.pecas)
        for fi, (n_, L0, dz, cs) in enumerate(((6, .285, -.012, (noz * 1.3, castanho)), (6, .200, .006, (castanho * 1.3, castanho * 1.1)), (5, .130, .022, (branco, branco * .92)))):
            for k in range(n_):
                u = k / (n_ - 1)
                an = .30 + 1.30 * u                    # leque: da vertical para trás e para fora
                d = [sg * (.74 + .25 * u), math.cos(an) * 1.25 + .05, -math.sin(an) * .95]
                folha(t, o + [sg * .012 * fi, -.012 * u, dz - .050 * u], d, [sg * .9, -.25, .55], L0 * (1 - .34 * u ** 1.5), .050 - .006 * fi, cs[k % 2], A, mat="Pano", forma="pena",
                      nervo=ouro * .85, r=.0030, dobra=-.030, quilha=.20, linhas=9, cols=7, ponta=(noz * .8, branco * .85, ouro)[fi])
        solta_grupos(t, n0, "aguia" + s, 3)
        nn = un(o - c0 * [sg, 1, 1])
        gema(t, o + nn * .018 + [0, 0, .030], nn + [0, 0, .5], (.022, .022), A, ouro, ALMA, aro=.0075)
        for i, psi in enumerate((-.62, -.20, .22, .64)):   # penas brancas caindo no braço
            P = S(sg, 1.36, psi, .186)
            nn = un(P - c0 * [sg, 1, 1])
            folha(t, P, S(sg, 1.8, psi, .20) - P + nn * .02, nn, .105, .052, (branco, branco * .92)[i % 2], b.osso(1, **{"upperarm_" + s: .8, "shoulder_" + s: .2}), mat="Pano", forma="pena", quilha=.22, linhas=7, cols=5, ponta=ouro)

    # --- cauda de penas e pano azul
    p.calca(noz * 1.3, ate=.10, larga=.012)
    p.saia(noz * 1.2, 1.03, .52, .40, TAU - .40, folga=.034, roda=.125, pregas=8, fundo=.012, abre=.12, esp=.008)
    pano = p.ult
    for filas, comp, larg, cores, pt in (([(.90, 22)], .200, .084, asas, noz * .8), ([(.62, 22)], .160, .076, [castanho * 1.3, castanho], branco * .8), ([(.36, 20), (.18, 20)], .120, .066, [branco, branco * .9], ouro * .9)):
        camadas(p, pano, filas, comp, larg, cores, forma="pena", ponta=pt, nervo=ouro * .8, r=.0026, a0=.01, a1=.99, sai=.06, dobra=.004, varia=.08, linhas=8)
        p.ult = pano
    p.saia(ceu, 1.03, .32, -.27, .27, folga=.056, roda=.128, pregas=4, fundo=.007, ponta=.090, cols=27, linhas=26)
    pano = p.ult
    p.vies(ouro, .0090)
    margem(p, pano, 2, branco, .0036)
    for i, (y, w_) in enumerate(((.72, .078), (.685, .066), (.652, .052), (.622, .036))):     # asas bordadas
        for tr in espelho(curva([(.006, y - .040), (w_ * .5, y - .012), (w_, y + .030)], 14)):
            risca(p, pano, [tr], branco, .0054, "Pano", .005)
    marca(p, pano, 0, .500, .026)
    risca(p, pano, [curva([(0, .60), (0, .55), (0, .42)], 10)], branco, .0050, "Pano", .005)
    p.cinto(castanho * .9, None, folga=.066, alt=.042)
    for s in (-1, 1):
        p.cinto(ouro, None, folga=.070, y=1.012 + s * .040, alt=.006, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .088)
    gema(p, c + [0, 0, .008], [0, 0, 1], (.024, .024), w, ouro, ALMA, aro=.0072)
    for an in (-2.2, -1.57, -.95, .95, 1.57, 2.2):     # fivela: a pedra presa nas garras
        d = np.array([math.sin(an), math.cos(an), 0])
        garra(p, c + d * .052 + [0, 0, .004], -d + [0, 0, .55], .052, .0110, w, ouro, cai=(0, 0, -1), curvo=.62, mat="Metal")
    joelheira(p, castanho * 1.1, ouro, .090, .018, 0, folga=.014)

    # --- braço: a asa abre do cotovelo; perna: penas e pé de garra
    g.bracadeira(.16, .95, castanho, "Couro", folga=.028, abre0=.010, nervura=0)
    for q_ in (.24, .90):
        g.bracadeira(q_ - .022, q_ + .022, ouro, "Metal", folga=.034, abre0=0, nervura=0, linhas=4)
    dorso_da_mao(g, castanho, ouro)
    garras_da_mao(g, garra_, .066, .0125, ouro)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        for fi, (L0, cs, pt, dz) in enumerate(((.200, (noz * 1.3, castanho), noz * .8, 0), (.125, (branco, branco * .92), ouro, .012))):
            for k in range(6):
                P = fm(np.array([.20 + .115 * k]), np.array([sg * 2.05]), np.array([.036 + dz]))[0]
                folha(g, P, -ax * (.75 - .06 * k) + np.array([sg * .42, 0, -.95]), [sg, 0, .5], L0 * (1 - .09 * k), .046, cs[k % 2], W, mat="Pano", forma="pena", nervo=ouro * .8, r=.0026, quilha=.22, linhas=8, cols=5, ponta=pt)
        c = fm(np.array([.56]), np.array([sg * 1.35]), np.array([.042]))[0]
        gema(g, c, [sg, .1, .25], (.016, .019), W, ouro, ALMA, aro=.0056)
    f.bota(ouro * .82, alto=.10, tiras=None, rugas=.3, bico=ouro * .95)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for fi, (tt, n_, L, cs, pt) in enumerate(((.38, 14, .125, (castanho, noz * 1.4), noz), (.26, 14, .115, (castanho * 1.3, castanho), branco * .8), (.12, 13, .115, (branco, branco * .92), ouro))):
            for k in range(n_):
                a = TAU * (k + .5 * (fi % 2)) / n_
                P, Q = fm(np.array([tt]), np.array([a]), np.array([.028 + .006 * fi]))[0], fm(np.array([tt]), np.array([a]), np.array([0.0]))[0]
                o = un(P - Q)
                folha(f, P, [o[0] * .24, -1, o[2] * .24], o, L, .056, cs[k % 2], W, mat="Pano", forma="pena", quilha=.24, linhas=7, cols=5, ponta=pt)
        for tt in (.72, .80, .88):                     # canela escamada da ave
            for k in range(5):
                u = (k - 2) * .34
                P = fm(np.array([tt]), np.array([u]), np.array([.026]))[0]
                folha(f, P, [u * .2, -1, .10], [u, .1, 1], .044, .034, ouro, W, forma="pena", quilha=.25, linhas=5, cols=5)
    escarpe(f, ouro * .95, ouro * 1.2, garras=False)
    for s, sg in (("l", 1), ("r", -1)):
        Q = b.S[(b.Sreg == FOOT) & (b.S[:, 0] * sg > 0)]
        cx = Q[Q[:, 2] > .06][:, 0].mean()
        W = b.osso(1, **{"toes_" + s: 1})
        for k in (-1, 0, 1):
            f.bola([cx + k * .046, .046, .112 - .012 * abs(k)], (.024, .024, .034), W, ouro, "Metal", 12, 8)
            garra(f, [cx + k * .046, .050, .130 - .014 * abs(k)], [k * .12, .10, 1], .070, .0150, W, garra_, curvo=.55)

    # --- cocar: bico na testa, penas brancas varridas para trás
    h = Moldes(b)
    w = b.osso(1, head=1)
    na = aro_cabeca(h, castanho, "Couro", 1.742, 1.776)
    a = np.linspace(0, TAU, 73)
    for y in (1.743, 1.777):
        h.tubo(na(a, y, .006), .0052, w, ouro, "Metal", seg=6, tampa=False)
    for sg in (-1, 1):
        n0 = len(h.pecas)
        for fi, (n_, L0, el0, cs, pt) in enumerate(((9, .150, .85, (branco * .92, branco), noz * 1.2), (9, .110, .50, (branco, branco * .95), ouro), (9, .078, .15, (branco, branco * .95), None))):
            for k in range(n_):
                aa = .36 + (3.05 - .36) * (k + .5 * (fi % 2)) / n_
                P = na(aa * sg, 1.766 - .005 * fi, .012 + .006 * fi)
                back = np.array([sg * math.sin(aa + .95), 0, math.cos(aa + .95)])
                out = np.array([sg * math.sin(aa), 0, math.cos(aa)])
                folha(h, P, back + out * .16 + np.array([0, el0 * (1 - .45 * aa / 2.5), 0]), out + [0, .35, 0], L0 * (1 - .20 * aa / 2.5), .040, cs[k % 2], w, mat="Pano", forma="pena", nervo=ouro * .8 if fi < 2 else None, r=.0024,
                      quilha=.24, linhas=8, cols=5, ponta=pt)
        solta_grupos(h, n0, "aguia" + "rl"[sg > 0], 3, livre=.6)
    c = na(0, 1.776, .004)
    h.bola(c + [0, .016, .006], (.050, .036, .036), w, branco, "Pano", 20, 12)                       # cabeça da águia
    P = np.array([c + [0, .018, .030], c + [0, .016, .056], c + [0, .004, .078], c + [0, -.018, .086], c + [0, -.036, .080]])
    h.tubo(curva(P, 14), np.interp(np.linspace(0, 1, 14), [0, .35, .7, 1], [.0250, .0215, .0130, .0016]), w, ouro, "Metal", seg=14, achata=(.86, 1))
    h.bola(c + [0, -.004, .040], (.018, .010, .022), w, ouro * .75, "Metal", 12, 7)
    for sg in (-1, 1):
        h.bola(c + [sg * .029, .020, .032], (.0085, .0075, .0065), w, ALMA, "Brilho", 10, 7)
        folha(h, c + [sg * .012, .030, .040], [sg, .30, -.42], [0, .8, 1], .060, .020, ouro * .9, w, forma="lamina", quilha=.6, linhas=7, cols=5)
        for i, (an, L) in enumerate(((.20, .105), (.55, .095), (.95, .080))):
            folha(h, c + [sg * .016, .034, -.006], [sg * math.sin(an), math.cos(an) * .75, -.85], [sg * .4, .7, .5], L, .034, branco * (1 - .04 * i), w, mat="Pano", forma="pena", quilha=.26, linhas=7, cols=5, ponta=noz * 1.2)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ GOLFINHO: Golfinho da Enseada
def golfinho(b):
    azul, fundo, claro = col("#4f86b8"), col("#24466e"), col("#e4eef4")
    agua, perola, coral = col("#5fd3cf"), col("#f0e6ea"), col("#f08a7c")
    prata = col("#c4d2dc")
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    def onda(x0, x1, y, h_, n):
        x = np.linspace(x0, x1, n * 10 + 1)
        k = (x - x0) / (x1 - x0) * n
        return np.stack([x, y + h_ * np.abs(np.sin(k * math.pi)) ** .7], 1)

    # --- pele lisa: costas azuis, barriga clara
    t.camisa(claro * .92, folga=.016, manga=1.93, bufa=.018, gola=1.462, dobras=1.0)
    t.couraca(azul, folga=.032, quilha=.004, peito=.022, mat="Couro", abdomen=False)
    placa = t.ult
    mancha(t, placa, 0.0, .55, .088, .210, claro, "Couro", .004, n=32)
    for tr in espelho(curva([(.0, 1.080), (.055, 1.120), (.088, 1.220), (.082, 1.330), (.050, 1.400)], 26)):
        risca(t, placa, [tr], prata, .0060, "Metal", .008)
    marca(t, placa, 0, 1.200, .028)
    for i, y in enumerate((1.140, 1.115)):
        risca(t, placa, [onda(-.050 + .010 * i, .050 - .010 * i, y, .010, 4 - i)], azul, .0042, "Couro", .007)
    # capa de água: faixas de onda e um golfinho saltando
    t.capa(fundo, y0=1.350, y1=.30, larga=.38, mat="Pano", longe=.080, fundo=.030)
    pano = t.ult
    for i, (q, cor) in enumerate(((.76, azul), (.85, agua), (.93, claro))):       # ondas na barra
        u = np.linspace(0.0, 1.0, 61)
        k = u * 5 + .5 * i
        topo = q - .030 * np.abs(np.sin(k * math.pi)) ** .6
        Q = topo[None] + (np.full(61, 1.0 if i == 2 else q + .10)[None] - topo[None]) * np.linspace(0, 1, 5)[:, None]
        cola(t, pano, Q, np.broadcast_to(u, Q.shape), cor, "Pano", .004 + .0022 * i)
    cor_g = claro
    listra(t, pano, [(.66, .500), (.57, .405), (.45, .370), (.34, .415), (.27, .505)], .078, cor_g, n=26, e=.006,
           perfil=lambda x: np.interp(x, [0, .07, .13, .30, .55, .82, 1], [.10, .22, .62, 1.0, .82, .30, .16]))
    listra(t, pano, [(.500, .385), (.470, .330), (.425, .305)], .050, cor_g, n=9, e=.0065)
    listra(t, pano, [(.545, .420), (.555, .475), (.530, .520)], .034, cor_g, n=9, e=.0065)
    for d in ((-.060, .010), (.010, .060)):
        listra(t, pano, [(.272, .500), (.272 + d[0] * .6, .505 + d[1] * .6), (.272 + d[0] * 1.3, .505 + d[1])], .034, cor_g, n=8, e=.0065)
    marca(t, pano, 0, 1.225, .034, frente=-1)
    t.vies(agua, .0070, barra=False)
    # gola em ondas com pérolas
    colarinho(t, fundo, prata, y0=1.452, r=.110)
    t.manto(azul, 1.478, 1.325, folga=.040, pregas=9, fundo=.012, ponta=.020, abre=.062, pele=.092)
    manto = t.ult
    G = manto[0]
    vies_frente(t, manto, claro, .0085)
    t.ult = manto
    M_ = [G[-1, j] + [0, -.012, 0] for j in range(0, G.shape[1], 3) if G[-1, j, 2] > -.02]
    perolas(t, M_, .0110, peito, perola, manto)
    F = G[G[..., 2] > 0]
    k = np.argsort(F[:, 0] ** 2 + (F[:, 1] - 1.395) ** 2)[:4]
    c = np.array([0, 1.395, F[k, 2].max() + .010])
    concha(t, c + [0, -.030, .000], [0, 1, .0], [0, .1, 1], .062, peito, coral, perola, prata, fundo=.30)
    gema(t, c + [0, -.026, .016], [0, 0, 1], (.013, .013), peito, prata, ALMA, aro=.0046)
    # ombros: conchas e a barbatana
    S, c0 = ombro_nobre(t, azul, prata, None, rr=.162, largo=1.26, laminas=3, sobe=.012, fora=.014, aba=.12, mat="Couro", dentes=.02)
    for s, sg in (("l", 1), ("r", -1)):
        A = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
        P, Q = S(sg, -.02, 0, .176), S(sg, 1.05, 0, .176)
        nn = un(S(sg, .55, 0, .3) - c0 * [sg, 1, 1])
        concha(t, P + nn * .004, Q - P, nn, .178, A, coral, perola, prata, abre=1.02, fundo=.36, gomos=9)
        gema(t, P + nn * .030 + [0, .004, 0], nn, (.018, .018), A, prata, ALMA, aro=.0060)
        for i, (z, L) in enumerate(((-.030, .165), (-.070, .125))):               # barbatana dorsal
            folha(t, S(sg, .10, 0, .182) + [0, 0, z], [sg * .30, 1, -.55], [sg, -.2, .1], L, .110 - .02 * i, azul * (1 - .15 * i), wombro(b, s, True), mat="Couro", forma="lamina", quilha=.12, linhas=10, cols=7, ponta=fundo, torce=.0, dobra=.0, friso=prata, r=.0036)

    # --- saia em ondas, fios de pérola e concha na cintura
    p.calca(fundo * .9, ate=.10)
    for y1, fol, rod, cor, fs in ((.40, .030, .125, fundo * 1.1, 0), (.56, .048, .105, azul, 0), (.72, .066, .080, agua * .9, 0)):
        for a0, a1 in ((.27, 1.92), (-1.92, -.27)):
            p.saia(cor, 1.03, y1, a0, a1, folga=fol, roda=rod, pregas=6, fundo=.007, cols=43, linhas=20, esp=.008, fase=fs)
            pano = p.ult
            u = np.linspace(0, 1, 61)                  # espuma: barra em ondas
            topo = .90 - .045 * np.abs(np.sin((u * 5 + fs) * math.pi)) ** .6
            Q = topo[None] + (1 - topo[None]) * np.linspace(0, 1, 5)[:, None]
            cola(p, pano, Q, np.broadcast_to(u, Q.shape), claro * (.94 if y1 > .5 else .80), "Pano", .005)
    p.saia(claro, 1.03, .30, -.27, .27, folga=.078, roda=.125, pregas=4, fundo=.006, ponta=.080, cols=27, linhas=26)
    pano = p.ult
    p.vies(azul, .0090)
    margem(p, pano, 2, prata, .0036)
    marca(p, pano, 0, .640, .032, fundo * 1.5, .0048, mat="Pano")
    for i, y in enumerate((.550, .515, .480, .445)):
        w_ = .074 - .006 * i
        risca(p, pano, [onda(-w_, w_, y, .013, 4)], (agua, azul)[i % 2], .0046, "Pano", .005)
    marca(p, pano, 0, .385, .018)
    p.cinto(fundo, None, folga=.074, alt=.036, mat="Pano")
    q = np.linspace(-2.0, 2.0, 57)
    for k in range(2):
        P = p.no_tronco(1.012 + .014 * np.sin(q * 9 + k * math.pi), q, .090 + .006 * np.cos(q * 9 + k * math.pi))
        p.tubo(P, .0095, b.osso(1, hips=1), (claro, prata)[k], "Pano" if k == 0 else "Metal", seg=8)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.000, 0, .100)
    concha(p, c + [0, -.040, .004], [0, 1, 0], [0, 0, 1], .080, w, coral, perola, prata, fundo=.32)
    gema(p, c + [0, -.034, .024], [0, 0, 1], (.017, .017), w, prata, ALMA, aro=.0056)
    for sg in (-1, 1):                                 # fios de pérola em arco
        n0 = len(p.pecas)
        for i, cai in enumerate((.055, .100)):
            u = np.linspace(0, 1, 13)
            a_ = sg * (.22 + 1.05 * u)
            P = p.no_tronco(1.0 - cai * np.sin(u * math.pi), a_, .104 + .030 * np.sin(u * math.pi))
            p.tubo(P, .0026, w, prata, "Metal", seg=5)
            perolas(p, P, .0092 - .001 * i, w, (perola, coral)[i])
        solta(p, n0, "golfinho" + "rl"[sg > 0], P[0] * .5 + P[-1] * .5, P[6], "pende", .8)
    joelheira(p, azul, prata, .088, .012, 0, folga=.014)

    # --- nadadeiras no braço e no calcanhar
    g.bracadeira(.16, .95, azul, "Couro", folga=.028, abre0=.012, nervura=0)
    for q_ in (.20, .90):
        g.bracadeira(q_ - .024, q_ + .024, claro, "Couro", folga=.034, abre0=0, nervura=0, linhas=4)
    dorso_da_mao(g, azul, prata)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        P = fm(np.array([.52]), np.array([sg * 1.75]), np.array([.034]))[0]
        folha(g, P, -ax * .80 + np.array([sg * .80, 0, -.35]), np.array([0, .2, 1]), .150, .120, azul, W, mat="Couro", forma="lamina", quilha=.10, linhas=10, cols=7, ponta=fundo, friso=prata, r=.0036)
        c = fm(np.array([.70]), np.array([sg * 1.35]), np.array([.036]))[0]
        concha(g, c, -ax, [sg, .1, .3], .056, W, coral, perola, prata, fundo=.30, gomos=7)
        gema(g, c + np.array([sg * .012, 0, .004]), [sg, .1, .3], (.010, .010), W, prata, ALMA, aro=.0036)
        a_ = np.arange(15) * TAU / 15
        perolas(g, fm(np.full(15, .255), a_, np.full(15, .038)), .0078, W, perola)
    f.bota(azul * .95, alto=.09, tiras=None, rugas=.3, bico=claro * .95)
    escarpe(f, azul, prata)
    for t0, cor, fol in ((.11, claro, .036), (.17, agua, .033), (.23, azul * .8, .030)):
        f.bracadeira(t0, t0 + .07, cor, "Couro", parte="lowerleg", folga=fol, abre0=.016, nervura=0, linhas=4)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        P = fm(np.array([.60]), np.array([sg * 2.35]), np.array([.020]))[0]
        folha(f, P, [sg * .45, .62, -.85], [sg, 0, .5], .135, .105, azul, W, mat="Couro", forma="lamina", quilha=.10, linhas=9, cols=7, ponta=fundo, friso=prata, r=.0034)
        c = fm(np.array([.42]), np.array([0.0]), np.array([.032]))[0]
        concha(f, c + [0, -.036, 0], [0, 1, .05], [0, .1, 1], .072, W, coral, perola, prata, fundo=.32, gomos=7)
        gema(f, c + [0, -.032, .020], [0, 0, 1], (.012, .012), W, prata, ALMA, aro=.0042)
        a_ = np.arange(17) * TAU / 17
        perolas(f, fm(np.full(17, .31), a_, np.full(17, .036)), .0088, W, perola)

    # --- touca de golfinho: testa redonda, bico, olhos dos lados e a barbatana
    h = Moldes(b)
    w = b.osso(1, head=1)
    no = gorro(h, azul, "Couro", folga=.024)
    V = h.pecas[-1].V
    k = sm((1.800 + .25 * np.clip(.04 - V[:, 2], 0, .3) * -1 - V[:, 1]) / .030)[:, None]               # barra clara
    h.pecas[-1].C = np.asarray(h.pecas[-1].C) * (1 - k * .9) + claro * k * .9
    fc = no([0, .30, 1])
    o = np.array([0, fc[1] + .006, fc[2] - .020])
    h.bola(o + [0, .014, .002], (.078, .050, .052), w, azul, "Couro", 24, 14)                          # melão
    P = np.array([o + [0, -.004, .030], o + [0, -.010, .070], o + [0, -.014, .104], o + [0, -.014, .122]])
    h.tubo(curva(P, 12), np.interp(np.linspace(0, 1, 12), [0, .4, .85, 1], [.036, .023, .017, .007]), w, azul * 1.05, "Couro", seg=16, achata=(1, .62))
    h.tubo(curva(P + [0, -.012, -.006], 12), np.interp(np.linspace(0, 1, 12), [0, .4, .85, 1], [.034, .021, .015, .006]), w, claro, "Couro", seg=16, achata=(1, .50))
    for sg in (-1, 1):
        E = o + [sg * .066, .008, .014]
        h.bola(E, (.0100, .0125, .0125), w, fundo * .25, "Couro", 12, 8)
        h.bola(E + [sg * .006, .004, .006], .0042, w, ALMA, "Brilho", 8, 6)
        h.tubo(curva(np.array([o + [sg * .010, -.014, .116], o + [sg * .024, -.012, .070], o + [sg * .042, -.010, .040], o + [sg * .060, -.002, .022]]), 12), .0022, w, fundo * .6, "Couro", seg=5)   # sorriso
        c = no([sg * 1, -.02, .22], .008)              # concha e coral na têmpora
        concha(h, c + [0, -.020, 0], [sg * .1, 1, -.25], [sg, .1, .25], .046, w, coral, perola, prata, fundo=.30, gomos=7)
        gema(h, c + [sg * .012, -.016, .004], [sg, .1, .25], (.0095, .0095), w, prata, ALMA, aro=.0034)
        n0 = len(h.pecas)
        for i, L in enumerate((.050, .078, .104)):
            Q = c + [sg * .004, -.030, -.020 + .016 * i]
            h.tubo(np.array([Q, Q + [0, -L * .5, 0], Q + [0, -L, 0]]), .0020, w, prata, "Metal", seg=5)
            perolas(h, [Q + [0, -L * k_, 0] for k_ in (.55, .78, 1.0)], .0066, w, (perola, coral)[i % 2])
        solta(h, n0, "golfinho" + "rl"[sg > 0], c + [sg * .004, -.030, -.004], c + [sg * .004, -.125, -.004], "pende", .2)
    P = no([0, 1, -.35], -.010)
    folha(h, P, [0, 1, -.62], [1, 0, 0], .125, .150, azul, w, mat="Couro", forma="lamina", quilha=.06, linhas=11, cols=9, ponta=fundo, torce=.030, esp=.012)
    marca(h, (np.array([[no([x, y, .9], .001) for x in np.linspace(-.5, .5, 13)] for y in np.linspace(1.2, .5, 9)]), np.broadcast_to(w[0], (9, 13, len(b.bones))).copy(), {}, False), 0, no([0, .85, .9])[1], .017, r=.0028, e=.003)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


BICHOS = dict(urso=urso, tigre=tigre, aguia=aguia, golfinho=golfinho)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or BICHOS:
        for peca, m in BICHOS[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
