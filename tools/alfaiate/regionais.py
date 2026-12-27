"""Armaduras dos ferreiros de fora da vila, cada uma com a cara do lugar:
Jarl do Gelo (Borin, nas Terras Nevadas) e Escafandrista (Dário, no Porto).

    python tools/alfaiate/regionais.py [jarl_gelo escafandro] [--so=helm]

Jarl: ferro escuro, bronze, pele de urso e gelo que nasceu na forja. Escafandrista: latão rebitado,
lona de mar, corda e coral que grudou no metal. Uma luz só em cada um."""
from cinco import *


def cristal(m, p, d, L, r, W, cor, ponta, mat="Metal"):
    """prisma de gelo de seis lados, com a ponta clara"""
    p, d = np.asarray(p, float), un(d)
    q = np.array([-.12, .10, .72, 1.0])
    t = m.tubo(p + d * L * q[:, None], np.array([.70, 1.0, .82, .04]) * r, W, cor, mat, seg=6, vinco=12)
    k = np.clip((t.V - p) @ d / L, 0, 1)[:, None]
    lado = .82 + .30 * (np.arange(len(t.V)) % 2)[:, None]
    t.C = np.clip((np.asarray(cor) * (1 - k) + np.asarray(ponta) * k) * lado, 0, 1)
    return t


def ramo_coral(m, p, d, L, r, W, cor, ponta, seed=0, nivel=2):
    """coral: tronco torto que se abre em dedos arredondados"""
    rng = np.random.default_rng(seed)
    p, d = np.asarray(p, float), un(d)
    lado = un(np.cross(d, [.3, .2, 1.0]))
    fim = p + d * L
    m.tubo(curva([p - d * r, p + d * L * .5 + lado * L * .10 * (1 - 2 * (seed % 2)), fim], 7), np.linspace(r, r * .72, 7), W, cor, "Couro", seg=7)
    m.bola(fim, (r * .86, r * .86, r * .86), W, ponta if nivel == 0 else cor, "Couro", 8, 6)
    if nivel:
        for i in range(2 + (nivel > 1)):
            a = TAU * (i + rng.random() * .4) / (2 + (nivel > 1))
            e = un(np.cross(lado, d))
            ramo_coral(m, p + d * L * (.55 + .4 * rng.random()), d + (lado * math.cos(a) + e * math.sin(a)) * .85, L * .62, r * .70, W, cor, ponta, seed * 3 + i + 1, nivel - 1)


def anel(m, c, n, R, r, W, cor, mat="Metal", seg=8, voltas=37):
    B, a = base5(n), np.linspace(0, TAU, voltas)
    return m.tubo(np.asarray(c, float) + np.outer(np.sin(a), B[:, 0]) * R + np.outer(np.cos(a), B[:, 1]) * R, r, W, cor, mat, seg=seg, tampa=False)


def corda_em(m, P, r, W, cor):
    """corda de duas pernas torcidas ao longo de P"""
    P = np.asarray(P, float)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True)
    A = np.cross(T, [.12, .97, .2])
    A /= np.linalg.norm(A, axis=1, keepdims=True)
    B = np.cross(T, A)
    L = np.append(0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1)))
    for f in (0, math.pi):
        a = (L / (r * 7.0) * TAU + f)[:, None]
        m.tubo(P + (A * np.cos(a) + B * np.sin(a)) * r * .55, r * .68, W, np.asarray(cor) * (1.0 if f else .86), "Pano", seg=6)


