"""Peças de armadura tiradas de UMA armadura inteira gerada no Hunyuan (a partir da folha).

Comum a fit_armor_pants.py, fit_armor_limb.py (e ao mesmo método de fit_chest.py):
- load_armor: junta, reduz, gira a frente para -Y pela silhueta de lado da folha, pé em z=0;
- cut: fica só o que `keep(p, f, ax)` aceita (f = altura/altura da figura, ax = |x|/altura),
  sem pedaços soltos;
- paint_by_shape: placa vermelha do set + dourado onde a forma salta (bordas, espinhos).
Alturas da folha (fração da figura, pé = 0, ponta do chifre = 1), medidas em vista_frente.png.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

SET_RED = (0.63, 0.29, 0.23)     # vermelho do set (o do elmo), sRGB
SET_GOLD = (0.78, 0.62, 0.4)     # friso dourado da folha
SET_LINE = (0.24, 0.09, 0.07)    # traço entre as placas (o contorno do desenho)
F = {
    "top": 0.80,        # ponta dos espinhos das ombreiras
    "neck": 0.765,      # queixo do elmo: no meio, acima disso é elmo
    "neck_half": 0.08,  # meia largura do queixo/pescoço
    "chest_half": 0.11,  # meia largura do tronco na cintura: fora disso, abaixo do cotovelo, é braço
    "helm_half": 0.115,  # meia largura do elmo (chifres): fora disso, no alto, é ombreira
    "arm_inner": 0.105,  # acima do cinto, o braço fica além disto do centro
    "belt": 0.505,      # embaixo do cinto
    "elbow": 0.61,      # cotovelo
    "wrist": 0.47,      # punho (fim da braçadeira)
    "fingers": 0.33,    # ponta dos dedos
    "crotch": 0.37,     # ponta da placa da frente / gancho
    "knee": 0.29,       # meio da joelheira
    "cuff": 0.10,       # boca da bota
    "waist_half": 0.135,  # meia largura de cintura + saiote: fora disso, na altura da mão, é braço
}
# set.json na pasta das vistas pode trocar qualquer altura (folha com outras proporções)
_cfg = os.environ.get("ARMOR_SET_JSON")
if _cfg and os.path.exists(_cfg):
    import json
    F.update(json.load(open(_cfg, encoding="utf-8")).get("alturas", {}))


def boot_top(rig):
    """Altura (m, no herói) da barra da calça = boca da bota: na proporção da folha entre o chão e
    o joelho (bota alta sobe), nunca abaixo do tornozelo."""
    ankle = rig.data.bones["foot.l"].head_local.z + 0.045
    knee = rig.data.bones["lowerleg.l"].head_local.z
    return max(ankle, knee * F["cuff"] / F["knee"])


def doc_dir(name, *sub):
    """Pasta de conferência do set: docs/art/hero_creator/roupas/<nome>/..."""
    here = os.path.dirname(os.path.abspath(__file__))
    d = os.path.join(here, "..", "..", "..", "docs", "art", "hero_creator", "roupas", name, *sub)
    os.makedirs(d, exist_ok=True)
    return os.path.abspath(d)


def log(*a):
    print("ARMOR", *a, flush=True)


def load_armor(glb, views_dir, name, faces=140000):
    import numpy as np
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
    new = [o for o in bpy.data.objects if o not in before]
    bm = bmesh.new()
    for o in new:
        if o.type == "MESH":
            tmp = o.data.copy()
            tmp.transform(o.matrix_world)
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    dec = ob.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = min(1.0, faces / tris)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate")
    # frente: o giro em Z cuja silhueta de lado mais coincide com a vista esquerda da folha
    img = bpy.data.images.load(os.path.join(views_dir, "vista_esquerda_rgba.png"))
    w, h = img.size
    alpha = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, 3] > 0.5
    G = 64

    def grid(u, v):
        g = np.zeros((G, G), bool)
        g[((v - v.min()) / (np.ptp(v) + 1e-9) * (G - 1)).astype(int),
          ((u - u.min()) / (np.ptp(u) + 1e-9) * (G - 1)).astype(int)] = True
        return g | np.roll(g, 1, 0) | np.roll(g, 1, 1) | np.roll(g, -1, 0) | np.roll(g, -1, 1)
    ys, xs = np.nonzero(alpha)
    target = grid(xs.astype(float), ys.astype(float))
    pts = np.array([list(v.co) for v in me.vertices])[::3]
    best = None
    for deg in range(0, 360, 5):
        rp = pts @ np.array(Matrix.Rotation(math.radians(deg), 3, "Z")).T
        g = grid(rp[:, 1], rp[:, 2])      # vista esquerda: câmera em +X, direita da imagem = +Y
        iou = (g & target).sum() / (g | target).sum()
        if best is None or iou > best[0]:
            best = (iou, deg)
    me.transform(Matrix.Rotation(math.radians(best[1]), 4, "Z"))
    co = [v.co for v in me.vertices]
    c = Vector(((max(p.x for p in co) + min(p.x for p in co)) / 2, (max(p.y for p in co) + min(p.y for p in co)) / 2,
                min(p.z for p in co)))
    me.transform(Matrix.Translation(-c))
    me.update()
    H = max(v.co.z for v in me.vertices)
    log("armadura", tris, "->", len(me.polygons), "giro", best[1], "coincidência", round(float(best[0]), 3),
        "altura", round(H, 3))
    return ob, H


def clean_cut_border(bm, passes=10, min_share=0.05):
    """Remove dentes/orelhas de corte e alisa as bordas abertas com suavização de Taubin
    (tira o serrilhado sem encolher a abertura de gola, manga ou barra)."""
    for _ in range(4):
        ears = [f for f in bm.faces if sum(1 for e in f.edges if e.is_boundary) >= 2]
        if not ears:
            break
        bmesh.ops.delete(bm, geom=ears, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # se aparar dentes soltou algum pedacinho, descarta
    seen, islands = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, isl = [v], []
        seen.add(v)
        while stack:
            x = stack.pop()
            isl.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        islands.append(isl)
    if islands:
        big = max(len(i) for i in islands)
        drop = [v for i in islands if len(i) < big * min_share for v in i]
        if drop:
            bmesh.ops.delete(bm, geom=drop, context="VERTS")
    # suavização de Taubin só ao longo da curva da borda aberta (preserva o raio)
    for _ in range(passes):
        bverts = [v for v in bm.verts if v.is_boundary]
        nb = {v: [e.other_vert(v) for e in v.link_edges if e.is_boundary] for v in bverts}
        for factor in (0.50, -0.48):
            nxt = {}
            for v, ns in nb.items():
                if len(ns) == 2:
                    mid = (ns[0].co + ns[1].co) * 0.5
                    nxt[v] = v.co + (mid - v.co) * factor
            for v, p in nxt.items():
                v.co = p
    # relaxa suavemente o 1º anel interno no plano tangente para não esmagar triângulos junto à borda
    bm.normal_update()
    ring1 = {e.other_vert(v) for v in bm.verts if v.is_boundary for e in v.link_edges if not e.other_vert(v).is_boundary}
    for _ in range(2):
        nxt = {}
        for v in ring1:
            ns = [e.other_vert(v).co for e in v.link_edges]
            if ns:
                d = (sum(ns, Vector()) / len(ns) - v.co)
                d = d - v.normal * d.dot(v.normal)   # só no plano tangente: não afunda a peça
                nxt[v] = v.co + d * 0.35
        for v, p in nxt.items():
            v.co = p


def cut(ob, H, keep, min_share=0.05):
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep(v.co, v.co.z / H, abs(v.co.x) / H)],
                     context="VERTS")
    seen, islands = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, isl = [v], []
        seen.add(v)
        while stack:
            x = stack.pop()
            isl.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in seen:
                    seen.add(o)
                    stack.append(o)
        islands.append(isl)
    big = max(len(i) for i in islands)
    bmesh.ops.delete(bm, geom=[v for i in islands if len(i) < big * min_share for v in i], context="VERTS")
    clean_cut_border(bm, passes=10, min_share=min_share)
    bm.to_mesh(me)
    bm.free()
    me.update()
    log("recorte", len(me.vertices), "vértices,", sum(len(i) >= big * min_share for i in islands), "pedaços")


def paint_by_shape(ob, line_share=0.09, gold_share=0.12, passes=3):
    """Como na folha: o sulco entre placas vira traço escuro e a aba logo ao lado (o que salta
    para fora) vira friso dourado; o resto é a placa vermelha. A cor sai da forma porque a
    malha feita da vista de lado não tem a largura exata da vista de frente (projetar mancha)."""
    import numpy as np
    me = ob.data
    co = np.array([list(v.co) for v in me.vertices])
    ed = np.array([e.vertices[:] for e in me.edges])
    n = len(co)
    deg = np.bincount(ed.ravel(), minlength=n).astype(float)

    def avg(x):
        acc = np.zeros_like(x, dtype=float)
        np.add.at(acc, ed[:, 0], x[ed[:, 1]])
        np.add.at(acc, ed[:, 1], x[ed[:, 0]])
        return acc / np.maximum(deg, 1).reshape((-1,) + (1,) * (x.ndim - 1))
    sm = co.copy()
    for _ in range(passes):
        sm = avg(sm)
    nrm = np.array([list(v.normal) for v in me.vertices])
    disp = ((co - sm) * nrm).sum(1)
    disp = 0.5 * disp + 0.5 * avg(disp)                    # tira o chiado de vértice a vértice
    line = disp < np.percentile(disp, 100 * line_share)
    gold = (disp > np.percentile(disp, 100 * (1 - gold_share))) & ~line
    # o friso dourado encosta no sulco: aba vizinha de um traço também vira dourado
    near_line = avg(line.astype(float)) > 0.25
    gold |= near_line & ~line & (disp > np.percentile(disp, 55))

    def clean(lab, k=2):        # voto dos vizinhos: sem pontinhos soltos
        for _ in range(k):
            lab = (avg(lab.astype(float)) * deg + lab) * 2 > deg + 1
        return lab
    line, gold = clean(line), clean(gold) & ~clean(line)
    lin = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    pal = {0: SET_RED, 1: SET_GOLD, 2: SET_LINE}
    pal = {k: [lin(v) for v in c] + [1.0] for k, c in pal.items()}
    attr = me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i in range(n):
        attr.data[i].color = pal[2] if line[i] else pal[1] if gold[i] else pal[0]
    me.color_attributes.active_color = attr
    log("pintura pela forma: traço", int(line.sum()), "dourado", int(gold.sum()), "de", n)


def mark_sharp(ob, angle=38):
    """Quinas vivas: aresta com dobra maior que `angle` fica dura no sombreado (cel shading
    marca a quina da placa em vez de amolecer). Com ARMOR_FACETED=1 ou set.json "facetado",
    decima para planos chapados (low poly facetado como na folha)."""
    me = ob.data
    cfg = set_cfg()
    faceted = os.environ.get("ARMOR_FACETED") == "1" or bool(cfg.get("facetado", False))
    if faceted:
        target = int(os.environ.get("ARMOR_FACET_FACES") or cfg.get("facetado_faces", 4500))
        tris = sum(len(p.vertices) - 2 for p in me.polygons)
        if tris > target:
            dec = ob.modifiers.new("FacetDecimate", "DECIMATE")
            dec.ratio = max(0.03, target / tris)
            bpy.context.view_layer.objects.active = ob
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.ops.object.modifier_apply(modifier="FacetDecimate")
        for p in me.polygons:
            p.use_smooth = False
        log("facetado", tris, "->", len(me.polygons), "faces planas")
        return
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(angle))
    log("quinas vivas", sum(1 for e in me.edges if e.use_edge_sharp))


def armor_material(ob):
    old = bpy.data.materials.get("Mat_Armor")
    if old:
        old.name = "Mat_Armor_old"
    mat = bpy.data.materials.new("Mat_Armor")    # no jogo: cor nos vértices, ARMOR_COLOR
    mat.use_nodes = True
    nt = mat.node_tree
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "Tint"
    bsdf = nt.nodes["Principled BSDF"]
    for socket in ("Base Color", "Emission Color"):
        nt.links.new(a.outputs["Color"], bsdf.inputs[socket])
    bsdf.inputs["Emission Strength"].default_value = 0.22
    bsdf.inputs["Roughness"].default_value = 0.7
    ob.data.materials.clear()
    ob.data.materials.append(mat)


SHEET_VIEWS = {   # direção em que a câmera olha, eixo "direita" da imagem
    "frente": ((0, 1, 0), (1, 0, 0)), "costas": ((0, -1, 0), (-1, 0, 0)),
    "esquerda": ((-1, 0, 0), (0, 1, 0)), "direita": ((1, 0, 0), (0, -1, 0)),
}


def sheet_class(c):
    """0 placa, 1 friso dourado/chifre, 2 traço ou malha escura."""
    import colorsys
    h, s, v = colorsys.rgb_to_hsv(*c)
    if v < 0.24:
        return 2
    if 25 / 360 < h < 62 / 360 and v > 0.30 and s > 0.16:   # inclui dourado sombreado; aço cinza tem s < 0.10
        return 1
    return 0


def sheet_palette(views_dir):
    """Cor de cada classe (placa, friso, traço): tom iluminado da folha para placa/friso e
    mediana para o traço. set.json {"cores": {"placa": "#rrggbb", ...}} manda mais."""
    import numpy as np
    pal = {0: SET_RED, 1: SET_GOLD, 2: SET_LINE}
    acc = {0: [], 1: [], 2: []}
    for name in ("frente", "costas"):
        f = os.path.join(views_dir, f"vista_{name}_rgba.png")
        if not os.path.exists(f):
            continue
        img = bpy.data.images.load(f)
        px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
        px = px[px[:, 3] > 0.5][::7, :3]
        for c in px:
            acc[sheet_class(c)].append(c)
    for k, v in acc.items():
        if len(v) > 50:
            arr = np.array(v)
            if k in (0, 1):
                lum = arr @ np.array([0.3, 0.59, 0.11])
                order = np.argsort(lum)
                band = arr[order[int(len(arr) * 0.55):int(len(arr) * 0.85)]]
                pal[k] = tuple(float(x) for x in band.mean(axis=0))
            else:
                pal[k] = tuple(float(x) for x in np.median(arr, axis=0))
    cfg = os.environ.get("ARMOR_SET_JSON")
    if cfg and os.path.exists(cfg):
        import json
        cores = json.load(open(cfg, encoding="utf-8")).get("cores", {})
        for k, key in ((0, "placa"), (1, "friso"), (2, "traco")):
            if key in cores:
                hx = cores[key].lstrip("#")
                pal[k] = tuple(int(hx[i:i + 2], 16) / 255 for i in (0, 2, 4))
    log("paleta", {k: "#%02x%02x%02x" % tuple(round(x * 255) for x in c) for k, c in pal.items()})
    return pal


GOLD_RIDGE = 0.38     # dourado começa no que salta mais que esta fração da peça (aba, borda, espinho)
GOLD_GROW = 0.22      # e continua ao longo do friso da folha sem cair em sulcos ou áreas planas
LINE_GROOVE = 0.26    # escuro só no que afunda mais que esta fração (sulco real, vão entre placas)
MIN_ISLAND = 16       # mancha (dourada ou escura) menor que isto (vértices) vira placa


def thin_gold(me, co, nrm, ed, deg, cls):
    """O desenho tem frisos largos: projetados, viram manchas. O dourado nasce onde a forma
    salta (aba da borda da placa, espinho, relevo) e conecta 2 anéis dentro da faixa dourada
    da folha para formar filetes contínuos sem virar mancha; pontinhos soltos somem."""
    import numpy as np
    n = len(co)
    fcfg = set_cfg().get("filete", {})
    gold_ridge = float(fcfg.get("gold_ridge", GOLD_RIDGE))
    gold_grow = float(fcfg.get("gold_grow", GOLD_GROW))
    line_groove = float(fcfg.get("line_groove", LINE_GROOVE))
    min_island = int(fcfg.get("min_island", MIN_ISLAND))

    def avg(x):
        acc = np.zeros_like(x, dtype=float)
        np.add.at(acc, ed[:, 0], x[ed[:, 1]])
        np.add.at(acc, ed[:, 1], x[ed[:, 0]])
        return acc / np.maximum(deg, 1).reshape((-1,) + (1,) * (x.ndim - 1))
    sm = co.copy()
    for _ in range(4):
        sm = avg(sm)
    disp = ((co - sm) * nrm).sum(1)
    disp = 0.5 * disp + 0.5 * avg(disp)

    def drop_small(mask):
        nb = [[] for _ in range(n)]
        for a, b in ed:
            if mask[a] and mask[b]:
                nb[a].append(b)
                nb[b].append(a)
        seen = np.zeros(n, bool)
        for i in np.nonzero(mask)[0]:
            if seen[i]:
                continue
            stack, isl = [i], []
            seen[i] = True
            while stack:
                x = stack.pop()
                isl.append(x)
                for o in nb[x]:
                    if not seen[o]:
                        seen[o] = True
                        stack.append(o)
            if len(isl) < min_island:
                mask[isl] = False
        return mask

    # semente nas cristas/abas douradas + 1 anel contido dentro da faixa dourada da folha
    q_ridge = np.quantile(disp, gold_ridge)
    q_grow = np.quantile(disp, gold_grow)
    gold = (cls == 1) & (disp > q_ridge)
    cand = (cls == 1) & (disp > q_grow)
    grow_steps = int(fcfg.get("grow_steps", 1))
    for _ in range(grow_steps):
        nbr = np.zeros(n, bool)
        nbr[ed[:, 0]] |= gold[ed[:, 1]]
        nbr[ed[:, 1]] |= gold[ed[:, 0]]
        gold |= nbr & cand
    gold = drop_small(gold)
    line = drop_small((cls == 2) & (disp < np.quantile(disp, line_groove)))
    out = np.zeros(n, int)
    out[gold] = 1
    out[line] = 2
    log("filetes: dourado", int((cls == 1).sum()), "->", int(gold.sum()), "escuro", int((cls == 2).sum()), "->", int(line.sum()))
    return out


def set_cfg():
    cfg = os.environ.get("ARMOR_SET_JSON")
    if cfg and os.path.exists(cfg):
        import json
        return json.load(open(cfg, encoding="utf-8"))
    return {}


def sheet_kmeans(views_dir, k):
    """As k cores principais da folha (roupa de várias cores: couro claro, couro escuro, pano...)."""
    import numpy as np
    px = []
    for name in ("frente", "costas", "esquerda"):
        f = os.path.join(views_dir, f"vista_{name}_rgba.png")
        if os.path.exists(f):
            img = bpy.data.images.load(f)
            a = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
            px.append(a[a[:, 3] > 0.5][::5, :3])
    px = np.concatenate(px)
    rng = np.random.default_rng(1)
    cen = px[rng.choice(len(px), k, replace=False)]
    for _ in range(25):
        lab = ((px[:, None, :] - cen[None]) ** 2).sum(2).argmin(1)
        cen = np.array([px[lab == j].mean(0) if (lab == j).any() else cen[j] for j in range(k)])
    order = np.argsort(-np.bincount(lab, minlength=k))
    return cen[order]


def paint_regions(me, views_dir, raw, seen, ed):
    """Pintura de ROUPA: cada ponto pega a cor principal da folha mais próxima, os vizinhos votam
    (manchas limpas, sem pontinho) e quem nenhuma vista vê herda dos vizinhos."""
    import numpy as np
    cfg = set_cfg()
    k = int(cfg.get("cores_n", 6))
    pal = sheet_kmeans(views_dir, k)
    n = len(raw)
    cls = ((raw[:, None, :] - pal[None]) ** 2).sum(2).argmin(1)
    cls[~seen] = -1
    for it in range(12):
        votes = np.zeros((n, k))
        ok = cls >= 0
        e0, e1 = ed[:, 0], ed[:, 1]
        m = ok[e1]
        np.add.at(votes, (e0[m], cls[e1[m]]), 1)
        m = ok[e0]
        np.add.at(votes, (e1[m], cls[e0[m]]), 1)
        votes[np.nonzero(ok)[0], cls[ok]] += 1.5
        has = votes.sum(1) > 0
        new = np.where(has, votes.argmax(1), -1)
        cls = new
        if it >= 3 and (cls >= 0).all():
            break
    cls[cls < 0] = 0
    lin = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    lpal = [[lin(float(v)) for v in c] + [1.0] for c in pal]
    attr = me.color_attributes.get("Tint") or me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i in range(n):
        attr.data[i].color = lpal[cls[i]]
    me.color_attributes.active_color = attr
    log("pintura por regiões:", ", ".join("#%02x%02x%02x %d" % (*(round(v * 255) for v in c), int((cls == j).sum()))
                                         for j, c in enumerate(pal)), "sem vista", int((~seen).sum()))


def paint_from_sheet(ob, H, views_dir, bins=240):
    """Projeta a folha na armadura inteira LINHA POR LINHA: em cada altura, a largura da
    silhueta do desenho é esticada até a largura da malha (a malha feita de lado não tem a
    largura exata da vista de frente). Cada ponto usa a vista que o vê mais de frente sem
    nada na frente; a cor vira a classe do desenho (placa, friso, traço) e os vizinhos votam."""
    import numpy as np
    from mathutils.bvhtree import BVHTree
    me = ob.data
    if set_cfg().get("pintura") == "textura":   # a cor já vem do modelo (textura do Tripo levada para Tint)
        if not len(me.color_attributes):
            raise SystemExit("pintura textura: o modelo não tem cor nos vértices (use tripo_pick.py)")

        def spread(at):   # a cor de verdade varia; a de sobra da importação é toda branca
            vals = np.array([list(d.color)[:3] for d in at.data][::7])
            return float(vals.std())
        attr = max(me.color_attributes, key=spread)
        for other in [c for c in me.color_attributes if c.name != attr.name]:
            me.color_attributes.remove(other)
        attr = me.color_attributes[0]
        attr.name = "Tint"
        me.color_attributes.render_color_index = 0   # senão o exportador inclui uma cor branca como COLOR_0
        me.color_attributes.active_color = attr
        log("pintura: cor do próprio modelo", attr.domain, attr.data_type)
        return
    co = np.array([list(v.co) for v in me.vertices])
    nrm = np.array([list(v.normal) for v in me.vertices])
    n = len(co)
    zb = np.clip((co[:, 2] / H * bins).astype(int), 0, bins - 1)
    bvh = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [p.vertices[:] for p in me.polygons])
    best = np.full(n, -1.0)
    cls = np.zeros(n, int)
    raw = np.zeros((n, 3))
    for name, (d, r) in SHEET_VIEWS.items():
        img = bpy.data.images.load(os.path.join(views_dir, f"vista_{name}_rgba.png"))
        w, h = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]   # linha 0 = topo
        solid = px[:, :, 3] > 0.5
        rows = np.nonzero(solid.any(1))[0]
        y0, y1 = rows[0], rows[-1]
        d, r = np.array(d, float), np.array(r, float)
        u = co @ r
        umin = np.full(bins, np.inf)
        umax = np.full(bins, -np.inf)
        np.minimum.at(umin, zb, u)
        np.maximum.at(umax, zb, u)
        facing = -(nrm @ d)
        for i in np.nonzero(facing > 0.2)[0]:
            if facing[i] <= best[i]:
                continue
            p = me.vertices[i].co
            hit = bvh.ray_cast(p - Vector(d) * 0.004 * H, Vector(-d), H * 3)
            if hit[0] is not None:
                continue
            y = int(round(y0 + (1 - co[i, 2] / H) * (y1 - y0)))
            xs = np.nonzero(solid[y])[0]
            if len(xs) == 0:
                continue
            t = (u[i] - umin[zb[i]]) / max(umax[zb[i]] - umin[zb[i]], 1e-6)
            x = int(round(xs[0] + t * (xs[-1] - xs[0])))
            patch = px[max(y - 1, 0):y + 2, max(x - 1, 0):x + 2]
            ok = patch[:, :, 3] > 0.5
            if not ok.any():
                continue
            c = np.median(patch[ok][:, :3], axis=0)
            best[i] = facing[i]
            cls[i] = sheet_class(c)
            raw[i] = c
    ed = np.array([e.vertices[:] for e in me.edges])
    deg = np.bincount(ed.ravel(), minlength=n)
    if set_cfg().get("pintura") == "regioes":
        return paint_regions(me, views_dir, raw, best >= 0, ed)
    for _ in range(3):      # voto dos vizinhos (inclui o próprio)
        votes = np.zeros((n, 3))
        np.add.at(votes, (ed[:, 0], cls[ed[:, 1]]), 1)
        np.add.at(votes, (ed[:, 1], cls[ed[:, 0]]), 1)
        votes[np.arange(n), cls] += 1.5
        cls = votes.argmax(1)
    cls = thin_gold(me, co, nrm, ed, deg, cls)
    lin = lambda x: x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    sp = sheet_palette(views_dir)
    pal = [[lin(v) for v in sp[k]] + [1.0] for k in (0, 1, 2)]
    attr = me.color_attributes.get("Tint") or me.color_attributes.new("Tint", "FLOAT_COLOR", "POINT")
    for i in range(n):
        attr.data[i].color = pal[cls[i]]
    me.color_attributes.active_color = attr
    log("pintura da folha: placa", int((cls == 0).sum()), "friso", int((cls == 1).sum()), "traço",
        int((cls == 2).sum()), "sem vista", int((best < 0).sum()))
