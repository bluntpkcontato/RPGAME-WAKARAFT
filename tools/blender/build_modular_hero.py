"""
Builds the Ecos do Ermo Heroic-Compact Modular Character base in Blender 5.2
directly onto the KayKit CC0 Armature + 50+ animations from Knight.glb.

Outputs:
  - assets/characters/modular_hero.blend  (editable Blender source)
  - assets/characters/modular_hero.glb    (Godot 4.7 rigged GLB with all animations)

Usage:
  & "C:\\Program Files\\Blender Foundation\\Blender 5.2\\blender.exe" -b -P "tools\\blender\\build_modular_hero.py"
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Matrix, Quaternion, Vector

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SOURCE_RIG_GLB = os.path.join(PROJECT_ROOT, "assets", "third_party", "kaykit", "guardian", "Knight.glb")
OUT_BLEND = os.path.join(PROJECT_ROOT, "tools", "blender", "source", "modular_hero.blend")
OUT_GLB = os.path.join(PROJECT_ROOT, "assets", "characters", "modular_hero.glb")


# ---------------------------------------------------------------------------
# Material library (named slots so Godot swaps colors at runtime in 0 ms)
# ---------------------------------------------------------------------------

def make_mat(name: str, hex_color: str, roughness: float = 0.92, metallic: float = 0.0, emission: float = 0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    h = hex_color.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    # Convert sRGB hex to linear for Blender
    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    col = (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.14 if metallic < 0.1 else 0.38
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = col
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat


def create_materials():
    return {
        "skin": make_mat("Mat_Skin", "#c98c61"),
        "eye_white": make_mat("Mat_EyeWhite", "#f4f1ea", 0.7),
        "eye_iris": make_mat("Mat_EyeIris", "#2f7ad6", 0.5),
        "pupil": make_mat("Mat_Pupil", "#141118", 0.4),
        "brow": make_mat("Mat_Brow", "#3b261e"),
        "mouth": make_mat("Mat_Mouth", "#5a3228"),
        "fang": make_mat("Mat_Fang", "#efe7d3", 0.75),
        "hair": make_mat("Mat_Hair", "#48312a"),
        "cloth_primary": make_mat("Mat_ClothPrimary", "#3c7660"),
        "cloth_secondary": make_mat("Mat_ClothSecondary", "#284b42"),
        "cloth_trim": make_mat("Mat_ClothTrim", "#d8b464"),
        "leather": make_mat("Mat_Leather", "#5a3b2a"),
        "boots": make_mat("Mat_Boots", "#312925"),
        "metal": make_mat("Mat_Metal", "#8d9fa8", 0.55, 0.25),
        "metal_dark": make_mat("Mat_MetalDark", "#434f5a", 0.55, 0.25),
        "gold": make_mat("Mat_Gold", "#d4a64a", 0.45, 0.25),
        "rune": make_mat("Mat_Rune", "#66e2c8", 0.4, 0.1, emission=1.6),
        "crimson": make_mat("Mat_Crimson", "#8c2b25"),
        "wood": make_mat("Mat_Wood", "#6a472e"),
        "leaf": make_mat("Mat_Leaf", "#4e8438"),
    }


# ---------------------------------------------------------------------------
# Low-poly procedural mesh primitives (crisp faceted look)
# ---------------------------------------------------------------------------

def add_bevel_box(bm, size, center=(0, 0, 0), rot_deg=(0, 0, 0), bevel=0.02, mat_idx=0):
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


def add_loft(bm, rings, sides=8, center=(0, 0, 0), rot_deg=(0, 0, 0), mat_idx=0, cap_bottom=True, cap_top=True, phase=0.0):
    """
    rings: list of (z, rx, ry, y_offset) in local Z-up coordinates.
    """
    mat = Matrix.Translation(center) @ Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    ring_verts = []
    for z, rx, ry, yo in rings:
        row = []
        for i in range(sides):
            a = phase + (2.0 * math.pi * i) / sides
            p = Vector((math.cos(a) * rx, math.sin(a) * ry + yo, z))
            row.append(bm.verts.new(mat @ p))
        ring_verts.append(row)

    for r in range(len(ring_verts) - 1):
        for i in range(sides):
            n = (i + 1) % sides
            f = bm.faces.new((ring_verts[r][i], ring_verts[r][n], ring_verts[r + 1][n], ring_verts[r + 1][i]))
            f.material_index = mat_idx
            f.smooth = False

    if cap_bottom:
        f = bm.faces.new(list(reversed(ring_verts[0])))
        f.material_index = mat_idx
        f.smooth = False
    if cap_top:
        f = bm.faces.new(ring_verts[-1])
        f.material_index = mat_idx
        f.smooth = False


def finalize_mesh(name: str, bm, materials, rig, bone_weights, collection):
    """
    bone_weights: either a single bone_name str (100% rigid skinning)
                  or a callable(co: Vector) -> dict[bone_name, weight]
    """
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False

    for mat in materials:
        mesh.materials.append(mat)

    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    obj.parent = rig
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = rig

    if isinstance(bone_weights, str):
        vg = obj.vertex_groups.new(name=bone_weights)
        vg.add([v.index for v in mesh.vertices], 1.0, "REPLACE")
    else:
        groups = {}
        for v in mesh.vertices:
            weights = bone_weights(v.co)
            for bname, w in weights.items():
                if w <= 0.0001:
                    continue
                if bname not in groups:
                    groups[bname] = obj.vertex_groups.new(name=bname)
                groups[bname].add([v.index], w, "REPLACE")
    return obj


# ---------------------------------------------------------------------------
# Heroic-Compact Modular Character Parts (aligned to KayKit Rig Z-up, front = -Y)
# KayKit bone heights:
#   hips: 0.406..0.598, spine: 0.598..0.973, chest: 0.973..1.224, head: 1.241..1.492
#   upperarm: (±0.212 -> ±0.454, z=1.107), lowerarm: (±0.454 -> ±0.713, z=1.107)
#   hand: (±0.787 -> ±0.899, z=1.107)
#   upperleg: (±0.171, z=0.519 -> 0.292), lowerleg: (z=0.292 -> 0.145), foot: (z=0.145 -> 0.026)
# ---------------------------------------------------------------------------

def build_body_parts(rig, mats, col):
    # 1. Base_Body (Heroic tunic torso + sash belt + buckle)
    bm = bmesh.new()
    mat_list = [mats["cloth_primary"], mats["cloth_secondary"], mats["leather"], mats["gold"], mats["skin"], mats["cloth_trim"]]
    # Neck
    add_loft(bm, [(1.17, 0.11, 0.10, 0.0), (1.30, 0.10, 0.095, 0.0)], sides=8, mat_idx=4)
    # Torso tunic (tapered heroic chest)
    add_loft(bm, [
        (0.42, 0.26, 0.18, 0.0),
        (0.56, 0.23, 0.16, 0.0),
        (0.74, 0.21, 0.155, 0.0),
        (0.98, 0.27, 0.185, -0.01),
        (1.18, 0.29, 0.185, -0.01),
        (1.23, 0.18, 0.14, 0.0),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    # Tunic skirt hem
    add_loft(bm, [
        (0.32, 0.29, 0.21, 0.0),
        (0.45, 0.265, 0.185, 0.0),
    ], sides=8, mat_idx=1, phase=math.pi / 8.0)
    # Collar V-lapels + trim
    add_loft(bm, [
        (1.17, 0.215, 0.165, -0.01),
        (1.24, 0.165, 0.135, -0.005),
    ], sides=8, mat_idx=5, phase=math.pi / 8.0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.075, 0.045, 0.19), center=(s * 0.085, -0.175, 1.09), rot_deg=(-8, s * 28, 0), bevel=0.01, mat_idx=5)
    # Leather belt + gold buckle + dual side pouches
    add_loft(bm, [
        (0.54, 0.255, 0.185, 0.0),
        (0.64, 0.25, 0.18, 0.0),
    ], sides=8, mat_idx=2, phase=math.pi / 8.0)
    add_bevel_box(bm, (0.12, 0.065, 0.105), center=(0.0, -0.19, 0.59), bevel=0.015, mat_idx=3)
    add_bevel_box(bm, (0.12, 0.115, 0.15), center=(0.245, -0.05, 0.535), rot_deg=(0, 8, -12), bevel=0.018, mat_idx=2)
    add_bevel_box(bm, (0.045, 0.03, 0.045), center=(0.255, -0.105, 0.56), rot_deg=(0, 8, -12), bevel=0.006, mat_idx=3)
    add_bevel_box(bm, (0.095, 0.095, 0.12), center=(-0.235, -0.02, 0.545), rot_deg=(0, -6, 10), bevel=0.015, mat_idx=2)

    def torso_weights(co: Vector):
        z = co.z
        if z < 0.56:
            return {"hips": 1.0}
        if z < 0.72:
            t = (z - 0.56) / 0.16
            return {"hips": 1.0 - t, "spine": t}
        if z < 0.96:
            return {"spine": 1.0}
        if z < 1.08:
            t = (z - 0.96) / 0.12
            return {"spine": 1.0 - t, "chest": t}
        return {"chest": 1.0}

    finalize_mesh("Base_Body", bm, mat_list, rig, torso_weights, col)

    # 2. Base_RobeSkirt (optional long mage/druid lower robe)
    bm = bmesh.new()
    rmats = [mats["cloth_primary"], mats["cloth_secondary"], mats["cloth_trim"]]
    add_loft(bm, [
        (0.11, 0.37, 0.29, 0.0),
        (0.16, 0.35, 0.27, 0.0),
    ], sides=8, mat_idx=2, phase=math.pi / 8.0)
    add_loft(bm, [
        (0.16, 0.35, 0.27, 0.0),
        (0.36, 0.30, 0.22, 0.0),
        (0.56, 0.25, 0.18, 0.0),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)

    def robe_weights(co: Vector):
        if co.z > 0.46:
            return {"hips": 1.0}
        t = max(0.0, min(1.0, (0.46 - co.z) / 0.35))
        side_bone = "upperleg.l" if co.x >= 0 else "upperleg.r"
        return {"hips": 1.0 - t * 0.65, side_bone: t * 0.65}

    finalize_mesh("Base_RobeSkirt", bm, rmats, rig, robe_weights, col)

    # 3. Base_Arms (sleeves, bracers, hands skinned cleanly to L/R arm chains)
    for side_name, sign in (("Left", 1.0), ("Right", -1.0)):
        suffix = "l" if sign > 0 else "r"
        bm = bmesh.new()
        amats = [mats["cloth_primary"], mats["leather"], mats["skin"], mats["cloth_trim"]]
        # Upper arm sleeve along X from ±0.22 to ±0.48
        add_loft(bm, [
            (0.0, 0.105, 0.105, 0.0),
            (0.25, 0.092, 0.092, 0.0),
        ], sides=7, center=(sign * 0.22, 0.0, 1.107), rot_deg=(0, sign * 90.0, 0), mat_idx=0)
        # Sleeve cuff
        add_loft(bm, [
            (0.0, 0.098, 0.098, 0.0),
            (0.06, 0.095, 0.095, 0.0),
        ], sides=7, center=(sign * 0.45, 0.0, 1.107), rot_deg=(0, sign * 90.0, 0), mat_idx=3)
        # Forearm leather bracer
        add_loft(bm, [
            (0.0, 0.085, 0.085, 0.0),
            (0.24, 0.072, 0.072, 0.0),
        ], sides=7, center=(sign * 0.50, 0.0, 1.107), rot_deg=(0, sign * 90.0, 0), mat_idx=1)
        # Sculpted stylized hand
        add_bevel_box(bm, (0.14, 0.11, 0.11), center=(sign * 0.81, -0.01, 1.10), bevel=0.025, mat_idx=2)

        def arm_weights(co: Vector, s=sign, sfx=suffix):
            ax = co.x * s
            if ax < 0.42:
                return {f"upperarm.{sfx}": 1.0}
            if ax < 0.50:
                t = (ax - 0.42) / 0.08
                return {f"upperarm.{sfx}": 1.0 - t, f"lowerarm.{sfx}": t}
            if ax < 0.72:
                return {f"lowerarm.{sfx}": 1.0}
            if ax < 0.78:
                t = (ax - 0.72) / 0.06
                return {f"lowerarm.{sfx}": 1.0 - t, f"hand.{sfx}": t}
            return {f"hand.{sfx}": 1.0}

        finalize_mesh(f"Base_Arm{side_name}", bm, amats, rig, arm_weights, col)

    # 4. Base_Legs (trousers + cuffed boots skinned to L/R leg chains)
    for side_name, sign in (("Left", 1.0), ("Right", -1.0)):
        suffix = "l" if sign > 0 else "r"
        bm = bmesh.new()
        lmats = [mats["cloth_secondary"], mats["boots"], mats["leather"]]
        x = sign * 0.171
        # Upper thigh trouser
        add_loft(bm, [
            (0.26, 0.10, 0.105, 0.0),
            (0.50, 0.12, 0.12, 0.0),
        ], sides=7, center=(x, 0.0, 0.0), mat_idx=0)
        # Folded boot cuff with pointed knee-guard flap (like Ranger/Wizard reference)
        add_loft(bm, [
            (0.21, 0.112, 0.116, 0.0),
            (0.29, 0.126, 0.130, 0.0),
        ], sides=7, center=(x, 0.0, 0.0), mat_idx=2)
        add_bevel_box(bm, (0.12, 0.04, 0.09), center=(x, -0.115, 0.27), rot_deg=(-14, 0, 0), bevel=0.01, mat_idx=2)
        # Boot shin
        add_loft(bm, [
            (0.08, 0.088, 0.095, 0.0),
            (0.22, 0.10, 0.105, 0.0),
        ], sides=7, center=(x, 0.0, 0.0), mat_idx=1)
        # Chunky adventure boot foot (facing -Y)
        add_bevel_box(bm, (0.17, 0.27, 0.11), center=(x, -0.055, 0.055), bevel=0.022, mat_idx=1)

        def leg_weights(co: Vector, sfx=suffix):
            z = co.z
            if z > 0.31:
                return {f"upperleg.{sfx}": 1.0}
            if z > 0.25:
                t = (0.31 - z) / 0.06
                return {f"upperleg.{sfx}": 1.0 - t, f"lowerleg.{sfx}": t}
            if z > 0.13:
                return {f"lowerleg.{sfx}": 1.0}
            return {f"foot.{sfx}": 1.0}

        finalize_mesh(f"Base_Leg{side_name}", bm, lmats, rig, leg_weights, col)

    # 5. Base_Head (Heroic-Compact sculpted V-jaw faceted head on `head` bone: z = 1.25..1.89)
    bm = bmesh.new()
    # Sculpted 8-sided head with tapered heroic chin, defined cheekbones, and clean face plane on -Y
    add_loft(bm, [
        (1.25, 0.105, 0.115, -0.025),  # tapered chin point
        (1.34, 0.205, 0.205, -0.02),   # defined jawline
        (1.48, 0.282, 0.265, -0.012),  # cheekbones & mid face
        (1.66, 0.298, 0.278, 0.0),     # brow / forehead
        (1.80, 0.248, 0.242, 0.005),   # upper cranium
        (1.89, 0.125, 0.125, 0.01),    # crown
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    finalize_mesh("Base_Head", bm, [mats["skin"]], rig, "head", col)


def build_facial_parts(rig, mats, col):
    # --- EARS (bound to `head`) ---
    # Human ears
    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.06, 0.08, 0.13), center=(s * 0.295, 0.01, 1.54), rot_deg=(0, 0, s * -10), bevel=0.015, mat_idx=0)
    finalize_mesh("Ear_Human", bm, [mats["skin"]], rig, "head", col)

    # Pointed Elf ears
    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (0.0, 0.055, 0.045, 0.0),
            (0.11, 0.042, 0.032, 0.0),
            (0.24, 0.012, 0.010, 0.0),
        ], sides=5, center=(s * 0.27, 0.01, 1.55), rot_deg=(12, s * 72, s * -18), mat_idx=0)
    finalize_mesh("Ear_Pointed", bm, [mats["skin"]], rig, "head", col)

    # Long Goblin/Fae ears
    bm = bmesh.new()
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (0.0, 0.065, 0.05, 0.0),
            (0.16, 0.05, 0.036, 0.0),
            (0.34, 0.012, 0.010, 0.0),
        ], sides=5, center=(s * 0.27, 0.01, 1.54), rot_deg=(8, s * 86, s * -10), mat_idx=0)
    finalize_mesh("Ear_Long", bm, [mats["skin"]], rig, "head", col)

    # --- NOSES (front face is -Y around y = -0.27, z = 1.50) ---
    bm = bmesh.new()
    add_bevel_box(bm, (0.065, 0.08, 0.105), center=(0.0, -0.275, 1.505), rot_deg=(-8, 0, 0), bevel=0.014, mat_idx=0)
    finalize_mesh("Nose_Straight", bm, [mats["skin"]], rig, "head", col)

    bm = bmesh.new()
    add_bevel_box(bm, (0.11, 0.095, 0.095), center=(0.0, -0.28, 1.495), rot_deg=(-4, 0, 0), bevel=0.018, mat_idx=0)
    finalize_mesh("Nose_Broad", bm, [mats["skin"]], rig, "head", col)

    bm = bmesh.new()
    add_loft(bm, [
        (0.0, 0.045, 0.05, 0.0),
        (0.11, 0.015, 0.015, 0.0),
    ], sides=4, center=(0.0, -0.255, 1.515), rot_deg=(100, 0, 0), mat_idx=0, phase=math.pi / 4.0)
    finalize_mesh("Nose_Pointed", bm, [mats["skin"]], rig, "head", col)

    # --- EYES (sclera + colored iris + dark pupil + specular catchlight + lash + angled brow) ---
    eye_mats = [mats["eye_white"], mats["eye_iris"], mats["brow"], mats["pupil"]]
    eye_specs = {
        "Eyes_Standard": (0.084, 0.076, 3.0),
        "Eyes_Fierce": (0.088, 0.060, 16.0),
        "Eyes_Bright": (0.096, 0.092, -6.0),
        "Eyes_Wise": (0.078, 0.056, -10.0),
    }
    for ename, (ew, eh, brow_tilt) in eye_specs.items():
        bm = bmesh.new()
        for s in (-1.0, 1.0):
            ex = s * 0.108
            # Sclera backing
            add_bevel_box(bm, (ew, 0.020, eh), center=(ex, -0.266, 1.564), bevel=0.004, mat_idx=0)
            # Iris (recolorable via Mat_EyeIris!)
            ix = ex - s * 0.007
            add_bevel_box(bm, (ew * 0.62, 0.024, eh * 0.78), center=(ix, -0.271, 1.562), bevel=0.003, mat_idx=1)
            # Deep pupil core
            add_bevel_box(bm, (ew * 0.32, 0.026, eh * 0.44), center=(ix, -0.274, 1.562), bevel=0.002, mat_idx=3)
            # Crisp catchlight sparkle (gives instant anime/RPG life!)
            add_bevel_box(bm, (ew * 0.20, 0.028, eh * 0.22), center=(ix + s * ew * 0.14, -0.276, 1.562 + eh * 0.18), bevel=0.001, mat_idx=0)
            # Upper eyelid lash line
            add_bevel_box(bm, (ew * 1.08, 0.028, 0.016), center=(ex, -0.275, 1.564 + eh * 0.48), rot_deg=(0, s * brow_tilt * 0.35, 0), bevel=0.002, mat_idx=3)
            # Expressive sculpted brow ridge
            add_bevel_box(bm, (ew * 1.28, 0.036, 0.032), center=(ex, -0.278, 1.628), rot_deg=(0, s * brow_tilt, 0), bevel=0.006, mat_idx=2)
        finalize_mesh(ename, bm, eye_mats, rig, "head", col)

    # --- MOUTHS (front face y = -0.26, z = 1.40) ---
    bm = bmesh.new()
    add_bevel_box(bm, (0.115, 0.025, 0.024), center=(0.0, -0.258, 1.405), bevel=0.004, mat_idx=0)
    finalize_mesh("Mouth_Neutral", bm, [mats["mouth"]], rig, "head", col)

    bm = bmesh.new()
    add_bevel_box(bm, (0.085, 0.025, 0.024), center=(0.0, -0.258, 1.398), bevel=0.004, mat_idx=0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.048, 0.025, 0.024), center=(s * 0.056, -0.255, 1.412), rot_deg=(0, s * -22, 0), bevel=0.004, mat_idx=0)
    finalize_mesh("Mouth_Smile", bm, [mats["mouth"]], rig, "head", col)

    bm = bmesh.new()
    add_bevel_box(bm, (0.125, 0.026, 0.026), center=(0.0, -0.258, 1.41), bevel=0.004, mat_idx=0)
    for s in (-1.0, 1.0):
        add_bevel_box(bm, (0.035, 0.025, 0.022), center=(s * 0.068, -0.254, 1.398), rot_deg=(0, s * 20, 0), bevel=0.004, mat_idx=0)
    finalize_mesh("Mouth_Stern", bm, [mats["mouth"]], rig, "head", col)

    bm = bmesh.new()
    add_bevel_box(bm, (0.13, 0.026, 0.028), center=(0.0, -0.258, 1.402), bevel=0.004, mat_idx=0)
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.024, 0.022, 0.0), (0.082, 0.006, 0.006, 0.0)], sides=4,
                 center=(s * 0.062, -0.27, 1.395), rot_deg=(-14, s * 10, 0), mat_idx=1, phase=math.pi / 4.0)
    finalize_mesh("Mouth_Fangs", bm, [mats["mouth"], mats["fang"]], rig, "head", col)

    # --- HAIRS (sculpted faceted low-poly locks) ---
    # Hair_Short (heroic spiky crown + bangs, like Assassin/Guardian reference)
    bm = bmesh.new()
    add_loft(bm, [
        (1.64, 0.325, 0.305, 0.02),
        (1.80, 0.315, 0.295, 0.02),
        (1.93, 0.21, 0.20, 0.02),
        (1.98, 0.09, 0.09, 0.02),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    # Back cap
    add_bevel_box(bm, (0.50, 0.16, 0.34), center=(0.0, 0.22, 1.56), bevel=0.04, mat_idx=0)
    # Front bangs tufts
    for x, ang, h in ((-0.16, 18, 0.16), (-0.04, 8, 0.19), (0.09, -12, 0.17), (0.20, -24, 0.14)):
        add_loft(bm, [(0.0, 0.068, 0.055, 0.0), (h, 0.015, 0.015, 0.0)], sides=4,
                 center=(x, -0.275, 1.74), rot_deg=(165, ang, 0), mat_idx=0, phase=math.pi / 4.0)
    # Top dynamic tuft
    add_loft(bm, [(0.0, 0.09, 0.08, 0.0), (0.18, 0.02, 0.02, 0.0)], sides=5,
             center=(0.04, 0.02, 1.90), rot_deg=(-35, -18, 0), mat_idx=0)
    finalize_mesh("Hair_Short", bm, [mats["hair"]], rig, "head", col)

    # Hair_Tied (top knot / braided back tail)
    bm = bmesh.new()
    add_loft(bm, [
        (1.66, 0.32, 0.30, 0.015),
        (1.82, 0.30, 0.28, 0.015),
        (1.94, 0.17, 0.16, 0.02),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    add_bevel_box(bm, (0.48, 0.15, 0.30), center=(0.0, 0.21, 1.58), bevel=0.035, mat_idx=0)
    # Tie band + ponytail sweeping back
    add_loft(bm, [(0.0, 0.085, 0.085, 0.0), (0.06, 0.085, 0.085, 0.0)], sides=6,
             center=(0.0, 0.30, 1.66), rot_deg=(-65, 0, 0), mat_idx=1)
    add_loft(bm, [
        (0.0, 0.075, 0.075, 0.0),
        (0.18, 0.115, 0.105, 0.0),
        (0.42, 0.085, 0.075, 0.0),
        (0.56, 0.02, 0.02, 0.0),
    ], sides=6, center=(0.0, 0.33, 1.64), rot_deg=(-148, 0, 0), mat_idx=0)
    finalize_mesh("Hair_Tied", bm, [mats["hair"], mats["gold"]], rig, "head", col)

    # Hair_Long (flowing faceted mane & side locks, tucked cleanly under hats/hoods)
    bm = bmesh.new()
    add_loft(bm, [
        (1.64, 0.315, 0.295, 0.025),
        (1.79, 0.30, 0.28, 0.025),
        (1.89, 0.18, 0.17, 0.025),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    # Flowing back mane with angular diamond layers
    add_loft(bm, [
        (1.06, 0.16, 0.09, 0.24),
        (1.26, 0.30, 0.14, 0.24),
        (1.52, 0.33, 0.14, 0.22),
        (1.72, 0.29, 0.13, 0.18),
    ], sides=6, mat_idx=0)
    # Side locks framing the face
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (1.26, 0.035, 0.045, 0.0),
            (1.48, 0.072, 0.080, 0.0),
            (1.69, 0.075, 0.082, 0.0),
        ], sides=5, center=(s * 0.255, -0.09, 0.0), mat_idx=0)
    for x, ang in ((-0.12, 14), (0.0, 0), (0.12, -14)):
        add_loft(bm, [(0.0, 0.062, 0.048, 0.0), (0.15, 0.014, 0.014, 0.0)], sides=4,
                 center=(x, -0.268, 1.72), rot_deg=(162, ang, 0), mat_idx=0, phase=math.pi / 4.0)
    finalize_mesh("Hair_Long", bm, [mats["hair"]], rig, "head", col)

    # --- BEARDS (angular low-poly wizard/dwarf beards) ---
    bm = bmesh.new()
    add_loft(bm, [
        (1.22, 0.12, 0.09, -0.21),
        (1.33, 0.23, 0.14, -0.18),
        (1.44, 0.24, 0.13, -0.17),
    ], sides=6, mat_idx=0)
    finalize_mesh("Beard_Trimmed", bm, [mats["hair"]], rig, "head", col)

    bm = bmesh.new()
    # Sculpted mustache wings
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.055, 0.045, 0.0), (0.17, 0.015, 0.015, 0.0)], sides=4,
                 center=(s * 0.02, -0.285, 1.435), rot_deg=(12, s * 108, 0), mat_idx=0, phase=math.pi / 4.0)
    # Long faceted wizard/dwarf beard
    add_loft(bm, [
        (0.96, 0.03, 0.03, -0.25),
        (1.14, 0.16, 0.11, -0.25),
        (1.30, 0.23, 0.14, -0.22),
        (1.44, 0.24, 0.13, -0.18),
    ], sides=6, mat_idx=0)
    finalize_mesh("Beard_Long", bm, [mats["hair"]], rig, "head", col)


def build_equipment_parts(rig, mats, col):
    # --- ARMOR TIERS (skinned to chest/spine/upperarm — fit ANY character!) ---
    # Tier 1: Armor_Leather
    bm = bmesh.new()
    lmats = [mats["leather"], mats["gold"], mats["cloth_trim"]]
    add_loft(bm, [
        (0.62, 0.245, 0.185, -0.008),
        (0.96, 0.295, 0.21, -0.012),
        (1.17, 0.305, 0.205, -0.012),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    # Crossed leather baldric strap + brass clasp
    add_bevel_box(bm, (0.075, 0.42, 0.56), center=(0.0, -0.01, 0.90), rot_deg=(0, 32, 0), bevel=0.012, mat_idx=2)
    add_bevel_box(bm, (0.10, 0.05, 0.10), center=(0.0, -0.215, 0.94), rot_deg=(0, 45, 0), bevel=0.012, mat_idx=1)
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (1.06, 0.14, 0.15, 0.0),
            (1.19, 0.16, 0.16, 0.0),
            (1.26, 0.08, 0.09, 0.0),
        ], sides=6, center=(s * 0.30, 0.0, 0.0), mat_idx=0)

    def armor_weights(co: Vector):
        if abs(co.x) > 0.26 and co.z > 1.02:
            return {"upperarm.l" if co.x > 0 else "upperarm.r": 0.65, "chest": 0.35}
        if co.z > 0.94:
            return {"chest": 1.0}
        return {"spine": 1.0}

    finalize_mesh("Armor_Leather", bm, lmats, rig, armor_weights, col)

    # Tier 2: Armor_Iron
    bm = bmesh.new()
    imats = [mats["metal"], mats["metal_dark"], mats["gold"]]
    add_loft(bm, [
        (0.62, 0.255, 0.195, -0.01),
        (0.96, 0.31, 0.225, -0.015),
        (1.18, 0.315, 0.215, -0.012),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    add_bevel_box(bm, (0.13, 0.06, 0.13), center=(0.0, -0.225, 0.98), rot_deg=(0, 45, 0), bevel=0.015, mat_idx=2)
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (1.03, 0.165, 0.175, 0.0),
            (1.18, 0.195, 0.195, 0.0),
            (1.28, 0.10, 0.11, 0.0),
        ], sides=6, center=(s * 0.32, 0.0, 0.0), mat_idx=0)
        add_bevel_box(bm, (0.15, 0.22, 0.05), center=(s * 0.33, 0.0, 1.09), rot_deg=(0, s * -16, 0), bevel=0.01, mat_idx=1)
    finalize_mesh("Armor_Iron", bm, imats, rig, armor_weights, col)

    # Tier 3: Armor_Runic
    bm = bmesh.new()
    rmats = [mats["metal_dark"], mats["rune"], mats["gold"]]
    add_loft(bm, [
        (0.61, 0.265, 0.20, -0.01),
        (0.96, 0.32, 0.23, -0.015),
        (1.19, 0.325, 0.22, -0.012),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    add_bevel_box(bm, (0.14, 0.065, 0.14), center=(0.0, -0.235, 0.99), rot_deg=(0, 45, 0), bevel=0.015, mat_idx=1)
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (1.02, 0.175, 0.185, 0.0),
            (1.18, 0.21, 0.21, 0.0),
            (1.29, 0.11, 0.11, 0.0),
        ], sides=6, center=(s * 0.33, 0.0, 0.0), mat_idx=0)
        # Glowing runic shoulder spikes
        add_loft(bm, [(0.0, 0.055, 0.055, 0.0), (0.24, 0.012, 0.012, 0.0)], sides=4,
                 center=(s * 0.36, 0.0, 1.24), rot_deg=(0, s * 28, 0), mat_idx=1, phase=math.pi / 4.0)
    finalize_mesh("Armor_Runic", bm, rmats, rig, armor_weights, col)

    # --- CLASS SIGNATURE PIECES ---
    # Crooked Wizard Hat (wide tilted brim + ornate buckle + dramatic curved S-tip like Ref 1 & 4)
    bm = bmesh.new()
    hmats = [mats["cloth_primary"], mats["crimson"], mats["gold"]]
    # Wide tilted octagonal brim
    add_loft(bm, [
        (1.73, 0.68, 0.65, 0.02),
        (1.79, 0.63, 0.60, 0.01),
        (1.84, 0.31, 0.31, 0.0),
    ], sides=10, mat_idx=0, phase=math.pi / 10.0)
    # Crimson ribbon band + golden front buckle
    add_loft(bm, [(1.82, 0.335, 0.325, 0.0), (1.93, 0.30, 0.29, 0.0)], sides=10, mat_idx=1, phase=math.pi / 10.0)
    add_bevel_box(bm, (0.14, 0.065, 0.125), center=(0.0, -0.318, 1.875), bevel=0.014, mat_idx=2)
    add_bevel_box(bm, (0.06, 0.075, 0.055), center=(0.0, -0.326, 1.875), bevel=0.008, mat_idx=1)
    # Dramatic S-crooked conical crown
    add_loft(bm, [
        (1.92, 0.295, 0.285, 0.0),
        (2.14, 0.21, 0.20, 0.03),
        (2.36, 0.12, 0.12, 0.13),
        (2.50, 0.065, 0.065, 0.28),
        (2.36, 0.018, 0.018, 0.42),
    ], sides=7, mat_idx=0)
    # Tiny golden star studs on the crown
    for sx, sy, sz in ((-0.12, -0.19, 2.08), (0.14, -0.15, 2.18), (0.0, -0.12, 2.30)):
        add_bevel_box(bm, (0.045, 0.045, 0.045), center=(sx, sy, sz), rot_deg=(0, 45, 45), bevel=0.004, mat_idx=2)
    finalize_mesh("Gear_WizardHat", bm, hmats, rig, "head", col)

    # Ranger Hood + Back Quiver with Fletched Arrows (peaked open cowl like Reference Image 2!)
    bm = bmesh.new()
    rmats_hood = [mats["cloth_primary"], mats["cloth_secondary"], mats["leather"], mats["wood"], mats["gold"], mats["fang"]]
    # Peaked triangular hood arch: sculpted side cheeks + high pointed roof ridge so face & bangs shine cleanly!
    # Rear/top peaked hood shell framing the face cleanly (zero boxy overhang!)
    add_loft(bm, [
        (1.52, 0.355, 0.32, 0.085),
        (1.74, 0.39, 0.36, 0.065),
        (1.94, 0.30, 0.34, 0.075),
        (2.14, 0.07, 0.16, 0.14),
    ], sides=6, mat_idx=0)
    # Tapered side cowl folds framing the cheeks smoothly
    for s in (-1.0, 1.0):
        add_loft(bm, [
            (1.36, 0.065, 0.085, 0.0),
            (1.66, 0.075, 0.11, 0.0),
            (1.88, 0.055, 0.085, 0.0),
        ], sides=5, center=(s * 0.30, -0.11, 0.0), mat_idx=0)
        add_loft(bm, [
            (1.36, 0.042, 0.062, 0.0),
            (1.66, 0.05, 0.08, 0.0),
            (1.86, 0.038, 0.062, 0.0),
        ], sides=5, center=(s * 0.275, -0.145, 0.0), mat_idx=1)
    # Long dramatic pointed hood tail sweeping down behind the head
    add_loft(bm, [
        (0.0, 0.16, 0.14, 0.0),
        (0.24, 0.095, 0.095, 0.0),
        (0.46, 0.022, 0.022, 0.0),
    ], sides=5, center=(0.0, 0.22, 1.96), rot_deg=(-116, 0, 0), mat_idx=0)
    # Draped cowl scarf around the neck
    add_loft(bm, [
        (1.20, 0.27, 0.24, 0.0),
        (1.30, 0.31, 0.27, -0.015),
        (1.38, 0.23, 0.21, 0.0),
    ], sides=8, mat_idx=1, phase=math.pi / 8.0)
    # Diagonal leather quiver + 4 fletched arrows on the back (bound to chest!)
    add_loft(bm, [
        (0.0, 0.085, 0.075, 0.0),
        (0.54, 0.11, 0.095, 0.0),
    ], sides=6, center=(0.14, 0.27, 0.72), rot_deg=(12, -24, 0), mat_idx=2)
    add_loft(bm, [
        (0.50, 0.118, 0.102, 0.0),
        (0.56, 0.118, 0.102, 0.0),
    ], sides=6, center=(0.14, 0.27, 0.72), rot_deg=(12, -24, 0), mat_idx=4)
    for ax, ay in ((-0.03, -0.02), (0.03, -0.02), (-0.01, 0.03), (0.04, 0.02)):
        add_loft(bm, [(0.52, 0.014, 0.014, 0.0), (0.76, 0.014, 0.014, 0.0)], sides=4,
                 center=(0.14 + ax, 0.27 + ay, 0.72), rot_deg=(12, -24, 0), mat_idx=3)
        add_bevel_box(bm, (0.018, 0.075, 0.11), center=(0.39 + ax, 0.40 + ay, 1.38), rot_deg=(12, -24, 0), bevel=0.003, mat_idx=5)

    def ranger_gear_weights(co: Vector):
        if co.z < 1.24 or (co.y > 0.21 and co.z < 1.48):
            return {"chest": 1.0}
        return {"head": 1.0}

    finalize_mesh("Gear_RangerHood", bm, rmats_hood, rig, ranger_gear_weights, col)

    # Hero Cape (draped shoulder collar + split-hem swallowtail crimson cape with gold trim & emblem)
    bm = bmesh.new()
    cmats = [mats["crimson"], mats["gold"]]
    # Shoulder mantle collar
    add_loft(bm, [
        (1.13, 0.34, 0.24, 0.02),
        (1.21, 0.29, 0.21, 0.01),
    ], sides=8, mat_idx=0, phase=math.pi / 8.0)
    # Main flowing faceted cape panel
    add_bevel_box(bm, (0.62, 0.055, 0.84), center=(0.0, 0.25, 0.76), rot_deg=(13, 0, 0), bevel=0.016, mat_idx=0)
    # Gold hem trim & diamond heroic crest
    add_bevel_box(bm, (0.64, 0.062, 0.07), center=(0.0, 0.34, 0.37), rot_deg=(13, 0, 0), bevel=0.008, mat_idx=1)
    add_bevel_box(bm, (0.16, 0.068, 0.16), center=(0.0, 0.285, 0.78), rot_deg=(13, 45, 0), bevel=0.01, mat_idx=1)

    def cape_weights(co: Vector):
        return {"chest": 1.0} if co.z > 0.92 else {"spine": 0.65, "chest": 0.35}

    finalize_mesh("Gear_HeroCape", bm, cmats, rig, cape_weights, col)

    # Druid Antler Crown + Leaf Mantle
    bm = bmesh.new()
    dmats = [mats["wood"], mats["leaf"]]
    add_loft(bm, [(1.74, 0.32, 0.30, 0.01), (1.80, 0.31, 0.29, 0.01)], sides=8, mat_idx=0, phase=math.pi / 8.0)
    for s in (-1.0, 1.0):
        add_loft(bm, [(0.0, 0.042, 0.042, 0.0), (0.28, 0.018, 0.018, 0.0)], sides=5,
                 center=(s * 0.22, -0.02, 1.80), rot_deg=(-12, s * 28, 0), mat_idx=0)
        add_loft(bm, [(0.0, 0.028, 0.028, 0.0), (0.14, 0.01, 0.01, 0.0)], sides=4,
                 center=(s * 0.29, -0.04, 1.94), rot_deg=(-20, s * -16, 0), mat_idx=0)
        add_bevel_box(bm, (0.12, 0.05, 0.08), center=(s * 0.24, -0.14, 1.80), rot_deg=(0, 0, s * 25), bevel=0.01, mat_idx=1)
    finalize_mesh("Gear_DruidCrown", bm, dmats, rig, "head", col)


def build_trail_roll(rig):
    """Key a shoulder roll in place. Godot supplies the horizontal travel."""
    animation = rig.animation_data_create()
    previous = animation.action
    action = bpy.data.actions.new("Trail_Roll")
    animation.action = action
    # Frame, pitch, pelvis drop, shoulder tilt, thigh, knee, upper arm, elbow.
    poses = (
        (0,   10, -0.01,  0, -12,  17, 64, 26),
        (3,   38, -0.18, 13, -44,  75, 52, 58),
        (6,   92, -0.25, 19, -73, 117, 38, 92),
        (9,  158, -0.14, 16, -98, 124, 47, 96),
        (12, 228, -0.07, 12, -94, 118, 52, 82),
        (15, 294, -0.16,  9, -65, 105, 58, 68),
        (18, 346, -0.19,  5, -47,  67, 64, 39),
        (22, 370, -0.025, 0, -14,  22, 68, 23),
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

    # Key the pelvis height against the evaluated body so contact transfers
    # from feet to shoulder and back without the mesh passing through the floor.
    scene = bpy.context.scene
    initial_frame = scene.frame_current
    contact_meshes = [obj for obj in rig.children if obj.name.startswith("Base_")]
    graph = bpy.context.evaluated_depsgraph_get()
    contact_positions = {}
    to_hip = hips.bone.matrix_local.to_quaternion().inverted()
    for frame in range(poses[-1][0] + 1):
        scene.frame_set(frame)
        lowest = math.inf
        for source in contact_meshes:
            mesh = source.evaluated_get(graph)
            lowest = min(lowest, min((mesh.matrix_world @ vertex.co).z for vertex in mesh.data.vertices))
        contact_positions[frame] = hips.location.copy() + to_hip @ Vector((0, 0, 0.012 - lowest))
    for frame, position in contact_positions.items():
        hips.location = position
        hips.keyframe_insert("location", frame=frame, group="hips")

    slot = animation.action_slot
    animation.action = previous
    track = animation.nla_tracks.new()
    track.name = action.name
    strip = track.strips.new(action.name, 0, action)
    strip.action_slot = slot
    track.mute = True  # Retain the library clip without replacing the default pose.
    for name in last:
        rig.pose.bones[name].rotation_quaternion = Quaternion()
    rig.pose.bones["hips"].location = Vector((0, 0, 0))
    scene.frame_set(initial_frame)


def main():
    if not os.path.exists(SOURCE_RIG_GLB):
        raise FileNotFoundError(f"Source KayKit rig not found: {SOURCE_RIG_GLB}")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SOURCE_RIG_GLB)

    rig = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if rig is None:
        raise RuntimeError("No Armature found in Knight.glb")

    # Keep only the Armature + classic sword/shield references; remove closed Knight armor meshes
    keep_meshes = {"1H_Sword", "Badge_Shield"}
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name not in keep_meshes:
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type not in ("ARMATURE", "MESH"):
            bpy.data.objects.remove(obj, do_unlink=True)

    # Purge unused meshes/materials
    bpy.ops.outliner.orphans_purge(do_recursive=True)

    col = bpy.context.scene.collection
    mats = create_materials()
    build_body_parts(rig, mats, col)
    build_facial_parts(rig, mats, col)
    build_equipment_parts(rig, mats, col)
    build_trail_roll(rig)

    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_materials="EXPORT",
        export_normals=True,
        export_skins=True,
    )

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    actions = len(bpy.data.actions)
    size_kb = os.path.getsize(OUT_GLB) / 1024.0
    print(f"MODULAR HERO BUILT: {len(meshes)} modular meshes, {actions} animations, {size_kb:.1f} KB")
    print(f"  BLEND: {OUT_BLEND}")
    print(f"  GLB:   {OUT_GLB}")


if __name__ == "__main__":
    main()
