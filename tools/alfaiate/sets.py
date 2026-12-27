"""Sets de pano que o herói veste (e os mestres), costurados em volta do corpo como os uniformes
dos NPCs, só que em peças separadas: helm, top, bottom, feet.

    python tools/alfaiate/sets.py [feiticeiro patrulheiro arcano cacador] [--so=helm]

Saída: assets/characters/hero/outfits/<peça>__<set>.glb. Substitui tools/blender/cloth_sets.py."""
from npcs import *

DESTINO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "characters", "hero", "outfits")


def chapeu(m, cor, faixa, gema, alto=1.0, gancho=.10, aba=.372, bico=0.0):
    def cai(G, a, q):
        G = G.copy()
        t = np.clip((G[..., 1] - 1.86) / .46, 0, 1)
        G[..., 0] += gancho * t ** 2.0 + .06 * np.clip(t - .75, 0, 1) * 4
        G[..., 2] -= .10 * t ** 2.0
        G[..., 1] -= .10 * t ** 3 + .16 * np.clip(t - .80, 0, 1)
        wr = .014 * np.sin(t * 22 + a * 1.2) * sm(t * 4) * (1 - t)
        G[..., 0] += np.sin(a) * wr
        G[..., 2] += np.cos(a) * wr
        r = np.hypot(G[..., 0], G[..., 2] + .03)
        na_aba = np.clip((r - .20) / .15, 0, 1) * (G[..., 1] < 1.84)
        G[..., 1] += (.020 * np.sin(a * 2 + .7) + .010 * np.sin(a * 5)) * na_aba
        G[..., 2] += bico * np.clip(np.cos(a), 0, 1) ** 3 * na_aba
        return G
    m.torno([(.003, 2.340), (.026, 2.265), (.058, 2.150), (.100, 2.030), (.146, 1.915), (.176, 1.830), (.186, 1.800), (.250, 1.780), (.330, 1.768), (aba, 1.764)], cor, "Pano", prof=1.06, mexe=cai, cols=48, esp=.010)
    m.vies(np.asarray(faixa) * 1.15, .008, "Couro")
    m.torno([(.164, 1.880), (.181, 1.856), (.191, 1.822), (.193, 1.804)], faixa, "Couro", prof=1.06)
    if gema:
        w = m.b.osso(1, head=1)
        m.caixa([0, 1.842, .172], (.030, .030, .010), w, OURO, "Metal", None, .3)
        m.bola([0, 1.842, .184], (.018, .020, .011), w, col(gema), "Brilho", 4, 5)


def gola_alta(m, cor, forro=None, a0=.55, alto=1.585):
    """gola de pé, aberta na frente, um pouco virada para fora"""
    def abre(G, a, q):
        G = G.copy()
        f = np.clip(np.cos(a), 0, 1)
        G[..., 1] -= .055 * f * (1 - q)
        return G
    m.torno([(.158, alto), (.138, alto - .035), (.122, alto - .070), (.128, alto - .105), (.150, alto - .130)], cor, "Pano", c=(0, 0, -.055), prof=1.0, osso={"neck": .5, "chest": .5}, a0=a0, a1=TAU - a0, cols=34, esp=.010, mexe=abre)
    if forro is not None:
        m.vies(forro, .0075, topo=True)


def botoes(m, ys, cor, folga, x=0.0):
    w = lambda c: m.b.pesos(np.array([c]), (TORSO,), 12)
    for y in ys:
        c = m.no_tronco(y, x, folga)
        m.bola(c, (.010, .010, .006), w(c), cor, "Metal", 10, 6)


def colete(m, cor, mat, folga, meia, friso, decote=0.0):
    m.camisa(cor, mat, folga=folga, colete=True, gola=1.440, decote=decote, dobras=.7)
    corta_frente(m, m.pecas[-1], meia)
    beirada(m, meia, 1.34, 1.0, friso, folga + .004)


