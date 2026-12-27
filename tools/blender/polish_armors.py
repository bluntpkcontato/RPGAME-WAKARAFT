"""Polimento cilindrico ("cilindro dentro de outro") nas armaduras 3D do heroi.

Corrige o aspecto amassado/pinçado nas peças geradas via Hunyuan preservando
rig (HB_Rig), materiais, cores de vértice (Color), UVs e pele auxiliar (*_pele).

Uso:
  blender --background --python tools/blender/polish_armors.py -- --sets andarilho,sombrio,safira,dragao
  blender --background --python tools/blender/polish_armors.py -- --all
"""
import argparse
import math
import os
import shutil
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.normpath(os.path.join(HERE, "..", ".."))
HERO_BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Tripo.blend")
OUTFITS_DIR = os.path.join(PROJECT, "assets", "characters", "hero", "outfits")
BACKUP_DIR = os.path.join(PROJECT, "tools", "blender", "outfit_backup")

LOOK = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.3}
ALL_TARGET_SETS = [
    "andarilho",
    "sombrio",
    "safira",
    "dragao",
    "musgo",
    "violeta",
    "pelagem",
    "real",
    "noturno",
    "carmesim",
]
SLOTS = ("top", "bottom", "gloves", "feet", "helm")

# Folgas minimas (em metros) em volta do cilindro do corpo — camadas concentricas:
# corpo < calca (pelvis/canela) < peitoral/saia (torso) e cano da bota (boot_cuff)
CLEARANCE = {
    "torso_x": 0.024,
    "torso_y": 0.024,
    "upperarm": 0.020,
    "lowerarm": 0.018,
    "hand": 0.008,
    "pelvis": 0.004,
    "upperleg": 0.014,
    "lowerleg": 0.012,
    "boot_cuff": 0.021,
}

# Forca de arredondamento cilindrico (puxa zonas amassadas/chatas para uma secao mais firme)
ROUND_STRENGTH = {
    "top": 0.28,
    "bottom": 0.30,
    "gloves": 0.32,
    "feet": 0.26,
    "helm": 0.0,
}

# Iteracoes de suavizacao Taubin (preserva volume e silhueta, tira amassados/calombos)
TAUBIN_ITERS = {
    "top": 6,
    "bottom": 5,
    "gloves": 5,
    "feet": 5,
    "helm": 4,
}


def smooth_1d(vals, passes=4):
    out = list(vals)
    n = len(out)
    if n < 3:
        return out
    for _ in range(passes):
        nxt = list(out)
        for i in range(n):
            a = out[max(0, i - 1)]
            b = out[i]
            c = out[min(n - 1, i + 1)]
            nxt[i] = (a + 2.0 * b + c) * 0.25
        out = nxt
    return out


def sample_1d(table, t):
    if not table:
        return 0.0
    t = max(0.0, min(1.0, t))
    f = t * (len(table) - 1)
    i = int(f)
    j = min(i + 1, len(table) - 1)
    return table[i] + (table[j] - table[i]) * (f - i)


