"""Recorta uma folha de ícones em grade, com fundo magenta, para assets/ui/icons.

    python tools/slice_icons.py materiais   (ou armaduras, drops, sets_e_armas, trofeus)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SHEETS = {
    "materiais": (4, 3, "res_wood res_fiber res_copper res_iron res_crystal res_goblin_ear res_goblin_fang "
                        "res_bone_dust res_soul_ember res_dragon_scale res_dragon_fang res_dragon_heart"),
    "armaduras": (4, 4, "leather_helm leather_armor leather_legs leather_gloves leather_boots iron_helm "
                        "iron_armor iron_legs iron_gloves iron_boots dragon_helm runic_armor dragon_legs "
                        "dragon_gloves dragon_boots res_gold"),
    "drops": (4, 3, "fruit res_alpha_fang res_goblin_badge res_brute_totem res_spider_silk res_venom_gland "
                    "res_venom_fang res_marsh_amber res_bog_hide res_runic_geode res_rift_shard res_ancient_core"),
    "sets_e_armas": (4, 4, "marsh_helm marsh_armor marsh_legs marsh_gloves marsh_boots crypt_helm crypt_armor "
                           "crypt_legs crypt_gloves crypt_boots fang_blade voltaic_hammer venom_bow soul_staff "
                           "rift_cleaver dragon_greatsword"),
    "trofeus": (4, 3, "res_queen_chitin res_lich_phylactery res_miner_hammer res_stolen_supplies "
                      "res_cursed_grimoire res_crypt_seal res_beacon_core regen_elixir fire_ward_potion "
                      "hunter_trophy alchemy clothes"),
}


def key_out(image):
    rgb = np.asarray(image.convert("RGB"), dtype=np.float32)
    background = np.median(np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3)]), axis=0)
    magenta = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
    full = min(background[0], background[2]) - background[1]
    alpha = np.clip(1.0 - (magenta - 25.0) / (full - 55.0), 0.0, 1.0)
    # tira o magenta misturado nas bordas e nos brilhos
    safe = np.maximum(alpha, 0.05)[..., None]
    color = np.clip((rgb - (1.0 - alpha)[..., None] * background) / safe, 0, 255)
    spill = np.clip(np.minimum(color[..., 0], color[..., 2]) - color[..., 1] - 40.0, 0, None)
    color[..., 0] -= spill
    color[..., 2] -= spill
    return Image.fromarray(np.dstack([color, alpha * 255]).astype(np.uint8))


def main(name):
    cols, rows, ids = SHEETS[name]
    sheet = key_out(Image.open(ROOT / "docs/art/icons/folhas" / (name + ".webp")))
    w, h = sheet.width / cols, sheet.height / rows
    for i, item in enumerate(ids.split()):
        x, y = i % cols, i // cols
        cell = sheet.crop((round(x * w), round(y * h), round((x + 1) * w), round((y + 1) * h)))
        box = cell.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()
        art = cell.crop(box)
        side = round(max(art.size) * 1.08)
        square = Image.new("RGBA", (side, side))
        square.paste(art, ((side - art.width) // 2, (side - art.height) // 2))
        square.resize((128, 128), Image.LANCZOS).save(ROOT / "assets/ui/icons" / (item + ".png"))
        print(item)


if __name__ == "__main__":
    main(sys.argv[1])
