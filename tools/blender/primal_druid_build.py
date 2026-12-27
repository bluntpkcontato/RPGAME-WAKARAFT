"""Formas Primais do Druida (Gorila, Elefante, Grifo, Tubarão-Martelo):
Decima os GLBs PBR do Hunyuan V3.1 preservando UV, extrai a textura pintada com máscara
emissiva das runas ciano no canal alfa (assets/druid/<forma>_paint.png), cria esqueleto
e animações compatíveis com scripts/player/druid_form_visual.gd e grava assets/druid/<forma>.glb.

    blender -b --factory-startup -P tools/blender/primal_druid_build.py
"""
import bpy, bmesh, math, pathlib, sys
import numpy as np
from mathutils import Vector as V, Matrix
from mathutils.kdtree import KDTree

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import quadruped_rig as Q
import primal_rigs as R
from quadruped_rig import rot, smooth, keys, TAU

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets/druid"
OUT_DIR.mkdir(parents=True, exist_ok=True)
PREVIEW_DIR = pathlib.Path(r"C:/Users/blunt/.gemini/antigravity/brain/0d440c60-d177-4c38-a8eb-548cb9f8abfe/scratch/primal_rig_preview")
PREVIEW_DIR.mkdir(parents=True, exist_ok=True)

Q.OUT = OUT_DIR

SRC = {
    "gorilla":  (r"c:/Users/blunt/OneDrive/Documentos/RPGAME/druid_forms_3d_prep/gorila/gorila_hunyuan_v31_pbr.glb", 14000,   0, 2.15),
    "elephant": (r"c:/Users/blunt/OneDrive/Documentos/RPGAME/druid_forms_3d_prep/elefante/elefante_hunyuan_v31_pbr.glb", 15000,  90, 2.75),
    "griffin":  (r"c:/Users/blunt/OneDrive/Documentos/RPGAME/druid_forms_3d_prep/grifo/grifo_hunyuan_v31_pbr.glb", 15000,  90, 2.80),
    "shark":    (r"c:/Users/blunt/OneDrive/Documentos/RPGAME/druid_forms_3d_prep/tubarao/tubarao_hunyuan_v31_pbr.glb", 10000, -90, 3.05),
}


def extract_paint_with_runes(name):
    """Extract embedded PBR baseColor texture -> 1024x1024 RGBA where A = glowing cyan rune mask (pure Blender+numpy)."""
    albedo = None
    for im in bpy.data.images:
        low = im.name.lower()
        if "normal" in low or "rough" in low or "metal" in low:
            continue
        if im.size[0] >= 512:
            albedo = im
            break
    if albedo is None:
        raise RuntimeError(f"No albedo image found for {name}")
    # Scale cleanly in Blender first to 1024x1024 so pixel processing is instantaneous!
    albedo_copy = albedo.copy()
    albedo_copy.scale(1024, 1024)
    w, h = albedo_copy.size[0], albedo_copy.size[1]
    pix = np.empty(w * h * 4, dtype=np.float32)
    albedo_copy.pixels.foreach_get(pix)
    rgba = pix.reshape(h, w, 4)
    rgb = np.clip(rgba[:, :, :3], 0.0, 1.0)

    # Detect glowing cyan/aqua runes, eyes, and gorilla crystal amulet:
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    cyan_diff = np.minimum(g, b) - r
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    glow = np.clip((cyan_diff - 0.11) / 0.18, 0.0, 1.0) * np.clip((lum - 0.32) / 0.25, 0.0, 1.0)
    bright_aqua = np.clip((np.minimum(g, b) - 0.62) / 0.25, 0.0, 1.0) * np.clip((0.68 - r) / 0.25, 0.0, 1.0)
    mask = np.clip(np.maximum(glow, bright_aqua) * 1.35, 0.0, 1.0)

    # Simple 3x3 box blur on mask for soft glowing rune edges
    pad = np.pad(mask, 1, mode="edge")
    mask_blur = (
        pad[:-2, :-2] + pad[:-2, 1:-1] + pad[:-2, 2:]
        + pad[1:-1, :-2] + pad[1:-1, 1:-1] + pad[1:-1, 2:]
        + pad[2:, :-2] + pad[2:, 1:-1] + pad[2:, 2:]
    ) / 9.0
    rgba[:, :, 3] = np.clip(mask_blur, 0.0, 1.0)

    out_path = OUT_DIR / f"{name}_paint.png"
    out_im = bpy.data.images.new(f"{name}_paint", width=w, height=h, alpha=True)
    out_im.colorspace_settings.name = "sRGB"
    out_im.pixels.foreach_set(rgba.ravel())
    out_im.filepath_raw = str(out_path)
    out_im.file_format = "PNG"
    out_im.save()
    glow_pct = float((mask_blur > 0.16).mean() * 100.0)
    print(f"## PAINT {name}: {out_path.name} (glow_pixels={glow_pct:.2f}%)")
    bpy.data.images.remove(albedo_copy)
    bpy.data.images.remove(out_im)
    return out_path