def extract_hero_cylinders():
    """Extrai o envelope cilindrico exato do corpo do heroi (tronco + 8 segmentos de membros)."""
    bpy.ops.wm.open_mainfile(filepath=HERO_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    if rig.animation_data:
        rig.animation_data_clear()
    for pb in rig.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)

    keys = body.data.shape_keys.key_blocks
    for kb in keys[1:]:
        kb.value = LOOK.get(kb.name, 0.0)
    bpy.context.view_layer.update()

    deps = bpy.context.evaluated_depsgraph_get()
    b_eval = body.evaluated_get(deps)
    bm_mesh = b_eval.to_mesh()
    mw = body.matrix_world
    bcos = [mw @ v.co for v in bm_mesh.vertices]
    col = bm_mesh.color_attributes["Region"]
    reg_of_v = {}
    for poly in bm_mesh.polygons:
        c = col.data[poly.loop_indices[0]].color
        r = sum(1 << b for b in range(4) if c[b] > 0.5)
        for vi in poly.vertices:
            reg_of_v.setdefault(vi, set()).add(r)
    b_eval.to_mesh_clear()

    def bone_world(name):
        b = rig.data.bones[name]
        return rig.matrix_world @ b.head_local, rig.matrix_world @ b.tail_local

    # 1. Envelope eliptico do tronco (regioes 3=tronco, 4=quadril)
    torso_pts = [bcos[i] for i, rs in reg_of_v.items() if (3 in rs or 4 in rs) and abs(bcos[i].x) < 0.24]
    z0 = min(p.z for p in torso_pts)
    z1 = max(p.z for p in torso_pts)
    n_slices = 32
    rx_tab, ry_tab, cy_tab = [], [], []
    for k in range(n_slices):
        z = z0 + (z1 - z0) * k / (n_slices - 1)
        band = [p for p in torso_pts if abs(p.z - z) < 0.032]
        if len(band) < 6:
            band = [p for p in torso_pts if abs(p.z - z) < 0.07]
        xs = sorted(abs(p.x) for p in band)
        ys = sorted(p.y for p in band)
        rx = xs[int(len(xs) * 0.90)]
        y_lo = ys[int(len(ys) * 0.06)]
        y_hi = ys[int(len(ys) * 0.94)]
        rx_tab.append(rx)
        ry_tab.append((y_hi - y_lo) * 0.5)
        cy_tab.append((y_hi + y_lo) * 0.5)

    torso = {
        "z0": z0,
        "z1": z1,
        "rx": smooth_1d(rx_tab, 5),
        "ry": smooth_1d(ry_tab, 5),
        "cy": smooth_1d(cy_tab, 5),
    }

    # 2. Cilindros dos membros (eixo passando pelo centro real da pele + perfil de raio ao longo de u)
    limb_specs = {
        "upperarm.l": ("upperarm.l", (5,), 1),
        "upperarm.r": ("upperarm.r", (5,), -1),
        "lowerarm.l": ("lowerarm.l", (6,), 1),
        "lowerarm.r": ("lowerarm.r", (6,), -1),
        "upperleg.l": ("upperleg.l", (8,), 1),
        "upperleg.r": ("upperleg.r", (8,), -1),
        "lowerleg.l": ("lowerleg.l", (9,), 1),
        "lowerleg.r": ("lowerleg.r", (9,), -1),
    }
    limbs = {}
    for key, (bname, regs, side) in limb_specs.items():
        b0, b1 = bone_world(bname)
        pts = [bcos[i] for i, rs in reg_of_v.items() if any(r in rs for r in regs) and bcos[i].x * side > 0.02]
        ax_b = b1 - b0
        L_b = max(ax_b.length, 1e-4)
        dir_b = ax_b / L_b
        us = [((p - b0).dot(dir_b) / L_b, p) for p in pts]
        p_lo = [p for u, p in us if 0.12 <= u <= 0.35]
        p_hi = [p for u, p in us if 0.65 <= u <= 0.88]
        if len(p_lo) >= 4 and len(p_hi) >= 4:
            c0 = sum(p_lo, Vector()) / len(p_lo)
            c1 = sum(p_hi, Vector()) / len(p_hi)
            d = (c1 - c0).normalized()
            a0 = c0 + d * (b0 - c0).dot(d)
            a1 = c0 + d * (b1 - c0).dot(d)
        else:
            a0, a1 = b0, b1
        seg = a1 - a0
        L = max(seg.length, 1e-4)
        ax = seg / L
        # Perfil de raio ao longo de u in [0, 1]
        r_tab = []
        for k in range(16):
            u_tgt = k / 15.0
            rad_vals = []
            for p in pts:
                u = (p - a0).dot(ax) / L
                if abs(u - u_tgt) < 0.12:
                    v_rad = (p - a0) - ax * (p - a0).dot(ax)
                    rad_vals.append(v_rad.length)
            if rad_vals:
                rad_vals.sort()
                r_tab.append(rad_vals[int(len(rad_vals) * 0.85)])
            else:
                r_tab.append(0.055)
        limbs[key] = {
            "a0": a0,
            "a1": a1,
            "ax": ax,
            "L": L,
            "r": smooth_1d(r_tab, 4),
            "side": side,
        }

    bones = {
        "neck_z": bone_world("neck")[0].z,
        "hips_z": bone_world("hips")[0].z,
        "upperarm_l_z": bone_world("upperarm.l")[0].z,
        "lowerarm_l_z": bone_world("lowerarm.l")[0].z,
        "lowerleg_l_z": bone_world("lowerleg.l")[0].z,
        "foot_l_z": bone_world("foot.l")[0].z,
    }
    return {"torso": torso, "limbs": limbs, "bones": bones}


