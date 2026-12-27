# Item and building icons

128x128 crops of the painted icon sheets in `docs/art/icons/sheets/` (sent in chat on 2026-12-10). Only the inner art is kept: the sheet frames and baked Portuguese labels are cut off, and the UI draws its own border.

| Sheet | Icons |
|---|---|
| `icons_1.png` | `basic_axe`, `stone_axe`, `copper_axe`, `iron_axe`, `diamond_axe` |
| `icons_2.png` | `wall`, `torch`, `workbench`, `tent`, `chest`, `tower`, `cabin`, `beacon`, `forge` |
| `icons_3.png` | `sharp_axe`, `stone_pick`, `tempered_weapon`, `leather_armor`, `health_potion` |
| `icons_4.png` | `planks`, `blocks`, `tanned_leather` |
| `icons_5.png` | `copper_pick`, `iron_pick`, `iron_armor`, `runic_armor` |
| `icons_12.webp` | `marsh_shield`, `troll_shield`, `runic_shield`, `dragon_shield`, `class_weapon`, `no_pick` |

File names are the item ids in `GameData.RECIPES` / `BUILDABLES`. `ItemIcons.texture_for()` uses these files first and falls back to the procedural 32x32 icons for the others (fruit, starter clothes).

## Boards still to import (not on disk yet)

Two more boards were shown in chat but never saved to disk: resources and drops (12 tiles) and stone plus potions (4 tiles). Save them as `docs/art/icons/sheets/icons_6.png` and `icons_7.png`, then run from the project folder:

```
python tools/icons/crop_icon_sheet.py docs/art/icons/sheets/icons_6.png res_copper,res_iron,res_wood,res_hide,res_goblin_ear,res_goblin_fang,res_troll_goo,res_leather,res_meat,fruit,res_berries,res_strawberry
python tools/icons/crop_icon_sheet.py docs/art/icons/sheets/icons_7.png res_stone,-,strength_potion,defense_potion
```

The script finds the tiles by itself (it was checked on the five boards above) and writes nothing if the count does not match. Then run `godot --headless --path . --import`. Set `compress/mode=0` and `mipmaps/generate=true` in the new `.import` files and import again.

- `res_<id>` icons replace the color swatch in every stash chip and cost line (`Kit.resource_mark`). The pelt is used for `hide`. Leather already uses `tanned_leather`.
- `fruit` replaces the procedural apple in the bag.
- `strength_potion` and `defense_potion` replace the procedural flasks.
- `res_berries` and `res_strawberry` have no item in the game yet: there is no bush that gives them.
- The potion bench has no painting of its own: `ItemIcons.STAND_IN` shows the healing potion for it.
