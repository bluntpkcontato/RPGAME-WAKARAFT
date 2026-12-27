"""Forma no Hunyuan3D-2.1 (Space) com vistas extras opcionais.
    hunyuan_mv.py <saida.glb> <frente.png> [costas.png [esquerda.png [direita.png]]]
Sem as vistas extras é igual ao hunyuan_hair.py (uma imagem só)."""
import sys, shutil, time
from gradio_client import Client, handle_file
from huggingface_hub import get_token

if not 3 <= len(sys.argv) <= 6:
    raise SystemExit(__doc__)
out, front = sys.argv[1:3]
extra = sys.argv[3:] + [None] * (6 - len(sys.argv))
f = lambda p: handle_file(p) if p else None
client = Client("tencent/Hunyuan3D-2.1", token=get_token(), httpx_kwargs={"timeout": 600}, verbose=False)
t = time.time()
res = client.predict(image=f(front), mv_image_front=f(front) if extra[0] else None,
                     mv_image_back=f(extra[0]), mv_image_left=f(extra[1]), mv_image_right=f(extra[2]),
                     steps=30, guidance_scale=5.0, seed=1234, octree_resolution=256,
                     check_box_rembg=True, num_chunks=8000, randomize_seed=False,
                     api_name="/shape_generation")
r = res[0]
r = r.get("value", r) if isinstance(r, dict) else r
shutil.copy(r, out)
print("OK", out, round(time.time() - t), "s")
