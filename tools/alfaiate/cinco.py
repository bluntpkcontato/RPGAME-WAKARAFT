"""As cinco armaduras com máscara: Oni Rubro, Lobo Boreal, Médico de Cobre, Oráculo Violeta e
Colosso de Magma. O desenho é o de tools/blender/five_armors.py; aqui a peça é refeita em volta do
corpo (dobra, engorda e emagrece junto), com traço, friso, rebite, pano que mexe e enfeite solto.

    python tools/alfaiate/cinco.py [oni_rubro lobo_boreal medico_cobre oraculo_violeta colosso_magma] [--so=helm]

Regras de arte: rosto coberto e olhos acesos; cada uma tem um material que manda (laca, pelo, cobre,
seda, pedra) e uma luz só."""
from lendarias import *
from bichos import garra, mecha, pelagem_em, rolo_de_pelo, garras_da_mao
from npcs import espinho

MARFIM = col("#ecdcb4")


# ------------------------------------------------------------------ kit
def casco(b, cor, mat="Metal", pescoco=None):
    """cabeça fechada, lisa: a máscara e o chapéu vão por cima"""
    h, w = Moldes(b), b.osso(1, head=1)

    def molda(G, a, q):
        G = G.copy()
        G[..., 2] = na_face(a, G[..., 1])[..., 2]
        return G
    h.torno(list(zip(RAI[::-1], ALT[::-1])), cor, mat, c=(0, 0, CZ), prof=1.10, mexe=molda, vinco=60, cols=52)
    h.torno([(.112, 1.520), (.120, 1.470), (.135, 1.435)], cor * .8 if pescoco is None else pescoco, "Malha", c=(0, 0, -.045), prof=.98, osso={"neck": .6, "chest": .4}, cols=36)
    return h, w


def olhos(h, w, luz, y=1.704, a=.15, larg=.56, alto=.0165, incl=.034, e=.0075):
    for sg in (-1, 1):
        u, q = np.linspace(0, 1, 13)[None, :], np.array([1, .35, -.35, -1])[:, None]
        G = na_face(sg * (a + larg * u), y + incl * u + q * alto * np.sin(np.pi * np.clip(u * .92 + .06, 0, 1)) ** .7, e)
        o = h.grade(G if sg > 0 else G[:, ::-1], np.broadcast_to(w[0], (4, 13, len(h.b.bones))), luz, "Luz", False, esp=.004)
        h._confere(o, (0, y, CZ))


def testa_v(h, w, cor, friso, y0, alto, e, meia=1.40, cai=.034, sobe=.046, r=.0060):
    u, q = np.linspace(-1, 1, 33)[None, :], np.linspace(0, 1, 7)[:, None]
    base_ = y0 - cai * np.exp(-(u / .20) ** 2) + sobe * np.abs(u) ** 1.3
    lamina(h, na_face(u * meia, base_ + alto * (1 - q) * (1 - .45 * np.abs(u)), e + .006 * np.exp(-(u / .15) ** 2)), w, cor, friso, centro=(0, y0, CZ), r=r)




def base5(n, up=(0, 1, 0)):
    n = un(n)
    up = np.asarray(up, float)
    up = un(up - n * up.dot(n))
    return np.stack([np.cross(up, n), up, n], 1)


def rocha(m, c, n, up, pts, alto, W, cor, friso=None, r=.0050, dentro=.62, curvo=0.0, racha=None, luz=None, mat="Metal", topo=None):
    """placa lapidada: contorno, chanfro e miolo erguido. pts no plano (x p/ a esquerda do boneco se n = frente)"""
    ult = getattr(m, "ult", None)
    c, B = np.asarray(c, float), base5(n, up)
    p = np.asarray(pts, float)
    if (p[:, 0] * np.roll(p[:, 1], -1) - np.roll(p[:, 0], -1) * p[:, 1]).sum() < 0:
        p = p[::-1]
    # pontos no meio de cada lado: a placa acompanha a curva do corpo
    p = np.stack([p, (p + np.roll(p, -1, 0)) / 2], 1).reshape(-1, 2)
    g = p.mean(0)

    def em(q, z):
        q = np.asarray(q, float)
        return c + q[..., :1] * B[:, 0] + q[..., 1:2] * B[:, 1] + (z - curvo * (q[..., :1] ** 2))[..., :1] * B[:, 2]
    k = len(p)
    G = np.stack([em(np.repeat((g + (topo if topo is not None else 0))[None], k, 0), alto), em(g + (p - g) * dentro, alto * .92), em(p, 0.0), em(g + (p - g) * .97, -.012)])
    tom = (1 + .16 * np.cos(np.arange(k) * TAU / k * 2 + 1.0))[None, :, None] * np.array([1.18, 1.08, .74, .5])[:, None, None]
    pc = m.grade(G, np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], (4, k, len(m.b.bones))), (np.asarray(cor) * tom * np.ones((4, k, 1))).reshape(-1, 3), mat, True, dentro=False, vinco=13)
    m._confere(pc, c - B[:, 2] * .1)
    pc.eixo = (c, em(p[np.argmax(p[:, 1])], 0.0))
    if friso is not None:
        m.tubo(np.vstack([G[2], G[2, :1]]) + B[:, 2] * .001, r, W, friso, "Metal", seg=6, tampa=False)
    for tr in racha or []:
        tr = np.asarray(tr, float)
        k_ = np.linspace(0, len(tr) - 1, (len(tr) - 1) * 3 + 1)
        xy = np.stack([np.interp(k_, np.arange(len(tr)), tr[:, i]) for i in (0, 1)], 1)
        m.tubo(em(xy, alto * 1.0), np.interp(k_ / k_[-1], [0, .3, 1], [.0045, .0070, .0022]), W, luz, "Luz", seg=6)
    m.ult = ult
    return em


def engrenagem(m, c, n, R, W, cor, luz, dentes=10, up=(0, 1, 0), grosso=None, aro=None):
    """roda dentada com aro, quatro raios e a lente acesa no meio"""
    ult = getattr(m, "ult", None)
    c, B, g = np.asarray(c, float), base5(n, up), grosso or R * .24
    k = dentes * 8
    a = np.arange(k) * TAU / k
    f = np.clip(np.sin(a * dentes) * 2.6, -1, 1)
    ext = R * (.89 + .11 * f)
    an = lambda r, z: c + (np.sin(a) * r)[:, None] * B[:, 0] + (np.cos(a) * r)[:, None] * B[:, 1] + B[:, 2] * z
    G = np.stack([an(R * .60, 0), an(R * .60, g), an(R * .74, g * 1.05), an(ext * .95, g), an(ext, g * .72), an(ext, 0)])
    C = np.asarray(cor) * np.array([.45, .85, 1.12, 1.0, .85, .5])[:, None, None] * np.ones((6, k, 1))
    p = m.grade(G, np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], (6, k, len(m.b.bones))), C.reshape(-1, 3), "Metal", True, dentro=False, vinco=28)
    alvo = p.V[p.T].mean(1)
    nn = np.cross(p.V[p.T[:, 1]] - p.V[p.T[:, 0]], p.V[p.T[:, 2]] - p.V[p.T[:, 0]])
    if (nn @ B[:, 2]).sum() < 0:
        p.T = p.T[:, ::-1]
    m.bola(c, (R * .66, R * .66, g * .45), W, (np.asarray(cor) * .30 if aro is None else aro), "Metal", 20, 6, B)
    for i in range(4):
        d = B[:, 0] * math.sin(TAU * i / 4 + .4) + B[:, 1] * math.cos(TAU * i / 4 + .4)
        m.tubo(np.array([c + d * R * .25, c + d * R * .66]) + B[:, 2] * g * .62, R * .075, W, np.asarray(cor) * .9, "Metal", seg=6)
    gema(m, c + B[:, 2] * g * .45, n, (R * .27, R * .27), W, cor, luz, aro=R * .085, facetas=12)
    m.ult = ult


def faixa_v(t, c, meia, y0, y1, cor, friso, W, folga=.046, bico=.028, canto=.0, abre=.010, r=.0052, rebites=None, laco=None):
    """lâmina do peito ou das costas, em V, com cordões de amarrar"""
    u, q = np.linspace(-1, 1, 21)[None, :], np.linspace(0, 1, 6)[:, None]
    y = y0 + (y1 - y0) * q - bico * (1 - np.abs(u) ** 1.2) + canto * np.abs(u) ** 5 * (1 - q)
    G = t.no_tronco(y, c + u * meia * (1 - .06 * q), folga + abre * q + .010 * (1 - np.abs(u)))
    lamina(t, G, W, cor, friso, centro=(0, (y0 + y1) / 2, -.03), r=r)
    cen = np.array([0, 0, -.03])
    fora_ = lambda P: un((P - cen) * [1, 0, 1])
    if rebites is not None:
        for j in (2, 5, 15, 18):
            t.bola(G[3, j] + fora_(G[3, j]) * .003, .0068, W, rebites, "Metal", 8, 5)
    if laco is not None:
        for j in (8, 10, 12):
            t.tubo(G[1:5, j] + np.array([fora_(P) for P in G[1:5, j]]) * .004, .0042, W, laco, "Pano", seg=5)
    return G


def sode(t, cores, friso, rr=.176, largo=1.02, n=5, ini=.10, fim=2.20, canto=.07, rebites=None, laco=None, ponta=.018):
    """ombreira de lâminas alternadas; devolve S(sg, ph, psi, R)"""
    b = t.b
    c0 = b.at["upperarm.l"] + [.030, .006, -.008]

    def S(sg, ph, psi, R):
        ph, psi, R = np.broadcast_arrays(np.asarray(ph, float), np.asarray(psi, float), np.asarray(R, float))
        return np.stack([sg * (c0[0] + R * np.cos(psi) * np.sin(ph)), c0[1] + R * np.cos(psi) * np.cos(ph), c0[2] + R * 1.04 * np.sin(psi)], -1)
    ed = np.linspace(ini, fim, n + 1)
    for s, sg in (("l", 1), ("r", -1)):
        for i in range(n):
            u, q = np.linspace(-1, 1, 21)[None, :], np.linspace(0, 1, 7)[:, None]
            p0, p1 = ed[i] - (.10 if i else .28), ed[i + 1] + .02
            ph = p0 + (p1 - p0) * q + canto * np.abs(u) ** 4 * q
            R = rr * (1 + .13 * q ** 2) - .005 * i + ponta * np.abs(u) ** 6 * q
            mix = np.interp(i / (n - 1), [0, 1], [.42, .94])
            W = b.osso(1, **{"upperarm_" + s: mix, "shoulder_" + s: (1 - mix) * .7, "chest": (1 - mix) * .3})
            cc = c0 * [sg, 1, 1]
            G = S(sg, ph, u * largo * (1 + .03 * i), R)
            lamina(t, G, W, cores[i % len(cores)], friso, centro=cc, r=.0062)
            if rebites is not None:
                for j in (2, 18):
                    t.bola(G[4, j] + un(G[4, j] - cc) * .003, .0072, W, rebites, "Metal", 8, 5)
            if laco is not None:
                for j in (6, 9, 11, 14):
                    t.tubo(np.array([P + un(P - cc) * .004 for P in G[2:6, j]]), .0044, W, laco, "Pano", seg=5)
    return S, c0


