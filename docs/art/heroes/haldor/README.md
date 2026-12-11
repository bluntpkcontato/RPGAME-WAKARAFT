# Haldor Jarnskjold — visual seed

`haldor_camera40_seed_v2.png` is the current visual target for Haldor's starter outfit and gameplay camera.
It is concept/source art, not yet a runtime animation frame.

## Locked direction

- Role: Guardian starter hero.
- View: orthographic isometric gameplay camera, approximately 40 degrees downward.
- Silhouette: sword in the right hand, round shield in the left hand, short cape.
- Outfit tier: quilted wool, leather boots/bracers/belt, one small iron shoulder plate.
- Palette: rust red, weathered ochre, walnut brown, charcoal and muted iron.
- Excluded from the starter tier: plate armor, helmet, glowing runes and legendary ornamentation.
- Background: transparent; runtime ground shadow must remain a separate Godot element.

## Production status

- Source: generated with the built-in image generation tool on 2026-12-10.
- Status: identity seed and ten 8-direction key-pose sheets generated; awaiting visual and native-game-scale approval.
- Next gate: slice and normalize the candidates, then place reduced copies over an actual gameplay capture.
- Animation family must preserve face, body proportions, palette, costume, sword, shield and cape.

## Direction sheets

The files in `direction_sheets/` use this fixed 4x2 direction order:

1. South, southwest, west, northwest.
2. North, northeast, east, southeast.

Generated action references:

- `haldor_idle_8dir_v1.png`
- `haldor_walk_8dir_v1.png`
- `haldor_run_8dir_v1.png`
- `haldor_run_8dir_v2.png` — complementary opposite-stride run frame B.
- `haldor_run_8dir_v3.png` — mid-stride passing pose between the two extension frames.
- `haldor_jump_8dir_v1.png`
- `haldor_dodge_roll_8dir_v1.png`
- `haldor_attack_8dir_v1.png`
- `haldor_sit_8dir_v1.png`
- `haldor_eat_8dir_v1.png`
- `haldor_build_8dir_v1.png`
- `haldor_craft_8dir_v1.png`

These are directional key-pose references, not complete runtime animations. Each action still needs deterministic in-between frames, aligned bottom-center pivots, consistent cell bounds and in-engine testing. Slash trails, dust, construction debris, smoke and crafting sparks must remain separate VFX layers.

For the temporary run preview, use `v1 → v3 → v2 → v3`; v2 reverses the leading leg, while v3 carries the weight beneath the hips between the open strides.


## In-game preview (sprite)

- Atlas: `python tools/sprites/build_hero_atlas.py haldor` writes `assets/characters/sprites/haldor/haldor_<action>.png` (8 cells of 132x96, feet on y=88, idle 68 px tall, 48 colours, hard alpha).
- **Direction fix (updated):** `idle`, `walk` and `attack` now include true left-facing SW and W views (sword in right hand, round shield on left arm; only NW still mirrors NE). `dodge_roll` (`v1` dive entry, `v2` tucked somersault) uses all 8 true directions with `SHEET_ORDER` and plays a real multi-frame roll (`[0, 1, 1, 0]`) instead of spinning a single pose 360°. Remaining older sheets (`run`, `jump`, `build`, `craft`, `eat`, `sit`) still mirror the right side until true left-facing `run` frames are generated.
- **HD portrait:** `assets/characters/portraits/haldor.png` is derived from `haldor_camera40_seed_v2.png` for the Hero Select screen.
- Runtime: Guardian heroes use the sprite by default (`scripts/player/sprite_hero_visual.gd`, `CLASS_HERO`); `F8` toggles it.
- Check: `godot --path . --script res://tests/hero_sprite_capture.gd -- docs/art/heroes/haldor/in_game guardian` (`haldor_prancha_em_jogo.png` is the summary).
- Run cycle in game: the builder stacks `run_8dir_v1/v2/v3` as atlas rows (each version scaled to the same figure height, centred on the torso so strides do not slide) and `haldor_atlas.json` plays them `v1 → v3 → v2 → v3` at 9 frames per second. More versions (`_v4`...) are picked up automatically; add them to `sequences` in `tools/sprites/build_hero_atlas.py`. Strip: `in_game/haldor_corrida_ciclo.png`.
