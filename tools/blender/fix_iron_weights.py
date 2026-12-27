"""Bind rigid iron arm plates to their anatomical segment, preserving UVs."""
import bpy
from pathlib import Path

root = Path(__file__).resolve().parents[2]
for slot in ("top", "gloves"):
    path = root / f"assets/characters/hero/outfits/{slot}__ferro.glb"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    changed = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        rig = obj.find_armature() or next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
        for vertex in obj.data.vertices:
            p = rig.matrix_world.inverted() @ obj.matrix_world @ vertex.co
            side = '.l' if p.x > 0 else '.r'
            upper = rig.data.bones['upperarm' + side]
            lower = rig.data.bones['lowerarm' + side]
            hand = rig.data.bones['hand' + side]
            axis = (hand.head_local - lower.head_local)
            along = (p - lower.head_local).dot(axis) / axis.length_squared
            arm_weight = sum(g.weight for g in vertex.groups
                if obj.vertex_groups[g.group].name.startswith(('upperarm', 'lowerarm', 'shoulder')))
            if slot == 'gloves' and along < 0.82:
                bone = 'lowerarm' + side
            elif slot == 'top' and arm_weight > 0.35 and abs(p.x) > 0.22:
                bone = 'upperarm' + side
            else:
                bone = None
            if bone:
                for group in obj.vertex_groups:
                    group.remove([vertex.index])
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([vertex.index], 1.0, 'REPLACE')
                changed += 1
            weights = [(g.group, max(0.0, g.weight)) for g in vertex.groups]
            total = sum(w for _, w in weights)
            if total > 0 and abs(total - 1) > 0.00001:
                changed += 1
                for group, weight in weights:
                    obj.vertex_groups[group].add([vertex.index], weight / total, 'REPLACE')
        # Keep the original triangles across shoulder seams. Deleting every
        # mixed-weight face opened visible holes in the cuirass; arm vertices
        # above are already rigidly attached while seam vertices retain blended
        # weights to deform smoothly with the torso.
    print("IRON_NORMALIZED", slot, changed, flush=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_animations=False,
                             export_skins=True, export_morph=False, export_image_format='AUTO')
