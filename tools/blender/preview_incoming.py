import bpy
import glob
import os
from mathutils import Vector

root = os.path.join(os.getcwd(), "docs", "art", "incoming_tripo")
for path in glob.glob(os.path.join(root, "houses", "*.fbx")):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.fbx(filepath=path)
    mesh = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
    print("PREVIEW", path, "materials", [m.name for m in mesh.data.materials])
    for mat in mesh.data.materials:
        if mat and mat.use_nodes:
            print("IMAGES", [(n.image.filepath if n.image else '') for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE'])
    camera_data = bpy.data.cameras.new('PreviewCamera')
    camera = bpy.data.objects.new('PreviewCamera', camera_data)
    bpy.context.collection.objects.link(camera)
    camera.location = (0, -2.2, 0.26)
    direction = Vector((0, 0, 0.26)) - camera.location
    camera.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    camera_data.type = 'ORTHO'
    camera_data.ortho_scale = 1.15
    bpy.context.scene.camera = camera
    light_data = bpy.data.lights.new('Area', 'AREA')
    light = bpy.data.objects.new('Area', light_data)
    bpy.context.collection.objects.link(light)
    light.location = (0, -1.0, 2.0)
    light_data.energy = 300
    bpy.context.scene.render.engine = 'BLENDER_EEVEE'
    bpy.context.scene.render.resolution_x = 1024
    bpy.context.scene.render.resolution_y = 650
    bpy.context.scene.render.resolution_percentage = 100
    bpy.context.scene.render.film_transparent = True
    bpy.context.scene.render.image_settings.file_format = 'PNG'
    bpy.context.scene.render.filepath = os.path.join(root, os.path.basename(os.path.dirname(path)) + '_preview.png')
    bpy.ops.render.render(write_still=True)