def project_to_segment(p, seg):
    d = p - seg["a0"]
    t = d.dot(seg["ax"])
    u = t / seg["L"]
    proj = seg["a0"] + seg["ax"] * t
    rad_vec = p - proj
    return u, rad_vec, rad_vec.length


def dominant_bone_name(ob, v):
    if not v.groups:
        return ""
    best = max(v.groups, key=lambda g: g.weight)
    return ob.vertex_groups[best.group].name


def apply_cylinder_fit(ob, slot, env):
    """Empurra zonas amassadas/pinçadas para fora do cilindro do corpo e arredonda a secao."""
    if slot == "helm":
        return 0

    me = ob.data
    mw = ob.matrix_world
    mw_inv = mw.inverted()
    torso = env["torso"]
    limbs = env["limbs"]
    bones = env["bones"]

    world_pts = [mw @ v.co for v in me.vertices]
    new_pts = [p.copy() for p in world_pts]
    pushed = 0
    round_k = ROUND_STRENGTH[slot]

    # Pre-calcula raio medio por fatia de cada membro para arredondamento suave (sem achatar detalhes grandes)
    seg_median_r = {}
    if slot in ("bottom", "gloves", "feet"):
        seg_names = (
            ("upperleg.l", "upperleg.r", "lowerleg.l", "lowerleg.r")
            if slot == "bottom"
            else ("lowerarm.l", "lowerarm.r")
            if slot == "gloves"
            else ("lowerleg.l", "lowerleg.r")
        )
        for sname in seg_names:
            seg = limbs[sname]
            bins = [[] for _ in range(12)]
            for i, p in enumerate(world_pts):
                if p.x * seg["side"] <= 0.01:
                    continue
                u, _, rlen = project_to_segment(p, seg)
                if -0.05 <= u <= 1.05:
                    bi = max(0, min(11, int(u * 12)))
                    bins[bi].append(rlen)
            med = []
            for b in bins:
                if b:
                    b.sort()
                    med.append(b[len(b) // 2])
                else:
                    med.append(0.0)
            seg_median_r[sname] = smooth_1d(med, 3)

    for i, v in enumerate(me.vertices):
        p = world_pts[i]
        bname = dominant_bone_name(ob, v)

        if slot == "top":
            # Decide se e manga (braco) ou tronco
            is_arm = (
                bname.startswith(("upperarm", "lowerarm", "hand"))
                or (abs(p.x) > 0.195 and p.z < bones["upperarm_l_z"] + 0.03)
            )
            if is_arm and abs(p.x) > 0.145:
                side = 1 if p.x >= 0 else -1
                sname = "upperarm.l" if side > 0 else "upperarm.r"
                seg = limbs[sname]
                u, rvec, rlen = project_to_segment(p, seg)
                if -0.15 <= u <= 1.10 and rlen > 1e-5:
                    # Peso suave da transicao ombro -> manga
                    w_arm = max(0.0, min(1.0, (abs(p.x) - 0.145) / 0.06))
                    r_skin = sample_1d(seg["r"], max(0.0, min(1.0, u)))
                    r_min = r_skin + CLEARANCE["upperarm"]
                    if rlen < r_min:
                        new_pts[i] = p + (rvec / rlen) * ((r_min - rlen) * w_arm)
                        pushed += 1
            else:
                # Tronco: cilindro/elipse do corpo + folga limpa
                if torso["z0"] - 0.04 <= p.z <= bones["neck_z"] + 0.02:
                    t = (p.z - torso["z0"]) / max(torso["z1"] - torso["z0"], 1e-4)
                    rx_b = sample_1d(torso["rx"], t)
                    ry_b = sample_1d(torso["ry"], t)
                    cy_b = sample_1d(torso["cy"], t)
                    # Garante que a elipse-alvo nunca fique chata (minimo D/W = 0.72)
                    ry_target = max(ry_b + CLEARANCE["torso_y"], (rx_b + CLEARANCE["torso_x"]) * 0.72)
                    rx_target = rx_b + CLEARANCE["torso_x"]
                    # Fade suave perto do pescoco para nao abrir demais a gola
                    w_neck = 1.0
                    if p.z > bones["neck_z"] - 0.05:
                        w_neck = max(0.25, 1.0 - (p.z - (bones["neck_z"] - 0.05)) / 0.09)
                    dx = p.x
                    dy = p.y - cy_b
                    ex = dx / max(rx_target, 1e-4)
                    ey = dy / max(ry_target, 1e-4)
                    ell = math.sqrt(ex * ex + ey * ey)
                    if 1e-4 < ell < 1.0:
                        scale = 1.0 + (1.0 / ell - 1.0) * w_neck
                        new_pts[i] = Vector((dx * scale, cy_b + dy * scale, p.z))
                        pushed += 1
                    elif ell >= 1.0 and ell < 1.35 and round_k > 0.0:
                        # Se frente/costas estiverem achatadas em relacao a largura, abre levemente em Y
                        if abs(ey) < 0.85 and abs(ex) < 0.75:
                            # Empurra levemente para fora para tirar concavidade/amassado no peito/costas
                            boost = (1.0 - abs(ey)) * 0.008 * round_k * w_neck
                            if abs(dy) > 1e-4:
                                new_pts[i] = Vector((p.x, p.y + math.copysign(boost, dy), p.z))

        elif slot == "gloves":
            side = 1 if p.x >= 0 else -1
            sname = "lowerarm.l" if side > 0 else "lowerarm.r"
            seg = limbs[sname]
            u, rvec, rlen = project_to_segment(p, seg)
            if -0.10 <= u <= 1.05 and rlen > 1e-5:
                r_skin = sample_1d(seg["r"], max(0.0, min(1.0, u)))
                # Maos (u > 0.92) tem folga menor para nao parecer luva de boxe
                clr = CLEARANCE["lowerarm"] if u <= 0.88 else CLEARANCE["hand"]
                r_min = r_skin + clr
                # Arredonda levemente para o raio mediano da fatia (tira pinçamento no cotovelo/pulso)
                med = sample_1d(seg_median_r.get(sname, []), max(0.0, min(1.0, u)))
                r_goal = max(r_min, rlen + (med - rlen) * round_k * 0.45 if med > rlen else rlen)
                if r_goal > rlen:
                    new_pts[i] = p + (rvec / rlen) * (r_goal - rlen)
                    pushed += 1

        elif slot == "bottom":
            side = 1 if p.x >= 0 else -1
            if p.z > bones["hips_z"] - 0.06:
                # Quadril / cintura: mantem rente ao corpo para nunca vazar por fora da saia/tabardo do top
                t = (p.z - torso["z0"]) / max(torso["z1"] - torso["z0"], 1e-4)
                rx_b = sample_1d(torso["rx"], max(0.0, t)) + CLEARANCE["pelvis"]
                ry_b = max(sample_1d(torso["ry"], max(0.0, t)) + CLEARANCE["pelvis"], rx_b * 0.70)
                cy_b = sample_1d(torso["cy"], max(0.0, t))
                dx, dy = p.x, p.y - cy_b
                ell = math.sqrt((dx / max(rx_b, 1e-4)) ** 2 + (dy / max(ry_b, 1e-4)) ** 2)
                if 1e-4 < ell < 1.0:
                    new_pts[i] = Vector((dx / ell, cy_b + dy / ell, p.z))
                    pushed += 1
            else:
                # Coxa ou canela (com fade suave perto do quadril para nao vazar no tabardo)
                use_lower = p.z < bones["lowerleg_l_z"]
                sname = ("lowerleg." if use_lower else "upperleg.") + ("l" if side > 0 else "r")
                seg = limbs[sname]
                u, rvec, rlen = project_to_segment(p, seg)
                if -0.10 <= u <= 1.05 and rlen > 1e-5:
                    r_skin = sample_1d(seg["r"], max(0.0, min(1.0, u)))
                    hip_fade = 1.0 if use_lower else max(0.10, min(1.0, (bones["hips_z"] - 0.09 - p.z) / 0.16))
                    clr = CLEARANCE["lowerleg"] if use_lower else CLEARANCE["upperleg"] * hip_fade
                    r_min = r_skin + clr
                    med = sample_1d(seg_median_r.get(sname, []), max(0.0, min(1.0, u)))
                    r_goal = max(r_min, rlen + (med - rlen) * round_k * 0.35 * hip_fade if med > rlen else rlen)
                    if r_goal > rlen:
                        new_pts[i] = p + (rvec / rlen) * (r_goal - rlen)
                        pushed += 1

        elif slot == "feet":
            # Acima do tornozelo: cano da bota em cilindro limpo em volta da canela
            if p.z > bones["foot_l_z"] + 0.04:
                side = 1 if p.x >= 0 else -1
                sname = "lowerleg.l" if side > 0 else "lowerleg.r"
                seg = limbs[sname]
                u, rvec, rlen = project_to_segment(p, seg)
                if 0.0 <= u <= 1.05 and rlen > 1e-5:
                    w_up = max(0.0, min(1.0, (p.z - (bones["foot_l_z"] + 0.04)) / 0.06))
                    r_skin = sample_1d(seg["r"], max(0.0, min(1.0, u)))
                    r_min = r_skin + CLEARANCE["boot_cuff"]
                    med = sample_1d(seg_median_r.get(sname, []), max(0.0, min(1.0, u)))
                    r_goal = max(r_min, rlen + (med - rlen) * round_k * 0.45 if med > rlen else rlen)
                    if r_goal > rlen:
                        new_pts[i] = p + (rvec / rlen) * ((r_goal - rlen) * w_up)
                        pushed += 1

    for v, p in zip(me.vertices, new_pts):
        v.co = mw_inv @ p
    me.update()
    return pushed


def taubin_smooth(ob, iterations=5, lam=0.42, mu=-0.44):
    """Suavizacao Taubin (preserva volume e silhueta, remove amassados/calombos do Hunyuan)."""
    if iterations <= 0:
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()

    # Mapeia vizinhos e trava vertices de borda para nao encolher golas/punhos/barras
    neighbors = []
    pinned = []
    for v in bm.verts:
        is_bnd = v.is_boundary or any(e.is_boundary for e in v.link_edges)
        pinned.append(is_bnd)
        neighbors.append([e.other_vert(v).index for e in v.link_edges])

    n = len(bm.verts)
    coords = [v.co.copy() for v in bm.verts]
    for _ in range(iterations):
        for factor in (lam, mu):
            nxt = [c.copy() for c in coords]
            for i in range(n):
                if pinned[i] or not neighbors[i]:
                    continue
                avg = Vector()
                for j in neighbors[i]:
                    avg += coords[j]
                avg /= len(neighbors[i])
                nxt[i] = coords[i] + (avg - coords[i]) * factor
            coords = nxt

    for v, c in zip(bm.verts, coords):
        v.co = c
    # Preserva a orientacao original das faces (malhas abertas nao devem usar recalc_face_normals)
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()

    # Shading suave (tira facetas amassadas mantendo quinas via normais limpas)
    me = ob.data
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()


def smooth_skin_weights(ob, slot):
    """Suaviza pesos dos ossos para evitar vincos/amassados na pose Idle e combate."""
    if slot == "helm" or not ob.vertex_groups:
        return

    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob

    # Suaviza pesos (principalmente na regiao de ombro/axila/peito do top)
    reps = 5 if slot == "top" else 3
    try:
        bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
        bpy.ops.object.vertex_group_smooth(
            group_select_mode="ALL",
            factor=0.5,
            repeat=reps,
            expand=0.0,
        )
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    finally:
        if bpy.context.object and bpy.context.object.mode != "OBJECT":
            bpy.ops.object.mode_set(mode="OBJECT")

    # Em membros bilaterais (bottom, gloves, feet), garante isolamento estrito L/R
    if slot in ("bottom", "gloves", "feet"):
        mw = ob.matrix_world
        gnames = {g.index: g.name for g in ob.vertex_groups}
        for v in ob.data.vertices:
            wx = (mw @ v.co).x
            if abs(wx) < 0.025:
                continue
            bad_sfx = ".r" if wx > 0 else ".l"
            removed = False
            for g in list(v.groups):
                if gnames.get(g.group, "").endswith(bad_sfx):
                    ob.vertex_groups[g.group].remove([v.index])
                    removed = True
            if removed:
                total = sum(g.weight for g in v.groups)
                if total > 1e-5:
                    for g in v.groups:
                        g.weight /= total


def polish_one_glb(set_name, slot, env):
    fname = f"{slot}__{set_name}.glb"
    out_path = os.path.join(OUTFITS_DIR, fname)
    if not os.path.exists(out_path):
        return False

    os.makedirs(BACKUP_DIR, exist_ok=True)
    bak_path = os.path.join(BACKUP_DIR, fname)
    if not os.path.exists(bak_path):
        shutil.copy2(out_path, bak_path)

    # Sempre parte do backup original para o polimento ser 100% reproduzivel
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=bak_path)

    rig = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if rig and rig.animation_data:
        rig.animation_data_clear()
    if rig:
        for pb in rig.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)

    target_meshes = [
        o for o in bpy.data.objects
        if o.type == "MESH" and len(o.data.vertices) > 100 and "pele" not in o.name.lower()
    ]
    if not target_meshes:
        print(f"SKIP {fname}: no main armor mesh found", flush=True)
        return False

    total_pushed = 0
    for ob in target_meshes:
        # 1. Alisa amassados/calombos preservando volume
        taubin_smooth(ob, iterations=TAUBIN_ITERS[slot], lam=0.40, mu=-0.42)
        # 2. Empurra para fora do cilindro do corpo ("cilindro dentro de outro")
        total_pushed += apply_cylinder_fit(ob, slot, env)
        # 3. Um passe leve final de Taubin para transicao sedosa apos o encaixe cilindrico
        taubin_smooth(ob, iterations=2, lam=0.35, mu=-0.36)
        # 4. Suaviza pesos dos ossos para nao vincar na pose Idle
        smooth_skin_weights(ob, slot)
        # Garante atributo de cor ativo para o exportador glTF
        if ob.data.color_attributes:
            ob.data.color_attributes.active_color = ob.data.color_attributes[0]

    # Seleciona todos os objetos originais (rig, malha da armadura, pele auxiliar, etc.)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.data.objects:
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    if rig:
        bpy.context.view_layer.objects.active = rig

    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_vertex_color="ACTIVE",
        export_active_vertex_color_when_no_material=True,
        export_skins=True,
        export_morph=False,
        export_def_bones=True,
    )
    kb = os.path.getsize(out_path) // 1024
    print(f"POLISHED {fname:28s} | pushed={total_pushed:5d} | {kb} KB", flush=True)
    return True


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--sets", type=str, default="", help="Comma-separated set names")
    ap.add_argument("--all", action="store_true", help="Polish all 10 Hunyuan sets")
    args = ap.parse_args(argv)

    if args.all:
        sets = list(ALL_TARGET_SETS)
    elif args.sets:
        sets = [s.strip() for s in args.sets.split(",") if s.strip()]
    else:
        sets = ["andarilho", "sombrio", "safira", "dragao"]

    print("Extracting hero body cylinders...", flush=True)
    env = extract_hero_cylinders()
    print(
        f"Torso Z=[{env['torso']['z0']:.3f}, {env['torso']['z1']:.3f}] | "
        f"chest rx={sample_1d(env['torso']['rx'], 0.65):.3f} ry={sample_1d(env['torso']['ry'], 0.65):.3f}",
        flush=True,
    )

    count = 0
    for s in sets:
        for slot in SLOTS:
            if polish_one_glb(s, slot, env):
                count += 1
    print(f"DONE: polished {count} armor GLBs across {len(sets)} sets.", flush=True)


if __name__ == "__main__":
    main()