def load_and_prep(name):
    path, target_faces, turn_deg, target_size = SRC[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    paint_path = extract_paint_with_runes(name)

    o = next(x for x in bpy.data.objects if x.type == "MESH")
    w = o.matrix_world.copy()
    o.parent = None
    o.matrix_world.identity()
    o.data.transform(Matrix.Rotation(math.radians(turn_deg), 4, "Z") @ w)
    for x in list(bpy.data.objects):
        if x is not o:
            bpy.data.objects.remove(x, do_unlink=True)

    # Remove doubles gently while keeping UV seams intact
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(o.data)
    bm.free()

    # Decimate preserving UVs
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    cur_tris = sum(max(1, len(p.vertices) - 2) for p in o.data.polygons)
    if cur_tris > target_faces:
        m = o.modifiers.new("dec", "DECIMATE")
        m.ratio = target_faces / float(cur_tris)
        m.use_symmetry = False
        bpy.ops.object.modifier_apply(modifier="dec")

    # Normalize scale in meters: center XY, bottom at Z=0
    c = [v.co for v in o.data.vertices]
    lo = V([min(p[i] for p in c) for i in range(3)])
    hi = V([max(p[i] for p in c) for i in range(3)])
    k = target_size / max(hi - lo)
    mid = (lo + hi) / 2.0
    o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-V((mid.x, mid.y, lo.z))))
    o.name = o.data.name = name
    for p in o.data.polygons:
        p.use_smooth = True

    d = o.dimensions
    print(f"## PREP {name}: faces={len(o.data.polygons)} dims=({d.x:.2f}, {d.y:.2f}, {d.z:.2f})")
    return o, paint_path


def set_weights(obj, arm, bones, fn):
    g = {n: obj.vertex_groups.new(name=n) for n in bones}
    ws = [fn(v.co) for v in obj.data.vertices]
    near = [[] for _ in ws]
    for e in obj.data.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    for _ in range(2):
        ws = [
            {
                k: ws[i].get(k, 0.0) * 0.5 + sum(ws[j].get(k, 0.0) for j in ns) * 0.5 / len(ns)
                for k in set(ws[i]).union(*[ws[j] for j in ns])
            }
            if ns
            else ws[i]
            for i, ns in enumerate(near)
        ]
    seen = {}
    for i, v in enumerate(obj.data.vertices):
        ws[i] = seen.setdefault(tuple(round(x, 4) for x in v.co), ws[i])
    for i, w in enumerate(ws):
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in top)
        if tot <= 1e-6:
            g["body"].add([i], 1.0, "REPLACE")
            continue
        for n, v in top:
            if v > 1e-4:
                g[n].add([i], v / tot, "REPLACE")
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm


