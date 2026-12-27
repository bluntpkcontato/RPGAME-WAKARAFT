"""Sets de classe: um conjunto só do Guardião, um do Arcanista, um do Patrulheiro e um do Druida.
Peças: helm, top, bottom, gloves, feet. Usa os moldes de armaduras.py/sets.py mais o kit de
acabamento daqui (folha, gema, risca, galho).

    python tools/alfaiate/classes.py [alvorada astral fenix falcao serpe raizes lunar] [--so=helm]

Regras de arte: um símbolo por classe, ombro que sobe ao lado da cabeça, friso duplo, gema na
cintura e no peito, painel central bordado. O rosto fica sempre à mostra."""
from armaduras import *
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator, PchipInterpolator


def un(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def curva(pts, n):
    pts = np.asarray(pts, float)
    k = np.linspace(0, len(pts) - 1, n)
    return np.stack([PchipInterpolator(np.arange(len(pts)), pts[:, i])(k) for i in range(pts.shape[1])], 1)


# ------------------------------------------------------------------ kit de acabamento
PERFIL = {
    "pena": lambda t: np.where(t < .22, (np.maximum(t, 0) / .22) ** .5 * .92 + .08, np.maximum(1 - ((t - .22) / .78) ** 2.4, 0) ** .75),
    "folha": lambda t: np.sin(math.pi * np.clip(t, 0, 1) ** .72) ** .85 + .04 * (1 - t),
    "lamina": lambda t: np.maximum(1 - t ** 1.9, 0) ** .8 * (.72 + .42 * np.sin(math.pi * np.clip(t * .9 + .05, 0, 1))),
    "cristal": lambda t: np.where(t < .62, .62 + .38 * t / .62, np.maximum(1 - (t - .62) / .38, 0)),
}


def solta(m, n0, nome, raiz, ponta, tipo="pena", livre=.35, cada=False):
    """as peças m.pecas[n0:] passam a balançar no jogo (cloth_motion.gd): "pena" fica de pé e verga
    para trás na corrida; "pende" cai com o peso. O pé da peça (até `livre` do comprimento) segue o
    corpo. Um osso por osso-pai, com os mesmos pesos de antes: braço erguido não descola a pena.
    cada: o comprimento conta a partir do pé de cada folha (p.eixo), não do grupo."""
    raiz, ponta = np.asarray(raiz, float), np.asarray(ponta, float)
    pecas = m.pecas[n0:] if isinstance(n0, int) else n0
    for p in pecas:
        a, z = p.eixo if cada else (raiz, ponta)
        d = z - a
        s = sm(np.clip((p.V - a) @ d / d.dot(d), 0, 1) / livre)
        p.W = np.array(p.W, float)
        p.cloth = dict(p.cloth)
        for i in np.flatnonzero(p.W.max(0) > .02):
            pai = m.b.bones[i]
            osso = "pano_%s-%s-%s" % (tipo, pai, nome)
            PANO[osso + "_0"], PANO[osso + "_1"] = (pai, raiz), (osso + "_0", ponta)
            p.cloth[osso + "_0"] = p.cloth.get(osso + "_0", 0) + p.W[:, i] * s
            p.cloth[osso + "_1"] = np.zeros(len(p.V))      # só marca a ponta
            p.W[:, i] *= 1 - s


def solta_grupos(m, n0, nome, k=1, **kw):
    """reparte folhas, leques e cogumelos em k grupos vizinhos e solta cada um"""
    pecas = m.pecas[n0:]
    Z = np.array([p.eixo[1] for p in pecas])
    D = Z - Z.mean(0)
    x = D @ np.linalg.svd(D, full_matrices=False)[2][0]
    faixa = np.argsort(np.argsort(x)) * k // len(x)
    for g in range(k):
        q = [p for p, f in zip(pecas, faixa) if f == g]
        solta(m, q, "%s%d" % (nome, g), np.mean([p.eixo[0] for p in q], 0), np.mean([p.eixo[1] for p in q], 0), cada=True, **kw)


def com_eixo(fn, eixo):
    """guarda em cada peça nova de onde ela nasce e onde acaba (para solta_grupos)"""
    def faz(m, *a, **k):
        n0 = len(m.pecas)
        out = fn(m, *a, **k)
        for p in m.pecas[n0:]:
            p.eixo = tuple(np.asarray(e, float) for e in eixo(*a, **k))
        return out
    faz.__doc__ = fn.__doc__
    return faz


def folha(m, base, d, n, comp, larg, cor, W, mat="Metal", dobra=0.0, forma="pena", nervo=None, friso=None, r=.0050,
          quilha=.28, linhas=9, cols=7, esp=.005, ponta=None, torce=0.0):
    """pena, folha ou lâmina com nervura: nasce em base, cresce em d, olha para n.
    dobra: metros que a ponta corre no sentido de n; ponta: cor da ponta (degradê)."""
    base, d, n = np.asarray(base, float), un(d), np.asarray(n, float)
    n = un(n - d * n.dot(d))
    s = np.cross(d, n)
    t, u = np.linspace(0, 1, linhas), np.linspace(-1, 1, cols)
    w = PERFIL[forma](t) * larg / 2
    P = base + d * (comp * t)[:, None] + n * (dobra * t ** 2)[:, None] + s * (torce * t ** 2)[:, None]
    G = P[:, None] + s * (u[None] * w[:, None])[..., None] + n * (quilha * w[:, None] * (1 - np.abs(u)[None] ** 1.3))[..., None]
    C = np.broadcast_to(np.asarray(cor, float), G.shape).copy()
    if ponta is not None:
        k = sm((t - .35) / .6)[:, None, None]
        C = C * (1 - k) + np.asarray(ponta) * k
    C = C * (1 - .16 * np.abs(u) ** 2)[None, :, None]
    ult = getattr(m, "ult", None)
    p = m.grade(G, np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], (linhas, cols, len(m.b.bones))), C.reshape(-1, 3), mat, False, esp=esp, vinco=40)
    m._confere(p, P.mean(0) - n * .1)
    novas = [p]
    if friso is not None:
        novas.append(m.tubo(np.concatenate([G[:, 0], G[::-1, -1]]), r, W, friso, "Metal", seg=5))
    if nervo is not None:
        k = int(linhas * .9)
        novas.append(m.tubo(G[:k, cols // 2] + n * .001, np.linspace(r * .95, r * .35, k), W, nervo, "Metal" if mat == "Metal" else mat, seg=5))
    m.ult = ult
    return novas


folha = com_eixo(folha, lambda base, d, n, comp, *a, **k: (base, np.asarray(base, float) + un(d) * comp))


def gruda(pecas, sup):
    """peças soltas passam a balançar com a última superfície de pano (sup = m.ult)"""
    G, W, cl, _ = sup
    kd = cKDTree(G.reshape(-1, 3))
    Wf = W.reshape(-1, W.shape[-1])
    for p in pecas:
        # a peça inteira usa o peso da raiz: não estica
        _, i = kd.query(p.V[:1])
        p.W = np.repeat(Wf[i], len(p.V), 0)
        p.cloth = {k: np.repeat(v.reshape(-1)[i], len(p.V)) for k, v in cl.items()}


def ponto(sup, y, a):
    """ponto e normal de uma superfície de pano ou placa (m.ult) na linha y e na coluna a (0..1)"""
    G = sup[0]
    j = int(round(a * (G.shape[1] - 1)))
    i = int(np.argmin(np.abs(G[:, j, 1] - y)))
    i0, i1, j0, j1 = max(i - 1, 0), min(i + 1, G.shape[0] - 1), max(j - 1, 0), min(j + 1, G.shape[1] - 1)
    d, l = G[i1, j] - G[i0, j], G[i, j1] - G[i, j0]
    n = un(np.cross(d, l))
    c = np.array([0, G[i, j, 1], -.03])
    return G[i, j], (n if n.dot(G[i, j] - c) > 0 else -n), un(d)


def gema(m, c, n, tam, W, metal, cor, up=(0, 1, 0), aro=.0065, facetas=8, base=True):
    """pedra lapidada em engaste: chapa, aro em volta e a pedra acesa"""
    ult = getattr(m, "ult", None)
    c, n = np.asarray(c, float), un(n)
    up = np.asarray(up, float)
    up = un(up - n * up.dot(n))
    B = np.stack([np.cross(up, n), up, n], 1)
    w, h = tam
    if base:
        m.bola(c, (w * 1.30, h * 1.30, min(w, h) * .34), W, np.asarray(metal) * .72, "Metal", 18, 7, B)
    th = np.linspace(0, TAU, 25)
    m.tubo(c + (np.cos(th)[:, None] * B[:, 0] * w * 1.10 + np.sin(th)[:, None] * B[:, 1] * h * 1.10) + n * min(w, h) * .28, aro, W, metal, "Metal", seg=7, tampa=False)
    o = c + n * min(w, h) * .30
    p = m.bola(o, (w, h, min(w, h) * .62), W, cor, "Brilho", facetas, 6, B)
    if p is not None:                                  # claro em cima, fundo embaixo
        k = np.clip(((p.V - o) @ B[:, 1] / h + (p.V - o) @ B[:, 0] / w * .4) * .5 + .5, 0, 1)[:, None]
        p.C = np.clip(np.asarray(cor) * (.42 + .75 * k) + .30 * k ** 3, 0, 1)
    m.bola(o + n * min(w, h) * .46 + B[:, 1] * h * .38 - B[:, 0] * w * .30, min(w, h) * .17, W, np.array([.95, .97, 1.0]), "Brilho", 6, 4)
    m.ult = ult


def risca(m, sup, tracos, cor, r=.0055, mat="Metal", e=.004, frente=1, passo=.012):
    """grava desenho em cordão sobre uma superfície (m.ult): x, y no plano da frente ou das costas"""
    G, W, cl, _ = sup
    P = G.reshape(-1, 3)
    ok = P[:, 2] * frente > -.055 * frente if frente > 0 else P[:, 2] < -.08
    P, Wf = P[ok], W.reshape(-1, W.shape[-1])[ok]
    C = {k: v.reshape(-1)[ok] for k, v in cl.items()}
    lin, per = LinearNDInterpolator(P[:, :2], P[:, 2]), NearestNDInterpolator(P[:, :2], P[:, 2])
    kd = cKDTree(P[:, :2])
    for tr in tracos:
        tr = np.asarray(tr, float)
        s = np.append(0, np.cumsum(np.linalg.norm(np.diff(tr, axis=0), axis=1)))
        k = np.linspace(0, s[-1], max(int(s[-1] / passo), 3))
        xy = np.stack([np.interp(k, s, tr[:, i]) for i in (0, 1)], 1)
        z = lin(xy)
        z = np.where(np.isnan(z), per(xy), z)
        _, i = kd.query(xy)
        t = m.tubo(np.column_stack([xy, z + e * frente]), r, m.b.osso(1, chest=1), cor, mat, seg=6)
        q = np.concatenate([np.repeat(np.arange(len(xy)), 6), [0, len(xy) - 1]])
        t.W = Wf[i][q]
        t.cloth = {n: v[i][q] for n, v in C.items()}


def margem(m, sup, k, cor, r=.0040, mat="Pano", e=.005, topo=False, linhas=None):
    """friso interno: acompanha a beirada do pano, k colunas para dentro"""
    G, W, cl, _ = sup
    n0, n1 = G.shape[:2]
    kl = linhas if linhas is not None else k
    ij = [(i, k) for i in range(0, n0 - kl)] + [(n0 - 1 - kl, j) for j in range(k + 1, n1 - k - 1)] + [(i, n1 - 1 - k) for i in range(n0 - 1 - kl, -1, -1)]
    if topo:
        ij = [x for x in ij if x[0] >= kl]
    I, J = np.array(ij).T
    N = normals_grade(G)
    t = m.tubo(G[I, J] + N[I, J] * e, r, m.b.osso(1, chest=1), cor, mat, seg=6)
    q = np.concatenate([np.repeat(np.arange(len(I)), 6), [0, len(I) - 1]])
    t.W = W[I, J][q]
    t.cloth = {n: v[I, J][q] for n, v in cl.items()}
    return t


def normals_grade(G):
    N = np.cross(np.gradient(G, axis=0), np.gradient(G, axis=1))
    N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
    c = np.array([0, 0, -.03])
    F = G - c
    F[..., 1] = 0
    return N * np.where((N * F).sum(-1).mean() > 0, 1, -1)


def ombro_nobre(m, cor, friso, esmalte, rr=.170, largo=1.30, laminas=3, sobe=.016, fora=.020, lados="lr", aba=.22, mat="Metal", dentes=.05, fim=2.35, comeco=-.10, fio=None):
    """ombreira grande: aba erguida junto ao pescoço, painel esmaltado com friso próprio e lâminas em
    degraus. Devolve S(s, ph, psi, e): ponto da casca, para engastar coisas em cima."""
    b = m.b
    fio = friso if fio is None else fio
    c0 = b.at["upperarm.l"] + [.010 + fora, -.012 + sobe, -.008]

    def S(sg, ph, psi, R):
        ph, psi, R = np.broadcast_arrays(np.asarray(ph, float), np.asarray(psi, float), np.asarray(R, float))
        return np.stack([sg * (c0[0] + R * np.cos(psi) * np.sin(ph)), c0[1] + R * np.cos(psi) * np.cos(ph), c0[2] + R * 1.04 * np.sin(psi)], -1)
    ed = np.linspace(comeco, fim, laminas + 1)
    ed[1:-1] += .30 * (1 - np.arange(1, laminas) / laminas)
    for s, sg in (("l", 1), ("r", -1)):
        if s not in lados:
            continue
        for i in range(laminas):
            p0, p1 = ed[i] - (.18 if i else 0), ed[i + 1]
            q, w = np.linspace(0, 1, 11)[:, None], largo * (1 - .11 * i)
            u = np.linspace(-1, 1, 23)[None, :]
            ph = p0 + (p1 - p0) * q + dentes * (1.2 * bell(u, 0, .16) + bell(np.abs(u), .78, .14)) * q ** 1.5
            R = rr * (1 - .045 * i) * (1 + .16 * q ** 2.4) + .010 * bell(u, 0, .12) * np.sin(q * math.pi / 2)
            if i == 0:
                R = R + rr * aba * (1 - q) ** 3 * (1 - .75 * u ** 2)
            mix = (.40, .68, .88, .95)[min(i, 3)]
            W = b.osso(1, **{"upperarm_" + s: mix, "shoulder_" + s: (1 - mix) * .7, "chest": (1 - mix) * .3})
            cc = c0 * [sg, 1, 1]
            lamina(m, S(sg, ph, u * w, R), W, np.asarray(cor) * (1 - .07 * i), friso, centro=cc, r=.0074, topo=(i == 0), mat=mat)
            if esmalte is not None:                    # painel de dentro, um dedo acima
                a, z = (.30, .80) if i == 0 else (.42, .84)
                uu = np.linspace(-.80, .80, 19)[None, :]
                qq = a + (z - a) * np.linspace(0, 1, 7)[:, None]
                ph2 = p0 + (p1 - p0) * qq + dentes * (1.2 * bell(uu, 0, .16) + bell(np.abs(uu), .78, .14)) * qq ** 1.5
                R2 = rr * (1 - .045 * i) * (1 + .16 * qq ** 2.4) + .010 * bell(uu, 0, .12) * np.sin(qq * math.pi / 2) + .006
                if i == 0:
                    R2 = R2 + rr * aba * (1 - qq) ** 3 * (1 - .75 * uu ** 2)
                lamina(m, S(sg, ph2, uu * w, R2), W, esmalte, fio, centro=cc, r=.0040, esp=.005, mat=mat)
            for k in (-.90, .90):
                P = S(sg, p0 + (p1 - p0) * .62, k * w, rr * (1 - .045 * i) * 1.06 + .004)
                m.bola(P, .0085, W, friso, "Metal", 8, 5)
    return S, c0


def espelho(tr):
    return [tr, [(-x, y) for x, y in tr]]


def arco(cx, cy, r, a0, a1, n=18, ry=None):
    a = np.linspace(a0, a1, n)
    return np.stack([cx + np.sin(a) * r, cy + np.cos(a) * (ry or r)], 1)


def sol(cx, cy, r, raios=12):
    """sol de cordão: disco, raios compridos e curtos"""
    out = [arco(cx, cy, r * .46, 0, TAU, 20)]
    for i in range(raios):
        a = TAU * i / raios
        f = 1.0 if i % 2 == 0 else .74
        out.append([(cx + math.sin(a) * r * .60, cy + math.cos(a) * r * .60), (cx + math.sin(a) * r * f, cy + math.cos(a) * r * f)])
    return out


def galho(m, pts, r0, r1, W, cor, mat="Couro", n=12, seg=7, ponta=None):
    """galho ou chifre: afina até a ponta"""
    P = curva(pts, n)
    r = np.linspace(r0, r1, n) * (1 + .07 * np.sin(np.arange(n) * 2.3))
    c0 = np.asarray(cor, float)
    if ponta is None:
        return m.tubo(P, r, W, c0, mat, seg=seg)
    k = np.concatenate([np.repeat(np.linspace(0, 1, n) ** 1.6, seg), [0, 1]])[:, None]
    t = m.tubo(P, r, W, c0, mat, seg=seg)
    t.C = c0 * (1 - k) + np.asarray(ponta) * k
    return t


def coxote(p, cor, friso, couro, t0=.24, t1=.86, meia=1.45, folga=.026, mat="Metal"):
    """placa da coxa com tiras atrás"""
    b = p.b
    for s, sg in (("l", 1), ("r", -1)):
        f = p.membro("upperleg." + s, "lowerleg." + s, (THIGH, CALF), 0, 1, 0)
        W = b.osso(1, **{"upperleg_" + s: 1})
        u, q = np.linspace(-1, 1, 17)[None, :], np.linspace(0, 1, 9)[:, None]
        tt = t0 - .05 * np.clip(1 - np.abs(u), 0, 1) + (t1 - t0 + .02 * np.abs(u)) * q
        G = f(tt, sg * .25 + u * meia, folga + .016 * np.clip(1 - np.abs(u) * 2, 0, 1) + .008 * np.sin(q * math.pi))
        lamina(p, G, W, cor, friso, mat=mat, centro=G.mean((0, 1)) - [0, 0, .08])
        for k in (.38, .56, .74):
            a = np.linspace(1.3, TAU - 1.3, 21)
            p.tubo(f(np.full(21, k), a + sg * .25, np.full(21, folga - .006)), .020, W, couro, "Couro", seg=8, achata=(1, .35))


def wombro(b, s, alto=False):
    """peso do que nasce em cima do ombro: acompanha o ombro mais que o braço"""
    return b.osso(1, **({"upperarm_" + s: .22, "shoulder_" + s: .48, "chest": .30} if alto else {"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}))


# ------------------------------------------------------------------ GUARDIÃO: Sentinela da Alvorada
def alvorada(b):
    aco, esc, ouro = col("#a3adc2"), col("#5b6680"), col("#dd9f33")
    azul, noite, chama, couro = col("#2a4fb0"), col("#1d2a55"), col("#58cdf7"), col("#4c3527")
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- peito: couraça gravada, sol no centro
    t.camisa(noite * .55, "Malha", folga=.012, manga=1.93, bufa=.004, barra=1.0, dobras=.35)
    t.couraca(aco, friso=ouro, folga=.028, quilha=.018, peito=.034)
    placa = t.ult
    lado = [(.030, 1.215), (.085, 1.200), (.128, 1.225), (.146, 1.275), (.140, 1.335), (.105, 1.372)]
    for tr in espelho(curva(lado, 24)):
        risca(t, placa, [tr], ouro, .0062)
    for tr in espelho(curva([(.045, 1.232), (.088, 1.221), (.118, 1.242), (.130, 1.280), (.126, 1.325)], 20)):
        risca(t, placa, [tr], ouro * .8, .0034)
    for y, l in ((1.150, .118), (1.098, .110)):
        for tr in espelho(curva([(0, y - .040), (l * .5, y - .014), (l, y + .010)], 14)):
            risca(t, placa, [tr], ouro, .0050)
    c, n, _ = ponto(placa, 1.292, 0.0)
    for i in range(16):                                 # raios em lâmina
        a = TAU * i / 16
        d = np.array([math.sin(a), math.cos(a), 0])
        L = (.080, .052)[i % 2] * (1.18 if i in (0, 8) else 1)
        folha(t, c + d * .022 + n * .010, d - n * .10, n, L, .020 if i % 2 == 0 else .015, ouro * (1.05 if i % 2 == 0 else .85), peito, forma="lamina", quilha=.45, linhas=6, cols=5)
    gema(t, c + n * .016, n, (.028, .028), peito, ouro, chama, aro=.0072)
    t.gorjal(esc, y1=1.425, friso=ouro)

    # --- ombros: casca esmaltada, sol engastado e a asa que sobe ao lado da cabeça
    S, c0 = ombro_nobre(t, aco, ouro, azul, rr=.170, largo=1.32, laminas=3)
    for s, sg in (("l", 1), ("r", -1)):
        W = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
        o = S(sg, .62, 0, .205)
        nn = un(o - c0 * [sg, 1, 1])
        u = un(np.cross([0, 0, 1.0], nn))
        v = np.cross(nn, u)
        for i in range(12):
            d = u * math.sin(TAU * i / 12) + v * math.cos(TAU * i / 12)
            folha(t, o + d * .024, d - nn * .30, nn, (.058, .036)[i % 2], .018, ouro, W, forma="lamina", quilha=.45, linhas=6, cols=5)
        gema(t, o + nn * .004, nn, (.027, .027), W, ouro, chama, aro=.0075)
        W = wombro(b, s, True)
        for i, (z, L, lar, ab, tr) in enumerate(((.040, .200, .074, .62, .02), (-.005, .290, .088, .50, -.02), (-.055, .245, .080, .58, -.07), (-.100, .170, .066, .72, -.12))):
            base = np.array([sg * (.232 + .010 * (i in (1, 2))), 1.440 - .012 * i, z])
            folha(t, base, [sg * ab, 1, tr * 3], [sg, -.45, .25], L, lar, aco * (1.04 - .05 * i), W, dobra=-.030,
                  forma="lamina", friso=ouro, nervo=ouro * .9, r=.0066, quilha=.24, linhas=12, cols=9, esp=.008)
    t.copa("lowerarm", aco, .094, frente=(.80, 0, -.60))

    # --- capa azul com o sol nas costas
    t.capa(azul, y0=1.415, y1=.20, larga=.40, mat="Pano", longe=.075, fundo=.030)
    pano = t.ult
    t.vies(ouro, .0095)
    risca(t, pano, sol(0, .92, .135, 16), ouro, .0065, "Pano", .006, -1)
    risca(t, pano, [arco(0, .92, .165, 0, TAU, 36)], ouro * .85, .0045, "Pano", .006, -1)
    margem(t, pano, 2, ouro * .85, .0055)
    for y in (.60, .50, .40):
        w = .11 + (.60 - y) * .25
        for tr in espelho(curva([(0, y - .055), (w * .55, y - .020), (w, y + .030)], 14)):
            risca(t, pano, [tr], ouro * .85, .0050, "Pano", .006, -1)

    # --- quadril: tabardo bordado entre escarcelas, cinto com o sol
    p.calca(noite * .55, ate=.10, larga=.004, dobras=.5)
    p.escarcela(aco, ouro, centros=(math.pi,), meia=.46, y0=.985, y1=.76, laminas=2, folga=.046, abre=.070, bico=.045)
    p.escarcela(aco, ouro, centros=(-1.06, 1.06), meia=.54, y0=.985, y1=.68, laminas=3, folga=.044, abre=.112, bico=.034)
    p.saia(azul * .72, 1.0, .40, -.44, .44, folga=.040, roda=.098, pregas=7, fundo=.012, ponta=.05, cols=27, linhas=18)
    p.vies(ouro * .8, .0065)
    p.saia(azul, 1.0, .33, -.27, .27, folga=.058, roda=.112, pregas=5, fundo=.010, ponta=.09, cols=23, linhas=22, esp=.008)
    pano = p.ult
    p.vies(ouro, .0095)
    risca(p, pano, sol(0, .62, .058, 12), ouro, .0050, "Pano", .006)
    risca(p, pano, [[(0, .78), (.026, .745), (0, .71), (-.026, .745), (0, .78)], [(0, .53), (.020, .50), (0, .435), (-.020, .50), (0, .53)]], ouro, .0045, "Pano", .006)
    margem(p, pano, 2, ouro * .85, .0036)
    p.cinto(couro, None, folga=.060, alt=.040)
    for s in (-1, 1):
        p.cinto(ouro, None, folga=.063, y=1.012 + s * .042, alt=.0075, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0.0, .078)
    for i in range(12):
        a = TAU * i / 12
        d = np.array([math.sin(a), math.cos(a), 0])
        folha(p, c + d * .030, d - [0, 0, .25], [0, 0, 1], (.044, .030)[i % 2], .018, ouro, w, forma="lamina", quilha=.4, linhas=5, cols=5)
    gema(p, c + [0, 0, .004], [0, 0, 1], (.029, .029), w, ouro, chama, aro=.0075)
    for a in (-1.55, -.62, .62, 1.55):
        gema(p, p.no_tronco(1.012, a, .066), [math.sin(a), 0, math.cos(a)], (.012, .015), w, ouro, azul * 1.5, aro=.0045)
    coxote(p, aco * .97, ouro, couro)
    joelheira(p, aco, ouro, .102, .030, .045, folga=.012)

    # --- manoplas
    manopla(g, aco, ouro, noite, .24, 0, True)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        c = fm(np.array([.40]), np.array([sg * math.pi / 2]), np.array([.066]))[0]
        gema(g, c, [sg, .12, 0], (.017, .024), W, ouro, chama, aro=.0052)
        for tt in (.30, .52):
            a = sg * math.pi / 2 + np.linspace(-.85, .85, 15)
            g.tubo(fm(tt + .06 * np.abs(np.linspace(-1, 1, 15)), a, np.full(15, .058) + .010 * (1 - np.abs(np.linspace(-1, 1, 15)))), .0042, W, ouro * .85, "Metal", seg=5)

    # --- botas de placa
    f.bota(esc, alto=.12, folga=.014, mat="Metal", rugas=0, bico=aco)
    f.bracadeira(.12, .90, aco * .95, parte="lowerleg", folga=.024, abre0=.012, abre1=.008, nervura=.0)
    caneleira(f, aco, ouro, .10, .92, .10, .036)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for tt in (.40, .60):
            u = np.linspace(-1, 1, 15)
            f.tubo(fm(tt - .07 * (1 - np.abs(u)), u * 1.2, .046 + .018 * np.clip(1 - np.abs(u) * 2.4, 0, 1)), .0046, W, ouro * .9, "Metal", seg=5)
        c = fm(np.array([.24]), np.array([0.0]), np.array([.060]))[0]
        gema(f, c, [0, .1, 1], (.015, .022), W, ouro, chama, aro=.0050)
    escarpe(f, aco, ouro)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=elmo_alvorada(b, aco, esc, ouro, azul, chama))


def elmo_alvorada(b, aco, esc, ouro, azul, chama):
    """elmo aberto: cúpula com crista, viseira erguida em V, faces laterais, nuca em lâminas e asas"""
    h = Moldes(b)
    w = b.osso(1, head=1)
    cz = -.0375
    alt, rai = [1.728, 1.762, 1.804, 1.844, 1.870], [.152, .147, .131, .098, .052]

    def na(a, y, e, prof=1.13):
        a, y, e = np.broadcast_arrays(np.asarray(a, float), np.asarray(y, float), np.asarray(e, float))
        R = np.interp(y, alt, rai) + e
        return np.stack([np.sin(a) * R, y, np.cos(a) * R * prof + cz], -1)
    h.torno([(.003, 1.878)] + list(zip(rai[::-1], alt[::-1])), aco, "Metal", c=(0, 0, cz), prof=1.13, cols=44, esp=.008, vinco=50)
    for x in (.62, -.62, math.pi - .55, math.pi + .55):                       # nervuras da cúpula
        yy = np.linspace(1.752, 1.862, 9)
        h.tubo(na(np.full(9, x), yy, .002), np.linspace(.0062, .0040, 9), w, ouro * .9, "Metal", seg=6)
    # nuca: casco e duas lâminas que abrem
    h.torno([(.152, 1.745), (.154, 1.690), (.152, 1.630), (.150, 1.580)], aco * .96, "Metal", c=(0, 0, cz), prof=1.10, a0=1.30, a1=TAU - 1.30, cols=34, esp=.008, vinco=50)
    for r0, y0, r1, y1, a0 in ((.158, 1.600, .176, 1.545, 1.42), (.164, 1.558, .198, 1.492, 1.56)):
        _, L = h.torno([(r0, y0), ((r0 + r1) / 2 - .003, (y0 + y1) / 2), (r1, y1)], aco * .92, "Metal", c=(0, 0, cz), prof=1.08, a0=a0, a1=TAU - a0, cols=32, esp=.008, vinco=50)
        h.tubo(np.concatenate([L[:, 0], L[-1, 1:-1], L[::-1, -1]]), .0066, w, ouro, "Metal", seg=7)
    # faces: recuam no olho e avançam no queixo
    for sg in (1, -1):
        q = np.linspace(0, 1, 15)[:, None]
        u = np.linspace(0, 1, 13)[None, :]
        fr = np.interp(q, [0, .20, .42, .70, 1], [.70, .84, .86, .62, .52])
        a = fr + (1.62 - fr) * u
        yb = 1.492 + .075 * u ** .8
        y = 1.745 + (yb - 1.745) * q
        R = .157 + .010 * q ** 2 + .006 * np.sin(math.pi * u)
        G = np.stack([sg * np.sin(a) * R * (1 - .16 * sm((q - .55) / .45) * (1 - u)), y, np.cos(a) * R * 1.12 + cz + .016 * sm((q - .5) / .5) * (1 - u)], -1)
        lamina(h, G, w, aco, ouro, centro=(0, 1.62, cz), r=.0070)
        e = np.array([sg * .006, 0, .003])
        I = np.arange(4, 13)
        h.tubo(np.concatenate([G[I, 2], G[12, 3:10], G[I[::-1], 9]]) + e, .0038, w, ouro * .85, "Metal", seg=6)
        for k in (5, 7, 9):                             # respiros gravados
            h.tubo(G[k, 4:8] + e, .0044, w, esc * .45, "Metal", seg=6)
    # viseira erguida: chapa azul em V sobre a testa
    u = np.linspace(-1, 1, 31)[None, :]
    q = np.linspace(0, 1, 7)[:, None]
    bico = np.exp(-(u / .20) ** 2)
    y1, y0 = 1.722 + .012 * u ** 2 - .020 * bico, 1.775 + .030 * bico + .020 * np.abs(u) ** 3
    G = na(u * 1.52, y0 + (y1 - y0) * q, 0)
    k = (.010 + .012 * q + .012 * bico * q)
    a = u * 1.52
    G = G + np.stack([np.sin(a) * k, 0 * k, np.cos(a) * k], -1)
    lamina(h, G, w, azul, ouro, centro=(0, 1.75, cz), r=.0080)
    h.tubo(G[3] + np.stack([np.sin(a[0]), 0 * a[0], np.cos(a[0])], -1) * .003, .0036, w, ouro * .85, "Metal", seg=6)
    # crista em lâmina, da testa à nuca
    th = np.linspace(.34, math.pi - .55, 25)
    ce = np.array([0, 1.735, cz])
    base = ce + np.stack([0 * th, np.sin(th) * .138, np.cos(th) * .160], -1)
    alto = .012 + .040 * np.sin(np.linspace(.15, 1, 25) * math.pi) ** .8
    topo = base + np.stack([0 * th, np.sin(th), np.cos(th) - .35], -1) * alto[:, None]
    h.grade(np.stack([base, (base + topo) / 2, topo]), np.broadcast_to(w[0], (3, 25, len(b.bones))), azul, "Metal", False, esp=.012, vinco=40)
    h.tubo(topo, .0085, w, ouro, "Metal", seg=8)
    h.tubo(base, .0100, w, ouro, "Metal", seg=8)
    c = na(0, 1.785, .030)
    n = un([0, .22, 1])
    for i, (an, L_) in enumerate(((0, .100), (.55, .070), (-.55, .070), (1.10, .056), (-1.10, .056), (1.65, .044), (-1.65, .044))):
        d = np.array([math.sin(an), math.cos(an), -.16])
        folha(h, c + d * .014, d, n, L_, .026, ouro, w, forma="lamina", quilha=.45, linhas=7, cols=5)
    folha(h, c - [0, .010, .002], [0, -1, .02], n, .072, .030, ouro, w, forma="lamina", quilha=.45, linhas=7, cols=5)
    gema(h, c + n * .008, n, (.019, .023), w, ouro, chama, aro=.0060)
    for s, sg in (("l", 1), ("r", -1)):                 # asas: penas de aço em leque
        o = np.array([sg * .172, 1.722, -.035])
        for i, (el, L_, lar) in enumerate(((1.22, .235, .050), (.98, .260, .052), (.72, .240, .050), (.44, .200, .046), (.16, .150, .040))):
            d = [sg * .24, math.sin(el), -math.cos(el)]
            folha(h, o + [sg * (.012 - .004 * i), .006, -.010], d, [sg, .05, .15], L_, lar, aco * (1.05 - .05 * i), w, forma="pena", friso=ouro, nervo=ouro * .8, r=.0042, dobra=.020, linhas=11, cols=7)
        for i, (el, L_) in enumerate(((1.10, .120), (.70, .125), (.30, .100))):
            d = [sg * .20, math.sin(el), -math.cos(el)]
            folha(h, o + [sg * .020, .004, -.008], d, [sg, .05, .15], L_, .042, azul, w, forma="pena", friso=ouro, r=.0036, dobra=.012, linhas=9, cols=7)
        h.bola(o + [sg * .012, 0, 0], (.034, .034, .034), w, ouro, "Metal", 16, 9)
        gema(h, o + [sg * .040, 0, .004], [sg, .05, .10], (.018, .018), w, ouro, chama, aro=.0060, base=False)
    return h


# ------------------------------------------------------------------ mais kit: camadas, lua, estrela
def camadas(m, sup, filas, comp, larg, cores, forma="folha", mat="Pano", ponta=None, nervo=None, friso=None, r=.0030, sai=.16, dobra=.012, a0=0.0, a1=1.0,
            linhas=7, cols=5, varia=.18, quilha=.30, topo=.004, seed=1, volta=False):
    """fileiras de folhas ou penas sobre um pano (m.ult). filas: [(altura 0..1 do pano, quantas)] de baixo
    para cima; cada uma nasce no pano e balança com ele, sem esticar"""
    G, W, cl, fecha = sup
    N = normals_grade(G)
    rng = np.random.default_rng(seed)
    n0, n1 = G.shape[:2]
    for f, (q, k) in enumerate(filas):
        i = int(round(q * (n0 - 1)))
        for j in range(k):
            u = (j + .5 * (f % 2) + (0 if volta else .25)) / k
            jj = int(round((a0 + (a1 - a0) * u) * (n1 - (0 if volta else 1)))) % n1
            i2, i1 = min(i + 2, n0 - 1), max(i - 2, 0)
            d = un(G[i2, jj] - G[i1, jj])
            n = N[i, jj]
            esc = 1 + varia * (rng.random() - .5) * 2
            lado = np.cross(d, n) * (rng.random() - .5) * varia * 1.6
            cor = cores[(j + f) % len(cores)] * (.90 + .20 * rng.random())
            ps = folha(m, G[i, jj] + n * (topo + .003 * f), d + n * sai + lado, n, comp * esc, larg * (1 + (esc - 1) * .5), cor, m.b.osso(1, chest=1), mat=mat, dobra=dobra, forma=forma,
                       nervo=nervo, friso=friso, r=r, quilha=quilha, linhas=linhas, cols=cols, esp=.004, ponta=ponta)
            for p in ps:
                p.W = np.repeat(W[i, jj][None], len(p.V), 0)
                p.cloth = {c: np.full(len(p.V), v[i, jj]) for c, v in cl.items()}


def colarinho(t, cor, friso=None, y0=1.440, y1=1.505, r=.106):
    """tira fechada rente ao pescoço: esconde o corte da camisa"""
    _, G = t.torno([(r, y1), (r + .003, (y0 + y1) / 2), (r + .016, y0)], cor, "Pano", c=(0, 0, -.052), prof=.96, osso={"neck": .5, "chest": .5}, cols=40, esp=.010,
                   mexe=lambda G, a, q: G - np.stack([0 * a, .030 * np.clip(np.cos(a), 0, 1), -.010 * np.clip(np.cos(a), 0, 1)], -1))
    if friso is not None:
        t.tubo(np.vstack([G[0], G[0, :1]]), .0062, t.b.osso(1, neck=.5, chest=.5), friso, "Metal", seg=7, tampa=False)


def vies_frente(m, sup, cor, r=.0085, z=-.055):
    """friso só na parte da frente da barra (atrás a capa cobre)"""
    G, W = sup[0][-1], sup[1][-1]
    n = len(G)
    j = [k % n for k in range(-n // 2, n // 2) if G[k % n, 2] > z]
    t = m.tubo(G[j], r, m.b.osso(1, chest=1), cor, "Pano", seg=7)
    t.W = W[j][np.concatenate([np.repeat(np.arange(len(j)), 7), [0, len(j) - 1]])]


def anel_canela(f, t, folga, cor, r=.0065):
    """friso em volta do cano da bota"""
    for s in "lr":
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        f.tubo(fm(np.full(33, t), np.linspace(0, TAU, 33), np.full(33, folga)), r, f.b.osso(1, **{"lowerleg_" + s: 1}), cor, "Metal", seg=7, tampa=False)


def lua(m, c, n, R, W, cor, up=(0, 1, 0), grosso=.27, abre=.62, mat="Metal", achata=.55):
    """crescente de pontas para cima"""
    c, n = np.asarray(c, float), un(n)
    up = np.asarray(up, float)
    up = un(up - n * up.dot(n))
    x = np.cross(up, n)
    a = np.linspace(abre, TAU - abre, 27)
    P = c + (np.sin(a) * R)[:, None] * x + (np.cos(a) * R)[:, None] * up
    r = R * grosso * np.sin(np.linspace(.04, math.pi - .04, 27)) ** .8 + .0012
    return m.tubo(P, r, W, cor, mat, seg=10, achata=(1, achata))


def estrela(m, c, n, R, W, cor, pontas=8, up=(0, 1, 0), mat="Metal"):
    c, n = np.asarray(c, float), un(n)
    up = np.asarray(up, float)
    up = un(up - n * up.dot(n))
    x = np.cross(up, n)
    for i in range(pontas):
        a = TAU * i / pontas
        L = R * (1 if i % 2 == 0 else .56)
        folha(m, c, x * math.sin(a) + up * math.cos(a) - n * .10, n, L, R * .26, cor, W, mat=mat, forma="lamina", quilha=.5, linhas=5, cols=5, esp=.003)


def aro_cabeca(h, cor, mat="Metal", y0=1.742, y1=1.772, mexe=None, meia=(.124, .153), esp=.009):
    """aro justo no crânio; devolve na(a, y, e)"""
    pf = meia[1] / meia[0]
    h.torno([(meia[0] + .001, y1), (meia[0] + .004, (y0 + y1) / 2), (meia[0] + .001, y0)], cor, mat, c=(0, 0, -.034), prof=pf, cols=72, esp=esp, vinco=50, mexe=mexe)

    def na(a, y, e):
        a, y, e = np.broadcast_arrays(np.asarray(a, float), np.asarray(y, float), np.asarray(e, float))
        return np.stack([np.sin(a) * (meia[0] + e), y, np.cos(a) * (meia[1] + e) - .034], -1)
    return na


# ------------------------------------------------------------------ ARCANISTA: Tecelão Astral
def astral(b):
    noite, viol, lil = col("#2b2a72"), col("#6a3fb5"), col("#cdbdf0")
    ouro, astro, gelo, fundo = col("#dfa63e"), col("#67e3ff"), col("#b58bff"), col("#1c1a45")
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- túnica: pala clara no peito, estola, mangas boca de sino com o avesso claro
    t.camisa(viol * .62, folga=.010, manga=1.95, bufa=.0, fica=so_punho)
    t.camisa(noite, folga=.022, manga=1.30, bufa=.008, gola=1.468, dobras=.9)
    t.manga_solta(lil * .80, "Pano", .10, .985, .018, .112, cai=.090, pregas=8)
    t.manga_solta(noite, "Pano", .0, .88, .026, .130, cai=.085, pregas=8)
    t.vies(ouro, .0100)
    for sg in (-1, 1):                                 # estola que desce do ombro ao cinto
        t.faixa([(1.0, .20 * sg), (1.18, .22 * sg), (1.34, .34 * sg), (1.45, .92 * sg)], .070, viol, "Pano", folga=.032, friso=ouro, passos=30)
    t.faixa([(1.0, 0), (1.18, 0), (1.36, 0)], .070, lil * .92, "Pano", folga=.029, passos=22)
    for i, y in enumerate((1.075, 1.135, 1.195)):
        c = t.no_tronco(y, 0.0, .038)
        w = b.pesos(c[None], (TORSO,), 12)
        gema(t, c, [0, 0, 1], (.010, .013), w, ouro, astro, aro=.0036)
    # mantelete em duas camadas e gola alta
    t.manto(viol, 1.470, 1.215, folga=.030, pregas=12, fundo=.018, ponta=.085, abre=.070, pele=.070)
    t.vies(ouro, .0085)
    t.manto(noite, 1.478, 1.292, folga=.040, pregas=11, fundo=.014, ponta=.055, abre=.060, pele=.082)
    sup = t.ult
    t.vies(ouro, .0100)
    for sg in (-1, 1):                                 # estrelas e órbitas bordadas, frente e costas
        for fr in (1, -1):
            risca(t, sup, [[(sg * x, y) for x, y in curva([(.070, 1.300), (.105, 1.345), (.150, 1.365), (.200, 1.350)], 16)]], ouro * .9, .0036, "Pano", .005, fr)
            for x, y, R in ((.105, 1.345, .015), (.165, 1.325, .011), (.135, 1.392, .010)):
                risca(t, sup, [[(sg * x, y - R), (sg * x, y + R)], [(sg * x - R * .8, y), (sg * x + R * .8, y)]], ouro, .0036, "Metal", .007, fr)
    risca(t, sup, [arco(0, 1.375, .046, .75, TAU - .75, 24)], ouro, .0070, "Pano", .006, -1)
    risca(t, sup, sol(0, 1.378, .026, 8), ouro, .0034, "Pano", .006, -1)
    gola_alta(t, noite * .9, ouro, a0=.62, alto=1.585)
    gola_alta(t, viol, ouro, a0=.86, alto=1.545)
    # fecho: lua com estrela dentro
    c = t.no_ombro(1.362, 0.0, .080)
    c[2] = sup[0][(np.abs(sup[0][..., 0]) < .05) & (np.abs(sup[0][..., 1] - 1.362) < .05) & (sup[0][..., 2] > 0)][:, 2].max() + .010
    n = un([0, .22, 1])
    lua(t, c, n, .050, peito, ouro)
    estrela(t, c + n * .004, n, .036, peito, ouro * 1.05)
    gema(t, c + n * .010, n, (.017, .020), peito, ouro, astro, aro=.0048, base=False)
    for sg in (-1, 1):                                 # corrente entre os ombros e o fecho
        A, B = c + [sg * .048, .010, -.004], t.no_ombro(1.428, .85 * sg, .100)
        for k in (0, 1):
            s = np.linspace(0, 1, 12)[:, None]
            C = A + (B - A) * s + np.sin(s * math.pi) * np.array([0, -.022 - .024 * k, .030 + .006 * k])
            t.tubo(C, .0036, lambda V: b.osso(len(V), chest=1), ouro, "Metal", seg=5)
        gema(t, B, [sg * .75, .4, .6], (.012, .012), peito, ouro, gelo, aro=.0040)
    # ombros: lua deitada com cristais que nascem dela
    for s, sg in (("l", 1), ("r", -1)):
        W = wombro(b, s)
        o = np.array([sg * .246, 1.486, -.010])
        nn = un([sg * .55, .83, .10])
        t.bola(o - nn * .020, (.082, .040, .090), W, noite * .9, "Metal", 22, 11, np.stack([un(np.cross(nn, [0, 0, 1.0])), nn, un(np.cross(un(np.cross(nn, [0, 0, 1.0])), nn))], 1))
        th = np.linspace(0, TAU, 33)
        u = un(np.cross(nn, [0, 0, 1.0]))
        v = np.cross(u, nn)
        t.tubo(o - nn * .012 + np.cos(th)[:, None] * u * .083 + np.sin(th)[:, None] * v * .091, .0080, W, ouro, "Metal", seg=8, tampa=False)
        lua(t, o + nn * .024 + np.array([sg * .010, 0, 0]), [sg * .95, .25, .18], .078, W, ouro, up=(sg * .15, 1, 0), grosso=.20)
        for (dz, L, lar, inc, cc) in ((.000, .175, .042, .34, astro), (.046, .115, .034, .46, gelo), (-.048, .130, .036, .44, gelo), (.020, .080, .026, .80, gelo), (-.024, .090, .028, .78, astro)):
            q = o + nn * .012 + np.array([0, 0, dz])
            d = un([sg * inc, 1, dz * 5])
            for giro in (0, 1):                        # duas lâminas cruzadas dão o volume do cristal
                nl = [sg, -.3, .3] if giro == 0 else [.3 * sg, 0, 1]
                folha(t, q, d, nl, L, lar, cc * .62, W, mat="Brilho", forma="cristal", quilha=.55, linhas=8, cols=5, ponta=cc * 1.15)
            t.tubo(np.array([q - d * .004, q + d * .022]), [lar * .52, lar * .40], W, ouro, "Metal", seg=8)

    # --- saia comprida: túnica, sobressaia aberta e painel com a constelação
    p.calca(fundo, larga=.0, ate=.10)
    p.saia(noite * .82, 1.03, .115, folga=.024, roda=.172, pregas=13, fundo=.032, barra=viol * .8, larg_barra=.090, esp=.009)
    p.vies(ouro, .0100)
    pano = p.ult
    k = max(int(.105 / .034), 2)
    G, W, cl, _ = pano                                 # segundo friso, no alto da barra
    i = G.shape[0] - 1 - k
    anel = p.tubo(np.vstack([G[i], G[i, :1]]) * [1.012, 1, 1.012], .0050, b.osso(1, hips=1), ouro * .9, "Pano", seg=6, tampa=False)
    q = np.repeat(np.append(np.arange(G.shape[1]), 0), 6)[:len(anel.V)]
    anel.W, anel.cloth = W[i][q], {c: v[i][q] for c, v in cl.items()}
    p.saia(viol, 1.035, .34, .30, TAU - .30, folga=.040, roda=.178, pregas=11, fundo=.026, abre=.42, ponta=-.10, esp=.008)
    p.vies(ouro, .0095)
    p.saia(lil, 1.03, .20, -.235, .235, folga=.052, roda=.190, pregas=5, fundo=.008, ponta=.070, cols=25, linhas=26)
    pano = p.ult
    p.vies(ouro, .0095)
    margem(p, pano, 2, viol, .0036)
    risca(p, pano, [arco(0, .800, .040, .75, TAU - .75, 20)], viol * .9, .0080, "Pano", .006)
    pts = [(-.034, .700), (.022, .655), (-.012, .590), (.040, .540), (.004, .470), (-.038, .415), (.026, .375)]
    risca(p, pano, [pts, [pts[2], (-.046, .545)], [pts[4], (.046, .440)]], viol * .8, .0028, "Pano", .005)
    for i, (x, y) in enumerate(pts + [(-.046, .545), (.046, .440), (0, .800)]):
        R = (.017, .012)[i % 2] if i < 9 else .024
        risca(p, pano, [[(x, y - R), (x, y + R)], [(x - R * .8, y), (x + R * .8, y)]], ouro, .0040, "Metal", .008)
    for sg in (-1, 1):                                 # tiras laterais com lua na ponta
        p.saia(noite * 1.15, 1.03, .50, sg * .62 - .13, sg * .62 + .13, folga=.062, roda=.182, pregas=4, fundo=.006, ponta=.050, cols=13, linhas=16)
        pano = p.ult
        p.vies(ouro, .0070)
        P, n, d = ponto(pano, .545, .5)
        a = len(p.pecas)
        lua(p, P + n * .008, n, .026, b.osso(1, hips=1), ouro)
        gema(p, P + n * .008, n, (.009, .009), b.osso(1, hips=1), ouro, astro, aro=.0030, base=False)
        gruda(p.pecas[a:], pano)
    p.cinto(viol * .55, None, folga=.070, alt=.044, mat="Pano")
    for s in (-1, 1):
        p.cinto(ouro, None, folga=.073, y=1.012 + s * .044, alt=.0075, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .086)
    lua(p, c, [0, 0, 1], .050, w, ouro)
    estrela(p, c, [0, 0, 1], .046, w, ouro)
    gema(p, c + [0, 0, .006], [0, 0, 1], (.021, .025), w, ouro, astro, aro=.0058, base=False)
    for a in (-1.7, -1.15, 1.15, 1.7):
        gema(p, p.no_tronco(1.012, a, .076), [math.sin(a), 0, math.cos(a)], (.012, .016), w, ouro, gelo, aro=.0044)

    # --- braceletes de ouro e botas
    g.bracadeira(.52, 1.0, viol * .8, "Pano", folga=.017, abre0=.004, nervura=0)
    for a, z in ((.54, .58), (.90, .97)):
        g.bracadeira(a, z, ouro, "Metal", folga=.022, abre0=0, nervura=0, linhas=4)
    dorso_da_mao(g, noite * 1.2, ouro)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        c = fm(np.array([.75]), np.array([sg * math.pi / 2]), np.array([.022]))[0]
        gema(g, c, [sg, .15, 0], (.014, .022), b.osso(1, **{"lowerarm_" + s: 1}), ouro, astro, aro=.0048)
    f.bota(noite * .95, alto=.12, dobra=viol, bico=noite * 1.25, sola="#1c1830", rugas=.7)
    escarpe(f, viol * .9, ouro)
    anel_canela(f, .28, .034, ouro, .0070)
    caneleira(f, viol * .8, ouro, .30, .90, .12, .026)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        c = fm(np.array([.44]), np.array([0.0]), np.array([.058]))[0]
        lua(f, c, [0, .1, 1], .024, W, ouro)
        gema(f, c + [0, 0, .002], [0, .1, 1], (.010, .012), W, ouro, astro, aro=.0036, base=False)

    # --- coroa: aro duplo, lua na testa e cristais dos lados
    h = Moldes(b)
    w = b.osso(1, head=1)

    def ondula(G, a, q):
        G = G.copy()
        d = np.abs(np.angle(np.exp(1j * a)))
        G[..., 1] += (1 - q) * (.018 * np.exp(-(d / .30) ** 2) + .012 * np.exp(-((d - 1.2) / .16) ** 2)) - q * .016 * np.exp(-(d / .20) ** 2)
        return G
    na = aro_cabeca(h, ouro, mexe=ondula)
    a = np.linspace(0, TAU, 73)
    h.tubo(na(a, 1.757 + .001 * np.cos(a), .0105), .0042, w, viol * 1.2, "Metal", seg=6, tampa=False)
    n = un([0, .10, 1])
    c = na(0, 1.808, .022)
    h.tubo(np.array([na(0, 1.765, .008), na(0, 1.785, .016)]), .013, w, ouro, "Metal", seg=8)
    lua(h, c + [0, .010, 0], n, .048, w, ouro, grosso=.26, abre=.70)
    estrela(h, c + [0, .006, .002], n, .034, w, ouro)
    gema(h, c + [0, .006, .006], n, (.016, .021), w, ouro, astro, aro=.0050, base=False)
    folha(h, na(0, 1.745, .012), [0, -1, .04], [0, 0, 1], .036, .017, astro * .8, w, mat="Brilho", forma="cristal", quilha=.6, linhas=6, cols=5)
    for sg in (-1, 1):
        for aa, L, cc in ((.42, .050, gelo), (.72, .040, astro), (1.02, .034, gelo)):
            P = na(aa * sg, 1.768, .008)
            nn = un([math.sin(aa) * sg, .1, math.cos(aa)])
            folha(h, P, [math.sin(aa) * sg * .22, 1, math.cos(aa) * .10], nn, L, .017, cc * .75, w, mat="Brilho", forma="cristal", quilha=.6, linhas=6, cols=5, ponta=cc * 1.1)
            h.bola(P, .0095, w, ouro, "Metal", 10, 6)
        P = na(1.50 * sg, 1.760, .010)                 # brinco: disco, lua e fio de contas
        gema(h, P, [sg, 0, .1], (.016, .016), w, ouro, astro, aro=.0055)
        n0 = len(h.pecas)
        for i, (dy, r_) in enumerate(((-.030, .0052), (-.044, .0062), (-.060, .0075))):
            h.bola(P + [sg * .010, dy, .002], r_, w, (ouro, gelo, astro)[i], "Metal" if i == 0 else "Brilho", 8, 6)
        h.tubo(np.array([P + [sg * .008, -.012, 0], P + [sg * .010, -.056, .002]]), .0022, w, ouro, "Metal", seg=5)
        solta(h, n0, "astral" + "rl"[sg > 0], P + [sg * .008, -.014, 0], P + [sg * .010, -.066, .002], "pende", .15)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ PATRULHEIRO: Falcão da Ventania
def penas_ombro(t, b, s, cores, ponta, filas, raio=.128, comp=.120, larg=.046, c0=(.012, -.008, -.008), nervo=None):
    sg = 1 if s == "l" else -1
    c = b.at["upperarm.l"] * [sg, 1, 1] + np.array([sg * c0[0], c0[1], c0[2]])
    rng = np.random.default_rng(5)
    n0 = len(t.pecas)
    for i, (el, n, k) in enumerate(filas):             # de baixo para cima
        for j in range(n):
            a = -1.75 + 3.5 * (j + .5 * (i % 2) + .25) / n        # 0 = para fora
            o = np.array([sg * math.cos(a) * math.cos(el), math.sin(el), math.sin(a) * math.cos(el)])
            if o[0] * sg < -.30 and el < .9:
                continue
            fora = un([o[0], 0, o[2]] if abs(el) < 1.35 else [sg, 0, 0])
            d = un(-np.array([0, 1.0, 0]) * math.cos(el * .85) + fora * (.42 + .75 * max(math.sin(el), 0)))
            mix = .40 + .45 * (1 - max(math.sin(el), 0))
            W = b.osso(1, **{"upperarm_" + s: mix, "shoulder_" + s: (1 - mix) * .7, "chest": (1 - mix) * .3})
            folha(t, c + o * (raio + .006 * i), d, o, comp * k * (.92 + .16 * rng.random()), larg, cores[(i + j) % len(cores)], W, mat="Pano", forma="pena", nervo=nervo,
                  r=.0030, dobra=-.012, quilha=.22, linhas=9, cols=7, ponta=ponta)
    solta_grupos(t, n0, "falcao" + s, 3, livre=.6)


def falcao(b):
    verde, musgo, couro = col("#3b6b3f"), col("#26402b"), col("#6b432a")
    cobre, creme, ambar, esc = col("#d08a45"), col("#e8dcc0"), col("#ffb637"), col("#3a271b")
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- gibão de couro em três peças sobre a camisa verde
    t.camisa(musgo * 1.15, folga=.016, manga=1.93, bufa=.014, gola=1.462)
    t.couraca(couro, folga=.032, quilha=.008, peito=.018, mat="Couro")
    placa = t.ult
    for tr in espelho(curva([(.012, 1.385), (.060, 1.330), (.120, 1.300), (.150, 1.250)], 20)):
        risca(t, placa, [tr], cobre, .0056)
    for tr in espelho(curva([(.012, 1.350), (.055, 1.298), (.112, 1.266), (.142, 1.215)], 20)):
        risca(t, placa, [tr], esc, .0036, "Couro")
    for y in (1.170, 1.125, 1.080):                    # cadarço no meio
        for sg in (-1, 1):
            t.tubo([t.no_tronco(y + .018, .12 * sg, .044), t.no_tronco(y, 0, .050), t.no_tronco(y - .018, -.12 * sg, .044)], .0046, lambda V: b.pesos(V, (TORSO,), 12), creme * .8, "Couro", seg=6)
            c = t.no_tronco(y + .018, .13 * sg, .042)
            t.bola(c, .0085, b.pesos(c[None], (TORSO,), 12), cobre, "Metal", 8, 5)
    # emblema: falcão de asas abertas
    c, n, _ = ponto(placa, 1.262, 0.0)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((1.02, .105), (1.28, .098), (1.54, .084), (1.84, .064))):
            folha(t, c + n * .008 + np.array([sg * .010, -.004 * i, 0]), [sg * math.sin(an), math.cos(an), -.34], n, L, .025, cobre * (1.05 - .08 * i), peito, forma="pena", friso=None, quilha=.35, linhas=8, cols=5)
    folha(t, c + n * .010, [0, -1, .02], n, .062, .034, cobre * .92, peito, forma="pena", quilha=.35, linhas=7, cols=5)
    folha(t, c + n * .012 - [0, .006, 0], [0, 1, -.05], n, .052, .026, cobre * 1.05, peito, forma="cristal", quilha=.5, linhas=7, cols=5)
    gema(t, c + n * .014, n, (.015, .019), peito, cobre, ambar, aro=.0048)
    # tira da aljava, meia capa e lenço
    t.faixa([(1.03, -1.0), (1.18, -.45), (1.32, .22), (1.44, .95), (1.40, 1.9), (1.20, 2.8), (1.03, 3.6)], .040, esc * 1.3, folga=.052, friso=cobre * .8)
    t.capa(verde, y0=1.43, y1=.50, larga=.34, mat="Pano", longe=.078, fundo=.030)
    pano = t.ult
    G = pano[0]
    camadas(t, pano, [(.985, 11), (.90, 10)], .130, .062, [verde * .82, musgo * 1.2, verde], forma="pena", ponta=cobre, nervo=creme * .75, a0=.04, a1=.96, sai=.05, dobra=.004, varia=.10, linhas=8)
    t.vies(cobre, .0075, barra=False)
    for y in (.90, .80, .70):
        w = .06 + (.90 - y) * .35
        for tr in espelho(curva([(0, y - .050), (w * .6, y - .012), (w, y + .034)], 14)):
            risca(t, pano, [tr], cobre * .95, .0050, "Pano", .006, -1)
    t.manto(verde, 1.472, 1.372, folga=.034, pregas=10, fundo=.010, ponta=.012, abre=.030, pele=.056)
    vies_frente(t, t.ult, cobre)
    cachecol(t, musgo * 1.5, ponta=.0, larg=.036)
    # ombro esquerdo: manto de penas; direito: couro batido com cobre
    penas_ombro(t, b, "l", [verde, musgo * 1.25, verde * 1.15], cobre, ((-.10, 9, 1.25), (.28, 9, 1.12), (.66, 8, 1.0), (1.02, 7, .85)), nervo=creme * .7, raio=.142, c0=(.016, .006, -.008))
    W = wombro(b, "l")
    o = np.array([.236, 1.500, -.004])
    nn = un([.55, .82, .10])
    t.bola(o - nn * .008, (.062, .026, .070), W, couro * .8, "Couro", 18, 9)
    gema(t, o + nn * .014, nn, (.024, .024), W, cobre, ambar, aro=.0070)
    for i, (z, L, ab) in enumerate(((.034, .150, .62), (.000, .205, .56), (-.036, .175, .66), (-.066, .130, .80))):
        folha(t, o + [.010, -.004, z], [ab, 1, -.35 - .25 * i], [1, -.4, .2], L, .046, (creme, verde, creme * .9, verde)[i], W, mat="Pano", forma="pena", nervo=cobre, r=.0034, dobra=-.035, quilha=.20, linhas=10, cols=7, ponta=cobre if i % 2 else esc)
    ombro_nobre(t, couro * 1.05, cobre, couro * .68, rr=.168, largo=1.28, laminas=3, sobe=.014, fora=.016, lados="r", aba=.20, mat="Couro", dentes=.07)
    aljava(t, couro, cobre)

    # --- quadril: abas de couro em pena, cauda longa atrás
    p.calca(col("#3c3a2c"), ate=.10)
    p.saia(musgo * 1.2, 1.02, .42, 1.02, TAU - 1.02, folga=.036, roda=.120, pregas=9, fundo=.022, ponta=.10, esp=.008)
    pano = p.ult
    camadas(p, pano, [(.96, 13), (.76, 12)], .150, .066, [verde * .85, musgo * 1.25, verde], forma="pena", ponta=cobre, nervo=creme * .7, a0=.03, a1=.97, sai=.06, dobra=.004, varia=.12, linhas=8)
    for a0, a1 in ((-1.12, -.24), (.24, 1.12)):
        p.saia(couro, 1.02, .56, a0, a1, folga=.052, roda=.120, pregas=4, fundo=.006, ponta=.085, mat="Couro", cols=19, linhas=16, esp=.010)
        pano = p.ult
        p.vies(cobre, .0080)
        margem(p, pano, 2, cobre * .75, .0034)
        P, n, _ = ponto(pano, .66, .5)
        a = len(p.pecas)
        for an in (-.50, 0, .50):
            folha(p, P + n * .008 + [0, .010, 0], [math.sin(an) * n[2], -math.cos(an), -math.sin(an) * n[0]], n, .064 - .014 * abs(an), .022, cobre, b.osso(1, hips=1), forma="pena", quilha=.35, linhas=7, cols=5)
        gema(p, P + n * .010 + [0, .012, 0], n, (.010, .010), b.osso(1, hips=1), cobre, ambar, aro=.0036)
        gruda(p.pecas[a:], pano)
    p.cinto(couro * .72, None, folga=.066, alt=.038)
    for s in (-1, 1):
        p.cinto(cobre, None, folga=.068, y=1.012 + s * .038, alt=.006, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .080)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((1.10, .080), (1.45, .070), (1.82, .054))):
            folha(p, c + [sg * .010, 0, -.004 * i], [sg * math.sin(an), math.cos(an), -.30], [0, 0, 1], L, .024, cobre, w, forma="pena", quilha=.35, linhas=7, cols=5)
    gema(p, c + [0, 0, .004], [0, 0, 1], (.021, .025), w, cobre, ambar, aro=.0062)
    p.bolsa(1.30, couro * .9, folga=.074)
    p.bolsa(-1.35, couro, folga=.074, tam=(.042, .048, .030))
    for q in (.42, .56):                               # correia da coxa
        p.bracadeira(q - .024, q + .024, esc * 1.3, "Couro", parte="upperleg", folga=.026, abre0=0, nervura=0, linhas=4)
    joelheira(p, couro * .9, cobre, .090, .010, 0, folga=.014)

    # --- braçadeiras com asa e botas altas
    manopla(g, couro * 1.05, cobre, esc * 1.4, .22, 0, False)
    dorso_da_mao(g, couro, cobre)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        c = fm(np.array([.46]), np.array([sg * math.pi / 2]), np.array([.062]))[0]
        for i, (dz, L, fo) in enumerate(((.022, .120, .30), (.0, .165, .36), (-.024, .140, .42))):
            folha(g, c + [0, 0, dz], -ax + np.array([sg * fo, 0, -.25 - .2 * i]), [sg, 0, .2], L, .036, (verde, creme, verde)[i], W, mat="Pano", forma="pena", nervo=cobre, r=.0030, quilha=.24, linhas=9, cols=7, ponta=cobre)
        gema(g, c + [sg * .004, 0, 0], [sg, .1, .1], (.015, .019), W, cobre, ambar, aro=.0050)
    f.bota(couro * .85, alto=.08, dobra=musgo * 1.3, tiras=esc * 1.3, rugas=.6)
    anel_canela(f, .24, .034, cobre, .0062)
    escarpe(f, couro * 1.1, cobre)
    caneleira(f, couro * 1.1, cobre, .22, .88, .14, .032)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for tt, L in ((.30, .110), (.45, .095), (.58, .080)):       # penas em V na canela
            for k in (-1, 0, 1):
                P = fm(np.array([tt + .04 * abs(k)]), np.array([k * .55]), np.array([.054 - .010 * abs(k)]))[0]
                folha(f, P, [k * .30, -1, .12], [k * .45, .1, 1], L, .034, (cobre, creme * .92)[abs(k)] if tt > .4 else (creme * .92, cobre)[abs(k)], W, mat="Metal" if k == 0 else "Pano", forma="pena", quilha=.30, linhas=7, cols=5)
        c = fm(np.array([.24]), np.array([0.0]), np.array([.060]))[0]
        gema(f, c, [0, .1, 1], (.014, .018), W, cobre, ambar, aro=.0048)
        P = fm(np.array([.84]), np.array([sg * 1.55]), np.array([.034]))[0]       # asinha no tornozelo
        for i, (el, L) in enumerate(((1.0, .120), (.62, .110), (.24, .090))):
            folha(f, P, [sg * .30, math.sin(el), -math.cos(el)], [sg, 0, .2], L, .034, (creme, verde, creme)[i], W, mat="Pano", forma="pena", nervo=cobre, r=.0028, quilha=.24, linhas=8, cols=5, ponta=cobre)
        gema(f, P + [sg * .008, 0, 0], [sg, 0, .1], (.011, .011), W, cobre, ambar, aro=.0044)

    # --- capuz com bico de falcão
    h = Moldes(b)
    capuz(h, verde, "Pano")
    for q in h.pecas:                                  # mais justo que o molde
        k = sm((q.V[:, 1] - 1.50) / .10)[:, None]
        q.V = q.V * (1 - k) + (np.array([0, 1.665, -.040]) + (q.V - [0, 1.665, -.040]) * [.86, .87, .90]) * k
    h.pecas[-1].C[:] = cobre
    h.casca((HEAD,), .012, (lambda P, V: V[:, 1] - 1.775 + .55 * np.clip(.055 - V[:, 2], 0, .28),), alisa=10, cor=musgo * .6, mat="Pano")
    w = b.osso(1, head=1)
    G = h.pecas[0].V[:26 * 37].reshape(26, 37, 3)      # beirada do capuz: G[0] é a borda do rosto
    N = normals_grade(G)
    mid = 18
    # testeira: chapa de cobre que desce em bico entre os olhos
    jj = np.arange(mid - 9, mid + 10)
    u = np.linspace(-1, 1, 19)
    A = G[0][jj] + [0, .004, .012]
    B = G[5][jj] + N[5][jj] * .012
    s = np.linspace(0, 1, 7)[:, None, None]
    P = A * (1 - s) + B * s
    P[..., 1] += (.016 * np.sin(s[..., 0] * math.pi))
    bico = np.exp(-(u / .16) ** 2)
    for i, (y, z) in enumerate(((-.080, .034), (-.046, .040), (-.018, .034), (0, .018))):
        P[i] += np.stack([0 * u, y * bico, z * bico], 1)
    lamina(h, P, w, couro * 1.1, cobre, mat="Couro", centro=(0, 1.70, -.05), r=.0075)
    c = P[2, 9] + [0, .010, .016]
    n = un([0, .55, 1])
    for sg in (-1, 1):                                 # asas do falcão: nascem na têmpora e varrem para trás
        for i, (jj_, el, L, lar) in enumerate(((5, .50, .200, .044), (7, .30, .215, .046), (9, .10, .190, .044), (11, -.10, .150, .038))):
            Q, nq = G[4, mid + sg * jj_], N[4, mid + sg * jj_]
            folha(h, Q + nq * (.016 - .002 * i), [nq[0] * .30, math.sin(el), -math.cos(el)], nq, L, lar, (cobre, verde * 1.15, creme, verde)[i], w, mat="Metal" if i == 0 else "Pano",
                  forma="pena", nervo=creme * .8 if i == 0 else cobre, r=.0032, quilha=.26, dobra=.012, linhas=9, cols=7, ponta=None if i == 0 else cobre)
        Q, nq = G[4, mid + sg * 8], N[4, mid + sg * 8]
        gema(h, Q + nq * .022, nq, (.014, .014), w, cobre, ambar, aro=.0052)
    folha(h, c + [0, -.004, 0], [0, .55, -1], n, .110, .036, cobre, w, forma="pena", quilha=.40, linhas=8, cols=5)
    gema(h, c, n, (.017, .021), w, cobre, ambar, aro=.0056)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ DRUIDA: Coração da Mata
def raizes(b):
    casca, clara, musgo = col("#5b3f2a"), col("#8a6440"), col("#3d5a2a")
    folh, ouro, seiva, linho = col("#5f9a35"), col("#d9a83a"), col("#8dff5a"), col("#d8cba0")
    outono = col("#d98a2e")
    verdes = [folh, folh * .78, musgo * 1.25, folh * 1.12]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- casca no peito com veios de seiva
    t.camisa(linho * .72, folga=.014, manga=1.93, bufa=.016, gola=1.462, dobras=1.1)
    t.couraca(casca, folga=.032, quilha=.010, peito=.020, mat="Couro", abdomen=True)
    placa = t.ult
    c, n, _ = ponto(placa, 1.275, 0.0)
    veios = [[(.020, 1.290), (.062, 1.330), (.105, 1.335), (.140, 1.372)], [(.022, 1.272), (.075, 1.270), (.120, 1.245), (.152, 1.255)], [(.016, 1.255), (.045, 1.205), (.050, 1.150), (.085, 1.100), (.080, 1.045)],
             [(.075, 1.270), (.095, 1.215), (.130, 1.185)], [(.062, 1.330), (.066, 1.368), (.050, 1.395)]]
    for k, tr in enumerate(veios):
        for q in espelho(curva(tr, 22)):
            risca(t, placa, [q], clara, .0088, "Couro", .002)
            if k < 3:
                risca(t, placa, [np.asarray(q)[:15]], seiva * .85, .0032, "Brilho", .0105)
    # manto de folhas em camadas e capa de musgo
    t.capa(musgo * 1.1, y0=1.42, y1=.36, larga=.36, mat="Pano", longe=.080, fundo=.032)
    pano = t.ult
    t.vies(clara * .8, .0080, barra=False)
    camadas(t, pano, [(.985, 10), (.92, 10), (.85, 9)], .125, .074, verdes, ponta=outono, nervo=ouro * .8, r=.0026, a0=.04, a1=.96, sai=.06, dobra=.006, seed=3)
    for tr in ([(0, .62), (0, .80), (0, .98)], *[x for e in ([(0, .70), (.055, .78), (.075, .87)], [(0, .78), (.045, .85), (.050, .95)], [(0, .86), (.026, .93), (.022, 1.01)], [(0, .63), (.045, .60), (.095, .61)], [(0, .63), (.022, .58), (.040, .545)]) for x in espelho(e)]):
        risca(t, pano, [curva(tr, 16)], ouro, .0056, "Pano", .006, -1)
    risca(t, pano, [arco(0, .82, .165, .25, TAU - .25, 40, ry=.215)], ouro * .85, .0046, "Pano", .006, -1)
    t.manto(musgo, 1.470, 1.262, folga=.034, pregas=10, fundo=.012, ponta=.030, abre=.050, pele=.078)
    pano = t.ult
    camadas(t, pano, [(.93, 28), (.68, 26), (.44, 24), (.20, 18)], .098, .062, verdes, ponta=ouro, nervo=ouro * .75, r=.0022, sai=.10, dobra=-.006, volta=True, seed=4)
    G = pano[0]                                        # o coração fica por cima das folhas
    c = np.array([0, 1.385, G[(np.abs(G[..., 0]) < .05) & (np.abs(G[..., 1] - 1.385) < .03) & (G[..., 2] > 0)][:, 2].max() + .018])
    n = un([0, .30, 1])
    for i in range(9):                                 # folhas em volta do coração
        a = TAU * i / 9
        d = np.array([math.sin(a), math.cos(a), -.18])
        folha(t, c + d * .020 + n * .006, d, n, .058, .032, verdes[i % 4], peito, mat="Pano", forma="folha", nervo=ouro, r=.0024, quilha=.35, linhas=7, cols=5, ponta=ouro)
    gema(t, c + n * .014, n, (.025, .030), peito, ouro * .9, seiva, aro=.0070)
    q = np.linspace(0, TAU, 49)                        # gola: galho trançado
    for k in (0, 1):
        P = t.no_ombro(1.462 + .008 * np.sin(q * 7 + k * math.pi), q, .040 + .008 * np.cos(q * 7 + k * math.pi))
        P[:, 1] += .014
        t.tubo(P, .0125, lambda V: b.osso(len(V), chest=.6, neck=.4), (casca, clara)[k], "Couro", seg=8, tampa=False)
    # ombros: nó de madeira, galhos com folhas, seiva acesa
    ombro_nobre(t, casca * 1.15, clara, None, rr=.172, largo=1.28, laminas=3, sobe=.014, fora=.014, aba=.18, mat="Couro", dentes=.075)
    for s, sg in (("l", 1), ("r", -1)):
        W = b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18})
        c0 = b.at["upperarm.l"] * [sg, 1, 1] + np.array([sg * .024, .002, -.008])
        o = c0 + np.array([sg * .115, .148, .010])
        nn = un(o - c0)
        A = wombro(b, s, True)
        for pts, r0 in (([(0, 0, 0), (.030, .080, -.010), (.026, .165, -.034), (.060, .250, -.050)], .0185), ([(.026, .120, -.022), (.075, .165, .004), (.095, .225, .010)], .0115),
                        ([(0, 0, -.05), (.046, .060, -.085), (.066, .140, -.120)], .0150), ([(0, 0, .045), (.040, .050, .066), (.046, .115, .074)], .0140), ([(.030, .080, -.012), (.006, .130, .012), (.012, .175, .030)], .0095)):
            P = np.array(pts) * [sg, 1, 1] + o + [sg * -.018, -.012, 0]
            galho(t, P, r0, .0030, A, casca * 1.1, ponta=ouro)
            k = P[-1] * .55 + P[-2] * .45
            for e in (-1, 1):
                folha(t, k, [sg * (.6 + .3 * e), .35 + .3 * e, .5 * e], [sg * .4, .5, .6], .062, .034, verdes[(e + 1) + len(pts) % 2], A, mat="Pano", nervo=ouro, r=.0022, quilha=.3, ponta=ouro, linhas=7, cols=5)
        u = un(np.cross([0, 0, 1.0], nn))
        v = np.cross(nn, u)
        for i in range(8):
            d = u * math.sin(TAU * i / 8) + v * math.cos(TAU * i / 8)
            folha(t, o + d * .020 - nn * .004, d - nn * .42, nn, .080, .042, verdes[i % 4], W, mat="Pano", nervo=ouro, r=.0024, quilha=.3, ponta=outono, linhas=7, cols=5)
        gema(t, o + nn * .012, nn, (.024, .024), W, clara, seiva, aro=.0080)

    # --- saia de folhas sobre linho, painel com a árvore
    p.calca(col("#4a3d2a"), ate=.10)
    p.saia(musgo * .9, 1.03, .36, .34, TAU - .34, folga=.030, roda=.135, pregas=11, fundo=.022, abre=.22, esp=.008)
    pano = p.ult
    camadas(p, pano, [(.97, 24), (.80, 22), (.62, 20), (.44, 18), (.26, 16)], .135, .078, verdes, ponta=outono, nervo=ouro * .75, r=.0026, a0=.015, a1=.985, sai=.05, dobra=.006, seed=6)
    p.saia(linho, 1.03, .30, -.27, .27, folga=.052, roda=.142, pregas=5, fundo=.009, ponta=.085, cols=25, linhas=24)
    pano = p.ult
    p.vies(clara, .0090)
    margem(p, pano, 2, musgo * 1.2, .0036)
    risca(p, pano, [[(0, .44), (0, .60), (0, .76)]], casca, .0070, "Pano", .005)
    for e in ([(0, .56), (.034, .61), (.046, .67)], [(0, .63), (.030, .68), (.034, .735)], [(0, .70), (.018, .745), (.016, .785)], [(0, .45), (.026, .425), (.052, .43)], [(0, .45), (.014, .41), (.022, .385)]):
        risca(p, pano, [curva(x, 12) for x in espelho(e)], casca, .0044, "Pano", .005)
    a = len(p.pecas)
    for i, (x, y) in enumerate(((.050, .675), (-.050, .675), (.038, .742), (-.038, .742), (.018, .790), (-.018, .790), (0, .800), (.052, .640), (-.052, .640))):
        jj = .5 + x / .19
        P, n, _ = ponto(pano, y, np.clip(jj, .06, .94))
        b0 = len(p.pecas)
        folha(p, P + n * .007, [x * 9, 1, 0], n, .036, .022, verdes[i % 4], b.osso(1, hips=1), mat="Pano", quilha=.25, linhas=6, cols=5, ponta=ouro)
        gruda(p.pecas[b0:], pano)
    q = np.linspace(0, TAU, 65)                        # cinto: raízes trançadas
    p.cinto(casca * .8, None, folga=.064, alt=.036)
    for k in range(3):
        P = p.no_tronco(1.012 + .020 * np.sin(q * 9 + k * TAU / 3), q, .072 + .008 * np.cos(q * 9 + k * TAU / 3))
        p.tubo(P, .0110, b.osso(1, hips=1), (casca, clara, casca * 1.3)[k], "Couro", seg=7, tampa=False)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .088)
    for i in range(7):
        a_ = -1.9 + 3.8 * i / 6
        folha(p, c, [math.sin(a_), -math.cos(a_) * .9, -.18], [0, 0, 1], .078, .038, verdes[i % 4], w, mat="Pano", nervo=ouro, r=.0024, quilha=.3, ponta=outono, linhas=7, cols=5)
    gema(p, c + [0, 0, .008], [0, 0, 1], (.024, .028), w, clara, seiva, aro=.0075)
    p.bolsa(1.25, clara * .8, folga=.080)
    joelheira(p, casca * 1.1, clara, .088, .012, 0, folga=.016)
    for s, sg in (("l", 1), ("r", -1)):                # folhas na joelheira
        ck = b.at["lowerleg." + s] + [0, .030, .150]
        W = b.osso(1, **{"lowerleg_" + s: .5, "upperleg_" + s: .5})
        for k in (-.8, 0, .8):
            folha(p, ck, [math.sin(k), math.cos(k), .05 - .3 * abs(k)], [0, .1, 1], .070, .036, verdes[int(k + 1)], W, mat="Pano", nervo=ouro, r=.0024, quilha=.3, ponta=ouro, linhas=7, cols=5)

    # --- braçadeiras e botas de raiz
    def raiz(m, parte, prox, regs, t0, t1, voltas, fol, r, W_):
        for s, sg in (("l", 1), ("r", -1)):
            fm = m.membro(parte + "." + s, prox + "." + s, regs, 0, 1, 0)
            k = np.linspace(0, 1, 40)
            for j in range(3):
                P = fm(t0 + (t1 - t0) * k, sg * (k * voltas * TAU + j * TAU / 3), np.full(40, fol))
                m.tubo(P, r * (1 - .35 * k), b.osso(1, **{W_ + "_" + s: 1}), (casca * 1.2, clara, casca)[j], "Couro", seg=7)
    g.bracadeira(.16, .95, casca * .9, "Couro", folga=.026, abre0=.012, nervura=0)
    raiz(g, "lowerarm", "hand", (FORE, HAND), .14, .95, 1.1, .034, .0105, "lowerarm")
    dorso_da_mao(g, casca * 1.1, clara)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        c = fm(np.array([.50]), np.array([sg * math.pi / 2]), np.array([.046]))[0]
        for i, (an, L) in enumerate(((0, .150), (.55, .120), (-.55, .120), (1.0, .085), (-1.0, .085))):
            folha(g, c, -ax * math.cos(an) + np.array([sg * .22, 0, math.sin(an)]), [sg, 0, 0], L, .048, verdes[i % 4], W, mat="Pano", nervo=ouro, r=.0026, quilha=.28, ponta=outono, linhas=8, cols=5)
        gema(g, c + [sg * .010, 0, 0], [sg, .1, .05], (.016, .020), W, clara, seiva, aro=.0058)
    f.bota(casca * .9, alto=.12, tiras=None, rugas=.4, bico=clara * .8)
    escarpe(f, casca * 1.15, clara)
    raiz(f, "lowerleg", "foot", (CALF, FOOT), .14, .92, .8, .030, .0135, "lowerleg")
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for fi, (tt, n_, L) in enumerate(((.20, 11, .110), (.12, 10, .100))):        # canhão de folhas
            for k in range(n_):
                a = TAU * (k + .5 * fi) / n_
                P, Q = fm(np.array([tt]), np.array([a]), np.array([.036 + .006 * fi]))[0], fm(np.array([tt]), np.array([a]), np.array([0.0]))[0]
                o = un(P - Q)
                folha(f, P, [o[0] * .32, -1, o[2] * .32 - .1], o, L, .058, verdes[(k + fi) % 4], W, mat="Pano", nervo=ouro * .8, r=.0024, quilha=.26, ponta=outono, linhas=7, cols=5)
        c = fm(np.array([.20]), np.array([0.0]), np.array([.062]))[0]
        gema(f, c, [0, .1, 1], (.015, .019), W, clara, seiva, aro=.0055)

    # --- galhada: aro de raiz, chifres e folhas
    h = Moldes(b)
    w = b.osso(1, head=1)
    na = aro_cabeca(h, casca, "Couro", 1.744, 1.772)
    q = np.linspace(0, TAU, 73)
    for k in range(3):
        h.tubo(na(q, 1.758 + .012 * np.sin(q * 11 + k * TAU / 3), .010 + .006 * np.cos(q * 11 + k * TAU / 3)), .0075, w, (casca * 1.2, clara, casca)[k], "Couro", seg=7, tampa=False)
    for sg in (-1, 1):
        o = na(.92 * sg, 1.765, .012)
        for pts, r0, ponta in (([(0, 0, 0), (.040, .060, -.030), (.100, .120, -.060), (.120, .200, -.050), (.100, .275, -.030)], .0190, ouro), ([(.055, .078, -.040), (.070, .130, .010), (.062, .175, .040)], .0125, ouro),
                               ([(.100, .125, -.060), (.155, .160, -.075), (.180, .215, -.075)], .0120, ouro), ([(.120, .200, -.050), (.150, .245, -.030), (.155, .285, -.015)], .0090, ouro)):
            galho(h, np.array(pts) * [sg, 1, 1] + o, r0, .0028, w, casca * 1.25, ponta=ponta)
        h.bola(o, (.024, .022, .024), w, casca, "Couro", 12, 8)
        for i, (aa, el, L) in enumerate(((.42, .55, .074), (.62, .80, .070), (.80, .30, .070), (1.15, .45, .084), (1.42, .15, .086), (1.72, .35, .080), (2.05, .10, .076), (2.4, .25, .070))):
            P = na(aa * sg, 1.766, .014)
            folha(h, P, [sg * math.sin(aa + .6) * .9, math.sin(el), math.cos(aa + .6) * .9], [sg * math.sin(aa), .5, math.cos(aa)], L, .036, verdes[i % 4], w, mat="Pano", nervo=ouro, r=.0022, quilha=.3, ponta=(ouro, outono)[i % 2], linhas=7, cols=5)
    n = un([0, .12, 1])
    c = na(0, 1.768, .020)
    for an, L in ((0, .076), (.62, .064), (-.62, .064), (1.25, .056), (-1.25, .056)):
        folha(h, c, [math.sin(an), math.cos(an), -.10], n, L, .032, verdes[int(abs(an) * 2) % 4], w, mat="Pano", nervo=ouro, r=.0024, quilha=.32, ponta=ouro, linhas=7, cols=5)
    gema(h, c + [0, 0, .008], n, (.017, .022), w, clara, seiva, aro=.0060)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ kit do segundo set: leque, cogumelo
def leque(m, o, u, v, a0, a1, comp, n, W, cor, ponta, haste, mat="Pano", r=.0060, curva_=.02, fundo=.18):
    """barbatana: hastes que abrem em leque e a membrana entre elas, com a borda em arcos.
    a = 0 cresce em v, a = 90 graus cresce em u; comp(k 0..1) = comprimento de cada haste"""
    o, u, v = np.asarray(o, float), un(u), np.asarray(v, float)
    v = un(v - u * u.dot(v))
    nr = np.cross(u, v)
    cols = (n - 1) * 5 + 1
    k = np.linspace(0, 1, cols)
    a = a0 + (a1 - a0) * k
    f = np.abs(((k * (n - 1) + .5) % 1) - .5) * 2      # 0 na haste, 1 no meio do vão
    L = np.array([comp(x) for x in k]) * (1 - fundo * np.sin(f * math.pi / 2))
    q = np.linspace(.04, 1, 9)[:, None]
    d = np.sin(a)[:, None] * u + np.cos(a)[:, None] * v
    P = o + d[None] * (L[None] * q)[..., None] + nr * (curva_ * q ** 2 - .006 * f[None] * q)[..., None]
    C = np.asarray(cor) * (1 - q[..., None] ** 1.5) + np.asarray(ponta) * q[..., None] ** 1.5
    C = np.broadcast_to(C, P.shape) * (1 - .22 * f)[None, :, None]
    ult = getattr(m, "ult", None)
    Wg = np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], (9, cols, len(m.b.bones)))
    ps = [m.grade(P, Wg, C, mat, False, esp=.005, vinco=70)]
    for i in range(n):
        j = i * 5
        H = np.vstack([P[:, j], P[-1, j] + d[j] * .10 * L[j]])
        ps.append(m.tubo(H, np.linspace(r, r * .25, len(H)), W, haste, "Metal", seg=6))
    m.ult = ult
    return ps


