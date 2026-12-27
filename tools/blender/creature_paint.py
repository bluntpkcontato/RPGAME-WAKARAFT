"""Pinta um bichinho com as cores da folha (projeção da vista principal + espelho).

    blender -b --factory-startup -P tools/blender/creature_paint.py -- umbralisk

Entra <nome>_limpo.npz (creature_prep.py), sai docs/art/creatures/<nome>_pintado.glb.
A vista da folha é a mesma pose do modelo: marcos (ponto do modelo -> pixel da folha) dão a
câmera; o resto do erro é corrigido por uma deformação suave.
"""
import bpy, math, sys, pathlib, time
import numpy as np
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = pathlib.Path(__file__).resolve().parents[2]
DIR = ROOT / "docs/art/creatures"
SIZE = 1024
# marcos: (x, z) na vista crua de frente em pixels do painel 0 (centro 357.8, 622.2 px = maior lado) -> pixel da folha x3 a partir de `crop`
SPEC = {
    "umbralisk": dict(crop=(385, 525), marks=[
        ((48, 350), (50, 365)), ((206, 80), (266, 60)), ((322, 107), (368, 93)), ((410, 165), (474, 172)),
        ((452, 270), (502, 270)), ((610, 234), (616, 213)), ((545, 256), (571, 264)), ((640, 440), (678, 455)),
        ((285, 618), (345, 676)), ((90, 612), (85, 660)), ((540, 612), (600, 658)), ((73, 150), (116, 122)),
        ((225, 133), (268, 150)), ((332, 248), (390, 283)), ((365, 413), (418, 452))],
        body=(.35, .235, .43), glow=(.60, .24, .95),
        # contornos de lado (y, z) que são sempre acesos: pontas da juba e chama da cauda
        lit=[[(.42, 1.36), (.28, 1.68), (.24, 1.82), (.02, 2.08), (-.50, 2.2), (-.84, 1.84), (-.72, 1.66), (-.46, 1.60), (-.30, 1.46), (.08, 1.26)],
             [(1.6, 1.05), (1.35, 1.65), (1.2, 1.2), (1.05, 1.04), (.82, .80), (1.05, .45), (1.5, .60)]],
        diamond=(1.40, .15, .065)),
    # direct: pinta cada lado com o que a folha mostra dele (pose torta); sem isso, um lado copia o outro
    "vulpixor": dict(crop=(12, 42), marks=[
        ((78, 48), (132, 113)), ((288, 47), (300, 72)), ((85, 305), (48, 318)), ((327, 218), (338, 260)), ((308, 287), (322, 335)),
        ((455, 130), (450, 187)), ((335, 200), (400, 232)), ((648, 265), (680, 365)), ((655, 397), (675, 513)),
        ((62, 660), (80, 697)), ((205, 662), (205, 708)), ((425, 650), (445, 697)), ((280, 645), (345, 680)), ((320, 322), (340, 378))]),
    "aeralon": dict(crop=(384, 42), direct=True, marks=[
        ((70, 73), (32, 75)), ((150, 70), (155, 95)), ((48, 178), (0, 190)), ((57, 270), (17, 298)), ((93, 353), (95, 400)),
        ((155, 410), (163, 440)), ((220, 438), (240, 458)), ((607, 115), (615, 98)), ((665, 100), (693, 75)), ((665, 203), (710, 173)),
        ((647, 292), (690, 273)), ((602, 362), (633, 367)), ((352, 198), (338, 202)), ((425, 190), (410, 165)), ((470, 222), (470, 208)),
        ((478, 328), (500, 342)), ((347, 273), (338, 282)), ((50, 617), (38, 662)), ((117, 525), (113, 567)), ((158, 627), (133, 677)),
        ((262, 627), (255, 688)), ((312, 640), (310, 695)), ((353, 642), (360, 690)), ((395, 630), (402, 672)), ((445, 630), (475, 690)),
        ((485, 625), (520, 682)), ((300, 243), (283, 240)), ((503, 232), (510, 222))]),
    "terragorn": dict(crop=(765, 42), direct=True, marks=[
        ((365, 72), (383, 100)), ((428, 133), (455, 155)), ((228, 157), (253, 160)), ((197, 213), (220, 212)), ((478, 167), (510, 200)),
        ((587, 285), (615, 305)), ((428, 375), (455, 383)), ((48, 500), (37, 497)), ((120, 640), (155, 628)), ((270, 548), (240, 560)),
        ((665, 515), (703, 513)), ((605, 353), (635, 393)), ((555, 612), (640, 615)), ((210, 637), (193, 690)), ((333, 635), (345, 693)),
        ((402, 632), (405, 677)), ((543, 632), (565, 682)), ((375, 530), (410, 545)), ((315, 460), (310, 480)), ((458, 460), (487, 482))]),
    "aquorim": dict(crop=(1165, 60), marks=[
        ((193, 117), (163, 155)), ((507, 48), (430, 85)), ((465, 140), (440, 208)), ((82, 270), (57, 312)), ((130, 413), (75, 430)),
        ((115, 663), (35, 632)), ((515, 645), (520, 655)), ((377, 627), (272, 612)), ((635, 425), (690, 480)), ((440, 390), (430, 435))]),
    "lumira": dict(crop=(18, 515), direct=True, marks=[
        ((315, 47), (267, 47)), ((577, 67), (517, 95)), ((190, 150), (127, 157)), ((365, 120), (322, 145)), ((142, 320), (50, 370)),
        ((262, 200), (183, 213)), ((348, 340), (273, 375)), ((333, 370), (245, 408)), ((395, 383), (347, 418)), ((508, 353), (462, 362)),
        ((545, 435), (523, 437)), ((147, 500), (92, 520)), ((127, 655), (82, 697)), ((217, 655), (163, 705)), ((380, 655), (350, 697)),
        ((460, 588), (420, 625)), ((240, 310), (140, 342))]),
    "floragon": dict(crop=(772, 515), direct=True, marks=[
        ((200, 48), (130, 62)), ((265, 70), (220, 62)), ((160, 197), (100, 165)), ((375, 105), (338, 113)), ((460, 60), (415, 67)),
        ((518, 65), (480, 45)), ((475, 122), (478, 155)), ((570, 125), (580, 125)), ((592, 180), (625, 208)), ((338, 203), (327, 243)),
        ((350, 290), (345, 320)), ((565, 263), (577, 300)), ((458, 150), (453, 175)), ((80, 555), (32, 590)), ((217, 310), (145, 355)),
        ((125, 415), (63, 458)), ((180, 553), (130, 580)), ((340, 370), (290, 415)), ((203, 648), (177, 697)), ((375, 648), (335, 688)),
        ((425, 648), (435, 705)), ((535, 648), (545, 697)), ((548, 395), (547, 430))]),
    "voltzir": dict(crop=(1165, 525), marks=[
        ((328, 48), (272, 128)), ((443, 48), (383, 147)), ((515, 183), (403, 255)), ((455, 292), (363, 327)), ((73, 238), (55, 320)),
        ((105, 282), (90, 355)), ((110, 648), (77, 658)), ((320, 648), (285, 670)), ((345, 535), (350, 535)), ((265, 320), (183, 335)),
        ((455, 648), (525, 655))]),
}


