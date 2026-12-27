"""Roupas dos NPCs manequins (mesmo corpo do jogador). Uso:
    python tools/alfaiate/npcs.py [guarda cavaleiro capitao ferreiro mercador mago marinheiro pescador rei]
Grava assets/characters/hero/uniforms/<papel>.glb; quem veste é scripts/player/npc_uniform.gd.
Material "PanoTinto": a cor do vértice é só o tom, a cor vem do morador."""
import sys
from moldes import *

OUT = os.path.join(ROOT, "assets/characters/hero/uniforms")
CREME, OURO, FERRO, ACO = col("#d9c7a0"), col("#dcae48"), col("#767b85"), col("#a4aab6")
COURO, ESCURO = col("#7a4f31"), col("#3b281c")
CALCA = col("#4b4038")
FACE = np.array([0, 1.66, -.03])


def guarda(b):
    m = Moldes(b)
    gib = col("#c0a672")

    def quilt(P):
        return gib
    m.camisa(quilt, folga=.026, manga=1.40, bufa=.004, dobras=.45, barra=1.0, gola=1.455, gomos=20)
    m.camisa(col("#6d5b45"), folga=.010, manga=1.95, bufa=.0, fica=so_punho)
    m.calca(CALCA)
    m.bota(COURO, alto=.10, dobra=COURO * .62, tiras=ESCURO)
    m.saia(gib, 1.02, .66, folga=.024, roda=.085, pregas=9, fundo=.012, barra=gib * .6, larg_barra=.022, matelasse=22)
    # peitoral de pano da vila: tabardo com friso
    tab(m, .52)
    m.manto(col("#565a64"), 1.500, 1.355, folga=.034, mat="Malha", pregas=0.01, fundo=0, abre=.004, pele=.064)
    m.cinto(ESCURO, folga=.056, alt=.030)
    m.bolsa(.95, COURO, folga=.054)
    m.bolsa(-1.0, COURO * .8, tam=(.036, .044, .026), folga=.054)
    m.ombreira(COURO * 1.05, OURO, 3, r=.130, mat="Couro", largo=1.25, fora=.010, comeco=.02)
    m.bracadeira(.36, .94, COURO, "Couro", folga=.038, abre0=.012, abre1=.004, friso=None)
    for t in (.50, .74):
        m.bracadeira(t - .035, t + .035, ESCURO, "Couro", folga=.046, abre0=0, nervura=0, linhas=4)
    # chapéu de ferro: copa com nervura, aba caída
    n = len(m.pecas)
    _, G = m.torno([(.004, 1.965), (.060, 1.955), (.118, 1.920), (.158, 1.868), (.176, 1.815), (.186, 1.790), (.235, 1.772), (.290, 1.742), (.296, 1.734)],
                   FERRO, "Metal", prof=1.10, vinco=50, mexe=lambda G, a, q: G + np.stack([0 * a, .012 * bell(np.angle(np.exp(2j * (a - math.pi / 2))) / 2, 0, .10) * (q < .55), 0 * a], -1))
    m.tubo(np.vstack([G[-1], G[-1][:1]]), .0085, b.osso(1, head=1), FERRO * .8, "Metal", seg=8, tampa=False)
    m.torno([(.183, 1.822), (.189, 1.806), (.189, 1.794)], ESCURO, "Couro", prof=1.10)
    for k in range(10):
        a = TAU * (k + .5) / 10
        m.bola([math.sin(a) * .193, 1.808, math.cos(a) * .193 * 1.10 - .03], .0085, b.osso(1, head=1), OURO, "Metal", 8, 5)
    assenta(m, .186, 1.10, 1.790, altura=.85, desde=n)
    jugular(m)
    return m


def so_punho(P, V):
    """da camisa de baixo só fica o que aparece: o punho"""
    return np.where(np.abs(P[:, 0]) > .235, 1.02 - P[:, 1], -1.0)


def so_frente(larg=.115, punho=True):
    def f(P, V):
        x = np.abs(P[:, 0])
        frente = np.minimum(larg - np.abs(V[:, 0]), P[:, 2] + .06)
        return np.where(x > .235, (.93 - P[:, 1]) if punho else -1.0, frente)
    return f


def assenta(m, raio, prof, y0, meia=(.130, .157), y1=1.748, altura=.80, aba=1.10, z=-.0375, desde=0, z0=-.030):
    """Ajusta o chapéu ao crânio. O molde foi riscado com a copa de raio `raio` (x prof na frente)
    e boca na altura y0; na linha da testa a cabeça tem .112 de meia largura por .139 de meio
    comprimento, centrada em z = -.0375. `meia` já inclui 1,8 cm de cabelo; y1 = nova altura da
    boca; altura = escala da copa; aba = quanto da aba sobra em relação à copa; desde = primeira
    peça do chapéu em m.pecas; z0 = centro usado no molde."""
    for t in m.pecas[desde:]:
        V = np.array(t.V, float)
        x, h = V[:, 0] / raio, (V[:, 2] - z0) / (raio * prof)
        rho = np.maximum(np.hypot(x, h), 1e-6)
        k = np.where(rho > 1, (1 + (rho - 1) * aba) / rho, 1.0)
        t.V = np.stack([x * k * meia[0], y1 + (V[:, 1] - y0) * altura, h * k * meia[1] + z], 1)


def jugular(m):
    """tira do queixo"""
    for sg in (-1, 1):
        m.tubo([[sg * .131, 1.755, -.02], [sg * .137, 1.66, .005], [sg * .108, 1.565, .035], [sg * .055, 1.512, .075], [0, 1.500, .092]], .0075, m.b.osso(1, head=1), ESCURO, "Couro", seg=8, achata=(1, .5))


def tab(m, y1, larg=.62, folga=.044, emblema=True, ouro=OURO):
    """tabardo da facção: frente e costas, do peito à barra, com friso e escudo da vila"""
    b = m.b
    for c in (0.0, math.pi):
        a = np.linspace(-larg, larg, 23)[None, :]
        y = np.linspace(1.415, 1.0, 22)[:, None]
        # o decote desce no meio; a lateral acompanha o ombro
        yy = y - .025 * np.exp(-(a / .3) ** 2) * sm((y - 1.33) / .08)
        f = ridge(a * 3.1 + .5 + .06 * np.sin(y * 24)) - .6
        e = folga - .006 + .006 * f * bell(y, 1.07, .06) + .004 * f + .012 * bell(y, 1.09, .05) * (c == 0)
        w = 1 - .10 * bell(y, 1.02, .10) - .12 * sm((y - 1.34) / .08)
        aa = a * w + c
        G = m.no_tronco(yy, aa, e)
        W = b.pesos(G.reshape(-1, 3), (TORSO, NECK), 16)
        lado = (1 - np.abs(a) / larg) * .20
        edge = (lado < .024) | (np.abs(yy - yy[:1]) < .020)
        sh = np.clip(1 + f * .35 * (.4 + bell(y, 1.07, .08)), .7, 1.08)
        ci = [q for q in range(23) if not edge[11, q]]
        C = np.broadcast_to(sh[..., None], G.shape)
        m.grade(G, W, C, "PanoTinto", False, esp=.007)
        # friso costurado por cima
        m.tubo(np.vstack([G[:, 0], ]), .0075, lambda V: b.pesos(V, (TORSO,), 12), ouro, "Pano", seg=6, achata=(1, 1))
        m.tubo(np.vstack([G[:, -1], ]), .0075, lambda V: b.pesos(V, (TORSO,), 12), ouro, "Pano", seg=6)
        m.tubo(G[0], .0075, lambda V: b.pesos(V, (TORSO, NECK), 12), ouro, "Pano", seg=6)
        m.saia(grey(1.0), 1.025, y1, c - larg * .92, c + larg * .92, folga=folga - .002, roda=.130, pregas=9, fundo=.022, mat="PanoTinto", ponta=.05, esp=.008)
        m.vies(ouro)
        if emblema and c == 0:
            escudo(m, b, ouro)


