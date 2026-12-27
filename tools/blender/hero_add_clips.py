"""Acrescenta clipes do Mixamo ao herói sem refazer o corpo (1 min em vez de 20+).

Abre o .blend salvo pelo último bake (hero_hunyuan_body.py), passa os clipes para o
HB_Rig e exporta o SK_Hero_Modular.glb de novo.

    blender --background --python tools/blender/hero_add_clips.py
"""
import importlib.util
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
BLEND = os.path.join(PROJECT, "tools", "blender", "source", "SK_Hero_Hunyuan.blend")
MIXAMO = os.path.join(PROJECT, "docs", "art", "hero_creator", "mixamo")

# (ação, arquivo). O quadril acompanha o tombo (travel), diferente dos golpes.
CLIPS = (("Death", "bow/standing death backward 01.fbx"),
         ("GuardDeath", "sword/sword and shield death.fbx"))


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    hp = load("hp", os.path.join(HERE, "build_hero_parts.py"))
    mx = load("mixamo_retarget", os.path.join(HERE, "hunyuan", "mixamo_retarget.py"))
    bpy.ops.wm.open_mainfile(filepath=BLEND)
    rig = bpy.data.objects["HB_Rig"]
    body = bpy.data.objects["Body"]
    for act_name, fname in CLIPS:
        mx.retarget(hp.hb, rig, os.path.join(MIXAMO, fname), act_name, travel=True)
    parts = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == rig and o != body]
    print("HY_PARTS", len(parts), sorted(o.name for o in parts))
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    hp.export(rig, body, parts)
    print("HY_EXPORT", hp.OUT_GLB, round(os.path.getsize(hp.OUT_GLB) / 1024), "KB")


main()
