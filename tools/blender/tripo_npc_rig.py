"""Esqueleto e animações do Mixamo para os 8 moradores do Tripo.

Entrada: os .blend de tripo_npc_cut.py. Juntas achadas medindo a malha (braços pendurados
em A); pesos por distância ao osso com regiões (perna não puxa a outra, braço não puxa o
tronco); arma longa, cajado e besta presos na mão. Clipes: Idle, Walk, Talk.

blender -b -P tools/blender/tripo_npc_rig.py -- pasta_dos_blend pasta_saida nome [nome...]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hunyuan"))
import build_humanoid_base as hb  # noqa: E402
import elf_traveler_rig as elf  # noqa: E402

MIX = os.path.join(HERE, "..", "..", "docs", "art", "hero_creator", "mixamo")
CLIPS = [("Idle", "Breathing_Idle.fbx", True), ("Walk", "Walking.fbx", False),
         ("Talk", "water_gestures/happy hand gesture.fbx", True)]
# Golpe e magia de braço erguido rasgam manto e ombreira destes modelos: ficam de fora.
# Arma comprida presa na mão direita: "pau" = coluna em pé pela mão, "besta" = abaixo dela.
HOLDS = {"mage": "pau", "royal_halberd": "pau", "royal_crossbow": "besta"}


def band(vs, z0, z1, side, xmin=0.17, ymax=0.10):
    pts = [v for v in vs if z0 <= v.z < z1 and v.x * side > xmin and v.y < ymax]
    if not pts:
        return None
    xs = sorted(v.x for v in pts)
    ys = sorted(v.y for v in pts)
    # A borda de fora do braço é a mais confiável; o meio fica 5 cm para dentro.
    edge = xs[-1] if side > 0 else xs[0]
    return Vector((edge - side * 0.055, ys[len(ys) // 2], (z0 + z1) / 2))


def landmarks(ob):
    vs = [v.co.copy() for v in ob.data.vertices]
    H = max(v.z for v in vs)
    j = {"H": H}
    for s, side in (("l", 1), ("r", -1)):
        # Ombro, cotovelo e punho: faixas de altura do lado de fora; armas compridas e capa
        # atrapalham, então se a faixa fica longe demais usa a proporção.
        sh = band(vs, 0.74 * H, 0.78 * H, side, 0.12) or Vector((side * 0.2, 0, 0.76 * H))
        el = band(vs, 0.60 * H, 0.64 * H, side) or sh + Vector((side * 0.06, 0, -0.16 * H))
        wr = band(vs, 0.49 * H, 0.53 * H, side) or el + Vector((side * 0.04, 0, -0.11 * H))
        for p, lo, hi in ((sh, 0.15, 0.27), (el, 0.2, 0.36), (wr, 0.22, 0.40)):
            p.x = side * min(max(abs(p.x), lo), hi)
            p.y = min(max(p.y, -0.08), 0.06)
        sh.z = 0.80 * H
        j["sh." + s] = sh
        j["el." + s] = el
        j["wr." + s] = wr
        j["ti." + s] = wr + (wr - el).normalized() * 0.15
        legs = [v for v in vs if 0.18 * H < v.z < 0.34 * H and v.x * side > 0.02 and abs(v.x) < 0.3]
        kx = sum(v.x for v in legs) / len(legs) if legs else side * 0.11
        ky = sorted(v.y for v in legs)[len(legs) // 2] if legs else 0.0
        feet = [v for v in vs if v.z < 0.05 * H and v.x * side > 0.0 and abs(v.x) < 0.3]
        fx = sum(v.x for v in feet) / len(feet) if feet else kx
        front = min((v.y for v in feet), default=-0.15)
        j["hip." + s] = Vector((side * 0.10, 0.0, 0.50 * H))
        j["kn." + s] = Vector((kx, ky - 0.02, 0.28 * H))
        j["an." + s] = Vector((fx, ky + 0.03, 0.065 * H))
        j["ball." + s] = Vector((fx, front * 0.45, 0.018 * H))
        j["toe." + s] = Vector((fx, front, 0.012 * H))
    return j


def fit(rig, j):
    H = j["H"]
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    for b in list(eb):
        if any(b.name.startswith(p) for p in ("thumb", "index", "middle", "ring", "pinky", "handslot")):
            eb.remove(b)
    col = [0.53, 0.60, 0.70, 0.82, 0.86, 1.0]
    for name, a, b in zip(("hips", "spine", "chest", "neck", "head"), col, col[1:]):
        eb[name].head = Vector((0, 0.0, a * H))
        eb[name].tail = Vector((0, 0.0, b * H))
    for s in ("l", "r"):
        sh, el, wr, ti = j["sh." + s], j["el." + s], j["wr." + s], j["ti." + s]
        eb[f"shoulder.{s}"].head = Vector((0.03 if s == "l" else -0.03, 0, 0.78 * H))
        eb[f"shoulder.{s}"].tail = sh
        for name, a, b in ((f"upperarm.{s}", sh, el), (f"lowerarm.{s}", el, wr), (f"hand.{s}", wr, ti)):
            eb[name].head, eb[name].tail = a, b
        if f"wrist.{s}" in eb:
            eb[f"wrist.{s}"].head, eb[f"wrist.{s}"].tail = wr, wr + (ti - wr) * 0.3
        for name, a, b in ((f"upperleg.{s}", "hip", "kn"), (f"lowerleg.{s}", "kn", "an"),
                           (f"foot.{s}", "an", "ball"), (f"toes.{s}", "ball", "toe")):
            eb[name].head, eb[name].tail = j[a + "." + s], j[b + "." + s]
    for b in eb:
        b.roll = 0.0
    bpy.ops.object.mode_set(mode="OBJECT")


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length, t


def weights(rig, ob, name):
    me = ob.data
    ob.vertex_groups.clear()
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in rig.data.bones if b.use_deform and b.name != "root"}
    groups = {n: ob.vertex_groups.new(name=n) for n in bones}
    H = max(v.co.z for v in me.vertices)
    kind = HOLDS.get(name)
    hold = "r" if kind else None
    wrist = bones["hand.r"][0]
    legs_all = [bones[f"{k}.{s}"] for k in ("upperleg", "lowerleg", "foot") for s in "lr"]
    out = []
    for v in me.vertices:
        p = v.co
        side = "l" if p.x >= 0 else "r"
        arm = [f"shoulder.{side}", f"upperarm.{side}", f"lowerarm.{side}", f"hand.{side}"]
        d_arm = min(seg_dist(p, *bones[n])[0] for n in arm[1:])
        d_body = min(seg_dist(p, *bones[n])[0] for n in ("spine", "chest", "hips", "neck"))
        if kind and min(seg_dist(p, *l)[0] for l in legs_all) > 0.09 and d_body > 0.12 and (
                kind == "pau" and abs(p.x - wrist.x) < 0.065 and abs(p.y - wrist.y) < 0.09
                or kind == "besta" and p.x < wrist.x + 0.07 and 0.18 * H < p.z < wrist.z + 0.04):
            out.append({"hand.r": 1.0})
            continue
        if p.z > 0.84 * H:
            cand = ["head", "neck"]
        elif d_arm < d_body * 0.85 and p.z > 0.40 * H:
            cand = arm + ["chest"]
        elif p.z < 0.47 * H:
            legs = [f"upperleg.{side}", f"lowerleg.{side}", f"foot.{side}", f"toes.{side}"]
            # Saia, manto e capa no meio das pernas: metade quadril para não rasgar.
            cand = legs + ["hips"]
        else:
            cand = ["hips", "spine", "chest", "neck"]
        sc = {}
        for n in cand:
            d, _ = seg_dist(p, *bones[n])
            sc[n] = 1.0 / (d + 0.03) ** 4
        if p.z < 0.47 * H:
            between = abs(p.x) < 0.07 or p.y > 0.10    # meio da saia ou capa atrás
            if between:
                sc["hips"] = sum(sc.values()) * (1.6 if abs(p.x) < 0.04 else 0.7)
        tot = sum(sc.values())
        top = sorted(sc.items(), key=lambda kv: -kv[1])[:4]
        s2 = sum(w for _, w in top)
        out.append({k: w / s2 for k, w in top})
    adj = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        adj[a].append(b)
        adj[b].append(a)
    for _ in range(3):
        nxt = []
        for i, wd in enumerate(out):
            if len(wd) == 1 and hold and ("hand." + hold) in wd:
                nxt.append(wd)
                continue
            acc = {k: w * 2.0 for k, w in wd.items()}
            for jdx in adj[i]:
                for k, w in out[jdx].items():
                    acc[k] = acc.get(k, 0.0) + w * 0.35
            top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
            tot = sum(w for _, w in top)
            nxt.append({k: w / tot for k, w in top})
        out = nxt
    for i, wd in enumerate(out):
        for k, w in wd.items():
            if w > 0.004:
                groups[k].add([i], w, "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig


def check(rig, ob, path):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 300, 340
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.3
    sc.collection.objects.link(cam)
    sc.camera = cam
    shots = [("Idle", 0.0, 0), ("Walk", 0.25, 30), ("Walk", 0.75, 90), ("Talk", 0.3, 20), ("Talk", 0.6, -30), ("Walk", 0.5, 180)]
    for k, (clip, at, ang) in enumerate(shots):
        act = bpy.data.actions[clip]
        rig.animation_data.action = act
        sc.frame_set(round(1 + (act.frame_range[1] - 1) * at))
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 5, -math.cos(a) * 5, 1.05))
        cam.rotation_euler = (Vector((0, 0, 1.0)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{path}_{k}.png"
        bpy.ops.render.render(write_still=True)
    rig.animation_data.action = None


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    src, out, names = args[0], args[1], args[2:]
    for name in names:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "source", "SK_Hero_Tripo.blend"))
        rig = bpy.data.objects["HB_Rig"]
        rig.animation_data_clear()
        hb.reset_pose(rig)
        for o in list(bpy.data.objects):
            if o is not rig:
                bpy.data.objects.remove(o, do_unlink=True)
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        with bpy.data.libraries.load(os.path.join(src, name + ".blend")) as (data_from, data_to):
            data_to.objects = [name]
        ob = data_to.objects[0]
        bpy.context.scene.collection.objects.link(ob)
        for img in bpy.data.images:
            if not img.packed_file and img.filepath:
                try:
                    img.pack()
                except RuntimeError:
                    pass
        for mat in ob.data.materials:     # como export_incoming.py: fosco, sem metal nem normal
            shader = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.use_nodes else None
            for sock, value in (("Metallic", 0.0), ("Roughness", 0.86), ("Normal", None)):
                if shader is not None and shader.inputs.get(sock) is not None:
                    for link in list(shader.inputs[sock].links):
                        mat.node_tree.links.remove(link)
                    if value is not None:
                        shader.inputs[sock].default_value = value
        j = landmarks(ob)
        print("JUNTAS", name, {k: tuple(round(c, 2) for c in v) if isinstance(v, Vector) else round(v, 2) for k, v in j.items()}, flush=True)
        fit(rig, j)
        weights(rig, ob, name)
        for clip, file, plant in CLIPS:
            elf.retarget_mixamo_npc(rig, os.path.join(MIX, file), clip, plant=plant)
        rig.animation_data_create()
        rig.animation_data.action = None
        if len(args) and os.environ.get("NPC_CHECK"):
            check(rig, ob, os.path.join(os.environ["NPC_CHECK"], name))
        for clip, _, _ in CLIPS:
            tr = rig.animation_data.nla_tracks.new()
            tr.name = clip
            tr.strips.new(clip, 1, bpy.data.actions[clip]).name = clip
            tr.mute = True
        bpy.ops.object.select_all(action="DESELECT")
        for o in (rig, ob):
            o.select_set(True)
        bpy.context.view_layer.objects.active = rig
        os.makedirs(out, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", use_selection=True,
            export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True, export_morph=False,
            export_def_bones=True, export_image_format="JPEG")
        print("RIG_OK", name, os.path.getsize(os.path.join(out, name + ".glb")) // 1024, "KB", flush=True)


main()
