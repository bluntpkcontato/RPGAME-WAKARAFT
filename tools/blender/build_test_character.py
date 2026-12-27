"""Personagem de teste do criador: antes/depois da cabeça anatômica (hero_head.py).

    blender -b -P tools/blender/build_test_character.py -- --antes   # fotografa o modelo atual
    blender -b -P tools/blender/build_test_character.py              # aplica e compara
Saída: docs/art/hero_creator/teste/
"""
import importlib.util
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, fn):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fn))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


hp = _load("hp", "build_hero_parts.py")
hb = hp.hb
sys.path.insert(0, HERE)
hh = _load("hero_head", "hero_head.py")
sys.modules["hero_head"] = hh
hr = _load("hero_hair", "hero_hair.py")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.join(hb.PROJECT, "docs", "art", "hero_creator", "teste")
VIEWS = [("frente", (0, -8, 1.685)), ("perfil", (-8, 0, 1.685)),
         ("tres_quartos", (-5.4, -5.9, 2.05)), ("costas", (0, 8, 1.685))]
ANTES = ["hair__baguncado", "beard__curta", "brow__grossa", "nose__reto", "top__camisa",
         "bottom__calca", "feet__botas"]


def shoot(prefix, parts, keys=None):
    os.makedirs(OUT, exist_ok=True)
    body = bpy.data.objects["Body"]
    rig = bpy.data.objects["HB_Rig"]
    hb.reset_pose(rig)
    objs = [o for o in bpy.data.objects if o.type == "MESH" and "__" in o.name]
    hp.apply_look(objs, body, parts, keys or {})
    hb.upd()
    cf = {o.name: o for o in bpy.data.objects if o.type == "CAMERA"}["Cam_Front"]
    paths = []
    for name, loc in VIEWS:
        cf.data.ortho_scale = 0.36
        cf.location = Vector(loc)
        hb.look_at(cf, (0, 0, 1.672))
        p = os.path.join(OUT, f"{prefix}_{name}.png")
        hb.render(cf, p, (640, 640))
        paths.append(p)
    cf.data.ortho_scale = 2.05
    cf.location = Vector((-5.4, -5.9, 2.4))
    hb.look_at(cf, (0, 0, 0.94))
    p = os.path.join(OUT, f"{prefix}_corpo.png")
    hb.render(cf, p, (560, 1000))
    return paths


def main():
    bpy.ops.wm.open_mainfile(filepath=hp.OUT_BLEND)
    if "--antes" in ARGS:
        shoot("antes", ANTES)
        return
    body = bpy.data.objects["Body"]
    # o SK_Hero_Modular.blend já sai com a cabeça nova (build_hero_parts.py)
    names = {o.name for o in bpy.data.objects}
    hair_n = "hair__baguncado" if "hair__baguncado" in names else "hair__teste"
    beard_n = "beard__cheia" if "beard__cheia" in names else "beard__teste"
    if not body.get("hero_head_refined"):
        head = hh.refine_head(body)
        rig = bpy.data.objects["HB_Rig"]
        col = bpy.data.collections["HB_Parts"]
        v, f = hr.hair_mesh(head)
        hp.rigid_head_part(hair_n, v, f, rig, col, hp.mat("Mat_Hair"))
        v, f = hr.beard_mesh(head)
        hp.rigid_head_part(beard_n, v, f, rig, col, hp.mat("Mat_Beard"))
    print("HT_VERTS", len(body.data.vertices), "TRIS",
          sum(len(p.vertices) - 2 for p in body.data.polygons))
    shoot("rosto", ["top__camisa", "bottom__calca", "feet__botas"])
    depois = shoot("depois", [hair_n, beard_n, "top__camisa", "bottom__calca",
                              "feet__botas"])
    rosto = [os.path.join(OUT, f"rosto_{n}.png") for n, _ in VIEWS]
    hb.compose([rosto, depois], os.path.join(OUT, "quatro_vistas.png"), (640, 640))
    antes = [os.path.join(OUT, f"antes_{n}.png") for n, _ in VIEWS[:3]]
    if all(os.path.exists(p) for p in antes):
        hb.compose([antes, depois[:3]], os.path.join(OUT, "comparacao_rosto.png"), (640, 640))
    if "--save" in ARGS:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "source", "SK_Hero_Test.blend"))


if __name__ == "__main__":
    main()
