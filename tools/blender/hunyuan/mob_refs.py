"""Corta as vistas de cada mob das folhas 8 direções: docs/art/mobs_3d/ref/<mob>_{front,left,back,right,gen}.png.
   python tools/blender/hunyuan/mob_refs.py   (roda na raiz do projeto)"""
import glob, os
from PIL import Image
G = "C:/Users/blunt/.gemini/antigravity/brain/bc6640f5-e152-4776-bd42-b015c5abbca5/scratch/scorpion/"
D = "C:/Users/blunt/Downloads/"
OUT = "docs/art/mobs_3d/"

def sheet(m):
    return f"docs/art/enemies/{m}/direction_sheets/{m}_idle_8dir_v1.png"

def from_zip(name, part):
    import zipfile
    z = zipfile.ZipFile(D + name)
    f = next(n for n in z.namelist() if part in n)
    p = OUT + "source/" + name[:-4].lower() + ".png"
    open(p, "wb").write(z.read(f))
    return p

def copy_sheet(src, m):
    p = OUT + f"source/{m}.png"
    Image.open(src).save(p)
    return p

os.makedirs(OUT + "ref", exist_ok=True)
os.makedirs(OUT + "source", exist_ok=True)
S8 = (0, 2, 4, 6)  # frente, esquerda, costas, direita
MOBS = {  # folha, células front/left/back/right, célula usada para gerar a forma
    "wolf": (sheet("wolf"), S8, 1), "goblin": (sheet("goblin"), S8, 0),
    "skeleton_mage": (sheet("skeleton_mage"), S8, 0), "slime": (sheet("slime"), S8, 0),
    "scorpion_fox": (copy_sheet(G + "01_raposa_escorpiao_parada_idle.png", "scorpion_fox"), S8, 1),
    "mecawolf": (from_zip("MECAWOLF.zip", "umakqg"), S8, 0),
    "zoifly": (from_zip("ZOIFLY.zip", "qkon9tqkon9tqkon (1)"), S8, 0),
    "troll": (from_zip("troll_caminhada.zip", "sprite_de_troll"), (5, 7, 1, 3), 5),
}
for m, (path, cells, gen) in MOBS.items():
    im = Image.open(path).convert("RGBA")
    w, h = im.width // 4, im.height // 2
    def cell(i):
        return im.crop((i % 4 * w, i // 4 * h, i % 4 * w + w, i // 4 * h + h))
    for name, i in zip(("front", "left", "back", "right", "gen"), (*cells, gen)):
        c = cell(i)
        if m == "troll":
            c = c.convert("RGB")  # fundo cinza: o rembg do Space remove
        c.save(f"{OUT}ref/{m}_{name}.png")
print("ok", len(MOBS))