def tint(rgb, lum, mid=.5, k=.5):
    """Cor chapada que guarda o claro-escuro das facetas da folha."""
    return np.array(rgb) * (1 + np.clip((lum - mid) / mid, -.5, .5) * k)[:, None]


# caixa da cabeça (y até, z de, z até, |x|): o rosto se espelha pelo eixo da própria cabeça
HEAD = {"vulpixor": (-.42, 1.22, 1.85, .45), "aeralon": (-.15, 1.22, 2.1, .4), "lumira": (-.05, 1.12, 1.62, .45),
        "floragon": (-.36, 1.55, 2.08, .33), "voltzir": (-.42, 1.26, 1.95, .5)}


def head_plane(co, box):
    """Giro e desvio (em volta de z) do plano que melhor espelha a cabeça."""
    y1, z0, z1, xm = box
    q = co[(co[:, 1] < y1) & (co[:, 2] > z0) & (co[:, 2] < z1) & (np.abs(co[:, 0]) < xm)]
    kd = KDTree(len(q))
    for i, c in enumerate(q):
        kd.insert(c, i)
    kd.balance()
    mid, best = q.mean(0), None
    for span, step in ((9, .05), (4, .015), (4, .005)):
        ang0, dx0 = (best[1], best[2]) if best else (0., 0.)
        for i in range(-span, span + 1):
            for j in range(-span, span + 1):
                ang, dx = ang0 + i * step, dx0 + j * step * .5
                n = np.array([math.cos(ang), math.sin(ang), 0])
                c = mid + n * dx
                r = q[::5] - 2 * ((q[::5] - c) @ n)[:, None] * n
                d = np.sort([kd.find(x)[2] for x in r])
                e = d[:int(len(d) * .8)].mean()
                if best is None or e < best[0]:
                    best = (e, ang, dx, n, c)
    print("## cabeça virada %.1f graus, erro %.4f" % (math.degrees(best[1]), best[0]))
    return best[3], best[4]


