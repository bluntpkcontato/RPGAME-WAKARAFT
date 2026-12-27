r"""Modelagem procedural no Blender 5.2 dos constructs 3D para os poderes dos heróis.

Gera malhas estilizadas low-poly/facetadas com UVs limpas (V = eixo principal de fluxo
para animação e dissolve no shader) em `assets/vfx/models/*.glb`.
Coordenadas nativas do Godot (`export_yup=False`: +Y sobe, -Z aponta para frente).

Uso:
  "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b -P tools/blender/build_power_vfx.py
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

PROJECT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(PROJECT, "assets", "vfx", "models")
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        if mat.users == 0:
            bpy.data.materials.remove(mat)


def V(x, y, z):
    return Vector((x, y, z))


def make_mat(name, rgba=(1.0, 1.0, 1.0, 1.0)):
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = 0.35
    return mat


def assign_planar_uv(bm, axis="y", scale_u=1.0):
    """Atribui UVs limpas onde V acompanha a altura/comprimento do construct (0..1)."""
    uv_layer = bm.loops.layers.uv.verify()
    coords = []
    for v in bm.verts:
        if axis == "y":
            coords.append(v.co.y)
        elif axis == "z":
            coords.append(-v.co.z)
        else:
            coords.append(v.co.x)
    lo = min(coords) if coords else 0.0
    hi = max(coords) if coords else 1.0
    span = max(hi - lo, 0.0001)

    for face in bm.faces:
        for loop in face.loops:
            p = loop.vert.co
            if axis == "y":
                v_coord = (p.y - lo) / span
                u_coord = (math.atan2(p.z, p.x) / math.tau + 0.5) * scale_u
            elif axis == "z":
                v_coord = (-p.z - lo) / span
                u_coord = (math.atan2(p.y, p.x) / math.tau + 0.5) * scale_u
            elif axis == "radial":
                r = math.hypot(p.x, p.z)
                v_coord = min(r / max(span, 0.001), 1.0)
                u_coord = (math.atan2(p.z, p.x) / math.tau + 0.5) * scale_u
            else:
                v_coord = (p.x - lo) / span
                u_coord = (math.atan2(p.z, p.y) / math.tau + 0.5) * scale_u
            loop[uv_layer].uv = (u_coord, v_coord)


def add_loft(bm, rings, close_start=True, close_end=True, cyclic=True):
    """Liga anéis de vértices (cada anel = lista de Vector) em uma malha fechada."""
    bm_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(bm_rings[0])
    for r0, r1 in zip(bm_rings, bm_rings[1:]):
        limit = n if cyclic else n - 1
        for k in range(limit):
            k2 = (k + 1) % n
            verts = (r0[k], r0[k2], r1[k2], r1[k])
            if len(set(verts)) >= 3:
                try:
                    bm.faces.new(verts)
                except ValueError:
                    pass
    if close_start and len(bm_rings[0]) >= 3:
        try:
            bm.faces.new(list(reversed(bm_rings[0])))
        except ValueError:
            pass
    if close_end and len(bm_rings[-1]) >= 3:
        try:
            bm.faces.new(bm_rings[-1])
        except ValueError:
            pass
    return bm_rings


def add_prism(bm, center, radius, height, sides=6, taper_top=0.0, taper_bot=0.8, twist=0.0, rot=None):
    """Cria um prisma/cristal facetado com base e ponta opcional."""
    mat = rot.to_matrix().to_4x4() if rot else Matrix.Identity(4)

    def xf(pt):
        return center + (mat @ pt)

    bot_r = radius * taper_bot
    mid_y = height * 0.62
    top_r = radius * taper_top

    bot_ring = [xf(V(math.cos(math.tau * i / sides) * bot_r, 0.0, math.sin(math.tau * i / sides) * bot_r)) for i in range(sides)]
    mid_ring = [xf(V(math.cos(math.tau * i / sides + twist * 0.5) * radius, mid_y, math.sin(math.tau * i / sides + twist * 0.5) * radius)) for i in range(sides)]

    if top_r < 0.002:
        tip = bm.verts.new(xf(V(0.0, height, 0.0)))
        bm_bot = [bm.verts.new(p) for p in bot_ring]
        bm_mid = [bm.verts.new(p) for p in mid_ring]
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((bm_bot[i], bm_bot[j], bm_mid[j], bm_mid[i]))
            bm.faces.new((bm_mid[i], bm_mid[j], tip))
        bm.faces.new(list(reversed(bm_bot)))
    else:
        top_ring = [xf(V(math.cos(math.tau * i / sides + twist) * top_r, height, math.sin(math.tau * i / sides + twist) * top_r)) for i in range(sides)]
        add_loft(bm, [bot_ring, mid_ring, top_ring], close_start=True, close_end=True)


def add_box_transformed(bm, size, offset=Vector((0, 0, 0)), rot=None):
    mat = Matrix.Translation(offset) @ (rot.to_matrix().to_4x4() if rot else Matrix.Identity(4)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=mat)


def add_torus_faceted(bm, major_r, minor_r, major_seg=24, minor_seg=6, y_offset=0.0, z_flat=1.0, tilt=None):
    rot_m = tilt.to_matrix().to_4x4() if tilt else Matrix.Identity(4)
    rings = []
    for i in range(major_seg):
        theta = math.tau * i / major_seg
        cx, cz = math.cos(theta), math.sin(theta)
        ring = []
        for j in range(minor_seg):
            phi = math.tau * j / minor_seg + math.pi * 0.25
            r = major_r + math.cos(phi) * minor_r
            y = math.sin(phi) * minor_r * z_flat
            pt = rot_m @ V(cx * r, y, cz * r) + V(0.0, y_offset, 0.0)
            ring.append(pt)
        rings.append(ring)
    bm_rings = [[bm.verts.new(p) for p in ring] for ring in rings]
    for i in range(major_seg):
        r0 = bm_rings[i]
        r1 = bm_rings[(i + 1) % major_seg]
        for j in range(minor_seg):
            j2 = (j + 1) % minor_seg
            bm.faces.new((r0[j], r1[j], r1[j2], r0[j2]))


def export_bm(name, bm, uv_axis="y", smooth=False, color=(1.0, 1.0, 1.0, 1.0)):
    clear_scene()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    assign_planar_uv(bm, axis=uv_axis)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(make_mat(f"Mat_{name}", color))
    for poly in me.polygons:
        poly.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    out_path = os.path.join(OUT_DIR, f"{name}.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=False,
        export_apply=True,
        export_animations=False,
    )
    print(f"VFX MODEL {name:18s} -> {len(me.vertices):4d} verts, {len(me.polygons):4d} faces  ({os.path.basename(out_path)})")


# ======================================================================================
# 1. GUARDIÃO (ESCUDO) — ULT: ESPADA GIGANTE ESPIRITUAL AMARELA (judgment_sword.glb)
# Ponta em Y = 0 apontando para baixo (-Y), guarda em Y = 3.85, pomo em Y = 5.35
# ======================================================================================
def build_judgment_sword():
    bm = bmesh.new()

    # Lâmina monumental em seção losango com sulco central (fuller) e alargamento heroico
    # Cada perfil: (y, half_width_x, ridge_z, fuller_z)
    blade_profile = [
        (0.00, 0.005, 0.005, 0.004),  # ponta afiada
        (0.45, 0.24,  0.070, 0.052),  # chanfro de entrada
        (1.05, 0.34,  0.092, 0.064),
        (1.75, 0.36,  0.098, 0.064),
        (2.45, 0.39,  0.104, 0.066),
        (2.90, 0.43,  0.112, 0.072),  # alargamento próximo ao ricasso
        (3.12, 0.34,  0.105, 0.072),  # entalhe rúnico (notch)
        (3.32, 0.46,  0.120, 0.082),  # ombros da lâmina
        (3.78, 0.40,  0.125, 0.090),  # encaixe na guarda
    ]

    rings = []
    for y, wx, rz, fz in blade_profile:
        # 8 pontos simétricos formando lâmina de dois gumes com crista central chanfrada
        ring = [
            V( wx,        y,  0.0),
            V( wx * 0.42, y,  rz),
            V( 0.0,       y,  fz),
            V(-wx * 0.42, y,  rz),
            V(-wx,        y,  0.0),
            V(-wx * 0.42, y, -rz),
            V( 0.0,       y, -fz),
            V( wx * 0.42, y, -rz),
        ]
        rings.append(ring)
    add_loft(bm, rings, close_start=True, close_end=True)

    # Crista central luminosa esculpida (espada celestial)
    spine_rings = [
        [V(0.06, 0.70, 0.0), V(0.0, 0.70, 0.115), V(-0.06, 0.70, 0.0), V(0.0, 0.70, -0.115)],
        [V(0.11, 2.20, 0.0), V(0.0, 2.20, 0.145), V(-0.11, 2.20, 0.0), V(0.0, 2.20, -0.145)],
        [V(0.14, 3.65, 0.0), V(0.0, 3.65, 0.165), V(-0.14, 3.65, 0.0), V(0.0, 3.65, -0.165)],
    ]
    add_loft(bm, spine_rings, close_start=True, close_end=True)

    # Guarda alada angélica (duas asas curvas apontando ligeiramente para cima e pontas para baixo)
    for sign in (-1.0, 1.0):
        wing_rings = []
        steps = 8
        for i in range(steps):
            t = i / (steps - 1)
            x = sign * (0.14 + t * 1.18)
            y = 3.84 + math.sin(t * math.pi * 0.82) * 0.34 - (t ** 2.2) * 0.28
            h = (0.24 * (1.0 - t * 0.72)) + 0.025
            d = (0.19 * (1.0 - t * 0.75)) + 0.022
            wing_rings.append([
                V(x, y + h, 0.0),
                V(x, y,     d),
                V(x, y - h, 0.0),
                V(x, y,    -d),
            ])
        add_loft(bm, wing_rings, close_start=True, close_end=True)

        # Plumas/lâminas menores sob a guarda
        sub_rings = []
        for i in range(5):
            t = i / 4.0
            x = sign * (0.36 + t * 0.56)
            y = 3.66 - t * 0.42
            h = 0.09 * (1.0 - t * 0.85) + 0.012
            d = 0.08 * (1.0 - t * 0.85) + 0.012
            sub_rings.append([
                V(x, y + h, 0.0), V(x, y, d), V(x, y - h, 0.0), V(x, y, -d)
            ])
        add_loft(bm, sub_rings, close_start=True, close_end=True)

    # Medalhão central solar em diamante na guarda
    add_prism(bm, V(0.0, 3.55, 0.0), 0.30, 0.62, sides=6, taper_top=0.12, taper_bot=0.12)

    # Empunhadura esculpida com anéis
    grip_rings = []
    grip_steps = 11
    for i in range(grip_steps):
        t = i / (grip_steps - 1)
        y = 4.02 + t * 0.96
        r = 0.115 + (0.024 if i % 2 == 1 else 0.0) + (0.02 if t < 0.15 or t > 0.85 else 0.0)
        grip_rings.append([V(math.cos(math.tau * k / 8) * r, y, math.sin(math.tau * k / 8) * r * 0.82) for k in range(8)])
    add_loft(bm, grip_rings, close_start=True, close_end=True)

    # Pomo celestial facetado (coroa/diamante)
    pommel_rings = [
        [V(math.cos(math.tau * k / 8) * 0.12, 4.96, math.sin(math.tau * k / 8) * 0.12) for k in range(8)],
        [V(math.cos(math.tau * k / 8) * 0.27, 5.14, math.sin(math.tau * k / 8) * 0.27) for k in range(8)],
        [V(math.cos(math.tau * k / 8) * 0.18, 5.32, math.sin(math.tau * k / 8) * 0.18) for k in range(8)],
        [V(math.cos(math.tau * k / 8) * 0.02, 5.52, math.sin(math.tau * k / 8) * 0.02) for k in range(8)],
    ]
    add_loft(bm, pommel_rings, close_start=True, close_end=True)

    export_bm("judgment_sword", bm, uv_axis="y", smooth=False, color=(1.0, 0.85, 0.22, 1.0))


# ======================================================================================
# 2. HALO SOLAR CELESTIAL 3D (celestial_halo.glb) — gira na guarda do Julgamento e Grito
# ======================================================================================
def build_celestial_halo():
    bm = bmesh.new()
    # Dois anéis concêntricos facetados no plano XZ
    add_torus_faceted(bm, 1.0, 0.055, major_seg=28, minor_seg=4, z_flat=0.55)
    add_torus_faceted(bm, 0.72, 0.032, major_seg=20, minor_seg=4, z_flat=0.5)

    # 8 raios solares pontiagudos irradiando para fora + 8 menores intercalados
    for i in range(16):
        ang = math.tau * i / 16.0
        big = (i % 2 == 0)
        length = 0.52 if big else 0.26
        width = 0.095 if big else 0.052
        base_r = 0.94 if big else 0.98
        rot = Euler((0.0, -ang, -math.pi * 0.5), "XYZ")
        # Orientar ponta radialmente para fora em XZ
        c = V(math.cos(ang) * base_r, 0.0, math.sin(ang) * base_r)
        fwd = V(math.cos(ang), 0.0, math.sin(ang))
        side = V(-math.sin(ang), 0.0, math.cos(ang))
        p_base = [
            c + side * width,
            c + V(0, width * 0.45, 0),
            c - side * width,
            c - V(0, width * 0.45, 0),
        ]
        p_mid = [
            c + fwd * (length * 0.35) + side * (width * 0.6),
            c + fwd * (length * 0.35) + V(0, width * 0.3, 0),
            c + fwd * (length * 0.35) - side * (width * 0.6),
            c + fwd * (length * 0.35) - V(0, width * 0.3, 0),
        ]
        tip = bm.verts.new(c + fwd * length)
        vb = [bm.verts.new(p) for p in p_base]
        vm = [bm.verts.new(p) for p in p_mid]
        for k in range(4):
            k2 = (k + 1) % 4
            bm.faces.new((vb[k], vb[k2], vm[k2], vm[k]))
            bm.faces.new((vm[k], vm[k2], tip))
        bm.faces.new(list(reversed(vb)))

    export_bm("celestial_halo", bm, uv_axis="radial", smooth=False, color=(1.0, 0.88, 0.3, 1.0))


# ======================================================================================
# 3. ESCUDO ESPECTRAL AEGIS (aegis_shield.glb) — Guardião Investida do Escudo
# Frente voltada para -Z, centro em Y=0.95
# ======================================================================================
def build_aegis_shield():
    bm = bmesh.new()
    # Escudo curvo hexagonal/bastião composto de painéis chanfrados
    rows = [
        # (y, half_width, curve_z, thickness)
        (0.08, 0.04, -0.82, 0.05),
        (0.42, 0.48, -0.96, 0.08),
        (0.92, 0.78, -1.04, 0.10),
        (1.42, 0.82, -0.98, 0.09),
        (1.74, 0.52, -0.88, 0.07),
        (1.88, 0.06, -0.82, 0.05),
    ]
    cols = 7
    front_grid = []
    back_grid = []
    for y, hw, cz, th in rows:
        f_row = []
        b_row = []
        for c in range(cols):
            u = (c / (cols - 1)) * 2.0 - 1.0  # -1..1
            x = u * hw
            # curvatura convexa para frente (-Z)
            z_f = cz + (u * u) * 0.34 - (1.0 - abs(u)) * 0.08
            z_b = z_f + th * (1.0 - 0.35 * abs(u))
            f_row.append(bm.verts.new(V(x, y, z_f)))
            b_row.append(bm.verts.new(V(x, y, z_b)))
        front_grid.append(f_row)
        back_grid.append(b_row)

    for r in range(len(rows) - 1):
        for c in range(cols - 1):
            bm.faces.new((front_grid[r][c], front_grid[r][c + 1], front_grid[r + 1][c + 1], front_grid[r + 1][c]))
            bm.faces.new((back_grid[r][c + 1], back_grid[r][c], back_grid[r + 1][c], back_grid[r + 1][c + 1]))
    # Fechar bordas laterais
    for r in range(len(rows) - 1):
        bm.faces.new((back_grid[r][0], front_grid[r][0], front_grid[r + 1][0], back_grid[r + 1][0]))
        bm.faces.new((front_grid[r][-1], back_grid[r][-1], back_grid[r + 1][-1], front_grid[r + 1][-1]))
    for c in range(cols - 1):
        bm.faces.new((back_grid[0][c], back_grid[0][c + 1], front_grid[0][c + 1], front_grid[0][c]))
        bm.faces.new((front_grid[-1][c], front_grid[-1][c + 1], back_grid[-1][c + 1], back_grid[-1][c]))

    # Emblema chevron/asa saliente na face frontal do escudo
    for sign in (-1.0, 1.0):
        wing = []
        for i in range(5):
            t = i / 4.0
            x = sign * (0.04 + t * 0.62)
            y = 0.88 + t * 0.42
            z = -1.14 + t * t * 0.24
            s = 0.075 * (1.0 - t * 0.65)
            wing.append([V(x, y + s, z), V(x, y, z - s), V(x, y - s, z), V(x, y, z + s)])
        add_loft(bm, wing, close_start=True, close_end=True)

    export_bm("aegis_shield", bm, uv_axis="y", smooth=False, color=(1.0, 0.78, 0.2, 1.0))


# ======================================================================================
# 4. COROA DE GUERRA (war_crest.glb) — Guardião Grito de Guerra & buff Might
# ======================================================================================
def build_war_crest():
    bm = bmesh.new()
    # Aro de coroa robusto
    add_torus_faceted(bm, 0.85, 0.065, major_seg=18, minor_seg=5, y_offset=0.0, z_flat=1.35)
    # 6 pontas de coroa guerreira (alternando altas e médias)
    for i in range(6):
        ang = math.tau * i / 6.0
        tall = (i % 2 == 0)
        h = 0.72 if tall else 0.42
        r_base = 0.85
        c = V(math.cos(ang) * r_base, 0.04, math.sin(ang) * r_base)
        out = V(math.cos(ang), 0.0, math.sin(ang))
        rot = Euler((0.0, -ang, 0.0), "XYZ")
        # Pontas inclinadas levemente para fora
        rings = []
        for s in range(4):
            t = s / 3.0
            center = c + out * (t * 0.24) + V(0, t * h, 0)
            w = (0.14 if tall else 0.10) * (1.0 - t * 0.92) + 0.008
            side = V(-math.sin(ang), 0.0, math.cos(ang))
            rings.append([
                center + side * w,
                center + out * (w * 0.55),
                center - side * w,
                center - out * (w * 0.55),
            ])
        add_loft(bm, rings, close_start=True, close_end=True)

    export_bm("war_crest", bm, uv_axis="y", smooth=False, color=(1.0, 0.52, 0.18, 1.0))


# ======================================================================================
# 5. ANEL DE CRATERA / PLACAS DE ROCHA (crater_ring.glb) — Salto Esmagador / Impactos
# ======================================================================================
def build_crater_ring():
    bm = bmesh.new()
    rng = random.Random(101)
    count = 11
    for i in range(count):
        ang = math.tau * i / count + rng.uniform(-0.1, 0.1)
        dist = rng.uniform(0.82, 1.04)
        out = V(math.cos(ang), 0.0, math.sin(ang))
        side = V(-math.sin(ang), 0.0, math.cos(ang))
        h = rng.uniform(0.45, 0.88)
        w = rng.uniform(0.24, 0.40)
        thick = rng.uniform(0.14, 0.24)
        tilt = rng.uniform(0.32, 0.62)
        base_c = out * dist + V(0, -0.14, 0)
        top_c = base_c + out * (h * tilt) + V(0, h, 0)
        mid_c = base_c.lerp(top_c, 0.58) + out * 0.06

        def slab_ring(center, sw, st):
            return [
                center + side * sw + out * st,
                center - side * sw + out * st,
                center - side * (sw * 0.85) - out * st,
                center + side * (sw * 0.85) - out * st,
            ]

        add_loft(bm, [
            slab_ring(base_c, w * 1.1, thick),
            slab_ring(mid_c, w * 0.95, thick * 0.85),
            slab_ring(top_c, w * 0.22, thick * 0.25),
        ], close_start=True, close_end=True)

    export_bm("crater_ring", bm, uv_axis="y", smooth=False, color=(0.62, 0.56, 0.48, 1.0))


# ======================================================================================
# 6. LÂMINA ESPECTRAL RÚNICA (phantom_blade.glb) — Guardião Duas Espadas (Dança/Corte)
# Ponta em Y = 0 apontando para baixo (-Y), total ~2.7m
# ======================================================================================
def build_phantom_blade():
    bm = bmesh.new()
    # Sabre/katana espectral ligeiramente curva, esguia e afiada
    steps = [
        # (y, curve_z, half_w, thick)
        (0.00,  0.14, 0.005, 0.004),
        (0.35,  0.07, 0.11,  0.032),
        (0.95,  0.00, 0.14,  0.040),
        (1.55, -0.02, 0.15,  0.044),
        (2.05,  0.01, 0.18,  0.048),
    ]
    rings = []
    for y, cz, hw, th in steps:
        rings.append([
            V(0.0, y, cz + hw),
            V(th,  y, cz),
            V(0.0, y, cz - hw * 0.72),
            V(-th, y, cz),
        ])
    add_loft(bm, rings, close_start=True, close_end=True)

    # Guarda em meia-lua elegante
    for sign in (-1.0, 1.0):
        g_rings = []
        for i in range(6):
            t = i / 5.0
            z = sign * (0.04 + t * 0.42)
            y = 2.08 - (t ** 1.7) * 0.24
            r = 0.055 * (1.0 - t * 0.8) + 0.01
            g_rings.append([
                V(0.0, y + r, z), V(r, y, z), V(0.0, y - r, z), V(-r, y, z)
            ])
        add_loft(bm, g_rings, close_start=True, close_end=True)

    # Cabo e pomo em agulha
    grip = [
        [V(math.cos(math.tau * k / 6) * 0.055, 2.06, math.sin(math.tau * k / 6) * 0.07) for k in range(6)],
        [V(math.cos(math.tau * k / 6) * 0.050, 2.52, math.sin(math.tau * k / 6) * 0.065) for k in range(6)],
        [V(math.cos(math.tau * k / 6) * 0.085, 2.62, math.sin(math.tau * k / 6) * 0.095) for k in range(6)],
        [V(math.cos(math.tau * k / 6) * 0.012, 2.78, math.sin(math.tau * k / 6) * 0.012) for k in range(6)],
    ]
    add_loft(bm, grip, close_start=True, close_end=True)

    export_bm("phantom_blade", bm, uv_axis="y", smooth=False, color=(0.68, 0.88, 1.0, 1.0))


# ======================================================================================
# 7. ARCO CRESCENTE DE CORTE 3D (slash_crescent.glb) — Redemoinho / Ciclone / Corte
# No plano XZ, raio ~1.0, abertura ~210° apontando para -Z
# ======================================================================================
def build_slash_crescent():
    bm = bmesh.new()
    segs = 20
    arc = math.radians(215.0)
    rings = []
    for i in range(segs + 1):
        t = i / segs
        ang = -math.pi * 0.5 - arc * 0.5 + arc * t
        env = math.sin(t * math.pi) ** 0.72
        outer_r = 1.0 + 0.14 * env
        inner_r = 1.0 - 0.34 * env
        mid_r = (outer_r + inner_r) * 0.5 + 0.06 * env
        thick = 0.085 * env + 0.006
        ca, sa = math.cos(ang), math.sin(ang)
        # Seção transversal afiada (lâmina crescente volumétrica)
        rings.append([
            V(ca * outer_r, 0.0,   sa * outer_r),
            V(ca * mid_r,   thick, sa * mid_r),
            V(ca * inner_r, 0.0,   sa * inner_r),
            V(ca * mid_r,  -thick, sa * mid_r),
        ])
    add_loft(bm, rings, close_start=True, close_end=True)
    export_bm("slash_crescent", bm, uv_axis="radial", smooth=False, color=(0.75, 0.92, 1.0, 1.0))


# ======================================================================================
# 8. COMETA DE GELO ESCULPIDO (ice_comet.glb) — Arcanista Gelo (Cometa)
# ======================================================================================
def build_ice_comet():
    bm = bmesh.new()
    rng = random.Random(202)
    # Núcleo cristalino irregular facetado
    ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.72)
    for v in ret["verts"]:
        n = v.co.normalized()
        # Alongar levemente para cima (+Y = cauda) e facetar
        stretch = 1.28 if n.y > 0 else 0.92
        bump = 1.0 + rng.uniform(-0.16, 0.18)
        v.co = V(v.co.x * bump, v.co.y * stretch * bump, v.co.z * bump)

    # 10 cristais hexagonais grandes cravados em coroa varrida para trás (+Y)
    for i in range(10):
        ang = math.tau * i / 10.0 + rng.uniform(-0.15, 0.15)
        ring_y = rng.uniform(-0.12, 0.35)
        out = V(math.cos(ang), 0.0, math.sin(ang))
        base = out * 0.42 + V(0, ring_y, 0)
        # Inclinar para fora e para trás (+Y) formando coroa aerodinâmica de cometa
        tilt = Euler((math.sin(ang) * 0.62, 0.0, -math.cos(ang) * 0.62), "XYZ")
        add_prism(bm, base, rng.uniform(0.16, 0.25), rng.uniform(0.85, 1.45), sides=6, taper_top=0.0, taper_bot=0.9, rot=tilt)

    # Ponta glacial frontal perfurante (-Y)
    add_prism(bm, V(0, -0.35, 0), 0.34, 0.85, sides=6, taper_top=0.0, taper_bot=0.95, rot=Euler((math.pi, 0, 0), "XYZ"))

    export_bm("ice_comet", bm, uv_axis="y", smooth=False, color=(0.55, 0.88, 1.0, 1.0))


# ======================================================================================
# 9. OBELISCO GLACIAL TRIPLO (ice_spire.glb) — Arcanista Gelo (Espinhos / Congelado)
# Base em Y = 0, ponta em Y ~ 1.65
# ======================================================================================
def build_ice_spire():
    bm = bmesh.new()
    # Lança central alta e afiada
    add_prism(bm, V(0.0, -0.06, 0.0), 0.26, 1.68, sides=6, taper_top=0.0, taper_bot=1.1, twist=0.18)
    # 3 cristais secundários inclinados ao redor
    for i in range(3):
        ang = math.tau * i / 3.0 + 0.35
        c = V(math.cos(ang) * 0.24, -0.05, math.sin(ang) * 0.24)
        tilt = Euler((math.sin(ang) * 0.38, ang, -math.cos(ang) * 0.38), "XYZ")
        add_prism(bm, c, 0.18, 1.05 + 0.16 * (i % 2), sides=5, taper_top=0.0, taper_bot=1.0, rot=tilt)
    # 3 lascas baixas de base
    for i in range(3):
        ang = math.tau * i / 3.0 + 1.4
        c = V(math.cos(ang) * 0.36, -0.04, math.sin(ang) * 0.36)
        tilt = Euler((math.sin(ang) * 0.65, ang, -math.cos(ang) * 0.65), "XYZ")
        add_prism(bm, c, 0.13, 0.56, sides=5, taper_top=0.0, taper_bot=1.0, rot=tilt)

    export_bm("ice_spire", bm, uv_axis="y", smooth=False, color=(0.6, 0.9, 1.0, 1.0))


# ======================================================================================
# 10. PILARES RÚNICOS DA BARREIRA ARCANA (arcane_ward.glb) — Arcanista Barreira
# 4 cristais runestones flutuantes + anel orbital chanfrado, raio ~1.15
# ======================================================================================
def build_arcane_ward():
    bm = bmesh.new()
    add_torus_faceted(bm, 1.12, 0.028, major_seg=24, minor_seg=4, y_offset=0.0, z_flat=0.7)
    add_torus_faceted(bm, 1.08, 0.022, major_seg=24, minor_seg=4, y_offset=0.0, z_flat=0.7, tilt=Euler((0.35, 0.0, 0.28), "XYZ"))
    # 4 obeliscos/runestones losangulares orbitando
    for i in range(4):
        ang = math.tau * i / 4.0
        c = V(math.cos(ang) * 1.12, 0.0, math.sin(ang) * 1.12)
        # Bipyramid (cristal duplo apontando pra cima e pra baixo)
        add_prism(bm, c, 0.13, 0.38, sides=4, taper_top=0.0, taper_bot=1.0)
        add_prism(bm, c, 0.13, 0.34, sides=4, taper_top=0.0, taper_bot=1.0, rot=Euler((math.pi, 0, 0), "XYZ"))

    export_bm("arcane_ward", bm, uv_axis="y", smooth=False, color=(0.62, 0.52, 1.0, 1.0))


# ======================================================================================
# 11. SELO ARCANO 3D OCTAGRAMA (arcane_sigil.glb) — Raio Glacial / Onda Arcana
# No plano XZ, raio ~1.0 (para o feixe rotaciona-se 90° em X)
# ======================================================================================
def build_arcane_sigil():
    bm = bmesh.new()
    add_torus_faceted(bm, 1.0, 0.045, major_seg=24, minor_seg=4, z_flat=0.6)
    add_torus_faceted(bm, 0.68, 0.028, major_seg=16, minor_seg=4, z_flat=0.6)

    # Dois quadrados entrelaçados (estrela de 8 pontas 3D chanfrada)
    for offset_ang in (0.0, math.pi * 0.25):
        pts = [V(math.cos(offset_ang + math.tau * k / 4.0) * 0.96, 0.0, math.sin(offset_ang + math.tau * k / 4.0) * 0.96) for k in range(4)]
        for k in range(4):
            a = pts[k]
            b = pts[(k + 1) % 4]
            along = (b - a).normalized()
            side = V(-along.z, 0.0, along.x)
            w = 0.032
            h = 0.025
            r0 = [a + side * w, a + V(0, h, 0), a - side * w, a - V(0, h, 0)]
            r1 = [b + side * w, b + V(0, h, 0), b - side * w, b - V(0, h, 0)]
            add_loft(bm, [r0, r1], close_start=True, close_end=True)

    export_bm("arcane_sigil", bm, uv_axis="radial", smooth=False, color=(0.52, 0.78, 1.0, 1.0))


# ======================================================================================
# 12. METEORO VULCÂNICO ESCULPIDO (fire_meteor.glb) — Arcanista Fogo (Meteoro)
# ======================================================================================
def build_fire_meteor():
    bm = bmesh.new()
    rng = random.Random(303)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.82)
    for v in ret["verts"]:
        n = v.co.normalized()
        # Fendas vulcânicas angulares
        groove = abs(math.sin(n.x * 5.0 + n.y * 3.5) * math.cos(n.z * 5.0 - n.y * 4.0))
        bump = 0.84 + 0.34 * groove + rng.uniform(-0.08, 0.12)
        v.co *= bump
    # Placas/presas vulcânicas saindo da crosta
    for i in range(8):
        ang = math.tau * i / 8.0
        elev = rng.uniform(-0.4, 0.6)
        dir_v = V(math.cos(ang) * math.cos(elev), math.sin(elev), math.sin(ang) * math.cos(elev)).normalized()
        rot = dir_v.to_track_quat("Y", "Z").to_euler()
        add_prism(bm, dir_v * 0.56, rng.uniform(0.18, 0.28), rng.uniform(0.55, 0.95), sides=5, taper_top=0.15, taper_bot=1.05, rot=rot)

    export_bm("fire_meteor", bm, uv_axis="y", smooth=False, color=(1.0, 0.42, 0.1, 1.0))


# ======================================================================================
# 13. PRESA DE MAGMA & LABAREDA ESCULPIDA (magma_fang.glb) — Muralha / Anel / Manto
# Base em Y = 0, curva ascendente até Y ~ 1.75
# ======================================================================================
def build_magma_fang():
    bm = bmesh.new()
    # Presa principal curva como chama/obsidiana vulcânica
    steps = 9
    rings = []
    for i in range(steps):
        t = i / (steps - 1)
        y = -0.05 + t * 1.85
        curve_x = math.sin(t * math.pi * 0.9) * 0.24
        curve_z = (t ** 1.8) * 0.18
        r = 0.30 * ((1.0 - t) ** 0.78) + 0.006
        twist = t * 1.1
        ring = []
        for k in range(5):
            a = math.tau * k / 5.0 + twist
            rad = r * (1.22 if k % 2 == 0 else 0.78)
            ring.append(V(curve_x + math.cos(a) * rad, y, curve_z + math.sin(a) * rad))
        rings.append(ring)
    add_loft(bm, rings, close_start=True, close_end=True)

    # Duas presas menores laterais
    for sign in (-1.0, 1.0):
        tilt = Euler((0.25, 0.0, sign * 0.42), "XYZ")
        add_prism(bm, V(sign * 0.24, -0.04, -0.08), 0.16, 0.92, sides=5, taper_top=0.0, taper_bot=1.05, twist=sign * 0.5, rot=tilt)

    export_bm("magma_fang", bm, uv_axis="y", smooth=False, color=(1.0, 0.46, 0.12, 1.0))


# ======================================================================================
# 14. LANÇA DO RELÂMPAGO (thunder_spear.glb) — Arcanista Raio (Trovão / Tempestade)
# Ponta em Y = 0 apontando para baixo (-Y), altura ~4.4m
# ======================================================================================
def build_thunder_spear():
    bm = bmesh.new()
    # Haste principal em zigue-zague afiado de raio esculpido
    zig = [
        (0.00,  0.00,  0.00, 0.006),
        (0.55,  0.14,  0.05, 0.15),
        (1.15, -0.18, -0.06, 0.19),
        (1.75,  0.22,  0.08, 0.16),
        (2.35, -0.16, -0.05, 0.22),
        (2.95,  0.15,  0.06, 0.15),
        (3.55, -0.10, -0.03, 0.18),
        (4.15,  0.05,  0.02, 0.09),
        (4.55,  0.00,  0.00, 0.008),
    ]
    rings = []
    for y, ox, oz, r in zig:
        rings.append([
            V(ox + r * 1.25, y, oz),
            V(ox,            y, oz + r * 0.72),
            V(ox - r * 1.25, y, oz),
            V(ox,            y, oz - r * 0.72),
        ])
    add_loft(bm, rings, close_start=True, close_end=True)

    # Barbelas elétricas bifurcadas saindo dos joelhos do raio
    forks = [
        (V(0.14, 0.58, 0.05), V(0.52, 1.25, 0.14)),
        (V(-0.18, 1.18, -0.06), V(-0.62, 1.92, -0.18)),
        (V(0.22, 1.78, 0.08), V(0.66, 2.55, 0.16)),
        (V(-0.16, 2.38, -0.05), V(-0.56, 3.12, -0.14)),
    ]
    for a, b in forks:
        mid = a.lerp(b, 0.45) + V(0.0, 0.06, 0.0)
        d = (b - a).normalized()
        s1 = d.orthogonal().normalized()
        s2 = d.cross(s1)
        r0 = [a + (s1 * math.cos(k * math.pi * 0.5) + s2 * math.sin(k * math.pi * 0.5)) * 0.085 for k in range(4)]
        r1 = [mid + (s1 * math.cos(k * math.pi * 0.5) + s2 * math.sin(k * math.pi * 0.5)) * 0.055 for k in range(4)]
        r2 = [b + (s1 * math.cos(k * math.pi * 0.5) + s2 * math.sin(k * math.pi * 0.5)) * 0.008 for k in range(4)]
        add_loft(bm, [r0, r1, r2], close_start=True, close_end=True)

    export_bm("thunder_spear", bm, uv_axis="y", smooth=False, color=(1.0, 0.92, 0.35, 1.0))


# ======================================================================================
# 15. LANÇA-FLECHA ESPIRITUAL PERFURANTE (pierce_lance.glb) — Patrulheiro Perfurar
# Ponta apontando para -Z (igual _arrow/_aim do power_fx.gd!)
# ======================================================================================
def build_pierce_lance():
    bm = bmesh.new()
    # Ponta larga de lança solar apontando para -Z
    head_profile = [
        (-1.35, 0.005, 0.005),
        (-0.82, 0.24,  0.075),
        (-0.58, 0.12,  0.065),
        (-0.32, 0.055, 0.055),
        ( 0.88, 0.042, 0.042),
        ( 1.08, 0.012, 0.012),
    ]
    rings = []
    for z, wx, hy in head_profile:
        rings.append([V(wx, 0.0, z), V(0.0, hy, z), V(-wx, 0.0, z), V(0.0, -hy, z)])
    add_loft(bm, rings, close_start=True, close_end=True)

    # 2 fitas helicoidais de vento/luz enroladas na lança
    for phase in (0.0, math.pi):
        ribbon = []
        steps = 16
        for i in range(steps):
            t = i / (steps - 1)
            z = -0.78 + t * 1.65
            ang = phase + t * math.tau * 1.4
            rad = 0.09 + math.sin(t * math.pi) * 0.20
            w = 0.055 * math.sin(t * math.pi) + 0.008
            cx, cy = math.cos(ang), math.sin(ang)
            ribbon.append([
                V(cx * (rad + w), cy * (rad + w), z),
                V(cx * rad,       cy * rad,       z + 0.03),
                V(cx * (rad - w), cy * (rad - w), z),
                V(cx * rad,       cy * rad,       z - 0.03),
            ])
        add_loft(bm, ribbon, close_start=True, close_end=True)

    # 3 aletas/penas varridas na cauda
    for k in range(3):
        ang = math.tau * k / 3.0
        ox, oy = math.cos(ang), math.sin(ang)
        sx, sy = -math.sin(ang), math.cos(ang)
        fin = [
            [V(ox * 0.04 + sx * 0.014, oy * 0.04 + sy * 0.014, 0.35),
             V(ox * 0.04 - sx * 0.014, oy * 0.04 - sy * 0.014, 0.35),
             V(ox * 0.28, oy * 0.28, 0.82),
             V(ox * 0.22, oy * 0.22, 1.05)],
        ]
        # Prisma fino de pena
        r0 = [V(ox * 0.03 + sx * 0.016, oy * 0.03 + sy * 0.016, 0.36),
              V(ox * 0.03 - sx * 0.016, oy * 0.03 - sy * 0.016, 0.36),
              V(ox * 0.03 - sx * 0.016, oy * 0.03 - sy * 0.016, 0.96),
              V(ox * 0.03 + sx * 0.016, oy * 0.03 + sy * 0.016, 0.96)]
        r1 = [V(ox * 0.26, oy * 0.26, 0.72),
              V(ox * 0.26, oy * 0.26, 0.74),
              V(ox * 0.22, oy * 0.22, 1.08),
              V(ox * 0.22, oy * 0.22, 1.06)]
        add_loft(bm, [r0, r1], close_start=True, close_end=True)

    export_bm("pierce_lance", bm, uv_axis="z", smooth=False, color=(1.0, 0.85, 0.32, 1.0))


# ======================================================================================
# 16. FLECHA EXPLOSIVA / FÊNIX (blast_arrow.glb) — Patrulheiro Explosiva & Chuva
# Ponta apontando para -Z
# ======================================================================================
def build_blast_arrow():
    bm = bmesh.new()
    # Ogiva/braseiro explosivo na frente + haste esculpida + penas varridas
    prof = [
        (-0.82, 0.005, 0.005),
        (-0.56, 0.14,  0.11),
        (-0.42, 0.16,  0.14),  # cápsula de brasa
        (-0.28, 0.12,  0.11),
        (-0.20, 0.032, 0.032),
        ( 0.58, 0.026, 0.026),
        ( 0.70, 0.008, 0.008),
    ]
    rings = [[V(math.cos(math.tau * k / 6) * wx, math.sin(math.tau * k / 6) * hy, z) for k in range(6)] for z, wx, hy in prof]
    add_loft(bm, rings, close_start=True, close_end=True)

    # 3 aletas de fogo na ogiva e 3 penas na cauda
    for k in range(3):
        ang = math.tau * k / 3.0
        ox, oy = math.cos(ang), math.sin(ang)
        sx, sy = -math.sin(ang), math.cos(ang)
        # Penas da cauda
        r0 = [V(ox * 0.025 + sx * 0.012, oy * 0.025 + sy * 0.012, 0.22),
              V(ox * 0.025 - sx * 0.012, oy * 0.025 - sy * 0.012, 0.22),
              V(ox * 0.025 - sx * 0.012, oy * 0.025 - sy * 0.012, 0.62),
              V(ox * 0.025 + sx * 0.012, oy * 0.025 + sy * 0.012, 0.62)]
        r1 = [V(ox * 0.17, oy * 0.17, 0.44),
              V(ox * 0.17, oy * 0.17, 0.46),
              V(ox * 0.14, oy * 0.14, 0.72),
              V(ox * 0.14, oy * 0.14, 0.70)]
        add_loft(bm, [r0, r1], close_start=True, close_end=True)

    export_bm("blast_arrow", bm, uv_axis="z", smooth=False, color=(1.0, 0.52, 0.14, 1.0))


# ======================================================================================
# 17. CONE DE ESTOURO / ROSA DE PÓLVORA 3D (gun_blast.glb) — Patrulheiro Armas Duplas
# Apontando para -Z, origem no cano (Z = 0)
# ======================================================================================
def build_gun_blast():
    bm = bmesh.new()
    # Cone estrelado de explosão balística (8 pontas em estrela ao longo de -Z)
    steps = [
        ( 0.00, 0.06, 0.04),
        (-0.28, 0.44, 0.20),
        (-0.68, 0.68, 0.34),
        (-1.15, 0.92, 0.55),
        (-1.38, 0.04, 0.03),
    ]
    rings = []
    for z, r_out, r_in in steps:
        ring = []
        for k in range(16):
            ang = math.tau * k / 16.0
            r = r_out if k % 2 == 0 else r_in
            ring.append(V(math.cos(ang) * r, math.sin(ang) * r, z))
        rings.append(ring)
    add_loft(bm, rings, close_start=True, close_end=True)

    # Anel de choque transversal na saída do tiro
    add_torus_faceted(bm, 0.52, 0.042, major_seg=16, minor_seg=4, y_offset=0.0, tilt=Euler((math.pi * 0.5, 0, 0), "XYZ"))
    for v in bm.verts:
        if abs(v.co.z) < 0.06 and math.hypot(v.co.x, v.co.y) > 0.35:
            v.co.z -= 0.42

    export_bm("gun_blast", bm, uv_axis="z", smooth=False, color=(1.0, 0.82, 0.38, 1.0))


# ======================================================================================
# 18. ESFERA ESPIRITUAL TURBULENTA ESTILO HIRA (spirit_sphere.glb)
# Esfera orgânica esculpida com espirais de energia em relevo + 12 pingentes/estalactites
# cristalinas gotejando pela base + 2 faixas helicoidais envolventes.
# ======================================================================================
def build_spirit_sphere():
    bm = bmesh.new()
    rng = random.Random(404)

    # Núcleo esférico com ondas espirais esculpidas (subdivision 3 = ~640 faces limpas)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.92)
    for v in ret["verts"]:
        p = v.co
        r = max(p.length, 0.0001)
        n = p / r
        ang = math.atan2(n.z, n.x)
        # Ondas espirais fluindo ao redor da esfera + cristas orgânicas estilo gelo/energia
        swirl = math.sin(ang * 4.0 + n.y * 7.5) * 0.085
        crest = math.cos(ang * 7.0 - n.y * 5.0) * 0.05
        drip_zone = max(0.0, -n.y - 0.15)
        drip_wave = (math.sin(ang * 6.0) * 0.5 + 0.5) * drip_zone * 0.24
        disp = 1.0 + swirl + crest + drip_wave
        v.co = n * (0.92 * disp)
        if n.y < -0.25:
            v.co.y -= drip_wave * 0.45

    # 12 pingentes / estalactites cristalinas gotejando da metade inferior (silhueta icônica da referência!)
    for i in range(12):
        ang = math.tau * i / 12.0 + rng.uniform(-0.14, 0.14)
        rad = rng.uniform(0.28, 0.84)
        start_y = -math.sqrt(max(0.08, 0.86 - rad * rad)) * 0.82
        length = rng.uniform(0.45, 0.96) * (1.15 if i % 3 == 0 else 0.78)
        thick = rng.uniform(0.09, 0.16)
        base_c = V(math.cos(ang) * rad, start_y, math.sin(ang) * rad)
        # Ponta voltada para baixo (-Y), levemente varrida para fora
        out = V(math.cos(ang), 0.0, math.sin(ang))
        rings = []
        for s in range(5):
            t = s / 4.0
            center = base_c + out * (math.sin(t * math.pi) * 0.06) + V(0.0, -t * length, 0.0)
            rw = thick * ((1.0 - t) ** 0.85) + 0.006
            rings.append([
                center + V(math.cos(math.tau * k / 5 + t * 0.8) * rw, 0.0, math.sin(math.tau * k / 5 + t * 0.8) * rw)
                for k in range(5)
            ])
        add_loft(bm, rings, close_start=True, close_end=True)

    # 2 faixas helicoidais de energia abraçando a esfera
    for phase in (0.0, math.pi):
        ribbon = []
        steps = 22
        for i in range(steps):
            t = i / (steps - 1)
            lat = -0.58 + t * 1.18
            lon = phase + t * math.tau * 1.15
            rad = (1.06 + 0.07 * math.sin(t * math.pi)) * math.cos(lat * 1.15)
            y = math.sin(lat * 1.25) * 0.98
            env = math.sin(t * math.pi) ** 0.7
            w = 0.12 * env + 0.012
            th = 0.032 * env + 0.006
            cx, cz = math.cos(lon), math.sin(lon)
            p_c = V(cx * rad, y, cz * rad)
            out = V(cx, 0.0, cz)
            ribbon.append([
                p_c + V(0, w, 0),
                p_c + out * th,
                p_c - V(0, w, 0),
                p_c - out * th,
            ])
        add_loft(bm, ribbon, close_start=True, close_end=True)

    export_bm("spirit_sphere", bm, uv_axis="y", smooth=True, color=(0.35, 0.86, 1.0, 1.0))


# ======================================================================================
# 19. RAÍZES ESPIRITUAIS RETORCIDAS (spirit_roots.glb) — Druida Bosque Vital / Raízes
# Anel de 8 raízes orgânicas subindo do solo e curvando-se em gaiola sagrada
# ======================================================================================
def build_spirit_roots():
    bm = bmesh.new()
    rng = random.Random(505)
    for i in range(8):
        ang = math.tau * i / 8.0 + rng.uniform(-0.1, 0.1)
        out = V(math.cos(ang), 0.0, math.sin(ang))
        side = V(-math.sin(ang), 0.0, math.cos(ang))
        h = rng.uniform(1.15, 1.75)
        rings = []
        steps = 8
        for s in range(steps):
            t = s / (steps - 1)
            rad = 1.02 - math.sin(t * math.pi * 0.85) * 0.28 + (t ** 2) * 0.12
            sway = math.sin(t * math.pi * 1.5 + i) * 0.16
            center = out * rad + side * sway + V(0.0, -0.06 + t * h, 0.0)
            rw = 0.11 * ((1.0 - t) ** 0.72) + 0.012
            rings.append([
                center + out * rw,
                center + side * rw,
                center - out * rw,
                center - side * rw,
            ])
        add_loft(bm, rings, close_start=True, close_end=True)

    export_bm("spirit_roots", bm, uv_axis="y", smooth=False, color=(0.38, 0.86, 0.34, 1.0))


# ======================================================================================
# 20. FLOR / LÓTUS ESPIRITUAL ESMERALDA (grove_bloom.glb) — Druida Bosque Vital / Cura
# ======================================================================================
def build_grove_bloom():
    bm = bmesh.new()
    # Duas camadas de pétalas erguidas em cálice de luz
    for layer, (count, r0, r1, h, phase) in enumerate([
        (6, 0.16, 0.82, 0.52, 0.0),
        (6, 0.12, 0.56, 0.82, math.pi / 6.0),
    ]):
        for i in range(count):
            ang = phase + math.tau * i / count
            out = V(math.cos(ang), 0.0, math.sin(ang))
            side = V(-math.sin(ang), 0.0, math.cos(ang))
            rings = []
            for s in range(5):
                t = s / 4.0
                rad = r0 + (r1 - r0) * t
                y = 0.05 + math.sin(t * math.pi * 0.65) * h
                w = math.sin(t * math.pi) * (0.24 if layer == 0 else 0.16) + 0.014
                th = 0.032 * (1.0 - t * 0.7) + 0.006
                c = out * rad + V(0.0, y, 0.0)
                rings.append([
                    c + side * w,
                    c + V(0.0, th, 0.0),
                    c - side * w,
                    c - V(0.0, th, 0.0),
                ])
            add_loft(bm, rings, close_start=True, close_end=True)

    # Pistilo cristalino central
    add_prism(bm, V(0.0, 0.06, 0.0), 0.16, 0.68, sides=6, taper_top=0.0, taper_bot=0.7)

    export_bm("grove_bloom", bm, uv_axis="y", smooth=False, color=(0.45, 0.96, 0.42, 1.0))


# ======================================================================================
# 21. ARMADILHA DE MANDÍBULAS RÚNICAS (hunter_trap.glb) — Patrulheiro Caçador (Q)
# ======================================================================================
def build_hunter_trap():
    bm = bmesh.new()
    add_torus_faceted(bm, 0.52, 0.055, major_seg=18, minor_seg=4, y_offset=0.06, z_flat=0.7)
    add_torus_faceted(bm, 0.24, 0.035, major_seg=12, minor_seg=4, y_offset=0.05, z_flat=0.6)
    # 10 dentes curvos de mandíbula apontando para cima e para o centro
    for i in range(10):
        ang = math.tau * i / 10.0
        out = V(math.cos(ang), 0.0, math.sin(ang))
        side = V(-math.sin(ang), 0.0, math.cos(ang))
        base = out * 0.50 + V(0.0, 0.08, 0.0)
        mid = out * 0.44 + V(0.0, 0.24, 0.0)
        tip = out * 0.28 + V(0.0, 0.36, 0.0)
        r0 = [base + side * 0.06, base + out * 0.04, base - side * 0.06, base - out * 0.04]
        r1 = [mid + side * 0.04, mid + out * 0.03, mid - side * 0.04, mid - out * 0.03]
        r2 = [tip + side * 0.008, tip + out * 0.008, tip - side * 0.008, tip - out * 0.008]
        add_loft(bm, [r0, r1, r2], close_start=True, close_end=True)

    export_bm("hunter_trap", bm, uv_axis="radial", smooth=False, color=(0.95, 0.78, 0.34, 1.0))


# ======================================================================================
# 22. VÓRTICE DE SOMBRAS & LÂMINAS (shadow_vortex.glb) — Assassino (Smoke) / Passo Cortante
# ======================================================================================
def build_shadow_vortex():
    bm = bmesh.new()
    # 5 fitas-lâmina espiralando para cima em cone dramático
    for i in range(5):
        phase = math.tau * i / 5.0
        rings = []
        steps = 14
        for s in range(steps):
            t = s / (steps - 1)
            ang = phase + t * math.tau * 0.95
            rad = 0.55 + t * 0.72
            y = 0.05 + t * 2.15
            env = math.sin(t * math.pi) ** 0.65
            w = 0.16 * env + 0.012
            th = 0.03 * env + 0.006
            cx, cz = math.cos(ang), math.sin(ang)
            p_c = V(cx * rad, y, cz * rad)
            out = V(cx, 0.0, cz)
            rings.append([
                p_c + V(0.0, w, 0.0),
                p_c + out * th,
                p_c - V(0.0, w, 0.0),
                p_c - out * th,
            ])
        add_loft(bm, rings, close_start=True, close_end=True)

    export_bm("shadow_vortex", bm, uv_axis="y", smooth=False, color=(0.56, 0.82, 1.0, 1.0))


def main():
    build_judgment_sword()
    build_celestial_halo()
    build_aegis_shield()
    build_war_crest()
    build_crater_ring()
    build_phantom_blade()
    build_slash_crescent()
    build_ice_comet()
    build_ice_spire()
    build_arcane_ward()
    build_arcane_sigil()
    build_fire_meteor()
    build_magma_fang()
    build_thunder_spear()
    build_pierce_lance()
    build_blast_arrow()
    build_gun_blast()
    build_spirit_sphere()
    build_spirit_roots()
    build_grove_bloom()
    build_hunter_trap()
    build_shadow_vortex()
    print("ALL POWER VFX MODELS BUILT:", OUT_DIR)


if __name__ == "__main__":
    main()
