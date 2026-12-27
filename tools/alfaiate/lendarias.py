"""Armaduras lendárias, de fim de jogo: qualquer classe veste. Nasceram dos modelos de
tools/blender/legendary_armors.py e foram refeitas aqui para dobrar com o corpo, ganhar o traço
preto, a capa solta e os enfeites que balançam.

    python tools/alfaiate/lendarias.py [jade_lendario onix_lendario mare_lendaria] [--so=helm]

Regras de arte: elmo fechado de olhos acesos (só as lendárias têm), coroa própria acima da cabeça,
ombro com o símbolo do set e capa com o brasão. "Luz" é a pedra acesa, mais forte que "Brilho"."""
from classes import *

CZ = -.030
ALT = [1.500, 1.545, 1.600, 1.700, 1.795, 1.862, 1.916, 1.950, 1.966, 1.972]
RAI = [.150, .152, .162, .172, .174, .156, .122, .078, .036, .004]


def na_face(A, y, e=0.0):
    """ponto do elmo no ângulo A (0 = frente) e altura y, e metros para fora"""
    A, y, e = np.broadcast_arrays(np.asarray(A, float), np.asarray(y, float), np.asarray(e, float))
    A = np.angle(np.exp(1j * A))
    r = np.interp(y, ALT, RAI) + e
    z = np.cos(A) * r * 1.10 + CZ + .026 * np.exp(-(A / .32) ** 2) * sm((1.88 - y) / .10)
    z = z + .016 * np.exp(-(A / .45) ** 2) * bell(y, 1.56, .06)
    return np.stack([np.sin(A) * r, y, z], -1)


def fora(A, sobe=0.0):
    return un([math.sin(A), sobe, math.cos(A)])


def elmo(b, placa, placa2, breu, friso, luz):
    """casco, máscara em lâminas, olhos acesos, respiros e nuca; a coroa é de cada set"""
    h = Moldes(b)
    w = b.osso(1, head=1)

    def molda(G, a, q):
        k = na_face(a, G[..., 1])
        G = G.copy()
        G[..., 2] = k[..., 2]
        return G
    h.torno(list(zip(RAI[::-1], ALT[::-1])), breu, "Metal", c=(0, 0, CZ), prof=1.10, mexe=molda, vinco=60, cols=52)
    h.torno([(.112, 1.520), (.120, 1.470), (.135, 1.435)], breu, "Malha", c=(0, 0, -.045), prof=.98, osso={"neck": .6, "chest": .4}, cols=36)
    # nuca em três lâminas
    for i, (y0, y1, r0, r1) in enumerate(((1.735, 1.640, .180, .184), (1.655, 1.565, .182, .194), (1.580, 1.500, .186, .214))):
        a0 = 1.42 + .10 * i
        _, L = h.torno([(r0, y0), ((r0 + r1) / 2 - .002, (y0 + y1) / 2), (r1, y1)], placa * (1 - .07 * i), "Metal", c=(0, 0, CZ), prof=1.08, a0=a0, a1=TAU - a0, cols=30, vinco=50)
        h.tubo(np.concatenate([L[:, 0], L[-1, 1:-1], L[::-1, -1]]), .0058, w, friso, "Metal", seg=6)
    # cúpula: placas em gomos com nervura, da testa à nuca
    for j, x in enumerate((0, .80, -.80, 1.62, -1.62, 2.42, -2.42, math.pi)):
        u, q = np.linspace(-1, 1, 9)[None, :], np.linspace(0, 1, 13)[:, None]
        k = np.linspace(0, 1, 40)                     # anda pela curva da cúpula, não pela altura
        yy = np.interp(k, [0, 1], [1.970, 1.730])
        s_ = np.append(0, np.cumsum(np.hypot(np.diff(yy), np.diff(np.interp(yy, ALT, RAI)))))
        y = np.interp(q * s_[-1], s_, yy)
        G = na_face(x + .345 * u * (1 + .0 * q), y - .012 * (1 - np.abs(u)) * q, .007 + .006 * (1 - np.abs(u)))
        lamina(h, G, w, (placa, placa2)[j in (0, 3, 4, 7)], friso, centro=(0, 1.75, CZ), r=.0046, esp=.006)
    h.bola((0, 1.974, CZ), (.024, .016, .026), w, friso, "Metal", 14, 7)
    for sg in (-1, 1):
        # olho: amêndoa inclinada, acesa
        u = np.linspace(0, 1, 13)[None, :]
        q = np.array([1, .35, -.35, -1])[:, None]
        G = na_face(sg * (.15 + .56 * u), 1.704 + .034 * u + q * .0165 * np.sin(np.pi * np.clip(u * .92 + .06, 0, 1)) ** .7, .0075)
        o = h.grade(G if sg > 0 else G[:, ::-1], np.broadcast_to(w[0], (4, 13, len(b.bones))), luz, "Luz", False, esp=.004)
        h._confere(o, (0, 1.70, CZ))
        # face: do lado do olho até o queixo
        u, q = np.linspace(0, 1, 15)[None, :], np.linspace(0, 1, 11)[:, None]
        ini = np.interp(q, [0, .30, .75, 1], [.17, .24, .16, .07])
        A = ini + (1.50 - ini) * u
        y0 = 1.676 + .046 * u - .012 * np.sin(np.pi * u)
        y1 = 1.512 + .080 * u ** 1.4
        G = na_face(sg * A, y0 + (y1 - y0) * q, .011 + .009 * np.sin(np.pi * q) * (1 - u))
        lamina(h, G, w, placa, friso, centro=(0, 1.62, CZ), r=.0060)
        G2 = na_face(sg * (A[3:9, 5:12] + .02), (y0 + (y1 - y0) * q)[3:9, 5:12], .023)
        lamina(h, G2, w, placa2, friso * .8, centro=(0, 1.62, CZ), r=.0036, esp=.005)
        for k in range(4):
            a = sg * (.26 + .095 * k)
            h.tubo(na_face(np.full(5, a), np.linspace(1.640 + .004 * k, 1.565 + .010 * k, 5), .0215), .0042, w, breu * .5, "Metal", seg=6)
    # sobrancelha: duas lâminas em V, a de cima mais clara
    for y0, alto, e, cor in ((1.742, .070, .014, placa), (1.795, .056, .020, placa2)):
        u, q = np.linspace(-1, 1, 33)[None, :], np.linspace(0, 1, 7)[:, None]
        base = y0 - .034 * np.exp(-(u / .20) ** 2) + .046 * np.abs(u) ** 1.3
        G = na_face(u * 1.40, base + alto * (1 - q) * (1 - .45 * np.abs(u)), e + .006 * np.exp(-(u / .15) ** 2))
        lamina(h, G, w, cor, friso, centro=(0, 1.72, CZ), r=.0062)
    # nariz e queixo
    folha(h, na_face(0, 1.775, .018), [0, -1, .10], [0, .1, 1], .190, .044, friso, w, forma="lamina", quilha=.50, linhas=11, cols=7, esp=.007)
    folha(h, na_face(0, 1.570, .012), [0, -1, .02], [0, 0, 1], .078, .056, placa2, w, forma="cristal", friso=friso, r=.0042, quilha=.40, linhas=8, cols=7)
    return h, w