def zones(name, p, nn, col, lum):
    """Retoques por região, em metros (x, y, z), com o bicho olhando para -Y."""
    x, y, z = p.T
    ax = np.abs(x)
    r, g, b = col.T
    out = col.copy()

    def put(where, rgb, mid=.5, k=.5):
        out[where] = tint(rgb, lum[where], mid, k)

    if name == "vulpixor":
        red, white, gold = (.83, .22, .16), (.87, .79, .79), (.95, .70, .16)
        put((y > -.50) & (y < .1) & (z > 1.0) & (lum < .24) & (r - b < .12), red, .22, .3)          # nuca
        put((z < .92) & (y > .0) & (y < .62) & (r > b * 1.5) & (z > .30), white, .4, .4)            # coxa
        put((y < -.50) & (y > -.88) & (z > 1.50) & (z < 1.80) & (ax < .13) & (nn[:, 1] < .2), white, .6, .3)
        plate = (y < -.48) & (ax < .27) & (z > .42) & (z < 1.10) & (nn[:, 1] < -.1)
        put(plate, (.62, .13, .12), .45, .5)
        put(plate & (ax / .135 + np.abs(z - .83) / .23 < 1), gold, .5, .5)
        put(plate & (ax / .06 + np.abs(z - .87) / .11 < 1), (1., .86, .38), .5, .3)
    elif name == "aeralon":
        blue, cream, gold = (.17, .35, .77), (.86, .77, .76), (.96, .68, .14)
        yel = (r > b * 1.35) & (r > .3)
        put((yel | (lum < .2)) & (((y > .33) & (z > .1)) | ((ax < .17) & (z > .2) & (y > -.2))), blue, .45, .4)
        far = np.hypot(np.maximum(y - .2, 0), x)
        put((y > .25) & (z < .75) & (far > 1.0 + .10 * np.sin(x * 22)), cream, .5, .3)              # pontas da cauda
        put((y < -.60) & (z < 1.60) & (z > 1.25), gold, .6, .4)                                     # bico
        put((y < -.60) & (z < 1.47 - (y + .60) * -.1) & (z > 1.25) & (nn[:, 2] < -.5), (.80, .50, .10), .6, .3)
    elif name == "terragorn":
        back = nn[:, 1] > -.05
        moss = g > r * .99
        put(back & moss, (.58, .68, .16), .5, .35)
        put(back & ~moss, (.66, .47, .36), .42, .45)
    elif name == "aquorim":
        purple, tan, sky, blue, belly = (.33, .25, .47), (.88, .72, .60), (.30, .72, .84), (.16, .45, .72), (.76, .54, .30)
        low, top = .80 - .28 * y, .985 - .22 * y
        rear = y > .12
        put(rear & (z > top), purple, .4, .5)
        put(rear & (z <= top) & (z > low - .03) & (nn[:, 2] > -.6), tan, .6, .3)
        put(rear & (z <= low - .03), blue, .4, .5)
        put(rear & (z <= low - .03) & (z < .26 + .05 * np.sin(x * 40)) & (z < .3), sky, .55, .4)
        put(rear & (z < low + .02) & (nn[:, 2] < -.6) & (z > .45), (.45, .33, .26), .4, .4)
        put(rear & (ax < .12) & (z < .60) & (z > .26) & (y < .62), belly, .4, .4)
        fin = (y > .33) & (z > 1.49 + .04 * np.sin(y * 30)) & (ax < .24)
        horn = (np.hypot(x - .03, z - 1.10) < .17) & (y > .86)
        side = (ax > .37) & (y > -.06) & (y < .32) & (z > 1.20) & (z < 1.7)
        put(fin | horn | side, blue, .45, .5)
        tip = (fin & (z > 1.62)) | (horn & (y > 1.05)) | (side & (z > 1.42))
        put(tip, sky, .55, .4)
        put((lum < .17) & (y < .12) & (z < 1.0) & (y > -.35), blue, .2, .3)
    elif name == "lumira":
        put((z > 1.55) & (ax < .16) & (y > -.45) & (lum < .62) & (y < .05), (.95, .78, .38), .55, .3)
        put((y > .3) & (y < .65) & (z > .25) & (z < .8) & (lum < .55), (.80, .68, .58), .45, .3)
    elif name == "floragon":
        skin, pink, wood = (.87, .73, .63), (.91, .47, .55), (.68, .42, .26)
        put((z < 1.08) & (y > .05) & (y < .46) & (g > r) & (ax > .06), skin, .3, .35)
        put((x > 1.02) & (z > 1.9), pink, .6, .4)
        put((x < -.55) & (z > 1.85), pink, .6, .4)
        put((z > 2.42), pink, .6, .4)
        put((z < .09), wood, .5, .4)
    elif name == "voltzir":
        gold, dark = (.95, .72, .20), (.33, .26, .27)
        put((y > .62) & (z > .42), gold, .55, .5)                                                   # cauda curta
        put((y > .98) & (z < .95) | ((y > .75) & (y < .9) & (z > .55) & (z < .72)), dark, .4, .4)
    return out


