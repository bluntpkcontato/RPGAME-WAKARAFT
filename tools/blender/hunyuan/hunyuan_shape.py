"""Forma no Hunyuan3D-2.1 (Space do HF), uma imagem RGBA, com novas tentativas.
    hunyuan_shape.py <saida.glb> <imagem_rgba.png> [semente=1234] [octree=384]
Tenta com o login do HF e, se a cota acabar, sem login. Roda no venv do gradio_client."""
import shutil
import sys
import time

from gradio_client import Client, handle_file
from huggingface_hub import get_token

out, img = sys.argv[1], sys.argv[2]
seed = int(sys.argv[3]) if len(sys.argv) > 3 else 1234
octree = int(sys.argv[4]) if len(sys.argv) > 4 else 384
for attempt in range(6):
    for tok in (get_token(), False):
        try:
            c = Client("tencent/Hunyuan3D-2.1", token=tok, httpx_kwargs={"timeout": 600}, verbose=False)
            t = time.time()
            res = c.predict(image=handle_file(img), mv_image_front=None, mv_image_back=None, mv_image_left=None,
                            mv_image_right=None, steps=30, guidance_scale=5.0, seed=seed, octree_resolution=octree,
                            check_box_rembg=False, num_chunks=8000, randomize_seed=False, api_name="/shape_generation")
            r = res[0]
            r = r.get("value", r) if isinstance(r, dict) else r
            shutil.copy(r, out)
            print("OK", out, round(time.time() - t), "s", "login" if tok else "anônimo")
            sys.exit(0)
        except Exception as e:  # cota, conexão caída (10054): tenta de novo
            print("falhou", attempt, "login" if tok else "anônimo", str(e)[:120])
            if "ZeroGPU" in str(e) and "limit" in str(e) and not tok:
                print("COTA: a cota diária de GPU do Hugging Face acabou (login e anônimo); tente mais tarde")
                sys.exit(2)
            time.sleep(5)
sys.exit(1)