def escudo(m, b, ouro, y=1.235, tam=1.0):
    """brasão da vila bordado no peito: losango dourado com a cruz clara"""
    w = b.osso(1, chest=1)
    c = m.no_tronco(y, 0.0, .050)
    up, n = np.array([0, 1.0, 0]), np.array([0, .10, 1.0])
    B = np.stack([[.7071, .7071, 0], [-.7071, .7071, 0], [0, 0, 1]], 1)
    m.caixa(c, (.050 * tam, .050 * tam, .010), w, ouro, "Metal", B.astype(float), .35)
    m.caixa(c + [0, 0, .006], (.040 * tam, .040 * tam, .010), w, col("#2a2119"), "Pano", B.astype(float), .35)
    m.caixa(c + [0, 0, .013], (.0085 * tam, .036 * tam, .008), w, col("#f3ead2"), "Pano", None, .5)
    m.caixa(c + [0, .008, .013], (.027 * tam, .0085 * tam, .008), w, col("#f3ead2"), "Pano", None, .5)


def espinho(m, p, d, r, w, cor, curva=(0, 0, 0)):
    p, d = np.asarray(p, float), np.asarray(d, float)
    k = np.linspace(0, 1, 6)[:, None]
    m.tubo(p + d * k + np.asarray(curva, float) * k ** 2, r * np.array([1.0, .86, .68, .48, .26, .03]), w, cor, "Metal", seg=8, vinco=70)


def joelheira(m, cor, friso, r=.088, bico=.040, asas=0.0, folga=.022):
    """joelheira em losango, com quina no meio"""
    for s, sg in (("l", 1), ("r", -1)):
        c = m.b.at["lowerleg." + s] + [0, .012, 0]
        S = m.b.S[np.isin(m.b.Sreg, (THIGH, CALF)) & (m.b.S[:, 0] * sg > 0) & (np.abs(m.b.S[:, 1] - c[1]) < .05)]
        c = np.array([(S[:, 0].max() + S[:, 0].min()) / 2, c[1], S[:, 2].max() - .014 + folga])
        a = (np.arange(24) * TAU / 24)[None, :]
        q = np.linspace(0, 1, 7)[:, None]
        los = 1 / (np.abs(np.cos(a)) ** 1.25 + np.abs(np.sin(a)) ** 1.25) ** .8
        R = r * q * los
        dep = (.038 + bico * .55) * (1 - q ** 1.5) + .020
        G = np.stack([c[0] + np.sin(a) * R * .95, c[1] + np.cos(a) * R * 1.18, c[2] + .030 + dep - .055 * q * np.abs(np.sin(a))], -1)
        W = m.b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5})
        p = m.grade(G, np.broadcast_to(W[0], (7, 24, len(m.b.bones))), cor, "Metal", True, esp=.008, vinco=24)
        m._confere(p, c - [0, 0, .05])
        if friso is not None:
            m.tubo(np.vstack([G[-1], G[-1, :1]]), .0068, W, friso, "Metal", seg=6, tampa=False)
        if asas:
            espinho(m, c + [sg * .070, .010, .020], [sg * asas, asas * 1.1, -.02], .022, W, cor)


def placas(m, aco, escuro, friso, crista=.012):
    b = m.b
    malha = col("#454953")
    m.camisa(malha, "Malha", folga=.008, manga=1.93, bufa=.0, barra=1.0, dobras=.12)
    m.calca(col("#2b2b32"), folga=.008, larga=.0, dobras=.4)
    m.couraca(aco, friso=friso)
    m.gorjal(escuro, friso=friso)
    m.escarcela(aco, friso, centros=(-1.10, 1.10), meia=.60, y1=.70, laminas=3, folga=.044, abre=.105, bico=.030)
    m.bracadeira(.22, .74, aco, parte="upperarm", folga=.028, abre0=.004)
    m.copa("lowerarm", escuro, .084, frente=(.80, 0, -.60))
    m.bracadeira(.12, .70, aco, folga=.023, abre0=.010, abre1=.0)
    m.bracadeira(.60, 1.02, escuro, folga=.026, abre0=.026, nervura=0, friso=friso)
    m.bracadeira(.22, .86, aco, parte="upperleg", folga=.024, abre0=.014, nervura=.012)
    joelheira(m, escuro, friso, .092, .006, folga=.008)
    m.bota(escuro, alto=.10, folga=.012, mat="Metal", rugas=.0, bico=aco)
    m.bracadeira(.10, .92, aco, parte="lowerleg", folga=.026, abre0=.018, abre1=.010, nervura=.014, friso=friso)
    m.ombreira(aco, friso, 3, r=.142, largo=1.35, sobe=.008, fora=.008, crista=crista)


def bainha(m, friso):
    b = m.b
    w = b.osso(1, hips=.75, upperleg_r=.25)
    m.tubo([[-.235, .99, .06], [-.262, .80, -.02], [-.290, .58, -.115], [-.300, .50, -.150]], [.030, .029, .024, .017], w, ESCURO, "Couro", seg=10, achata=(1, .55))
    m.tubo([[-.232, 1.02, .072], [-.238, .965, .050]], .034, w, friso, "Metal", seg=10, achata=(1, .60))
    m.tubo([[-.293, .555, -.126], [-.303, .485, -.156]], [.027, .012], w, friso, "Metal", seg=10, achata=(1, .60))
    m.tubo([[-.225, 1.05, .085], [-.212, 1.165, .130]], .014, w, ESCURO * .8, "Couro", seg=8)
    m.tubo([[-.165, 1.050, .115], [-.285, 1.050, .050]], .012, w, friso, "Metal", seg=8)
    m.bola([-.209, 1.180, .137], .022, w, friso, "Metal")


def penacho(m, cor, mat, p0, p1, alto, larg=.030):
    """crina em leque sobre a crista do elmo: mechas sobrepostas, da testa à nuca"""
    b = m.b
    w = b.osso(1, head=1)
    c = np.array([0, 1.80, -.035])
    for lado in (-1, 0, 1):
        for k in range(15):
            t = k / 14
            a = p0 + (p1 - p0) * t
            d = np.array([0, math.cos(a), math.sin(a)])
            tg = np.array([0, -math.sin(a), math.cos(a)])
            base = c + d * np.array([1, .205, .215])
            h = alto * (.55 + .45 * math.sin(min(t * 1.25 + .15, 1) * math.pi) ** .7) * (1 - .12 * abs(lado))
            sx = np.array([1.0, 0, 0]) * lado
            pts = [base - d * .02, base + d * h * .45 + sx * larg * .55 - tg * .010, base + d * h * .80 + sx * larg - tg * h * .30, base + d * h * .92 + sx * larg * 1.1 - tg * h * .72]
            m.tubo(pts, [.012, .019, .015, .002], w, np.asarray(cor) * (.78 + .30 * ((k * 7 + lado * 3) % 5) / 5), mat, seg=6)
    # base de metal da crista
    arc = [c + np.array([0, math.cos(a) * .208, math.sin(a) * .218]) for a in np.linspace(p0, p1, 20)]
    m.tubo(arc, .014, w, OURO, "Metal", seg=8)