def backdrop(img, crop):
    """Fundo da folha em volta do bicho (com 2 px de folga), para não vazar escuro nas bordas."""
    x0, y0 = max(crop[0] - 12, 0), max(crop[1] - 12, 0)
    cut = img[y0:y0 + 270, x0:x0 + 270]
    dark = (cut.max(2) < .23) & (cut.max(2) - cut.min(2) < .10)
    out = np.zeros(dark.shape, bool)
    out[[0, -1]] = dark[[0, -1]]
    out[:, [0, -1]] = dark[:, [0, -1]]
    while True:
        grow = out.copy()
        grow[1:] |= out[:-1]; grow[:-1] |= out[1:]; grow[:, 1:] |= out[:, :-1]; grow[:, :-1] |= out[:, 1:]
        grow &= dark
        if (grow == out).all():
            break
        out = grow
    for _ in range(2):
        g = out.copy()
        g[1:] |= out[:-1]; g[:-1] |= out[1:]; g[:, 1:] |= out[:, :-1]; g[:, :-1] |= out[:, 1:]
        out = g
    full = np.zeros(img.shape[:2], bool)
    full[y0:y0 + 270, x0:x0 + 270] = out
    return full


def main(name):
    t0 = time.time()
    s = SPEC[name]
    raw, d = np.load(DIR / f"{name}.npz"), np.load(DIR / f"{name}_limpo.npz")
    a, k, mid, z0 = float(d["rot"]), float(d["scale"]), d["mid"], float(d["z0"])
    R = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])

    def fwd(p):
        q = np.array(p, float)
        q[..., :2] = (q[..., :2] - mid) @ R.T
        q[..., 2] -= z0
        return q * k

    rv = raw["v"].astype(float)
    lo, hi = rv.min(0), rv.max(0)
    c, big = (lo + hi) / 2, (hi - lo).max()
    P, Q = [], []
    for (px, py), ref in s["marks"]:
        x, z = (px - 357.8) / 622.2 * big + c[0], (357.8 - py) / 622.2 * big + c[2]
        dist = np.hypot(rv[:, 0] - x, rv[:, 2] - z)
        near = np.where(dist < dist.min() + .0025)[0]
        P.append(fwd(rv[near[np.argmin(rv[near, 1])]]))
        Q.append(ref)
    P, Q = np.array(P), np.array(Q, float)
    A = np.c_[P, np.ones(len(P))]
    M, *_ = np.linalg.lstsq(A, Q, rcond=None)          # câmera afim
    res = Q - A @ M
    print("## erro da câmera (px da folha)", (np.linalg.norm(res, axis=1) / 3).round(1).tolist())
    pq = A @ M
    # sobra: deformação suave na imagem (gaussianas)
    sig = 110.
    G = np.exp(-((pq[:, None] - pq[None]) ** 2).sum(-1) / (2 * sig * sig))
    W = np.linalg.solve(G + .15 * np.eye(len(G)), res)

    def project(p):
        q = np.c_[p, np.ones(len(p))] @ M
        for i in range(0, len(q), 200000):
            b = q[i:i + 200000]
            b += np.exp(-((b[:, None] - pq[None]) ** 2).sum(-1) / (2 * sig * sig)) @ W
        return q / 3 + np.array(s["crop"])

    view = np.cross(M[:3, 0], M[:3, 1])
    view /= np.linalg.norm(view)
    cam_raw = fwd(np.array([[0, -1, 0.]])) - fwd(np.array([[0, 0, 0.]]))
    if view @ cam_raw[0] < 0:
        view = -view                                     # do bicho para a câmera
    im = bpy.data.images.load(str(DIR / "folha_cores.webp"))
    w, h = im.size
    img = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(img)
    img = img.reshape(h, w, 4)[::-1, :, :3]

    def sample(uv):
        x, y = np.clip(uv[:, 0] - .5, 0, w - 2), np.clip(uv[:, 1] - .5, 0, h - 2)
        i, j = x.astype(int), y.astype(int)
        fx, fy = (x - i)[:, None], (y - j)[:, None]
        return (img[j, i] * (1 - fx) + img[j, i + 1] * fx) * (1 - fy) + (img[j + 1, i] * (1 - fx) + img[j + 1, i + 1] * fx) * fy

    # malha + UV
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new(name)
    me.from_pydata(d["v"].tolist(), [], d["t"].tolist())
    print("## faces defeituosas:", me.validate())        # face repetida trava o cálculo das normais
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    n = len(me.polygons)
    T = np.array([p.vertices for p in me.polygons])
    co = np.array([q.co for q in me.vertices])
    uv = np.empty(n * 6, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(n, 3, 2) * SIZE
    pos, nor, own = np.zeros((SIZE, SIZE, 3)), np.zeros((SIZE, SIZE, 3)), np.full((SIZE, SIZE), -1)
    FN = np.cross(co[T[:, 1]] - co[T[:, 0]], co[T[:, 2]] - co[T[:, 0]])
    FN /= np.linalg.norm(FN, axis=1)[:, None] + 1e-12
    for f in range(n):
        t = uv[f]
        x0, y0 = np.maximum(np.floor(t.min(0) - 1).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(t.max(0) + 1).astype(int), SIZE - 1)
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        den = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
        if abs(den) < 1e-9:
            continue
        X, Y = gx + .5, gy + .5
        l0 = ((t[1, 1] - t[2, 1]) * (X - t[2, 0]) + (t[2, 0] - t[1, 0]) * (Y - t[2, 1])) / den
        l1 = ((t[2, 1] - t[0, 1]) * (X - t[2, 0]) + (t[0, 0] - t[2, 0]) * (Y - t[2, 1])) / den
        l = np.stack([l0, l1, 1 - l0 - l1], -1)
        ok = l.min(-1) > -1e-3
        pos[gy[ok], gx[ok]] = l[ok] @ co[T[f]]
        nor[gy[ok], gx[ok]] = FN[f]
        own[gy[ok], gx[ok]] = f
    yy, xx = np.where(own >= 0)
    p, nn = pos[yy, xx], nor[yy, xx]
    print("## texels", len(p), round(time.time() - t0, 1), "s")
    tree = BVHTree.FromPolygons(co.tolist(), T.tolist())
    ray = V(view)
    best, col = np.full(len(p), -1.), np.zeros((len(p), 3))
    N, C = np.tile(np.array([1., 0, 0]), (len(p), 1)), np.zeros((len(p), 3))   # plano de espelho de cada ponto
    head = np.zeros(len(p), bool)
    if name in HEAD:
        y1, hz0, hz1, xm = HEAD[name]
        head = (p[:, 1] < y1) & (p[:, 2] > hz0) & (p[:, 2] < hz1) & (np.abs(p[:, 0]) < xm)
        hn, hc = head_plane(co, HEAD[name])
        N[head], C[head] = hn, hc
    side = ((p - C) * N).sum(1)
    seen = side * (N @ view) >= 0                          # lado do bicho virado para a câmera
    if s.get("direct"):
        seen |= ~head
    bgmask = backdrop(img, s["crop"]) if "body" not in s else None
    for turn in (1, -1):                                  # primeiro o lado visto; o outro só completa
        fl = (seen != (turn == 1))[:, None]
        q = np.where(fl, p - 2 * side[:, None] * N, p)
        m = np.where(fl, nn - 2 * (nn * N).sum(1)[:, None] * N, nn)
        facing = m @ view
        idx = np.where((facing > .12) & (best < 0))[0]
        vis = np.fromiter((tree.ray_cast(V(o), ray)[0] is None for o in q[idx] + view * .02 + m[idx] * .004), bool, len(idx))
        idx = idx[vis]
        at = project(q[idx])
        if bgmask is not None:                             # caiu no fundo: deixa para o outro lado ou vizinhos
            i2 = np.clip(at.astype(int), 0, [w - 1, h - 1])
            good = ~bgmask[i2[:, 1], i2[:, 0]]
            idx, at = idx[good], at[good]
        col[idx] = sample(at)
        best[idx] = facing[idx]
    # fundo da folha que vazou na borda = desconhecido
    mx, mn = col.max(1), col.min(1)
    bg = (mx < .20) & (mx - mn < .07) if "body" in s else np.zeros(len(p), bool)
    known = (best > 0) & ~bg
    print("## pintado direto %.0f%%" % (known.mean() * 100), round(time.time() - t0, 1), "s")
    kd_i = np.where(known)[0][::7]
    kd = KDTree(len(kd_i))
    for j, i in enumerate(kd_i):
        kd.insert(p[i], j)
    kd.balance()
    # o que ninguém viu: média dos vizinhos com normal parecida
    un = np.where(~known)[0]
    cell = np.round(p[un] / .02).astype(int)
    _, first, inv = np.unique(cell, axis=0, return_index=True, return_inverse=True)
    fill = np.zeros((len(first), 3))
    for j, i in enumerate(un[first]):
        ms, best_c, tot = kd.find_n(p[i], 14), 0, 0
        for _, q, dist in ms:
            wgt = (max(0., nn[kd_i[q]] @ nn[i]) + .1) / (dist + .02)
            best_c, tot = best_c + col[kd_i[q]] * wgt, tot + wgt
        fill[j] = best_c / tot
    col[un] = fill[inv.ravel()]
    lum = col.mean(1)
    if "body" in s:
        # classes: aceso (violeta), rosa/vermelho (orelha, olho), corpo
        r, g, b = col.T
        red = (r > b * 1.04) & (r > .42)
        white = (g > .55) & (lum > .6)
        vio = smooth(.52, .60, b) * (~red)
        for poly in s["lit"]:
            vio = np.where(inside(p[:, 1:], poly), 1., vio)
            red &= ~inside(p[:, 1:], poly)
        # testa: só o losango do desenho
        zc, zh, xh = s["diamond"]
        brow = (np.abs(p[:, 0]) < .2) & (p[:, 1] < -.72) & (nn[:, 1] < -.2) & (p[:, 2] > 1.1)
        vio = np.where(brow, (np.abs(p[:, 0]) / xh + np.abs(p[:, 2] - zc) / zh < 1).astype(float), vio)
        body = np.array(s["body"]) * (1 + np.clip((lum - .27) / .27, -.45, .45) * .55)[:, None]
        glow = np.array(s["glow"]) * (1 + np.clip((lum - .52) / .52, -.45, .4) * .75)[:, None]
        out = body * (1 - vio[:, None]) + glow * vio[:, None]
        out[red | white] = np.clip(col[red | white] * 1.05, 0, 1)
    else:
        out = np.clip(zones(name, p, nn, col, lum), 0, 1)
    tex = np.zeros((SIZE, SIZE, 4), np.float32)
    tex[..., 3] = 1
    tex[yy, xx, :3] = out
    full = own >= 0
    for _ in range(6):                                    # margem das ilhas
        for ax, sh in ((0, 1), (0, -1), (1, 1), (1, -1)):
            nb, nf = np.roll(tex, sh, ax), np.roll(full, sh, ax)
            put = nf & ~full
            tex[put] = nb[put]
            full = full | put
    pic = bpy.data.images.new(f"{name}_cor", SIZE, SIZE)
    pic.pixels.foreach_set(tex.ravel())
    pic.filepath_raw = str(DIR / f"{name}_cor.png")
    pic.file_format = "PNG"
    pic.save()
    pic.pack()
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = pic
    mat.node_tree.links.new(node.outputs[0], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .8
    me.materials.append(mat)
    for poly in me.polygons:
        poly.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(24))       # facetas da arte continuam vivas
    bpy.ops.export_scene.gltf(filepath=str(DIR / f"{name}_pintado.glb"), export_format="GLB")
    bpy.ops.wm.save_as_mainfile(filepath=str(DIR / f"{name}_pintado.blend"))
    print("## OK", name, round(time.time() - t0, 1), "s")


def inside(q, poly):
    x, y, ok = q[:, 0], q[:, 1], np.zeros(len(q), bool)
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        ok ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0 + 1e-12) + x0)
    return ok


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


main(sys.argv[sys.argv.index("--") + 1])