# ==============================================================================
# 4. HAMMERHEAD SHARK (Lateral S-wave aquatic predator — compatible with Dolphin clips!)
# ==============================================================================
class SharkRig:
    NAMES = ["head", "neck", "chest", "body", "tail1", "tail2", "fluke"]

    def __init__(self, co):
        self.y0 = min(c.y for c in co)
        self.y1 = max(c.y for c in co)
        self.H = max(c.z for c in co)
        L = self.y1 - self.y0
        zc = self.H * 0.42
        # 8 stations from hammerhead nose (y0) to tail fin tip (y1)
        fracs = [0.00, 0.16, 0.32, 0.48, 0.64, 0.78, 0.90, 1.00]
        self.Y = [self.y0 + f * L for f in fracs]
        p = [V((0, y, zc)) for y in self.Y]
        b = self.bones = {
            "body":  (p[3], p[4], None),
            "chest": (p[3], p[2], "body"),
            "neck":  (p[2], p[1], "chest"),
            "head":  (p[1], p[0], "neck"),
            "tail1": (p[4], p[5], "body"),
            "tail2": (p[5], p[6], "tail1"),
            "fluke": (p[6], p[7], "tail2"),
        }
        for s, sx in (("L", 1), ("R", -1)):
            b["fin" + s] = (V((0.18 * sx, self.Y[2], zc * 0.65)), V((0.55 * sx, self.Y[3], zc * 0.20)), "chest")

    def weights(self, c):
        Y = self.Y
        cut = Y[1:-1]
        n = self.NAMES
        w = {}
        left = 1.0
        span = (self.y1 - self.y0) * 0.06
        for i, yc in enumerate(cut):
            s = smooth(yc - span, yc + span, c.y)
            w[n[i]] = left * (1.0 - s)
            left *= s
        w[n[-1]] = left
        # Pectoral fins (exclude wide hammerhead near nose!)
        in_pec_y = smooth(Y[1] + span, Y[2], c.y) * (1.0 - smooth(Y[3], Y[4], c.y))
        f = smooth(0.22, 0.34, abs(c.x)) * in_pec_y * (c.z < self.H * 0.50)
        k = "finL" if c.x >= 0 else "finR"
        w = {a: v * (1.0 - f) for a, v in w.items()}
        w[k] = f
        return w

    def pose(self, com=(0, 0, 0), pitch=0.0, roll=0.0, yaw=0.0, side=None, bend=None, fin=(0.0, 0.0)):
        b, D, P = self.bones, {}, {}
        side, bend = side or {}, bend or {}
        base = rot(0, 0, yaw) @ rot(pitch) @ rot(0, roll, 0)
        for n in b:
            if not n.startswith("fin"):
                D[n] = base @ rot(bend.get(n, 0.0), 0.0, side.get(n, 0.0))
        P["body"] = b["body"][0] + V(com)
        for n in ("chest", "neck", "head", "tail1", "tail2", "fluke"):
            p = b[n][2]
            P[n] = P[p] + D[p] @ (b[n][0] - b[p][0])
        for s, sx in (("L", 1), ("R", -1)):
            D["fin" + s] = D["chest"] @ rot(fin[1], fin[0] * sx, 0)
            P["fin" + s] = P["chest"] + D["chest"] @ (b["fin" + s][0] - b["chest"][0])
        return D, P

    def wave(self, t, amp):
        # Authentic shark horizontal lateral S-wave!
        # a amplitude cresce até a cauda; a cabeça de martelo varre com um tremor mais rápido por cima
        s = lambda d, f=1: math.sin(TAU * (t * f - d))
        return dict(
            com=(0.035 * amp * s(0.0), 0, 0.02 * amp * s(0.25)),
            yaw=0.05 * amp * s(0.10),
            roll=0.09 * amp * s(0.30),
            side={
                "head":  -0.13 * amp * s(0.02) - 0.05 * s(0.10, 2),
                "neck":  -0.07 * amp * s(0.08) - 0.02 * s(0.14, 2),
                "chest":  0.01 * amp * s(0.16),
                "body":   0.09 * amp * s(0.26),
                "tail1":  0.24 * amp * s(0.36),
                "tail2":  0.42 * amp * s(0.46),
                "fluke":  0.60 * amp * s(0.58),
            },
            fin=(0.10 * s(0.2), 0.08 * s(0.3)),
        )

    def idle(self, t): return self.pose(**self.wave(t, 0.42))
    def swim(self, t): return self.pose(**self.wave(t, 1.05))

    def dash(self, t):
        c = self.wave(t * 2.0, 1.25)
        u = smooth(0.08, 0.80, t)
        c["roll"] = TAU * u
        c["fin"] = (-0.30, 0.45)
        return self.pose(**c)

    def sonar(self, t):
        # Predator lunge/bite thrust
        k = keys(t, [
            (0.00, {"y": 0.0, "s": 0.0, "p": 0.0}),
            (0.28, {"y": 0.16, "s": -0.25, "p": -0.10}),
            (0.46, {"y": -0.26, "s": 0.35, "p": 0.12}),
            (0.64, {"y": -0.16, "s": 0.20, "p": 0.06}),
            (1.00, {"y": 0.0, "s": 0.0, "p": 0.0}),
        ])
        return self.pose((0, k["y"], 0), pitch=k["p"],
                         side={"head": k["s"] * 0.5, "tail1": -k["s"] * 0.6, "tail2": -k["s"], "fluke": -k["s"] * 1.4})

    def slap(self, t):
        # Heavy lateral tail whip!
        k = keys(t, [
            (0.00, {"s": 0.0, "r": 0.0}),
            (0.28, {"s": -0.55, "r": -0.25}),
            (0.46, {"s":  0.75, "r":  0.28}),
            (0.64, {"s":  0.48, "r":  0.18}),
            (1.00, {"s": 0.0, "r": 0.0}),
        ])
        return self.pose(roll=k["r"], side={"head": -k["s"] * 0.3, "body": k["s"] * 0.2, "tail1": k["s"] * 0.6, "tail2": k["s"], "fluke": k["s"] * 1.4})

    def leap(self, t):
        p = keys(t, [(0, {"p": -0.1}), (0.18, {"p": -0.72}), (0.50, {"p": 0.0}), (0.82, {"p": 0.72}), (1.0, {"p": 0.0})])
        h = 1.15 * math.sin(math.pi * t)
        w = self.wave(t * 1.5, 0.9)
        w["com"] = (0, 0, h)
        w["pitch"] = p["p"]
        return self.pose(**w)