def cavaleiro(b):
    m = Moldes(b)
    placas(m, ACO, col("#666c79"), OURO)
    pano_frente(m, .50)
    escudo(m, b, OURO, 1.265, 1.0)
    m.cinto(ESCURO, folga=.050, alt=.028)
    bainha(m, OURO)
    m.capa(grey(1.0), y1=.20)
    m.vies(OURO * .8)
    presilhas(m, OURO)
    # elmo fechado
    aco = ACO

    def rosto(G, a, q):
        A = np.angle(np.exp(1j * a))
        y = G[..., 1]
        G = G.copy()
        G[..., 2] += .030 * np.exp(-(A / .30) ** 2) * sm((1.86 - y) / .10) + .010 * np.exp(-(A / .75) ** 2) * bell(y, 1.62, .07)
        return G
    m.torno([(.004, 2.000), (.062, 1.990), (.122, 1.950), (.162, 1.885), (.178, 1.80), (.177, 1.70), (.166, 1.60), (.160, 1.545), (.182, 1.500)], aco, "Metal", prof=1.10, mexe=rosto, vinco=50, cols=48)
    preto = col("#0b0a0c")
    w = b.osso(1, head=1)

    def na_face(A, y, e):
        A, y = np.broadcast_arrays(np.asarray(A, float), np.asarray(y, float))
        rr = np.interp(y, [1.545, 1.60, 1.70, 1.80, 1.885], [.160, .166, .177, .178, .162]) + e
        z = np.cos(A) * rr * 1.10 - .030 + .030 * np.exp(-(A / .30) ** 2) * sm((1.86 - y) / .10) + .010 * np.exp(-(A / .75) ** 2) * bell(y, 1.62, .07)
        return np.stack([np.sin(A) * rr, y, z], -1)
    for sg in (-1, 1):                                  # fendas dos olhos
        A = np.linspace(.13, .92, 14)[None, :] * sg
        y = 1.725 + .014 * np.abs(A) + np.array([.013, 0, -.013])[:, None] * (1 - .5 * np.abs(np.abs(A) - .5))
        G = na_face(A, y, .0045)
        m.grade(G if sg > 0 else G[:, ::-1], np.broadcast_to(w[0], (3, 14, len(b.bones))), preto, "Pano", False, esp=.004)
        for k in range(4):                              # respiros
            a0 = (.24 + k * .16) * sg
            m.tubo(na_face(np.full(4, a0), np.linspace(1.655, 1.595, 4), .003), .0058, w, preto, "Pano", seg=6)
    m.tubo(na_face(np.zeros(12), np.linspace(1.90, 1.545, 12), .007), .0100, w, OURO, "Metal", seg=8)      # cruz da viseira
    A = np.linspace(-1.35, 1.35, 30)
    m.tubo(na_face(A, 1.755 + .014 * np.abs(A), .006), .0085, w, OURO, "Metal", seg=8)
    m.tubo(na_face(np.linspace(0, TAU, 48), np.full(48, 1.545), .004), .0080, w, OURO, "Metal", seg=8, tampa=False)
    penacho(m, grey(1.0), "PanoTinto", .55, -1.75, .115)
    return m


def pano_frente(m, y1):
    """pano da facção sobre a armadura: cai do cinto, na frente e atrás"""
    for c, l in ((0.0, .52),):
        m.saia(grey(1.0), 1.02, y1, c - l, c + l, folga=.048, roda=.140, pregas=8, fundo=.022, mat="PanoTinto", ponta=.06, esp=.008)
        m.vies(OURO)


def presilhas(m, ouro):
    w = m.b.osso(1, chest=1)
    p = [m.no_tronco(1.375, a, .036) for a in (-.95, .95)]
    for q in p:
        m.bola(q, (.026, .026, .016), w, ouro, "Metal")
        m.bola(q + [0, 0, .013], (.012, .012, .008), w, col("#b8323a"), "Brilho")
    A = np.linspace(-.95, .95, 14)
    m.tubo(m.no_tronco(1.375 - .030 * np.cos(A / .95 * math.pi / 2), A, .036), .0065, w, ouro, "Metal", seg=6)


def capitao(b):
    m = Moldes(b)
    aco, esc = col("#b3a588"), col("#74674e")
    placas(m, aco, esc, OURO, .018)
    pano_frente(m, .50)
    escudo(m, b, OURO, 1.250, 1.05)
    m.cinto(ESCURO, folga=.050, alt=.030, redonda=True)
    bainha(m, OURO)
    m.capa(grey(1.0), y1=.18, larga=.38)
    m.vies(OURO)
    gola_pele(m, col("#cbb892"))
    presilhas(m, OURO)
    # elmo aberto: o rosto aparece
    w = b.osso(1, head=1)
    m.torno([(.004, 1.985), (.060, 1.975), (.120, 1.938), (.160, 1.880), (.176, 1.815), (.180, 1.775)], aco, "Metal", prof=1.10, vinco=50)
    m.torno([(.180, 1.800), (.188, 1.790), (.188, 1.766), (.182, 1.756)], OURO, "Metal", prof=1.10, vinco=40)
    m.torno([(.181, 1.775), (.184, 1.70), (.180, 1.62), (.186, 1.555), (.206, 1.525)], esc, "Metal", prof=1.10, a0=1.95, a1=TAU - 1.95, vinco=50)     # cobre-nuca
    for sg in (-1, 1):                                  # queixeiras com corte
        A = np.linspace(.95, 1.75, 10)
        y = np.linspace(0, 1, 9)[:, None]
        a = A[None, :] * np.ones_like(y)
        yy = 1.775 - y * (.190 + .040 * np.sin((a - .95) / .8 * math.pi)) 
        a = a + .22 * bell(yy, 1.70, .035) * (1.75 - a) / .8
        rr = np.interp(yy, [1.52, 1.60, 1.70, 1.78], [.118, .148, .168, .180])
        G = np.stack([np.sin(a) * rr, yy, np.cos(a) * rr * 1.10 - .030], -1)
        G[..., 0] *= sg
        g = m.grade(G, np.broadcast_to(w[0], G.shape[:2] + (len(b.bones),)), aco, "Metal", False, esp=.008, vinco=50)
        m._confere(g, np.array([0, 1.66, -.03]))
        rim = np.concatenate([G[:, 0], G[-1, 1:], G[::-1, -1][1:]])
        m.tubo(rim, .0055, w, OURO, "Metal", seg=6)
    m.tubo([[0, 1.80, .176], [0, 1.735, .182], [0, 1.690, .178]], [.016, .012, .009], w, OURO, "Metal", seg=8, achata=(1, .5))
    penacho(m, grey(1.0), "PanoTinto", .95, -2.05, .125, .034)
    return m


def gola_pele(m, cor, y0=1.495, y1=1.345, folga=.040):
    """gola de pele: rolo macio com tufos"""
    b = m.b
    q = np.linspace(0, 1, 9)[:, None]
    a = (np.arange(72) * TAU / 72)[None, :]
    y = y0 + (y1 - y0) * q
    tuft = np.abs(np.sin(a * 13 + q * 7)) * .012 + np.abs(np.sin(a * 21 - q * 12)) * .007
    G = m.no_ombro(y, a * np.ones_like(q), folga + .020 * np.sin(q * math.pi) + tuft)
    G[..., 1] += .012 * np.sin(q * math.pi) - tuft * .5 * q
    G = m.afasta(G, .046)
    W = b.pesos(G.reshape(-1, 3), (TORSO, NECK, ARM), 24) * .4 + b.osso(1, chest=1) * .6
    m.grade(G, W, np.asarray(cor) * np.clip(.72 + tuft * 18, .6, 1.05)[..., None], "Pano", esp=.016)
    for k in range(54):                                 # tufos da barra
        t = TAU * k / 54
        p = m.no_ombro(y1 + .006, t, folga + .012)
        d = np.array([math.sin(t), 0, math.cos(t)])
        ww = b.pesos(p[None], (TORSO, NECK, ARM), 24) * .4 + b.osso(1, chest=1) * .6
        m.tubo([p + [0, .02, 0], p + d * .012 + [0, -.012, 0], p + d * .006 + [0, -.045 - .012 * (k % 3), 0]], [.017, .015, .002], ww, np.asarray(cor) * (.80 + .22 * (k * 5 % 7) / 7), "Pano", seg=5)


