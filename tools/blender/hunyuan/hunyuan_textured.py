"""Forma + textura no Space do Hunyuan3D (pede ~270 s de GPU; precisa de cota no Hugging Face).
    hunyuan_textured.py <imagem.png> <saida.glb>"""
import sys, shutil
from gradio_client import Client, handle_file
from huggingface_hub import get_token

client = Client("tencent/Hunyuan3D-2.1", token=get_token(), httpx_kwargs={"timeout": 900}, verbose=False)
res = client.predict(image=handle_file(sys.argv[1]), mv_image_front=None, mv_image_back=None,
                     mv_image_left=None, mv_image_right=None, steps=30, guidance_scale=5.0, seed=1234,
                     octree_resolution=256, check_box_rembg=True, num_chunks=8000, randomize_seed=False,
                     api_name="/generation_all")
files = [r.get("value", r) if isinstance(r, dict) else r for r in res[:2]]
print(files)
shutil.copy(files[-1], sys.argv[2])
print("OK", sys.argv[2])