def lamelas(p, c, meia, cores, friso, y0=.985, y1=.60, n=5, folga=.046, abre=.105, bico=.020, canto=.018, rebites=None, laco=None):
    """saiote de lâminas presas metade ao quadril, metade à coxa"""
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        u, q = np.linspace(-1, 1, 15)[None, :], np.linspace(0, 1, 6)[:, None]
        y = y0 + (y1 - y0) * (t0 - .05 * (i > 0) + (t1 - t0 + .05 * (i > 0)) * q) - bico * (1 - np.abs(u) ** 1.5) * q + canto * np.abs(u) ** 5 * (1 - q)
        a = c + u * meia * (1 + .035 * i)
        e = folga + abre * (t0 + (t1 - t0) * q) + .010 * q - .010 * u ** 2 - .006 * i
        G = p.no_tronco(np.maximum(y, .9), a * np.ones_like(y), e)
        G[..., 1] = y
        m = np.interp(i / max(n - 1, 1), [0, 1], [.12, .66]) if abs(math.sin(c)) > .2 else 0
        W = p.b.osso(1, **{"hips": 1 - m, "upperleg_" + ("l" if math.sin(c) > 0 else "r"): m})
        lamina(p, G, W, cores[i % len(cores)], friso, centro=(0, y.mean(), -.03), r=.0054)
        if rebites is not None:
            for j in (2, 12):
                p.bola(G[3, j] + un((G[3, j] - [0, 0, -.03]) * [1, 0, 1]) * .003, .0068, W, rebites, "Metal", 8, 5)
        if laco is not None:
            for j in (6, 8):
                p.tubo(np.array([P + un((P - [0, 0, -.03]) * [1, 0, 1]) * .004 for P in G[1:5, j]]), .0042, W, laco, "Pano", seg=5)


def no_membro(m, parte, t, a, e, s):
    prox = {"lowerarm": "hand", "lowerleg": "foot"}[parte]
    fm = m.membro(parte + "." + s, prox + "." + s, (FORE, HAND) if parte == "lowerarm" else (CALF, FOOT), 0, 1, 0)
    P, C = (fm(np.array([t]), np.array([a]), np.array([x]))[0] for x in (e, e - .05))
    return P, un(P - C), un(m.b.at[prox + "." + s] - m.b.at[parte + "." + s]), m.b.osso(1, **{parte + "_" + s: 1})


def fio_solto(m, P, L, nome, W, fio, enfeite, tipo="Metal", r=.0028, livre=.12):
    """fio pendurado com um enfeite na ponta: enfeite(m, ponto)"""
    n0, P = len(m.pecas), np.asarray(P, float)
    m.tubo(np.array([P, P - [0, L * .5, 0], P - [0, L, 0]]), r, W, fio, tipo, seg=6)
    enfeite(m, P - [0, L, 0])
    solta(m, n0, nome, P, P - [0, L + .03, 0], "pende", livre)


def borla(W, cor, ouro, L=.070):
    """borla de seda: nó de ouro e franja"""
    def faz(m, P):
        m.bola(P, (.013, .012, .013), W, ouro, "Metal", 10, 7)
        for i in range(9):
            a = TAU * i / 9
            d = np.array([math.sin(a), 0, math.cos(a)])
            m.tubo(np.array([P - [0, .008, 0] + d * .006, P - [0, L * .4, 0] + d * .015, P - [0, L * (.9 + .1 * (i % 2)), 0] + d * .013]), [.0055, .0062, .0030], W, np.asarray(cor) * (.85 + .3 * (i % 2)), "Pano", seg=5)
    return faz


def corpo_base(b, malha, bota_, couraca_=None, friso=None, abdomen=True, manga="Malha", quilha=.016):
    t, p, g, f = (Moldes(b) for _ in range(4))
    t.camisa(malha, manga, folga=.013, manga=1.93, bufa=.005, gola=1.462, dobras=.4)
    if couraca_ is not None:
        t.couraca(couraca_, friso=friso, folga=.028, quilha=quilha, peito=.030, abdomen=abdomen)
    p.calca(malha, ate=.10, larga=.004, dobras=.5)
    f.bota(bota_, alto=.12, folga=.014, mat="Couro", rugas=.3)
    return t, p, g, f


# ------------------------------------------------------------------ Oni Rubro
def oni_rubro(b):
    breu, laca, rubro, vivo = col("#1c1416"), col("#2c1d21"), col("#a3161f"), col("#d6303a")
    ouro, seda, luz = col("#cf8a3c"), col("#e9b25a"), col("#ff4a38")
    alterna = [rubro, laca * 1.25]
    t, p, g, f = corpo_base(b, breu, laca, laca * 1.1, ouro, False)
    peito, meio = b.osso(1, chest=1), b.osso(1, chest=.45, spine=.55)
    t.gorjal(rubro, y1=1.422, friso=ouro)
    for c, meia in ((0.0, 1.02), (math.pi, 1.12)):
        for i in range(5):
            y0 = 1.385 - .066 * i
            faixa_v(t, c, meia * (1 - .04 * i), y0, y0 - .070, alterna[i % 2], ouro, peito if i < 3 else meio, folga=.050 - .003 * i, bico=.026, canto=.012, rebites=seda, laco=seda if i not in (1,) or c else None)
    c, n, _ = ponto((t.no_tronco(np.linspace(1.37, 1.24, 9)[:, None] * np.ones((1, 9)), np.linspace(-.3, .3, 9)[None] * np.ones((9, 1)), .062),), 1.305, .5)
    for c_, n_ in ((c, n), (t.no_tronco(1.300, math.pi, .070), np.array([0, 0, -1.0]))):      # brasão: três brasas em roda
        B = base5(n_)
        t.bola(c_, (.058, .058, .016), peito, laca * .8, "Metal", 26, 7, B)
        a = np.linspace(0, TAU, 37)
        t.tubo(c_ + np.outer(np.sin(a), B[:, 0]) * .056 + np.outer(np.cos(a), B[:, 1]) * .056 + B[:, 2] * .006, .0078, peito, ouro, "Metal", seg=7, tampa=False)
        for i in range(3):
            q = np.linspace(0, 1, 9)
            an, ra = TAU * i / 3 + q * 1.55, .026 + .012 * q
            t.tubo(c_ + np.outer(np.sin(an) * ra, B[:, 0]) + np.outer(np.cos(an) * ra, B[:, 1]) + B[:, 2] * .017, .0118 * (1 - q) ** .8 + .0012, peito, luz, "Luz", seg=8)
    S, c0 = sode(t, alterna, ouro, n=5, rebites=seda, laco=seda)
    for s, sg in (("l", 1), ("r", -1)):
        W = b.osso(1, **{"upperarm_" + s: .42, "shoulder_" + s: .41, "chest": .17})
        o = S(sg, .28, 0, .178)
        galho(t, np.array([(0, 0, 0), (.060, .020, 0), (.115, .058, .004), (.140, .112, .008)]) * [sg, 1, 1] + o, .024, .0025, W, ouro * .9, "Metal", ponta=MARFIM)
        t.bola(o, (.030, .024, .030), W, ouro, "Metal", 14, 8)
        for psi in (.72, -.72):
            fio_solto(t, S(sg, 2.10, psi, .196), .030, "oni%d%s" % (psi > 0, s), b.osso(1, **{"upperarm_" + s: .94, "shoulder_" + s: .04, "chest": .02}), seda, borla(b.osso(1, **{"upperarm_" + s: 1}), vivo, ouro, .055), "Pano")

    # saiote: duas abas na frente, duas dos lados, duas atrás
    for c, m_ in ((.50, .44), (-.50, .44), (1.45, .46), (-1.45, .46), (math.pi - .50, .46), (math.pi + .50, .46)):
        lamelas(p, c, m_, alterna, ouro, n=5, y1=.62, rebites=seda, laco=seda)
    p.saia(breu * 1.3, 1.0, .60, -.13, .13, folga=.050, roda=.125, pregas=1, fundo=.002, ponta=.07, cols=11, linhas=16, esp=.008)
    p.vies(ouro, .0070)
    cinturao(p, laca, ouro, luz)
    joelheira(p, rubro, ouro, .104, .034, .050, folga=.012)
    coxote(p, laca * 1.2, ouro, breu)
    for s, sg in (("l", 1), ("r", -1)):
        c = b.at["lowerleg." + s] + [0, .012, .175]
        gema(p, c, [0, .1, 1], (.013, .016), b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5}), ouro, luz, aro=.0050)

    g.bracadeira(.16, .95, laca, "Couro", folga=.026, abre0=.008, nervura=0)
    dorso_da_mao(g, rubro, ouro)
    f.bracadeira(.12, .90, laca * 1.3, parte="lowerleg", folga=.022, abre0=.012, abre1=.008, nervura=0)
    escarpe(f, rubro, ouro)
    for m, parte, ts, fol, meia in ((g, "lowerarm", (.10, .38, .64, .92), .044, 1.10), (f, "lowerleg", (.14, .38, .62, .88), .038, 1.15)):
        prox, regs = ("hand", (FORE, HAND)) if parte == "lowerarm" else ("foot", (CALF, FOOT))
        for s, sg in (("l", 1), ("r", -1)):
            fm, W = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0), b.osso(1, **{parte + "_" + s: 1})
            out = sg * math.pi / 2 if parte == "lowerarm" else 0.0
            for i in range(3):
                u, q = np.linspace(-1, 1, 15)[None, :], np.linspace(0, 1, 6)[:, None]
                tt = ts[i] + (ts[i + 1] + .03 - ts[i]) * q + .05 * (1 - np.abs(u)) * q - .035 * np.abs(u) ** 5 * (1 - q)
                G = fm(np.minimum(tt, .96), out + u * meia, fol + .014 * q ** 2 + .010 * (1 - np.abs(u)) - .003 * i)
                lamina(m, G, W, alterna[i % 2] * (1 if i % 2 else 1.1), ouro, centro=G.mean((0, 1)) - (np.array([sg, 0, 0]) if parte == "lowerarm" else np.array([0, 0, 1.0])) * .1, r=.0054)
                for j in (2, 12):
                    m.bola(G[3, j], .0070, W, seda, "Metal", 8, 5)
    acende(p)

    # elmo: kabuto de gomos, abas de nuca, chifres de marfim e a máscara de presas
    h, w = casco(b, breu)
    alt_ = [2.000, 1.992, 1.965, 1.915, 1.855, 1.800, 1.772]
    rai_ = [.004, .060, .118, .164, .190, .204, .222]
    _, K = h.torno(list(zip(rai_, alt_)), lambda G, a: laca * 1.5 * np.where((np.floor(a * 16 / TAU).astype(int) % 2 == 0)[None, :, None], 1.0, 1.35) * np.ones(G.shape), "Metal", c=(0, 0, CZ), prof=1.10, cols=64, esp=.010, vinco=50)
    for i in range(16):
        h.tubo(K[2:, i * 4] + un((K[-1, i * 4] - [0, 0, CZ]) * [1, 0, 1]) * .002, .0052, w, ouro, "Metal", seg=6)
    h.bola((0, 2.002, CZ), (.030, .018, .030), w, ouro, "Metal", 16, 7)
    h.bola((0, 2.018, CZ), (.014, .012, .014), w, seda, "Metal", 12, 7)
    faixa_ = lambda y, r: np.stack([np.sin(np.linspace(0, TAU, 65)) * r, np.full(65, y), np.cos(np.linspace(0, TAU, 65)) * r * 1.10 + CZ], -1)
    h.torno([(.192, 1.842), (.208, 1.800), (.227, 1.770)], rubro, "Metal", c=(0, 0, CZ), prof=1.10, cols=64, esp=.008, vinco=50)
    h.tubo(faixa_(1.842, .194), .0070, w, ouro, "Metal", seg=7, tampa=False)
    h.tubo(faixa_(1.769, .229), .0085, w, ouro, "Metal", seg=7, tampa=False)
    for i in range(12):
        q = TAU * (i + .5) / 12
        h.bola([math.sin(q) * .213, 1.806, math.cos(q) * .213 * 1.10 + CZ], .0085, w, seda, "Metal", 8, 5)
    for i in range(4):                                # shikoro
        y0, a0 = 1.768 - .060 * i, 1.02 + .05 * i
        _, L = h.torno([(.216 + .010 * i, y0), (.222 + .011 * i, y0 - .034), (.236 + .012 * i, y0 - .070)], alterna[i % 2], "Metal", c=(0, 0, CZ), prof=1.06, a0=a0, a1=TAU - a0, cols=40, vinco=50)
        h.tubo(np.concatenate([L[:, 0], L[-1, 1:-1], L[::-1, -1]]), .0062, w, ouro, "Metal", seg=6)
        for j in range(3, 38, 5):
            d = un((L[3, j] - [0, 0, CZ]) * [1, 0, 1])
            h.tubo(L[2:7, j] + d * .003, .0042, w, seda, "Pano", seg=5)
    for sg in (-1, 1):                               # fukigaeshi: abas viradas ao lado do rosto
        for i, cor in enumerate((rubro, laca * 1.3, rubro)):
            rocha(h, [sg * (.214 + .008 * i), 1.725 - .070 * i, .080 - .012 * i], [sg * .55, 0, 1], [0, 1, 0], [(-.036, .036), (.036, .036), (.042, -.030), (0, -.040), (-.042, -.030)], .014, w, cor, ouro, .0050)
        P = np.array([(0, 0, 0), (.070, .010, .030), (.132, .072, .022), (.158, .165, .002), (.150, .262, -.016)]) * [sg, 1, 1] + [0, 1.812, .205]
        galho(h, P, .027, .0028, w, MARFIM * .78, "Metal", n=20, seg=10, ponta=np.clip(MARFIM * 1.08, 0, 1))
        for q in (.26, .36):
            i = q * 4
            A = curva(P, 41)[int(q * 40)]
            d = un(curva(P, 41)[int(q * 40) + 1] - A)
            h.bola(A, (.0265, .0265, .0070), w, ouro, "Metal", 14, 5, base5(d, (0, .2, 1)))
        fio_solto(h, na_face(1.02 * sg, 1.500, .052), .030, "onielmo" + "rl"[sg > 0], w, seda, borla(w, vivo, ouro, .070), "Pano", .0050)
    n0 = len(h.pecas)
    h.bola((0, 1.826, .206), (.046, .046, .018), w, laca, "Metal", 24, 7)
    a = np.linspace(0, TAU, 33)
    h.tubo(np.stack([np.sin(a) * .045, 1.826 + np.cos(a) * .045, np.full(33, .213)], -1), .0075, w, ouro, "Metal", seg=7, tampa=False)
    gema(h, (0, 1.826, .220), [0, .1, 1], (.018, .024), w, ouro, luz, aro=.0060)
    olhos(h, w, luz, y=1.694, incl=.044, alto=.0190)
    for sg in (-1, 1):                               # sobrancelha de fogo
        for i, (x, L, el) in enumerate(((.16, .110, .50), (.42, .115, .72), (.68, .100, .95))):
            folha(h, na_face(x * sg, 1.716 + .016 * i, .016), [sg * math.cos(el), math.sin(el), -.10], fora(x * sg), L, .036, (vivo, rubro, vivo)[i], w, forma="lamina", friso=ouro, r=.0036, quilha=.35, linhas=8, cols=5)
    # menpo: focinho largo, bigode de ouro, boca aberta com dentes
    u, q = np.linspace(-1, 1, 25)[None, :], np.linspace(0, 1, 9)[:, None]
    y = 1.666 - .070 * q - .018 * np.abs(u) ** 2 * (1 - q) + .022 * np.abs(u) ** 2 * q
    G = na_face(u * .86, y, .018 + .034 * np.exp(-(u / .42) ** 2) * np.sin(np.pi * (.25 + .6 * q)))
    lamina(h, G, w, rubro, ouro, centro=(0, 1.62, CZ), r=.0060)
    u, q = np.linspace(-1, 1, 21)[None, :], np.linspace(0, 1, 7)[:, None]
    G = na_face(u * .74, 1.556 - .062 * q + .034 * np.abs(u) ** 2, .020 + .030 * np.exp(-(u / .45) ** 2) * (1 - .5 * q))
    lamina(h, G, w, rubro * .9, ouro, centro=(0, 1.53, CZ), r=.0060)
    h.bola(na_face(0, 1.660, .046), (.030, .022, .026), w, vivo, "Metal", 14, 9)
    for sg in (-1, 1):
        h.bola(na_face(.09 * sg, 1.652, .058), (.0075, .0060, .0060), w, breu * .4, "Metal", 8, 6)
        h.tubo(curva([na_face(.10 * sg, 1.632, .060), na_face(.36 * sg, 1.626, .046), na_face(.62 * sg, 1.640, .034), na_face(.80 * sg, 1.676, .030)], 16), np.linspace(.0080, .0020, 16), w, ouro, "Metal", seg=7)
        for k in range(4):
            x = (.055 + .110 * k) * sg
            L = .021 - .002 * k
            garra(h, na_face(x, 1.598 + .004 * k, .042 - .006 * k), [0, -1, 0], L, .0080, w, MARFIM, cai=(0, -1, .1), curvo=.1)
            garra(h, na_face(x + .05 * sg, 1.552 + .006 * k, .042 - .006 * k), [0, 1, 0], L * .9, .0075, w, MARFIM, cai=(0, 1, .1), curvo=.1)
        garra(h, na_face(.47 * sg, 1.548, .034), [sg * .45, .80, .35], .088, .0165, w, MARFIM, cai=(-sg * .35, 1, .1), curvo=.45)
    G = na_face(np.linspace(-.62, .62, 15)[None], 1.602 - .058 * np.linspace(0, 1, 4)[:, None], .016)
    h._confere(h.grade(G, np.broadcast_to(w[0], (4, 15, len(b.bones))), breu * .35, "Metal", False, esp=.004), (0, 1.57, CZ))
    acende(h, n0)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Lobo Boreal