def ferreiro(b):
    m = Moldes(b)
    linho, av = col("#b3a48b"), col("#6a4327")
    m.camisa(linho, folga=.018, manga=.78, bufa=.024, decote=.05, gola=1.44)
    for s, sg in (("l", 1), ("r", -1)):                 # manga arregaçada: rolo
        f = m.membro("upperarm." + s, "lowerarm." + s, (ARM, FORE), 0, 1, 0)
        q = np.linspace(0, 1, 7)[:, None]
        a = (np.arange(24) * TAU / 24)[None, :]
        e = .026 + .016 * np.sin(q * math.pi) + .003 * np.sin(a * 5 + q * 6)
        G = f(.70 + .20 * q, a, e + .014)
        m.grade(G, b.pesos(G.reshape(-1, 3), (ARM, FORE), 12), linho * .82, "Pano", esp=.012)
    m.calca(col("#4a4540"))
    m.bota(ESCURO * 1.2, alto=.16, dobra=col("#59402c"))
    # avental: peito e saia de couro
    a = np.linspace(-.98, .98, 27)[None, :]
    y = np.linspace(1.335, 1.0, 14)[:, None]
    w = .62 + .38 * sm((1.32 - y) / .22)
    G = m.no_tronco(y, a * w, .040 + .010 * bell(y, 1.10, .05))
    m.grade(G, b.pesos(G.reshape(-1, 3), (TORSO,), 16), av * (1 - .10 * bell(a, 0, .5) * bell(y, 1.1, .1))[..., None], "Couro", False, esp=.010)
    rim = np.concatenate([G[::-1, 0], G[0, 1:-1], G[:, -1]])
    m.tubo(rim, .0065, lambda V: b.pesos(V, (TORSO,), 12), av * .55, "Couro", seg=6)
    m.saia(av, 1.02, .46, -1.22, 1.22, folga=.040, roda=.095, pregas=5, fundo=.014, mat="Couro", barra=av * .62, larg_barra=.020, esp=.010)
    for sg in (-1, 1):                                  # alças cruzadas nas costas
        m.faixa([(1.325, .50 * sg), (1.40, .80 * sg), (1.445, 1.45 * sg), (1.40, 2.25 * sg), (1.25, math.pi * sg), (1.02, (math.pi + .75) * sg)], .034, av * .62, folga=.030 + .006 * (sg > 0))
        m.bola(m.no_tronco(1.318, .47 * sg, .050), .011, b.osso(1, chest=1), OURO, "Metal", 10, 6)
    m.cinto(ESCURO, "#9aa0aa", folga=.056, alt=.032)
    bolso(m, av * .72, 0.0, .80, (.090, .055))
    m.bolsa(1.35, COURO, folga=.050)
    martelo(m)
    m.bracadeira(.42, 1.03, ESCURO * 1.25, "Couro", folga=.018, abre0=.022, nervura=0)
    m.bracadeira(.47, .53, av, "Couro", folga=.034, abre0=0, nervura=0, linhas=4)
    n = len(m.pecas)
    lenco(m, col("#a33a2f"))
    assenta(m, .164, 1.12, 1.740, meia=(.134, .162), y1=1.738, altura=.90, desde=n, z0=-.034)
    return m


def bolso(m, cor, a, y, meia):
    b = m.b
    A = np.linspace(-1, 1, 9)[None, :]
    q = np.linspace(-1, 1, 7)[:, None]
    p = m.pecas
    r, _ = b.tronco(.93, a)
    yy = y - q * meia[1]
    R = r + .040 + .095 * np.clip((1.02 - yy) / .8, 0, 1.3) ** .85 + .018 * (1 - .4 * q ** 2)
    an = a + A * meia[0] / R
    G = np.stack([np.sin(an) * R, yy * np.ones_like(A), np.cos(an) * R + b.tronco(.93, 0)[1]], -1)
    W, cl = peso_saia(b, G[..., 1], an * 1.0)
    C = np.asarray(cor) * (np.where(q < -.62, .70, 1.0) * np.ones_like(A))[..., None]
    m.grade(G, W, C, "Couro", False, esp=.012, cloth=cl)


def martelo(m):
    w = m.b.osso(1, hips=.7, upperleg_r=.3)
    m.tubo([[-.262, .95, .095], [-.285, .60, .050]], [.013, .015], w, col("#9a6b3e"), "Couro", seg=8)
    c = np.array([-.262, .965, .095])
    m.caixa(c, (.030, .030, .062), w, col("#90959f"), "Metal", None, .35)
    m.caixa(c + [0, 0, .058], (.036, .036, .014), w, col("#70757f"), "Metal", None, .35)
    m.tubo([[-.205, 1.0, .085], [-.262, .925, .128], [-.300, .925, .080], [-.225, 1.0, .040]], .009, w, ESCURO, "Couro", seg=6)


def lenco(m, cor):
    """lenço amarrado na testa, com o nó atrás"""
    b = m.b
    w = b.osso(1, head=1)

    def torce(G, a, q):
        G = G.copy()
        G[..., 1] += .010 * np.cos(a) + .004 * np.sin(a * 9 + q * 5)
        return G
    m.torno([(.158, 1.800), (.170, 1.785), (.172, 1.762), (.166, 1.740)], lambda G, a: np.asarray(cor) * (.80 + .25 * ridge(a * 1.6))[None, :, None] * np.ones(G.shape), "Pano", prof=1.12, mexe=torce, c=(0, 0, -.034))
    n = np.array([0, 1.755, -.228])
    m.bola(n, (.024, .020, .018), w, cor * .9, "Pano")
    for sg in (-1, 1):
        m.tubo([n, n + [sg * .030, -.030, -.020], n + [sg * .045, -.085, -.018], n + [sg * .040, -.150, -.004]], [.010, .020, .022, .006], w, cor * (.8 + .1 * sg), "Pano", seg=8, achata=(1, .35))


def faixa_vila(m, folga=.040):
    """faixa da vila: verde-azulada com frisos dourados, do ombro ao quadril, dando a volta"""
    m.faixa([(1.035, -.95), (1.13, -.45), (1.26, .10), (1.375, .62), (1.445, 1.35), (1.39, 2.30), (1.26, 3.0), (1.13, 3.65), (1.035, 4.30)], .072, col("#1d6a70"), "Pano", folga=folga, friso=col("#e8b94c"), passos=60)


def casaco(m, y1=.44, abre=.30, barra=None, fundo=.028, roda=.135, folga=.034, cor=None, mat="PanoTinto", decote=.0):
    """casaco comprido aberto na frente: corpo, abas soltas e vira da lapela"""
    b = m.b
    cor = grey(1.0) if cor is None else cor
    m.camisa(cor, mat, folga=folga - .006, manga=1.80, bufa=.020, punho=None, boca=.18, gola=1.462)
    p = m.pecas[-1]
    # abre a frente: tira o que está no vão
    c = p.V[p.T].mean(1)
    ang = np.abs(np.arctan2(c[:, 0], c[:, 2] + .05))
    vao = abre * (.62 + .38 * sm((1.42 - c[:, 1]) / .25))
    dentro = (ang < vao) & (c[:, 2] > -.02)
    return p, dentro


def corta_frente(m, p, meia):
    """recorta a frente da peça em linha limpa, com meia-largura meia(y)"""
    n = len(p.V)
    X = np.hstack([p.V, p.W, p.C])
    f = np.where(p.V[:, 2] > -.03, np.abs(p.V[:, 0]) - meia(p.V[:, 1]), .05)
    X, T = corta(X, p.T, f)
    nb = p.W.shape[1]
    p.V, p.W, p.C, p.T = X[:, :3], X[:, 3:3 + nb], X[:, 3 + nb:], T


def beirada(m, meia, y0, y1, cor, folga, mat="Pano", r=.009):
    """debrum que fecha o corte da frente"""
    b = m.b
    for sg in (-1, 1):
        y = np.linspace(y0, y1, 24)
        x = meia(y)
        a = np.zeros_like(y)
        for _ in range(6):
            R, cz = b.tronco(y, a)
            a = np.arcsin(np.clip(x / (R + folga), -1, 1))
        P = m.no_tronco(y, a * sg, folga)
        m.tubo(P, r, lambda V: b.pesos(V, (TORSO, NECK), 14), cor, mat, seg=7)


