"""Formas do Druida, passo 1: reduz a malha do Hunyuan, vira a frente para -Y e põe em metros.
    blender -b --factory-startup -P tools/blender/druid_prep.py -- bear|eagle|dolphin [--ruler pasta]
Entra docs/art/creatures/novos/*.glb, sai docs/art/creatures/druida/<forma>_limpo.glb (com UV)."""
import bpy, bmesh, sys, pathlib, math
from mathutils import Matrix, Vector as V
ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC, DIR = ROOT / "docs/art/creatures/novos", ROOT / "docs/art/creatures/druida"
# arquivo, faces, giro em Z, maior medida em metros (urso e golfinho: comprimento; águia: envergadura)
SPEC = {"bear": ("urso_hunyuan", 16000, 0, 2.55), "eagle": ("aguia_hunyuan", 16000, 0, 3.9), "dolphin": ("golfinho_corrigido", 9000, 90, 2.9)}

def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    name = a[0]
    file, faces, turn, size = SPEC[name]
    DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SRC / f"{file}.glb"))
    o = next(x for x in bpy.data.objects if x.type == "MESH")
    w = o.matrix_world.copy(); o.parent = None; o.matrix_world.identity()
    o.data.transform(Matrix.Rotation(math.radians(turn), 4, "Z") @ w)
    for x in list(bpy.data.objects):
        if x is not o: bpy.data.objects.remove(x, do_unlink=True)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bm.to_mesh(o.data); bm.free()
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    m = o.modifiers.new("d", "DECIMATE"); m.ratio = faces / sum(len(p.vertices) - 2 for p in o.data.polygons)
    m.use_symmetry = False; bpy.ops.object.modifier_apply(modifier="d")
    c = [v.co for v in o.data.vertices]
    lo, hi = V([min(p[i] for p in c) for i in range(3)]), V([max(p[i] for p in c) for i in range(3)])
    k = size / max(hi - lo); mid = (lo + hi) / 2
    o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation(-V((mid.x, mid.y, lo.z))))
    o.name = o.data.name = name
    for p in o.data.polygons: p.use_smooth = True
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=.004); bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.export_scene.gltf(filepath=str(DIR / f"{name}_limpo.glb"), export_format="GLB")
    d = o.dimensions
    print("## OK", name, "faces", len(o.data.polygons), "medidas", [round(x, 2) for x in d])
    if "--ruler" in a: ruler(o, name, a[a.index("--ruler") + 1])

def ruler(o, name, folder):
    sc = bpy.context.scene; sc.render.engine = "BLENDER_WORKBENCH"; sc.display.shading.show_cavity = True
    sc.render.resolution_x = sc.render.resolution_y = 1000
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 4.2 if name == "eagle" else 3.2
    for n, d, r in (("lado", V((1, 0, 0)), None), ("frente", V((0, -1, 0)), None), ("topo", V((0, 0, 1)), (0, 0, 0))):
        cam.location = V((0, 0, o.dimensions.z / 2)) + d * 20
        cam.rotation_euler = r or (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{folder}/reg_{name}_{n}.png"; bpy.ops.render.render(write_still=True)
    print("## regua", name, o.dimensions.z / 2, cam.data.ortho_scale)
main()