def lobo_boreal(b):
    noite, aco, claro, neve = col("#1a2740"), col("#4f6f93"), col("#9dbad2"), col("#eef6fb")
    prata, sombra, luz = col("#7f97b2"), col("#a9c3d8"), col("#46e6ff")
    pelo = [neve * .97, sombra, claro * 1.08]
    t, p, g, f = corpo_base(b, noite * .8, noite * 1.2, aco * .72, prata, True)
    peito = b.osso(1, chest=1)
    t.gorjal(aco, y1=1.422, friso=prata)
    placa = t.ult

    # peito: correias cruzadas com a bússola do norte e placas em gota
    couro = col("#3a4a66")
    for sg in (-1, 1):
        t.faixa([(1.40, .62 * sg), (1.27, .20 * sg), (1.17, -.16 * sg), (1.06, -.62 * sg)], .034, couro, folga=.054, friso=prata)
        for y, a, L, la in ((1.255, .74, .190, .078), (1.205, 1.12, .165, .068)):
            c = t.no_tronco(y + L * .40, a * sg, .056)
            folha(t, c, [sg * .06, -1, .02], [math.sin(a * sg), 0, math.cos(a)], L, la, aco * 1.15, peito, forma="cristal", friso=prata, r=.0052, quilha=.30, linhas=10, cols=7, ponta=claro)
    c = t.no_tronco(1.222, 0.0, .078)
    a = np.linspace(0, TAU, 49)
    for R, r_ in ((.066, .0100), (.050, .0040)):
        t.tubo(c + np.stack([np.sin(a) * R, np.cos(a) * R, 0 * a], -1), r_, peito, prata * 1.15, "Metal", seg=8, tampa=False)
    estrela(t, c + [0, 0, .006], [0, 0, 1], .066, peito, neve, 8)
    gema(t, c + [0, 0, .014], [0, 0, 1], (.016, .020), peito, prata, luz, aro=.0055)

    # ombros: aço com caninos e, por cima, a pele do lobo
    S, c0 = ombro_nobre(t, aco, prata, noite * 1.7, rr=.182, largo=1.26, laminas=3, dentes=.06)
    for s, sg in (("l", 1), ("r", -1)):
        W, cc = b.osso(1, **{"upperarm_" + s: .55, "shoulder_" + s: .33, "chest": .12}), c0 * [sg, 1, 1]
        for psi, L in ((-.55, .110), (0, .145), (.55, .110)):
            o = S(sg, .92, psi, .194)
            d = un(o - cc) + [0, .55, 0]
            garra(t, o, d, L, .021, W, neve * .92, cai=(0, 1, 0), curvo=.30, mat="Metal")
            t.bola(o, (.026, .026, .026), W, prata, "Metal", 12, 7)
    t.manto(sombra * .55, y0=1.485, y1=1.315, folga=.046, abre=.022, pregas=0, fundo=0, pele=.074)
    pele = t.ult
    pelagem_em(t, pele, [(.93, 46), (.70, 46), (.46, 42), (.20, 36)], .112, .046, pelo, ponta=neve, volta=True, sai=.12)
    # costas: pele que desce até o meio das costas e as garras em volta da pedra
    u, q = np.linspace(-1, 1, 21)[None, :], np.linspace(0, 1, 12)[:, None]
    y = 1.385 - (.100 - .030 * np.abs(u)) * q
    G = t.no_tronco(y, math.pi + u * (.92 - .30 * q), .066)
    G = G[:, ::1]
    lamina(t, G, peito, sombra * .55, None, centro=(0, 1.3, -.03), esp=.010)
    t.ult = (G, np.broadcast_to(peito[0], G.shape[:2] + (len(b.bones),)), {}, False)
    pelagem_em(t, t.ult, [(.96, 14), (.50, 15), (.04, 15)], .100, .050, pelo, ponta=neve, sai=.18, seed=6)
    c = t.no_tronco(1.125, math.pi, .070)
    t.bola(c, (.052, .052, .020), peito, noite * 1.5, "Metal", 22, 7)
    gema(t, c - [0, 0, .010], [0, 0, -1], (.024, .028), peito, prata, luz, aro=.0080)
    for sg in (-1, 1):
        garra(t, c + [sg * .070, .062, -.004], [sg * .35, -1, -.10], .135, .0150, peito, neve * .94, cai=(-sg, -.1, 0), curvo=.50, mat="Metal")

    # quadril: pele por cima do cinto, três dentes de aço e o rabo
    for c_, m_, y1 in ((1.05, .60, .66), (-1.05, .60, .66), (math.pi - .55, .52, .70), (math.pi + .55, .52, .70)):
        lamelas(p, c_, m_, [aco * .8, noite * 1.7, aco], prata, n=3, y1=y1, abre=.090, bico=.050, canto=0)
    for a_, y1, la, cor in ((.40, .56, .22, aco * 1.05), (-.40, .56, .22, aco * 1.05), (0, .50, .20, noite * 1.8)):
        p.saia(cor, 1.0, y1 + .08, a_ - la, a_ + la, folga=.058 + .010 * (a_ == 0), roda=.105, pregas=1, fundo=.002, ponta=.13, cols=11, linhas=16, esp=.009, mat="Metal")
        pn = p.ult
        p.vies(prata, .0072, "Metal")
        margem(p, pn, 2, prata * .75, .0032)
    cinturao(p, noite * 1.5, prata, luz)
    p.saia(sombra * .5, .982, .905, .16, TAU - .16, folga=.074, roda=.050, pregas=0, fundo=0, cols=60, linhas=6, esp=.010)
    pelagem_em(p, p.ult, [(.92, 40), (.50, 40), (.10, 38)], .098, .044, pelo, ponta=neve, sai=.20, seed=4)
    w = b.osso(1, hips=1)
    n0 = len(p.pecas)
    P0 = p.no_tronco(.955, math.pi, .085)
    P = curva([P0, P0 + [.010, -.10, -.075], P0 + [.022, -.23, -.095], P0 + [.030, -.37, -.060]], 15)
    r_ = .030 + .034 * np.sin(np.linspace(.15, 2.9, 15)) ** 1.0
    p.tubo(P, r_ * .8, w, sombra * .7, "Pano", seg=10)
    rng = np.random.default_rng(2)
    for i in range(14):
        for k in range(9):
            q_ = TAU * (k + .5 * (i % 2)) / 9
            d = np.array([math.sin(q_), .0, math.cos(q_)])
            ax = un(P[min(i + 1, 14)] - P[max(i - 1, 0)])
            mecha(p, P[i] + d * r_[i] * .62, ax + d * .42, d, .085 * (.8 + .4 * rng.random()), .040, pelo[(i + k) % 3], w, neve if i > 9 else claro)
    solta(p, n0, "loborabo", P[0], P[-1], "pende", .30)
    joelheira(p, aco, prata, .104, .034, .050, folga=.012)
    coxote(p, noite * 1.5, prata, noite)
    for s, sg in (("l", 1), ("r", -1)):
        gema(p, b.at["lowerleg." + s] + [0, .012, .175], [0, .1, 1], (.013, .016), b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5}), prata, luz, aro=.0050)

    g.bracadeira(.16, .95, noite * 1.3, "Couro", folga=.026, abre0=.006, nervura=0)
    manopla(g, aco, prata, noite * 1.2, .10, 0, True)
    rolo_de_pelo(g, "lowerarm", "hand", (FORE, HAND), "lowerarm", .14, .044, pelo, comp=.105, n=17, larg=.046, filas=3, ponta=neve)
    garras_da_mao(g, neve * .95, .062, .0115, prata)
    f.bracadeira(.12, .90, noite * 1.5, parte="lowerleg", folga=.022, abre0=.010, abre1=.008, nervura=0)
    caneleira(f, aco, prata, .16, .92, .06, .034)
    escarpe(f, aco * 1.1, prata, False)
    rolo_de_pelo(f, "lowerleg", "foot", (CALF, FOOT), "lowerleg", .14, .044, pelo, comp=.110, n=19, larg=.050, filas=3, ponta=neve)
    for s, sg in (("l", 1), ("r", -1)):
        P, n, ax, W = no_membro(f, "lowerleg", .42, 0.0, .060, s)
        folha(f, P, ax, n, .150, .050, claro, W, forma="cristal", friso=prata, r=.0042, quilha=.4)
        gema(f, P + n * .008, n, (.013, .017), W, prata, luz, aro=.0050)
        Sf = b.S[(b.Sreg == FOOT) & (b.S[:, 0] * sg > 0) & (b.S[:, 2] > .06)]
        for k in (-1, 0, 1):
            garra(f, [Sf[:, 0].mean() + k * .046, .048, .118 - .012 * abs(k)], [k * .12, .10, 1], .072, .0165, b.osso(1, **{"toes_" + s: 1}), neve * .95, cai=(0, -1, 0), curvo=.55, mat="Metal")
    acende(t), acende(p), acende(f)

    # elmo: a cabeça do lobo
    h, w = casco(b, noite * 1.25)
    for x in (0, .95, -.95, 1.9, -1.9, math.pi):       # chapas do crânio
        u, q = np.linspace(-1, 1, 9)[None, :], np.linspace(0, 1, 11)[:, None]
        y = np.interp(q ** .8, [0, .35, 1], [1.968, 1.925, 1.775])
        lamina(h, na_face(x + .44 * u, y - .010 * (1 - np.abs(u)) * q, .008 + .008 * (1 - np.abs(u))), w, aco * (1.0 if abs(x) < 1 else .8), prata, centro=(0, 1.75, CZ), r=.0046, esp=.006)
    n0 = len(h.pecas)
    olhos(h, w, luz, y=1.700, a=.20, larg=.50, incl=.050, alto=.0185, e=.012)
    # focinho: seções que avançam e afinam
    k = np.linspace(0, 1, 9)
    a = np.arange(20) * TAU / 20
    hw, hh = np.interp(k, [0, .35, .8, 1], [.088, .060, .043, .030]), np.interp(k, [0, .35, .8, 1], [.064, .046, .033, .024])
    cy, cz = np.interp(k, [0, .4, 1], [1.668, 1.652, 1.634]), np.interp(k, [0, 1], [.125, .292])
    sup = lambda x, e: np.sign(x) * np.abs(x) ** e
    G = np.stack([hw[:, None] * sup(np.sin(a), .75), cy[:, None] + hh[:, None] * sup(np.cos(a), .75), np.repeat(cz[:, None], 20, 1)], -1)
    C = (aco * 1.1 * (1 - k)[:, None, None] + claro * k[:, None, None]) * (.80 + .30 * np.cos(a))[None, :, None]
    pc = h.grade(G, np.broadcast_to(w[0], (9, 20, len(b.bones))), C.reshape(-1, 3), "Metal", True, dentro=False, vinco=24)
    h._confere(pc, (0, 1.655, .18))
    h.bola((0, 1.648, .296), (.026, .019, .018), w, noite * .5, "Metal", 14, 9)
    folha(h, na_face(0, 1.752, .016), [0, -.62, 1], [0, 1, .62], .128, .046, claro * 1.1, w, dobra=-.10, forma="lamina", friso=prata, r=.0042, quilha=.45, linhas=9, cols=7, ponta=neve)
    for sg in (-1, 1):
        h.tubo(curva([(sg * .020, 1.624, .294), (sg * .046, 1.618, .240), (sg * .070, 1.628, .185), (sg * .090, 1.640, .140)], 12), .0045, w, noite * .5, "Metal", seg=6)
        garra(h, (sg * .031, 1.626, .268), [sg * .06, -1, .12], .060, .0115, w, neve, cai=(0, 0, -1), curvo=.25)
        for i, (x, z) in enumerate(((.048, .236), (.058, .210), (.068, .184))):
            garra(h, (sg * x, 1.626, z), [sg * .08, -1, 0], .026, .0070, w, neve, curvo=.1)
        # bochecha e sobrancelha: chapas que correm para trás
        for i, (x, y_, L, el, cor) in enumerate(((.34, 1.672, .150, -.06, claro), (.36, 1.640, .150, -.38, aco * 1.2), (.40, 1.606, .125, -.72, claro * .85))):
            folha(h, na_face(x * sg, y_, .020), [sg * math.cos(el), math.sin(el), -.55], fora(x * sg * 1.6), L, .050, cor, w, forma="lamina", friso=prata, r=.0038, quilha=.30, linhas=9, cols=7, ponta=neve)
        folha(h, na_face(.10 * sg, 1.728, .026), [sg * .86, .50, -.34], fora(.45 * sg, .3), .165, .062, claro, w, forma="lamina", friso=prata, r=.0046, quilha=.35, linhas=10, cols=7, ponta=neve)
        # orelha: concha de aço, forro de noite e tufo
        o = na_face(.78 * sg, 1.862, .002)
        d = np.array([sg * .34, 1, -.06])
        folha(h, o, d, [sg * .30, 0, 1], .220, .112, aco * 1.15, w, forma="lamina", friso=prata, r=.0056, quilha=-.26, linhas=11, cols=9, ponta=claro)
        folha(h, o + [0, .018, .010], d, [sg * .30, 0, 1], .155, .060, noite * 1.5, w, forma="lamina", quilha=-.20, linhas=8, cols=5)
        folha(h, o + [0, .010, -.008], d, [-sg * .30, 0, -1], .212, .108, aco * .9, w, forma="lamina", quilha=.10, linhas=9, cols=7)
        for i in range(4):
            mecha(h, o + [sg * (-.022 + .015 * i), .012, .016], d + [sg * (-.2 + .13 * i), 0, .1], [0, 0, 1], .075, .020, neve, w)
    testa_v(h, w, aco, prata, 1.775, .070, .014, 1.10)
    gema(h, na_face(0, 1.822, .034), [0, .2, 1], (.018, .028), w, prata, luz, aro=.0065)
    acende(h, n0)
    # juba: gola do rosto e nuca
    rng = np.random.default_rng(5)
    for f_, (y0, a0, n_, L) in enumerate(((1.900, 1.75, 15, .115), (1.835, 1.55, 20, .120), (1.760, 1.12, 26, .120), (1.690, 1.08, 28, .125), (1.620, 1.02, 30, .125), (1.555, .92, 32, .105))):
        for i in range(n_):
            a_ = a0 + (TAU - 2 * a0) * (i + .5 * (f_ % 2)) / (n_ - .5)
            n = fora(a_)
            lado = abs(math.cos(a_ / 2))
            mecha(h, na_face(a_, y0 + .010 * rng.random(), (.026, .024, .018, .018, .022, .026)[f_]), [n[0] * .42, -1, n[2] * .42 - .10 * lado], n, L * (.8 + .4 * rng.random()), .046, pelo[(i + f_) % 3] * (.92 + .12 * rng.random()), w, neve)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Médico de Cobre