def mercador(b):
    m = Moldes(b)
    creme = col("#e0d2ae")
    m.camisa(creme, folga=.012, manga=1.95, bufa=.0, decote=.015, fica=so_frente())
    m.calca(col("#5a4a3a"))
    m.bota(COURO, alto=.22, dobra=COURO * .62)
    meia = lambda y: .040 + .045 * np.clip((1.30 - y) / .3, 0, 1)
    m.camisa(grey(1.0), "PanoTinto", folga=.030, manga=1.74, bufa=.016, gola=1.462)
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.30, 1.0, col("#e0b95c"), .036)
    m.manga_solta(col("#d8b05a"), "Pano", .56, .80, .056, .074, cai=.012, pregas=5, curva=1, linhas=7)
    m.saia(grey(1.0), 1.03, .42, .44, TAU - .44, folga=.036, roda=.150, pregas=10, fundo=.030, mat="PanoTinto", abre=.16, esp=.009)
    m.vies(col("#d8b05a"), .009)
    m.cinto(ESCURO, folga=.052, alt=.030)
    m.bolsa(1.05, COURO, folga=.050)
    pocoes(m)
    m.manto(grey(.62), 1.475, 1.300, folga=.030, mat="PanoTinto", barra=grey(.42), pregas=10, fundo=.014, ponta=.045, abre=.044, pele=.082)
    capuz(m, grey(.62))
    faixa_vila(m, .046)
    mochila(m)
    return m


def pocoes(m):
    b = m.b
    w = b.osso(1, hips=1)
    for a, c in ((-.62, "#d8434a"), (-.88, "#4aa3e0"), (-1.14, "#6fce57")):
        p = m.no_tronco(.955, a, .072)
        m.bola(p, (.026, .028, .026), w, col(c), "Brilho", 12, 8)
        m.tubo([p + [0, .022, 0], p + [0, .046, 0]], [.011, .009], w, col(c) * .8, "Brilho", seg=8)
        m.tubo([p + [0, .044, 0], p + [0, .060, 0]], .0105, w, col("#a5794a"), "Couro", seg=8)


def capuz(m, cor, mat="PanoTinto", alto=1.0, fundo=.0):
    """capuz com volume: abre no rosto, cai em bico atrás, dobra na nuca"""
    b = m.b
    c = np.array([0, 1.675, -.035])
    v = np.linspace(0, 1, 26)[:, None]                 # da beirada do rosto até o fundo
    s = np.linspace(-1, 1, 37)[None, :]                # do queixo (direita) por cima até o queixo (esquerda)
    th = s * 2.55
    arc = .224 - .030 * np.abs(s) ** 3
    x = np.sin(th) * arc * (1 - .10 * np.abs(s))
    y = np.cos(th) * (arc + .018) 
    # cada fatia recua para trás e fecha
    close = np.cos(np.clip(v, 0, 1) * math.pi / 2) ** .62
    z = .125 - .345 * np.sin(v * math.pi / 2) ** 1.0
    G = np.stack([x * close, y * (close * .92 + .08) - .012 * v, z * np.ones_like(s) - .030 * np.clip(np.cos(th), 0, 1) * v + .020 * (1 - v) * np.cos(th)], -1)
    tip = np.exp(-((v - 1) / .30) ** 2) * np.clip(np.cos(th * .9), 0, 1)
    G[..., 2] -= .045 * tip
    G[..., 1] -= .035 * tip
    f = ridge(v * 3.1 + .35 * np.abs(s) ** 2 * 2) - .6
    G *= (1 + .035 * f * sm(v * 4) * sm((1 - v) * 4))[..., None]
    G = G + c
    # a barra entra por baixo do mantelete
    low = sm((np.abs(s) - .62) / .38)
    G[..., 1] -= low * (.055 + .150 * v)
    sh = np.clip(1 + f * .55, .62, 1.08)
    w = b.osso(1, head=.85, neck=.15)[0]
    ch = b.osso(1, neck=.55, chest=.45)[0]
    k = (sm((1.56 - G[..., 1]) / .10))[..., None]
    W = w * (1 - k) + ch * k
    p = m.grade(G, W, np.asarray(cor) * sh[..., None], mat, False, esp=.012)
    m._confere(p, c)
    rim = G[0]
    t = m.tubo(rim, .013, b.osso(1, head=1), np.asarray(cor) * .72, mat, seg=8)
    t.W = np.vstack([np.repeat(W[0], 8, 0), W[0][:1], W[0][-1:]])


def mochila(m):
    b = m.b
    w = b.osso(1, chest=1)
    c = np.array([0, 1.175, -.335])
    lona = col("#8a5b36")
    m.caixa(c, (.150, .165, .095), w, lona, "Couro", None, .42)
    m.caixa(c + [0, .100, -.006], (.160, .078, .104), w, lona * .60, "Couro", None, .42)
    for sg in (-1, 1):
        m.caixa(c + [sg * .150, -.060, .0], (.040, .072, .060), w, lona * .85, "Couro", None, .5)
        m.tubo([c + [sg * .075, .10, -.108], c + [sg * .075, .02, -.112], c + [sg * .075, -.03, -.104]], .011, w, ESCURO, "Couro", seg=6, achata=(1.3, .5))
        m.caixa(c + [sg * .075, .012, -.112], (.017, .015, .007), w, OURO, "Metal", None, .4)
        m.faixa([(1.02, (math.pi - .95) * sg), (1.12, 1.55 * sg), (1.27, 1.02 * sg), (1.39, .95 * sg), (1.445, 1.5 * sg), (1.38, 2.3 * sg)], .036, ESCURO * 1.3, folga=.050)
    r = c + [0, .222, .010]                            # saco de dormir enrolado
    m.tubo([r + [x, 0, 0] for x in np.linspace(-.205, .205, 9)], [.066, .074, .076, .073, .076, .073, .076, .074, .066], w, col("#d9cba4"), "Pano", seg=18)
    for sg in (-1, 1):
        m.tubo([r + [sg * .11 - .012, 0, 0], r + [sg * .11 + .012, 0, 0]], .081, w, ESCURO, "Couro", seg=18)
        th = np.linspace(0, 4.4 * math.pi, 40)
        m.tubo(r + np.stack([np.full(40, sg * .208), np.sin(th) * th / 13.9 * .062, np.cos(th) * th / 13.9 * .062], 1), .005, w, col("#a08e62"), "Pano", seg=5)


def mago(b):
    m = Moldes(b)
    creme = col("#e3d6b8")
    m.camisa(creme, folga=.010, manga=1.95, bufa=.0, fica=so_punho)
    m.calca(col("#3b3340"), larga=.0, cos=.50)
    m.bota(ESCURO * 1.1, alto=.40, rugas=1.0)
    m.camisa(grey(1.0), "PanoTinto", folga=.022, manga=1.30, bufa=.004, gola=1.468, dobras=1.1)
    m.manga_solta(grey(1.0), "PanoTinto", .0, .92, .024, .125, cai=.085, pregas=8, viés=OURO)
    m.saia(grey(1.0), 1.03, .13, folga=.026, roda=.165, pregas=12, fundo=.034, mat="PanoTinto", barra=grey(.55), larg_barra=.075, esp=.009)
    m.vies(OURO)
    # estola dourada com runas, sobre a frente
    for sg in (-1, 1):
        a0 = .26 * sg
        m.saia(col("#c99a3c"), 1.03, .30, a0 - .15, a0 + .15, folga=.040, roda=.170, pregas=6, fundo=.012, mat="Pano", ponta=.030, cols=9, esp=.007)
        m.faixa([(1.03, a0), (1.20, a0 * 1.05), (1.36, .42 * sg), (1.45, .95 * sg)], .066, col("#c99a3c"), "Pano", folga=.030, friso=col("#7a531c"), passos=26)
        for i, y in enumerate((.86, .72, .58, .44)):
            runa(m, a0, y, i)
    m.cinto(ESCURO, folga=.050, alt=.030, redonda=True)
    m.bolsa(1.15, COURO, folga=.050)
    livro(m)
    m.manto(grey(.62), 1.478, 1.285, folga=.028, mat="PanoTinto", pregas=11, fundo=.016, ponta=.050, abre=.050)
    m.vies(OURO)
    broche(m)
    # chapéu: copa que amassa e cai, aba ondulada
    n = len(m.pecas)
    def cai(G, a, q):
        G = G.copy()
        t = np.clip((G[..., 1] - 1.86) / .46, 0, 1)
        G[..., 2] -= .20 * t ** 2.0
        G[..., 0] += .10 * t ** 2.2
        G[..., 1] -= .12 * t ** 3
        wr = .015 * np.sin(t * 24 + a * 1.2) * sm(t * 4) * (1 - t)
        G[..., 0] += np.sin(a) * wr
        G[..., 2] += np.cos(a) * wr
        r = np.hypot(G[..., 0], G[..., 2] + .03)
        G[..., 1] += (.024 * np.sin(a * 2 + .7) + .012 * np.sin(a * 5)) * np.clip((r - .20) / .15, 0, 1) * (G[..., 1] < 1.84)
        return G
    m.torno([(.003, 2.320), (.030, 2.255), (.060, 2.150), (.100, 2.030), (.146, 1.915), (.176, 1.830), (.186, 1.800), (.250, 1.778), (.330, 1.762), (.372, 1.752)], grey(1.0), "PanoTinto", prof=1.06, mexe=cai, cols=48, esp=.010)
    m.torno([(.166, 1.872), (.182, 1.852), (.190, 1.822), (.192, 1.806)], ESCURO, "Couro", prof=1.06)
    w = b.osso(1, head=1)
    m.caixa([0, 1.838, .170], (.030, .026, .010), w, OURO, "Metal", None, .4)
    m.bola([0, 1.838, .180], (.014, .014, .010), w, col("#58d8ff"), "Brilho", 10, 6)
    assenta(m, .186, 1.06, 1.800, desde=n)
    cajado(m)
    return m


