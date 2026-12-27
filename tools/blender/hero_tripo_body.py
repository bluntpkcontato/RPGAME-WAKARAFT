"""Troca a malha do corpo do herói pela escultura gerada no Tripo3D.

Baseado no pipeline oficial `hero_hunyuan_body.py`, preservando:
  - esqueleto `HB_Rig` e todas as animações Mixamo retargetadas;
  - shape keys (`body_masculine`, `body_feminine`, `body_muscular`, `shoulders_wide`, etc.);
  - regiões de anti-clipping (`Region`) para esconder a pele sob roupas e armaduras;
  - roupas básicas (`top__camisa`, `bottom__calca`, `feet__botas`, etc.) ajustadas à pele nova;
  - cabelos e olhos encaixados na cabeça nova;
  - backup automático do `SK_Hero_Modular.glb` anterior em `source/backup/`.

Uso:
    blender -b -P tools/blender/hero_tripo_body.py [-- --no-export] [-- --no-render]
"""
import importlib.util
import math
import os
import shutil
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hunyuan"))

# Reutiliza todas as funções matemáticas e de pipeline do hero_hunyuan_body.py
spec = importlib.util.spec_from_file_location("hy", os.path.join(HERE, "hero_hunyuan_body.py"))
hy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hy)

hb = hy.hb
hp = hy.hp
PROJECT = hy.PROJECT
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

TRIPO_FBX = os.path.join(
    PROJECT, "tools", "blender", "source", "tripo_body_test",
    "tripo_convert_53d73c2a-4610-4391-85fa-a2cd854fd514.fbx",
)
TRIPO_CACHE = os.path.join(
    PROJECT, "tools", "blender", "source", "tripo_body_test",
    "tripo_30k.glb",
)
HUNYUAN_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
OUT_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Tripo.blend")
RENDER_DIR = os.path.join(PROJECT, "docs", "art", "hero_creator", "tripo")
TARGET_TRIS = 30000


def load_tripo():
    """Importa o FBX do Tripo3D (~5M tris), limpa e reduz para ~30k tris (com cache)."""
    if os.path.exists(TRIPO_CACHE) and "--no-cache" not in ARGS:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=TRIPO_CACHE)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH"]
        ob = meshes[0]
        for o in new:
            if o is not ob:
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ob.name = "Tripo_tmp"
        ob.data.name = "Tripo_tmp"
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.update()
        print(f"TRIPO_CACHE_LOAD: {len(ob.data.vertices)} verts, {len(ob.data.polygons)} faces", flush=True)
        return ob

    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=TRIPO_FBX)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    assert meshes, f"Nenhuma malha encontrada em {TRIPO_FBX}"

    if len(meshes) == 1:
        ob = meshes[0]
        for o in new:
            if o is not ob:
                bpy.data.objects.remove(o, do_unlink=True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ob.name = "Tripo_tmp"
        ob.data.name = "Tripo_tmp"
    else:
        bm = bmesh.new()
        for o in meshes:
            tmp = o.data.copy()
            tmp.transform(o.matrix_world)
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        me = bpy.data.meshes.new("Tripo_tmp")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("Tripo_tmp", me)
        bpy.context.scene.collection.objects.link(ob)

    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print(f"TRIPO_RAW: {len(ob.data.vertices)} verts, {tris} tris", flush=True)

    if tris > 250000:
        dec1 = ob.modifiers.new("Decimate1", "DECIMATE")
        dec1.ratio = 200000.0 / tris
        dec1.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.object.modifier_apply(modifier="Decimate1")
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        print(f"TRIPO_DEC1: {len(ob.data.vertices)} verts, {tris} tris", flush=True)

    dec2 = ob.modifiers.new("Decimate2", "DECIMATE")
    dec2.ratio = min(1.0, TARGET_TRIS / max(tris, 1))
    dec2.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Decimate2")

    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()

    # Salva cache leve (~1 MB) para execuções futuras levarem 1s
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=TRIPO_CACHE, use_selection=True, export_format="GLB", export_materials="NONE")
    print(f"TRIPO_LOAD: {len(ob.data.vertices)} verts, {len(ob.data.polygons)} faces (cache salvo)", flush=True)
    return ob