def medico_cobre(b):
    couro, breu, cobre, latao = col("#4a2c1c"), col("#20262a"), col("#a8602c"), col("#d8b46a")
    fumo, verde, luz = col("#2e3a3a"), col("#1f7a48"), col("#a6ff4a")
    t, p, g, f = corpo_base(b, col("#241c1a"), couro * .9)
    peito = b.osso(1, chest=1)
    t.couraca(couro * 1.15, friso=cobre, folga=.026, quilha=.006, peito=.022, abdomen=False, mat="Couro")
    colete = t.ult
    colarinho(t, cobre * .9, latao, y0=1.430, y1=1.512, r=.112)
    for x in (.062, -.062):                           # abotoamento duplo e pesponto
        risca(t, colete, [[(x * 1.45, 1.06), (x * 1.45, 1.225)]], latao * .7, .0030)
        for i in range(4):
            c = t.no_tronco(1.060 + .050 * i, math.asin(np.clip(x / .20, -1, 1)), .036)
            t.bola(c, (.0115, .0115, .0080), peito if i > 1 else b.osso(1, spine=.7, chest=.3), latao, "Metal", 12, 7)
    for sg in (-1, 1):                                # lapelas
        u, q = np.linspace(0, 1, 9)[None, :], np.linspace(0, 1, 13)[:, None]
        y = 1.415 - .185 * q + .030 * u * (1 - q)
        an = sg * (.13 + .02 * (1 - q) + u * (.62 * (1 - q) ** .75 + .02) + .20 * (1 - q) - .10 * q)
        lamina(t, t.no_tronco(y, an, .046 + .010 * u * (1 - u) * 4), peito, fumo, cobre, centro=(0, 1.3, -.03), r=.0062, mat="Couro")
        t.faixa([(1.395, .95 * sg), (1.27, .98 * sg), (1.12, 1.05 * sg)], .026, couro * .6, folga=.036)
        t.caixa(t.no_tronco(1.225, .97 * sg, .046), (.018, .016, .008), peito, latao, "Metal", base5([math.sin(.97 * sg), 0, math.cos(.97)]), .4)
    engrenagem(t, t.no_tronco(1.225, 0, .052), [0, .02, 1], .068, peito, latao, luz, 12)

    # ombros: cobre rebitado e a engrenagem
    S, c0 = ombro_nobre(t, cobre, latao * .9, couro * 1.2, rr=.164, largo=1.24, laminas=3, aba=.10, dentes=0)
    for s, sg in (("l", 1), ("r", -1)):
        W, cc = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), c0 * [sg, 1, 1]
        o = S(sg, .98, .44, .186)
        engrenagem(t, o, un(o - cc) + [0, 0, .6], .078, W, latao, luz, 12)
        o = S(sg, .60, -.30, .180)
        engrenagem(t, o, un(o - cc), .046, W, cobre * 1.2, luz, 9)

    def frasco(m, c, L, r, W, cor, tampa=latao, ac="Luz"):
        c = np.asarray(c, float)
        m.tubo(np.array([c, c + [0, L * .12, 0], c + [0, L * .70, 0], c + [0, L * .80, 0]]), [r * .80, r, r, r * .5], W, cor, ac, seg=12)
        m.tubo(np.array([c + [0, L * .78, 0], c + [0, L * .86, 0], c + [0, L * .87, 0], c + [0, L, 0]]), [r * .62, r * .62, r * .82, r * .78], W, tampa, "Metal", seg=12)
        for y in (.04, .66):
            a_ = np.linspace(0, TAU, 21)
            m.tubo(c + np.stack([np.sin(a_) * r * 1.03, np.full(21, L * y), np.cos(a_) * r * 1.03], -1), r * .13, W, cobre, "Metal", seg=6, tampa=False)
    # costas: dois tanques, manômetro, mangueiras até o ombro e a haste de frascos
    dorso = t.no_tronco(1.225, math.pi, .036)
    t.caixa(dorso, (.150, .135, .018), peito, couro * .8, "Couro", None, .35)
    for sg in (-1, 1):
        x, z = sg * .082, dorso[2] - .066
        t.tubo(np.array([(x, 1.070, z), (x, 1.085, z), (x, 1.100, z), (x, 1.345, z), (x, 1.375, z), (x, 1.392, z)]), [.030, .050, .056, .056, .044, .020], peito, verde * 1.15, "Metal", seg=20)
        for y, r_ in ((1.092, .0585), (1.150, .0595), (1.300, .0595), (1.352, .056)):
            t.tubo(np.array([(x, y - .012, z), (x, y + .012, z)]), r_, peito, cobre, "Metal", seg=20)
        t.tubo(np.array([(x, 1.165, z - .050), (x, 1.285, z - .050)]), .0125, peito, luz, "Luz", seg=8)      # visor do nível
        t.tubo(np.array([(x, 1.388, z), (x, 1.408, z)]), .017, peito, latao, "Metal", seg=10)
        t.tubo(curva([(x, 1.405, z), (x * 1.25, 1.462, z + .010), (sg * .165, 1.480, -.140), (sg * .205, 1.452, -.060), (sg * .215, 1.420, .000)], 20), .0125, peito, couro * .8, "Couro", seg=9)
        for q in (.25, .5, .75):
            P = curva([(x, 1.405, z), (x * 1.25, 1.462, z + .010), (sg * .165, 1.480, -.140), (sg * .205, 1.452, -.060), (sg * .215, 1.420, .000)], 41)
            i = int(q * 40)
            t.tubo(P[[i - 1, i + 1]], .0165, peito, latao, "Metal", seg=9)
    for sg in (-1, 1):                                # frascos altos atrás dos ombros
        P = np.array([sg * .168, 1.345, dorso[2] - .050])
        t.tubo(np.array([P + [-sg * .060, -.030, -.010], P + [0, -.012, 0]]), .0110, peito, latao, "Metal", seg=8)
        frasco(t, P, .205, .030, peito, luz)
    engrenagem(t, dorso - [0, -.015, .088], [0, 0, -1], .050, peito, latao, luz, 10)

    # casaco: abas pretas com viés de cobre, abertas na frente e atrás
    for a0, a1, y1, fs in ((.30, 1.00, .40, 0), (-1.00, -.30, .40, 0), (.94, 1.72, .46, .3), (-1.72, -.94, .46, .3), (1.80, 3.06, .34, .5), (-3.06, -1.80, .34, .5)):
        p.saia(fumo if a1 - a0 < 1 else breu * 1.15, 1.0, y1 + .09, a0, a1, folga=.046 + .008 * (abs(a0 + a1) < 1.6), roda=.120, pregas=3, fundo=.007, ponta=.09, cols=17, linhas=20, esp=.008, fase=fs, mat="Couro")
        pn = p.ult
        p.vies(cobre, .0092, "Couro")
        margem(p, pn, 2, cobre * .7, .0032, "Couro")
        if a1 < 1.1 and a0 > -1.1:
            for k in (.22, .40, .58):
                P = pn[0][int(k * 19), 13 if a0 < 0 else 3]
                k0 = len(p.pecas)
                p.bola(P + un([P[0], 0, P[2] + .03]) * .008, (.0095, .0095, .0095), b.osso(1, hips=1), latao, "Metal", 10, 6)
                gruda(p.pecas[k0:], pn)
    p.saia(couro * 1.1, 1.0, .56, -.20, .20, folga=.062, roda=.105, pregas=1, fundo=.002, ponta=.11, cols=13, linhas=17, esp=.009, mat="Couro")
    pn = p.ult
    p.vies(cobre, .0085, "Metal")
    margem(p, pn, 2, latao * .7, .0030)
    p.cinto(couro * .8, None, folga=.060, alt=.036)
    for s_ in (-1, 1):
        p.cinto(cobre, None, folga=.063, y=1.012 + s_ * .038, alt=.0070, mat="Metal")
    w = b.osso(1, hips=1)
    engrenagem(p, p.no_tronco(1.012, 0, .076), [0, 0, 1], .050, w, latao, luz, 10)
    for sg in (-1, 1):
        p.bolsa(1.42 * sg, couro * 1.3, y=.955, tam=(.044, .050, .028), folga=.062)
        for i, (a_, cor) in enumerate(((.44, luz), (.68, verde * 1.6), (.92, luz * .9))):      # frascos pendurados no cinto
            P = p.no_tronco(.985, a_ * sg, .088)
            n0 = len(p.pecas)
            p.tubo(np.array([P, P - [0, .018, 0]]), .0040, w, latao, "Metal", seg=6)
            frasco(p, P - [0, .108, 0], .092, .0175, w, cor)
            solta(p, n0, "cobre%d%s" % (i, "rl"[sg > 0]), P, P - [0, .110, 0], "pende", .10)
    joelheira(p, cobre, latao, .096, .026, .0, folga=.010)

    g.bracadeira(.14, .95, couro, "Couro", folga=.028, abre0=.014, nervura=0, friso=cobre)
    dorso_da_mao(g, cobre, latao)
    f.bracadeira(.10, .50, couro * 1.2, "Couro", parte="lowerleg", folga=.026, abre0=.014, abre1=.0, nervura=0, friso=cobre)
    escarpe(f, cobre, latao)
    for m, parte, t0, t1, meia in ((g, "lowerarm", .06, .86, .80), (f, "lowerleg", .10, .84, .72)):
        prox, regs = ("hand", (FORE, HAND)) if parte == "lowerarm" else ("foot", (CALF, FOOT))
        for s, sg in (("l", 1), ("r", -1)):
            fm, W = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0), b.osso(1, **{parte + "_" + s: 1})
            out = sg * math.pi / 2 if parte == "lowerarm" else 0.0
            u, q = np.linspace(-1, 1, 13)[None, :], np.linspace(0, 1, 11)[:, None]
            larg = np.interp(q, [0, .30, 1], [.30, 1, .22])
            G = fm(t0 + (t1 - t0) * q, out + u * meia * larg, .042 + .012 * (1 - np.abs(u)))
            lamina(m, G, W, cobre, latao, centro=G.mean((0, 1)) - (np.array([sg, 0, 0]) if parte == "lowerarm" else np.array([0, 0, 1.0])) * .1, r=.0056)
            P, n, ax, W = no_membro(m, parte, .42, out, .058, s)
            engrenagem(m, P, n, .054, W, latao, luz, 10)
            for q_ in (.60, .78):
                m.tubo(fm(np.full(25, q_), np.linspace(0, TAU, 25), np.full(25, .032)), .0100, W, couro * .55, "Couro", seg=7, tampa=False)
                P, n, ax, W = no_membro(m, parte, q_, out + 1.15, .040, s)
                m.caixa(P, (.014, .013, .007), W, latao, "Metal", base5(n), .4)

    # máscara de bico, óculos de lente verde e cartola
    h, w = casco(b, couro * .55, "Couro", couro * .5)
    for y in (1.590, 1.700):                          # correias da máscara
        a = np.linspace(.35, TAU - .35, 61)
        for d in (-.010, 0, .010):
            h.tubo(na_face(a, y + d, .006), .0075, w, cobre * .75, "Couro", seg=6)
        for x in (1.20, -1.20, 2.3, -2.3):
            h.caixa(na_face(x, y, .016), (.018, .020, .007), w, latao, "Metal", base5(fora(x)), .4)
    a_ = np.linspace(-1.15, 1.15, 21)[None, :]
    q = np.linspace(0, 1, 9)[:, None]
    lamina(h, na_face(a_, 1.745 - .205 * q + .030 * np.abs(a_) * q, .010 + .010 * np.exp(-(a_ / .4) ** 2)), w, couro * 1.35, cobre, centro=(0, 1.65, CZ), r=.0060, mat="Couro")
    for x in np.linspace(-1.0, 1.0, 7):
        h.bola(na_face(x, 1.560 + .026 * abs(x), .024), .0068, w, latao, "Metal", 8, 5)
    n0 = len(h.pecas)
    for sg in (-1, 1):
        o, n = na_face(.44 * sg, 1.690, .022), un([sg * .30, .02, 1])
        B = base5(n)
        a = np.linspace(0, TAU, 37)
        aro = lambda R, z: o + np.outer(np.sin(a), B[:, 0]) * R + np.outer(np.cos(a), B[:, 1]) * R + B[:, 2] * z
        h.tubo(np.array([o - n * .020, o + n * .030]), .054, w, cobre * .8, "Metal", seg=28)
        h.tubo(aro(.055, .030), .0090, w, latao, "Metal", seg=9, tampa=False)
        h.tubo(aro(.043, .034), .0060, w, cobre, "Metal", seg=8, tampa=False)
        lente = h.bola(o + n * .030, (.040, .040, .014), w, luz, "Luz", 22, 8, B)
        k = np.clip(((lente.V - o) @ B[:, 1] / .040) * .5 + .5, 0, 1)[:, None]
        lente.C = np.clip(luz * (.55 + .55 * k) + .25 * k ** 4, 0, 1)
        for i in range(8):
            h.bola(o + B[:, 0] * math.sin(TAU * i / 8) * .055 + B[:, 1] * math.cos(TAU * i / 8) * .055 + n * .038, .0052, w, cobre * .6, "Metal", 7, 5)
        engrenagem(h, na_face(1.02 * sg, 1.628, .018), fora(1.02 * sg), .038, w, latao, luz, 9)
        h.tubo(curva([na_face(.86 * sg, 1.615, .022), na_face(.70 * sg, 1.560, .040), na_face(.42 * sg, 1.545, .042)], 12), .0100, w, couro * .7, "Couro", seg=8)
    k = np.linspace(0, 1, 15)                         # bico: curva para baixo, couro e ponta de ferro
    eixo = curva([(0, 1.652, .150), (0, 1.640, .225), (0, 1.602, .300), (0, 1.530, .352), (0, 1.462, .366)], 15)
    raio = np.interp(k, [0, .2, .55, .85, 1], [.070, .062, .043, .020, .003])
    bico = h.tubo(eixo, raio, w, cobre * 1.05, "Metal", seg=18, achata=(1, 1.05))
    kk = np.concatenate([np.repeat(k, 18), [0, 1]])[:, None]
    bico.C = np.where(kk > .70, breu * 1.6, cobre * (1.12 - .35 * kk))
    for i in (3, 6, 10):
        d = un(eixo[i + 1] - eixo[i - 1])
        B = base5(d, (0, 1, .3))
        a = np.linspace(0, TAU, 29)
        h.tubo(eixo[i] + np.outer(np.sin(a), B[:, 0]) * raio[i] * 1.03 + np.outer(np.cos(a), B[:, 1]) * raio[i] * 1.05, .0055, w, latao, "Metal", seg=7, tampa=False)
        for j in range(-2, 3):
            if i < 10:
                h.bola(eixo[i] + (B[:, 0] * math.sin(j * .75) + B[:, 1] * math.cos(j * .75)) * raio[i] * 1.10 + d * .012, .0046, w, latao, "Metal", 7, 5)
    for sg in (-1, 1):
        h.tubo(curva([(sg * .060, 1.628, .165), (sg * .052, 1.612, .235), (sg * .032, 1.570, .300), (sg * .008, 1.505, .345)], 14), .0036, w, breu * .6, "Metal", seg=5)
        for i in range(3):
            h.bola((sg * (.057 - .008 * i), 1.652 - .010 * i, .205 + .024 * i), .0052, w, breu * .3, "Metal", 7, 5)
    # cartola
    pr = 1.10
    h.torno([(.004, 2.030), (.120, 2.030), (.202, 2.026), (.206, 2.010), (.196, 1.930), (.187, 1.850), (.188, 1.785)], fumo * .95, "Couro", c=(0, 0, CZ), prof=pr, cols=56, esp=.008, vinco=40, liso=3)
    h.torno([(.186, 1.800), (.225, 1.780), (.270, 1.776), (.312, 1.790)], fumo, "Couro", c=(0, 0, CZ), prof=1.02, cols=64, esp=.012, vinco=60)
    a = np.linspace(0, TAU, 73)
    volta = lambda y, r_, pf=pr: np.stack([np.sin(a) * r_, np.full(73, y), np.cos(a) * r_ * pf + CZ], -1)
    h.tubo(volta(1.794, .314, 1.02), .0095, w, cobre, "Metal", seg=8, tampa=False)
    h.tubo(volta(2.022, .207), .0085, w, cobre, "Metal", seg=8, tampa=False)
    h.torno([(.1915, 1.870), (.1925, 1.830), (.1925, 1.796)], cobre, "Couro", c=(0, 0, CZ), prof=pr, cols=56, esp=.007)
    for y in (1.872, 1.797):
        h.tubo(volta(y, .195), .0052, w, latao, "Metal", seg=7, tampa=False)
    c = np.array([0, 1.838, .196 * pr + CZ + .004])
    engrenagem(h, c, [0, 0, 1], .062, w, latao, luz, 12)
    engrenagem(h, c + [.078, .036, -.018], [.35, 0, 1], .034, w, cobre * 1.2, luz, 9)
    for i, (x, L, el) in enumerate(((1.05, .200, 1.25), (1.18, .230, 1.00), (1.32, .190, .75))):      # penas no lado da cartola
        o = np.array([math.sin(x) * .197, 1.835, math.cos(x) * .197 * pr + CZ])
        n0_ = len(h.pecas)
        folha(h, o, [math.cos(el) * .55, math.sin(el), -math.cos(el)], [1, 0, .3], L, .044, (verde, breu * 1.6, verde * 1.3)[i], w, mat="Pano", forma="pena", nervo=latao, r=.0030, quilha=.2, linhas=11, cols=7, ponta=(luz * .7, cobre, luz * .8)[i], dobra=.02)
        solta_grupos(h, n0_, "cobrepena%d" % i, 1)
    frasco(h, (-.202, 1.800, .040), .090, .0150, w, luz)
    acende(h, n0), acende(t), acende(p), acende(g), acende(f)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Oráculo Violeta