# ------------------------------------------------------------------ mago: chapéu, casaco vermelho e azul
def feiticeiro(b):
    azul, verm, creme = col("#43608f"), col("#a5432f"), col("#e8dfca")
    noite = col("#36395c")
    t = Moldes(b)
    t.camisa(creme, folga=.008, manga=1.96, bufa=.0, gola=1.478, fica=so_frente(.075))
    t.camisa(azul * .82, folga=.016, manga=1.0, bufa=.0, gola=1.40, decote=.055, fica=so_frente(.15, False), dobras=.5)
    botoes(t, (1.30, 1.24, 1.18, 1.12, 1.06), OURO, .026)
    t.camisa(azul, folga=.024, manga=1.30, bufa=.014, gola=1.455, fica=lambda P, V: np.where(np.abs(P[:, 0]) > .15, 1.0, -P[:, 2] - .02))
    t.manga_solta(azul, "Pano", .0, .86, .024, .092, cai=.055, pregas=7, viés=noite)
    meia = lambda y: .055 + .05 * np.clip((1.34 - y) / .3, 0, 1)
    colete(t, verm, "Pano", .036, meia, OURO * .95)
    t.manto(verm, 1.470, 1.235, folga=.034, a0=.30, a1=TAU - .30, pregas=9, fundo=.016, abre=.060, pele=.074)
    t.vies(creme * .85, .0095)
    gola_alta(t, verm * .92, creme * .85)
    w = b.osso(1, chest=1)
    c = t.no_tronco(1.405, 0, .040)
    t.bola(c, (.026, .030, .014), w, OURO, "Metal")
    t.bola(c + [0, 0, .010], (.016, .020, .010), w, col("#3d9bff"), "Brilho")

    p = Moldes(b)
    p.calca(col("#2f2a33"), ate=.10)
    for sg in (-1, 1):                                  # painéis azuis por dentro do casaco
        p.saia(azul, 1.03, .40, .22 * sg - .20, .22 * sg + .20, folga=.026, roda=.130, pregas=8, fundo=.014, ponta=.045)
        p.vies(azul * .55, .007)
    barra = lambda y, a: np.where((y + .020 * np.sin(a * 24) < .30)[..., None], noite, verm)
    p.saia(barra, 1.03, .15, .42, TAU - .42, folga=.038, roda=.190, pregas=12, fundo=.034, abre=.18, linhas=40, cols=110, esp=.009)
    p.vies(creme * .85, .0095)
    p.cinto(COURO * .85, folga=.056, alt=.046, tam=1.1)
    p.bolsa(.62, COURO, folga=.058); p.bolsa(-.62, COURO, folga=.058); p.bolsa(1.50, COURO * .85, folga=.056, tam=(.060, .072, .036))

    f = Moldes(b)
    f.bota(COURO * .85, alto=.14, dobra=COURO * .62, tiras=ESCURO)
    h = Moldes(b)
    chapeu(h, azul, col("#8a3a2a"), "#7fd4ff", aba=.385, bico=.03)
    assenta(h, .186, 1.06, 1.800)
    return dict(top=t, bottom=p, feet=f, helm=h)


# ------------------------------------------------------------------ patrulheiro: capuz, capa e aljava
def patrulheiro(b):
    azul, couro, lar = col("#3f5f7d"), col("#5e4030"), col("#c9772f")
    t = Moldes(b)
    t.camisa(azul * .92, folga=.018, manga=1.93, bufa=.014, gola=1.462)
    meia = lambda y: .010 + 0 * y
    t.camisa(couro, "Couro", folga=.030, colete=True, gola=1.430, dobras=.35)
    corta_frente(t, t.pecas[-1], meia)
    beirada(t, meia, 1.36, 1.0, lar, .036)
    for y in (1.29, 1.235, 1.18, 1.125, 1.07):          # cadarço em X
        for sg in (-1, 1):
            A, B = t.no_tronco(y + .020, .13 * sg, .040), t.no_tronco(y - .020, -.13 * sg, .040)
            M = t.no_tronco(y, 0, .046)
            t.tubo([A, M, B], .0050, lambda V: b.pesos(V, (TORSO,), 12), col("#d8b27a"), "Couro", seg=6)
    t.bracadeira(.30, .92, couro, "Couro", folga=.026, abre0=.014, abre1=.006, rigido=False)
    for q in (.40, .60, .80):
        t.bracadeira(q - .030, q + .030, lar * .75, "Couro", folga=.036, abre0=0, nervura=0, linhas=4)
    t.faixa([(1.03, -1.0), (1.18, -.35), (1.32, .30), (1.44, .95), (1.40, 1.9), (1.20, 2.8), (1.03, 3.6)], .044, ESCURO * 1.25, folga=.046, friso=lar * .7)
    t.capa(azul * .86, y0=1.43, y1=.44, larga=.33, mat="Pano", longe=.075, fundo=.030)
    t.vies(lar * .9, .0085)
    t.manto(azul, 1.472, 1.265, folga=.034, pregas=10, fundo=.016, ponta=.040, abre=.052, pele=.076)
    t.vies(lar, .0090)
    aljava(t, couro, lar)
    broche(t, "#ffb04a")

    p = Moldes(b)
    p.calca(col("#33424f"), ate=.10)
    for a0, a1, y1 in ((-.62, -.10, .52), (.10, .62, .52), (.70, 2.0, .46), (-2.0, -.70, .46)):
        p.saia(azul * .95, 1.03, y1, a0, a1, folga=.030, roda=.115, pregas=9, fundo=.018, ponta=.070)
        p.vies(lar * .85, .0070)
    p.cinto(couro * .8, folga=.050, alt=.036)
    p.bolsa(.80, couro, folga=.054); p.bolsa(-1.05, couro * 1.1, folga=.054, tam=(.042, .048, .030))

    f = Moldes(b)
    f.bota(couro, alto=.10, dobra=couro * .66, tiras=lar * .62)
    h = Moldes(b)
    capuz(h, azul, "Pano")
    h.pecas[-1].C[:] = lar
    # touca justa por baixo: o cabelo some no capuz e a testa não fica careca
    h.casca((HEAD,), .012, (lambda P, V: V[:, 1] - 1.775 + .55 * np.clip(.055 - V[:, 2], 0, .28),), alisa=10, cor=azul * .42, mat="Pano")
    return dict(top=t, bottom=p, feet=f, helm=h)


