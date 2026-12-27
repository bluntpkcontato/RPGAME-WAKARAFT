"""Arco do Patrulheiro, passo 2 (Blender): monta a malha e exporta.

    blender -b -P tools/blender/ranger_bow.py

Precisa do relevo gerado por ranger_bow_relief.py. A corda não vai no modelo: o jogo a
desenha entre as duas amarras para ela acompanhar o puxão (created_hero_visual.gd).
"""
import os

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = os.path.join(ROOT, "docs", "art", "hero_creator", "armas")
OUT = os.path.join(ROOT, "assets", "weapons", "ranger_bow.glb")

data = np.load(os.path.join(DIR, "arco_malha.npz"))
bpy.ops.wm.read_factory_settings(use_empty=True)
mesh = bpy.data.meshes.new("Bow")
mesh.from_pydata(data["verts"].tolist(), [], data["faces"].tolist())
layer = mesh.uv_layers.new(name="UVMap")
uv = data["uv"]
for loop in mesh.loops:
    layer.data[loop.index].uv = uv[loop.vertex_index]
for polygon in mesh.polygons:
    polygon.use_smooth = True
mesh.validate()

image = bpy.data.images.load(os.path.join(DIR, "arco_textura.png"))
image.pack()
material = bpy.data.materials.new("Mat_Bow")
material.use_nodes = True
nodes = material.node_tree.nodes
bsdf = nodes["Principled BSDF"]
texture = nodes.new("ShaderNodeTexImage")
texture.image = image
material.node_tree.links.new(texture.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Roughness"].default_value = 0.8
mesh.materials.append(material)

bow = bpy.data.objects.new("Bow", mesh)
bpy.context.collection.objects.link(bow)
bpy.context.view_layer.objects.active = bow
bow.select_set(True)
modifier = bow.modifiers.new("Decimate", "DECIMATE")
modifier.ratio = 0.35
bpy.ops.object.modifier_apply(modifier=modifier.name)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=False,
                          export_image_format="AUTO")
print("ARCO_OK", OUT, len(bow.data.vertices), "vertices", os.path.getsize(OUT) // 1024, "KB")