def oraculo_violeta(b):
    noite, roxo, violeta, lilas = col("#1d1440"), col("#33206e"), col("#5a34b4"), col("#9a78ea")
    ouro, claro, luz = col("#c58f42"), col("#f0d79a"), col("#f08cff")
    t, p, g, f = corpo_base(b, noite, noite * 1.6, manga="Pano")
    peito = b.osso(1, chest=1)
    t.couraca(roxo * .85, friso=ouro, folga=.026, quilha=.008, peito=.026, abdomen=False, mat="Pano")
    veste = t.ult
    colarinho(t, roxo, ouro, y0=1.430, y1=1.515, r=.112)

    def astro(m, c, n, R, W, longo=1.55, g_=.17):
        """estrela de quatro pontas com a pedra no meio"""
        B = base5(n)
        for i in range(8):
            a = TAU * i / 8
            L = R * (longo if i % 4 == 0 else .92 if i % 2 == 0 else .42)
            folha(m, c, B[:, 0] * math.sin(a) + B[:, 1] * math.cos(a) - B[:, 2] * .06, n, L, R * .30, claro if i % 2 == 0 else ouro, W, forma="lamina", quilha=.5, linhas=6, cols=5)
        gema(m, np.asarray(c) + B[:, 2] * R * .10, n, (R * g_, R * g_ * 1.5), W, ouro, luz, aro=R * .055)

    # peito: duas asas de seda dura, a estrela e as correntes
    for sg in (-1, 1):
        for pts, cor, e in (([(.018, 1.400), (.150, 1.385), (.178, 1.300), (.060, 1.105), (.012, 1.160)], violeta, .052), ([(.028, 1.372), (.122, 1.358), (.142, 1.300), (.055, 1.160), (.026, 1.190)], lilas * .72, .064)):
            pts = np.array(pts)
            g_ = pts.mean(0)
            k = np.linspace(0, 1, 5)[:, None]
            v = np.linspace(0, len(pts), 41)[:-1]
            borda = np.stack([np.interp(v, np.arange(len(pts) + 1), np.append(pts[:, i], pts[0, i])) for i in (0, 1)], 1)
            Q = g_ + (borda[None] - g_) * (1 - k[:, :, None] * .96)
            Q = Q[::-1]
            rr_ = t.b.tronco(Q[..., 1], np.zeros(Q.shape[:2]))[0]
            an = np.arcsin(np.clip(Q[..., 0] / (rr_ + .05), -.95, .95)) * sg
            G = t.no_tronco(Q[..., 1], an, e + .010 * k[::-1][:, :])
            pc = t.grade(G, np.broadcast_to(peito[0], (5, 40, len(b.bones))), cor, "Metal", True, esp=.006, vinco=26)
            t._confere(pc, (0, 1.28, -.05))
            t.tubo(np.vstack([G[-1], G[-1, :1]]), .0062 if e < .06 else .0038, peito, ouro, "Metal", seg=6, tampa=False)
    c = t.no_tronco(1.262, 0, .078)
    astro(t, c, [0, 0, 1], .078, peito, 1.45, .20)
    for y, L in ((1.330, .0), (1.300, .030)):         # correntes do ombro à estrela
        for sg in (-1, 1):
            P = curva([t.no_tronco(y + .045, 1.02 * sg, .070), t.no_tronco(y - .035 - L * .5, .62 * sg, .080), t.no_tronco(1.262 - L, .10 * sg, .084)], 22)
            t.tubo(P, .0030, peito, claro, "Metal", seg=5)
            for i in range(1, 21, 2):
                t.bola(P[i], .0056, peito, claro if i % 4 == 1 else ouro, "Metal", 7, 5)

    # ombros: cristais em leque sobre a casca
    S, c0 = ombro_nobre(t, roxo * 1.15, ouro, violeta, rr=.160, largo=1.20, laminas=2, dentes=.07, fim=2.0)
    for s, sg in (("l", 1), ("r", -1)):
        W, A, cc = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), wombro(b, s, True), c0 * [sg, 1, 1]
        for i, (el, L, la) in enumerate(((1.05, .210, .078), (.62, .235, .084), (.18, .215, .078), (-.26, .170, .066))):
            for z_, k_ in ((.030, 1), (-.055, .86)):
                o = np.array([sg * (.232 + .012 * i), 1.432 - .040 * i, z_])
                folha(t, o, [sg * math.cos(el), math.sin(el), -.10], [sg * -.10, .25, 1 if z_ > 0 else -1], L * k_, la, (violeta, lilas * .8, violeta * 1.1, roxo * 1.4)[i], W, forma="cristal", friso=ouro, r=.0046, quilha=.34, linhas=10, cols=7, ponta=lilas)
        o = S(sg, .82, .42, .196)
        astro(t, o, un(o - cc) + [0, 0, .8], .046, W, 1.35, .22)
        for i, psi in enumerate((.10, -.45)):
            fio_solto(t, S(sg, 1.90, psi, .188), .045 + .012 * i, "violeta%d%s" % (i, s), b.osso(1, **{"upperarm_" + s: .8, "shoulder_" + s: .14, "chest": .06}), claro, lambda m, P, W=b.osso(1, **{"upperarm_" + s: 1}): estrela(m, P - [0, .010, 0], [sg, 0, .3], .024, W, claro, 8))

    # costas: astrolábio de ouro que gira em volta da pedra
    c = t.no_tronco(1.235, math.pi, .072)
    a = np.linspace(0, TAU, 61)
    for R, r_, z in ((.150, .0082, 0), (.132, .0036, -.004), (.074, .0052, -.008)):
        t.tubo(c + np.stack([np.sin(a) * R, np.cos(a) * R, 0 * a + z], -1), r_, peito, ouro if R != .132 else claro, "Metal", seg=8, tampa=False)
    for i in range(24):
        d = np.array([math.sin(TAU * i / 24), math.cos(TAU * i / 24), 0])
        t.tubo(np.array([c + d * .133, c + d * .150]), .0030 if i % 3 else .0055, peito, claro, "Metal", seg=5)
    for i in range(8):
        d = np.array([math.sin(TAU * i / 8), math.cos(TAU * i / 8), 0])
        folha(t, c - [0, 0, .010] + d * .030, d, [0, 0, -1], .165 if i % 2 == 0 else .100, .030, claro if i % 2 == 0 else ouro, peito, forma="lamina", quilha=.5, linhas=8, cols=5)
    gema(t, c - [0, 0, .020], [0, 0, -1], (.034, .034), peito, ouro, luz, aro=.0090)
    q = np.linspace(-1.9, 1.3, 25)                    # lua crescente presa ao aro
    for i, x in enumerate((.9, -2.2, 2.6)):
        t.bola(c + [math.sin(x) * .141, math.cos(x) * .141, -.006], (.013, .013, .013), peito, (luz, lilas, claro)[i], ("Luz", "Metal", "Metal")[i], 12, 8)

    # saia longa: quatro panos na frente, dois atrás, bordados de estrela
    p.saia(noite * 1.3, 1.0, .40, .10, TAU - .10, folga=.032, roda=.090, pregas=13, fundo=.014, cols=72, linhas=18, esp=.007)
    p.vies(ouro * .7, .0060)
    for a0, a1, y1, cor, fo in ((.62, 1.45, .32, violeta, .046), (-1.45, -.62, .32, violeta, .046), (.12, .78, .25, roxo * 1.25, .062), (-.78, -.12, .25, roxo * 1.25, .062),
                                (1.50, 2.30, .34, roxo * 1.2, .050), (-2.30, -1.50, .34, roxo * 1.2, .050), (2.24, 3.08, .25, violeta * .9, .058), (-3.08, -2.24, .25, violeta * .9, .058)):
        p.saia(cor, 1.0, y1 + .08, a0, a1, folga=fo, roda=.125, pregas=2.5, fundo=.008, ponta=.10, cols=17, linhas=24, esp=.008)
        pn = p.ult
        p.vies(ouro, .0092)
        margem(p, pn, 2, claro * .8, .0034)
        G = pn[0]
        j = 8
        for i, R in ((17, .040), (11, .020), (7, .013)):
            n = normals_grade(G)[i, j]
            k0 = len(p.pecas)
            if R > .03:
                astro(p, G[i, j] + n * .008, n, R, b.osso(1, hips=1), 1.5, .20)
            else:
                estrela(p, G[i, j] + n * .008, n, R, b.osso(1, hips=1), claro, 8)
            gruda(p.pecas[k0:], pn)
    for sg in (-1, 1):                                # laço de seda caído do cinto
        p.saia(lilas * .8, .985, .80, .30 * sg - .13, .30 * sg + .13, folga=.080, roda=.05, pregas=1.5, fundo=.006, ponta=.05, cols=9, linhas=9, esp=.007)
        p.vies(ouro, .0056)
    p.saia(noite * 1.5, 1.0, .70, -.15, .15, folga=.082, roda=.080, pregas=1, fundo=.002, ponta=.10, cols=11, linhas=14, esp=.008)
    pn = p.ult
    p.vies(ouro, .0078)
    gema(p, pn[0][7, 5] + [0, 0, .010], [0, 0, 1], (.015, .022), b.osso(1, hips=1), ouro, luz, aro=.0058)
    cinturao(p, noite * 1.6, ouro, luz)

    g.bracadeira(.12, .95, roxo, "Couro", folga=.026, abre0=.026, nervura=0, friso=ouro)
    dorso_da_mao(g, violeta, ouro)
    f.bracadeira(.12, .90, roxo * 1.1, "Couro", parte="lowerleg", folga=.024, abre0=.018, abre1=.006, nervura=0, friso=ouro)
    escarpe(f, violeta, ouro)
    for s, sg in (("l", 1), ("r", -1)):
        P, n, ax, W = no_membro(g, "lowerarm", .52, sg * math.pi / 2, .050, s)
        for i, (an, L) in enumerate(((0, .200), (.42, .160), (-.42, .160))):
            folha(g, P - n * .006 * i, -ax * math.cos(an) + np.array([sg * .10, 0, math.sin(an)]), n, L, .062, (violeta, lilas * .8, lilas * .8)[i], W, forma="cristal", friso=ouro, r=.0042, quilha=.32, linhas=9, cols=7, ponta=lilas)
        astro(g, P + n * .014, n, .042, W, 1.5, .22)
        P, n, ax, W = no_membro(f, "lowerleg", .34, 0.0, .052, s)
        folha(f, P - ax * .03, ax, n, .235, .070, violeta, W, forma="cristal", friso=ouro, r=.0044, quilha=.32, linhas=10, cols=7, ponta=lilas)
        astro(f, P + n * .012, n, .044, W, 1.5, .22)

    # chapéu de aba larga e ponta caída, véu e olhos acesos
    h, w = casco(b, noite * .9, "Pano")
    n0 = len(h.pecas)
    olhos(h, w, luz, y=1.690, a=.17, larg=.52, incl=.040, alto=.0200)
    perfil = [(.004, 2.250), (.016, 2.205), (.034, 2.150), (.060, 2.080), (.092, 2.005), (.128, 1.925), (.164, 1.850), (.188, 1.800), (.215, 1.778), (.270, 1.766), (.345, 1.752)]

    def cai(G, a_, q):
        G = G.copy()
        y = G[..., 1].copy()
        k = np.clip((y - 1.86) / .39, 0, 1)
        G[..., 0] -= .185 * k ** 2.2
        G[..., 2] -= .060 * k ** 1.5
        G[..., 1] -= .150 * k ** 3.2
        G[..., 1] += .012 * np.sin(a_ * 2 + .5) * np.clip((1.80 - y) / .05, 0, 1) + .006 * np.sin(y * 70 + a_) * bell(y, 2.0, .10)
        r = 1 + .035 * np.sin(y * 58) * bell(y, 1.98, .10)
        cx = -.185 * k ** 2.2
        G[..., 0] = cx + (G[..., 0] - cx) * r
        return G
    _, H = h.torno(perfil, lambda G, a_: violeta * (1.05 + .22 * np.cos(a_ * 9))[None, :, None] * np.interp(np.linspace(0, 1, G.shape[0]), [0, .5, .72, 1], [1.05, 1.0, .72, .95])[:, None, None] * np.ones(G.shape), "Pano", c=(0, 0, CZ), prof=1.08, cols=60, esp=.009, vinco=70, mexe=cai)
    h.tubo(np.vstack([H[-1], H[-1, :1]]), .0110, w, ouro, "Metal", seg=8, tampa=False)
    n_ = H.shape[0]
    for i, r_ in ((n_ - 5, .0040),):
        h.tubo(np.vstack([H[i], H[i, :1]]) + [0, .006, 0], r_, w, claro, "Metal", seg=6, tampa=False)
    a = np.linspace(0, TAU, 61)
    h.torno([(.1660, 1.862), (.1800, 1.832), (.1930, 1.803)], ouro, "Metal", c=(0, 0, CZ), prof=1.08, cols=56, esp=.007)
    for y, r_ in ((1.864, .168), (1.802, .197)):
        h.tubo(np.stack([np.sin(a) * r_, np.full(61, y), np.cos(a) * r_ * 1.08 + CZ], -1), .0058, w, claro, "Metal", seg=7, tampa=False)
    o = H[0].mean(0)
    folha(h, o + [.020, .004, .004], [-.62, -1, 0], [0, 0, 1], .085, .030, ouro, w, forma="cristal", quilha=.6, linhas=7, cols=5)
    folha(h, o + [.020, .004, -.004], [-.62, -1, 0], [0, 0, -1], .085, .030, ouro, w, forma="cristal", quilha=.6, linhas=7, cols=5)
    astro(h, np.array([0, 1.836, .1840 * 1.08 + CZ + .016]), [0, .30, 1], .060, w, 1.4, .22)
    rng = np.random.default_rng(8)
    for i in range(16):                               # constelação bordada no cone
        r0, j0 = int(rng.integers(8, n_ - 16)), int(rng.integers(0, 60))
        P = H[r0, j0]
        n = un(P - [H[r0, :, 0].mean(), P[1] - .02, H[r0, :, 2].mean()])
        estrela(h, P + n * .004, n, (.017, .011)[i % 2], w, claro, 8 if i % 2 == 0 else 4)
    for sg in (-1, 1):
        for x, L, k in ((1.45, .150, 0), (1.95, .120, 1), (1.02, .105, 2)):
            j = int(round((x * sg % TAU) / TAU * 60)) % 60
            fio_solto(h, H[-1, j] - [0, .006, 0], L, "violetaelmo%d%s" % (k, "rl"[sg > 0]), w, claro, lambda m, P: (estrela(m, P - [0, .012, 0], [0, 0, 1], .030, w, claro, 8), estrela(m, P - [0, .012, 0], [0, 0, -1], .030, w, claro, 8), m.bola(P - [0, .012, 0], (.0085, .012, .0085), w, luz, "Luz", 8, 6)))
        # abas de seda dura ao lado do rosto
        for a0, a1, y0, y1, cor, e in ((.88, 1.62, 1.775, 1.480, violeta, .022), (1.02, 1.48, 1.735, 1.530, lilas * .75, .033)):
            u, q = np.linspace(-1, 1, 11)[None, :], np.linspace(0, 1, 13)[:, None]
            larg = np.interp(q, [0, .35, .75, 1], [.72, 1, 1.05, .10])
            G = na_face(sg * ((a0 + a1) / 2 + u * (a1 - a0) / 2 * larg), y0 + (y1 - y0) * q, e + .022 * q ** 2 + .008 * (1 - np.abs(u)))
            lamina(h, G, w, cor, ouro, centro=(0, 1.62, CZ), r=.0056 if e < .03 else .0036)
    u, q = np.linspace(-1, 1, 25)[None, :], np.linspace(0, 1, 11)[:, None]      # véu da nuca
    G = na_face(math.pi + u * 1.35, 1.775 - (.330 - .070 * np.abs(u)) * q, .016 + .050 * q ** 1.5 + .006 * np.sin(u * 16) * q)
    lamina(h, G, w, roxo * 1.1, ouro, centro=(0, 1.62, CZ), r=.0062, mat="Pano")
    c = na_face(math.pi, 1.640, .046)
    estrela(h, c, [0, 0, -1], .070, w, claro, 8)
    gema(h, c - [0, 0, .010], [0, 0, -1], (.018, .024), w, ouro, luz, aro=.0060)
    # véu da boca: losango lapidado sobre seda
    u, q = np.linspace(-1, 1, 25)[None, :], np.linspace(0, 1, 9)[:, None]
    G = na_face(u * .92, 1.660 - .010 * np.cos(u * 3) - (.150 - .050 * np.abs(u)) * q, .012 + .010 * q + .004 * np.sin(u * 14) * q)
    lamina(h, G, w, roxo, ouro, centro=(0, 1.6, CZ), r=.0046, mat="Pano")
    rocha(h, na_face(0, 1.594, .026), [0, -.05, 1], [0, 1, 0], [(0, .058), (.060, .004), (0, -.070), (-.060, .004)], .026, w, noite * 2.0, ouro, .0056, dentro=.35)
    folha(h, na_face(0, 1.735, .010), [0, -1, .06], [0, 0, 1], .080, .026, claro, w, forma="cristal", quilha=.5, linhas=7, cols=5)
    acende(h, n0), acende(t), acende(p), acende(g), acende(f)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Colosso de Magma