def base(b, breu, malha, placa, placa2, friso, abdomen=True):
    t, p, g, f = (Moldes(b) for _ in range(4))
    t.camisa(breu, "Malha", folga=.013, manga=1.93, bufa=.005, gola=1.462, dobras=.4)
    t.couraca(placa, friso=friso, folga=.030, quilha=.018, peito=.034, abdomen=abdomen)
    peitoral = t.ult
    for y, l in ((1.165, .120), (1.115, .112), (1.065, .106)):
        for tr in espelho(curva([(0, y - .040), (l * .5, y - .012), (l, y + .012)], 14)):
            risca(t, peitoral, [tr], friso, .0052)
    t.gorjal(placa2, y1=1.422, friso=friso)
    t.copa("lowerarm", placa, .094, frente=(.80, 0, -.60))
    p.calca(malha, ate=.10, larga=.004, dobras=.5)
    p.escarcela(placa, friso, centros=(math.pi,), meia=.46, y0=.985, y1=.76, laminas=2, folga=.046, abre=.070, bico=.045)
    coxote(p, placa * .95, friso, malha)
    joelheira(p, placa2, friso, .104, .034, .050, folga=.012)
    manopla(g, placa, friso, breu, .24, 0, True)
    f.bota(breu * 1.3, alto=.12, folga=.014, mat="Metal", rugas=0, bico=placa)
    f.bracadeira(.12, .90, breu * 1.4, parte="lowerleg", folga=.024, abre0=.012, abre1=.008, nervura=.0)
    caneleira(f, placa, friso, .10, .92, .10, .036)
    escarpe(f, placa2, friso)
    return t, p, g, f, peitoral


def cinturao(p, couro, friso, luz, tam=(.030, .034)):
    p.cinto(couro, None, folga=.062, alt=.040)
    for s in (-1, 1):
        p.cinto(friso, None, folga=.065, y=1.012 + s * .042, alt=.0075, mat="Metal")
    w = p.b.osso(1, hips=1)
    for k in range(5):
        for sg in (-1, 1):
            p.bola(p.no_tronco(1.012, sg * (.42 + .20 * k), .070), .0085, w, friso * 1.1, "Metal", 8, 5)
    c = p.no_tronco(1.010, 0.0, .082)
    gema(p, c + [0, 0, .008], [0, 0, 1], tam, w, friso, luz, aro=.0080)
    acende(p)
    return c, w


def acende(m, n0=0):
    """as pedras do set brilham mais que as comuns"""
    for q in m.pecas[n0:]:
        if q.mat == "Brilho":
            q.mat = "Luz"


def painel(p, cor, friso, y1=.33, meia=.27, ponta=.09):
    p.saia(cor * .55, 1.0, y1 + .08, -meia - .17, meia + .17, folga=.040, roda=.098, pregas=7, fundo=.012, ponta=.05, cols=27, linhas=18)
    p.vies(friso * .8, .0060)
    p.saia(cor, 1.0, y1, -meia, meia, folga=.058, roda=.112, pregas=5, fundo=.010, ponta=ponta, cols=23, linhas=22, esp=.008)
    pano = p.ult
    p.vies(friso, .0095)
    margem(p, pano, 2, friso * .85, .0036)
    return pano


def ponta_presa(m, P, L, nome, W, fio, conta, r=.010):
    """conta de pedra pendurada num fio"""
    n0 = len(m.pecas)
    P = np.asarray(P, float)
    m.tubo(np.array([P, P - [0, L * .5, 0], P - [0, L, 0]]), .0026, W, fio, "Metal", seg=5)
    m.bola(P - [0, L + r * 1.4, 0], (r, r * 1.7, r), W, conta, "Luz", 8, 7)
    solta(m, n0, nome, P, P - [0, L + r * 2, 0], "pende", .12)


def eixos(o, c0):
    nn = un(o - c0)
    u = un(np.cross([0, 0, 1.0], nn))
    return nn, u, np.cross(nn, u)