# ------------------------------------------------------------------ Jarl do Gelo
def jarl_gelo(b):
    ferro, claro, breu = col("#46505c"), col("#6d7a88"), col("#1f242b")
    bronze, couro = col("#c08a45"), col("#4a3022")
    gelo, neve, luz = col("#6fc4e6"), col("#e4f7ff"), col("#63e4ff")
    pelo, fio = [col("#6b4a31"), col("#543823"), col("#7f5b3d")], col("#b8926a")
    t, p, g, f = corpo_base(b, breu, couro * .9, ferro, bronze, True, quilha=.010)
    peito = b.osso(1, chest=1)
    t.gorjal(ferro * .9, y1=1.422, friso=bronze)
    # peito: correias cruzadas e o escudete do inverno
    for sg in (-1, 1):
        t.faixa([(1.41, .70 * sg), (1.29, .26 * sg), (1.20, -.10 * sg), (1.07, -.62 * sg)], .040, couro, folga=.052, friso=couro * .6)
        for y, a in ((1.355, .50), (1.130, -.38)):
            c = t.no_tronco(y, a * sg, .064)
            t.bola(c, (.0125, .0125, .0080), peito if y > 1.2 else b.osso(1, spine=.7, chest=.3), bronze, "Metal", 12, 6, base5([math.sin(a * sg), 0, math.cos(a)]))
    c = t.no_tronco(1.235, 0.0, .064)
    t.bola(c, (.072, .072, .020), peito, ferro * .8, "Metal", 28, 8)
    anel(t, c + [0, 0, .006], [0, 0, 1], .070, .0095, peito, bronze)
    for i in range(6):                                # floco: seis hastes com farpas
        a = TAU * i / 6
        d, l = np.array([math.sin(a), math.cos(a), 0]), np.array([math.cos(a), -math.sin(a), 0])
        o = c + [0, 0, .021]
        t.tubo(np.array([o + d * .012, o + d * .056]), .0046, peito, neve, "Metal", seg=6)
        for sg in (-1, 1):
            t.tubo(np.array([o + d * .032, o + d * .046 + l * sg * .015]), .0034, peito, neve * .9, "Metal", seg=6)
    gema(t, c + [0, 0, .024], [0, 0, 1], (.015, .015), peito, bronze, luz, aro=.0045, facetas=6)

    # ombros: ferro, pele de urso e o gelo que nasceu na forja
    S, c0 = ombro_nobre(t, ferro, bronze, couro * 1.2, rr=.176, largo=1.24, laminas=3, dentes=.03)
    t.manto(pelo[1] * .8, y0=1.485, y1=1.330, folga=.044, abre=.020, pregas=0, fundo=0, pele=.070)
    pele = t.ult
    pelagem_em(t, pele, [(.94, 46), (.70, 46), (.46, 42), (.20, 36)], .104, .046, pelo, ponta=fio, volta=True, sai=.12)
    for s, sg in (("l", 1), ("r", -1)):
        W, cc = b.osso(1, **{"upperarm_" + s: .55, "shoulder_" + s: .33, "chest": .12}), c0 * [sg, 1, 1]
        for ph, psi, L, r in ((.80, .02, .165, .027), (.98, -.42, .120, .021), (.96, .44, .125, .021), (1.22, .16, .085, .017), (.62, -.24, .100, .018)):
            o = S(sg, ph, psi, .178)
            cristal(t, o, un(o - cc) + [0, .42, 0], L, r, W, gelo, neve)
    # costas: pele até o meio e o machado de bronze
    u, q = np.linspace(-1, 1, 21)[None, :], np.linspace(0, 1, 12)[:, None]
    G = t.no_tronco(1.385 - (.120 - .030 * np.abs(u)) * q, math.pi + u * (.94 - .30 * q), .064)
    lamina(t, G, peito, pelo[1] * .8, None, centro=(0, 1.3, -.03), esp=.010)
    t.ult = (G, np.broadcast_to(peito[0], G.shape[:2] + (len(b.bones),)), {}, False)
    pelagem_em(t, t.ult, [(.96, 14), (.50, 15), (.04, 15)], .100, .050, pelo, ponta=fio, sai=.18, seed=6)
    c = t.no_tronco(1.120, math.pi, .062)
    anel(t, c, [0, 0, -1], .046, .0085, peito, bronze)
    t.bola(c, (.045, .045, .014), peito, ferro * .8, "Metal", 22, 7)
    gema(t, c - [0, 0, .010], [0, 0, -1], (.018, .022), peito, bronze, luz, aro=.0065, facetas=6)

    # quadril: lamelas de ferro na frente e dos lados, pele por cima do cinto, couro atrás
    for a0, a1, y1 in ((1.90, 3.10, .52), (-3.10, -1.90, .52)):
        p.saia(couro * 1.1, 1.0, y1, a0, a1, folga=.050, roda=.115, pregas=2, fundo=.006, ponta=.08, cols=15, linhas=17, esp=.009, mat="Couro")
        pn = p.ult
        p.vies(bronze, .0072, "Metal")
        margem(p, pn, 2, bronze * .7, .0030, "Couro")
    for c_, m_, y1 in ((.46, .40, .64), (-.46, .40, .64), (1.30, .46, .68), (-1.30, .46, .68)):
        lamelas(p, c_, m_, [ferro, claro * .85], bronze, n=4, y1=y1, abre=.095, bico=.026, canto=.006, rebites=bronze)
    p.saia(couro * .8, 1.0, .50, -.16, .16, folga=.062, roda=.100, pregas=1, fundo=.002, ponta=.09, cols=11, linhas=17, esp=.008, mat="Couro")
    pn = p.ult
    p.vies(bronze, .0078, "Metal")
    risca(p, pn, [[(0, .86), (0, .56)]] + espelho([(0, .80), (.030, .765)]) + espelho([(0, .72), (.030, .685)]) + espelho([(0, .64), (.030, .605)]), neve * .85, .0052, "Metal", .006)
    p.saia(pelo[1] * .8, .982, .915, .26, TAU - .26, folga=.074, roda=.044, pregas=0, fundo=0, cols=56, linhas=6, esp=.010)
    pelagem_em(p, p.ult, [(.92, 38), (.50, 38), (.10, 36)], .092, .044, pelo, ponta=fio, sai=.20, seed=4)
    cinturao(p, couro * .8, bronze, luz)
    coxote(p, ferro * .9, bronze, breu)
    joelheira(p, claro, bronze, .100, .030, .030, folga=.012)

    g.bracadeira(.16, .95, couro, "Couro", folga=.026, abre0=.006, nervura=0)
    manopla(g, ferro, bronze, couro * .9, .10, 0, True)
    rolo_de_pelo(g, "lowerarm", "hand", (FORE, HAND), "lowerarm", .14, .044, pelo, comp=.092, n=17, larg=.046, filas=3, ponta=fio)
    f.bracadeira(.12, .90, couro * 1.1, "Couro", parte="lowerleg", folga=.022, abre0=.010, abre1=.008, nervura=0)
    caneleira(f, ferro, bronze, .18, .92, .05, .034)
    escarpe(f, ferro, bronze)
    rolo_de_pelo(f, "lowerleg", "foot", (CALF, FOOT), "lowerleg", .14, .044, pelo, comp=.100, n=19, larg=.050, filas=3, ponta=fio)
    for s, sg in (("l", 1), ("r", -1)):
        for m, parte, tt, a_, L in ((g, "lowerarm", (.46, .60, .74), sg * math.pi / 2, .070), (f, "lowerleg", (.44,), 0.0, 0)):
            for i, t_ in enumerate(tt):
                P, n, ax, W = no_membro(m, parte, t_, a_, .052, s)
                if L:
                    cristal(m, P, n * 1.0 - ax * .75, L * (1 - .18 * i), .0155 - .002 * i, W, gelo, neve)
                else:
                    gema(m, P + n * .008, n, (.016, .024), W, bronze, luz, aro=.0055, facetas=6)
    acende(t), acende(g), acende(f)

    # elmo: cúpula de gomos com cintas de bronze, óculos, barba trançada de ferro e chifre de carneiro
    h, w = casco(b, ferro * .85)
    for x in np.arange(6) * TAU / 6 + TAU / 12:
        u, q = np.linspace(-1, 1, 9)[None, :], np.linspace(0, 1, 11)[:, None]
        y = np.interp(q ** .8, [0, .35, 1], [1.968, 1.925, 1.790])
        G = na_face(x + .50 * u, y, .006 + .010 * (1 - np.abs(u) ** 2))
        h._confere(h.grade(G, np.broadcast_to(w[0], G.shape[:2] + (len(b.bones),)), ferro * (1.12 - .16 * np.abs(u))[..., None] * np.ones(G.shape), "Metal", False, esp=.006), (0, 1.75, CZ))
    for x in np.arange(6) * TAU / 6:                  # cintas
        yy = np.interp(np.linspace(0, 1, 15) ** .8, [0, .35, 1], [1.972, 1.925, 1.780])
        for d in (-.0085, .0085):
            P = na_face(np.full(15, x), yy, .011)
            P = P + np.array([math.cos(x), 0, -math.sin(x)]) * d
            h.tubo(P, .0088, w, bronze, "Metal", seg=7)
        for y in (1.945, 1.890, 1.830):
            h.bola(na_face(x, y, .020), .0070, w, bronze * 1.25, "Metal", 8, 5)
    a = np.linspace(0, TAU, 73)
    u, q = a[None, :], np.linspace(0, 1, 5)[:, None]
    G = na_face(u, 1.806 - .044 * q, .014 + .004 * np.sin(np.pi * q))
    h._confere(h.grade(G, np.broadcast_to(w[0], (5, 73, len(b.bones))), claro * np.ones(G.shape), "Metal", False, esp=.006), (0, 1.78, CZ))
    for y in (1.808, 1.761):
        h.tubo(na_face(a, y, .017), .0070, w, bronze, "Metal", seg=7, tampa=False)
    for i in range(18):
        h.bola(na_face(TAU * (i + .5) / 18, 1.784, .021), .0066, w, bronze * 1.2, "Metal", 8, 5)
    cristal(h, (0, 1.970, CZ), (0, 1, 0), .100, .021, w, gelo, neve)
    for i in range(5):
        x = TAU * i / 5 + .3
        cristal(h, na_face(x, 1.962, .004), [math.sin(x) * .55, 1, math.cos(x) * .55], .052, .0135, w, gelo, neve)
    olhos(h, w, luz, y=1.704, a=.17, larg=.50, alto=.0165, incl=.026, e=.010)
    for sg in (-1, 1):                                # óculos do elmo: aro grosso em volta do olho, até o nariz
        k = np.linspace(0, TAU, 33)
        A = .42 + .36 * np.cos(k)
        h.tubo(na_face(sg * A, 1.714 + .040 * np.sin(k) + .012 * np.cos(k), .014), .0098, w, bronze, "Metal", seg=8, tampa=False)
        # face
        u, q = np.linspace(0, 1, 13)[None, :], np.linspace(0, 1, 9)[:, None]
        y0 = 1.676 + .040 * u ** 2
        A = .10 + 1.36 * u
        G = na_face(sg * A, y0 + (1.560 + .050 * u - y0) * q, .012 + .008 * np.sin(np.pi * q))
        lamina(h, G, w, claro * .9, bronze, centro=(0, 1.62, CZ), r=.0058)
        # nuca
        for i, (ya, yb) in enumerate(((1.752, 1.655), (1.668, 1.575), (1.588, 1.505))):
            if sg > 0:
                a0 = 1.42 + .06 * i
                r0, r1 = .182 + .004 * i, .190 + .010 * i
                _, L = h.torno([(r0, ya), ((r0 + r1) / 2, (ya + yb) / 2), (r1, yb)], ferro * (1 - .07 * i), "Metal", c=(0, 0, CZ), prof=1.08, a0=a0, a1=TAU - a0, cols=32, vinco=50)
                h.tubo(np.concatenate([L[:, 0], L[-1, 1:-1], L[::-1, -1]]), .0058, w, bronze, "Metal", seg=6)
        # chifre de carneiro: sai da têmpora, dá a volta para trás e aponta para a frente
        k = np.linspace(0, 1, 44)
        an = 1.05 - 5.0 * k                           # espiral no plano do lado da cabeça
        R = .128 * (1 - .52 * k)
        C0 = np.array([.232, 1.752, -.070])
        P = np.stack([sg * (C0[0] - .030 * (1 - k) ** 3 + .072 * k), C0[1] + R * np.sin(an), C0[2] + R * np.cos(an)], 1)
        P = np.vstack([[[sg * .130, P[0, 1] - .030, P[0, 2] - .012]], P])
        P[1:9] = curva(P[[0, 2, 5, 8]], 9)[1:]
        r_ = np.append(.040, np.interp(k, [0, .25, .7, 1], [.043, .042, .026, .004]))
        ch = h.tubo(P, r_ * (1 + .06 * np.cos(np.arange(45) * TAU / 3)), w, MARFIM * .55, "Metal", seg=11)
        kk = np.concatenate([np.repeat(np.linspace(0, 1, 45), 11), [0, 1]])[:, None]
        ch.C = MARFIM * .42 * (1 - kk) + MARFIM * .92 * kk
        for i, m_ in ((3, 1.12), (20, 1.09), (32, 1.10)):
            anel(h, P[i], P[i + 1] - P[i - 1], r_[i] * m_, .0068, w, bronze, seg=7, voltas=25)
    lamina(h, na_face(np.linspace(-.10, .10, 7)[None, :], 1.770 - .125 * np.linspace(0, 1, 9)[:, None], .020 + .014 * np.sin(np.pi * np.linspace(0, 1, 9)[:, None] * .8)), w, bronze * .95, bronze * .7, centro=(0, 1.70, CZ), r=.0044)
    for i, x in enumerate((-.50, -.25, 0, .25, .50)):  # barba: tranças de ferro com anel de bronze
        L = .150 - .055 * abs(x) * 2
        o = na_face(x, 1.612, .016)
        d = un([math.sin(x) * .10, -1, .10])
        for j in range(5):
            c = o + d * L * (j + .3) / 5
            h.bola(c, (.0185 - .0016 * j, L * .135, .0165 - .0012 * j), w, ferro * (1.35 if j % 2 else 1.0), "Metal", 9, 6)
        h.tubo(np.array([o + d * L * .93, o + d * L * 1.02]), .0130, w, bronze, "Metal", seg=9)
        folha(h, o + d * L * 1.0, d, [0, 0, 1], .034, .022, claro, w, forma="lamina", quilha=.4, linhas=6, cols=5)
    for sg in (-1, 1):                                # bigode
        h.tubo(curva([na_face(.02 * sg, 1.640, .030), na_face(.26 * sg, 1.622, .034), na_face(.52 * sg, 1.606, .026), na_face(.74 * sg, 1.622, .020)], 14), np.linspace(.0125, .0035, 14), w, claro * 1.1, "Metal", seg=8)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Escafandrista