def runa(m, a, y, i):
    b = m.b
    r, _ = b.tronco(.93, a)
    R = r + .040 + .170 * ((1.03 - y) / .8) ** .85 + .012
    c = np.array([math.sin(a) * R, y, math.cos(a) * R + b.tronco(.93, 0)[1]])
    tx = np.array([math.cos(a), 0, -math.sin(a)])
    P = [[(-.6, 1), (.6, .2), (-.6, -.2), (.6, -1)], [(0, 1), (0, -1)], [(-.6, -1), (0, 1), (.6, -1)], [(-.6, .6), (0, -1), (.6, .6)]][i % 4]
    W, cl = peso_saia(b, np.array([y]), np.array([a % TAU]))
    t = m.tubo([c + tx * p * .017 + np.array([0, q * .024, 0]) for p, q in P], .0045, W, col("#6b3f12"), "Pano", seg=5)
    t.W = np.repeat(W, len(t.V), 0)
    t.cloth = {k: np.repeat(v, len(t.V)) for k, v in cl.items()}


def livro(m):
    b = m.b
    a = -1.10
    c = m.no_tronco(.93, a, .085)
    n = np.array([math.sin(a), 0, math.cos(a)])
    B = np.stack([[n[2], 0, -n[0]], [0, 1, 0], n], 1)
    w = b.osso(1, hips=1)
    m.caixa(c, (.058, .076, .020), w, col("#7b2f33"), "Couro", B, .22)
    m.caixa(c + np.array([n[2], 0, -n[0]]) * .004, (.056, .070, .015), w, col("#eadfc2"), "Pano", B, .22)
    m.caixa(c + n * .016, (.020, .026, .008), w, OURO, "Metal", B, .4)
    m.tubo([c + [0, .075, 0], c + [0, .110, 0] - n * .02], .008, w, ESCURO, "Couro", seg=6)


def broche(m, cor="#58d8ff"):
    b = m.b
    w = b.osso(1, chest=1)
    c = m.no_ombro(1.355, 0.0, .058)
    m.bola(c, (.030, .034, .014), w, OURO, "Metal")
    m.bola(c + [0, 0, .010], (.018, .021, .011), w, col(cor), "Brilho")


def cajado(m):
    """cajado preso à mão direita: raiz torcida que abraça o cristal"""
    b = m.b
    w = b.osso(1, hand_r=1)
    s = b.at["handslot.r"]
    x, z = s[0], s[2]
    pts = [[x, .02, z], [x + .006, .35, z + .004], [x - .005, .70, z], [x + .003, 1.00, z - .004], [x, 1.30, z], [x + .004, 1.46, z]]
    m.tubo(pts, [.015, .019, .020, .020, .023, .028], w, col("#6d4728"), "Couro", seg=10)
    for k in range(4):
        a = TAU * k / 4 + .4
        d = np.array([math.cos(a), 0, math.sin(a)])
        q = np.array([x + .004, 1.44, z])
        m.tubo([q, q + d * .055 + [0, .055, 0], q + d * .068 + [0, .125, 0], q + d * .030 + [0, .195, 0]], [.017, .015, .011, .003], w, col("#7a5230"), "Couro", seg=7)
    c = np.array([x + .004, 1.545, z])
    G = np.array([[[math.sin(a) * r, h, math.cos(a) * r] for a in np.arange(6) * TAU / 6] for r, h in ((.002, .070), (.036, .022), (.036, -.022), (.002, -.070))]) + c
    m.grade(G, m._hips(4, 6, hand_r=1), col("#5fdcff"), "Brilho", dentro=False, vinco=10)
    for y in (1.28, 1.37):
        m.tubo([[x, y, z], [x, y + .022, z]], .030, w, OURO, "Metal", seg=12)


def marinheiro(b):
    m = Moldes(b)
    branco, azul = col("#d8d1bf"), col("#24406b")

    def listra(P, V):                                       # tronco: por altura; braço: ao longo do braço
        el, hd = b.at["lowerarm.l"], b.at["hand.l"]
        d = (hd - el) / np.linalg.norm(hd - el)
        braco = 1.08 - (np.stack([np.abs(V[:, 0]), V[:, 1], V[:, 2]], 1) - el) @ d
        return np.where(np.abs(P[:, 0]) > .235, braco, V[:, 1]) / .027
    listra.cores = (branco, azul)
    m.camisa(branco, folga=.013, manga=1.94, bufa=.0, dobras=.5, decote=.02, fica=so_frente(.135), riscas=listra)
    m.calca(col("#cfc4aa"), folga=.014, larga=.026, ate=.30, dobras=.65)
    for s in "lr":                                      # barra dobrada
        f = m.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        q = np.linspace(0, 1, 6)[:, None]
        a = (np.arange(24) * TAU / 24)[None, :]
        G = f(.40 + .13 * q, a, .030 + .010 * np.sin(q * math.pi))
        m.grade(G, m._hips(6, 24, **{"lowerleg_" + s: 1}), col("#c9bd9f"), "Pano", esp=.010)
    m.bota(col("#5b3a26"), alto=.62, rugas=.6, dobra=None)
    meia = lambda y: .060 + .040 * np.clip((1.36 - y) / .3, 0, 1)
    m.camisa(grey(1.0), "PanoTinto", folga=.030, manga=1.56, bufa=.014, gola=1.455, barra=.985)
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.41, .985, grey(.62), .036, "PanoTinto")
    for sg in (-1, 1):                                  # botões de latão
        for y in (1.06, 1.14, 1.22):
            r, _ = b.tronco(y, .75)
            m.bola(m.no_tronco(y, sg * (.62 + .1 * (1.22 - y)), .040), (.011, .011, .008), b.osso(1, chest=1), OURO, "Metal", 10, 6)
    m.manga_solta(branco, "Pano", .40, .62, .054, .064, cai=.006, pregas=4, curva=1, linhas=7)
    m.cinto(col("#5a3a24"), folga=.040, alt=.026)
    m.bolsa(-1.05, COURO, tam=(.036, .042, .026), folga=.040)
    # gola de marinheiro nas costas e lenço com nó
    a = np.linspace(math.pi - 1.05, math.pi + 1.05, 27)[None, :]
    q = np.linspace(0, 1, 12)[:, None]
    y = 1.468 - .150 * q
    G = m.no_ombro(y, a * np.ones_like(q), .040 + .004 * q)
    line = (np.abs(q - .80) < .06) | (np.abs(np.abs(a - math.pi) - .92) < .05) & (q < .86)
    m.grade(G, b.pesos(G.reshape(-1, 3), (TORSO, NECK), 24), np.where((line * np.ones_like(a) > 0)[..., None], branco, azul), "Pano", False, esp=.008)
    lenco_pescoco(m, col("#b8382f"))
    # quepe
    n0 = len(m.pecas)
    def cai(G, a, q):
        G = G.copy()
        G[..., 1] += (.018 * np.sin(a + .6) * np.clip((G[..., 1] - 1.82) / .08, 0, 1) + .003 * np.sin(a * 9) * (q < .5)) * np.clip(np.hypot(G[..., 0], G[..., 2] + .034) / .15, 0, 1)
        return G
    m.torno([(.004, 1.945), (.090, 1.945), (.170, 1.930), (.218, 1.900), (.222, 1.872), (.190, 1.848), (.180, 1.838)], branco, "Pano", prof=1.06, mexe=cai, c=(0, 0, -.034))
    m.torno([(.180, 1.850), (.187, 1.840), (.189, 1.795), (.184, 1.782)], azul, "Pano", prof=1.08, c=(0, 0, -.034))
    m.torno([(.190, 1.846), (.194, 1.842), (.190, 1.837)], OURO, "Metal", prof=1.08, c=(0, 0, -.034))
    w = b.osso(1, head=1)
    c0 = np.array([0, 1.818, .176])                     # âncora
    m.tubo([c0 + [0, .018, 0], c0 + [0, -.018, .002]], .0042, w, OURO, "Metal", seg=6)
    m.tubo([c0 + [math.sin(t) * .016, -.004 - math.cos(t) * .014, .002] for t in np.linspace(-1.5, 1.5, 9)], .0040, w, OURO, "Metal", seg=6)
    for sg in (-1, 1):                                  # fitas atrás
        n = np.array([sg * .012, 1.80, -.238])
        m.tubo([n, n + [sg * .018, -.05, -.012], n + [sg * .030, -.12, -.004], n + [sg * .026, -.17, .004]], [.012, .015, .015, .012], w, azul, "Pano", seg=6, achata=(1, .25))
    assenta(m, .186, 1.08, 1.782, y1=1.745, altura=.85, desde=n0, z0=-.034)
    return m


