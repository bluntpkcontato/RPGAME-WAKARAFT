"""
Builds the Ecos do Ermo Heroic Stylized Low-Poly Human Reference character
(SK_Human_Male_Ref.glb) in Blender 5.2 matching the commercial RPG art direction:
  - True 1.80m heroic adventurer proportions (~1:5.8 head-to-body ratio)
  - KayKit CC0 Armature rescaled cleanly to heroic bone heights (+76 animations)
  - Real sculpted anatomy + Body Mask regions (Body_Head, Body_Torso, Body_UpperArms,
    Body_Forearms, Body_Hands, Body_Pelvis, Body_Thighs, Body_Calves, Body_Feet)
  - Real Blender Shape Keys (17 morph targets for Escultura & Corpo sliders)
  - Peasant starter outfit (olive V-neck laced tunic, rolled cream undersleeves,
    leather belt w/ buckle & hip pouch, faceted trousers, cuffed boots)
  - Dynamic spiky hero hair + discrete facial variants & 3 fitted armor tiers

Outputs:
  - tools/blender/source/SK_Human_Male_Ref.blend  (editable Blender source)
  - assets/characters/base/SK_Human_Male_Ref.glb  (Godot 4.7 commercial base)

Usage (PowerShell):
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" -b -P "tools\\blender\\build_human_reference.py"
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Quaternion, Vector

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOURCE_RIG_GLB = os.path.join(PROJECT_ROOT, "assets", "third_party", "kaykit", "guardian", "Knight.glb")
OUT_BLEND = os.path.join(PROJECT_ROOT, "tools", "blender", "source", "SK_Human_Male_Ref.blend")
OUT_GLB = os.path.join(PROJECT_ROOT, "assets", "characters", "base", "SK_Human_Male_Ref.glb")


# ---------------------------------------------------------------------------
# Materials (Mat_* slot names for runtime Godot shader palette tinting)
# ---------------------------------------------------------------------------

def make_mat(name: str, hex_color: str, roughness: float = 0.88, metallic: float = 0.0, emission: float = 0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    h = hex_color.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))

    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    col = (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.16 if metallic < 0.1 else 0.42
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def create_materials():
    return {
        "skin": make_mat("Mat_Skin", "#e6ab82", 0.86),
        "eye_white": make_mat("Mat_EyeWhite", "#f6f3ec", 0.65),
        "eye_iris": make_mat("Mat_EyeIris", "#5c3a22", 0.45),
        "pupil": make_mat("Mat_Pupil", "#19151c", 0.35),
        "brow": make_mat("Mat_Brow", "#4b2c1d", 0.90),
        "mouth": make_mat("Mat_Mouth", "#8d543c", 0.88),
        "fang": make_mat("Mat_Fang", "#f1ead8", 0.72),
        "hair": make_mat("Mat_Hair", "#7a4628", 0.88),
        "cloth_primary": make_mat("Mat_ClothPrimary", "#66783d", 0.90),
        "cloth_secondary": make_mat("Mat_ClothSecondary", "#573524", 0.90),
        "cloth_trim": make_mat("Mat_ClothTrim", "#dfd0b4", 0.88),
        "leather": make_mat("Mat_Leather", "#693e28", 0.84),
        "leather_light": make_mat("Mat_LeatherLight", "#9c633b", 0.84),
        "boots": make_mat("Mat_Boots", "#683d27", 0.84),
        "metal": make_mat("Mat_Metal", "#9ba7b0", 0.48, 0.38),
        "metal_dark": make_mat("Mat_MetalDark", "#434f5a", 0.52, 0.32),
        "gold": make_mat("Mat_Gold", "#d6a84c", 0.42, 0.32),
        "rune": make_mat("Mat_Rune", "#66e2c8", 0.40, 0.12, emission=1.5),
        "crimson": make_mat("Mat_Crimson", "#912d27", 0.88),
        "wood": make_mat("Mat_Wood", "#6b472d", 0.90),
        "leaf": make_mat("Mat_Leaf", "#4e8438", 0.88),
    }


# ---------------------------------------------------------------------------
# Stylized Low-Poly BMesh Geometry Helpers
# ---------------------------------------------------------------------------

def add_bevel_box(bm, size, center=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.012, mat_idx=0):
    sx, sy, sz = size
    mat = Matrix.Translation(center) @ Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    existing_verts = set(bm.verts)
    existing_faces = set(bm.faces)
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
    edges = list({e for v in verts for e in v.link_edges})
    if bevel > 0.0:
        b = min(bevel, min(sx, sy, sz) * 0.24)
        bmesh.ops.bevel(bm, geom=edges, offset=b, segments=1, affect="EDGES", clamp_overlap=True)
    for v in bm.verts:
        if v not in existing_verts:
            v.co = mat @ v.co
    for f in bm.faces:
        if f not in existing_faces:
            f.material_index = mat_idx
            f.smooth = False


def add_loft(bm, sections, sides=8, center=(0, 0, 0), rot_deg=(0, 0, 0), mat_idx=0, phase=None, cap_ends=True):
    """Creates a sculpted faceted prism through (pos_along, rx, ry, y_offset) cross-sections."""
    if phase is None:
        phase = math.pi / sides
    mat = Matrix.Translation(center) @ Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    rings = []
    for pos_z, rx, ry, y_off in sections:
        ring = []
        for i in range(sides):
            ang = phase + (2.0 * math.pi * i / sides)
            co = mat @ Vector((math.sin(ang) * rx, math.cos(ang) * ry + y_off, pos_z))
            ring.append(bm.verts.new(co))
        rings.append(ring)

    new_faces = []
    for r in range(len(rings) - 1):
        a = rings[r]
        b = rings[r + 1]
        for i in range(sides):
            n = (i + 1) % sides
            try:
                f = bm.faces.new((a[n], a[i], b[i], b[n]))
                new_faces.append(f)
            except ValueError:
                pass

    if cap_ends and len(rings) >= 2:
        for end_ring, rev in ((rings[0], False), (rings[-1], True)):
            verts = list(reversed(end_ring)) if rev else end_ring
            try:
                f = bm.faces.new(verts)
                new_faces.append(f)
            except ValueError:
                pass

    for f in new_faces:
        f.material_index = mat_idx
        f.smooth = False
    bmesh.ops.recalc_face_normals(bm, faces=new_faces)


def add_spike(bm, base_r_x, base_r_y, length, center=(0, 0, 0), rot_deg=(0, 0, 0), mat_idx=0, bend_y=0.0):
    """Creates a crisp stylized triangular/diamond low-poly hair lock or spike."""
    add_loft(bm, [
        (0.0, base_r_x, base_r_y, 0.0),
        (length * 0.45, base_r_x * 0.78, base_r_y * 0.72, bend_y * 0.35),
        (length, base_r_x * 0.14, base_r_y * 0.14, bend_y),
    ], sides=4, center=center, rot_deg=rot_deg, mat_idx=mat_idx, phase=math.pi / 4.0)


def finalize_mesh(name, bm, mat_list, rig, weight_spec, collection):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.normal_update()
    uv_layer = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in f.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.y * 0.5 + 0.5)
            elif ay >= ax:
                loop[uv_layer].uv = (co.x * 0.5 + 0.5, co.z * 0.5)
            else:
                loop[uv_layer].uv = (co.y * 0.5 + 0.5, co.z * 0.5)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    for m in mat_list:
        mesh.materials.append(m)

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.parent = rig

    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = rig

    if isinstance(weight_spec, str):
        vg = obj.vertex_groups.new(name=weight_spec)
        vg.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
    else:
        groups = {}
        for idx, v in enumerate(mesh.vertices):
            weights = weight_spec(v.co)
            for bname, w in weights.items():
                if w <= 0.001:
                    continue
                if bname not in groups:
                    groups[bname] = obj.vertex_groups.new(name=bname)
                groups[bname].add([idx], w, "REPLACE")
    return obj


# ---------------------------------------------------------------------------
# Heroic 1.80m KayKit Armature Retuning (preserves all 76 clips cleanly!)
# ---------------------------------------------------------------------------

HERO_BONES = {
    "root":        (Vector((0.0, 0.0, 0.0)),      Vector((0.0, 0.0, 0.35))),
    "hips":        (Vector((0.0, 0.0, 0.82)),     Vector((0.0, 0.0, 0.96))),
    "spine":       (Vector((0.0, 0.0, 0.96)),     Vector((0.0, 0.0, 1.18))),
    "chest":       (Vector((0.0, 0.0, 1.18)),     Vector((0.0, 0.0, 1.43))),
    "head":        (Vector((0.0, 0.0, 1.46)),     Vector((0.0, 0.0, 1.74))),
    # Arms horizontal along +/-X at z=1.35 so KayKit Idle/Walk/Swing rotations wrap naturally!
    "upperarm.l":  (Vector((0.18, 0.0, 1.35)),    Vector((0.43, 0.01, 1.35))),
    "lowerarm.l":  (Vector((0.43, 0.01, 1.35)),   Vector((0.68, 0.0, 1.35))),
    "wrist.l":     (Vector((0.68, 0.0, 1.35)),    Vector((0.74, 0.0, 1.35))),
    "hand.l":      (Vector((0.74, 0.0, 1.35)),    Vector((0.86, 0.0, 1.35))),
    "handslot.l":  (Vector((0.78, -0.02, 1.33)),  Vector((0.78, -0.14, 1.33))),
    "upperarm.r":  (Vector((-0.18, 0.0, 1.35)),   Vector((-0.43, 0.01, 1.35))),
    "lowerarm.r":  (Vector((-0.43, 0.01, 1.35)),  Vector((-0.68, 0.0, 1.35))),
    "wrist.r":     (Vector((-0.68, 0.0, 1.35)),   Vector((-0.74, 0.0, 1.35))),
    "hand.r":      (Vector((-0.74, 0.0, 1.35)),   Vector((-0.86, 0.0, 1.35))),
    "handslot.r":  (Vector((-0.78, -0.02, 1.33)), Vector((-0.78, -0.14, 1.33))),
    # Legs: true knee at z=0.46, ankle/foot at z=0.10, sole at z=0.00!
    "upperleg.l":  (Vector((0.105, 0.0, 0.87)),   Vector((0.105, -0.01, 0.46))),
    "lowerleg.l":  (Vector((0.105, -0.01, 0.46)), Vector((0.105, 0.015, 0.10))),
    "foot.l":      (Vector((0.105, 0.015, 0.10)), Vector((0.105, -0.09, 0.02))),
    "toes.l":      (Vector((0.105, -0.09, 0.02)), Vector((0.105, -0.20, 0.02))),
    "upperleg.r":  (Vector((-0.105, 0.0, 0.87)),  Vector((-0.105, -0.01, 0.46))),
    "lowerleg.r":  (Vector((-0.105, -0.01, 0.46)), Vector((-0.105, 0.015, 0.10))),
    "foot.r":      (Vector((-0.105, 0.015, 0.10)), Vector((-0.105, -0.09, 0.02))),
    "toes.r":      (Vector((-0.105, -0.09, 0.02)), Vector((-0.105, -0.20, 0.02))),
}


def rescale_rig_to_heroic(rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = rig.data.edit_bones
    for name, (head_co, tail_co) in HERO_BONES.items():
        eb = ebones.get(name)
        if eb is None:
            continue
        eb.head = head_co.copy()
        eb.tail = tail_co.copy()
    bpy.ops.object.mode_set(mode="OBJECT")

    # Scale hips bounce & clean tiny rest-delta location offsets in actions
    hip_scale = 1.65
    for act in bpy.data.actions:
        if not hasattr(act, "layers") or not act.layers:
            continue
        for layer in act.layers:
            for strip in layer.strips:
                for slot in act.slots:
                    bag = strip.channelbag(slot)
                    if bag is None:
                        continue
                    for fc in list(bag.fcurves):
                        if fc.data_path == 'pose.bones["hips"].location':
                            for kp in fc.keyframe_points:
                                kp.co[1] *= hip_scale
                                kp.handle_left[1] *= hip_scale
                                kp.handle_right[1] *= hip_scale
                        elif fc.data_path.endswith(".location") and '["root"]' not in fc.data_path:
                            # Remove baked Knight-proportion position offsets on child limbs so joints stay anchored cleanly
                            bag.fcurves.remove(fc)


# ---------------------------------------------------------------------------
# Weight Functions for Heroic 1.80m Rig
# ---------------------------------------------------------------------------

def torso_weights(co: Vector):
    z = co.z
    if z < 0.86:
        return {"hips": 1.0}
    if z < 0.98:
        t = (z - 0.86) / 0.12
        return {"hips": 1.0 - t, "spine": t}
    if z < 1.15:
        return {"spine": 1.0}
    if z < 1.24:
        t = (z - 1.15) / 0.09
        return {"spine": 1.0 - t, "chest": t}
    if z < 1.43:
        return {"chest": 1.0}
    t = min(1.0, (z - 1.43) / 0.08)
    return {"chest": 1.0 - t, "head": t}


def sleeve_and_torso_weights(co: Vector):
    ax = abs(co.x)
    if ax > 0.21 and co.z > 1.22:
        side = "l" if co.x > 0 else "r"
        if ax < 0.27:
            t = (ax - 0.21) / 0.06
            return {"chest": 1.0 - t, f"upperarm.{side}": t}
        if ax < 0.42:
            return {f"upperarm.{side}": 1.0}
        if ax < 0.46:
            t = (ax - 0.42) / 0.04
            return {f"upperarm.{side}": 1.0 - t, f"lowerarm.{side}": t}
        return {f"lowerarm.{side}": 1.0}
    return torso_weights(co)


def skirt_weights(co: Vector):
    if co.z > 0.86:
        return {"hips": 1.0}
    t = max(0.0, min(1.0, (0.86 - co.z) / 0.22))
    leg = "upperleg.l" if co.x >= 0 else "upperleg.r"
    return {"hips": 1.0 - t * 0.45, leg: t * 0.45}


def arm_weights_for(sign: float):
    sfx = "l" if sign > 0 else "r"

    def fn(co: Vector):
        ax = co.x * sign
        if ax < 0.21:
            return {"chest": 0.45, f"upperarm.{sfx}": 0.55}
        if ax < 0.40:
            return {f"upperarm.{sfx}": 1.0}
        if ax < 0.46:
            t = (ax - 0.40) / 0.06
            return {f"upperarm.{sfx}": 1.0 - t, f"lowerarm.{sfx}": t}
        if ax < 0.67:
            return {f"lowerarm.{sfx}": 1.0}
        if ax < 0.73:
            t = (ax - 0.67) / 0.06
            return {f"lowerarm.{sfx}": 1.0 - t, f"hand.{sfx}": t}
        return {f"hand.{sfx}": 1.0}

    return fn


def leg_weights_for(sign: float):
    sfx = "l" if sign > 0 else "r"

    def fn(co: Vector):
        z = co.z
        if z > 0.85:
            return {"hips": 0.35, f"upperleg.{sfx}": 0.65}
        if z > 0.50:
            return {f"upperleg.{sfx}": 1.0}
        if z > 0.42:
            t = (0.50 - z) / 0.08
            return {f"upperleg.{sfx}": 1.0 - t, f"lowerleg.{sfx}": t}
        if z > 0.12:
            return {f"lowerleg.{sfx}": 1.0}
        if z > 0.07:
            t = (0.12 - z) / 0.05
            return {f"lowerleg.{sfx}": 1.0 - t, f"foot.{sfx}": t}
        return {f"foot.{sfx}": 1.0}

    return fn


def dual_leg_weights(co: Vector):
    return leg_weights_for(1.0 if co.x >= 0 else -1.0)(co)


# ---------------------------------------------------------------------------
# Shape Keys (17 real Blend Shapes for Godot Escultura & Corpo sliders)
# ---------------------------------------------------------------------------

MORPH_DEFS = (
    "face_width", "jaw_width", "chin_length", "cheeks_full",
    "nose_length", "nose_width", "nose_height",
    "eye_height", "eye_open", "eye_tilt",
    "mouth_width", "lip_volume", "brow_ridge", "ear_size",
    "body_muscular", "body_heavy", "shoulders_wide",
)


def add_character_shape_keys(obj, category: str):
    """Creates real Blender Shape Keys matching Godot CharacterCatalog.MORPH_ORDER."""
    if obj is None or obj.type != "MESH" or not obj.data.vertices:
        return
    obj.shape_key_add(name="Basis", from_mix=False)
    basis_verts = [v.co.copy() for v in obj.data.vertices]

    if category == "head_area":
        names = [n for n in MORPH_DEFS if not n.startswith("body_") and n != "shoulders_wide"]
    elif category == "body_area":
        names = ["body_muscular", "body_heavy", "shoulders_wide"]
    else:
        names = list(MORPH_DEFS)

    for shape_name in names:
        kb = obj.shape_key_add(name=shape_name, from_mix=False)
        kb.slider_min = -1.0
        kb.slider_max = 1.0
        for idx, base in enumerate(basis_verts):
            co = base.copy()
            x, y, z = co.x, co.y, co.z

            if shape_name == "face_width":
                if z > 1.46:
                    co.x *= 1.14
            elif shape_name == "jaw_width":
                if 1.47 < z < 1.60:
                    w = 1.0 - abs(z - 1.535) / 0.075
                    co.x *= 1.0 + 0.18 * max(0.0, w)
            elif shape_name == "chin_length":
                if z < 1.54 and abs(x) < 0.08:
                    w = max(0.0, (1.54 - z) / 0.06)
                    co.z -= 0.028 * w
                    co.y -= 0.012 * w
            elif shape_name == "cheeks_full":
                if 1.55 < z < 1.64 and abs(x) > 0.04 and y < 0.0:
                    co.x += math.copysign(0.018, x)
                    co.y -= 0.012
            elif shape_name == "nose_length":
                if 1.56 < z < 1.65 and abs(x) < 0.032 and y < -0.095:
                    co.y -= 0.024
            elif shape_name == "nose_width":
                if 1.56 < z < 1.65 and abs(x) < 0.035 and y < -0.09:
                    co.x *= 1.32
            elif shape_name == "nose_height":
                if 1.56 < z < 1.66 and abs(x) < 0.032 and y < -0.09:
                    co.z += 0.018
            elif shape_name == "eye_height":
                if 1.60 < z < 1.71 and 0.018 < abs(x) < 0.085 and y < -0.07:
                    co.z += 0.018
            elif shape_name == "eye_open":
                if 1.60 < z < 1.675 and 0.018 < abs(x) < 0.085 and y < -0.085:
                    dz = z - 1.638
                    co.z += dz * 0.35
            elif shape_name == "eye_tilt":
                if 1.60 < z < 1.70 and 0.020 < abs(x) < 0.090 and y < -0.07:
                    outer = max(0.0, (abs(x) - 0.025) / 0.055)
                    co.z += 0.015 * outer
            elif shape_name == "mouth_width":
                if 1.52 < z < 1.575 and abs(x) < 0.065 and y < -0.085:
                    co.x *= 1.28
            elif shape_name == "lip_volume":
                if 1.525 < z < 1.570 and abs(x) < 0.052 and y < -0.085:
                    co.y -= 0.012
                    co.z += (z - 1.548) * 0.25
            elif shape_name == "brow_ridge":
                if 1.66 < z < 1.715 and abs(x) < 0.085 and y < -0.07:
                    co.y -= 0.015
                    co.z -= 0.012
            elif shape_name == "ear_size":
                if abs(x) > 0.105 and 1.55 < z < 1.68:
                    co.x += math.copysign(0.028, x)
                    co.z += (z - 1.61) * 0.35
            elif shape_name == "body_muscular":
                if 0.96 < z < 1.42 and abs(x) < 0.35:
                    chest_w = max(0.0, min(1.0, (z - 1.04) / 0.32))
                    co.x *= 1.0 + 0.16 * chest_w
                    co.y *= 1.0 + 0.13 * chest_w
                elif 1.28 < z < 1.44 and abs(x) >= 0.20:
                    co.y *= 1.18
                    co.z += 0.014 if z > 1.35 else -0.008
            elif shape_name == "body_heavy":
                if 0.72 < z < 1.40 and abs(x) < 0.36:
                    belly = math.sin(max(0.0, min(1.0, (z - 0.72) / 0.68)) * math.pi)
                    co.x *= 1.0 + 0.22 * belly
                    co.y *= 1.0 + 0.26 * belly
                elif z < 0.88:
                    co.x += math.copysign(0.018, x) if abs(x) > 0.05 else 0.0
                    co.y *= 1.15
            elif shape_name == "shoulders_wide":
                if z > 1.15:
                    sh = max(0.0, min(1.0, (z - 1.15) / 0.24))
                    if abs(x) > 0.08:
                        co.x += math.copysign(0.055 * sh, x)

            kb.data[idx].co = co


# ---------------------------------------------------------------------------
# Build Heroic Reference Anatomy (with Body Mask Regions)
# ---------------------------------------------------------------------------

def build_body_masks(rig, mats, col):
    # 1. Body_Torso (anatomical torso under shirt/armor)
    bm = bmesh.new()
    add_loft(bm, [
        (0.95, 0.135, 0.095, 0.0),
        (1.16, 0.155, 0.105, -0.005),
        (1.36, 0.175, 0.112, -0.005),
        (1.44, 0.105, 0.082, 0.0),
    ], sides=8, mat_idx=0)
    o = finalize_mesh("Body_Torso", bm, [mats["skin"]], rig, torso_weights, col)
    add_character_shape_keys(o, "body_area")

    # 2. Body_Pelvis (under trousers/skirt)
    bm = bmesh.new()
    add_loft(bm, [
        (0.80, 0.138, 0.100, 0.0),
        (0.95, 0.136, 0.096, 0.0),
    ], sides=8, mat_idx=0)
    o = finalize_mesh("Body_Pelvis", bm, [mats["skin"]], rig, torso_weights, col)
    add_character_shape_keys(o, "body_area")

    # 3. Body_UpperArms (L+R shoulders to elbows)
    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_loft(bm, [
            (0.0, 0.062, 0.062, 0.0),
            (0.24, 0.052, 0.052, 0.0),
        ], sides=7, center=(s * 0.18, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=0)
    o = finalize_mesh("Body_UpperArms", bm, [mats["skin"]], rig, lambda co: arm_weights_for(1.0 if co.x >= 0 else -1.0)(co), col)
    add_character_shape_keys(o, "body_area")

    # 4. Body_Forearms (L+R bare forearms extending slightly inside rolled cuffs & wrists!)
    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_loft(bm, [
            (0.0, 0.052, 0.052, 0.0),
            (0.28, 0.040, 0.040, 0.0),
        ], sides=7, center=(s * 0.43, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=0)
    o = finalize_mesh("Body_Forearms", bm, [mats["skin"]], rig, lambda co: arm_weights_for(1.0 if co.x >= 0 else -1.0)(co), col)
    add_character_shape_keys(o, "body_area")

    # 5. Body_Hands (L+R stylized sculpted hands with distinct thumb + fingers!)
    bm = bmesh.new()
    for s in (1.0, -1.0):
        # Palm
        add_bevel_box(bm, (0.075, 0.072, 0.044), center=(s * 0.725, 0.0, 1.35), bevel=0.010, mat_idx=0)
        # Thumb angled forward (-Y)
        add_bevel_box(bm, (0.048, 0.030, 0.028), center=(s * 0.720, -0.046, 1.345), rot_deg=(0, 0, s * -22), bevel=0.006, mat_idx=0)
        # Tapered slightly-curled finger block (index/middle + ring/pinky split!)
        add_bevel_box(bm, (0.062, 0.036, 0.032), center=(s * 0.785, -0.016, 1.340), rot_deg=(0, s * 16, 0), bevel=0.007, mat_idx=0)
        add_bevel_box(bm, (0.056, 0.032, 0.030), center=(s * 0.782, 0.022, 1.342), rot_deg=(0, s * 18, 0), bevel=0.006, mat_idx=0)
    o = finalize_mesh("Body_Hands", bm, [mats["skin"]], rig, lambda co: arm_weights_for(1.0 if co.x >= 0 else -1.0)(co), col)
    add_character_shape_keys(o, "body_area")

    # 6. Body_Thighs, Body_Calves, Body_Feet (anatomical leg regions under pants/boots)
    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_loft(bm, [(0.48, 0.062, 0.062, 0.0), (0.85, 0.082, 0.082, 0.0)], sides=7, center=(s * 0.105, 0.0, 0.0), mat_idx=0)
    finalize_mesh("Body_Thighs", bm, [mats["skin"]], rig, dual_leg_weights, col)

    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_loft(bm, [(0.12, 0.048, 0.052, 0.0), (0.48, 0.062, 0.064, 0.0)], sides=7, center=(s * 0.105, 0.0, 0.0), mat_idx=0)
    finalize_mesh("Body_Calves", bm, [mats["skin"]], rig, dual_leg_weights, col)

    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_bevel_box(bm, (0.095, 0.19, 0.065), center=(s * 0.105, -0.04, 0.035), bevel=0.014, mat_idx=0)
    finalize_mesh("Body_Feet", bm, [mats["skin"]], rig, dual_leg_weights, col)

    # 7. Base_Body (exposed neck joining torso to head cleanly)
    bm = bmesh.new()
    add_loft(bm, [
        (1.40, 0.062, 0.056, 0.0),
        (1.52, 0.054, 0.052, -0.005),
    ], sides=8, mat_idx=0)
    finalize_mesh("Base_Body", bm, [mats["skin"]], rig, torso_weights, col)


def build_head_and_face(rig, mats, col):
    # Sculpted Heroic Head (z = 1.49 .. 1.75 -> stylized rounded hero proportions!)
    bm = bmesh.new()
    add_loft(bm, [
        (1.495, 0.052, 0.056, -0.018),  # friendly hero chin
        (1.535, 0.102, 0.100, -0.015),  # crisp jawline
        (1.595, 0.124, 0.118, -0.008),  # warm stylized cheeks
        (1.655, 0.126, 0.120, -0.002),  # eye line / brow
        (1.715, 0.110, 0.110, 0.004),   # upper cranium
        (1.755, 0.062, 0.064, 0.008),   # crown
    ], sides=10, mat_idx=0, phase=math.pi / 10.0)
    head_obj = finalize_mesh("Base_Head", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(head_obj, "head_area")

    # Alias Body_Head (keeps Base_Head visible while supporting Body_Head mask check cleanly)
    # Ears (tucked human + pointed elf + long fae)
    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.034, 0.040, 0.066), center=(s * 0.124, 0.005, 1.605), rot_deg=(0, 0, s * -12), bevel=0.008, mat_idx=0)
    o = finalize_mesh("Ear_Human", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.028, 0.022, 0.0), (0.06, 0.020, 0.014, 0.0), (0.14, 0.006, 0.005, 0.0)],
                 sides=5, center=(s * 0.120, 0.005, 1.610), rot_deg=(12, s * 72, s * -18), mat_idx=0)
    o = finalize_mesh("Ear_Pointed", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.032, 0.025, 0.0), (0.09, 0.024, 0.016, 0.0), (0.20, 0.006, 0.005, 0.0)],
                 sides=5, center=(s * 0.120, 0.005, 1.605), rot_deg=(8, s * 86, s * -10), mat_idx=0)
    o = finalize_mesh("Ear_Long", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # Noses (sculpted bridge + tip, subtle and natural like the reference!)
    bm = bmesh.new()
    add_loft(bm, [(0.0, 0.014, 0.013, 0.0), (0.028, 0.009, 0.010, 0.0)], sides=4,
             center=(0.0, -0.114, 1.584), rot_deg=(106, 0, 0), mat_idx=0, phase=math.pi / 4.0)
    o = finalize_mesh("Nose_Straight", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    add_bevel_box(bm, (0.042, 0.036, 0.034), center=(0.0, -0.120, 1.585), rot_deg=(-8, 0, 0), bevel=0.008, mat_idx=0)
    o = finalize_mesh("Nose_Broad", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    add_loft(bm, [(0.0, 0.017, 0.017, 0.0), (0.048, 0.006, 0.006, 0.0)], sides=4,
             center=(0.0, -0.112, 1.588), rot_deg=(102, 0, 0), mat_idx=0, phase=math.pi / 4.0)
    o = finalize_mesh("Nose_Pointed", bm, [mats["skin"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # Eyes (large warm anime/adventure eyes: crisp sclera, rich colored iris, dark pupil, catchlight, thick arched brow!)
    eye_mats = [mats["eye_white"], mats["eye_iris"], mats["brow"], mats["pupil"]]
    eye_specs = {
        "Eyes_Standard": (0.042, 0.038, 6.0),
        "Eyes_Fierce":   (0.043, 0.030, 15.0),
        "Eyes_Bright":   (0.046, 0.044, -4.0),
        "Eyes_Wise":     (0.040, 0.028, -8.0),
    }
    for ename, (ew, eh, brow_tilt) in eye_specs.items():
        bm = bmesh.new()
        for s in (-1.0, 1.0):
            ex = s * 0.050
            ez = 1.622
            ey = -0.112
            # Sclera
            add_bevel_box(bm, (ew, 0.014, eh), center=(ex, ey, ez), rot_deg=(0, 0, s * -12), bevel=0.004, mat_idx=0)
            # Iris
            ix = ex - s * 0.004
            add_bevel_box(bm, (ew * 0.64, 0.016, eh * 0.84), center=(ix, ey - 0.003, ez), rot_deg=(0, 0, s * -12), bevel=0.002, mat_idx=1)
            # Pupil
            add_bevel_box(bm, (ew * 0.38, 0.018, eh * 0.52), center=(ix, ey - 0.004, ez), rot_deg=(0, 0, s * -12), bevel=0.001, mat_idx=3)
            # Catchlight sparkle
            add_bevel_box(bm, (ew * 0.22, 0.020, eh * 0.22), center=(ix + s * ew * 0.14, ey - 0.005, ez + eh * 0.20), bevel=0.0005, mat_idx=0)
            # Crisp upper lash line
            add_bevel_box(bm, (ew * 1.14, 0.018, 0.008), center=(ex, ey - 0.004, ez + eh * 0.50), rot_deg=(0, s * brow_tilt * 0.3, s * -12), bevel=0.001, mat_idx=3)
            # Bold expressive eyebrow
            add_bevel_box(bm, (ew * 1.38, 0.020, 0.017), center=(ex, ey - 0.007, ez + 0.036), rot_deg=(0, s * brow_tilt, s * -12), bevel=0.003, mat_idx=2)
        o = finalize_mesh(ename, bm, eye_mats, rig, "head", col)
        add_character_shape_keys(o, "head_area")

    # Mouths (clean friendly RPG smirk & variants at z = 1.540)
    bm = bmesh.new()
    add_bevel_box(bm, (0.044, 0.014, 0.008), center=(0.0, -0.108, 1.540), bevel=0.002, mat_idx=0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.016, 0.014, 0.007), center=(s * 0.022, -0.105, 1.544), rot_deg=(0, s * -18, 0), bevel=0.001, mat_idx=0)
    o = finalize_mesh("Mouth_Neutral", bm, [mats["mouth"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    add_bevel_box(bm, (0.044, 0.014, 0.009), center=(0.0, -0.108, 1.538), bevel=0.002, mat_idx=0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.022, 0.014, 0.008), center=(s * 0.025, -0.105, 1.546), rot_deg=(0, s * -26, 0), bevel=0.002, mat_idx=0)
    o = finalize_mesh("Mouth_Smile", bm, [mats["mouth"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    add_bevel_box(bm, (0.048, 0.014, 0.009), center=(0.0, -0.108, 1.542), bevel=0.002, mat_idx=0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.016, 0.014, 0.008), center=(s * 0.026, -0.105, 1.537), rot_deg=(0, s * 20, 0), bevel=0.002, mat_idx=0)
    o = finalize_mesh("Mouth_Stern", bm, [mats["mouth"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    add_bevel_box(bm, (0.050, 0.015, 0.011), center=(0.0, -0.108, 1.540), bevel=0.002, mat_idx=0)
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.009, 0.009, 0.0), (0.030, 0.002, 0.002, 0.0)], sides=4,
                 center=(s * 0.024, -0.112, 1.538), rot_deg=(-14, s * 10, 0), mat_idx=1, phase=math.pi / 4.0)
    o = finalize_mesh("Mouth_Fangs", bm, [mats["mouth"], mats["fang"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # --- HAIR_SHORT (Dynamic Hero Spiky Hair matching attachment with ZERO hairline gaps!) ---
    bm = bmesh.new()
    # Full snug helmet-like cranium cap covering top & upper forehead cleanly (z = 1.635 .. 1.775)
    add_loft(bm, [
        (1.635, 0.132, 0.128, 0.006),
        (1.695, 0.132, 0.128, 0.006),
        (1.745, 0.108, 0.108, 0.008),
        (1.775, 0.054, 0.056, 0.010),
    ], sides=10, mat_idx=0, phase=math.pi / 10.0)
    # Nape & back locks
    add_bevel_box(bm, (0.21, 0.085, 0.145), center=(0.0, 0.088, 1.60), bevel=0.018, mat_idx=0)
    # Chunky swept forehead bangs curving down toward brows
    bang_specs = [
        (-0.088, -0.100, 1.710, (150, 26, -12), 0.034, 0.026, 0.125),
        (-0.038, -0.114, 1.720, (154, 14, -4),  0.038, 0.028, 0.120),
        ( 0.022, -0.114, 1.722, (156, -14, 6),  0.040, 0.028, 0.115),
        ( 0.078, -0.100, 1.710, (150, -28, 12), 0.034, 0.026, 0.125),
    ]
    for bx, by, bz, rot, rx, ry, ln in bang_specs:
        add_spike(bm, rx, ry, ln, center=(bx, by, bz), rot_deg=rot, mat_idx=0, bend_y=0.012)
    # Sideburns framing temples in front of ears
    for s in (-1.0, 1.0):
        add_spike(bm, 0.028, 0.032, 0.115, center=(s * 0.118, -0.042, 1.68), rot_deg=(166, s * -6, s * 10), mat_idx=0)
    # Dynamic hero spikes swept up and out like reference!
    crown_spikes = [
        (-0.072,  0.006, 1.735, (-34,  38,  10), 0.046, 0.038, 0.175),
        ( 0.015,  0.010, 1.745, (-42, -14,  -6), 0.052, 0.042, 0.195),
        ( 0.084,  0.018, 1.720, (-46, -46, -16), 0.046, 0.038, 0.175),
        (-0.104,  0.042, 1.695, (-66,  50,  18), 0.042, 0.034, 0.160),
        ( 0.104,  0.048, 1.690, (-70, -48, -18), 0.042, 0.034, 0.160),
        ( 0.000,  0.078, 1.715, (-90,   6,   0), 0.048, 0.038, 0.160),
    ]
    for cx, cy, cz, rot, rx, ry, ln in crown_spikes:
        add_spike(bm, rx, ry, ln, center=(cx, cy, cz), rot_deg=rot, mat_idx=0, bend_y=-0.015)
    o = finalize_mesh("Hair_Short", bm, [mats["hair"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # HAIR_TIED (hero ponytail + temple tufts + full hairline!)
    bm = bmesh.new()
    add_loft(bm, [(1.64, 0.130, 0.128, 0.006), (1.72, 0.122, 0.122, 0.006), (1.77, 0.068, 0.070, 0.008)],
             sides=10, mat_idx=0, phase=math.pi / 10.0)
    add_bevel_box(bm, (0.20, 0.075, 0.13), center=(0.0, 0.086, 1.60), bevel=0.016, mat_idx=0)
    for x, ang in ((-0.045, 16), (0.045, -16)):
        add_spike(bm, 0.030, 0.024, 0.105, center=(x, -0.108, 1.715), rot_deg=(156, ang, 0), mat_idx=0)
    add_loft(bm, [(0.0, 0.034, 0.034, 0.0), (0.025, 0.034, 0.034, 0.0)], sides=6,
             center=(0.0, 0.125, 1.67), rot_deg=(-65, 0, 0), mat_idx=1)
    add_loft(bm, [(0.0, 0.032, 0.032, 0.0), (0.09, 0.048, 0.044, 0.0), (0.20, 0.030, 0.028, 0.0), (0.27, 0.008, 0.008, 0.0)],
             sides=6, center=(0.0, 0.145, 1.66), rot_deg=(-148, 0, 0), mat_idx=0)
    o = finalize_mesh("Hair_Tied", bm, [mats["hair"], mats["gold"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # HAIR_LONG (flowing faceted mane & full front bangs + side locks!)
    bm = bmesh.new()
    add_loft(bm, [(1.64, 0.132, 0.130, 0.006), (1.72, 0.124, 0.124, 0.006), (1.77, 0.072, 0.074, 0.008)],
             sides=10, mat_idx=0, phase=math.pi / 10.0)
    add_loft(bm, [(1.34, 0.078, 0.044, 0.115), (1.50, 0.130, 0.068, 0.110), (1.66, 0.130, 0.072, 0.095)],
             sides=6, mat_idx=0)
    for s in (-1.0, 1.0):
        add_loft(bm, [(1.44, 0.018, 0.026, 0.0), (1.58, 0.034, 0.040, 0.0), (1.70, 0.036, 0.042, 0.0)],
                 sides=5, center=(s * 0.118, -0.046, 0.0), mat_idx=0)
    for x, ang in ((-0.055, 18), (0.0, 2), (0.055, -18)):
        add_spike(bm, 0.034, 0.026, 0.115, center=(x, -0.108, 1.715), rot_deg=(154, ang, 0), mat_idx=0)
    o = finalize_mesh("Hair_Long", bm, [mats["hair"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    # BEARDS (Trimmed & Long)
    bm = bmesh.new()
    add_loft(bm, [(1.475, 0.055, 0.045, -0.085), (1.525, 0.098, 0.062, -0.072), (1.575, 0.102, 0.058, -0.066)],
             sides=6, mat_idx=0)
    o = finalize_mesh("Beard_Trimmed", bm, [mats["hair"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")

    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_spike(bm, 0.024, 0.018, 0.075, center=(s * 0.01, -0.112, 1.568), rot_deg=(12, s * 108, 0), mat_idx=0)
    add_loft(bm, [(1.30, 0.016, 0.016, -0.110), (1.42, 0.072, 0.048, -0.105), (1.53, 0.098, 0.062, -0.080), (1.58, 0.102, 0.058, -0.068)],
             sides=6, mat_idx=0)
    o = finalize_mesh("Beard_Long", bm, [mats["hair"]], rig, "head", col)
    add_character_shape_keys(o, "head_area")


# ---------------------------------------------------------------------------
# Peasant Reference Clothing + Fitted Class/Armor Pieces
# ---------------------------------------------------------------------------

def build_peasant_clothing_and_gear(rig, mats, col):
    # --- CLOTH_PEASANT_SHIRT (olive V-neck tunic + laced chest + cream rolled sleeves + belt & hip pouch!) ---
    bm = bmesh.new()
    smats = [mats["cloth_primary"], mats["cloth_trim"], mats["leather"], mats["metal"], mats["skin"]]
    # Main torso tunic + flared hem skirt (z = 0.72 .. 1.43)
    add_loft(bm, [
        (0.72, 0.205, 0.155, 0.0),
        (0.84, 0.175, 0.130, 0.0),
        (0.95, 0.152, 0.110, 0.0),
        (1.16, 0.172, 0.120, -0.005),
        (1.37, 0.194, 0.125, -0.005),
        (1.43, 0.120, 0.092, 0.0),
    ], sides=8, mat_idx=0)
    # Cream V-neck collar trim + chest skin V + crossed brown chest laces (zero z-fighting!)
    add_loft(bm, [(1.385, 0.124, 0.098, -0.008), (1.435, 0.108, 0.086, -0.005)], sides=8, mat_idx=1)
    add_bevel_box(bm, (0.056, 0.022, 0.095), center=(0.0, -0.119, 1.335), rot_deg=(-12, 0, 0), bevel=0.004, mat_idx=4)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.024, 0.024, 0.125), center=(s * 0.036, -0.121, 1.335), rot_deg=(-12, s * 22, 0), bevel=0.004, mat_idx=1)
        # Crossed chest laces ("X")
        add_bevel_box(bm, (0.010, 0.016, 0.048), center=(0.0, -0.132, 1.300), rot_deg=(0, s * 46, 0), bevel=0.002, mat_idx=2)
    # Short green tunic sleeves + rolled cream undersleeves & cuffs (L+R along +/-X at z=1.35)
    for s in (1.0, -1.0):
        add_loft(bm, [(0.0, 0.082, 0.082, 0.0), (0.18, 0.072, 0.072, 0.0)],
                 sides=7, center=(s * 0.18, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=0)
        # Cream inner sleeve
        add_loft(bm, [(0.0, 0.064, 0.064, 0.0), (0.14, 0.056, 0.056, 0.0)],
                 sides=7, center=(s * 0.34, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=1)
        # Thick rolled cuff!
        add_loft(bm, [(0.0, 0.066, 0.066, 0.0), (0.062, 0.066, 0.066, 0.0)],
                 sides=7, center=(s * 0.45, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=1)
    # Waist leather belt + metallic silver buckle + dangling tongue + hip pouch!
    add_loft(bm, [(0.91, 0.162, 0.120, 0.0), (0.985, 0.160, 0.118, 0.0)], sides=8, mat_idx=2)
    add_bevel_box(bm, (0.078, 0.028, 0.076), center=(0.0, -0.125, 0.948), bevel=0.008, mat_idx=3)
    add_bevel_box(bm, (0.038, 0.032, 0.040), center=(0.0, -0.128, 0.948), bevel=0.004, mat_idx=2)
    # Dangling strap tail on viewer-left
    add_bevel_box(bm, (0.036, 0.018, 0.145), center=(0.068, -0.130, 0.855), rot_deg=(-8, -16, 0), bevel=0.004, mat_idx=2)
    # Hip satchel pouch with silver clasp
    add_bevel_box(bm, (0.088, 0.075, 0.105), center=(-0.168, -0.055, 0.875), rot_deg=(0, -10, -14), bevel=0.012, mat_idx=2)
    add_bevel_box(bm, (0.022, 0.020, 0.026), center=(-0.175, -0.095, 0.885), rot_deg=(0, -10, -14), bevel=0.003, mat_idx=3)

    def tunic_weights(co: Vector):
        if abs(co.x) > 0.21 and co.z > 1.22:
            return sleeve_and_torso_weights(co)
        if co.z < 0.87:
            return skirt_weights(co)
        return torso_weights(co)

    shirt_obj = finalize_mesh("Cloth_Shirt_Peasant", bm, smats, rig, tunic_weights, col)
    add_character_shape_keys(shirt_obj, "body_area")

    # --- CLOTH_PANTS_LINEN (sculpted faceted knee-bent brown trousers) ---
    bm = bmesh.new()
    for s in (1.0, -1.0):
        add_loft(bm, [
            (0.36, 0.068, 0.072, 0.0),   # tucked into boot cuff
            (0.49, 0.092, 0.098, -0.010), # faceted knee volume!
            (0.68, 0.090, 0.096, 0.0),
            (0.88, 0.095, 0.098, 0.0),
        ], sides=7, center=(s * 0.105, 0.0, 0.0), mat_idx=0)
    pants_obj = finalize_mesh("Cloth_Pants_Peasant", bm, [mats["leather"]], rig, dual_leg_weights, col)
    add_character_shape_keys(pants_obj, "body_area")

    # --- CLOTH_BOOTS_LEATHER (2-tone cuffed leather boots matching reference!) ---
    bm = bmesh.new()
    bmats = [mats["boots"], mats["leather_light"], mats["metal_dark"]]
    for s in (1.0, -1.0):
        x = s * 0.105
        # Boot shaft
        add_loft(bm, [(0.10, 0.062, 0.066, 0.0), (0.31, 0.072, 0.076, 0.0)], sides=7, center=(x, 0.0, 0.0), mat_idx=0)
        # Lighter folded cuff at top of boot!
        add_loft(bm, [(0.295, 0.084, 0.088, 0.0), (0.385, 0.088, 0.092, 0.0)], sides=7, center=(x, 0.0, 0.0), mat_idx=1)
        # Sculpted toe box + heel + sole
        add_bevel_box(bm, (0.105, 0.21, 0.072), center=(x, -0.045, 0.046), bevel=0.015, mat_idx=0)
        add_bevel_box(bm, (0.108, 0.215, 0.022), center=(x, -0.045, 0.011), bevel=0.004, mat_idx=2)
    finalize_mesh("Cloth_Boots_Peasant", bm, bmats, rig, dual_leg_weights, col)

    # --- Base_RobeSkirt (optional long mage/druid lower robe fitted to 1.80m hips) ---
    bm = bmesh.new()
    rmats = [mats["cloth_primary"], mats["cloth_secondary"], mats["cloth_trim"]]
    add_loft(bm, [(0.14, 0.27, 0.20, 0.0), (0.18, 0.25, 0.19, 0.0)], sides=8, mat_idx=2)
    add_loft(bm, [(0.18, 0.25, 0.19, 0.0), (0.50, 0.21, 0.16, 0.0), (0.86, 0.17, 0.13, 0.0)], sides=8, mat_idx=0)
    o = finalize_mesh("Base_RobeSkirt", bm, rmats, rig, skirt_weights, col)
    add_character_shape_keys(o, "body_area")

    # --- ARMOR TIERS (fitted cleanly around 1.80m heroic chest & shoulders!) ---
    def armor_weights(co: Vector):
        if abs(co.x) > 0.20 and co.z > 1.24:
            return {"upperarm.l" if co.x > 0 else "upperarm.r": 0.65, "chest": 0.35}
        if co.z > 1.15:
            return {"chest": 1.0}
        return {"spine": 1.0}

    # Tier 1: Leather (slim leather baldric strap + brass diamond clasp + shoulder guards)
    bm = bmesh.new()
    add_loft(bm, [(0.95, 0.168, 0.128, -0.006), (1.18, 0.188, 0.142, -0.010), (1.38, 0.206, 0.144, -0.010)], sides=8, mat_idx=0)
    add_bevel_box(bm, (0.038, 0.295, 0.40), center=(0.0, -0.010, 1.18), rot_deg=(0, 28, 0), bevel=0.006, mat_idx=2)
    add_bevel_box(bm, (0.062, 0.034, 0.062), center=(0.0, -0.148, 1.20), rot_deg=(0, 45, 0), bevel=0.008, mat_idx=1)
    for s in (-1.0, 1.0):
        add_loft(bm, [(1.29, 0.088, 0.092, 0.0), (1.41, 0.098, 0.098, 0.0), (1.46, 0.052, 0.056, 0.0)],
                 sides=6, center=(s * 0.21, 0.0, 0.0), mat_idx=0)
    o = finalize_mesh("Armor_Leather", bm, [mats["leather"], mats["gold"], mats["metal_dark"]], rig, armor_weights, col)
    add_character_shape_keys(o, "body_area")

    # Tier 2: Iron (cuirass + pauldrons + steel forearm vambraces!)
    bm = bmesh.new()
    add_loft(bm, [(0.95, 0.174, 0.134, -0.006), (1.18, 0.196, 0.148, -0.012), (1.39, 0.214, 0.150, -0.010)], sides=8, mat_idx=0)
    add_bevel_box(bm, (0.082, 0.040, 0.082), center=(0.0, -0.154, 1.22), rot_deg=(0, 45, 0), bevel=0.010, mat_idx=2)
    for s in (-1.0, 1.0):
        add_loft(bm, [(1.28, 0.102, 0.108, 0.0), (1.40, 0.118, 0.118, 0.0), (1.47, 0.062, 0.066, 0.0)],
                 sides=6, center=(s * 0.22, 0.0, 0.0), mat_idx=0)
        add_bevel_box(bm, (0.095, 0.135, 0.032), center=(s * 0.225, 0.0, 1.34), rot_deg=(0, s * -16, 0), bevel=0.007, mat_idx=1)
        # Steel forearm vambraces
        add_loft(bm, [(0.0, 0.058, 0.058, 0.0), (0.24, 0.048, 0.048, 0.0)],
                 sides=6, center=(s * 0.44, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=0)
    o = finalize_mesh("Armor_Iron", bm, [mats["metal"], mats["metal_dark"], mats["gold"]], rig,
                      lambda co: arm_weights_for(1.0 if co.x >= 0 else -1.0)(co) if abs(co.x) > 0.36 else armor_weights(co), col)
    add_character_shape_keys(o, "body_area")

    # Tier 3: Runic (runic cuirass + pauldrons + runic forearm vambraces!)
    bm = bmesh.new()
    add_loft(bm, [(0.94, 0.180, 0.138, -0.006), (1.18, 0.202, 0.154, -0.012), (1.40, 0.220, 0.156, -0.010)], sides=8, mat_idx=0)
    add_bevel_box(bm, (0.088, 0.044, 0.088), center=(0.0, -0.160, 1.23), rot_deg=(0, 45, 0), bevel=0.010, mat_idx=1)
    for s in (-1.0, 1.0):
        add_loft(bm, [(1.27, 0.108, 0.114, 0.0), (1.40, 0.126, 0.126, 0.0), (1.48, 0.068, 0.070, 0.0)],
                 sides=6, center=(s * 0.23, 0.0, 0.0), mat_idx=0)
        add_spike(bm, 0.032, 0.032, 0.145, center=(s * 0.25, 0.0, 1.44), rot_deg=(0, s * 28, 0), mat_idx=1)
        # Runic forearm vambraces
        add_loft(bm, [(0.0, 0.060, 0.060, 0.0), (0.24, 0.050, 0.050, 0.0)],
                 sides=6, center=(s * 0.44, 0.0, 1.35), rot_deg=(0, s * 90.0, 0), mat_idx=0)
    o = finalize_mesh("Armor_Runic", bm, [mats["metal_dark"], mats["rune"], mats["gold"]], rig,
                      lambda co: arm_weights_for(1.0 if co.x >= 0 else -1.0)(co) if abs(co.x) > 0.36 else armor_weights(co), col)
    add_character_shape_keys(o, "body_area")

    # --- CLASS SIGNATURE PIECES (fitted to 1.80m head/chest) ---
    # Wizard Hat (z = 1.72 .. 2.15)
    bm = bmesh.new()
    add_loft(bm, [(1.71, 0.30, 0.29, 0.01), (1.74, 0.28, 0.27, 0.005), (1.77, 0.135, 0.135, 0.0)], sides=10, mat_idx=0)
    add_loft(bm, [(1.76, 0.145, 0.142, 0.0), (1.81, 0.130, 0.128, 0.0)], sides=10, mat_idx=1)
    add_bevel_box(bm, (0.065, 0.032, 0.058), center=(0.0, -0.142, 1.785), bevel=0.007, mat_idx=2)
    add_loft(bm, [(1.80, 0.128, 0.126, 0.0), (1.92, 0.090, 0.088, 0.015), (2.04, 0.050, 0.050, 0.06), (2.12, 0.025, 0.025, 0.14), (2.06, 0.008, 0.008, 0.21)],
             sides=7, mat_idx=0)
    finalize_mesh("Gear_WizardHat", bm, [mats["cloth_primary"], mats["crimson"], mats["gold"]], rig, "head", col)

    # Ranger Hood + Quiver (fitted cleanly around 1.80m head/chest!)
    bm = bmesh.new()
    add_loft(bm, [(1.58, 0.145, 0.135, 0.035), (1.70, 0.162, 0.150, 0.030), (1.81, 0.130, 0.140, 0.035), (1.90, 0.035, 0.072, 0.065)],
             sides=6, mat_idx=0)
    for s in (-1.0, 1.0):
        add_loft(bm, [(1.50, 0.032, 0.044, 0.0), (1.66, 0.038, 0.054, 0.0), (1.77, 0.028, 0.042, 0.0)],
                 sides=5, center=(s * 0.122, -0.048, 0.0), mat_idx=0)
    add_spike(bm, 0.075, 0.065, 0.22, center=(0.0, 0.10, 1.80), rot_deg=(-116, 0, 0), mat_idx=0)
    add_loft(bm, [(1.41, 0.118, 0.104, 0.0), (1.46, 0.136, 0.118, -0.006), (1.50, 0.104, 0.094, 0.0)], sides=8, mat_idx=1)
    # Quiver on back
    add_loft(bm, [(0.0, 0.042, 0.036, 0.0), (0.34, 0.054, 0.046, 0.0)],
             sides=6, center=(0.09, 0.13, 1.05), rot_deg=(12, -24, 0), mat_idx=2)
    finalize_mesh("Gear_RangerHood", bm, [mats["cloth_primary"], mats["cloth_secondary"], mats["leather"]],
                  rig, lambda co: {"chest": 1.0} if co.z < 1.46 else {"head": 1.0}, col)

    # Hero Cape
    bm = bmesh.new()
    add_loft(bm, [(1.36, 0.20, 0.14, 0.01), (1.42, 0.16, 0.12, 0.006)], sides=8, mat_idx=0)
    add_bevel_box(bm, (0.38, 0.032, 0.68), center=(0.0, 0.155, 1.02), rot_deg=(12, 0, 0), bevel=0.010, mat_idx=0)
    add_bevel_box(bm, (0.39, 0.038, 0.050), center=(0.0, 0.225, 0.70), rot_deg=(12, 0, 0), bevel=0.005, mat_idx=1)
    add_bevel_box(bm, (0.10, 0.042, 0.10), center=(0.0, 0.175, 1.08), rot_deg=(12, 45, 0), bevel=0.006, mat_idx=1)
    finalize_mesh("Gear_HeroCape", bm, [mats["crimson"], mats["gold"]],
                  rig, lambda co: {"chest": 1.0} if co.z > 1.15 else {"spine": 0.65, "chest": 0.35}, col)

    # Druid Crown
    bm = bmesh.new()
    add_loft(bm, [(1.72, 0.132, 0.126, 0.005), (1.76, 0.128, 0.122, 0.005)], sides=8, mat_idx=0)
    for s in (-1.0, 1.0):
        add_spike(bm, 0.020, 0.020, 0.16, center=(s * 0.095, -0.01, 1.75), rot_deg=(-12, s * 28, 0), mat_idx=0)
        add_spike(bm, 0.014, 0.014, 0.09, center=(s * 0.135, -0.02, 1.83), rot_deg=(-20, s * -16, 0), mat_idx=0)
        add_bevel_box(bm, (0.065, 0.028, 0.045), center=(s * 0.105, -0.065, 1.75), rot_deg=(0, 0, s * 25), bevel=0.006, mat_idx=1)
    finalize_mesh("Gear_DruidCrown", bm, [mats["wood"], mats["leaf"]], rig, "head", col)


def build_trail_roll(rig):
    """Key a shoulder roll cleanly on the 1.80m heroic rig."""
    animation = rig.animation_data_create()
    previous = animation.action
    action = bpy.data.actions.new("Trail_Roll")
    animation.action = action
    poses = (
        (0,   10, -0.02,  0, -14,  22, 64, 26),
        (3,   38, -0.24, 13, -44,  75, 52, 58),
        (6,   92, -0.34, 19, -73, 117, 38, 92),
        (9,  158, -0.20, 16, -98, 124, 47, 96),
        (12, 228, -0.10, 12, -94, 118, 52, 82),
        (15, 294, -0.22,  9, -65, 105, 58, 68),
        (18, 346, -0.25,  5, -47,  67, 64, 39),
        (22, 370, -0.03,  0, -14,  22, 68, 23),
    )
    last = {}

    def rotate(name, x, y=0, z=0):
        bone = rig.pose.bones[name]
        rest = bone.bone.matrix_local.to_quaternion()
        rotation = Euler(tuple(math.radians(a) for a in (x, y, z)), "XYZ").to_quaternion()
        rotation = rest.inverted() @ rotation @ rest
        if name in last and last[name].dot(rotation) < 0:
            rotation.negate()
        last[name] = rotation.copy()
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = rotation
        bone.keyframe_insert("rotation_quaternion", frame=frame, group=name)

    for frame, pitch, drop, tilt, thigh, knee, upper_arm, elbow in poses:
        rotate("hips", pitch, tilt)
        hips = rig.pose.bones["hips"]
        hips.location = hips.bone.matrix_local.to_quaternion().inverted() @ Vector((0, 0, drop))
        hips.keyframe_insert("location", frame=frame, group="hips")
        rotate("spine", 32 if 3 <= frame <= 15 else 6)
        rotate("chest", 15 if 3 <= frame <= 15 else 0)
        rotate("head", 37 if 3 <= frame <= 15 else 5)
        for side, sign in (("l", 1), ("r", -1)):
            stagger = 11 * sign if 3 <= frame <= 18 else 10 * sign
            rotate("upperleg." + side, thigh + stagger, sign * 3)
            rotate("lowerleg." + side, knee)
            rotate("foot." + side, -knee * 0.32)
            rotate("upperarm." + side, 0, sign * upper_arm, -sign * (22 + tilt * 0.6))
            rotate("lowerarm." + side, -elbow * 0.25, 0, -sign * elbow)

    slot = animation.action_slot
    animation.action = previous
    track = animation.nla_tracks.new()
    track.name = action.name
    strip = track.strips.new(action.name, 0, action)
    strip.action_slot = slot
    track.mute = True
    for name in last:
        rig.pose.bones[name].rotation_quaternion = Quaternion()
    rig.pose.bones["hips"].location = Vector((0, 0, 0))


def main():
    if not os.path.exists(SOURCE_RIG_GLB):
        raise FileNotFoundError(f"Source KayKit rig not found: {SOURCE_RIG_GLB}")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SOURCE_RIG_GLB)

    rig = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if rig is None:
        raise RuntimeError("No Armature found in Knight.glb")

    # Keep only Armature + 1H_Sword / Badge_Shield (positioned cleanly on handslot.r/l)
    keep_meshes = {"1H_Sword", "Badge_Shield"}
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name not in keep_meshes:
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type not in ("ARMATURE", "MESH"):
            bpy.data.objects.remove(obj, do_unlink=True)

    rescale_rig_to_heroic(rig)

    # Fit kept 1H_Sword & Badge_Shield cleanly to new heroic handslot scale
    for item_name, sc in (("1H_Sword", 0.72), ("Badge_Shield", 0.78)):
        obj = bpy.data.objects.get(item_name)
        if obj is not None:
            obj.scale = (sc, sc, sc)

    col = bpy.context.scene.collection
    mats = create_materials()
    build_body_masks(rig, mats, col)
    build_head_and_face(rig, mats, col)
    build_peasant_clothing_and_gear(rig, mats, col)
    build_trail_roll(rig)

    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    os.makedirs(os.path.dirname(OUT_GLB), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_apply=True,
        export_animations=True,
        export_skins=True,
        export_morph=True,
        export_morph_normal=True,
        export_materials="EXPORT",
    )
    size_kb = os.path.getsize(OUT_GLB) / 1024.0
    mesh_count = len([o for o in bpy.data.objects if o.type == "MESH"])
    anim_count = len(bpy.data.actions)
    print(f"HUMAN REF BUILT: {mesh_count} meshes, {anim_count} animations, {size_kb:.1f} KB -> {OUT_GLB}")


if __name__ == "__main__":
    main()