def escafandro(b):
    latao, velho = col("#dca648"), col("#97682c")
    lona, mar, couro = col("#23505c"), col("#17343f"), col("#4a3426")
    corda, coral, rosa = col("#cdb68a"), col("#e2563a"), col("#ffb39a")
    chumbo, luz = col("#59656d"), col("#5cf2da")
    t, p, g, f = corpo_base(b, lona, couro, manga="Pano")
    peito, meio = b.osso(1, chest=1), b.osso(1, chest=.35, spine=.65)
    t.couraca(lona * 1.12, folga=.018, quilha=0, peito=0, abdomen=False, mat="Couro")
    colete = t.ult
    for y in (1.150, 1.085):                          # corda dando a volta na barriga
        a = np.linspace(0, TAU, 121)
        corda_em(t, t.no_tronco(np.full(121, y) + .006 * np.sin(a * 2), a, .038), .0105, meio, corda)
    # corselete: gola de latão parafusada por cima dos ombros
    t.manto(latao, y0=1.492, y1=1.292, folga=.046, abre=.022, pregas=0, fundo=0, pele=.062, mat="Metal", ponta=.030)
    gola = t.ult
    G, Wg = gola[0], gola[1]
    n = G.shape[1]
    for i, r_, cor in ((len(G) - 1, .0105, velho), (0, .0100, velho), (int(len(G) * .42), .0058, velho)):
        t.tubo(np.vstack([G[i], G[i, :1]]) + [0, .002, 0], r_, np.vstack([Wg.reshape(G.shape[:2] + (-1,))[i], Wg.reshape(G.shape[:2] + (-1,))[i, :1]]), cor, "Metal", seg=8, tampa=False)
    k = int(len(G) * .80)
    for j in range(0, n, 5):                          # porcas em volta da barra
        d = un((G[k, j] - [0, G[k, j, 1] - .05, -.03]))
        t.bola(G[k, j] + d * .003, (.0125, .0125, .0085), Wg.reshape(G.shape[:2] + (-1,))[k, j][None], latao * 1.18, "Metal", 6, 5, base5(d))
    # peso do peito com a âncora, pendurado em duas cordas
    c = t.no_tronco(1.195, 0.0, .058)
    for sg in (-1, 1):
        corda_em(t, curva([t.no_tronco(1.300, .42 * sg, .062), t.no_tronco(1.265, .30 * sg, .066), c + [sg * .052, .050, .006]], 16), .0085, peito, corda)
    n0 = len(t.pecas)
    rocha(t, c, [0, 0, 1], [0, 1, 0], [(-.062, .052), (.062, .052), (.076, .018), (.052, -.052), (0, -.074), (-.052, -.052), (-.076, .018)], .020, peito, chumbo, latao, .0070, dentro=.80)
    o = c + [0, 0, .024]
    t.tubo(np.array([o + [0, .034, 0], o + [0, -.042, 0]]), .0060, peito, latao, "Metal", seg=8)
    t.tubo(np.array([o + [-.022, .018, 0], o + [.022, .018, 0]]), .0050, peito, latao, "Metal", seg=8)
    anel(t, o + [0, .042, 0], [0, 0, 1], .0095, .0036, peito, latao, seg=7, voltas=21)
    a = np.linspace(-1.25, 1.25, 17)
    t.tubo(o + np.stack([np.sin(a) * .036, -.008 - np.cos(a) * .036, 0 * a], 1), np.interp(np.abs(a), [0, 1.25], [.0068, .0046]), peito, latao, "Metal", seg=8)
    for sg in (-1, 1):
        folha(t, o + [sg * .034, -.022, 0], [sg * .25, 1, 0], [0, 0, 1], .026, .022, latao, peito, forma="lamina", quilha=.3, linhas=5, cols=5)

    # ombros: calota de latão com vigia de vidro; coral grudado só do lado esquerdo
    S, c0 = ombro_nobre(t, latao, velho, lona * 1.25, rr=.158, largo=1.16, laminas=3, aba=.06, dentes=0)
    for s, sg in (("l", 1), ("r", -1)):
        W, cc = b.osso(1, **{"upperarm_" + s: .55, "shoulder_" + s: .33, "chest": .12}), c0 * [sg, 1, 1]
        o = S(sg, 1.02, .30, .172)
        d = un(o - cc)
        t.tubo(np.array([o - d * .012, o + d * .014]), .040, W, velho, "Metal", seg=22)
        anel(t, o + d * .014, d, .039, .0080, W, latao)
        t.bola(o + d * .012, (.034, .034, .012), W, luz, "Luz", 20, 7, base5(d))
        for i in range(6):
            B = base5(d)
            t.bola(o + d * .016 + (B[:, 0] * math.sin(TAU * i / 6) + B[:, 1] * math.cos(TAU * i / 6)) * .040, .0062, W, latao * 1.2, "Metal", 7, 5)
        if sg > 0:
            for i, (ph, psi, L, r) in enumerate(((.55, -.30, .098, .0150), (.80, -.62, .080, .0130), (.42, .12, .074, .0125))):
                q = S(sg, ph, psi, .160)
                ramo_coral(t, q, un(q - cc) + [0, .55, -.10], L, r, W, coral, rosa, i + 1)
        else:
            for i, (ph, psi, r) in enumerate(((.62, -.30, .019), (.86, -.50, .014), (.50, .05, .013), (.80, -.16, .011))):   # cracas
                q = S(sg, ph, psi, .164)
                e = un(q - cc)
                t.tubo(np.array([q - e * .004, q + e * r * 1.1]), [r, r * .62], W, corda * 1.05, "Couro", seg=9)
                t.bola(q + e * r * 1.08, (r * .42, r * .42, r * .2), W, mar * .6, "Couro", 8, 4, base5(e))
    # costas: garrafa de ar deitada na lona, manômetro e mangueiras até a gola
    dorso = t.no_tronco(1.200, math.pi, .034)
    z = dorso[2] - .070
    t.caixa(dorso - [0, 0, .010], (.095, .120, .020), peito, couro, "Couro", None, .35)
    t.tubo(np.array([(0, 1.052, z), (0, 1.066, z), (0, 1.086, z), (0, 1.310, z), (0, 1.338, z), (0, 1.352, z)]), [.034, .060, .070, .070, .054, .026], peito, latao, "Metal", seg=24)
    for y in (1.110, 1.200, 1.290):
        t.tubo(np.array([(0, y - .011, z), (0, y + .011, z)]), .0745, peito, velho, "Metal", seg=24)
    t.tubo(np.array([(0, 1.350, z), (0, 1.378, z)]), .019, peito, velho, "Metal", seg=12)
    c = np.array([0, 1.245, z - .072])
    t.tubo(np.array([c + [0, 0, .014], c - [0, 0, .012]]), .034, peito, velho, "Metal", seg=20)
    anel(t, c - [0, 0, .012], [0, 0, -1], .033, .0065, peito, latao)
    t.bola(c - [0, 0, .010], (.028, .028, .008), peito, luz, "Luz", 18, 6)
    for sg in (-1, 1):
        P = curva([(0, 1.372, z), (sg * .060, 1.402, z + .004), (sg * .105, 1.405, -.170), (sg * .112, 1.425, -.128)], 24)
        t.tubo(P, .0135, peito, couro * .8, "Couro", seg=9)
        for i in range(3, 22, 3):
            t.tubo(P[[i, i + 1]], .0160, peito, velho, "Metal", seg=9)

    # casaca de lona encerada, aberta na frente, com viés de coral e cinto de chumbo
    for a0, a1, y1, fs in ((.36, 1.42, .50, 0), (-1.42, -.36, .50, 0), (1.34, 3.08, .40, .4), (-3.08, -1.34, .40, .4)):
        p.saia(lona * 1.05, 1.0, y1, a0, a1, folga=.046 + .007 * (abs(a0) < 1.35 and abs(a1) < 1.5), roda=.120, pregas=3, fundo=.009, ponta=.04, cols=19, linhas=20, esp=.009, fase=fs, mat="Couro")
        pn = p.ult
        p.vies(coral, .0088, "Couro")
        margem(p, pn, 2, corda * .9, .0032, "Couro")
    p.saia(mar * 1.3, 1.0, .56, -.24, .24, folga=.056, roda=.100, pregas=1, fundo=.002, ponta=.05, cols=13, linhas=17, esp=.008, mat="Couro")
    pn = p.ult
    p.vies(latao, .0075, "Metal")
    for i in range(3):                                # ondas bordadas
        y = .80 - .075 * i
        x = np.linspace(-.060 - .006 * i, .060 + .006 * i, 30)
        risca(p, pn, [np.stack([x, y + .010 * np.sin(x * 105)], 1)], corda, .0046, "Pano", .006)
    p.cinto(couro, None, folga=.062, alt=.036)
    w = b.osso(1, hips=1)
    for i, a_ in enumerate((.62, 1.02, 1.42, 1.82, 2.22, 2.62)):
        for sg in (-1, 1):
            c = p.no_tronco(1.010, a_ * sg, .078)
            p.caixa(c, (.026, .034, .014), w, chumbo, "Metal", base5([math.sin(a_ * sg), 0, math.cos(a_)]), .35)
            p.bola(c + np.array([math.sin(a_ * sg), 0, math.cos(a_)]) * .014, .0070, w, latao, "Metal", 8, 5)
    c = p.no_tronco(1.010, 0, .078)
    p.tubo(np.array([c - [0, 0, .012], c + [0, 0, .010]]), .046, w, velho, "Metal", seg=26)
    anel(p, c + [0, 0, .010], [0, 0, 1], .045, .0080, w, latao)
    for i in range(4):                                # roda do leme
        d = np.array([math.sin(TAU * i / 8), math.cos(TAU * i / 8), 0])
        p.tubo(np.array([c - d * .040, c + d * .040]) + [0, 0, .014], .0044, w, latao, "Metal", seg=6)
    gema(p, c + [0, 0, .014], [0, 0, 1], (.013, .013), w, latao, luz, aro=.0045, facetas=12)
    n0 = len(p.pecas)                                 # gancho e rolo de corda balançando no quadril
    P = p.no_tronco(.965, -1.02, .100)
    for k_ in (-1, 0, 1):
        a = np.linspace(0, TAU, 45)
        corda_em(p, P - [0, .060, 0] + np.stack([np.sin(a) * .010 + k_ * .010 * math.cos(1.02), np.cos(a) * .052, np.sin(a) * .036 + k_ * .010 * math.sin(1.02)], 1), .0085, w, corda)
    solta(p, n0, "escafrolo", P, P - [0, .125, 0], "pende", .15)
    coxote(p, latao * .92, velho, lona)
    joelheira(p, latao, velho, .102, .030, 0, folga=.014)

    # luvas de lona com punho de latão; botas de bico de latão e chumbo na sola
    g.bracadeira(.16, .95, lona * 1.1, "Couro", folga=.030, abre0=.010, nervura=0)
    dorso_da_mao(g, latao, velho)
    f.bracadeira(.10, .62, lona * 1.1, "Couro", parte="lowerleg", folga=.030, abre0=.014, abre1=.0, nervura=0)
    escarpe(f, latao, velho)
    for m, parte, ts, fol, meia in ((g, "lowerarm", (.16, .56, .90), .040, .74), (f, "lowerleg", (.12, .60, .86), .040, .66)):
        prox, regs = ("hand", (FORE, HAND)) if parte == "lowerarm" else ("foot", (CALF, FOOT))
        for s, sg in (("l", 1), ("r", -1)):
            fm, W = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0), b.osso(1, **{parte + "_" + s: 1})
            out = sg * math.pi / 2 if parte == "lowerarm" else 0.0
            for t_ in ts:
                m.tubo(fm(np.full(33, t_), np.linspace(0, TAU, 33), np.full(33, fol - .004)), .0125, W, latao, "Metal", seg=8, tampa=False)
            u, q = np.linspace(-1, 1, 13)[None, :], np.linspace(0, 1, 9)[:, None]
            G = fm(ts[0] + .04 + (ts[1] - ts[0] - .08) * q, out + u * meia, fol + .004 + .012 * (1 - np.abs(u) ** 2))
            lamina(m, G, W, latao * .95, velho, centro=G.mean((0, 1)) - (np.array([sg, 0, 0]) if parte == "lowerarm" else np.array([0, 0, 1.0])) * .1, r=.0060)
            P, n, ax, W = no_membro(m, parte, (ts[0] + ts[1]) / 2, out, fol + .018, s)
            m.tubo(np.array([P - n * .010, P + n * .008]), .030, W, velho, "Metal", seg=20)
            anel(m, P + n * .008, n, .029, .0062, W, latao)
            m.bola(P + n * .006, (.024, .024, .009), W, luz, "Luz", 16, 6, base5(n))
    acende(t), acende(p)

    # capacete: esfera de latão, vigia da frente com grade, duas de lado, uma em cima, porcas na gola
    h, w = Moldes(b), b.osso(1, head=1)
    Y = np.array([1.992, 1.985, 1.962, 1.920, 1.860, 1.785, 1.705, 1.640, 1.590, 1.555, 1.535, 1.505])
    X = np.array([.004, .054, .106, .152, .188, .207, .211, .205, .193, .182, .184, .200])
    for i in range(5):                                # fole de borracha no pescoço
        y = 1.512 - .022 * i
        h.torno([(.128 + .005 * i, y), (.143 + .006 * i, y - .011), (.128 + .005 * i, y - .022)], couro * (.62 + .05 * (i % 2)), "Couro", c=(0, 0, -.040), prof=1.0, osso={"neck": .75 - .12 * i, "chest": .25 + .12 * i}, cols=40)
    h.torno(list(zip(X, Y)), latao, "Metal", c=(0, 0, CZ), prof=1.06, cols=64, esp=.010, vinco=50)
    volta = lambda R, y, k_=65: np.stack([np.sin(np.linspace(0, TAU, k_)) * R, np.full(k_, y), np.cos(np.linspace(0, TAU, k_)) * R * 1.06 + CZ], -1)
    for R, y, r_ in ((.184, 1.545, .0110), (.202, 1.506, .0120), (.176, 1.888, .0055)):
        h.tubo(volta(R, y), r_, w, velho, "Metal", seg=8, tampa=False)
    for i in range(12):
        a = TAU * (i + .5) / 12
        h.bola([math.sin(a) * .195, 1.527, math.cos(a) * .195 * 1.06 + CZ], (.0125, .0095, .0125), w, latao * 1.2, "Metal", 6, 5)

    def vigia(c, d, R, barras, vidro, r=.0125):
        B = base5(d)
        d = un(d)
        h.tubo(np.array([c - d * .040, c + d * .016]), R * 1.02, w, velho, "Metal", seg=32)
        anel(h, c + d * .016, d, R, r, w, latao, voltas=45)
        h.bola(c + d * .010, (R * .92, R * .92, .020), w, vidro, "Metal" if vidro is not luz else "Luz", 28, 8, B)
        for i in range(8):
            a = TAU * (i + .5) / 8
            h.bola(c + d * .018 + (B[:, 0] * math.sin(a) + B[:, 1] * math.cos(a)) * R * 1.0, r * .62, w, latao * 1.25, "Metal", 7, 5)
        for x in barras:
            q = np.linspace(-1, 1, 9)
            s_ = R * math.sqrt(1 - x * x)
            h.tubo(c + d * (.026 + .012 * (1 - q ** 2))[:, None] + B[:, 0] * x * R + B[:, 1] * (q * s_)[:, None], .0058, w, latao, "Metal", seg=7)
        return B
    n0 = len(h.pecas)
    F = np.array([0, 1.700, .190])
    vigia(F, [0, 0, 1], .104, (), mar * .55, .0150)
    for sg in (-1, 1):                                # olhos acesos atrás do vidro
        u, q = np.linspace(0, 1, 13)[None, :], np.array([1, .35, -.35, -1])[:, None]
        x = .018 + .052 * u
        y = 1.706 + .016 * u + q * .0140 * np.sin(np.pi * np.clip(u * .92 + .06, 0, 1)) ** .7
        zz = F[2] + .010 + .020 * np.sqrt(np.clip(1 - (x ** 2 + (y - 1.7) ** 2) / .0957 ** 2, 0, 1)) + .003
        G = np.stack([sg * x * np.ones_like(y), y, zz], -1)
        h._confere(h.grade(G if sg > 0 else G[:, ::-1], np.broadcast_to(w[0], (4, 13, len(b.bones))), luz, "Luz", False, esp=.003), (0, 1.70, 0))
        vigia(np.array([sg * .201, 1.715, CZ - .012]), [sg, .04, .0], .052, (-.33, .33), luz * .85, .0095)
    for x in (-.34, .34):                             # grade: duas barras de pé, uma deitada embaixo
        q = np.linspace(-1, 1, 9)
        s_ = .104 * math.sqrt(1 - x * x)
        h.tubo(np.stack([np.full(9, x * .104 * 1.75), 1.70 + q * s_ * .86, F[2] + .024 + .014 * (1 - q ** 2)], 1), .0060, w, latao, "Metal", seg=7)
    q = np.linspace(-1, 1, 11)
    h.tubo(np.stack([q * .088, np.full(11, 1.650), F[2] + .024 + .014 * (1 - q ** 2)], 1), .0060, w, latao, "Metal", seg=7)
    # lanterna no alto e válvula atrás
    c = np.array([0, 1.928, .108])
    vigia(c, [0, .62, 1], .040, (0,), luz, .0085)
    h.tubo(np.array([(0, 1.980, CZ), (0, 2.004, CZ)]), .026, w, velho, "Metal", seg=14)
    anel(h, (0, 2.016, CZ), [1, 0, 0], .020, .0062, w, latao, voltas=25)
    c = np.array([0, 1.690, CZ - .218])
    h.tubo(np.array([c + [0, 0, .020], c - [0, 0, .030]]), .030, w, velho, "Metal", seg=16)
    for i in range(3):
        d = np.array([math.sin(TAU * i / 6), math.cos(TAU * i / 6), 0])
        h.tubo(np.array([c - d * .036, c + d * .036]) - [0, 0, .034], .0062, w, latao, "Metal", seg=7)
    anel(h, c - [0, 0, .034], [0, 0, 1], .036, .0062, w, latao, voltas=29)
    for i, (a, y, L) in enumerate(((-.95, 1.915, .070), (-1.45, 1.902, .058))):   # coral no alto
        o = np.array([math.sin(a) * .146, y, math.cos(a) * .146 * 1.06 + CZ])
        ramo_coral(h, o, [math.sin(a) * .8, 1, math.cos(a) * .5], L, .0120, w, coral, rosa, i + 4)
    acende(h, n0)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


REGIONAIS = dict(jarl_gelo=jarl_gelo, escafandro=escafandro)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or REGIONAIS:
        for peca, m in REGIONAIS[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
