import sys, shutil, os, time, traceback
from gradio_client import Client, handle_file
try:
    from huggingface_hub import get_token  # login: hf auth login (mais cota de GPU)
except ImportError:
    from huggingface_hub import HfFolder
    get_token = HfFolder.get_token
ref_dir, out_dir = sys.argv[1], sys.argv[2]
names = sys.argv[3:]
os.makedirs(out_dir, exist_ok=True)
client = None
for n in names:
    dst = os.path.join(out_dir, n + ".glb")
    if os.path.exists(dst):
        print("skip", n); continue
    for attempt in range(6):
        try:
            if client is None:
                client = Client("tencent/Hunyuan3D-2.1", token=get_token(), httpx_kwargs={"timeout": 600}, verbose=False)
            t = time.time()
            res = client.predict(
                image=handle_file(os.path.join(ref_dir, n + ".png")),
                mv_image_front=None, mv_image_back=None, mv_image_left=None, mv_image_right=None,
                steps=30, guidance_scale=5.0, seed=int(os.environ.get("HAIR_SEED", "1234")), octree_resolution=256,
                check_box_rembg=True, num_chunks=8000, randomize_seed=False,
                api_name="/shape_generation")
            f = res[0]
            f = f.get("value", f) if isinstance(f, dict) else f
            shutil.copy(f, dst)
            print("OK", n, round(time.time() - t), "s", flush=True)
            break
        except Exception as e:
            print("falhou", n, attempt, type(e).__name__, str(e)[:200], flush=True)
            client = None
            time.sleep(20)