leque = com_eixo(leque, lambda o, u, v, a0, a1, comp, *a, **k: (o, np.asarray(o, float) + (un(u) * math.sin((a0 + a1) / 2) + un(v) * math.cos((a0 + a1) / 2)) * comp(.5)))


def cogumelo(m, p, d, R, h, W, cor, pinta, lamela, pe, aberto=.55, pintas=7, seed=0, inclina=None):
    """pé, chapéu com pintas e as lâminas acesas por baixo"""
    p, d = np.asarray(p, float), un(d)
    x = un(np.cross(d, [0.3, 0, 1.0]))
    B = np.stack([x, d, np.cross(x, d)], 1)
    ult = getattr(m, "ult", None)
    c = p + d * h
    ps = [m.tubo(np.array([p - d * .01, p + d * h * .5, c + d * R * .10]), [R * .24, R * .17, R * .22], W, pe, "Couro", seg=8)]
    n = 18
    a = np.arange(n) * TAU / n
    q = np.linspace(0, 1, 8)[:, None]
    rr = R * np.sin(q * math.pi / 2) ** .85 * (1 + .03 * np.cos(a * 5 + seed))
    hh = R * aberto * np.cos(q * math.pi / 2) ** .9 - .10 * R * q ** 6
    G = c + (np.stack([np.sin(a) * rr, hh * np.ones_like(a), np.cos(a) * rr], -1)) @ B.T
    Wg = np.broadcast_to(np.asarray(W).reshape(-1, len(m.b.bones))[0], (8, n, len(m.b.bones)))
    C = np.asarray(cor) * (1.12 - .42 * q ** 2)[..., None] * np.ones((1, n, 1))
    g = m.grade(G, Wg, C, "Pano", True, esp=.004, vinco=80)
    m._confere(g, c - d * R * .1)
    ps.append(g)
    q2 = np.linspace(1, .18, 5)[:, None]               # lamelas
    aa = np.arange(36) * TAU / 36
    r2 = R * .97 * q2
    h2 = -.09 * R + .16 * R * (1 - q2) + .012 * R * np.cos(aa * 18)
    G2 = c + np.stack([np.sin(aa) * r2, h2 * np.ones_like(aa), np.cos(aa) * r2], -1) @ B.T
    C2 = np.asarray(lamela) * (.55 + .45 * (np.cos(aa * 18) > 0))[None, :, None] * np.ones((5, 1, 1))
    g = m.grade(G2, np.broadcast_to(Wg[:1, :1], (5, 36, len(m.b.bones))), C2, "Brilho", True, esp=.003, vinco=80)
    m._confere(g, c + d * R)
    ps.append(g)
    ps.append(m.tubo(np.vstack([G[-1], G[-1, :1]]), R * .055, W, np.asarray(cor) * .62, "Pano", seg=6, tampa=False))
    rng = np.random.default_rng(seed)
    for i in range(pintas):
        an, k = TAU * (i + .4 * rng.random()) / pintas * 1.62, .18 + .66 * ((i * .37) % 1)
        rk, hk = R * math.sin(k * math.pi / 2) ** .85, R * aberto * math.cos(k * math.pi / 2) ** .9
        s = R * (.10 + .07 * rng.random())
        loc = np.array([math.sin(an) * rk, hk, math.cos(an) * rk])
        nn = un(B @ np.array([loc[0], R * .5, loc[2]]))
        t1 = un(np.cross(nn, [.2, .1, 1]))
        ps.append(m.bola(c + B @ loc, (s, s, s * .38), W, pinta, "Pano", 10, 4, np.stack([t1, np.cross(nn, t1), nn], 1)))
    m.ult = ult
    return ps