def aljava(m, cor, friso):
    w = m.b.osso(1, chest=1)
    A, B = np.array([.115, .985, -.275]), np.array([-.135, 1.420, -.330])
    d = (B - A) / np.linalg.norm(B - A)
    m.tubo([A + (B - A) * k for k in np.linspace(0, 1, 8)], [.044, .050, .053, .055, .057, .059, .061, .064], w, cor, "Couro", seg=18)
    for k in (.03, .45, .96):
        m.tubo([A + (B - A) * k - d * .014, A + (B - A) * k + d * .014], .068 if k > .9 else .060, w, friso, "Couro", seg=18)
    rng = np.random.default_rng(3)
    for i in range(6):
        a = TAU * i / 6
        o = B + np.array([math.cos(a) * .034, 0, math.sin(a) * .026])
        T = o + d * (.105 + .04 * rng.random())
        m.tubo([o - d * .03, T], .0048, w, col("#c9a878"), "Pano", seg=6)
        for k in range(3):
            q = TAU * k / 3 + a
            n = np.array([math.cos(q), 0, math.sin(q)])
            m.tubo([T - d * .062, T - d * .040 + n * .017, T - d * .012 + n * .017, T], [.003, .006, .006, .003], w, col(("#d9e2ea", "#c9772f")[i % 2]), "Pano", seg=5, achata=(1, .4))