def import_head_pieces_from_hunyuan(rig, body, col):
    """Importa cabelos e olhos já na escala final (1.84m) de SK_Hero_Hunyuan.blend e
    ajusta levemente ao contorno da cabeça do Tripo."""
    names = ("hair__undercut_topete", "hair__medio_ombro", "hair__coque", "hair__curto", "eye__padrao", "eye__fenda")
    outline_set = {"hair__undercut_topete", "hair__medio_ombro", "hair__coque", "hair__curto"}

    keys = body.data.shape_keys.key_blocks
    base = [x.co.copy() for x in keys[0].data]
    deltas = {k.name: [k.data[i].co - base[i] for i in range(len(base))] for k in keys[1:] if k.name in hy.TRANSFER_KEYS}
    skin = [base[i] + sum((deltas[k][i] * x for k, x in hy.DEFAULT_LOOK.items() if k in deltas), Vector())
            for i in range(len(base))]
    from mathutils.kdtree import KDTree
    kd = KDTree(len(skin))
    for i, p in enumerate(skin):
        kd.insert(p, i)
    kd.balance()

    mats_before = {m.name: m for m in bpy.data.materials}
    with bpy.data.libraries.load(HUNYUAN_BLEND, link=False) as (data_from, data_to):
        data_to.objects = [n for n in names if n in data_from.objects]

    # Centro da cabeça do Tripo para ajuste fino de largura/profundidade (0.96x)
    head_center = Vector((0.0, 0.02, 1.65))
    out = []
    for src_ob in data_to.objects:
        if src_ob is None:
            continue
        name = src_ob.name
        me = src_ob.data.copy()
        bpy.data.objects.remove(src_ob, do_unlink=True)
        me.name = name
        ob = bpy.data.objects.new(name, me)

        # Se tinha shape keys no Hunyuan, avalia no visual padrão antes de limpar
        if me.shape_keys:
            kbs = me.shape_keys.key_blocks
            b0 = [p.co.copy() for p in kbs[0].data]
            pts = [b0[i] + sum(((kb.data[i].co - b0[i]) * hy.DEFAULT_LOOK.get(kb.name, 0.0) for kb in kbs[1:]), Vector())
                   for i in range(len(b0))]
            ob.shape_key_clear()
            for v, c in zip(me.vertices, pts):
                v.co = c

        # Ajuste suave de proporção para abraçar a cabeça do Tripo (sem exagerar!)
        if name.startswith("hair__"):
            # um pouco acima: no lugar antigo a franja caía em cima dos olhos do corpo novo
            for v in me.vertices:
                rel = v.co - head_center
                v.co = head_center + Vector((rel.x * 0.98, rel.y * 0.98, rel.z + 0.032))
        else:
            # Olhos: leve recuo para encaixar nas órbitas do Tripo
            for v in me.vertices:
                rel = v.co - head_center
                v.co = head_center + Vector((rel.x * 0.95, rel.y * 0.95 + 0.005, rel.z * 0.98 + 0.008))

        # Reaproveita materiais existentes (Mat_Hair, Mat_EyeWhite, etc.)
        mats = []
        for m in list(me.materials):
            if m is None:
                continue
            bname = m.name.split(".")[0]
            if bname == "Mat_Outline":
                continue
            real = mats_before.get(bname) or m
            real.name = bname
            mats_before[bname] = real
            if real not in mats:
                mats.append(real)
        me.materials.clear()
        for m in mats:
            me.materials.append(m)

        ob.vertex_groups.clear()
        vg = ob.vertex_groups.new(name="head")
        vg.add(list(range(len(me.vertices))), 1.0, "REPLACE")

        near = []
        for v in me.vertices:
            hits = kd.find_n(v.co, 6)
            w = [1.0 / (d + 0.004) for _co, _i, d in hits]
            near.append([(i, x / sum(w)) for (_co, i, _d), x in zip(hits, w)])
        dk = {k: [sum((d[i] * x for i, x in nn), Vector()) for nn in near] for k, d in deltas.items()}
        sculpt = [v.co.copy() for v in me.vertices]
        rest = [p - sum((dk[k][i] * x for k, x in hy.DEFAULT_LOOK.items() if k in dk), Vector())
                for i, p in enumerate(sculpt)]
        for v, c in zip(me.vertices, rest):
            v.co = c
        ob.shape_key_add(name=keys[0].name, from_mix=False)
        for kname, d in dk.items():
            if max(x.length for x in d) > 1e-5:
                nk = ob.shape_key_add(name=kname, from_mix=False)
                for i, x in enumerate(d):
                    nk.data[i].co = rest[i] + x
        me.update()
        hp.finish_part(ob, rig, col, mats, outline=(name in outline_set))
        print("TRIPO_HEAD_PIECE", name, len(me.vertices), "vértices", [m.name for m in mats], flush=True)
        out.append(ob)
    return out