# ------------------------------------------------------------------ ARCANISTA II: Fênix (casaco de batalha)
def fenix(b):
    marfim, carmim, vinho = col("#efe4cf"), col("#b3262b"), col("#551722")
    ouro, fogo, brasa, sol_ = col("#e3a53a"), col("#ff7a24"), col("#ffb83a"), col("#ffd76a")
    chamas = [carmim * 1.05, col("#d2441f"), carmim * .85]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- colete marfim abotoado sob o casaco carmim
    t.camisa(marfim, folga=.014, manga=1.95, bufa=.0, fica=so_punho)
    t.camisa(marfim, folga=.018, colete=True, gola=1.462, dobras=.5)
    meia = lambda y: .058 + .030 * np.clip((1.40 - y) / .30, 0, 1) - .030 * np.clip((1.12 - y) / .12, 0, 1)
    t.camisa(carmim, folga=.032, manga=1.42, bufa=.010, gola=1.450, dobras=.8)
    corta_frente(t, t.pecas[-1], meia)
    beirada(t, meia, 1.425, 1.0, ouro, .040, r=.0088)
    beirada(t, lambda y: meia(y) + .024, 1.40, 1.0, ouro * .85, .036, r=.0036)
    for y in np.linspace(1.10, 1.24, 4):
        for sg in (-1, 1):                             # alamares
            A, B = t.no_tronco(y + .014, .30 * sg, .040), t.no_tronco(y, 0, .040)
            t.tubo(curva([A, (A + B) / 2 + [0, .004, .006], B], 9), .0044, lambda V: b.pesos(V, (TORSO,), 12), ouro, "Metal", seg=6)
        c = t.no_tronco(y, 0, .040)
        gema(t, c, [0, 0, 1], (.009, .009), b.pesos(c[None], (TORSO,), 12), ouro, fogo, aro=.0036)
    # fênix no peito: asas, cauda e a pedra
    colarinho(t, marfim, ouro)
    c = t.no_tronco(1.330, 0.0, .050) + [0, 0, .008]
    n = un([0, .10, 1])
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.72, .118), (.98, .128), (1.24, .116), (1.50, .096), (1.80, .070))):
            folha(t, c + [sg * .010, -.004 * i, -.002 * i], [sg * math.sin(an), math.cos(an), -.42], n, L, .027, ouro * (1.05 - .06 * i), peito, forma="pena", quilha=.35, linhas=8, cols=5, ponta=fogo)
    for x, L in ((0, .092), (-.45, .072), (.45, .072)):
        folha(t, c, [math.sin(x), -math.cos(x), .02], n, L, .024, ouro, peito, forma="lamina", quilha=.4, linhas=7, cols=5, ponta=fogo)
    folha(t, c + [0, .004, .004], [0, 1, -.05], n, .066, .026, ouro * 1.08, peito, forma="cristal", quilha=.5, linhas=7, cols=5)
    gema(t, c + [0, 0, .008], n, (.018, .023), peito, ouro, fogo, aro=.0055)
    # canhão da manga: marfim virado, com chamas
    t.manga_solta(carmim, "Pano", .0, .60, .026, .076, cai=.030, pregas=6)
    pano = t.ult
    t.vies(ouro, .0085)
    # penas de fogo atrás da gola
    for fila, (n_, L, y, fol, inc) in enumerate(((9, .195, 1.440, .066, .36), (8, .125, 1.436, .080, .50))):
        for i in range(n_):
            a = math.pi + (i - (n_ - 1) / 2) * (.285 if fila == 0 else .30)
            P = t.no_ombro(y, a, fol)
            k = 1 - .10 * abs(i - (n_ - 1) / 2)
            folha(t, P, [math.sin(a) * inc, 1, math.cos(a) * inc], [-math.sin(a), .35, -math.cos(a)], L * k, .056, chamas[(i + fila) % 3], peito, mat="Pano", nervo=ouro, r=.0032, dobra=-.018, quilha=.22, linhas=9, cols=7, ponta=brasa)
    P = np.array([t.no_ombro(1.440, a, .078) for a in np.linspace(math.pi - 1.35, math.pi + 1.35, 25)])
    t.tubo(P, .0135, peito, ouro, "Metal", seg=8)
    gola_alta(t, vinho * 1.2, ouro, a0=.95, alto=1.535)
    q = t.no_tronco(1.352, math.pi, .050)              # costas: outra pedra com penas, sob a gola
    for an, L in ((0, .110), (.42, .098), (-.42, .098), (.85, .080), (-.85, .080)):
        folha(t, q, [math.sin(an), -math.cos(an), -.04], [0, .08, -1], L, .030, ouro, peito, forma="pena", quilha=.35, linhas=8, cols=5, ponta=fogo)
    gema(t, q + [0, .004, -.010], [0, .1, -1], (.018, .021), peito, ouro, fogo, aro=.0056)
    # ombros: placa marfim e asa de chamas
    ombro_nobre(t, marfim * .96, ouro, carmim, rr=.156, largo=1.22, laminas=2, sobe=.016, fora=.014, aba=.16, dentes=.07, fim=1.75, comeco=-.05)
    for s, sg in (("l", 1), ("r", -1)):
        W = wombro(b, s, True)
        n0 = len(t.pecas)
        for fila, (n_, L, lar, x, y, ab) in enumerate(((5, .250, .062, .232, 1.470, .55), (5, .175, .056, .262, 1.470, .95), (4, .110, .046, .286, 1.462, 1.7))):
            for i in range(n_):
                u = (i - (n_ - 1) / 2) / max(n_ - 1, 1) * 2
                folha(t, [sg * x, y - .012 * abs(u), u * (.082 - .010 * fila) - .008], [sg * ab, 1, u * .55 - .12], [sg, -.4, .15 * u], L * (1 - .20 * abs(u)), lar, chamas[(i + fila) % 3], W, mat="Pano", nervo=ouro, r=.0036, dobra=-.030, quilha=.22, linhas=10, cols=7, ponta=brasa)
        solta_grupos(t, n0, "fenix" + s, 3)
        o = np.array([sg * .292, 1.474, .0])
        nn = un([sg * .70, .70, .12])
        for i in range(8):
            u_ = un(np.cross([0, 0, 1.0], nn)); v_ = np.cross(nn, u_)
            d = u_ * math.sin(TAU * i / 8) + v_ * math.cos(TAU * i / 8)
            folha(t, o + d * .018, d - nn * .30, nn, (.044, .030)[i % 2], .018, ouro, W, forma="lamina", quilha=.45, linhas=5, cols=5)
        gema(t, o + nn * .006, nn, (.022, .022), W, ouro, fogo, aro=.0064)

    # --- calça escura, abas do casaco com barra em chamas, tabardo curto marfim
    p.calca(vinho * .75, ate=.10, larga=.006, dobras=.7)
    p.saia(vinho, 1.03, .24, .78, TAU - .78, folga=.028, roda=.150, pregas=10, fundo=.024, abre=.20, esp=.007)
    p.saia(carmim, 1.03, .20, .62, TAU - .62, folga=.040, roda=.160, pregas=10, fundo=.026, abre=.24, esp=.009)
    pano = p.ult
    camadas(p, pano, [(.985, 20), (.90, 19), (.82, 18)], .125, .060, [chamas[1], fogo * .85, chamas[0]], ponta=sol_, nervo=ouro, r=.0026, a0=.02, a1=.98, sai=.07, dobra=.008, seed=8, topo=.012)
    p.vies(ouro, .0095, barra=False)
    G = pano[0]                                        # ave bordada nas costas
    for sg in (-1, 1):
        for k, (x, y) in enumerate(((.165, .800), (.175, .735), (.150, .675), (.110, .625))):
            risca(p, pano, [curva([(sg * .010, .700 - .012 * k), (sg * x * .5, .5 * (.700 + y) + .030), (sg * x, y)], 14)], ouro, .0052 - .0004 * k, "Pano", .006, -1)
        risca(p, pano, [curva([(0, .655), (sg * .020, .590), (sg * .055, .530), (sg * .050, .485)], 14)], ouro, .0046, "Pano", .006, -1)
    risca(p, pano, [curva([(0, .500), (0, .600), (0, .700), (.004, .765), (.030, .780)], 18)], ouro, .0062, "Pano", .006, -1)
    p.saia(marfim, 1.03, .52, -.25, .25, folga=.050, roda=.120, pregas=5, fundo=.007, ponta=.085, cols=23, linhas=17)
    pano = p.ult
    p.vies(ouro, .0090)
    margem(p, pano, 2, carmim, .0038)
    for k, (L, y0) in enumerate(((.070, .640), (.055, .730), (.042, .800))):       # chama bordada
        w_ = .040 - .008 * k
        risca(p, pano, [curva([(0, y0 - .5 * L), (w_, y0 - .1 * L), (.010, y0 + .5 * L), (0, y0 + L), (-.012, y0 + .45 * L), (-w_, y0 - .1 * L), (0, y0 - .5 * L)], 26)], (carmim, col("#d2441f"), ouro)[k], .0044, "Pano", .005)
    p.cinto(vinho * .9, None, folga=.066, alt=.040)
    for s in (-1, 1):
        p.cinto(ouro, None, folga=.069, y=1.012 + s * .040, alt=.0070, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .080)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.95, .078), (1.30, .076), (1.68, .060))):
            folha(p, c + [sg * .008, 0, -.003 * i], [sg * math.sin(an), math.cos(an), -.30], [0, 0, 1], L, .026, ouro, w, forma="pena", quilha=.35, linhas=7, cols=5, ponta=fogo)
    gema(p, c + [0, 0, .005], [0, 0, 1], (.022, .027), w, ouro, fogo, aro=.0062)
    for a in (-1.35, 1.35):                            # livro e frascos presos ao cinto
        gema(p, p.no_tronco(1.012, a, .072), [math.sin(a), 0, math.cos(a)], (.012, .015), w, ouro, fogo, aro=.0044)
    joelheira(p, marfim * .95, ouro, .086, .014, 0, folga=.012)

    # --- luvas longas e botas altas
    g.bracadeira(.50, .98, marfim * .95, "Couro", folga=.020, abre0=.018, nervura=.006, friso=ouro)
    dorso_da_mao(g, carmim, ouro)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        c = fm(np.array([.74]), np.array([sg * math.pi / 2]), np.array([.036]))[0]
        gema(g, c, [sg, .15, 0], (.014, .021), W, ouro, fogo, aro=.0050)
    f.bota(marfim * .92, alto=.06, sola="#3a1a1c", rugas=.5, bico=carmim)
    escarpe(f, carmim, ouro)
    caneleira(f, carmim, ouro, .16, .90, .15, .030)
    anel_canela(f, .08, .034, ouro, .0080)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        c = fm(np.array([.30]), np.array([0.0]), np.array([.056]))[0]
        for k, L in ((0, .110), (-.55, .085), (.55, .085)):
            folha(f, c, [math.sin(k), -math.cos(k), .10 - .25 * abs(k)], [0, .1, 1], L, .030, ouro, W, forma="folha", quilha=.32, linhas=7, cols=5, ponta=fogo)
        gema(f, c + [0, 0, .004], [0, .1, 1], (.014, .018), W, ouro, fogo, aro=.0050)
        P = fm(np.array([.80]), np.array([sg * 1.6]), np.array([.032]))[0]
        for i, (el, L) in enumerate(((1.15, .135), (.75, .120), (.35, .095))):
            folha(f, P, [sg * .34, math.sin(el), -math.cos(el)], [sg, 0, .2], L, .036, chamas[i], W, mat="Pano", nervo=ouro, r=.0028, quilha=.24, linhas=8, cols=5, ponta=brasa)

    # --- tiara: asas de fogo rente ao cabelo
    h = Moldes(b)
    w = b.osso(1, head=1)
    na = aro_cabeca(h, ouro, y0=1.744, y1=1.768, mexe=lambda G, a, q: G - np.stack([0 * a, (.020 * np.exp(-(np.angle(np.exp(1j * a)) / .22) ** 2)) * (.3 + .7 * q), 0 * a], -1))
    n = un([0, .12, 1])
    c = na(0, 1.772, .016)
    for i, (an, L) in enumerate(((0, .125), (.36, .100), (-.36, .100), (.72, .078), (-.72, .078))):
        folha(h, c, [math.sin(an), math.cos(an), -.22], n, L, .034, (carmim * 1.1, chamas[1])[i % 2], w, mat="Pano", nervo=ouro, r=.0028, quilha=.30, linhas=8, cols=5, ponta=brasa)
    folha(h, c - [0, .004, 0], [0, -1, .03], n, .046, .022, ouro, w, forma="lamina", quilha=.45, linhas=6, cols=5)
    gema(h, c + [0, 0, .008], n, (.017, .021), w, ouro, fogo, aro=.0055)
    for sg in (-1, 1):
        n0 = len(h.pecas)
        for i, (aa, el, L, lar) in enumerate(((.55, .42, .150, .040), (.80, .62, .185, .046), (1.05, .42, .215, .048), (1.25, .20, .205, .046), (1.42, .00, .160, .040))):
            P = na(aa * sg, 1.760, .013)
            folha(h, P, [sg * (.62 - .34 * i / 4), math.sin(el), -math.cos(el)], [sg * math.sin(aa), .2, math.cos(aa)], L, lar, chamas[i % 3], w, mat="Pano", nervo=ouro, r=.0032, quilha=.24, dobra=.016, linhas=10, cols=7, ponta=brasa)
        solta_grupos(h, n0, "fenix" + "rl"[sg > 0], 1)
        gema(h, na(1.02 * sg, 1.758, .024), [sg, .05, .4], (.013, .013), w, ouro, fogo, aro=.0050)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ PATRULHEIRO II: Serpe das Marés
