"""Moldes do alfaiate: camisa, calça, bota, saia, capa, couraça... montados sobre a silhueta medida.
Ângulo 0 = frente, cresce para a esquerda do boneco (+x)."""
from alfaiate import *


class Moldes(Roupa):
    def __init__(self, corpo):
        super().__init__(corpo)
        if not hasattr(corpo, "membros"):
            corpo.membros = {}

    # -------------------------------------------------------- medidas
    def ossos(self, V, **bones):
        return self.b.osso(len(V) if hasattr(V, "__len__") else V, **bones)

    def no_tronco(self, y, a, e=0.0):
        r, cz = self.b.tronco(y, a)
        r = r + e
        return np.stack([np.sin(a) * r, np.broadcast_to(y, np.shape(r)), np.cos(a) * r + cz], -1)

    def ombros(self):
        """silhueta do tronco COM os ombros e o alto do braço (para gola larga e capuz)"""
        b = self.b
        if not hasattr(b, "_omb"):
            S = b.S[np.isin(b.Sreg, (NECK, TORSO, ARM)) & (b.S[:, 1] > 1.16)]
            ang = np.arange(72) * TAU / 72
            d = np.stack([np.sin(ang), np.cos(ang)], 1)
            ys = np.arange(1.16, 1.50, .015)
            R, Z = [], []
            for y in ys:
                q = S[np.abs(S[:, 1] - y) < .016]
                cz = -.05
                xz = q[:, [0, 2]] - [0, cz]
                sup = (xz @ d.T).max(0)
                cosm = np.cos(ang[:, None] - ang[None, :])
                R.append(np.where(cosm > .05, sup[None, :] / np.maximum(cosm, .05), 9).min(1))
                Z.append(cz)
            R = gaussian_filter1d(gaussian_filter1d(np.array(R), 1.2, axis=0), 1.0, axis=1, mode="wrap")
            b._omb = (ys, (R + R[:, (-np.arange(72)) % 72]) / 2)
        return b._omb

    def no_ombro(self, y, a, e=0.0):
        ys, R = self.ombros()
        y, a = np.broadcast_arrays(np.asarray(y, float), np.asarray(a, float))
        fy = np.clip((y - ys[0]) / .015, 0, len(ys) - 1.001)
        i = fy.astype(int)
        t = fy - i
        fa = (a / TAU * 72) % 72
        k = fa.astype(int) % 72
        s = fa - np.floor(fa)
        q = (k + 1) % 72
        r = (R[i, k] * (1 - s) + R[i, q] * s) * (1 - t) + (R[i + 1, k] * (1 - s) + R[i + 1, q] * s) * t + e
        return np.stack([np.sin(a) * r, y, np.cos(a) * r - .05], -1)

    def membro(self, de, ate, regs, t0, t1, linhas, cols=20):
        """anéis em volta de um membro: devolve função(t, ang) -> centro, direção, raio do corpo"""
        b = self.b
        key = (de, ate, tuple(regs))
        A, B = b.at[de], b.at[ate]
        ax = (B - A) / np.linalg.norm(B - A)
        L = np.linalg.norm(B - A)
        u = np.array([0, 0, 1.0]) - ax * ax[2]
        u /= np.linalg.norm(u)                        # ângulo 0 = frente
        v = np.cross(ax, u)
        if v[0] < 0:
            v = -v                                    # ângulo cresce para +x
        if key not in b.membros:
            side = np.sign(A[0])
            S = b.S[np.isin(b.Sreg, regs) & (b.S[:, 0] * side > 0)]
            d = S - A
            t = d @ ax / L
            ang = np.arange(48) * TAU / 48
            dd = np.cos(ang)[:, None] * u + np.sin(ang)[:, None] * v
            ts = np.linspace(-.15, 1.2, 55)
            # o osso não passa no meio da carne (no cotovelo sai pela frente): mede em volta do centro real
            fat, meio = [], []
            for x in ts:
                q = d[np.abs(t - x) < .03]
                q = q[np.linalg.norm(q - np.outer(q @ ax, ax), axis=1) < .24]
                q = np.stack([q @ u, q @ v], 1)
                fat.append(q)
                meio.append((q.max(0) + q.min(0)) / 2 if len(q) >= 40 else [np.nan, np.nan])
            meio = np.array(meio)
            bom = np.flatnonzero(~np.isnan(meio[:, 0]))
            meio = np.stack([np.interp(np.arange(len(ts)), bom, meio[bom, i]) for i in (0, 1)], 1)
            meio = gaussian_filter1d(meio, 1.6, axis=0)
            R = [None] * len(ts)
            cosm = np.cos(ang[:, None] - ang[None, :])
            for i in bom:
                sup = ((fat[i] - meio[i]) @ np.stack([np.cos(ang), np.sin(ang)])).max(0)
                R[i] = np.where(cosm > .05, sup[None, :] / np.maximum(cosm, .05), 9).min(1)
            R = [R[bom[np.argmin(np.abs(bom - i))]] for i in range(len(ts))]
            R = gaussian_filter1d(gaussian_filter1d(np.array(R), 1.6, axis=0), 1.3, axis=1, mode="wrap")
            b.membros[key] = (ts, R, meio)
        ts, R, meio = b.membros[key]

        def f(t, a, e):
            t, a = np.broadcast_arrays(np.asarray(t, float), np.asarray(a, float))
            ft = np.clip((t - ts[0]) / (ts[1] - ts[0]), 0, len(ts) - 1.001)
            i = ft.astype(int)
            w = ft - i
            fa = (a / TAU * 48) % 48
            k = fa.astype(int) % 48
            s = fa - np.floor(fa)
            q = (k + 1) % 48
            r = (R[i, k] * (1 - s) + R[i, q] * s) * (1 - w) + (R[i + 1, k] * (1 - s) + R[i + 1, q] * s) * w + e
            m = meio[i] * (1 - w)[..., None] + meio[i + 1] * w[..., None]
            return A + ax * (t * L)[..., None] + (np.cos(a) * r + m[..., 0])[..., None] * u + (np.sin(a) * r + m[..., 1])[..., None] * v
        # a grade espera: linhas descendo, ângulo para +x. Braço e perna descem: serve.
        return f

    def braco_t(self, P):
        """0 no ombro, 1 no cotovelo, 2 no punho; -1 fora do braço"""
        b = self.b
        s = np.where(P[:, 0] < 0, -1.0, 1.0)
        Q = np.abs(P[:, 0])
        q = np.stack([Q, P[:, 1], P[:, 2]], 1)
        sh, el, hd = b.at["upperarm.l"], b.at["lowerarm.l"], b.at["hand.l"]
        a, f = el - sh, hd - el
        t1 = (q - sh) @ a / (a @ a)
        t2 = (q - el) @ f / (f @ f)
        t = np.where(t2 > 0, 1 + t2, np.minimum(t1, 1))
        c = np.where((t2 > 0)[:, None], el + np.clip(t2, 0, 1.2)[:, None] * f, sh + np.clip(t1, 0, 1)[:, None] * a)
        out = np.linalg.norm(q - c, axis=1) > .20
        arm = (Q > .19) & ~out
        return np.where(arm, t, -1.0), c * np.stack([s, np.ones_like(s), np.ones_like(s)], 1), s

    # -------------------------------------------------------- cortes
    def corte_manga(self, ate):
        b = self.b
        sh, el, hd = b.at["upperarm.l"], b.at["lowerarm.l"], b.at["hand.l"]
        A, d = (sh, el - sh) if ate <= 1 else (el, hd - el)
        at = A + d * (ate if ate <= 1 else ate - 1)
        d = d / np.linalg.norm(d)
        gate = .19

        def f(P, V):                                   # plano reto atravessando o braço
            q = np.stack([np.abs(V[:, 0]), V[:, 1], V[:, 2]], 1)
            return np.where((np.abs(P[:, 0]) > gate) & (P[:, 1] < 1.27), (at - q) @ d, 1.0)
        return f

    def corte_gola(self, y=1.445, frente=.02, decote=0.0):
        def f(P0, P):
            v = decote * np.clip(1 - np.abs(P[:, 0]) / .075, 0, 1) * sm((P[:, 2] + .05) / .08)
            return y - frente * sm((P[:, 2] + .08) / .10) - v - P[:, 1]
        return f

    def corte_barra(self, y):
        def f(P, V):
            return np.where(np.abs(P[:, 0]) > .195, 1.0, V[:, 1] - y)
        return f

    # -------------------------------------------------------- camisa e calça (casca)
    def camisa(self, cor, mat="Pano", folga=.016, manga=1.93, gola=1.445, decote=0.0, barra=1.0, bufa=.012, dobras=1.0, boca=0.0, frente=.02, punho=None, colete=False, fica=None, gomos=0, riscas=None, justa=0.0):
        """camisa ou manto justo até a cintura. bufa: folga a mais na manga; boca: quanto a manga abre no punho"""
        def ease(P):
            t, _, _ = self.braco_t(P)
            blouse = .012 * bell(P[:, 1], 1.09, .05) * (t < 0)
            sl = np.where(t > 0, bufa * (bell(t, .55, .5) + 1.1 * bell(t, 1.45 - .35 * justa, .42 - .22 * justa)), 0)      # justa: punho cabe na braçadeira
            aperto = np.where(t < 0, .30 + .70 * sm((P[:, 1] - 1.01) / .07), 1.0)     # o cinto cinge
            return (folga + blouse) * aperto + sl

        def fold(P, n):
            t, c, s = self.braco_t(P)
            a = np.arctan2(P[:, 0], P[:, 2] + .03)
            y = P[:, 1]
            h = np.zeros(len(P))
            # tronco: repuxo que nasce na axila e desce para o cinto, franzido na cintura
            tr = t < 0
            up = sm((1.40 - y) / .10) * sm((y - .98) / .05)
            diag = ridge(np.abs(a) * 2.1 - (1.36 - y) * 7.0 + .18 * np.sin(a * 2 + 1))
            h += np.where(tr, .0075 * (diag - .62) * up * (.35 + .65 * sm((np.abs(a) - .25) / .5)), 0)
            gather = ridge(a * 2.55 + .35 * np.sin(y * 21))
            h += np.where(tr, .0080 * (gather - .6) * bell(y, 1.095, .038), 0)
            # manga: anéis tortos no cotovelo e acima do punho
            ar = np.arctan2(P[:, 2] - c[:, 2], (P[:, 0] - c[:, 0]) * s)
            rings = .0100 * bell(t, 1.02, .24) * (ridge(t * 7.2 + .30 * np.sin(ar)) - .60)
            rings += .0080 * bell(t, 1.72, .22) * (ridge(t * 8.6 + .22 * np.cos(ar * 1.0 + .8)) - .60)
            rings += .0060 * bell(t, .45, .30) * (ridge(t * 3.0 + ar / TAU + .2) - .60)
            h += np.where(t > 0, rings, 0)
            h *= dobras
            sh = np.clip(1 + h * 26, .60, 1.12)
            if gomos:                                  # gibão acolchoado: canais costurados de cima a baixo
                g = np.where(t > 0, np.abs(np.sin(ar * 2.5)), np.abs(np.sin(a * gomos / 2))) ** .5
                h += .007 * (g - .5)
                sh *= .66 + .42 * g
            return h, sh

        def abre(P):
            if boca <= 0:
                return P
            t, c, s = self.braco_t(P)
            k = np.where(t > .6, sm((t - .6) / 1.3) ** 1.3, 0) * boca
            down = np.stack([np.zeros(len(P)), -.55 * k * .10, -.50 * k * .10], 1)
            return c * 0 + P + (P - c) * k[:, None] * (t > .6)[:, None] + down * (t > .6)[:, None]
        cuts = [self.corte_gola(gola, frente, decote), self.corte_barra(barra)] + ([fica] if fica else [])
        if colete:
            cuts.append(lambda P, V: .205 + .18 * np.clip(P[:, 1] - 1.36, 0, 1) - np.abs(P[:, 0]))
            regs = (TORSO, PELVIS, ARM, NECK)
        else:
            cuts.append(self.corte_manga(manga))
            regs = (TORSO, PELVIS, ARM, FORE, NECK) + ((HAND,) if manga > 1.6 else ())     # a mão entra para o corte do punho sair reto

        def paint(P):
            base = cor(P) if callable(cor) else np.broadcast_to(cor, (len(P), 3)).copy()
            if punho is not None:
                t, _, _ = self.braco_t(P)
                base = np.where((t > manga - .085)[:, None], punho, base)
            return base * (.80 + .20 * sm((P[:, 1] - .99) / .14))[:, None]
        return self.casca(regs, ease, cuts, alisa=22, dobra=fold, cor=paint, mat=mat, escala=abre if boca > 0 else None, riscas=riscas)

    def calca(self, cor, mat="Pano", folga=.012, larga=.018, ate=.20, cos=1.035, dobras=1.0, canela=1.0):
        """canela: folga e dobras abaixo do joelho (pouco, para caber no cano da bota)"""
        b = self.b

        def ease(P):
            return folga + larga * (bell(P[:, 1], .70, .20) + .9 * canela * bell(P[:, 1], .42, .13))

        def fold(P, n):
            y = P[:, 1]
            hip, kn, an = b.at["upperleg.l"], b.at["lowerleg.l"], b.at["foot.l"]
            cx = np.where(y > kn[1], hip[0] + (kn[0] - hip[0]) * (hip[1] - y) / (hip[1] - kn[1]), kn[0] + (an[0] - kn[0]) * (kn[1] - y) / (kn[1] - an[1]))
            cz = np.where(y > kn[1], hip[2] + (kn[2] - hip[2]) * (hip[1] - y) / (hip[1] - kn[1]), kn[2] + (an[2] - kn[2]) * (kn[1] - y) / (kn[1] - an[1]))
            a = np.arctan2(np.abs(P[:, 0]) - cx, P[:, 2] - cz)
            h = .0110 * bell(y, .52, .075) * (ridge(y * 17 + .28 * np.cos(a)) - .6)
            h += canela * .0100 * bell(y, .33, .07) * (ridge(y * 20 + .22 * np.cos(a + .9)) - .6)
            h += .0080 * bell(y, .86, .08) * (ridge(y * 11 + a * .55) - .6)
            h += .0065 * bell(y, .69, .10) * (ridge(a * 1.27 + y * 2.0) - .6)
            h *= dobras
            return h, np.clip(1 + h * 26, .58, 1.12)

        def paint(P):
            base = cor(P) if callable(cor) else np.broadcast_to(cor, (len(P), 3))
            return base * (.78 + .22 * sm((P[:, 1] - .15) / .7))[:, None]
        cuts = [lambda P, V: cos - V[:, 1], lambda P, V: V[:, 1] - ate]
        return self.casca((TORSO, PELVIS, THIGH, CALF), ease, cuts, alisa=20, dobra=fold, cor=paint, mat=mat)

    # -------------------------------------------------------- bota
    def bota(self, cor, sola="#241a14", alto=.12, folga=.016, dobra=None, mat="Couro", altura_dobra=.16, rugas=1.0, bico=None, tiras=None):
        """alto: onde o cano começa (0 = joelho, 1 = tornozelo). dobra: cor do canhão virado"""
        b = self.b
        cor, sola = np.asarray(cor), col(sola) if isinstance(sola, str) else sola
        for s, sg in (("l", 1), ("r", -1)):
            f = self.membro("lowerleg." + s, "foot." + s, (CALF, FOOT), 0, 1, 0)
            t = np.linspace(alto, 1.06, 22)[:, None]
            a = (np.arange(26) * TAU / 26)[None, :]
            e = folga + .010 * sm((alto + .20 - t) / .2) + rugas * .0085 * bell(t, .84, .12) * (ridge(t * 9.5 + .25 * np.cos(a)) - .55)
            # o cano não alarga com o peito do pé
            t_ = np.minimum(t, .90)
            G = f(t_, a, e)
            ax = b.at["foot." + s] - b.at["lowerleg." + s]
            G = G + ((t - t_) * np.ones_like(a))[..., None] * ax
            sh = np.clip(1 + (e - folga) * 22, .62, 1.1) * (1 - .30 * sm((t - .75) / .3))
            k = sm((t - .80) / .24) * np.ones_like(a)
            W = np.zeros(G.shape[:2] + (len(b.bones),))
            W[..., b.bones.index("lowerleg." + s)] = 1 - k
            W[..., b.bones.index("foot." + s)] = k
            self.grade(G, W, cor * sh[..., None], mat, esp=.010, vinco=70)
            if dobra is not None:
                t = np.linspace(alto - .035, alto + altura_dobra, 7)[:, None]
                q = (t - alto + .035) / (altura_dobra + .035)
                e = folga + .022 + .012 * np.sin(q * math.pi) + .012 * (1 - q)
                self.grade(f(t, a, e), np.broadcast_to(b.osso(1, **{"lowerleg_" + s: 1})[0], (7, 26, len(b.bones))), np.asarray(dobra) * (1 - .22 * q)[..., None] * np.ones((7, 26, 1)), mat, esp=.012)
            if tiras is not None:
                for tt in (.42, .66):
                    t = np.linspace(tt - .035, tt + .035, 4)[:, None]
                    self.grade(f(t, a, folga + .008), np.broadcast_to(b.osso(1, **{"lowerleg_" + s: 1})[0], (4, 26, len(b.bones))), tiras, "Couro", esp=.006)
            # pé: calcanhar, peito, biqueira redonda
            S = b.S[(b.Sreg == FOOT) & (b.S[:, 0] * sg > 0)]
            zs = np.array([-.247, -.238, -.208, -.165, -.12, -.075, -.03, .015, .055, .09, .118, .138, .148])
            hw, cx, top = [], [], []
            for z in zs:
                q = S[np.abs(S[:, 2] - np.clip(z, -.22, .115)) < .016]
                hw.append((q[:, 0].max() - q[:, 0].min()) / 2)
                cx.append((q[:, 0].max() + q[:, 0].min()) / 2)
                top.append(q[:, 1].max())
            hw, cx, top = (gaussian_filter1d(np.array(x), 1.0, mode="nearest") for x in (hw, cx, top))
            hw = np.minimum(hw, .078) + .012
            top = np.maximum(top, .070) + .016
            hw *= np.array([.46, .74, .94, 1, 1, .98, .98, 1.02, 1.05, 1.04, .97, .78, .46])
            top = top * np.array([.72, .87, 1, 1.0, 1, 1, 1, 1.05, 1.08, 1.06, 1.0, .84, .60])
            n = 22
            g = np.arange(n) * TAU / n
            p = lambda x, k: np.sign(x) * np.abs(x) ** k
            Y0 = -.014
            G = np.stack([cx[:, None] + hw[:, None] * p(np.cos(g), .72), Y0 + (top - Y0)[:, None] * (.5 + .5 * p(np.sin(g), .80)), np.repeat(zs[:, None], n, 1)], -1)
            G = G[::-1]                                # da ponta para o calcanhar: normais para fora
            zz = G[..., 2]
            k = sm((zz - .02) / .06)
            W = np.zeros(G.shape[:2] + (len(b.bones),))
            W[..., b.bones.index("foot." + s)] = 1 - k
            W[..., b.bones.index("toes." + s)] = k
            base = np.broadcast_to(cor, G.shape).copy()
            if bico is not None:
                base = np.where((zz > .055)[..., None], bico, base)
            crease = 1 - .22 * bell(zz, .025, .014) * (G[..., 1] > .03)
            C = base * (crease * (.74 + .30 * sm(G[..., 1] / .10)))[..., None]
            self._tampado(G, W, C, mat)
            k = np.stack([np.array([[cx[i] + (hw[i] + .007) * x, h, zs[i] * 1.03] for x, h in ((1, -.018), (1.02, -.004), (1, .012), (-1, .012), (-1.02, -.004), (-1, -.018))]) for i in range(len(zs))])[::-1]
            self._tampado(k, np.repeat(W[:, :1], 6, 1), sola, "Couro", 40)

    def _tampado(self, G, W, C, mat, vinco=62):
        """grade fechada nas duas pontas"""
        r, c = G.shape[:2]
        C = np.broadcast_to(np.asarray(C, float), (r, c, 3))
        G = np.concatenate([np.repeat(G[:1].mean(1, keepdims=True), c, 1), G, np.repeat(G[-1:].mean(1, keepdims=True), c, 1)])
        W = np.concatenate([W[:1], W, W[-1:]])
        C = np.concatenate([C[:1], C, C[-1:]])
        p = self.grade(G, W, C, mat, True, dentro=False, vinco=vinco)
        # solda as pontas e confere o lado de fora
        V, T = p.V, p.T
        cen = V.mean(0)
        n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        if ((V[T].mean(1) - cen) * n).sum() < 0:
            p.T = T[:, ::-1]
        return p

    # -------------------------------------------------------- pano solto
    def saia(self, cor, y0=1.03, y1=.50, a0=0.0, a1=TAU, folga=.022, roda=.10, pregas=11, fundo=.020, mat="Pano", barra=None, larg_barra=.035,
             linhas=None, cols=None, solta=1.0, fase=0.0, matelasse=False, esp=.007, abre=0.0, ponta=0.0, rasgo=0.0):
        """saia, aba de casaco ou tabardo: a0..a1 é o pedaço da volta que ela cobre"""
        cheia = a1 - a0 > TAU - .01
        cols = cols or max(int((a1 - a0) / TAU * (132 if matelasse else 80)), 9)
        linhas = linhas or max(int((y0 - y1) / .034), 6)
        a = np.arange(cols) * TAU / cols + a0 if cheia else np.linspace(a0, a1, cols)
        q = np.linspace(0, 1, linhas)[:, None]
        y = y0 + (y1 - y0) * q
        if ponta:
            mid = np.abs(a - (a0 + a1) / 2) / ((a1 - a0) / 2)
            y = y - ponta * (1 - mid[None, :]) * q
        if rasgo:                                      # barra esfarrapada
            j = np.arange(cols)
            tira = np.abs(((j * .37 + fase) % 1) - .5) * 2 * (.45 + .55 * np.abs(np.sin(j * 1.9 + fase * 7)))
            y = y + rasgo * tira[None, :] * q ** 4
        y = y * np.ones((1, cols))
        a = a[None, :] * np.ones((linhas, 1))
        drop = np.clip((y0 - y) / .80, 0, 1.3)
        if abre:                                       # as bordas da abertura correm para os lados
            side = np.clip(1 - np.minimum(a - a0, a1 - a) / .9, 0, 1)
            a = a + np.where(a - a0 < a1 - a, 1, -1) * side * abre * drop
        r, cz = self.b.tronco(np.maximum(y, .66), a)
        r9, _ = self.b.tronco(.93, a)
        hipped = np.where(y < .93, np.maximum(r, r9), r)
        f = ridge(a * pregas / TAU + fase + .10 * np.sin(y * 9 + a * 2)) * .75 + ridge(a * pregas * 1.62 / TAU + .3 + .06 * np.sin(y * 13)) * .25
        amp = fundo * sm(drop * 2.6 + .05)
        R = hipped + folga + roda * drop ** .85 + amp * (f - .55)
        shade = np.clip(1 + (f - .62) * .75 * sm(drop * 3.2 + .1), .55, 1.10)
        if matelasse:                                  # gibão acolchoado: losangos costurados
            puff = np.abs(np.sin(a * matelasse / 2)) ** .5
            R = R + .008 * (puff - .5)
            shade = shade * (.66 + .42 * puff)
        G = np.stack([np.sin(a) * R, y, np.cos(a) * R + np.where(y < .93, self.b.tronco(.93, 0)[1], cz)], -1)
        C = np.broadcast_to(np.asarray(cor(y, a) if callable(cor) else cor, float), G.shape) * shade[..., None]
        if barra is not None:
            band = (y - y[-1:]) < larg_barra
            if not cheia:
                band = band | (np.minimum(a - a[:, :1], a[:, -1:] - a) * R < larg_barra * .8)
            C = np.where(band[..., None], np.asarray(barra) * shade[..., None], C)
        W, cl = peso_saia(self.b, y, a, solta)
        return self.grade(G, W, C, mat, cheia, esp=esp, cloth=cl)

    def capa(self, cor, forro=None, y0=1.43, y1=.20, larga=.36, mat="PanoTinto", barra=None, pregas=5.0, fundo=.026, longe=.055):
        linhas, cols = 34, 41
        q = np.linspace(0, 1, linhas)[:, None]
        u = np.linspace(-1, 1, cols)[None, :]
        y = (y0 + (y1 - y0) * q) * np.ones_like(u) - .035 * u ** 2 * (1 - q)
        X = (.205 + (larga - .205) * q ** .75)
        f = ridge(u * pregas / 2 + .5 + .10 * np.sin(q * 5 + u * 3)) * .7 + ridge(u * pregas * .83 + .1 + .05 * np.sin(q * 9)) * .3
        x = X * u
        zb = -.186 - .035 * bell(q, .10, .12) - .16 * q ** 1.1
        z = zb + .150 * np.abs(u) ** 2.4 * (1 - .35 * q) - fundo * (.35 + .9 * q) * (f - .5)
        aa = np.full(x.shape, math.pi)                  # nunca dentro das costas
        for _ in range(12):
            R_, cz = self.b.tronco(np.maximum(y, .86), aa)
            aa = math.pi - np.arcsin(np.clip(x / (R_ + longe), -.97, .97))
        R_, cz = self.b.tronco(np.maximum(y, .86), aa)
        costas = np.cos(aa) * (R_ + longe) + cz
        z = np.minimum(z, costas - .018 * (f - .5) * sm(q * 6))
        G = np.stack([x * np.ones_like(q), y, z * np.ones_like(x)], -1)
        shade = np.clip(1 + (f - .62) * .85, .50, 1.10) * (1 - .10 * q)
        C = np.asarray(cor) * shade[..., None]
        if barra is not None:
            C = np.where((((1 - q) * np.ones_like(u) < .035) | (1 - np.abs(u) * np.ones_like(q) < .055))[..., None], np.asarray(barra) * shade[..., None], C)
        W, cl = peso_capa(self.b, x, y)
        G, C = G[:, ::-1], C[:, ::-1]                  # vista de trás: vira para as normais saírem
        W = W[:, ::-1]
        cl = {k: v[:, ::-1] for k, v in cl.items()}
        return self.grade(G, W, C, mat, False, esp=.008, cloth=cl)

    def manto(self, cor, y0=1.47, y1=1.27, folga=.020, a0=0.0, a1=TAU, mat="Pano", barra=None, pregas=9, fundo=.010, larg_barra=.022, ponta=0.0, sobe=0.0, abre=.02, pele=.060):
        """gola larga ou mantelete por cima dos ombros"""
        cheia = a1 - a0 > TAU - .01
        cols = max(int((a1 - a0) / TAU * 80), 9)
        linhas = max(int((y0 - y1) / .016) + 2, 6)
        a = np.arange(cols) * TAU / cols + a0 if cheia else np.linspace(a0, a1, cols)
        q = np.linspace(0, 1, linhas)[:, None]
        y = y0 + (y1 - y0) * q - ponta * q * np.clip(1 - np.abs(np.angle(np.exp(1j * (a - 0)))) / .7, 0, 1)[None, :]
        a = a[None, :] * np.ones((linhas, 1))
        f = ridge(a * pregas / TAU + .06 * np.sin(y * 30))
        G = self.no_ombro(y, a, folga + abre * q ** 2 + fundo * sm(q * 2) * (f - .5))
        G[..., 1] += .012 * (1 - q) + sobe * (1 - q) ** 3
        G = self.afasta(G, pele)
        # cresce para fora ao descer (nunca volta para dentro do braço)
        shade = np.clip(1 + (f - .6) * .55 * sm(q * 2), .62, 1.08)
        C = np.broadcast_to(np.asarray(cor, float), G.shape) * shade[..., None]
        if barra is not None:
            C = np.where(((y - y[-1:]) < larg_barra)[..., None], np.asarray(barra) * shade[..., None], C)
        W = self.b.pesos(G.reshape(-1, 3), (TORSO, NECK, ARM), 24)
        ch = self.b.osso(len(W), chest=1)
        W = W * .78 + ch * .22
        return self.grade(G, W, C, mat, cheia, esp=.008)

    def afasta(self, G, d):
        """empurra a superfície para fora até ficar a d metros da pele (o ombro é quase deitado: folga de lado não basta)"""
        forma = G.shape
        for _ in range(3):
            P = G.reshape(-1, 3)
            sel = np.flatnonzero(np.isin(self.b.reg, (TORSO, NECK, ARM)))
            _, i = cKDTree(self.b.P[sel]).query(P, 5)
            n = self.b.N[sel][i].mean(1)
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            falta = np.maximum(d - ((P - self.b.P[sel][i].mean(1)) * n).sum(1), 0).reshape(forma[:2])
            falta = np.maximum(falta, gaussian_filter1d(gaussian_filter1d(falta, 1.2, axis=0), 1.5, axis=1, mode="wrap"))
            G = G + n.reshape(forma) * falta[..., None]
        return G

    def faixa(self, stops, larg, cor, mat="Couro", folga=.026, esp=.006, friso=None, passos=46):
        """tira que corre pela superfície do tronco: stops = [(altura, ângulo)...]"""
        st = np.array(stops, float)
        k = np.linspace(0, len(st) - 1, passos)
        from scipy.interpolate import PchipInterpolator
        yy, aa = (PchipInterpolator(np.arange(len(st)), st[:, i])(k) for i in (0, 1))
        P = self.no_tronco(yy, aa, folga)
        P[:, 1] += .016 * sm((yy - 1.38) / .05)
        N = np.stack([np.sin(aa), .9 * sm((yy - 1.36) / .08), np.cos(aa)], 1)
        T = np.gradient(P, axis=0)
        T /= np.linalg.norm(T, axis=1, keepdims=True)
        N -= T * (N * T).sum(1, keepdims=True)
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        S = np.cross(N, T)
        u = np.linspace(-1, 1, 7)
        G = P[:, None] + S[:, None] * (u * larg / 2)[None, :, None] + N[:, None] * (.004 * (1 - u ** 2))[None, :, None]
        # a tira assenta no corpo também nas beiradas
        C = np.broadcast_to(np.asarray(cor, float), G.shape).copy()
        if friso is not None:
            C[:, [0, 1, 5, 6]] = friso
        W = self.b.pesos(P, (TORSO, PELVIS, NECK), 24)[:, None] * np.ones((1, 7, 1))
        p = self.grade(G, W, C, mat, False, esp=esp)
        n = normals(p.V, p.T)[:passos * 7].reshape(passos, 7, 3)
        if (n[:, 3] * N).sum() < 0:
            self.pecas.pop()
            p = self.grade(G, W, C, mat, False, esp=esp, vira=True)
        return p

    def cinto(self, cor, fivela="#d9b25a", y=1.012, alt=.034, folga=.034, mat="Couro", redonda=False, tam=1.0):
        q = np.linspace(-1, 1, 7)[:, None]
        a = (np.arange(64) * TAU / 64)[None, :]
        G = self.no_tronco(y - q * alt * np.ones_like(a), a, folga + .005 * (1 - q ** 2))
        C = np.asarray(cor) * (np.where(np.abs(q) > .62, .72, 1.0) * np.ones_like(a))[..., None]
        self.grade(G, self._hips(7, 64), C, mat, esp=.010, vinco=50)
        c = self.no_tronco(y, 0.0, folga + .008)
        if fivela is not None:
            g = col(fivela)
            w = self.b.osso(1, hips=1)
            h, l = alt * 1.12 * tam, alt * 1.25 * tam
            if redonda:
                th = np.linspace(0, TAU, 25)
                self.tubo(c + np.stack([np.cos(th) * h, np.sin(th) * h, 0 * th], 1), .008, w, g, "Metal", seg=8, tampa=False)
                self.bola(c, (h * .45, h * .45, .010), w, g, "Metal")
            else:
                pts = np.array([(-l, h), (l, h), (l, -h), (-l, -h), (-l, h)])
                for i in range(4):
                    self.tubo([c + [*pts[i], .002], c + [*pts[i + 1], .002]], .0080 * tam, w, g, "Metal", seg=8)
                self.tubo([c + [-l, 0, .008], c + [l * .85, 0, .010]], .0058 * tam, w, g, "Metal", seg=6)

    def _hips(self, r, c, **bones):
        return np.broadcast_to(self.b.osso(1, **(bones or {"hips": 1}))[0], (r, c, len(self.b.bones)))

    def bolsa(self, a, cor, y=.955, tam=(.050, .056, .032), botao="#d9b25a", folga=.036):
        c = self.no_tronco(y, a, folga + tam[2])
        n = np.array([math.sin(a), 0, math.cos(a)])
        B = np.stack([np.array([n[2], 0, -n[0]]), [0, 1, 0], n], 1)
        w = self.b.osso(1, hips=1)
        self.caixa(c, tam, w, np.asarray(cor), "Couro", B, .5)
        self.caixa(c + [0, tam[1] * .45, 0] + n * .005, (tam[0] * 1.06, tam[1] * .62, tam[2] * 1.05), w, np.asarray(cor) * .66, "Couro", B, .5)
        self.bola(c + n * (tam[2] + .010) + [0, -tam[1] * .02, 0], .009, w, col(botao), "Metal", 8, 6)

    # -------------------------------------------------------- armadura
    def bracadeira(self, t0, t1, cor, mat="Metal", folga=.014, abre0=.012, abre1=.0, nervura=.006, parte="lowerarm", friso=None, rigido=True, cols=24, linhas=9, vinco=48):
        """tubo com volume em volta do antebraço (ou braço, coxa, canela)"""
        nx = {"lowerarm": ("hand", (FORE, HAND)), "upperarm": ("lowerarm", (ARM, FORE)), "upperleg": ("lowerleg", (THIGH, CALF)), "lowerleg": ("foot", (CALF, FOOT))}[parte]
        for s in "lr":
            f = self.membro(parte + "." + s, nx[0] + "." + s, nx[1], t0, t1, linhas)
            q = np.linspace(0, 1, linhas)[:, None]
            a = (np.arange(cols) * TAU / cols)[None, :]
            out = math.pi / 2 * (1 if s == "l" else -1) if parte in ("lowerarm", "upperarm") else 0.0
            keel = nervura * np.exp(-(np.angle(np.exp(1j * (a - out))) / .22) ** 2)
            e = folga + abre0 * (1 - q) ** 2 + abre1 * q ** 2 + .005 * np.sin(q * math.pi) + keel
            t = t0 + (t1 - t0) * q
            C = np.broadcast_to(np.asarray(cor, float), (linhas, cols, 3)).copy()
            if friso is not None:
                C[[0, -1]] = friso
            if rigido:
                W = np.broadcast_to(self.b.osso(1, **{parte + "_" + s: 1})[0], (linhas, cols, len(self.b.bones)))
            else:
                W = self.b.pesos(f(t, a, e).reshape(-1, 3), nx[1], 12).reshape(linhas, cols, -1)
            self.grade(f(t, a, e), W, C, mat, esp=.008, vinco=vinco)
            if friso is not None:
                for i in (0, linhas - 1):
                    ring = f(np.full(cols + 1, t[i, 0]), np.linspace(0, TAU, cols + 1), np.append(e[i] if e.shape[1] > 1 else np.full(cols, e[i, 0]), (e[i][0])) + .002)
                    self.tubo(ring, .0062, self.b.osso(1, **{parte + "_" + s: 1}), friso, "Metal", seg=6, tampa=False)

    def copa(self, osso, cor, r=.060, mat="Metal", frente=(0, 0, 1.0), asa=True, sobe=0.0):
        """joelheira ou cotoveleira: concha com bico e aba"""
        for s, sg in (("l", 1), ("r", -1)):
            c = self.b.at[osso + "." + s] + [0, sobe, 0]
            if osso == "lowerarm":                     # o osso sai pela frente do cotovelo: centra na carne
                Q = self.b.S[np.isin(self.b.Sreg, (ARM, FORE)) & (self.b.S[:, 0] * sg > 0) & (np.abs(self.b.S[:, 1] - c[1]) < .03)]
                c = np.array([(Q[:, 0].max() + Q[:, 0].min()) / 2, c[1], (Q[:, 2].max() + Q[:, 2].min()) / 2])
            d = np.array(frente, float) * [sg, 1, 1]
            d /= np.linalg.norm(d)
            up = np.array([0, 1.0, 0]) - d * d[1]
            up /= np.linalg.norm(up)
            sd = np.cross(up, d)
            th = np.linspace(.03, 1.30, 8)[:, None]
            a = (np.arange(22) * TAU / 22)[None, :]
            R = r * (1 + .10 * np.cos(2 * a) + .16 * np.exp(-(th / .30) ** 2))
            loc = np.stack([np.sin(th) * np.sin(a) * R, np.sin(th) * np.cos(a) * R * 1.12, np.cos(th) * R * np.ones_like(a)], -1)
            G = c + loc[..., :1] * sd + loc[..., 1:2] * up + loc[..., 2:] * d
            low = "lowerarm" if osso == "lowerarm" else "lowerleg"
            hi = "upperarm" if osso == "lowerarm" else "upperleg"
            W = np.broadcast_to(self.b.osso(1, **{low + "_" + s: .5, hi + "_" + s: .5})[0], (8, 22, len(self.b.bones)))
            p = self.grade(G, W, cor, mat, esp=.007, vinco=45)
            self._confere(p, c)

    def _confere(self, p, c):
        n = np.cross(p.V[p.T[:, 1]] - p.V[p.T[:, 0]], p.V[p.T[:, 2]] - p.V[p.T[:, 0]])
        m = len(p.T) // 3
        if ((p.V[p.T[:m]].mean(1) - c) * n[:m]).sum() < 0:
            # refaz a espessura pelo lado certo
            h = len(p.V) // 2
            p.V[h:] = p.V[:h] + (p.V[:h] - p.V[h:])
            p.T = p.T[:, ::-1]

    def ombreira(self, cor, friso="#d9b25a", laminas=3, r=.122, mat="Metal", largo=1.35, rebites=True, sobe=.0, fora=0.0, crista=0.0, fim=2.45, comeco=-.42, lados="lr", dentes=0.0):
        """lâminas sobrepostas em volta do ombro; cada uma presa inteira ao ombro/braço"""
        fr = col(friso) if isinstance(friso, str) else friso
        cor = np.asarray(cor, float)
        for s, sg in (("l", 1), ("r", -1)):
            if s not in lados:
                continue
            c = self.b.at["upperarm.l"] + [.010 + fora, -.012 + sobe, -.008]
            edges = np.linspace(comeco, fim, laminas + 1)
            edges[1:-1] += .22 * (1 - np.arange(1, laminas) / laminas)
            for i in range(laminas):
                p0, p1 = edges[i] - (.16 if i else 0), edges[i + 1]
                q = np.linspace(0, 1, 9)[:, None]
                ph = p0 + (p1 - p0) * q
                w = largo * (1 - .10 * i)
                psi = np.linspace(-w, w, 21)[None, :]
                if dentes:                             # barra em pontas
                    ph = ph + dentes * (bell(psi, 0, .20) + .8 * bell(np.abs(psi), .72 * w, .18)) * q ** 1.5
                R = r * (1 - .035 * i) * (1 + .13 * q ** 2.2) + crista * bell(psi, 0, .16) * np.sin(np.clip(q, 0, 1) * math.pi / 2)
                R = R + .004 * bell(np.abs(psi), w, .10)
                px, py = np.sin(ph), np.cos(ph)
                G = np.stack([c[0] + sg * 0 + R * np.cos(psi) * px, c[1] + R * np.cos(psi) * py, c[2] + R * 1.02 * np.sin(psi) * np.ones_like(ph)], -1)
                G[..., 0] *= sg
                mix = (.40, .68, .88, .95)[min(i, 3)]
                bw = {"upperarm_" + s: mix, "shoulder_" + s: (1 - mix) * .7, "chest": (1 - mix) * .3}
                W = np.broadcast_to(self.b.osso(1, **bw)[0], (9, 21, len(self.b.bones)))
                C = np.broadcast_to(cor * (1 - .05 * i), (9, 21, 3))
                g = self.grade(G, W, C, mat, False, esp=.009, vinco=44)
                self._confere(g, c * [sg, 1, 1])
                if fr is not None:
                    rim = np.concatenate([G[2:, 0], G[-1, 1:-1], G[2:, -1][::-1]])
                    self.tubo(rim, .0068, self.b.osso(1, **bw), fr, "Metal", seg=7)
                if rebites and i < laminas - 0:
                    for k in (4, 16):
                        n = G[6, k] - c * [sg, 1, 1]
                        self.bola(G[6, k] + n / np.linalg.norm(n) * .002, .0080, self.b.osso(1, **bw), fr if fr is not None else cor * 1.3, "Metal", 8, 5)

    def couraca(self, cor, y0=1.440, y1=1.02, folga=.026, quilha=.016, peito=.016, mat="Metal", friso=None, abdomen=True):
        linhas, cols = 26, 64
        q = np.linspace(0, 1, linhas)[:, None]
        a = (np.arange(cols) * TAU / cols)[None, :]
        A = np.angle(np.exp(1j * a))
        y = y0 + (y1 - y0) * q - .030 * np.exp(-(A / .55) ** 2) * (1 - q) ** 4
        e = folga + quilha * np.exp(-(A / .13) ** 2) * sm(q * 5) + peito * bell(y, 1.27, .075) * np.exp(-((np.abs(A) - .55) / .5) ** 2)
        e = e + .012 * bell(y, 1.31, .07) * np.exp(-((np.abs(A) - 2.55) / .4) ** 2)          # omoplatas
        cut = 0
        if abdomen:                                    # vinco entre o peito e a barriga, e as lâminas da barriga
            line = 1.185 + .030 * np.cos(A * 1.0) * (np.abs(A) < 1.7)
            e = e - .010 * bell(y, line, .012)
            for yy in (1.125, 1.075):
                e = e - .006 * bell(y, yy + .012 * np.cos(A), .009)
        G = self.no_tronco(y, a * np.ones_like(q), e)
        sh = np.clip(1 + (e - folga) * 9, .70, 1.12)
        k = sm((1.16 - y) / .14)
        W = np.zeros((linhas, cols, len(self.b.bones)))
        W[..., self.b.bones.index("chest")] = 1 - k
        W[..., self.b.bones.index("spine")] = k
        self.grade(G, W, np.asarray(cor) * sh[..., None], mat, esp=.012, vinco=46)
        if friso is not None:
            rim = np.vstack([G[0], G[0, :1]])
            self.tubo(rim, .0075, self.b.osso(1, chest=1), friso, "Metal", seg=7, tampa=False)

    def gorjal(self, cor, y0=1.505, y1=1.40, mat="Metal", friso=None):
        q = np.linspace(0, 1, 8)[:, None]
        a = (np.arange(40) * TAU / 40)[None, :]
        A = np.angle(np.exp(1j * a))
        rx = .098 + .085 * q ** 1.7
        rz = .096 + .055 * q ** 1.7
        y = y0 + (y1 - y0) * q - .018 * np.cos(A) * (.4 + q)
        G = np.stack([np.sin(a) * rx, y, np.cos(a) * rz - .055 + .012 * q * np.cos(A)], -1)
        self.grade(G, self._hips(8, 40, chest=.8, neck=.2), cor, mat, esp=.008, vinco=50)
        if friso is not None:
            self.tubo(np.vstack([G[0], G[0, :1]]), .0065, self.b.osso(1, chest=.8, neck=.2), friso, "Metal", seg=7, tampa=False)

    def escarcela(self, cor, friso=None, centros=(-1.05, 1.05), meia=.42, y0=1.0, y1=.72, laminas=3, folga=.040, abre=.075, mat="Metal", bico=.020):
        """lâminas do quadril, presas metade ao quadril e metade à coxa (cada lâmina inteira)"""
        for c in centros:
            for i in range(laminas):
                t0, t1 = i / laminas, (i + 1) / laminas
                q = np.linspace(0, 1, 6)[:, None]
                y = y0 + (y1 - y0) * (t0 - .05 * (i > 0) + (t1 - t0 + .05 * (i > 0)) * q)
                a = np.linspace(c - meia * (1 - .10 * i), c + meia * (1 - .10 * i), 13)[None, :]
                u = (a - c) / meia
                y = y - bico * (1 - np.abs(u) ** 1.5) * q
                e = folga + abre * (t0 + (t1 - t0) * q) + .006 * q - .010 * u ** 2 - .009 * i      # a de cima cobre a de baixo
                G = self.no_tronco(np.maximum(y, .9), a * np.ones_like(y), e)
                G[..., 1] = y
                leg = "upperleg_" + ("l" if math.sin(c) > 0 else "r")
                m = (.15, .38, .60, .7)[min(i, 3)] if abs(math.sin(c)) > .3 else 0
                W = np.broadcast_to(self.b.osso(1, **{"hips": 1 - m, leg: m})[0], (6, 13, len(self.b.bones)))
                self.grade(G, W, np.asarray(cor) * (1 - .05 * i), mat, False, esp=.008, vinco=46)
                if friso is not None:
                    self.tubo(G[-1], .0060, W[0, :1], friso, "Metal", seg=6)

    # -------------------------------------------------------- cabeça
    def torno(self, perfil, cor, mat="Pano", c=(0, 0, -.030), prof=1.08, osso="head", cols=40, a0=0.0, a1=TAU, esp=.008, vinco=62, mexe=None, dentro=True, liso=4):
        """superfície de revolução alisada: perfil [(raio, altura)] de cima para baixo"""
        p = np.array(perfil, float)
        if liso:
            from scipy.interpolate import PchipInterpolator
            s = np.append(0, np.cumsum(np.maximum(np.linalg.norm(np.diff(p, axis=0), axis=1), 1e-4)))
            k = np.linspace(0, s[-1], (len(p) - 1) * liso + 1)
            p = np.stack([PchipInterpolator(s, p[:, i])(k) for i in (0, 1)], 1)
        cheia = a1 - a0 > TAU - .01
        a = np.arange(cols) * TAU / cols + a0 if cheia else np.linspace(a0, a1, cols)
        G = np.stack([np.sin(a)[None] * p[:, :1] + c[0], np.repeat(p[:, 1:], cols, 1) + c[1], np.cos(a)[None] * p[:, :1] * prof + c[2]], -1)
        if mexe is not None:
            G = mexe(G, a[None] * np.ones((len(p), 1)), np.linspace(0, 1, len(p))[:, None])
        C = cor(G, a) if callable(cor) else np.broadcast_to(np.asarray(cor, float), G.shape)
        W = np.broadcast_to(self.b.osso(1, **({osso: 1} if isinstance(osso, str) else osso))[0], (len(p), cols, len(self.b.bones)))
        return self.grade(G, W, C, mat, cheia, esp=esp, vinco=vinco, dentro=dentro), G

    # -------------------------------------------------------- viés e manga solta
    def vies(self, cor, r=.0085, mat="Pano", lados=True, barra=True, topo=False, seg=6, recuo=0):
        """viés costurado na beirada da última superfície em grade: mesmos pesos, mesmo balanço"""
        G, W, cl, fecha = self.ult
        n, c = G.shape[:2]
        if fecha:
            linhas = ([[(n - 1 - recuo, j % c) for j in range(c + 1)]] if barra else []) + ([[(recuo, j % c) for j in range(c + 1)]] if topo else [])
        else:
            e, d = [(i, 0) for i in range(n)], [(i, c - 1) for i in range(n)]
            h = [(n - 1, j) for j in range(1, c - 1)]
            linhas = [e + h + d[::-1]] if lados and barra else ([e, d] if lados else [[(n - 1, j) for j in range(c)]])
            if topo:
                linhas.append([(0, j) for j in range(c)])
        for idx in linhas:
            I, J = np.array(idx).T
            t = self.tubo(G[I, J], r, self.b.osso(1, hips=1), cor, mat, seg=seg, tampa=False)
            q = np.repeat(np.arange(len(idx)), seg)
            t.W = W[I[q], J[q]]
            t.cloth = {k: v[I[q], J[q]] for k, v in cl.items()}

    def manga_solta(self, cor, mat="PanoTinto", t0=.02, t1=.92, e0=.034, e1=.10, cai=.05, pregas=7, viés=None, curva=1.6, linhas=16, cols=36, regs=(FORE, HAND)):
        """manga de baixo em volta do antebraço: canhão (e1 pequeno) ou boca de sino"""
        for s in "lr":
            f = self.membro("lowerarm." + s, "hand." + s, regs, 0, 1, 0)
            q = np.linspace(0, 1, linhas)[:, None]
            a = (np.arange(cols) * TAU / cols)[None, :]
            d = ridge(a * pregas / TAU + .1 * np.sin(q * 4)) - .5
            baixo = (.5 - .5 * np.cos(a))              # lado de trás/baixo do braço
            e = e0 + (e1 - e0) * q ** curva + d * .16 * (e1 - e0) * q + .004 * np.sin(q * math.pi)
            G = f(t0 + (t1 - t0) * q + cai * .6 * baixo * q ** 2, a, e)
            G[..., 1] -= cai * .5 * baixo * q ** 2
            G[..., 2] -= cai * baixo * q ** 1.6
            W0 = self.b.pesos(G.reshape(-1, 3), (ARM, FORE), 16).reshape(linhas, cols, -1)
            W1 = self.b.osso(1, **{"lowerarm_" + s: 1})[0]
            k = sm(q * 3)[..., None]
            sh = np.clip(1 + d * .5 * sm(q * 2), .62, 1.08)
            self.grade(G, W0 * (1 - k) + W1 * k, np.asarray(cor) * sh[..., None], mat, esp=.008)
            if viés is not None:
                self.vies(viés, .009)
