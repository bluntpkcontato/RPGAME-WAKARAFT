"""Retratinhos dos bichinhos para a mochila (assets/ui/pets/<nome>.png).

    blender -b --factory-startup -P tools/blender/creature_icons.py
"""
import bpy, pathlib
from mathutils import Vector as V

ROOT = pathlib.Path(__file__).resolve().parents[2]
# centro do quadro (x, y, z) e tamanho, em metros
FACE = {"umbralisk": ((0, -.75, 1.45), 1.7), "vulpixor": ((0, -.5, 1.5), 1.55), "aeralon": ((0, -.4, 1.55), 1.25), "terragorn": ((0, .1, 1.75), 1.9),
        "aquorim": ((0, -.35, 1.05), 1.75), "lumira": ((0, -.3, 1.65), 1.85), "floragon": ((.05, -.5, 1.95), 1.8), "voltzir": ((0, -.6, 1.55), 1.5)}
for name, (at, size) in FACE.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT / f"docs/art/creatures/{name}_pintado.glb"))
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.view_settings.view_transform = "Standard"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = 160
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", size
    d = V((.62, -1, .22)).normalized()
    cam.location = V(at) + d * 10
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = str(ROOT / f"assets/ui/pets/{name}.png")
    bpy.ops.render.render(write_still=True)