def flor(m, c, n, R, W, rosa, ouro, luz):
    """flor de cerejeira: cinco pétalas, cinco sépalas de ouro e o miolo aceso"""
    n = un(n)
    u = un(np.cross([0, 1.0, .01], n))
    v = np.cross(n, u)
    for i in range(5):
        a = TAU * i / 5
        d = u * math.sin(a) + v * math.cos(a)
        e = u * math.sin(a + TAU / 10) + v * math.cos(a + TAU / 10)
        folha(m, c + e * R * .20 - n * .003, e, n, R * 1.02, R * .34, ouro, W, forma="lamina", quilha=.3, linhas=6, cols=5)
        folha(m, c + d * R * .10 + n * .005, d + n * .22, n, R, R * .92, rosa * .72, W, mat="Pano", forma="pena", quilha=-.16, ponta=np.clip(rosa * 1.25, 0, 1), linhas=8, cols=7, esp=.004)
    n0 = len(m.pecas)
    gema(m, c + n * R * .16, n, (R * .22, R * .22), W, ouro, luz, aro=R * .07)
    acende(m, n0)


# ------------------------------------------------------------------ Coroa do Bosque Eterno
def jade_lendario(b):
    breu, mata, jade, claro = col("#10302c"), col("#0f5a3f"), col("#178a5c"), col("#8fe3b4")
    ouro, marfim, rosa, luz = col("#dda03c"), col("#f3dfa0"), col("#f28fa8"), col("#4dffc8")
    verdes = [jade, mata * 1.2, claro * .75, jade * 1.15]
    t, p, g, f, placa = base(b, breu, breu * .8, mata, jade, ouro)
    peito = b.osso(1, chest=1)

    # peito: ramos de folha que abrem do coração de jade
    c, n, _ = ponto(placa, 1.292, 0.0)
    for sg in (-1, 1):
        for i, (an, L, lar) in enumerate(((.50, .150, .046), (.90, .165, .050), (1.28, .150, .048), (1.72, .118, .042))):
            folha(t, c + n * (.020 - .002 * i), [sg * math.sin(an), math.cos(an), -.06 - .05 * i], n, L, lar, verdes[(i + 2) % 4], peito, forma="folha", friso=ouro, nervo=ouro, r=.0036, quilha=.30, dobra=-.034, linhas=10, cols=7)
    for i in range(10):
        a = TAU * i / 10
        folha(t, c + n * .016, [math.sin(a), math.cos(a), -.10], n, .054, .020, ouro, peito, forma="lamina", quilha=.45, linhas=6, cols=5)
    gema(t, c + n * .020, n, (.026, .034), peito, ouro, luz, aro=.0075)
    folha(t, c - [0, .036, 0] + n * .012, [0, -1, .02], n, .110, .036, claro, peito, forma="cristal", friso=ouro, r=.0040, quilha=.35)

    # ombros: casca, leque de folhas de pé, flor e galho dourado
    S, c0 = ombro_nobre(t, mata * 1.15, ouro, jade, rr=.168, largo=1.30, laminas=3, dentes=.075)
    for s, sg in (("l", 1), ("r", -1)):
        W, A, cc = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), wombro(b, s, True), c0 * [sg, 1, 1]
        n0 = len(t.pecas)
        for i, (z, L, lar, ab) in enumerate(((.060, .150, .066, .85), (.022, .215, .078, .62), (-.022, .255, .084, .50), (-.066, .215, .078, .62), (-.104, .150, .066, .85))):
            folha(t, np.array([sg * (.236 - .006 * abs(i - 2)), 1.444 - .014 * abs(i - 2), z]), [sg * ab, 1, z * 3], [sg, -.35, .30], L, lar, verdes[i % 4], A, dobra=.030, forma="folha", friso=ouro, nervo=ouro, r=.0044, quilha=.26, linhas=11, cols=7, ponta=claro)
        solta_grupos(t, n0, "jade" + s, 1)
        o = S(sg, .74, .10, .202)
        nn, u, v = eixos(o, cc)
        flor(t, o + nn * .004, nn + [0, 0, .35], .064, W, rosa, ouro, luz)
        flor(t, S(sg, 1.22, .42, .196), [sg, .1, .8], .036, W, rosa, ouro, luz)
        P = np.array([(0, 0, 0), (.050, .050, -.018), (.078, .120, -.030), (.070, .200, -.022)]) * [sg, 1, 1] + S(sg, .98, -.35, .188)
        galho(t, P, .0150, .0026, W, ouro, "Metal", ponta=marfim)
        galho(t, np.array([P[1], P[1] + [sg * .040, .030, -.040], P[1] + [sg * .052, .086, -.056]]), .0100, .0022, W, ouro, "Metal", ponta=marfim)

    # manto esmeralda: árvore de ouro, folhas na barra
    t.capa(mata * 1.15, y0=1.415, y1=.19, larga=.40, mat="Pano", longe=.078, fundo=.032)
    pano = t.ult
    t.vies(ouro, .0095)
    margem(t, pano, 2, ouro * .85, .0050)
    camadas(t, pano, [(.955, 13), (.90, 12)], .100, .058, verdes, mat="Pano", ponta=marfim, nervo=ouro, r=.0026, a0=.05, a1=.95, sai=.06, dobra=.006, seed=11)
    for tr in ([(0, .56), (0, .78), (0, 1.03)], *[x for e in ([(0, .70), (.060, .78), (.085, .89)], [(0, .78), (.052, .86), (.060, .97)], [(0, .87), (.030, .95), (.028, 1.04)], [(.060, .78), (.100, .80), (.128, .85)], [(0, .57), (.050, .54), (.105, .55)], [(0, .57), (.026, .52), (.044, .48)]) for x in espelho(e)]):
        risca(t, pano, [curva(tr, 16)], ouro, .0062, "Pano", .006, -1)
    risca(t, pano, [arco(0, .78, .185, 0, TAU, 44, ry=.300)], ouro * .85, .0055, "Pano", .006, -1)

    # quadril: abas de folha dos dois lados do painel
    for a0, a1 in ((.42, 1.75), (-1.75, -.42)):
        p.saia(breu * 1.2, 1.0, .60, a0, a1, folga=.046, roda=.110, pregas=4, fundo=.006, ponta=.04, cols=21, linhas=16)
        pn = p.ult
        camadas(p, pn, [(.80, 6), (.52, 5), (.24, 5)], .185, .092, verdes, mat="Metal", friso=ouro, nervo=ouro, r=.0036, a0=.06, a1=.94, sai=.10, dobra=.004, linhas=9, cols=7, seed=5)
    pano = painel(p, mata * .9, ouro, .33)
    for y in (.80, .68, .56, .44):
        for tr in espelho(curva([(0, y - .030), (.030, y), (.046, y + .040), (.012, y + .020), (0, y - .030)], 14)):
            risca(p, pano, [tr], ouro, .0040, "Pano", .006)
    c, w = cinturao(p, col("#3b2a1f"), ouro, luz)
    for i in range(8):
        a = TAU * i / 8
        folha(p, c, [math.sin(a), math.cos(a), -.22], [0, 0, 1], .070, .034, verdes[i % 4], w, forma="folha", friso=ouro, r=.0028, quilha=.3, linhas=7, cols=5)

    # antebraço e canela: três folhas e a pedra
    for s, sg in (("l", 1), ("r", -1)):
        fm, W = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0), b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        c = fm(np.array([.52]), np.array([sg * math.pi / 2]), np.array([.066]))[0]
        for i, (an, L) in enumerate(((0, .200), (.42, .165), (-.42, .165))):
            folha(g, c, -ax * math.cos(an) + np.array([sg * .20, 0, math.sin(an)]), [sg, 0, 0], L, .052, verdes[i], W, forma="folha", friso=ouro, nervo=ouro, r=.0034, linhas=9, cols=7, ponta=claro)
        gema(g, c + [sg * .010, 0, 0], [sg, .1, 0], (.017, .023), W, ouro, luz, aro=.0055)
        fm, W = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0), b.osso(1, **{"lowerleg_" + s: 1})
        c = fm(np.array([.30]), np.array([0.0]), np.array([.062]))[0]
        for i, (an, L) in enumerate(((0, .150), (.55, .120), (-.55, .120))):
            folha(f, c, [math.sin(an), -math.cos(an), .04], [0, .1, 1], L, .046, verdes[i], W, forma="folha", friso=ouro, nervo=ouro, r=.0032, linhas=9, cols=7)
        gema(f, c + [0, 0, .006], [0, .1, 1], (.016, .022), W, ouro, luz, aro=.0052)
    acende(t), acende(g), acende(f)

    # elmo: galhada de ouro, coroa de folhas, flores e contas
    h, w = elmo(b, mata * 1.1, jade, breu, ouro, luz)
    for k in range(13):
        a = -1.45 + 2.9 * k / 12
        L = .175 - .060 * abs(a) / 1.45 + .030 * (k % 2 == 0)
        folha(h, na_face(a, 1.850, .018), [math.sin(a) * .34, 1, math.cos(a) * .16], fora(a, .15), L, .056, verdes[k % 4], w, forma="folha", friso=ouro, nervo=ouro, r=.0036, dobra=.016, linhas=9, cols=7, ponta=claro)
    for sg in (-1, 1):
        o = na_face(1.08 * sg, 1.875, .004)
        for pts, r0 in (([(0, 0, 0), (.050, .070, -.024), (.112, .140, -.046), (.140, .230, -.040), (.124, .320, -.018)], .0220), ([(.066, .090, -.030), (.076, .150, .022), (.066, .205, .050)], .0140),
                        ([(.112, .140, -.046), (.176, .176, -.056), (.212, .240, -.050)], .0135), ([(.138, .225, -.040), (.180, .275, -.014), (.186, .325, .006)], .0100)):
            galho(h, np.array(pts) * [sg, 1, 1] + o, r0, .0028, w, ouro, "Metal", n=14, seg=8, ponta=marfim)
        flor(h, na_face(.98 * sg, 1.850, .040), fora(.80 * sg, .2), .048, w, rosa, ouro, luz)
        flor(h, o + [sg * .112, .150, -.022], [sg * .3, .1, 1], .030, w, rosa, ouro, luz)
        ponta_presa(h, o + [sg * .176, .172, -.056], .085, "jadea" + "rl"[sg > 0], w, ouro, luz)
        ponta_presa(h, o + [sg * .120, .148, -.046], .060, "jadeb" + "rl"[sg > 0], w, ouro, luz, .008)
    n0 = len(h.pecas)
    gema(h, na_face(0, 1.846, .036), [0, .15, 1], (.022, .036), w, ouro, luz, aro=.0065)
    acende(h, n0)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Soberano do Sol Negro