def lenco_pescoco(m, cor):
    b = m.b
    q = np.linspace(0, 1, 9)[:, None]
    a = (np.arange(48) * TAU / 48)[None, :]
    A = np.angle(np.exp(1j * a))
    y = 1.485 - .070 * q - .045 * np.exp(-(A / .55) ** 2) * q
    f = ridge(a * 1.9 + q * 1.3)
    G = m.no_ombro(y, a * np.ones_like(q), .030 + .022 * np.sin(q * math.pi) + .007 * f)
    G[..., 1] += .012
    W = b.pesos(G.reshape(-1, 3), (TORSO, NECK), 24)
    m.grade(G, W, np.asarray(cor) * (.72 + .34 * f)[..., None], "Pano", esp=.008)
    n = m.no_ombro(1.385, 0.0, .052)
    w = b.osso(1, chest=1)
    m.bola(n, (.026, .023, .020), w, cor, "Pano")
    for sg in (-1, 1):
        m.tubo([n, n + [sg * .024, -.040, .006], n + [sg * .040, -.092, .010], n + [sg * .046, -.130, .004]], [.012, .024, .025, .004], w, cor * (.88 + .08 * sg), "Pano", seg=8, achata=(1, .32))


def pescador(b):
    m = Moldes(b)
    la = col("#66757a")
    m.camisa(la, folga=.014, manga=1.95, bufa=.0, gola=1.462, fica=so_frente())
    m.torno([(.080, 1.515), (.098, 1.500), (.105, 1.470), (.120, 1.440)], lambda G, a: la * (.76 + .30 * ridge(a * 4.5))[None, :, None] * np.ones(G.shape), "Pano", c=(0, 0, -.058), prof=.95, osso={"neck": .6, "chest": .4})
    m.calca(col("#4d4a43"))
    m.bota(col("#3a3a3a"), alto=.06, dobra=col("#6b675c"), rugas=1.3)
    meia = lambda y: .026 + .020 * np.clip((1.30 - y) / .3, 0, 1) + .035 * sm((y - 1.33) / .08)
    m.camisa(grey(1.0), "PanoTinto", folga=.032, manga=1.76, bufa=.020, gola=1.462, dobras=1.1)
    P_ = m.pecas[-1]
    m.manga_solta(grey(.62), "PanoTinto", .60, .80, .058, .078, cai=.014, pregas=5, curva=1, linhas=7)
    m.pecas.append(m.pecas.pop(m.pecas.index(P_)))
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.36, 1.0, grey(.62), .038, "PanoTinto")
    m.saia(grey(1.0), 1.03, .50, .30, TAU - .30, folga=.036, roda=.125, pregas=8, fundo=.026, mat="PanoTinto", abre=.10, esp=.010)
    m.vies(grey(.58), .010, "PanoTinto")
    m.manto(grey(.70), 1.478, 1.305, folga=.036, a0=.22, a1=TAU - .22, mat="PanoTinto", barra=grey(.50), pregas=7, fundo=.010, abre=.026)
    w = b.osso(1, chest=1)
    for y in (1.09, 1.17, 1.25):                        # alamares de corda
        l, r = m.no_tronco(y, .42, .042), m.no_tronco(y, -.42, .042)
        c = m.no_tronco(y, 0, .050)
        m.tubo([l, c, r], .0060, w, col("#d8c08a"), "Pano", seg=6)
        m.tubo([c + [-.022, 0, .004], c + [.022, 0, .004]], .0085, w, col("#8a5c33"), "Couro", seg=8)
    m.cinto(col("#33312d"), "#cfa64f", folga=.052, alt=.028)
    m.bolsa(-1.05, COURO, folga=.050)
    corda(m)
    # chapéu de chuva: aba comprida atrás
    n = len(m.pecas)
    def aba(G, a, q):
        G = G.copy()
        r = np.hypot(G[..., 0], G[..., 2] + .034)
        k = np.clip((r - .19) / .14, 0, 1)
        tras = np.clip(-np.cos(a), 0, 1)
        G[..., 2] -= .055 * k * tras
        G[..., 1] -= .045 * k * tras + .010 * k * np.sin(a * 4 + .5)
        G[..., 1] += .022 * k * np.clip(np.cos(a), 0, 1) ** 2
        return G
    m.torno([(.004, 1.975), (.070, 1.968), (.132, 1.935), (.170, 1.880), (.184, 1.825), (.192, 1.800), (.250, 1.775), (.318, 1.735)], grey(1.0), "PanoTinto", prof=1.06, mexe=aba, cols=48, c=(0, 0, -.034), esp=.010)
    m.torno([(.186, 1.836), (.192, 1.824), (.194, 1.806)], grey(.50), "PanoTinto", prof=1.06, c=(0, 0, -.034))
    for k in range(4):                                  # gomos costurados
        a = np.linspace(-1.35, 1.35, 18)
        d = np.array([math.sin(TAU * k / 8), math.cos(TAU * k / 8)])
        P = np.stack([np.sin(a) * .186 * d[0], 1.80 + np.cos(a) * .182 - .005 * 0, np.sin(a) * .192 * d[1] - .034], 1)
        P[:, 1] = np.interp(np.abs(np.sin(a)) * .186, [.004, .070, .132, .170, .184], [1.979, 1.972, 1.940, 1.886, 1.830])
        m.tubo(P, .0045, b.osso(1, head=1), grey(.66), "PanoTinto", seg=5)
    assenta(m, .190, 1.06, 1.800, altura=.86, desde=n, z0=-.034)
    return m


def corda(m):
    b = m.b
    w = b.osso(1, hips=1)
    c = m.no_tronco(.90, 1.45, .085)
    n = np.array([1.0, 0, .12])
    n /= np.linalg.norm(n)
    u = np.array([0, 1.0, 0])
    v = np.cross(n, u)
    for k in range(4):
        th = np.linspace(0, TAU, 33)
        rr = .082 + .007 * math.sin(k * 2.1)
        m.tubo(c + n * (k * .015 - .022) + (np.cos(th)[:, None] * u * 1.18 + np.sin(th)[:, None] * v) * rr, .0085, w, col("#cfae72") * (.82 + .09 * (k % 3)), "Pano", seg=7, tampa=False)
    for dy in (-.010, .008):
        m.tubo([c + u * (.105 + dy) - n * .042, c + u * (.112 + dy) + n * .042], .009, w, col("#b8945a"), "Pano", seg=6)