def serpe(b):
    noite, couro, teal = col("#1f2a3c"), col("#2f3a50"), col("#1c8f8c")
    agua, prata, coral, lima = col("#6fe3cf"), col("#b7c2d0"), col("#e8553d"), col("#d8ff4a")
    esc = [teal, teal * .78, col("#2467a0")]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- couraça escamada sobre malha escura
    t.camisa(noite * .85, "Malha", folga=.014, manga=1.93, bufa=.006, gola=1.462, dobras=.6)
    t.couraca(couro, folga=.030, quilha=.010, peito=.022, mat="Couro", abdomen=False)
    placa = t.ult
    camadas(t, placa, [(.94, 28), (.84, 28), (.74, 28), (.64, 28), (.54, 30), (.44, 30)], .060, .050, esc, forma="pena", mat="Metal", ponta=agua, sai=.10, dobra=.0, varia=.05, linhas=5, cols=5, quilha=.22, volta=True, topo=.002)
    # peitilho em V, prata, com a cabeça da serpe
    for tr in espelho(curva([(.0, 1.205), (.050, 1.262), (.105, 1.300), (.150, 1.345)], 22)):
        risca(t, placa, [tr], prata, .0082, "Metal", .008)
    for tr in espelho(curva([(.0, 1.232), (.046, 1.284), (.098, 1.322), (.138, 1.366)], 22)):
        risca(t, placa, [tr], prata * .7, .0040, "Metal", .006)
    c, n, _ = ponto(placa, 1.262, 0.0)
    c = c + n * .012
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((.55, .100), (.92, .092), (1.30, .070))):
            folha(t, c, [sg * math.sin(an), math.cos(an), -.24], n, L, .024, prata * (1.05 - .1 * i), peito, forma="lamina", quilha=.42, linhas=7, cols=5)
    folha(t, c + [0, .016, .002], [0, -1, .03], n, .088, .044, prata, peito, forma="lamina", quilha=.42, linhas=8, cols=7, friso=prata * .7, r=.0030)
    for sg in (-1, 1):
        gema(t, c + n * .014 + [sg * .013, .004, 0], n, (.0070, .0050), peito, prata * .7, lima, aro=.0022)
    gema(t, c + n * .012 + [0, .040, -.006], n, (.013, .017), peito, prata, lima, aro=.0044)
    # correias da aljava com fivela e lenço coral curto
    for d in (0, .075):
        t.faixa([(1.03 + d, -1.0), (1.18 + d, -.45), (1.32 + d * .6, .22), (1.44, .95 + d), (1.40, 1.9), (1.20, 2.8), (1.03, 3.6)], .028, noite * .8, folga=.056, friso=prata * .7)
    cachecol(t, coral, ponta=.030, larg=.034)
    for sg, L in ((1, .52), (-1, .40)):                # pontas do lenço ao vento, atrás
        a0 = math.pi - .16 * sg
        P0 = t.no_ombro(1.435, a0, .060)
        q = np.linspace(0, 1, 16)
        x = P0[0] + sg * (.02 + .10 * q)
        for_ = np.stack([x, P0[1] - L * q, P0[2] - .045 - .10 * q ** 1.2 - .012 * np.sin(q * 9)], 1)
        u = np.linspace(-1, 1, 7)
        G = for_[:, None] + np.stack([u, 0 * u, .14 * np.cos(u * 3.1)], -1)[None] * (.030 + .034 * q)[:, None, None]
        G[..., 1] += (np.abs(u) * .040)[None] * (q ** 6)[:, None]
        Wc, cl = peso_capa(b, G[..., 0], G[..., 1])
        t.grade(G[:, ::-1], Wc[:, ::-1], coral * (1 - .14 * np.abs(u))[None, ::-1, None] * np.ones((16, 1, 1)), "Pano", False, esp=.006, cloth={k: v[:, ::-1] for k, v in cl.items()})
        t.vies(prata, .0048)
    # ombros: lâminas escuras, escamas e barbatanas
    S, c0 = ombro_nobre(t, couro * 1.15, prata, teal, rr=.164, largo=1.30, laminas=3, sobe=.014, fora=.016, aba=.18, dentes=.08)
    for s, sg in (("l", 1), ("r", -1)):
        W = wombro(b, s, True)
        o = S(sg, .30, 0, .170)
        n0 = len(t.pecas)
        leque(t, o + [0, -.006, .050], [0, 0, -1], [sg * .55, 1, 0], -.30, 1.15, lambda k: .165 + .095 * math.sin(math.pi * min(k * .9 + .15, 1)), 5, W, teal * .85, coral if s == "l" else agua, prata, curva_=.030 * sg)
        o2 = S(sg, .95, 0, .186)
        leque(t, o2 + [0, -.006, .036], [0, 0, -1], [sg * 1.3, 1, 0], -.25, 1.05, lambda k: .105 + .050 * math.sin(math.pi * min(k * .9 + .15, 1)), 4, W, teal * .8, agua, prata, r=.0050, curva_=.020 * sg)
        solta_grupos(t, n0, "serpe" + s, 1)
        P = S(sg, .62, .0, .188) + [0, 0, .066]
        nn = un(P - c0 * [sg, 1, 1])
        gema(t, P, nn, (.018, .018), b.osso(1, **{"upperarm_" + s: .40, "shoulder_" + s: .42, "chest": .18}), prata, lima, aro=.0060)
    t.copa("lowerarm", couro, .086, frente=(.80, 0, -.60))
    aljava(t, couro, prata)

    # --- abas escamadas, pano coral no meio e cauda bipartida
    p.calca(noite, ate=.10, larga=.004, dobras=.8)
    for a0, a1, y1, po in ((.40, 1.32, .60, .05), (-1.32, -.40, .60, .05), (1.25, 2.45, .54, .05), (-2.45, -1.25, .54, .05), (2.30, math.pi + .02, .30, .16), (math.pi - .02, TAU - 2.30, .30, .16)):
        p.saia(couro, 1.02, y1, a0, a1, folga=.048 if abs(a0) < 1.3 or a0 < 0 and a0 > -1.4 else .042, roda=.120, pregas=3, fundo=.004, ponta=po, mat="Couro", cols=17, linhas=16, esp=.009)
        pano = p.ult
        filas = [(x, 6 if y1 > .4 else 5) for x in ((.95, .81, .67, .53, .39, .25) if y1 > .4 else (.95, .84, .73, .62, .51, .40, .29, .18))]
        camadas(p, pano, filas, .088, .060, esc, forma="pena", mat="Metal", ponta=agua, sai=.06, dobra=.002, varia=.05, linhas=6, cols=5, quilha=.20, a0=.02, a1=.98, topo=.009)
        p.vies(prata, .0075)
    p.saia(coral, 1.03, .46, -.22, .22, folga=.054, roda=.110, pregas=4, fundo=.010, ponta=.090, cols=19, linhas=18)
    pano = p.ult
    p.vies(prata, .0075)
    margem(p, pano, 2, prata * .8, .0032)
    risca(p, pano, [curva([(0, .82), (.028, .775), (-.026, .725), (.024, .670), (-.020, .620), (.012, .575), (0, .545)], 40)], prata, .0058, "Metal", .006)
    p.cinto(noite * 1.2, None, folga=.068, alt=.038)
    for s in (-1, 1):
        p.cinto(prata, None, folga=.070, y=1.012 + s * .038, alt=.006, mat="Metal")
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .082)
    for sg in (-1, 1):
        for i, (an, L) in enumerate(((1.00, .070), (1.45, .074), (1.95, .058))):
            folha(p, c, [sg * math.sin(an), math.cos(an), -.28], [0, 0, 1], L, .024, prata, w, forma="lamina", quilha=.42, linhas=6, cols=5)
    gema(p, c + [0, 0, .005], [0, 0, 1], (.021, .024), w, prata, lima, aro=.0062)
    p.bolsa(1.35, noite * 1.4, folga=.078)
    for q in (.36, .52):                               # coldre de facas na coxa direita
        p.bracadeira(q - .020, q + .020, noite * .7, "Couro", parte="upperleg", folga=.026, abre0=0, nervura=0, linhas=4)
    fm = p.membro("upperleg.r", "lowerleg.r", (THIGH, CALF), 0, 1, 0)
    W = b.osso(1, upperleg_r=1)
    for k in (-.34, 0, .34):
        A, B_ = fm(np.array([.30]), np.array([-1.25 + k]), np.array([.042]))[0], fm(np.array([.66]), np.array([-1.25 + k]), np.array([.036]))[0]
        folha(p, A, B_ - A, [-1, 0, .3], np.linalg.norm(B_ - A), .026, prata, W, forma="lamina", quilha=.35, linhas=7, cols=5)
        p.tubo(np.array([A - un(B_ - A) * .050, A]), .0080, W, coral * .8, "Couro", seg=7)
        p.bola(A - un(B_ - A) * .054, .0105, W, prata, "Metal", 8, 5)
    joelheira(p, couro * 1.2, prata, .092, .020, 0, folga=.014)

    # --- braçadeira com barbatana e bota com esporão
    manopla(g, couro * 1.15, prata, noite, .22, 0, True)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        o = fm(np.array([.62]), np.array([sg * math.pi / 2]), np.array([.056]))[0]
        leque(g, o, -ax, [sg, .1, -.15], .30, 1.30, lambda k: .085 + .115 * k, 4, W, teal, coral, prata, r=.0046, curva_=0)
        c = fm(np.array([.80]), np.array([sg * math.pi / 2]), np.array([.054]))[0]
        gema(g, c, [sg, .1, .1], (.012, .016), W, prata, lima, aro=.0046)
    f.bota(noite * 1.1, alto=.08, dobra=None, tiras=couro * 1.3, rugas=.5)
    anel_canela(f, .10, .032, prata, .0070)
    escarpe(f, couro * 1.2, prata)
    caneleira(f, couro * 1.15, prata, .16, .88, .14, .032)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for j, (tt, n_) in enumerate(((.72, 3), (.58, 4), (.44, 5), (.30, 4))):
            for k in range(n_):
                u = (k - (n_ - 1) / 2) * .34
                P = fm(np.array([tt]), np.array([u]), np.array([.052 - .008 * abs(u)]))[0]
                folha(f, P, [u * .25, -1, .06], [u, .15, 1], .062, .036, esc[(j + k) % 3], W, forma="pena", quilha=.22, linhas=5, cols=5, ponta=agua)
        o = fm(np.array([.36]), np.array([sg * 2.0]), np.array([.030]))[0]
        leque(f, o, [sg * .5, 0, -1], [sg * .15, 1, 0], .25, 1.35, lambda k: .070 + .060 * math.sin(math.pi * (k * .8 + .1)), 4, W, teal, coral, prata, r=.0042, curva_=0)
        c = fm(np.array([.18]), np.array([0.0]), np.array([.060]))[0]
        gema(f, c, [0, .1, 1], (.013, .017), W, prata, lima, aro=.0046)

    # --- diadema da serpe: crista e barbatanas nas têmporas
    h = Moldes(b)
    w = b.osso(1, head=1)
    na = aro_cabeca(h, couro * 1.2, "Metal", 1.742, 1.774)
    a = np.linspace(0, TAU, 73)
    for y in (1.743, 1.774):
        h.tubo(na(a, y, .006), .0052, w, prata, "Metal", seg=6, tampa=False)
    for i in range(22):                                # escamas em volta do aro
        aa = .55 + (TAU - 1.10) * i / 21
        folha(h, na(aa, 1.772, .008), [math.sin(aa) * .1, -1, math.cos(aa) * .1], [math.sin(aa), .1, math.cos(aa)], .036, .036, esc[i % 3], w, forma="pena", quilha=.20, linhas=5, cols=5, ponta=agua)
    n = un([0, .16, 1])
    c = na(0, 1.772, .018)
    folha(h, c + [0, .046, -.022], [0, -1, .22], n, .118, .064, couro * 1.35, w, forma="lamina", friso=prata, r=.0044, quilha=.36, linhas=9, cols=7)
    for sg in (-1, 1):
        gema(h, c + [sg * .017, .010, .012], un([sg * .3, .1, 1]), (.0080, .0055), w, prata, lima, aro=.0026)
        for i, (an, L) in enumerate(((.62, .088), (1.02, .080), (1.42, .064))):
            folha(h, c + [sg * .012, .010, -.004], [sg * math.sin(an), math.cos(an), -.34], n, L, .024, prata, w, forma="lamina", quilha=.42, linhas=6, cols=5)
        o = na(1.30 * sg, 1.760, .012)
        n0 = len(h.pecas)
        leque(h, o, [sg * .42, 0, -1], [sg * .30, 1, 0], .10, 1.75, lambda k: .115 + .095 * math.sin(math.pi * (k * .75 + .12)), 6, w, teal, coral, prata, r=.0048, curva_=.012 * sg)
        solta_grupos(h, n0, "serpe" + "rl"[sg > 0], 1)
        gema(h, o + [sg * .010, 0, .004], [sg, 0, .3], (.015, .015), w, prata, lima, aro=.0054)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


