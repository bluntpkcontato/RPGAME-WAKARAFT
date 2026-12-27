"""Set de armadura inteiro a partir de UMA folha de referência (vistas lado a lado).

    python tools/make_armor_set.py <folha.png|webp> <id> "<rótulo>" [opções]
    ex.: python tools/make_armor_set.py folha.webp dragao "de dragão"

Faz tudo, em ordem, e só imprime um resumo (o log completo fica na pasta do set):
 1. vistas: separa as figuras da folha (da esquerda para a direita: frente, lado esquerdo,
    costas) e grava vista_{frente,esquerda,costas,direita}_rgba.png (direita = espelho);
 2. Hunyuan3D-2.1: a armadura inteira a partir da vista de LADO (resolução 384);
 3. Blender: elmo, peitoral (com ombreiras), luvas, calça e botas, recortados dessa armadura,
    pintados com a folha (placa / filete dourado / sulco escuro), com quinas vivas e pesos da pele;
 4. jogo: registra as 5 opções em hero_appearance.gd (com "suit": sem pele à mostra) e os GLBs
    em created_hero_visual.gd; reimporta no Godot;
 5. conferência: fotos no estúdio do Godot em docs/art/hero_creator/roupas/<id>/conferencia.png.

Opções:
  --pecas elmo,peitoral,luva,calca,bota   só estas peças
  --ordem frente,esquerda,costas          ordem das figuras na folha (as que sobrarem são ignoradas)
  --virar-lado                            a vista de lado olha para a direita (espelha)
  --refazer-hunyuan                       gera a armadura de novo mesmo se já existir
  --semente N                             semente do Hunyuan (outra forma)
  --remover                               tira o set do jogo (opções e GLBs), não apaga a pasta
  --sem-roupa-baixo                       sem a malha escura por baixo: o corpo coberto some
Alturas de corte (fração da figura) ficam em armor_cut.F; para uma folha com outras proporções,
grave docs/art/hero_creator/roupas/<id>/set.json com {"alturas": {"belt": 0.5, ...}}.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import time

import numpy as np
from PIL import Image, ImageOps

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BLENDER = r"C:/Program Files/Blender Foundation/Blender 5.2/blender.exe"
GODOT = os.path.expandvars(r"%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe")
HF_PY = os.path.expandvars(r"%USERPROFILE%\hf_client\.venv\Scripts\python.exe")
HUNYUAN = os.path.join(ROOT, "tools", "blender", "hunyuan")
APPEARANCE = os.path.join(ROOT, "scripts", "player", "hero_appearance.gd")
VISUAL = os.path.join(ROOT, "scripts", "player", "created_hero_visual.gd")
OUTFITS = "res://assets/characters/hero/outfits"

# peça -> (campo da aparência, prefixo do GLB, nome no menu, extras da opção)
PIECES = {
    "elmo": ("helm", "helm", "Elmo", '"hides": [1], "covers_head": true, "suit": [1, 2]'),
    "peitoral": ("top", "top", "Peitoral", '"hides": [], "suit": [2, 3, 5]'),
    "luva": ("gloves", "gloves", "Luvas", '"hides": [6, 7], "suit": [6, 7], "grip_color": "#8f949b"'),   # grip: punho da arma
    "calca": ("bottom", "bottom", "Calça", '"hides": [4, 8, 9], "suit": [4, 8, 9]'),
    "bota": ("feet", "feet", "Botas", '"hides": [10], "suit": [9, 10]'),
}


sys.stdout.reconfigure(encoding="utf-8", errors="replace")
sys.stderr.reconfigure(encoding="utf-8", errors="replace")
os.environ["PYTHONIOENCODING"] = "utf-8"


def say(*a):
    print(*a, flush=True)


# sem roupa de baixo: a peça esconde as regiões que cobriria com a malha ("suit" vazio = armadura)
BARE = {"elmo": [1], "peitoral": [3, 5], "luva": [6, 7], "calca": [4, 8, 9], "bota": [10]}   # só o que a peça cobre sozinha


# --- 1. vistas -------------------------------------------------------------------

def split_sheet(sheet, out_dir, order, flip_side):
    from scipy import ndimage
    im = np.asarray(Image.open(sheet).convert("RGB")).astype(int)
    border = np.concatenate([im[0], im[-1], im[:, 0], im[:, -1]])
    bg = np.median(border, axis=0)
    diff = np.abs(im - bg).sum(2)
    # couro/pano escuro quase da cor do fundo cinza: o que é mais quente (R-B) que o fundo também conta
    warm = (im[:, :, 0] - im[:, :, 2]) - (bg[0] - bg[2])
    mask = (diff > 30) | ((warm > 12) & (diff > 14))
    mask = ndimage.binary_opening(ndimage.binary_closing(mask, iterations=2), iterations=1)
    cols = mask[: int(mask.shape[0] * 0.92)].sum(0) > mask.shape[0] * 0.01   # sem sombra do chão e legendas
    runs, start = [], None
    for x, on in enumerate(list(cols) + [False]):
        if on and start is None:
            start = x
        elif not on and start is not None:
            if x - start > mask.shape[1] * 0.02:
                runs.append((start, x))
            start = None
    if len(runs) < len(order):   # figuras coladas (capas, espadas, sombra): corta nos vales de ocupação
        occ = np.convolve(mask[: int(mask.shape[0] * 0.92)].sum(0).astype(float), np.ones(9) / 9, mode="same")
        W, n = mask.shape[1], len(order)
        cuts = [0]
        for k in range(1, n):
            lo, hi = int(W * (k / n - 0.10)), int(W * (k / n + 0.10))
            cuts.append(lo + int(np.argmin(occ[lo:hi])))
        cuts.append(W)
        runs = list(zip(cuts[:-1], cuts[1:]))
    if len(runs) < len(order):
        raise SystemExit(f"a folha tem {len(runs)} figuras, esperava {len(order)} ({','.join(order)})")
    saved = {}
    for name, (x0, x1) in zip(order, runs):
        m = mask[:, x0:x1]
        lab, k = ndimage.label(m)
        if k == 0:
            continue
        sizes = ndimage.sum(m, lab, range(1, k + 1))
        m = ndimage.binary_fill_holes(lab == np.argmax(sizes) + 1)
        ys, xs = np.nonzero(m)
        y0, y1, xa, xb = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        rgb = im[y0:y1, x0 + xa:x0 + xb].astype(np.uint8)
        a = (m[y0:y1, xa:xb] * 255).astype(np.uint8)
        fig = Image.fromarray(np.dstack([rgb, a]))
        s = 900 / fig.height
        fig = fig.resize((max(1, round(fig.width * s)), 900), Image.LANCZOS)
        canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
        canvas.paste(fig, ((1024 - fig.width) // 2, 50), fig)
        if name == "esquerda" and flip_side:
            canvas = ImageOps.mirror(canvas)
        canvas.save(os.path.join(out_dir, f"vista_{name}_rgba.png"))
        saved[name] = canvas
    if "esquerda" in saved:
        ImageOps.mirror(saved["esquerda"]).save(os.path.join(out_dir, "vista_direita_rgba.png"))
    prev = Image.new("RGB", (256 * len(saved), 256), (63, 63, 63))
    for i, (n, c) in enumerate(saved.items()):
        prev.paste(c.resize((256, 256)), (i * 256, 0), c.resize((256, 256)))
    prev.save(os.path.join(out_dir, "vistas.png"))
    say("1. vistas:", ", ".join(saved), "->", os.path.relpath(out_dir, ROOT))


# --- 2/3. Hunyuan e Blender --------------------------------------------------------

def run(cmd, log, env=None):
    with open(log, "a", encoding="utf-8") as f:
        f.write("\n$ " + " ".join(cmd) + "\n")
        p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                           errors="replace", env=env, cwd=ROOT)
        f.write(p.stdout)
    return p.returncode, p.stdout


def blender(script, args, log, env, blend=None):
    cmd = [BLENDER, "-b"] + ([blend] if blend else []) + ["-P", os.path.join(HUNYUAN, script), "--"] + args
    code, out = run(cmd, log, env)
    lines = out.splitlines()
    bad = [ln for ln in lines if "Traceback" in ln or ln.startswith(("SystemExit", "PAULDRON o", "Error: Python"))]
    done = [ln for ln in lines if "exportado" in ln or ln.startswith("VESTEXP")]
    ready = done or [ln for ln in lines if ln.endswith(" pronto")]
    return code == 0 and not bad and bool(ready), (bad or ready or ["sem saída"])[-1]


# --- 4. registro no jogo -----------------------------------------------------------

def choices_block(src, field):
    start = src.index("const CHOICES")
    i = src.index(f'\n\t"{field}": {{\n', start)
    j = src.index("\n\t},\n", i)
    return i, j


def register(set_id, label, pieces, remove=False, bare=False, cfg=None):
    cfg = cfg or {}
    no_hand = not cfg.get("alturas", {}).get("luva_mao", 1)
    src = open(APPEARANCE, encoding="utf-8").read()
    for p in pieces:
        field, prefix, title, extra = PIECES[p]
        if p == "luva" and no_hand:   # braçadeira: a mão do herói fica
            extra = '"hides": [6], "suit": [6]'
            title = "Braçadeiras"
        if bare:
            hides = [6] if p == "luva" and no_hand else BARE[p]
            extra = re.sub(r'"hides": \[[^\]]*\]', f'"hides": {hides}', extra)
            extra = re.sub(r'"suit": \[[^\]]*\]', '"suit": []', extra)
        esconde = cfg.get("esconde", {}).get(p)   # set.json "esconde": {"peitoral": [2, 3, 5]}
        if esconde is not None:
            extra = re.sub(r'"hides": \[[^\]]*\]', f'"hides": {esconde}', extra)
        if p == "luva" and cfg.get("cor_mao"):   # set.json "cor_mao": luva pintada na mão do herói
            extra = re.sub(r', "grip_color": "[^"]*"', "", extra)
            extra += f', "hand_color": "{cfg["cor_mao"]}", "grip_color": "{cfg["cor_mao"]}"'
        i, j = choices_block(src, field)
        block = src[i:j]
        pat = re.compile(rf'\n\t\t"{re.escape(set_id)}": \{{.*')
        block = pat.sub("", block)
        if not remove:
            block += (f'\n\t\t"{set_id}": {{"label": "{title} {label}", "part": "{prefix}__{set_id}", {extra}}},'
                      f'   # tools/make_armor_set.py')
        src = src[:i] + block + src[j:]
    open(APPEARANCE, "w", encoding="utf-8").write(src)
    vis = open(VISUAL, encoding="utf-8").read()
    i = vis.index("const OUTFITS := [")
    j = vis.index("]", i)
    paths = re.findall(r'"([^"]+)"', vis[i:j])
    mine = [f"{OUTFITS}/{PIECES[p][1]}__{set_id}.glb" for p in pieces]
    paths = [q for q in paths if q not in mine] + ([] if remove else mine)
    body = "const OUTFITS := [" + ",\n\t\t".join(f'"{q}"' for q in paths)
    vis = vis[:i] + body + vis[j:]
    open(VISUAL, "w", encoding="utf-8").write(vis)
    say("4. jogo:", "removido" if remove else "registrado", ", ".join(f"{PIECES[p][0]}={set_id}" for p in pieces))


# --- 5. conferência ----------------------------------------------------------------

def review(set_id, doc, log):
    shots = os.path.join(doc, "_estudio")
    for p in PIECES.values():   # o Godot pula GLB regravado com a mesma data: força reimportar
        f = os.path.join(ROOT, "assets", "characters", "hero", "outfits", f"{p[1]}__{set_id}.glb")
        if os.path.exists(f):
            os.utime(f)
    run([GODOT, "--headless", "--path", ROOT, "--editor", "--quit"], log)
    run([GODOT, "--path", ROOT, "--resolution", "700x1000", "--script", "res://tests/armor_studio.gd", "--",
         shots, set_id], log)
    names = ["idle_frente", "idle_tres_quartos", "idle_perfil", "idle_costas", "run_tres_quartos", "attack_tres_quartos"]
    sheet = Image.new("RGB", (len(names) * 360, 450), (0, 0, 0))
    for k, n in enumerate(names):
        f = os.path.join(shots, n + ".png")
        if os.path.exists(f):
            sheet.paste(Image.open(f).convert("RGB").crop((180, 60, 720, 735)).resize((360, 450)), (k * 360, 0))
    out = os.path.join(doc, "conferencia.png")
    sheet.save(out)
    say("5. conferência:", os.path.relpath(out, ROOT))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("folha", nargs="?")
    ap.add_argument("id")
    ap.add_argument("rotulo", nargs="?", default="")
    ap.add_argument("--pecas", default="elmo,peitoral,luva,calca,bota")
    ap.add_argument("--ordem", default="frente,esquerda,costas")
    ap.add_argument("--virar-lado", action="store_true")
    ap.add_argument("--refazer-hunyuan", action="store_true")
    ap.add_argument("--semente", type=int, default=1234)
    ap.add_argument("--remover", action="store_true")
    ap.add_argument("--sem-roupa-baixo", action="store_true")
    ap.add_argument("--so-blender", action="store_true", help="só gera as peças, não registra no jogo")
    ap.add_argument("--vistas", help="pasta com vista_*_rgba.png já prontas (não separa a folha)")
    ap.add_argument("--modelo", help="malha pronta (GLB, ex.: Tripo via tripo_pick.py): vira armadura_inteira.glb")
    a = ap.parse_args()
    pieces = [p.strip() for p in a.pecas.split(",") if p.strip()]
    for p in pieces:
        if p not in PIECES:
            raise SystemExit(f"peça desconhecida: {p} (use {', '.join(PIECES)})")
    if a.remover:
        register(a.id, a.rotulo, pieces, remove=True)
        return
    t0 = time.time()
    doc = os.path.join(ROOT, "docs", "art", "hero_creator", "roupas", a.id)
    views = os.path.join(doc, "vistas")
    os.makedirs(views, exist_ok=True)
    log = os.path.join(doc, "log.txt")
    open(log, "w", encoding="utf-8").write(f"set {a.id} {time.ctime()}\n")
    if a.vistas:
        views = os.path.abspath(a.vistas)
        say("1. vistas: prontas em", os.path.relpath(views, ROOT))
    else:
        split_sheet(a.folha, views, a.ordem.split(","), a.virar_lado)

    glb = os.path.join(doc, "armadura_inteira.glb")
    if a.modelo and os.path.abspath(a.modelo) != os.path.abspath(glb):
        import shutil
        shutil.copy(a.modelo, glb)
    if a.refazer_hunyuan or not os.path.exists(glb):
        code, out = run([HF_PY, os.path.join(HUNYUAN, "hunyuan_shape.py"), glb,
                         os.path.join(views, "vista_esquerda_rgba.png"), str(a.semente), "384"], log)
        if code == 2:
            raise SystemExit("2. Hunyuan: a cota diária de GPU do Hugging Face acabou; rode de novo mais tarde "
                             "(as vistas já estão prontas)")
        if code != 0:
            raise SystemExit("2. Hunyuan falhou (conexão): veja " + log)
        say("2. Hunyuan:", out.strip().splitlines()[-1])
    else:
        say("2. Hunyuan: já existe", os.path.relpath(glb, ROOT))

    env = dict(os.environ, ARMOR_SET_JSON=os.path.join(doc, "set.json"))
    say("3. Blender:")
    ok_pieces = []
    for p in pieces:
        if p == "peitoral":
            ok, msg = blender("fit_chest.py", [glb, views, a.id], log, env)
            if ok:
                ok, msg = blender("export_vest.py", [a.id], log, env,
                                  blend=os.path.join(doc, "peitoral", f"{a.id}_encaixe.blend"))
        elif p == "calca":
            ok, msg = blender("fit_armor_pants.py", [glb, views, a.id], log, env)
        else:
            ok, msg = blender("fit_armor_limb.py", [glb, views, a.id, p], log, env)
        say(f"   {p:9s}", "ok " if ok else "FALHOU", msg.strip()[-110:])
        if ok:
            ok_pieces.append(p)
    if not ok_pieces:
        raise SystemExit("nenhuma peça saiu: veja " + log)
    if a.so_blender:
        say(f"pronto (só Blender) em {round(time.time() - t0)} s; log: {os.path.relpath(log, ROOT)}")
        return
    cfg_file = os.path.join(doc, "set.json")
    cfg = json.load(open(cfg_file, encoding="utf-8")) if os.path.exists(cfg_file) else {}
    register(a.id, a.rotulo, ok_pieces, bare=a.sem_roupa_baixo, cfg=cfg)
    review(a.id, doc, log)
    say(f"pronto em {round(time.time() - t0)} s; log: {os.path.relpath(log, ROOT)}")


if __name__ == "__main__":
    main()