def onix_lendario(b):
    breu, onix, azul, ceu = col("#14122a"), col("#1c2148"), col("#2a45a4"), col("#38b6ea")
    ouro, claro, vinho, luz = col("#dd8a2a"), col("#ffd873"), col("#8c1a2e"), col("#ff7a34")
    penas = [azul, azul * .75, ceu * .85, onix * 1.5]
    t, p, g, f, placa = base(b, breu, breu * .8, azul * .80, azul * 1.1, ouro)
    peito = b.osso(1, chest=1)

    # peito: asas abertas sobre a couraça e o sol negro no meio
    c, n, _ = ponto(placa, 1.285, 0.0)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.62, .175), (.86, .185), (1.10, .180), (1.36, .160), (1.64, .130))):
            folha(t, c + n * (.022 - .003 * i), [sg * math.sin(an), math.cos(an), -.06 - .05 * i], n, L, .046, (ceu, azul * 1.25, ceu * .8, azul * 1.25, ceu)[i], peito, forma="pena", friso=ouro, nervo=ouro * .8, r=.0032, quilha=.26, dobra=-.040, linhas=10, cols=7)
    for i in range(16):
        a = TAU * i / 16
        folha(t, c + n * .022 + np.array([math.sin(a), math.cos(a), 0]) * .024, [math.sin(a), math.cos(a), -.10], n, (.062, .038)[i % 2] * (1.7 if i == 8 else 1), .018, (claro, ouro)[i % 2], peito, forma="lamina", quilha=.45, linhas=6, cols=5)
    gema(t, c + n * .028, n, (.031, .031), peito, ouro, luz, aro=.0085)

    # ombros: disco solar e asa de aço que sobe
    S, c0 = ombro_nobre(t, onix * 1.2, ouro, azul, rr=.170, largo=1.32, laminas=3)
    for s, sg in (("l", 1), ("r", -1)):
        W, A, cc = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), wombro(b, s, True), c0 * [sg, 1, 1]
        n0 = len(t.pecas)
        for fi, (raiz, cores, fr) in enumerate((((.236, 1.436, -.030), penas, .0040), ((.246, 1.426, .012), penas[2:] + penas[:2], .0034))):
            for i, (el, L, lar) in enumerate(((1.16, .290, .056), (.90, .315, .058), (.64, .300, .056), (.38, .262, .052), (.12, .212, .048))):
                k = .66 if fi else 1.0
                folha(t, np.array(raiz) * [sg, 1, 1] + [sg * .010 * i, -.014 * i, .004 * i], [sg * math.cos(el), math.sin(el), -.26], [sg * -.1, .1, 1], L * k, lar * (.86 if fi else 1), cores[i % len(cores)], A,
                      forma="pena", friso=ouro, nervo=ouro * .85, r=fr, dobra=-.026, quilha=.22, linhas=11, cols=7)
        solta_grupos(t, n0, "onix" + s, 1)
        o = S(sg, .78, .16, .202)
        nn, u, v = eixos(o, cc)
        nn = un(nn + [0, 0, .45])
        u = un(np.cross([0, 1.0, 0], nn))
        v = np.cross(nn, u)
        for i in range(14):
            d = u * math.sin(TAU * i / 14) + v * math.cos(TAU * i / 14)
            folha(t, o + d * .036 + nn * .008, d - nn * .20, nn, (.046, .030)[i % 2], .018, claro if i % 2 == 0 else ouro, W, forma="lamina", quilha=.45, linhas=6, cols=5)
        gema(t, o + nn * .012, nn, (.034, .034), W, ouro, luz, aro=.0095)

    # manto carmesim com o eclipse
    t.capa(vinho * 1.25, y0=1.415, y1=.18, larga=.40, mat="Pano", longe=.078, fundo=.030)
    pano = t.ult
    t.vies(ouro, .0100)
    margem(t, pano, 2, ouro * .85, .0055)
    margem(t, pano, 4, breu, .0050)
    risca(t, pano, sol(0, .88, .200, 24), ouro, .0068, "Pano", .006, -1)
    for r_, e_, co in ((.112, .0085, breu), (.076, .0110, breu), (.040, .0120, breu), (.128, .0060, claro)):
        risca(t, pano, [arco(0, .88, r_, 0, TAU, 40)], co, e_, "Pano", .007, -1)
    for y in (.52, .43, .34):
        w_ = .13 + (.52 - y) * .30
        for tr in espelho(curva([(0, y - .060), (w_ * .55, y - .022), (w_, y + .034)], 14)):
            risca(t, pano, [tr], ouro * .85, .0052, "Pano", .006, -1)

    # quadril: lâminas de ônix e o painel do sol
    p.escarcela(onix * 1.2, ouro, centros=(-1.06, 1.06), meia=.54, y0=.985, y1=.62, laminas=4, folga=.044, abre=.118, bico=.040)
    for a0, a1 in ((.30, .74), (-.74, -.30)):
        p.saia(azul, 1.0, .46, a0, a1, folga=.064, roda=.125, pregas=2, fundo=.004, ponta=.07, cols=13, linhas=18, esp=.009)
        pn = p.ult
        p.vies(ouro, .0080)
        margem(p, pn, 2, ouro * .8, .0032)
    pano = painel(p, onix * 1.3, ouro, .28, .25, .10)
    risca(p, pano, sol(0, .62, .060, 12), claro, .0050, "Pano", .006)
    risca(p, pano, [[(0, .80), (.028, .755), (0, .71), (-.028, .755), (0, .80)], [(0, .52), (.022, .48), (0, .40), (-.022, .48), (0, .52)]], ouro, .0046, "Pano", .006)
    c, w = cinturao(p, breu * 1.2, ouro, luz)
    for i in range(12):
        a = TAU * i / 12
        d = np.array([math.sin(a), math.cos(a), 0])
        folha(p, c + d * .030, d - [0, 0, .25], [0, 0, 1], (.048, .030)[i % 2], .018, (claro, ouro)[i % 2], w, forma="lamina", quilha=.4, linhas=5, cols=5)

    for s, sg in (("l", 1), ("r", -1)):
        fm, W = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0), b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        c = fm(np.array([.58]), np.array([sg * math.pi / 2]), np.array([.066]))[0]
        for i, (an, L) in enumerate(((-.10, .215), (-.42, .190), (-.74, .155), (-1.06, .120))):      # asa do punho
            folha(g, c, -ax * math.cos(an) + np.array([sg * .24, 0, math.sin(an)]), [sg, 0, 0], L, .042, penas[i % 3], W, forma="pena", friso=ouro, nervo=ouro * .8, r=.0030, linhas=9, cols=7)
        gema(g, c + [sg * .012, 0, 0], [sg, .1, 0], (.021, .021), W, ouro, luz, aro=.0062)
        fm, W = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0), b.osso(1, **{"lowerleg_" + s: 1})
        for tt in (.40, .58, .74):
            u = np.linspace(-1, 1, 15)
            f.tubo(fm(tt - .07 * (1 - np.abs(u)), u * 1.2, .046 + .018 * np.clip(1 - np.abs(u) * 2.4, 0, 1)), .0050, W, ouro, "Metal", seg=5)
        c = fm(np.array([.24]), np.array([0.0]), np.array([.062]))[0]
        for i in range(8):
            a = TAU * i / 8
            folha(f, c, [math.sin(a), math.cos(a), -.12], [0, .1, 1], (.050, .034)[i % 2], .016, (claro, ouro)[i % 2], W, forma="lamina", quilha=.4, linhas=5, cols=5)
        gema(f, c + [0, 0, .006], [0, .1, 1], (.018, .018), W, ouro, luz, aro=.0055)
        o = fm(np.array([.30]), np.array([sg * 1.75]), np.array([.034]))[0]
        for i, (el, L) in enumerate(((1.15, .130), (.75, .125), (.35, .100))):
            folha(f, o, [sg * .35, math.sin(el), -math.cos(el)], [sg, 0, .2], L, .038, penas[i], W, forma="pena", friso=ouro, r=.0030, linhas=8, cols=5)
    acende(t), acende(g), acende(f)

    # elmo: auréola de sol atrás, orelhas de chacal, faixas laterais e o disco na testa
    h, w = elmo(b, onix * 1.5, azul, breu, ouro, luz)
    O, R = np.array([0, 1.830, -.205]), .232
    a = np.linspace(0, TAU, 73)
    aro = lambda r, z=0.0: O + np.stack([np.sin(a) * r, np.cos(a) * r, 0 * a + z], -1)
    h.tubo(aro(R), .0125, w, ouro, "Metal", seg=9, tampa=False)
    h.tubo(aro(R - .024, .004), .0052, w, luz, "Luz", seg=7, tampa=False)
    h.tubo(aro(R - .044), .0060, w, ouro * .85, "Metal", seg=7, tampa=False)
    for i in range(24):
        q = TAU * i / 24
        if abs(math.cos(q) + 1) < .20:              # embaixo fica o pescoço
            continue
        d = np.array([math.sin(q), math.cos(q), 0])
        folha(h, O + d * (R + .006), d, [0, 0, 1], (.105, .048, .070, .048)[i % 4], (.032, .020, .024, .020)[i % 4], claro if i % 4 == 0 else ouro, w, forma="lamina", quilha=.35, linhas=7, cols=5)
        h.tubo(np.array([O + d * (R - .044), O + d * R]), .0040, w, ouro, "Metal", seg=5)
    for q in (0, .8, -.8, 1.9, -1.9):                 # braços que seguram a auréola no casco
        d = np.array([math.sin(q), math.cos(q), 0])
        fim = np.array([math.sin(q) * .105, 1.800 + math.cos(q) * .105, -.165])
        h.tubo(curva([O + d * (R - .044), (O + d * .15 + fim) / 2 - [0, 0, .004], fim], 9), .0070, w, ouro * .9, "Metal", seg=6)
    for sg in (-1, 1):
        o = na_face(.78 * sg, 1.875, .004)
        folha(h, o, [sg * .26, 1, -.10], [sg * .25, 0, 1], .190, .084, onix * 1.4, w, forma="lamina", friso=ouro, r=.0052, quilha=.20, linhas=11, cols=7)
        folha(h, o + [sg * .003, .020, .012], [sg * .26, 1, -.10], [sg * .25, 0, 1], .135, .044, vinho * 1.5, w, forma="lamina", quilha=.20, linhas=9, cols=5)
        for i, (el, L) in enumerate(((.95, .165), (.62, .180), (.30, .165), (-.02, .130))):
            folha(h, na_face(1.42 * sg, 1.760 - .022 * i, .016), [sg * .55 * math.cos(el), math.sin(el), -.62 * math.cos(el)], [sg, 0, .35], L, .044, penas[i % 3], w, forma="pena", friso=ouro, nervo=ouro * .8, r=.0034, dobra=.012, linhas=9, cols=7)
        for k in range(4):                          # faixa lamelada, da têmpora ao ombro
            y0 = 1.690 - .052 * k
            u, q = np.linspace(-1, 1, 7)[None, :], np.linspace(0, 1, 4)[:, None]
            G = na_face(sg * (1.20 + .24 * u), y0 - .058 * q, .030 + .006 * k + .006 * q)
            lamina(h, G, w, (azul, onix * 1.4)[k % 2], ouro, centro=(0, y0, CZ), r=.0042, esp=.007)
        for i, x in enumerate((1.05, 1.35)):
            ponta_presa(h, na_face(x * sg, 1.480, .060), .034, "onix%d%s" % (i, "rl"[sg > 0]), w, ouro, luz, .008)
    c, n = na_face(0, 1.880, .034), un([0, .22, 1])
    for i in range(16):
        q = TAU * i / 16
        d = np.array([math.sin(q), math.cos(q), -.20 * math.cos(q)])
        folha(h, c + d * .032, d, n, (.052, .032)[i % 2], .018, (claro, ouro)[i % 2], w, forma="lamina", quilha=.45, linhas=6, cols=5)
    n0 = len(h.pecas)
    gema(h, c + n * .008, n, (.034, .034), w, ouro, luz, aro=.0090)
    acende(h, n0)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ Tridente das Profundezas