def colosso_magma(b):
    breu, pedra, quente, ferro = col("#1d1719"), col("#40343a"), col("#603a3b"), col("#a34a2a")
    luz, miolo = col("#ff5a26"), col("#ffcf4a")
    tons = [pedra, quente, pedra * 1.25]
    t, p, g, f = corpo_base(b, breu, pedra * .8, pedra * .9, ferro, False)
    peito, meio = b.osso(1, chest=1), b.osso(1, chest=.4, spine=.6)
    t.gorjal(quente, y1=1.422, friso=ferro)
    acha = lambda y, a, e: (t.no_tronco(y, a, e), np.array([math.sin(a), 0, math.cos(a)]))

    # peito: placas de pedra em volta da cratera
    for sg in (-1, 1):
        for i, (y, a_, w_, h_, W) in enumerate(((1.352, .52, .098, .060, peito), (1.262, .72, .098, .062, peito), (1.168, .58, .090, .056, meio), (1.088, .46, .078, .046, meio))):
            c, n = acha(y, a_ * sg, .046)
            x = sg * 1.0
            pts = np.array([(-.90 * w_, .55 * h_), (.15 * w_, h_), (w_, .62 * h_), (.80 * w_, -.45 * h_), (.10 * w_, -h_), (-.85 * w_, -.50 * h_)]) * [x, 1]
            r_ = [np.array([(.55 * w_, .55 * h_), (.20 * w_, .10 * h_), (.38 * w_, -.05 * h_), (.05 * w_, -.60 * h_)]) * [x, 1]] if i in (1, 2) else None
            rocha(t, c, n, [0, 1, 0], pts, .026, W, tons[i % 3], ferro, .0052, curvo=2.2, racha=r_, luz=luz)
    c = t.no_tronco(1.262, 0, .070)
    a = np.linspace(0, TAU, 49)
    aro = lambda R, z: c + np.stack([np.sin(a) * R, np.cos(a) * R, 0 * a + z], -1)
    t.tubo(np.array([c - [0, 0, .030], c + [0, 0, .006]]), .092, peito, breu * 1.2, "Metal", seg=32)
    t.tubo(aro(.090, .010), .0165, peito, ferro, "Metal", seg=10, tampa=False)
    for i in range(12):
        d = np.array([math.sin(TAU * i / 12), math.cos(TAU * i / 12), 0])
        t.bola(c + d * .090 + [0, 0, .024], .0068, peito, ferro * 1.5, "Metal", 8, 5)
    lava = t.bola(c + [0, 0, .008], (.074, .074, .024), peito, luz, "Luz", 28, 9)
    r_ = np.linalg.norm((lava.V - c)[:, :2], axis=1)[:, None] / .074
    lava.C = np.clip(miolo * (1 - r_) ** .8 + luz * r_ ** .7, 0, 1)
    t.tubo(aro(.049, .028), .0080, peito, ferro * .8, "Metal", seg=8, tampa=False)
    for i in range(6):                                # grelha partida sobre a lava
        d = np.array([math.sin(TAU * i / 6 + .3), math.cos(TAU * i / 6 + .3), 0])
        t.tubo(np.array([c + d * .050 + [0, 0, .028], c + d * .084 + [0, 0, .016]]), .0052, peito, breu * 1.5, "Metal", seg=6)
    t.bola(c + [0, 0, .030], (.030, .030, .016), peito, miolo, "Luz", 14, 7)

    # ombros: dois blocos rachados e a serra de obsidiana
    S, c0 = ombro_nobre(t, pedra, ferro, None, rr=.156, largo=1.22, laminas=3, dentes=.05, aba=.12)
    for s, sg in (("l", 1), ("r", -1)):
        W, A, cc = b.osso(1, **{"upperarm_" + s: .46, "shoulder_" + s: .38, "chest": .16}), wombro(b, s), c0 * [sg, 1, 1]
        for i, (ph, psi, R, k) in enumerate(((.86, .34, .182, 1.0), (1.52, .30, .188, .92), (.92, -.55, .180, .86), (1.52, -.58, .184, .80))):
            o = S(sg, ph, psi, R)
            n = un(un(o - cc) + [0, 0, .35 if psi > 0 else -.35])
            pts = np.array([(-.092, .030), (-.040, .072), (.050, .066), (.092, .010), (.050, -.062), (-.050, -.066)]) * k
            r_ = [np.array([(.030, .055), (-.022, .014), (.012, .000), (-.030, -.052)]) * k * [sg, 1]]
            rocha(t, o, n, [0, 1, 0], pts, .036 * k, W, tons[(i + 1) % 3], ferro, .0060, curvo=1.6, racha=r_, luz=luz)
        for i, (x, z, L, r) in enumerate(((.205, -.010, .175, .036), (.262, -.030, .230, .042), (.318, -.020, .190, .038), (.245, -.092, .170, .034), (.312, -.085, .140, .030))):
            o = np.array([sg * x, 1.462 - .55 * (x - .205), z])
            d = np.array([sg * (.18 + 1.6 * (x - .205)), 1, -.12])
            espinho(t, o - un(d) * .03, un(d) * L, r, A, breu * 1.5, (sg * .02, 0, -.02))
            t.tubo(np.array([o + un(d) * L * .10 + [0, 0, r * .92], o + un(d) * L * .34 + [sg * .010, 0, r * .70], o + un(d) * L * .55 + [sg * .002, 0, r * .52]]), [.0050, .0046, .0014], A, luz, "Luz", seg=5)
    # costas: espinha de pedra com a brasa escorrendo
    for i in range(5):
        y = 1.375 - .072 * i
        c = t.no_tronco(y, math.pi, .046)
        W = peito if i < 3 else meio
        rocha(t, c, [0, 0, -1], [0, 1, 0], np.array([(-.048, .010), (0, .042), (.048, .010), (.034, -.032), (-.034, -.032)]) * (1.15 - .08 * i), .030, W, tons[i % 3], ferro, .0048)
        espinho(t, c - [0, .004, .018], [0, .040, -.105 + .012 * i], .026 - .002 * i, W, breu * 1.5, (0, .03, 0))
        for sg in (-1, 1):
            c, n = acha(y - .012, math.pi - sg * (.52 - .03 * i), .040)
            w_ = .088 - .006 * i
            rocha(t, c, n, [0, 1, 0], np.array([(-.9, .030 / w_), (-.1, .042 / w_), (.95, .022 / w_), (.80, -.026 / w_), (-.75, -.036 / w_)]) * w_ * [sg * -1, 1], .020, W, tons[(i + 1) % 3], ferro, .0044, curvo=2.0,
                  racha=[np.array([(-.60 * w_, .004), (-.10 * w_, .014), (.10 * w_, -.012), (.62 * w_, .006)]) * [sg * -1, 1]] if i < 4 else None, luz=luz)

    # quadril: escamas de rocha
    p.saia(breu * 1.2, 1.0, .70, .05, TAU - .05, folga=.030, roda=.070, pregas=6, fundo=.004, cols=60, linhas=9, esp=.007, mat="Malha")
    for sg in (-1, 1):
        for j, a_ in enumerate((.44, 1.18, 1.92, 2.68)):
            for i in range(3):
                y = .930 - .090 * i - .012 * (j % 2)
                P = p.no_tronco(max(y, .9), a_ * sg, .056 + .026 * i)
                P[1] = y
                n = un([math.sin(a_ * sg), -.12, math.cos(a_)])
                m_ = (.15, .38, .60)[i] if j < 3 else .3 * (.15, .38, .60)[i] / .6
                W = b.osso(1, **{"hips": 1 - m_, "upperleg_" + ("l" if sg > 0 else "r"): m_})
                rocha(p, P, n, [0, 1, 0], np.array([(-.074, .040), (0, .058), (.074, .040), (.066, -.030), (0, -.066), (-.066, -.030)]) * (1 - .05 * i), .024, W, tons[(i + j) % 3], ferro, .0050, curvo=1.8,
                      racha=[np.array([(.040, .026), (-.004, .006), (.016, -.008), (-.018, -.040)]) * [sg, 1]] if (i + j) % 2 == 0 else None, luz=luz)
    p.saia(breu * 1.4, 1.0, .66, -.17, .17, folga=.078, roda=.080, pregas=1, fundo=.002, ponta=.10, cols=11, linhas=14, esp=.009)
    pn = p.ult
    p.vies(ferro, .0085, "Metal")
    risca(p, pn, [[(0, .86), (-.014, .80), (.012, .775), (-.010, .71), (.004, .66)]], luz, .0056, "Luz", .008)
    cinturao(p, breu * 1.4, ferro, luz)
    coxote(p, pedra, ferro, breu)
    joelheira(p, quente, ferro, .108, .044, .060, folga=.012)
    for s, sg in (("l", 1), ("r", -1)):
        gema(p, b.at["lowerleg." + s] + [0, .012, .180], [0, .1, 1], (.014, .017), b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5}), ferro, luz, aro=.0055)

    g.bracadeira(.14, .95, breu * 1.4, "Metal", folga=.026, abre0=.010, nervura=0)
    dorso_da_mao(g, quente, ferro)
    f.bracadeira(.12, .92, breu * 1.4, parte="lowerleg", folga=.022, abre0=.012, abre1=.010, nervura=0)
    escarpe(f, quente, ferro)
    raio_ = np.array([(-.022, .095), (.018, .040), (-.012, .012), (.014, -.055)])
    for s, sg in (("l", 1), ("r", -1)):
        P, n, ax, W = no_membro(g, "lowerarm", .44, sg * (math.pi / 2 - .25), .050, s)
        rocha(g, P, n, -ax, [(-.058, .080), (.0, .120), (.062, .085), (.056, -.045), (0, -.100), (-.056, -.045)], .034, W, pedra, ferro, .0064, curvo=4.5, racha=[raio_], luz=luz)
        for k in range(3):
            P, n, ax, W = no_membro(g, "lowerarm", .22 + .22 * k, sg * (math.pi / 2 + 1.15), .034, s)
            espinho(g, P - n * .012, n * .070 - ax * .030, .020, W, breu * 1.6)
        P, n, ax, W = no_membro(f, "lowerleg", .40, 0.0, .046, s)
        rocha(f, P, n, -ax, [(-.064, .090), (0, .130), (.064, .090), (.056, -.060), (0, -.130), (-.056, -.060)], .034, W, pedra, ferro, .0064, curvo=4.5, racha=[raio_ * [-sg, 1.1]], luz=luz)
        for k, a_ in ((0, 1.65), (1, 1.65)):
            P, n, ax, W = no_membro(f, "lowerleg", .24 + .24 * k, sg * a_, .030, s)
            espinho(f, P - n * .010, n * .065 - ax * .030, .020, W, breu * 1.6)
    acende(p)

    # elmo: chifres com brasa, sobrancelha de rocha, grelha acesa
    h, w = casco(b, breu * 1.3)
    olhos(h, w, luz, y=1.692, a=.14, larg=.60, incl=.058, alto=.0230)
    n0 = len(h.pecas)
    G = na_face(np.linspace(-.42, .42, 15)[None], 1.612 - .112 * np.linspace(0, 1, 6)[:, None], .017)
    fundo = h.grade(G, np.broadcast_to(w[0], (6, 15, len(b.bones))), (luz * .6 + miolo * .4) * np.linspace(1.0, .62, 6)[:, None, None] * np.ones((6, 15, 1)), "Luz", False, esp=.004)
    h._confere(fundo, (0, 1.56, CZ))
    for k in range(-2, 3):
        x = k * .180
        h.tubo(na_face(np.full(5, x), np.linspace(1.624, 1.492 + .010 * abs(k), 5), .026), .0074, w, breu * 1.8, "Metal", seg=7)
    for sg in (-1, 1):
        q, u = np.linspace(0, 1, 11)[:, None], np.linspace(0, 1, 13)[None, :]
        ini = np.interp(q, [0, .30, .75, 1], [.20, .46, .48, .30])
        A = ini + (1.50 - ini) * u
        y = (1.668 + .060 * u) + ((1.490 + .085 * u) - (1.668 + .060 * u)) * q
        lamina(h, na_face(sg * A, y, .016 + .016 * np.sin(np.pi * q) * (1 - u)), w, pedra * 1.1, ferro, centro=(0, 1.6, CZ), r=.0066)
        rocha(h, na_face(.92 * sg, 1.612, .024), fora(.92 * sg), [0, 1, 0], np.array([(-.044, .034), (.046, .044), (.050, -.012), (-.010, -.052), (-.046, -.022)]) * [sg, 1], .016, w, quente, ferro, .0042, curvo=2.0, racha=[np.array([(.030, .024), (-.006, .006), (.012, -.008), (-.012, -.034)]) * [sg, 1]], luz=luz)
        for i, (x, y_, L, el, cor) in enumerate(((.06, 1.738, .190, .62, pedra * 1.2), (.10, 1.790, .165, .84, quente))):      # sobrancelha
            folha(h, na_face(x * sg, y_, .026), [sg * math.cos(el), math.sin(el), -.42], fora(.5 * sg, .25), L, .086, cor, w, forma="cristal", friso=ferro, r=.0052, quilha=.36, linhas=9, cols=7)
        pts = curva([(sg * .145, 1.850, -.030), (sg * .215, 1.876, -.024), (sg * .262, 1.935, -.006), (sg * .268, 2.020, .014), (sg * .236, 2.110, .030)], 24)
        r_ = np.interp(np.linspace(0, 1, 24), [0, .35, .75, 1], [.052, .042, .021, .0025])
        galho_ = h.tubo(pts, r_, w, breu * 1.7, "Metal", seg=11)
        kk = np.concatenate([np.repeat(np.linspace(0, 1, 24), 11), [0, 1]])[:, None]
        galho_.C = breu * 1.7 * (1 - kk) + pedra * 1.5 * kk
        for i, m_ in ((8, "Luz"), (6, "Metal"), (10, "Metal"), (2, "Metal")):
            d = un(pts[i + 1] - pts[i - 1])
            B = base5(d, (0, .1, 1))
            a = np.linspace(0, TAU, 25)
            h.tubo(pts[i] + np.outer(np.sin(a), B[:, 0]) * r_[i] + np.outer(np.cos(a), B[:, 1]) * r_[i], .0115 if m_ == "Luz" else .0062, w, luz if m_ == "Luz" else ferro, m_, seg=8, tampa=False)
        h.tubo(pts[12:20] + np.array([0, 0, 1]) * r_[12:20, None] * .95, np.linspace(.0050, .0014, 8), w, luz, "Luz", seg=5)
        espinho(h, na_face(2.45 * sg, 1.780, 0), [sg * .055, .060, -.085], .030, w, breu * 1.7, (0, .03, 0))
    for i, (y_, n_) in enumerate(((1.750, 5), (1.635, 5))):      # nuca de pedra
        for j in range(n_):
            x = math.pi + (j - (n_ - 1) / 2) * .62 + .0 * i
            k_ = 1 if (i + j) % 2 else -1
            rocha(h, na_face(x, y_, .006), fora(x), [0, 1, 0], [(-.050, .040), (.004, .054), (.052, .036), (.046, -.036), (-.006, -.054), (-.050, -.034)], .018, w, tons[(i + j) % 3], ferro, .0042, curvo=2.2,
                  racha=[np.array([(.026, .034), (-.010, .008), (.012, -.006), (-.016, -.036)]) * [k_, 1]] if (i + j) % 2 == 0 else None, luz=luz)
    for i in range(6):                                # coroa do crânio
        x = TAU * (i + .5) / 6
        rocha(h, na_face(x, 1.940, .006), fora(x, 1.6), [0, 1, 0], [(-.046, .010), (0, .048), (.046, .010), (.034, -.040), (-.034, -.040)], .016, w, tons[i % 3], ferro, .0040, curvo=1.4)
    for x, L in ((0, .0), (1.25, 0), (-1.25, 0), (2.2, 0), (-2.2, 0), (math.pi, 0)):      # blocos do crânio
        rocha(h, na_face(x, 1.862, .010), fora(x, .55), [0, 1, 0], [(-.052, .036), (0, .058), (.052, .036), (.060, -.034), (0, -.058), (-.060, -.034)], .020, w, tons[int(abs(x) * 2) % 3], ferro, .0044, curvo=2.4)
    rocha(h, na_face(0, 1.800, .032), [0, .16, 1], [0, 1, 0], [(0, .160), (.048, .010), (.020, -.080), (0, -.110), (-.020, -.080), (-.048, .010)], .036, w, pedra * 1.3, ferro, .0062, dentro=.42)
    n0 = len(h.pecas)
    gema(h, na_face(0, 1.800, .066), [0, .1, 1], (.017, .034), w, ferro, luz, aro=.0065)
    acende(h, n0), acende(t), acende(g), acende(f)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


CINCO = dict(oni_rubro=oni_rubro, lobo_boreal=lobo_boreal, medico_cobre=medico_cobre, oraculo_violeta=oraculo_violeta, colosso_magma=colosso_magma)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or CINCO:
        for peca, m in CINCO[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