CLIPS = {
    "shark": {
        "idle": ("idle", 2.2, True), "swim": ("swim", 0.90, True), "dash": ("dash", 0.70, False),
        "sonar": ("sonar", 0.62, False), "slap": ("slap", 0.70, False), "leap": ("leap", 0.90, False),
    },
}


def build_one(name):
    obj, paint_path = load_and_prep(name)
    co = [v.co for v in obj.data.vertices]
    if name == "shark":
        rig = SharkRig(co)
        arm = Q.build(obj, rig.bones)
        set_weights(obj, arm, rig.bones, rig.weights)
        table = CLIPS[name]
    else:      # gorila, elefante e grifo: primal_rigs.py
        rig = {"gorilla": R.Gorilla, "elephant": R.Elephant, "griffin": R.Griffin}[name](co)
        obj["_paint"] = str(paint_path)
        arm = R.finish(obj, rig, Q.build)
        del obj["_paint"]
        table = rig.clips()

    # Clean spirit placeholder material (Godot overrides with spirit_beast.gdshader + <name>_paint.png)
    obj.data.materials.clear()
    m = bpy.data.materials.new("espirito")
    obj.data.materials.append(m)

    Q.bake(arm, table, lambda pose, t: getattr(rig, pose)(t), {"body"})
    Q.export(name)
    glb_size = (OUT_DIR / f"{name}.glb").stat().st_size
    print(f"## EXPORTED {name}.glb: {glb_size/1024:.1f} KB, {len(obj.data.polygons)} faces, {len(table)} clips")


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(SRC.keys())
    for name in targets:
        build_one(name)


if __name__ == "__main__":
    main()