# ------------------------------------------------------------------ arcano: túnica índigo, manto violeta, ouro
def arcano(b):
    indigo, viol = col("#39388a"), col("#7a4fc4")
    t = Moldes(b)
    t.camisa(viol * .75, folga=.010, manga=1.95, bufa=.0, fica=so_punho)
    t.camisa(indigo, folga=.022, manga=1.30, bufa=.006, gola=1.468, dobras=1.0)
    t.manga_solta(indigo, "Pano", .0, .90, .024, .118, cai=.080, pregas=8, viés=OURO)
    for sg in (-1, 1):
        t.faixa([(1.0, .17 * sg), (1.20, .20 * sg), (1.36, .34 * sg), (1.45, .90 * sg)], .060, viol, "Pano", folga=.032, friso=OURO * .9, passos=26)
    t.manto(viol, 1.478, 1.265, folga=.030, pregas=11, fundo=.018, ponta=.060, abre=.056, pele=.070)
    t.vies(OURO, .0100)
    gola_alta(t, viol * .85, OURO, a0=.70, alto=1.565)
    w = b.osso(1, chest=1)
    c = t.no_ombro(1.352, 0.0, .066)
    t.bola(c, (.036, .040, .014), w, OURO, "Metal")
    t.bola(c + [0, 0, .010], (.022, .026, .012), w, col("#4fe3d0"), "Brilho")

    p = Moldes(b)
    p.calca(col("#26233f"), larga=.0, ate=.10)
    p.saia(indigo, 1.03, .13, folga=.026, roda=.170, pregas=13, fundo=.034, barra=viol * .7, larg_barra=.075, esp=.009)
    p.vies(OURO, .0100)
    p.saia(viol, 1.03, .26, -.24, .24, folga=.042, roda=.180, pregas=7, fundo=.012, ponta=.060, cols=13)
    p.vies(OURO * .95, .0085)
    for i, y in enumerate((.80, .64, .48)):
        runa_solta(p, y, i)
    p.cinto(viol * .62, folga=.054, alt=.040, mat="Pano", fivela=None)
    for s in (-1, 1):
        p.cinto(OURO * .9, folga=.056, y=1.012 + s * .040, alt=.007, mat="Metal", fivela=None)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.012, 0, .062)
    p.bola(c, (.044, .038, .013), w, OURO, "Metal")
    p.bola(c + [0, 0, .010], (.026, .022, .011), w, col("#4fe3d0"), "Brilho")

    f = Moldes(b)
    f.bota(indigo * .9, alto=.16, dobra=OURO * .8, bico=OURO * .8, sola="#1c1830", rugas=.8)

    h = Moldes(b)

    def pontas(G, a, q):
        G = G.copy()
        d = np.abs(np.angle(np.exp(1j * a)))
        G[..., 1] += (1 - q) * (.060 * np.exp(-(d / .16) ** 2) + .026 * np.exp(-((d - .50) / .13) ** 2) + .010 * np.exp(-((d - .85) / .12) ** 2))
        return G
    h.torno([(.186, 1.815), (.187, 1.800), (.187, 1.785), (.186, 1.772)], OURO, "Metal", prof=1.08, c=(0, 0, -.034), mexe=pontas, cols=120, esp=.010, vinco=40)
    w = b.osso(1, head=1)
    h.bola([0, 1.822, .176], (.019, .026, .011), w, col("#4fe3d0"), "Brilho", 6, 6)
    for sg in (-1, 1):
        a = .50 * sg
        h.bola([math.sin(a) * .194, 1.800, math.cos(a) * .194 * 1.08 - .034], .011, w, col("#b98cff"), "Brilho", 8, 6)
    assenta(h, .187, 1.08, 1.772, meia=(.123, .152), y1=1.740, altura=.95, z=-.034)
    return dict(top=t, bottom=p, feet=f, helm=h)


def runa_solta(m, y, i):
    """bordado do painel da frente"""
    b = m.b
    r, cz = b.tronco(.93, 0.0)
    R = r + .042 + .180 * ((1.03 - y) / .8) ** .85 + .010
    c = np.array([0, y, R + cz])
    W, cl = peso_saia(b, np.array([y]), np.array([0.0]))
    P = [[(0, 1), (.7, 0), (0, -1), (-.7, 0), (0, 1)], [(-.7, .8), (0, -1), (.7, .8)], [(-.7, -1), (0, 1), (.7, -1)]][i % 3]
    t = m.tubo([c + np.array([p * .026, q * .034, 0]) for p, q in P], .0050, W, OURO, "Pano", seg=5)
    t.W = np.repeat(W, len(t.V), 0)
    t.cloth = {k: np.repeat(v, len(t.V)) for k, v in cl.items()}