# ------------------------------------------------------------------ DRUIDA II: Bosque Lunar
def lunar(b):
    madeira, clara, ameixa = col("#40303a"), col("#8b7268"), col("#6d3a86")
    azulado, creme, luz, musgo = col("#285a72"), col("#eadfca"), col("#63f5e4"), col("#56713f")
    tinta, rosa = col("#312a4a"), col("#c98be0")
    caps = [ameixa, azulado, ameixa * 1.25]
    t, p, g, f = (Moldes(b) for _ in range(4))
    peito = b.osso(1, chest=1)

    # --- túnica cor de noite, colete de madeira com espiral acesa
    t.camisa(creme * .78, folga=.014, manga=1.93, bufa=.018, gola=1.462, dobras=1.1)
    t.couraca(madeira, folga=.032, quilha=.006, peito=.020, mat="Couro")
    placa = t.ult
    a = np.linspace(0, 2.35 * TAU, 70)
    r_ = .012 + .058 * a / a[-1]
    risca(t, placa, [np.stack([np.sin(a) * r_, 1.262 + np.cos(a) * r_], 1)], clara, .0074, "Couro", .003)
    risca(t, placa, [np.stack([np.sin(a[8:]) * r_[8:], 1.262 + np.cos(a[8:]) * r_[8:]], 1)], luz * .85, .0030, "Brilho", .0095)
    for tr in ([(.058, 1.225), (.105, 1.205), (.140, 1.165)], [(.040, 1.200), (.062, 1.140), (.050, 1.070)], [(.072, 1.285), (.120, 1.300), (.150, 1.345)]):
        for q in espelho(curva(tr, 18)):
            risca(t, placa, [q], clara, .0062, "Couro", .002)
            risca(t, placa, [np.asarray(q)[2:-3]], luz * .8, .0024, "Brilho", .0078)
    c, n, _ = ponto(placa, 1.262, 0.0)
    gema(t, c + n * .010, n, (.018, .018), peito, clara, luz, aro=.0060)
    # capa noturna com lua e esporos, mantelete de musgo com franja
    t.capa(tinta * 1.15, y0=1.42, y1=.26, larga=.39, mat="Pano", longe=.128, fundo=.026)
    pano = t.ult
    t.vies(rosa * .8, .0085)
    margem(t, pano, 2, rosa * .55, .0040)
    al = np.linspace(.62, TAU - .62, 34)               # lua cheia de crescente: dois arcos
    risca(t, pano, [np.stack([np.sin(al) * .105, .90 + np.cos(al) * .105], 1), np.stack([np.sin(al) * .070, .925 + np.cos(al) * .070], 1)], creme, .0060, "Pano", .006, -1)
    rng = np.random.default_rng(12)
    for i in range(26):                                # esporos acesos espalhados na barra
        x, y = (rng.random() * 2 - 1) * .27, .34 + .40 * rng.random() ** 1.4
        s = .004 + .005 * rng.random()
        risca(t, pano, [[(x - s, y), (x, y + s * .2), (x + s, y)]], (luz, rosa)[i % 3 == 0] * .9, s, "Brilho", .005, -1, passo=.004)
    colarinho(t, creme * .8, clara)
    t.manto(musgo, 1.470, 1.330, folga=.036, pregas=10, fundo=.014, ponta=.020, abre=.040, pele=.070)
    pano = t.ult
    camadas(t, pano, [(.96, 34), (.66, 30)], .070, .030, [musgo * .85, musgo * 1.25, col("#7d9455")], forma="folha", ponta=creme * .8, sai=.05, dobra=-.004, volta=True, varia=.35, linhas=5, cols=5, seed=9)
    for i in range(18):                                # fios de esporo pendurados
        a_ = TAU * (i + .5) / 18
        G, Wm = pano[0], pano[1]
        j = int(a_ / TAU * G.shape[1]) % G.shape[1]
        P, L = G[-1, j], .060 + .035 * ((i * 7) % 5) / 4
        o = un([P[0], 0, P[2] + .03])
        k = len(t.pecas)
        t.tubo(np.array([P + o * .010, P + o * .014 - [0, L * .5, 0], P + o * .012 - [0, L, 0]]), .0026, peito, rosa * .7, "Pano", seg=5)
        t.bola(P + o * .012 - [0, L + .006, 0], .0085, peito, luz if i % 3 else rosa, "Brilho", 8, 6)
        for x in t.pecas[k:]:
            x.W = np.repeat(Wm[-1, j][None], len(x.V), 0)
    # ombros: tora com prateleiras de cogumelos
    ombro_nobre(t, madeira * 1.2, clara, None, rr=.160, largo=1.28, laminas=3, sobe=.016, fora=.014, aba=.16, mat="Couro", dentes=.07)
    for s, sg in (("l", 1), ("r", -1)):
        W = wombro(b, s, True)
        esq = s == "l"
        lista = (((.262, 1.478, -.012), (.42, 1, -.05), .098, .078, 0), ((.300, 1.440, .072), (.75, .95, .55), .062, .048, 1), ((.292, 1.446, -.092), (.70, 1, -.60), .070, .056, 2), ((.236, 1.488, .066), (.15, 1, .50), .040, .044, 2), ((.334, 1.402, .004), (1.3, .75, .05), .052, .036, 1))
        for i, (q, d, R, h_, k) in enumerate(lista):
            fator = 1.0 if esq else .90
            n0 = len(t.pecas)
            cogumelo(t, np.array(q) * [sg, 1, 1], np.array(d) * [sg, 1, 1], R * fator, h_ * fator, W, caps[k], creme, luz * .75, creme * .85, pintas=(9, 6, 7, 5, 5)[i], seed=i + 3 * esq)
            P_ = np.array(q) * [sg, 1, 1]
            solta(t, n0, "lunar%s%d" % (s, i), P_, P_ + un(np.array(d) * [sg, 1, 1]) * (h_ + R * .5) * fator, livre=.8)
        for i in range(9):                             # tufo de musgo no pé deles
            a_ = TAU * i / 9
            folha(t, [sg * (.270 + .045 * math.cos(a_)), 1.470 - .020 * math.cos(a_), .070 * math.sin(a_) - .006], [sg * (.6 + .6 * math.cos(a_)), .25, math.sin(a_)], [sg * .4, 1, 0], .062, .026, musgo * (.85 + .4 * (i % 2)), W, mat="Pano", quilha=.2, linhas=5, cols=5, ponta=col("#8aa35e"))

    # --- saia: chapéu de cogumelo no quadril sobre pano de musgo rasgado
    p.calca(tinta * .8, ate=.10)
    p.saia(tinta * 1.25, 1.02, .28, .22, TAU - .22, folga=.030, roda=.150, pregas=12, fundo=.026, rasgo=.075, abre=.20, cols=70, esp=.008)
    p.vies(rosa * .6, .0060, barra=False)
    for a0, a1, fs in ((.26, 2.12, .4), (-2.12, -.26, .1)):       # aberta atrás, por onde passa a capa
        p.saia(musgo, 1.02, .46, a0, a1, folga=.044, roda=.150, pregas=10, fundo=.020, rasgo=.085, fase=fs, cols=27, esp=.008)
        pano = p.ult
        for i in range(7):                             # gotas acesas na barra rasgada
            P = pano[0][-1, int((i + .5) / 7 * pano[0].shape[1])]
            k = len(p.pecas)
            p.bola(P + un([P[0], 0, P[2] + .03]) * .010, .0090, b.osso(1, hips=1), (luz, rosa)[i % 2], "Brilho", 8, 6)
            gruda(p.pecas[k:], pano)

    def gomo(y, a_):                                   # chapéu: escuro na aba
        k = sm((1.0 - y) / .22)[..., None]
        return ameixa * 1.2 * (1 - k) + ameixa * .78 * k
    rng = np.random.default_rng(4)
    for a0, a1 in ((.28, 2.05), (-2.05, -.28)):        # duas metades: atrás passa a capa
        p.saia(gomo, 1.035, .80, a0, a1, folga=.056, roda=.190, pregas=0, fundo=0, cols=31, linhas=11, esp=.014)
        pano = p.ult
        p.vies(ameixa * .55, .0110, topo=False)
        for i in range(11):                            # pintas
            ii, jj = 2 + int(7 * ((i * .618 + .2) % 1)), 2 + int(27 * ((i * .382 + .1) % 1))
            P, n = pano[0][ii, jj], normals_grade(pano[0])[ii, jj]
            s = .012 + .013 * rng.random()
            t1 = un(np.cross(n, [0, 1, 0]))
            k = len(p.pecas)
            p.bola(P + n * .003, (s, s, s * .36), b.osso(1, hips=1), creme, "Pano", 14, 4, np.stack([t1, np.cross(n, t1), n], 1))
            gruda(p.pecas[k:], pano)
    p.saia(creme * .95, 1.03, .34, -.24, .24, folga=.056, roda=.150, pregas=5, fundo=.008, ponta=.080, cols=23, linhas=22)
    pano = p.ult
    p.vies(ameixa, .0088)
    margem(p, pano, 2, azulado, .0036)
    al = np.linspace(.62, TAU - .62, 24)
    risca(p, pano, [np.stack([np.sin(al) * .036, .800 + np.cos(al) * .036], 1)], ameixa, .0068, "Pano", .005)
    for y, R in ((.655, .046), (.520, .036)):          # cogumelos bordados
        risca(p, pano, [curva([(-R, y), (-R * .8, y + R * .62), (0, y + R), (R * .8, y + R * .62), (R, y), (0, y - R * .10), (-R, y)], 26), [(-R * .16, y - R * .1), (-R * .20, y - R)], [(R * .16, y - R * .1), (R * .20, y - R)]], ameixa * .9, .0042, "Pano", .005)
        for x, dy in ((-.45, .42), (.10, .62), (.50, .34)):
            risca(p, pano, [[(x * R - .003, y + dy * R), (x * R + .003, y + dy * R)]], azulado * 1.3, .0052, "Pano", .005)
    p.cinto(madeira * 1.1, None, folga=.074, alt=.034)
    q = np.linspace(0, TAU, 65)
    for k in range(2):
        p.tubo(p.no_tronco(1.012 + .022 * np.sin(q * 8 + k * math.pi), q, .082 + .006 * np.cos(q * 8 + k * math.pi)), .0100, b.osso(1, hips=1), (clara, madeira * 1.5)[k], "Couro", seg=7, tampa=False)
    w = b.osso(1, hips=1)
    c = p.no_tronco(1.010, 0, .096)
    lua(p, c, [0, 0, 1], .046, w, creme * .95, mat="Metal")
    gema(p, c + [0, 0, .004], [0, 0, 1], (.020, .023), w, clara, luz, aro=.0060)
    for a_, R in ((1.15, .034), (1.38, .026), (-1.25, .030)):       # colhidos no cinto
        P = p.no_tronco(.965, a_, .118)
        cogumelo(p, P, [math.sin(a_) * .5, 1, math.cos(a_) * .5], R, .040, w, caps[int(R * 1000) % 3], creme, luz * .75, creme * .85, pintas=5, seed=int(R * 999))

    # --- braçadeiras de tora com cogumelos; botas de casca
    g.bracadeira(.16, .95, madeira * 1.15, "Couro", folga=.028, abre0=.016, nervura=.004)
    for a0, a1 in ((.16, .22), (.88, .95)):
        g.bracadeira(a0, a1, clara, "Couro", folga=.036, abre0=0, nervura=0, linhas=4)
    dorso_da_mao(g, madeira * 1.2, clara)
    for s, sg in (("l", 1), ("r", -1)):
        fm = g.membro("lowerarm." + s, "hand." + s, (FORE, HAND), 0, 1, 0)
        W = b.osso(1, **{"lowerarm_" + s: 1})
        ax = un(b.at["hand." + s] - b.at["lowerarm." + s])
        for i, (tt, an, R, k) in enumerate(((.32, 0, .050, 0), (.52, .55, .036, 1), (.54, -.50, .032, 2), (.68, .05, .026, 1))):
            P = fm(np.array([tt]), np.array([sg * (math.pi / 2 + an)]), np.array([.026]))[0]
            o = un(P - fm(np.array([tt]), np.array([sg * (math.pi / 2 + an)]), np.array([.0]))[0])
            cogumelo(g, P, o - ax * .75, R, R * .7, W, caps[k], creme, luz * .75, creme * .85, pintas=5, seed=i)
        u = np.linspace(0, 1, 30)
        g.tubo(fm(.76 + .06 * np.sin(u * TAU * 3), sg * u * TAU, np.full(30, .034)), .0034, W, luz * .85, "Brilho", seg=5, tampa=False)
    f.bota(madeira * 1.1, alto=.10, tiras=clara * .7, rugas=.4, bico=ameixa * .8)
    escarpe(f, madeira * 1.35, clara)
    anel_canela(f, .14, .036, clara, .0130)
    for s, sg in (("l", 1), ("r", -1)):
        fm = f.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
        W = b.osso(1, **{"lowerleg_" + s: 1})
        for i, (tt, a_, R, k) in enumerate(((.30, .85, .050, 0), (.46, .45, .036, 1), (.50, 1.25, .034, 2), (.22, -.20, .030, 1), (.60, .85, .024, 1))):
            P = fm(np.array([tt]), np.array([sg * a_]), np.array([.024]))[0]
            o = un(P - fm(np.array([tt]), np.array([sg * a_]), np.array([.0]))[0])
            cogumelo(f, P, o + np.array([0, .75, 0]), R, R * .7, W, caps[k], creme, luz * .75, creme * .85, pintas=5, seed=i + 2)
        for k in range(12):                            # musgo no cano
            a_ = TAU * k / 12
            P = fm(np.array([.13]), np.array([a_]), np.array([.040]))[0]
            o = un([P[0] - b.at["lowerleg." + s][0], 0, P[2] - b.at["lowerleg." + s][2]])
            folha(f, P, [o[0] * .35, -1, o[2] * .35], o, .075, .034, musgo * (.85 + .35 * (k % 2)), W, mat="Pano", quilha=.2, linhas=6, cols=5, ponta=col("#8aa35e"))
        u = np.linspace(0, 1, 30)
        f.tubo(fm(.78 + .05 * np.sin(u * TAU * 3), u * TAU, np.full(30, .030)), .0036, W, luz * .85, "Brilho", seg=5, tampa=False)

    # --- chapéu de cogumelo, justo no crânio
    h = Moldes(b)
    w = b.osso(1, head=1)
    cz, pf = -.0375, 1.207
    perfil = [(.003, 1.985), (.060, 1.978), (.120, 1.945), (.168, 1.895), (.202, 1.845), (.220, 1.800), (.222, 1.776)]

    def molda(G, a_, q):
        G = G.copy()
        G[..., 1] += (.012 * np.sin(a_ * 3 + .6) + .007 * np.sin(a_ * 5)) * q ** 2 + .026 * np.cos(a_) * q ** 3
        G[..., 0] += .020 * (1 - q) ** 2
        G[..., 2] -= .026 * (1 - q) ** 2
        return G
    pc, G = h.torno(perfil, lambda G, a_: np.asarray(ameixa) * (1.30 - .62 * np.linspace(0, 1, G.shape[0]) ** 1.5)[:, None, None] * np.ones(G.shape), "Pano", c=(0, 0, cz), prof=1.10, cols=52, esp=.008, vinco=80, mexe=molda)
    h.tubo(np.vstack([G[-1], G[-1, :1]]), .0115, w, ameixa * .55, "Pano", seg=8, tampa=False)
    a_ = np.arange(64) * TAU / 64                      # lamelas acesas sob a aba, até a faixa da testa
    q = np.linspace(0, 1, 7)[:, None]
    borda = np.stack([np.interp(a_, np.arange(53) * TAU / 52, np.append(G[-1, :, i], G[-1, 0, i])) for i in range(3)], -1)
    dentro = np.stack([np.sin(a_) * .131, np.full(64, 1.772), np.cos(a_) * .131 * pf + cz], -1)
    L = borda[None] * (1 - q)[..., None] + dentro[None] * q[..., None]
    L[..., 1] += .012 * np.sin(q * math.pi) + .0030 * np.cos(a_ * 32)
    lam = h.grade(L, np.broadcast_to(w[0], (7, 64, len(b.bones))), luz * .50 * (.55 + .45 * (np.arange(64) % 2))[None, :, None] * (1.15 - .5 * q)[..., None] * np.ones((7, 64, 1)), "Brilho", True, esp=.003, vinco=80)
    h._confere(lam, (0, 2.2, cz))
    na = aro_cabeca(h, clara, "Couro", 1.744, 1.778, meia=(.127, .155))
    qq = np.linspace(0, TAU, 73)
    for k in range(2):
        h.tubo(na(qq, 1.761 + .010 * np.sin(qq * 10 + k * math.pi), .010 + .004 * np.cos(qq * 10 + k * math.pi)), .0066, w, (madeira * 1.5, clara)[k], "Couro", seg=7, tampa=False)
    rng = np.random.default_rng(21)
    N = normals_grade(G)
    for i in range(17):                                # pintas do chapéu
        ii, jj = 2 + int((G.shape[0] - 6) * math.sqrt((i + .5) / 17)), int(52 * ((i * .381966 + .06) % 1))
        P, n = G[ii, jj], N[ii, jj]
        s = .014 + .017 * rng.random()
        t1 = un(np.cross(n, [.1, 1, .1]))
        h.bola(P + n * .002, (s, s, s * .36), w, creme, "Pano", 14, 5, np.stack([t1, np.cross(n, t1), n], 1))
    for q_, d, R, h_, k in (((.136, 1.905, .036), (.60, 1, .30), .046, .036, 1), ((.166, 1.872, -.014), (.95, .9, -.10), .033, .030, 2), ((.122, 1.918, -.036), (.40, 1, -.50), .029, .032, 1)):
        cogumelo(h, q_, d, R, h_, w, caps[k], creme, luz * .75, creme * .85, pintas=5, seed=k)
    c = na(0, 1.762, .016)
    lua(h, c, [0, .05, 1], .024, w, creme * .95)
    gema(h, c + [0, 0, .002], [0, .05, 1], (.010, .012), w, clara, luz, aro=.0036, base=False)
    for i, (aa, L_) in enumerate(((1.35, .075), (1.60, .110), (1.85, .085), (-1.45, .095), (-1.75, .070))):       # fios pendurados da aba
        j = int((aa % TAU) / TAU * 52) % 52
        P = G[-1, j] * [.93, 1, .93]
        n0 = len(h.pecas)
        h.tubo(np.array([P + [0, .006, 0], P - [0, L_ * .5, 0], P - [0, L_, 0]]), .0024, w, rosa * .7, "Pano", seg=5)
        h.bola(P - [0, L_ + .005, 0], .0085, w, (luz, rosa)[i % 2], "Brilho", 8, 6)
        solta(h, n0, "lunar%d" % i, P, P - [0, L_ + .005, 0], "pende", .12)
    return dict(top=t, bottom=p, gloves=g, feet=f, helm=h)


CLASSES = dict(alvorada=alvorada, astral=astral, fenix=fenix, falcao=falcao, serpe=serpe, raizes=raizes, lunar=lunar)

if __name__ == "__main__":
    corpo = Corpo()
    so = [a[5:] for a in sys.argv[1:] if a.startswith("--so=")]
    for nome in [a for a in sys.argv[1:] if not a.startswith("--")] or CLASSES:
        for peca, m in CLASSES[nome](corpo).items():
            if so and peca not in so:
                continue
            m.grava(os.path.join(DESTINO, "%s__%s.glb" % (peca, nome)), "%s__%s" % (peca, nome))
