"""Pintura natural do golfinho do mar (a do Druida é verde, com runas). Mesma malha e mesmo UV de
assets/druid/dolphin.glb; grava assets/world/marine/dolphin_natural.png.

    blender -b --factory-startup -P tools/blender/marine_dolphin_paint.py
"""
import bpy, pathlib, sys
import numpy as np
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import marine_texture as mt
ROOT = pathlib.Path(__file__).resolve().parents[2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ROOT / "assets/druid/dolphin.glb"))
o = max((x for x in bpy.data.objects if x.type == "MESH"), key=lambda x: len(x.data.vertices))
co, nor, tri, loops = mt.mesh_arrays(o)
# As nadadeiras dividem pedaços do UV com a barriga: pinta elas por último, por cima
order = np.argsort(np.abs(co[tri][..., 0]).max(1)); tri, loops = tri[order], loops[order]
S = 1024
uv = np.array([l.uv[:] for l in o.data.uv_layers.active.data])[loops]
uv = np.stack([uv[..., 0] * S - .5, (1 - uv[..., 1]) * S - .5], -1)
m, hit, _ = mt.raster(uv, np.concatenate([co[tri], nor[tri]], 2), S, S)
p, n = m[hit][:, :3], m[hit][:, 3:]
n = n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9)
print("## limites", co.min(0).round(2), co.max(0).round(2))
hexc = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
back, flank, belly, fin = hexc("3f566b"), hexc("7f97a8"), hexc("e9eff1"), hexc("35495c")
st = mt.smooth01
# meio do corpo ao longo do comprimento (sem nadadeiras): altura média dos pontos perto do eixo
bins = np.linspace(co[:, 1].min(), co[:, 1].max(), 25); mid = []; half = []
for a, b in zip(bins[:-1], bins[1:]):
    s = co[(co[:, 1] >= a) & (co[:, 1] <= b) & (np.abs(co[:, 0]) < .26)]
    lo, hi = np.percentile(s[:, 2], [4, 90]); mid.append((lo + hi) / 2); half.append(max((hi - lo) / 2, .04))
c = (bins[:-1] + bins[1:]) / 2
v = (p[:, 2] - np.interp(p[:, 1], c, mid)) / np.interp(p[:, 1], c, half)
wave = .10 * np.sin(p[:, 1] * 4.0)                      # a divisa sobe e desce ao longo do flanco
col = np.repeat(flank[None], len(p), 0)
k = st(.12, .42, v * .6 + n[:, 2] * .4 + wave)[:, None]; col = col * (1 - k) + back * k
k = st(-.18, -.42, v * .6 + n[:, 2] * .4 + wave)[:, None]; col = col * (1 - k) + belly * k
length = co[:, 1].max() - co[:, 1].min()
far = st(.23, .31, np.abs(p[:, 0]))[:, None]; col = col * (1 - far) + fin * far        # peitorais e cauda
up = st(1.15, 1.5, v)[:, None]; col = col * (1 - up) + fin * up                         # dorsal
tex = np.zeros((S, S, 3), np.float32); tex[hit] = col
old = bpy.data.images.load(str(ROOT / "assets/druid/dolphin_paint.png")); w, h = old.size
op = np.array(old.pixels[:], np.float32).reshape(h, w, 4)[::-1, :, :3]
lum = op.mean(2)
for x0, x1 in ((98, 134), (430, 464)):                  # olhos: os mesmos do desenho, sem o verde
    y0, y1 = 896, 992
    e = lum[y0:y1, x0:x1]; dark = np.clip((0.30 - e) / .12, 0, 1)
    gy, gx = np.mgrid[y0:y1, x0:x1]
    r = ((gx - (x0 + x1) / 2) / ((x1 - x0) / 2)) ** 2 + ((gy - (y0 + y1) / 2) / ((y1 - y0) / 2)) ** 2
    pupil = r < .62
    a = np.where(pupil, 1.0, 0.0)[..., None]
    eye = np.where(e[..., None] > .55, np.array([.95, .97, 1.0]), np.array([.035, .045, .06]))
    tex[y0:y1, x0:x1] = tex[y0:y1, x0:x1] * (1 - a) + eye * a
tex = mt.grow(tex, hit, 10)
mt.save_image("dolphin_natural", np.clip(tex, 0, 1), ROOT / "assets/world/marine/dolphin_natural.png")
