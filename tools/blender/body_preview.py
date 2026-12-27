"""Ciclo rápido de modelagem do corpo, todo no Blender (sem exportar para o Godot).

Abre a base (SK_Humanoid_Base.blend), aplica a escultura do corpo (hero_body.py),
e renderiza 4 vistas ortográficas na mesma escala (frente, 3/4, perfil, costas),
corpo inteiro e tronco de perto, sem roupa, cabelo nem barba. Render Workbench com
cavidade e contorno: mostra a forma de verdade, sem truque de shader do jogo.
Salva também o .blend do estudo para abrir no Blender.

  blender -b -P tools/blender/body_preview.py -- <pasta de saída> [--sem-escultura]
"""
import importlib
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_humanoid_base as hb  # noqa: E402
import hero_body  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else os.path.join(HERE, "..", "..", "docs", "art", "hero_creator", "anatomia")
os.makedirs(OUT, exist_ok=True)

STYLE_KEYS = {"body_masculine": 1.0, "shoulders_wide": 0.8, "body_muscular": 0.35}

VIEWS = [("frente", (0, -1, 0)), ("tres_quartos", (0.7071, -0.7071, 0)),
         ("perfil", (1, 0, 0)), ("costas", (0, 1, 0))]


def setup_render():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "SINGLE"
    sh.single_color = (0.93, 0.74, 0.60)
    sh.show_cavity = True
    sh.cavity_type = "BOTH"
    sh.cavity_ridge_factor = 1.0
    sh.cavity_valley_factor = 1.4
    sh.show_object_outline = True
    sh.object_outline_color = (0.05, 0.04, 0.04)
    sh.show_shadows = False
    sc.display.render_aa = "16"
    sc.render.film_transparent = False
    sc.world.color = (0.36, 0.36, 0.35) if sc.world else None
    sc.render.resolution_x = 900
    sc.render.resolution_y = 1300
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"


def main():
    bpy.ops.wm.open_mainfile(filepath=hb.OUT_BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    hb.reset_pose(rig)
    if "--sem-escultura" not in ARGS:
        print("BP_BODY", hero_body.refine_body(body, rig))
        if "--sem-cabeca" not in ARGS:
            import hero_head
            hero_head.refine_head(body)
            print("BP_NECK", hero_body.smooth_neck(body))
        # mesmas passadas de proporção do jogo (perfil, cabeça/mãos/pés)
        import build_hero_parts as hp
        hp.stylize_depth([body], rig)
        if "--sem-escala" not in ARGS:
            hp.stylize([body], rig)
    # mesmas chaves de corpo que o jogo liga por padrão (hero_appearance.gd STYLE_BASE
    # + tipo de corpo masculino)
    for k, v in STYLE_KEYS.items():
        kb = body.data.shape_keys.key_blocks.get(k)
        if kb:
            kb.slider_max = max(kb.slider_max, v)
            kb.value = v
    for ob in bpy.data.objects:
        if ob.type == "MESH" and ob is not body:
            ob.hide_render = True
    # o contorno do Blender (Mat_Outline/Solidify) não entra na revisão da forma
    for m in body.modifiers:
        if m.type == "SOLIDIFY":
            m.show_render = False
    if not bpy.context.scene.world:
        bpy.context.scene.world = bpy.data.worlds.new("W")
    setup_render()
    sc = bpy.context.scene
    sc.display.shading.background_type = "WORLD" if hasattr(sc.display.shading, "background_type") else None
    cam_data = bpy.data.cameras.new("BP_Cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("BP_Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    shots = [("corpo", Vector((0, 0, 0.93)), 2.05), ("tronco", Vector((0, 0, 1.22)), 0.95)]
    if "--pescoco" in ARGS:
        shots = [("pescoco", Vector((0, 0, 1.55)), 0.45)]
    for tag, center, size in shots:
        cam_data.ortho_scale = size
        for name, d in VIEWS:
            dv = Vector(d).normalized()
            cam.location = center + dv * 6.0
            cam.rotation_euler = (-dv).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(OUT, f"bl_{tag}_{name}.png")
            bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "source", "SK_Body_Estudo.blend"),
                                compress=True)
    print("BP_DONE", OUT)


main()