def rei(b):
    m = Moldes(b)
    arm, pinta = col("#e2d8c4"), col("#211a17")
    m.camisa(grey(1.0), "PanoTinto", folga=.020, manga=1.86, bufa=.026, gola=1.462, dobras=1.1)
    m.calca(col("#4a1a22"), larga=.010)
    m.bota(col("#4a3020"), alto=.10, dobra=arm * .92, rugas=1.1)
    m.saia(grey(1.0), 1.03, .80, folga=.026, roda=.060, pregas=12, fundo=.018, mat="PanoTinto", solta=.55)
    m.vies(OURO)
    m.faixa([(1.02, 0.0), (1.15, 0.0), (1.28, 0.0), (1.42, 0.0)], .085, OURO, "Pano", folga=.032, friso=col("#8d6420"), passos=22)
    w = b.osso(1, chest=1)
    for y, c in ((1.10, "#d8323c"), (1.19, "#3a7bd8"), (1.28, "#d8323c")):
        p = m.no_tronco(y, 0.0, .040)
        m.bola(p, (.022, .024, .010), w, OURO, "Metal")
        m.bola(p + [0, 0, .008], (.014, .016, .009), w, col(c), "Brilho")
    m.cinto(ESCURO, folga=.046, alt=.032, redonda=True, tam=1.15)
    for s in "lr":                                      # punho de arminho
        f = m.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        q = np.linspace(0, 1, 8)[:, None]
        a = (np.arange(28) * TAU / 28)[None, :]
        t = .007 * np.abs(np.sin(a * 7 + q * 6))
        m.grade(f(.66 + .22 * q, a, .036 + .018 * np.sin(q * math.pi) + t), m._hips(8, 28, **{"lowerarm_" + s: 1}), arm * (.80 + t * 24)[..., None], "Pano", esp=.014)
    m.capa(grey(.68), y1=.72, larga=.36, fundo=.022)
    m.vies(OURO)
    arminho(m, arm, pinta)
    # corrente com medalhão
    A = np.linspace(-1.0, 1.0, 26)
    P = m.no_ombro(1.355 - .115 * np.cos(A / 1.0 * math.pi / 2), A * .62, .088)
    for i, p in enumerate(P):
        m.bola(p, .011 if i % 2 else .008, w, OURO, "Metal", 8, 5)
    p = m.no_ombro(1.235, 0, .098)
    m.bola(p, (.034, .038, .014), w, OURO, "Metal")
    m.bola(p + [0, 0, .010], (.020, .023, .012), w, col("#d8323c"), "Brilho")
    n = len(m.pecas)
    coroa(m, arm)
    assenta(m, .184, 1.08, 1.758, y1=1.742, altura=.85, desde=n, z0=-.034)
    barba(m)
    return m


def arminho(m, cor, pinta):
    b = m.b
    q = np.linspace(0, 1, 15)[:, None]
    a = (np.arange(80) * TAU / 80)[None, :]
    A = np.angle(np.exp(1j * a))
    y = 1.485 - .235 * q - .030 * np.exp(-(A / .5) ** 2) * q
    f = ridge(a * 10 / TAU + .4)
    G = m.no_ombro(np.maximum(y, 1.17), a * np.ones_like(q), .052 + .030 * q ** 1.6 + .012 * f * q)
    G[..., 1] = y + .012 * (1 - q)
    G = m.afasta(G, .066)
    W = b.pesos(G.reshape(-1, 3), (TORSO, NECK, ARM), 24) * .78 + b.osso(1, chest=1) * .22
    m.grade(G, W, np.asarray(cor) * (.80 + .22 * f)[..., None], "Pano", esp=.018)
    for r, n, s in ((5, 12, .0), (9, 16, .5), (12, 18, .2)):
        for k in range(n):
            j = int((k + s) / n * 80) % 80
            p = G[r, j]
            d = np.array([math.sin(a[0, j]), .35, math.cos(a[0, j])])
            ww = W.reshape(15, 80, -1)[r, j][None]
            m.tubo([p + d * .004 + [0, .010, 0], p + d * .006 + [0, -.006, 0], p + d * .004 + [0, -.024, 0]], [.004, .0085, .001], ww, pinta, "Pano", seg=6)
    # gola em pé
    m.torno([(.120, 1.560), (.116, 1.530), (.112, 1.495), (.130, 1.470)], cor, "Pano", c=(0, 0, -.060), prof=1.0, osso={"neck": .4, "chest": .6}, a0=.55, a1=TAU - .55, esp=.016)


def coroa(m, arm):
    b = m.b
    w = b.osso(1, head=1)

    def pontas(G, a, q):
        G = G.copy()
        up = np.abs(np.cos(a * 4)) ** 1.6
        G[..., 1] += (1 - q) * .062 * up
        G[..., 0] *= 1 + .10 * (1 - q) * up
        return G
    m.torno([(.196, 1.880), (.186, 1.850), (.182, 1.820), (.182, 1.785)], OURO, "Metal", prof=1.08, c=(0, 0, -.034), mexe=pontas, cols=96, esp=.009, vinco=40)
    m.torno([(.183, 1.800), (.193, 1.790), (.194, 1.768), (.184, 1.758)], OURO * .9, "Metal", prof=1.08, c=(0, 0, -.034), cols=48)
    m.torno([(.003, 1.945), (.080, 1.938), (.140, 1.905), (.168, 1.850), (.172, 1.810)], grey(1.0), "PanoTinto", prof=1.08, c=(0, 0, -.034))
    for k in range(8):
        a = TAU * k / 8
        p = np.array([math.sin(a) * .216, 1.946, math.cos(a) * .216 * 1.08 - .034])
        m.bola(p, .0165, w, OURO, "Metal", 10, 7)
        a += TAU / 16
        p = np.array([math.sin(a) * .190, 1.812, math.cos(a) * .190 * 1.08 - .034])
        d = np.array([math.sin(a), 0, math.cos(a)])
        B = np.stack([[d[2], 0, -d[0]], [0, 1, 0], d], 1)
        m.bola(p, (.015, .018, .010), w, col(("#d8323c", "#3a7bd8")[k % 2]), "Brilho", 10, 7, B)


def barba(m):
    """barba e bigode em mechas"""
    b = m.b
    w = b.osso(1, head=1)
    cinza = col("#d2cdc4")
    rng = np.random.default_rng(4)
    for fila, (n, y, z, cai, larg, r) in enumerate(((13, 1.560, .070, .105, .112, .021), (11, 1.548, .090, .125, .092, .021), (7, 1.545, .108, .110, .058, .019))):
        for k in range(n):
            u = -1 + 2 * k / (n - 1)
            x = u * larg
            zz = z - .105 * u ** 2
            top = y + .075 * abs(u) ** 2.2
            L = cai * (1 - .45 * abs(u) ** 1.5) * (.9 + .2 * rng.random())
            p = np.array([x, top, zz])
            m.tubo([p + [0, .022, -.014], p + [u * .006, -.010, .010], p + [-u * .010, -L * .6, .018], p + [-u * .030, -L, .008]], [.010, r, r * .82, .003], w, cinza * (.80 + .24 * rng.random()), "Pano", seg=7)
    for sg in (-1, 1):
        for dy, l in ((0, 1.0), (-.009, .85)):
            m.tubo([[sg * .004, 1.572 + dy, .142], [sg * .030, 1.572 + dy, .136], [sg * .058 * l, 1.556 + dy, .112], [sg * .078 * l, 1.560 + dy, .086]], [.009, .013, .010, .002], w, cinza * (1.0 + dy * 6), "Pano", seg=7)


TODOS = dict(guarda=guarda, cavaleiro=cavaleiro, capitao=capitao, ferreiro=ferreiro, mercador=mercador, mago=mago, marinheiro=marinheiro, pescador=pescador, rei=rei)

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    corpo = Corpo()
    for nome in sys.argv[1:] or TODOS:
        TODOS[nome](corpo).grava(os.path.join(OUT, nome + ".glb"), nome)