def fix_toes(rig, sculpt):
    """Leva a junta dos dedos para a bola do pé da escultura (o mapa herdado a deixava
    no meio do pé, que dobrava ali ao andar)."""
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for side, sign in ((".l", 1), (".r", -1)):
        foot, toes = rig.data.edit_bones["foot" + side], rig.data.edit_bones["toes" + side]
        tip = min(v.co.y for v in sculpt.data.vertices if v.co.z < 0.06 and v.co.x * sign > 0.05)
        ball = Vector((toes.head.x, tip + 0.085, 0.032))
        foot_roll, toe_roll = foot.z_axis.copy(), toes.z_axis.copy()
        toes.use_connect = False
        toes.head = ball
        toes.tail = Vector((ball.x, tip + 0.012, 0.022))
        foot.tail = ball
        foot.align_roll(foot_roll)
        toes.align_roll(toe_roll)
        print("TRIPO_TOES", side, "ponta", round(tip, 3), "bola", round(ball.y, 3), flush=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def round_boots(boot):
    """A bota e o sapato são cópias da pele e saíam com os cinco dedos: corta a ponta e
    fecha com um bico liso, feito de anéis, com os mesmos ossos do pé."""
    me = boot.data
    bm = bmesh.new()
    bm.from_mesh(me)
    deform = bm.verts.layers.deform.verify()
    shapes = list(bm.verts.layers.shape.values())
    for sign, side in ((1, ".l"), (-1, ".r")):
        foot_g = boot.vertex_groups.get("foot" + side) or boot.vertex_groups.new(name="foot" + side)
        toes_g = boot.vertex_groups.get("toes" + side) or boot.vertex_groups.new(name="toes" + side)
        pts = [v.co.copy() for v in bm.verts if v.co.x * sign > 0 and v.co.z < 0.16]
        tip = min(p.y for p in pts)
        ball = tip + 0.10
        floor = min(p.z for p in pts if p.y < ball)

        def slab(y, half=0.012):
            return [p for p in pts if abs(p.y - y) < half]

        start = slab(ball + 0.02)
        cx0 = (min(p.x for p in start) + max(p.x for p in start)) / 2
        a0 = (max(p.x for p in start) - min(p.x for p in start)) / 2 * 1.08
        h0 = (max(p.z for p in start) - floor) * 1.08
        front = slab(tip + 0.035, 0.025)
        cx1 = (min(p.x for p in front) + max(p.x for p in front)) / 2
        a1 = max((max(p.x for p in front) - min(p.x for p in front)) / 2, a0 * 0.95) * 1.08
        kill = [v for v in bm.verts if v.co.x * sign > 0 and v.co.z < 0.16 and v.co.y < ball]
        bmesh.ops.delete(bm, geom=kill, context="VERTS")

        rings, segments, steps = [], 24, 10
        y_back, y_front = ball + 0.028, tip - 0.006
        for k in range(steps):
            u = k / steps                                   # 0 atrás, quase 1 na ponta
            cx = cx0 + (cx1 - cx0) * min(1.0, u * 1.6)
            round_off = max(0.0, 1.0 - max(0.0, u - 0.45) ** 2 / 0.55 ** 2) ** 0.5
            a = (a0 + (a1 - a0) * min(1.0, u * 1.6)) * (0.35 + 0.65 * round_off) * 1.05
            h = h0 * (1.0 - 0.30 * u) * (0.45 + 0.55 * round_off) * (1.0 if k else 0.97)
            y = y_back + (y_front - y_back) * u
            ring = []
            for j in range(segments):
                t = 2.0 * math.pi * j / segments
                c, sn = math.cos(t), math.sin(t)
                px = math.copysign(abs(c) ** 0.8, c) * a
                pz = math.copysign(abs(sn) ** 0.8, sn) * h / 2
                v = bm.verts.new((cx + px, y, max(floor, floor + h / 2 + pz)))
                w = min(1.0, max(0.0, (ball + 0.015 - y) / 0.03))        # pé atrás, dedos na frente
                v[deform][toes_g.index] = w
                v[deform][foot_g.index] = 1.0 - w
                for lay in shapes:
                    v[lay] = v.co
                ring.append(v)
            rings.append(ring)
        nose = bm.verts.new((cx1, y_front - 0.004, floor + h0 * 0.17))
        nose[deform][toes_g.index] = 1.0
        for lay in shapes:
            nose[lay] = nose.co
        faces = [bm.faces.new((rings[k][j], rings[k][(j + 1) % segments], rings[k + 1][(j + 1) % segments],
                               rings[k + 1][j])) for k in range(steps - 1) for j in range(segments)]
        faces += [bm.faces.new((rings[-1][j], rings[-1][(j + 1) % segments], nose)) for j in range(segments)]
        bm.normal_update()
        outward = sum(f.normal.dot(f.calc_center_median() - Vector((cx1, f.calc_center_median().y, floor + h0 * 0.3)))
                      for f in faces[:segments * 3])
        if outward < 0:
            bmesh.ops.reverse_faces(bm, faces=faces)
        for f in faces:
            f.smooth = True
            f.material_index = 0
    bm.to_mesh(me)
    bm.free()
    me.update()
    print("TRIPO_BOOT", boot.name, len(me.vertices), "vértices", flush=True)


def import_actions_from_hunyuan(rig):
    """Copia todas as Actions já retargetadas de SK_Hero_Hunyuan.blend (mesmo esqueleto HB_Rig)."""
    assert os.path.exists(HUNYUAN_BLEND), f"Não encontrado: {HUNYUAN_BLEND}"
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    with bpy.data.libraries.load(HUNYUAN_BLEND, link=False) as (data_from, data_to):
        data_to.actions = list(data_from.actions)
    for a in bpy.data.actions:
        a.use_fake_user = True
    if rig.animation_data is None:
        rig.animation_data_create()
    idle = bpy.data.actions.get("Idle")
    if idle:
        rig.animation_data.action = idle
    print(f"TRIPO_ACTIONS: {len(bpy.data.actions)} animações importadas de SK_Hero_Hunyuan.blend", flush=True)


def main():
    bpy.ops.wm.open_mainfile(filepath=hy.SRC_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    hb.reset_pose(rig)
    bpy.context.view_layer.update()
    hy.BONES = {b.name for b in rig.data.bones}

    tr = load_tripo()
    fit = hy.fit_to_body(tr, [v.co.copy() for v in body.data.vertices])

    clothes = [
        o for o in bpy.data.objects
        if o.type == "MESH" and "__" in o.name and o.parent == rig
        and not o.name.startswith(hy.OLD_HEAD_PARTS)
    ]
    hy.repose_to_sculpt(rig, body, clothes, tr)
    fix_toes(rig, tr)

    base_me = body.data
    base_me.use_fake_user = True
    base_cos = [v.co.copy() for v in base_me.vertices]
    base_wts = hy.body_weights(body)

    segs = hy.bone_segments(rig, posed=False)
    base_surf = hy.surface_from_mesh(base_me, base_cos, [hy.vert_chain(wd) for wd in base_wts])
    hy.build_body_mesh(body, tr, base_surf, base_me, base_wts, segs, segs)
    body.data.name = "Body_Tripo"
    body["tripo_body"] = True
    bpy.data.objects.remove(tr, do_unlink=True)

    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(hy.OLD_HEAD_PARTS)]:
        bpy.data.objects.remove(o, do_unlink=True)
    parts = [o for o in bpy.data.objects if o.type == "MESH" and "__" in o.name and o.parent == rig]
    base_me.use_fake_user = False

    hy.heat_weights(rig, body)
    hy.relabel_regions(body)
    # Não rodamos polish_anatomy agressivo na escultura do Tripo para preservar a definição muscular limpa!
    hy.dress(rig, body, parts)
    for shoe in [o for o in parts if o.name.startswith("feet__")]:
        round_boots(shoe)

    col = parts[0].users_collection[0]
    heads = import_head_pieces_from_hunyuan(rig, body, col)

    # Importa instantaneamente todas as animações Mixamo já prontas do SK_Hero_Hunyuan.blend
    import_actions_from_hunyuan(rig)

    print("TRIPO_BODY", len(body.data.vertices), "vértices", len(body.data.polygons), "faces; peças",
          [o.name for o in parts], flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, compress=True)
    print("TRIPO_BLEND_SAVED", OUT_BLEND, flush=True)

    if "--no-export" not in ARGS:
        bdir = os.path.join(PROJECT, "tools", "blender", "source", "backup")
        os.makedirs(bdir, exist_ok=True)
        bak = os.path.join(bdir, "SK_Hero_Modular_pre_tripo.glb")
        if os.path.exists(hp.OUT_GLB) and not os.path.exists(bak):
            shutil.copy2(hp.OUT_GLB, bak)
            print("TRIPO_BACKUP", bak, flush=True)
        hp.export(rig, body, parts + heads)
        print("TRIPO_EXPORT", hp.OUT_GLB, round(os.path.getsize(hp.OUT_GLB) / 1024), "KB", flush=True)

    if "--no-render" not in ARGS:
        hy.RENDER_DIR = RENDER_DIR
        look = dict(hy.DEFAULT_LOOK)
        pick = {o.name: o for o in heads}
        face = [pick[k] for k in ("hair__undercut_topete", "eye__padrao") if k in pick]
        hy.render_views([body] + face, "tripo_corpo", look)
        outfit = [o for o in parts if o.name in ("top__camisa", "bottom__calca", "feet__botas")]
        cut = hy.masked_copy(body, (1 << 3) | (1 << 4) | (1 << 8) | (1 << 9) | (1 << 10))
        hy.render_views([cut] + outfit + face, "tripo_roupa", look)
        bpy.data.objects.remove(cut, do_unlink=True)
        hy.render_views([body] + face, "tripo_cabeca", look,
                        views=(("frente", 0), ("tres_quartos", 40), ("perfil", 90)),
                        scale=0.55, target=Vector((0, 0, 1.64)))


if __name__ == "__main__":
    main()