def mare_lendaria(b):
    breu, fundo, mar, gelo = col("#0f1a35"), col("#1b3a70"), col("#2a63b4"), col("#a5dcfb")
    prata, espuma, verde, luz = col("#a9c4d6"), col("#eaf8ff"), col("#12b0ac"), col("#3df0ff")
    esc = [mar, fundo * 1.2, verde * .85]
    t, p, g, f, placa = base(b, breu, breu * .9, fundo, mar, prata, False)
    peito = b.osso(1, chest=1)

    # peito: barriga de escamas, ondas de prata e a pérola do fundo
    camadas(t, placa, [(.95, 28), (.86, 28), (.77, 28), (.68, 28), (.59, 28)], .058, .050, esc, forma="pena", mat="Metal", ponta=gelo, sai=.10, dobra=0, varia=.05, linhas=5, cols=5, quilha=.22, volta=True, topo=.002)
    c, n, _ = ponto(placa, 1.288, 0.0)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.66, .165), (1.02, .180), (1.38, .160), (1.76, .125))):
            folha(t, c + n * (.022 - .003 * i), [sg * math.sin(an), math.cos(an), -.06 - .05 * i], n, L, .052, (mar, verde * .9, mar * .8, fundo * 1.3)[i], peito, forma="lamina", friso=prata, r=.0036, quilha=.26, dobra=-.038, linhas=10, cols=7, ponta=gelo)
    gema(t, c + n * .024, n, (.029, .037), peito, prata, luz, aro=.0085)
    for i in range(10):
        a = TAU * i / 10
        t.bola(c + n * .022 + np.array([math.sin(a) * .047, math.cos(a) * .056, 0]), .0070, peito, espuma, "Metal", 8, 6)
    folha(t, c - [0, .042, 0] + n * .014, [0, -1, .02], n, .120, .034, gelo, peito, forma="cristal", friso=prata, r=.0038, quilha=.35)

    # ombros: casca de concha, cristais do abismo e barbatana
    S, c0 = ombro_nobre(t, fundo * 1.15, prata, mar, rr=.170, largo=1.32, laminas=3, dentes=.065)
    for s, sg in (("l", 1), ("r", -1)):
        W, A, cc = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), wombro(b, s, True), c0 * [sg, 1, 1]
        for i, (ph, psi, L, lar) in enumerate(((.12, .10, .215, .058), (.34, -.30, .180, .052), (.40, .38, .150, .048), (.62, -.05, .165, .050), (.86, -.42, .125, .042), (.90, .30, .105, .038))):
            o = S(sg, ph, psi, .168)
            d = un(o - cc) * [.75, 1.25, .8]
            for k in (-1, 1):                        # cristal: duas lâminas costas com costas
                x = folha(t, o, d, [0, .1 * k, k], L, lar, (verde, gelo * .8, mar * 1.2)[i % 3], A, forma="cristal", quilha=.42, ponta=espuma, linhas=9, cols=5, esp=.004)
                if i in (0, 3):
                    x[0].mat = "Luz"
        n0 = len(t.pecas)
        leque(t, S(sg, .86, -.10, .184), [0, 0, -1], [sg * 1.1, 1, 0], -.35, 1.20, lambda k: .130 + .070 * math.sin(math.pi * min(k * .9 + .15, 1)), 5, W, mar, verde, prata, curva_=.022 * sg)
        solta_grupos(t, n0, "mare" + s, 1)
        o = S(sg, .80, .34, .200)
        nn = un(un(o - cc) + [0, 0, .5])
        gema(t, o + nn * .010, nn, (.029, .029), W, prata, luz, aro=.0090)

    # manto das ondas: espuma na barra e o tridente
    t.capa(col("#0e5570"), y0=1.415, y1=.20, larga=.41, mat="Pano", longe=.078, fundo=.036)
    pano = t.ult
    t.vies(prata, .0090)
    camadas(t, pano, [(.965, 17), (.925, 16), (.885, 15)], .070, .078, [espuma * .92, verde, mar], forma="pena", mat="Pano", a0=.03, a1=.97, sai=.05, dobra=.004, varia=.08, seed=8, quilha=.16)
    for k, y in enumerate((.50, .44)):
        x = np.linspace(-.25, .25, 60)
        risca(t, pano, [np.stack([x, y + .016 * np.sin(x * 48 + k * 1.4)], 1)], (gelo, verde)[k], .0056, "Pano", .006, -1)
    risca(t, pano, [[(0, .60), (0, .85), (0, 1.14)]], prata, .0095, "Pano", .007, -1)
    for tr in espelho(curva([(0, .885), (.070, .900), (.098, .960), (.088, 1.080)], 24)):
        risca(t, pano, [tr], prata, .0080, "Pano", .007, -1)
    for x, y in ((0, 1.17), (.086, 1.105), (-.086, 1.105)):
        risca(t, pano, [[(x - .022, y - .030), (x, y + .018), (x + .022, y - .030), (x, y - .016), (x - .022, y - .030)]], espuma, .0055, "Pano", .007, -1)
    risca(t, pano, [arco(0, .90, .170, .55, TAU - .55, 44, ry=.290)], prata * .8, .0050, "Pano", .006, -1)

    # quadril: abas de escama grande e o painel das ondas
    for a0, a1 in ((.42, 1.75), (-1.75, -.42)):
        p.saia(breu * 1.3, 1.0, .58, a0, a1, folga=.046, roda=.118, pregas=3, fundo=.004, ponta=.05, cols=21, linhas=16)
        pn = p.ult
        camadas(p, pn, [(.84, 6), (.66, 6), (.48, 5), (.30, 5), (.12, 5)], .118, .098, esc, forma="pena", mat="Metal", friso=prata, r=.0032, ponta=gelo, a0=.05, a1=.95, sai=.08, dobra=.003, varia=.05, linhas=8, cols=7, seed=9)
    pano = painel(p, fundo, prata, .33)
    for k in range(4):
        x = np.linspace(-.060, .060, 24)
        risca(p, pano, [np.stack([x, .50 + .045 * k + .010 * np.sin(x * 90 + k)], 1)], (gelo, verde)[k % 2], .0038, "Pano", .006)
    risca(p, pano, [[(0, .68), (0, .85)], curva([(-.036, .82), (-.032, .755), (0, .735), (.032, .755), (.036, .82)], 18)], prata, .0052, "Pano", .006)
    c, w = cinturao(p, breu * 1.3, prata, luz)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.95, .082), (1.45, .092), (1.95, .072))):
            folha(p, c, [sg * math.sin(an), math.cos(an), -.28], [0, 0, 1], L, .032, (gelo, mar * 1.3, verde)[i], w, forma="lamina", friso=prata, r=.0026, quilha=.40, linhas=7, cols=5)

    for s, sg in (("l", 1), ("r", -1)):
        fm, W = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0), b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        c = fm(np.array([.60]), np.array([sg * math.pi / 2]), np.array([.064]))[0]
        leque(g, c, -ax, [sg, .1, -.25], .15, 1.15, lambda k: .185 - .050 * k, 4, W, mar, verde, prata, r=.0048, curva_=0)
        gema(g, c + [sg * .010, 0, .006], [sg, .1, .1], (.018, .023), W, prata, luz, aro=.0060)
        fm, W = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0), b.osso(1, **{"lowerleg_" + s: 1})
        for j, (tt, n_) in enumerate(((.74, 3), (.62, 4), (.50, 5), (.38, 4))):
            for k in range(n_):
                u = (k - (n_ - 1) / 2) * .34
                folha(f, fm(np.array([tt]), np.array([u]), np.array([.056 - .008 * abs(u)]))[0], [u * .25, -1, .06], [u, .15, 1], .064, .042, esc[(j + k) % 3], W, forma="pena", quilha=.22, linhas=5, cols=5, ponta=gelo)
        o = fm(np.array([.34]), np.array([sg * 1.9]), np.array([.032]))[0]
        leque(f, o, [sg * .5, 0, -1], [sg * .15, 1, 0], .25, 1.35, lambda k: .080 + .065 * math.sin(math.pi * (k * .8 + .1)), 4, W, mar, verde, prata, r=.0044, curva_=0)
        c = fm(np.array([.22]), np.array([0.0]), np.array([.064]))[0]
        gema(f, c, [0, .1, 1], (.017, .023), W, prata, luz, aro=.0056)
    acende(t), acende(g), acende(f)

    # elmo: coroa de tridente, barbatanas nas têmporas e fios de pérola
    h, w = elmo(b, fundo * 1.15, mar, breu, prata, luz)
    for x, L, lar, ab in ((0, .300, .066, 0), (.44, .245, .062, .22), (-.44, .245, .062, -.22)):
        o = na_face(x, 1.850, .020)
        for k in (1, -1):
            folha(h, o, [ab, 1, -.12], [math.sin(x) * .6 * k, 0, k], L, lar, mar * 1.1, w, forma="cristal", friso=prata if k > 0 else None, r=.0050, quilha=.30, linhas=12, cols=7, ponta=gelo)
        q = folha(h, o + [ab * .03, .034, .013], [ab, 1, -.12], [math.sin(x) * .6, 0, 1], L * .72, lar * .40, luz, w, forma="cristal", quilha=.55, linhas=9, cols=5, ponta=espuma)
        q[0].mat = "Luz"
    for sg in (-1, 1):
        h.tubo(curva([na_face(0, 1.852, .028), na_face(.24 * sg, 1.838, .030), na_face(.46 * sg, 1.858, .030)], 14), .0095, w, prata, "Metal", seg=8)
        o = na_face(1.30 * sg, 1.735, .010)
        n0 = len(h.pecas)
        leque(h, o, [sg * .55, 0, -1], [sg * .35, 1, 0], .0, 1.55, lambda k: .165 + .095 * math.sin(math.pi * (k * .75 + .12)), 6, w, mar, verde, prata, r=.0056, curva_=.014 * sg)
        solta_grupos(h, n0, "mare" + "rl"[sg > 0], 1)
        n0 = len(h.pecas)
        gema(h, o + fora(1.30 * sg) * .012, fora(1.30 * sg), (.022, .022), w, prata, luz, aro=.0070)
        acende(h, n0)
        for i, L in enumerate((.075, .050)):
            ponta_presa(h, na_face((1.18 + .16 * i) * sg, 1.690, .030), L, "mare%d%s" % (i, "rl"[sg > 0]), w, prata, luz, .008)
    th = np.linspace(.55, math.pi - .45, 19)          # crista de barbatana, da testa à nuca
    P = np.stack([0 * th, 1.800 + np.sin(th) * .178, np.cos(th) * .180 + CZ], -1)
    alto = .020 + .060 * np.sin(np.linspace(.1, 1, 19) * math.pi) ** .8 * (1 + .18 * np.cos(np.arange(19) * math.pi))
    T_ = P + np.stack([0 * th, np.sin(th), np.cos(th) - .35], -1) * alto[:, None]
    h.grade(np.stack([P, (P + T_) / 2, T_]), np.broadcast_to(w[0], (3, 19, len(b.bones))), verde, "Metal", False, esp=.010, vinco=40)
    h.tubo(T_, .0060, w, prata, "Metal", seg=7)
    h.tubo(P, .0095, w, prata, "Metal", seg=8)
    n0 = len(h.pecas)
    gema(h, na_face(0, 1.838, .040), [0, .15, 1], (.019, .028), w, prata, luz, aro=.0065)
    acende(h, n0)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


LENDARIAS = dict(jade_lendario=jade_lendario, onix_lendario=onix_lendario, mare_lendaria=mare_lendaria)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or LENDARIAS:
        for peca, m in LENDARIAS[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