# ------------------------------------------------------------------ caçador: colete, gola de pele, bandoleira
def cacador(b):
    verde, linho, couro, pelo = col("#3f6b45"), col("#c9b78f"), col("#6b4630"), col("#a89c88")
    t = Moldes(b)
    t.camisa(linho, folga=.016, manga=.82, bufa=.020, gola=1.455)
    for s in "lr":                                      # manga arregaçada
        f = t.membro("upperarm." + s, "lowerarm." + s, (ARM, FORE), 0, 1, 0)
        q = np.linspace(0, 1, 7)[:, None]
        a = (np.arange(24) * TAU / 24)[None, :]
        G = f(.74 + .20 * q, a, .038 + .016 * np.sin(q * math.pi) + .003 * np.sin(a * 5 + q * 6))
        t.grade(G, b.pesos(G.reshape(-1, 3), (ARM, FORE), 12), linho * .84, "Pano", esp=.012)
    meia = lambda y: .018 + .03 * np.clip((y - 1.20) / .2, 0, 1)
    colete(t, verde, "Pano", .032, meia, couro * .9)
    botoes(t, (1.22, 1.16, 1.10, 1.05), OURO, .046, .16)
    t.faixa([(1.03, 1.0), (1.18, .38), (1.32, -.30), (1.37, -.55)], .050, couro * .8, folga=.046, passos=22)
    t.faixa([(1.36, -2.35), (1.20, -2.8), (1.03, -3.6)], .050, couro * .8, folga=.046, passos=22)
    w = lambda c: b.pesos(np.array([c]), (TORSO,), 12)
    for y, a in ((1.09, .74), (1.135, .55), (1.18, .37), (1.225, .16), (1.27, -.06)):
        c = t.no_tronco(y, a, .064)
        t.tubo([c + [-.012, -.026, 0], c + [.010, .024, 0]], .0115, w(c), OURO * .85, "Metal", seg=10)
        t.tubo([c + [.010, .024, 0], c + [.018, .042, 0]], [.0105, .004], w(c), col("#9c5b35"), "Metal", seg=10)
    t.bracadeira(.34, .94, couro, "Couro", folga=.020, abre0=.014, abre1=.006, rigido=False)
    for q in (.46, .78):
        t.bracadeira(q - .030, q + .030, linho * .7, "Couro", folga=.030, abre0=0, nervura=0, linhas=4)
    gola_pele(t, pelo, 1.500, 1.310, .056)

    p = Moldes(b)
    p.calca(col("#59603c"), ate=.10)
    for a0, a1, y1 in ((.42, 1.75, .74), (-1.75, -.42, .74), (2.0, TAU - 2.0, .70)):
        p.saia(verde * .92, 1.03, y1, a0, a1, folga=.030, roda=.085, pregas=9, fundo=.014, ponta=.030)
        p.vies(couro * .9, .0070)
    p.cinto(couro, folga=.052, alt=.040, tam=1.05)
    p.bolsa(.72, couro * 1.1, folga=.058); p.bolsa(-.78, couro * 1.1, folga=.058); p.bolsa(-1.35, couro * .85, folga=.056, tam=(.040, .060, .030))
    p.copa("lowerleg", couro * 1.05, .086, "Couro", frente=(.10, 0, 1.0), sobe=.004)
    p.bracadeira(.60, .72, couro * .8, "Couro", parte="upperleg", folga=.030, abre0=0, nervura=0, linhas=4)

    f = Moldes(b)
    f.bota(couro * .9, alto=.26, dobra=pelo * 1.15, tiras=ESCURO, altura_dobra=.14)

    h = Moldes(b)

    def dobra_aba(G, a, q):
        G = G.copy()
        r = np.hypot(G[..., 0], G[..., 2] + .03)
        k = np.clip((r - .20) / .12, 0, 1) * (G[..., 1] < 1.84)
        G[..., 1] += k ** 1.6 * (.085 * np.clip(np.abs(np.sin(a)), 0, 1) ** 2.5 - .016 * np.cos(a))
        G[..., 2] += k * .050 * np.clip(np.cos(a), 0, 1) ** 2
        vinco = np.exp(-(G[..., 0] / .035) ** 2) * np.clip((G[..., 1] - 1.93) / .06, 0, 1)
        G[..., 1] -= .032 * vinco
        return G
    feltro = col("#3c5c38")
    h.torno([(.003, 2.000), (.060, 1.998), (.110, 1.980), (.148, 1.930), (.172, 1.850), (.184, 1.806), (.225, 1.792), (.285, 1.784), (.318, 1.780)], feltro, "Pano", prof=1.10, mexe=dobra_aba, cols=52, esp=.011)
    h.vies(couro, .008, "Couro")
    h.torno([(.164, 1.880), (.176, 1.856), (.187, 1.826), (.190, 1.808)], couro * .8, "Couro", prof=1.10)
    w = b.osso(1, head=1)                               # pena
    P = np.array([[-.186, 1.835, .030], [-.205, 1.93, -.010], [-.218, 2.02, -.075], [-.215, 2.085, -.165]])
    from scipy.interpolate import PchipInterpolator
    k = np.linspace(0, 3, 15)
    P = np.stack([PchipInterpolator(np.arange(4), P[:, i])(k) for i in range(3)], 1)
    h.tubo(P, [.007] + [.013 + .020 * math.sin(math.pi * min(i / 12, 1)) for i in range(13)] + [.003], w, lambda V: np.where((V[:, 1:2] > 2.03), col("#f0e6d0"), col("#c2452f")), "Pano", seg=8, achata=(1, .22))
    h.tubo(P[:-1], .0045, w, col("#f0e6d0"), "Pano", seg=5)
    assenta(h, .184, 1.10, 1.806, y1=1.752, altura=.86, aba=1.15)
    return dict(top=t, bottom=p, feet=f, helm=h)


SETS = dict(feiticeiro=feiticeiro, patrulheiro=patrulheiro, arcano=arcano, cacador=cacador)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or SETS:
        for peca, m in SETS[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
